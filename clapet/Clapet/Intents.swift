import UIKit
import AppIntents
import WidgetKit

// MARK: - Actions Raccourcis
//
// Sur l'iPhone Duo, Raccourcis propose l'automatisation « When iPhone is Opened or Closed ».
// Branchée sur « Compter un pli » (iPhone fermé) et « Compter une ouverture » (iPhone ouvert),
// Foldly compte même quand il n'est pas à l'écran.

@MainActor
enum AutomaticCounter {
    /// Le plus grand côté de l'écran actif (en points) au moment où l'automatisation tourne. Noté pour savoir si,
    /// à cet instant, iOS présente déjà l'écran extérieur (Duo fermé) ou l'écran intérieur (Duo ouvert).
    static var activeScreen: Double {
        let b = UIScreen.main.bounds
        return Double(max(b.width, b.height))
    }

    /// Le dernier signal reçu était un pli fantôme de la nuit : ni compté, ni accompagné d'un son.
    static var strayed = false

    /// Un pli. Passe par le compteur de l'app s'il tourne (pour ne pas compter deux fois), sinon par le coffre.
    static func close() -> Int {
        let screen = activeScreen
        // L'automatisation répond : l'alerte « plus de nouvelles » repart d'ici.
        AutoQuietAlert.schedule()
        AutoSetupReminder.cancel()
        if let model = ClapetModel.current {
            strayed = !model.automationClose(screen: screen)
            return model.stats.today
        }
        var stats = ClapetVault.load()
        let idle = FoldJournal.idleNight(stats)
        strayed = NightGhost.judge { $0.close(stats, idle: idle) } != .real
        if strayed {
            FoldJournal.note("close · automation (night, charging: stray signal ignored)")
            stats.autoLast = Date()
            ClapetVault.save(stats)
            return stats.today
        }
        AutoHealth.record(seed: stats.autoLast) { $0.autoClose(screen: screen) }
        // Déjà compté par l'app au moment où elle a quitté l'écran ?
        if stats.isRepeatClose() {
            FoldJournal.note("close · automation (already counted)")
            stats.autoLast = Date()
            ClapetVault.save(stats)
            return stats.today
        }
        FoldJournal.note("close · automation")
        let before = stats.today
        stats.addClose()
        stats.endOpen(event: true)
        stats.autoLast = Date()
        LimitAlerts.check(before: before, after: stats.today, limit: stats.activeLimit, plus: stats.plus)
        ClapetVault.save(stats)
        WidgetCenter.shared.reloadAllTimelines()
        LiveCounter.refresh(stats)
        EveningSummary.schedule(stats)
        BreakReminder.schedule(stats)
        WatchSync.shared.push(stats)
        return stats.today
    }

    static func open() {
        let screen = activeScreen
        AutoSetupReminder.cancel()
        if let model = ClapetModel.current {
            strayed = !model.automationOpen(screen: screen)
            return
        }
        var stats = ClapetVault.load()
        // La nuit, en charge et verrouillé, une ouverture alors que le Duo est déjà ouvert est un signal parasite d'iOS.
        let idle = FoldJournal.idleNight(stats)
        let verdict = NightGhost.judge { $0.open(stats, idle: idle) }
        strayed = verdict != .real
        if strayed {
            if case .undo(let before) = verdict { stats = before }
            FoldJournal.note(verdict == .stray ? "open · automation (night, charging: stray signal ignored)"
                                               : "open · automation (night, charging: stray signals, last close undone)")
            stats.autoLast = Date()
            ClapetVault.save(stats)
            if verdict != .stray {
                WidgetCenter.shared.reloadAllTimelines()
                LiveCounter.refresh(stats)
                WatchSync.shared.push(stats)
            }
            return
        }
        AutoHealth.record(seed: stats.autoLast) { $0.autoOpen(screen: screen) }
        // Une ouverture sans fermeture avant : on en déduit un pli.
        FoldJournal.note(stats.closeIfMissed() ? "open · automation (+ inferred close)" : "open · automation")
        stats.addOpen()
        stats.noteOpen()
        stats.startOpen(event: true)
        stats.autoLast = Date()
        ClapetVault.save(stats)
        WhyRule.askByNotification(plus: stats.plus)
        WidgetCenter.shared.reloadAllTimelines()
        LiveCounter.refresh(stats)
        EveningSummary.schedule(stats)
        BreakReminder.schedule(stats)
        WatchSync.shared.push(stats)
    }
}

/// « Compter un pli » : à mettre dans l'automatisation « iPhone fermé ».
/// (Aussi « LiveActivityIntent » : iOS la laisse alors relancer le compteur en direct sans l'app à l'écran.)
struct CountClapIntent: AudioPlaybackIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Count a fold"
    static var description = IntentDescription("Adds one fold to today's count. Use it in a Shortcuts automation that runs when your phone is closed.")
    static var openAppWhenRun = false

    /// Rien à l'écran : l'automatisation tourne en silence (le nombre reste disponible pour Raccourcis).
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let today = AutomaticCounter.close()
        LiveCounter.revive()
        if !AutomaticCounter.strayed, ClapetModel.current == nil || UIApplication.shared.applicationState != .active { await ClapetSound.playFromAutomation(close: true) }
        return .result(value: today)
    }
}

/// « Compter une ouverture » : à mettre dans l'automatisation « iPhone ouvert » (facultatif).
struct CountOpenIntent: AudioPlaybackIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Count an opening"
    static var description = IntentDescription("Adds one opening to today's count. Use it in a Shortcuts automation that runs when your phone is opened.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomaticCounter.open()
        LiveCounter.revive()
        if !AutomaticCounter.strayed, ClapetModel.current == nil || UIApplication.shared.applicationState != .active { await ClapetSound.playFromAutomation(close: false) }
        return .result()
    }
}

/// Ancienne action « Faire une pause à l'ouverture » : gardée pour les automatisations déjà créées,
/// elle compte simplement une ouverture (la pause n'existe plus).
struct MindfulOpenIntent: AppIntent {
    static var title: LocalizedStringResource = "Count an opening (old action)"
    static var description = IntentDescription("Same as “Count an opening”. Kept so older automations keep working.")
    static var openAppWhenRun = false
    static var isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomaticCounter.open()
        return .result()
    }
}

/// « Jouer le son d'ouverture » : sans ouvrir Foldly. À ajouter à l'automatisation « iPhone ouvert ».
struct PlayOpeningSoundIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play the opening sound"
    static var description = IntentDescription("Plays Foldly's opening sound without opening the app. Use it in a Shortcuts automation that runs when your phone is opened.")
    static var openAppWhenRun = false

    @Parameter(title: "Which sound", default: .opening)
    var sound: FoldlySoundChoice

    func perform() async throws -> some IntentResult {
        await ClapetSound.playInBackground(ClapetSound.effect(sound, closing: false))
        return .result()
    }
}

/// « Jouer le son de fermeture » : sans ouvrir Foldly. À ajouter à l'automatisation « iPhone fermé ».
struct PlayClosingSoundIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play the closing sound"
    static var description = IntentDescription("Plays Foldly's closing sound without opening the app. Use it in a Shortcuts automation that runs when your phone is closed.")
    static var openAppWhenRun = false

    @Parameter(title: "Which sound", default: .setting)
    var sound: FoldlySoundChoice

    func perform() async throws -> some IntentResult {
        await ClapetSound.playInBackground(ClapetSound.effect(sound, closing: true))
        return .result()
    }
}

struct TodayClapsIntent: AppIntent {
    static var title: LocalizedStringResource = "Folds today"
    static var description = IntentDescription("Tells you how many times you closed your phone today.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let today = ClapetModel.current?.stats.today ?? ClapetVault.load().today
        return .result(value: today, dialog: "\(today) folds today")
    }
}

struct ClapetShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CountClapIntent(),
                    phrases: ["Count a fold in \(.applicationName)", "Add a fold in \(.applicationName)"],
                    shortTitle: "Count a fold",
                    systemImageName: "rectangle.compress.vertical")
        AppShortcut(intent: CountOpenIntent(),
                    phrases: ["Count an opening in \(.applicationName)"],
                    shortTitle: "Count an opening",
                    systemImageName: "rectangle.expand.vertical")
        AppShortcut(intent: TodayClapsIntent(),
                    phrases: ["How many folds today in \(.applicationName)", "My folds in \(.applicationName)"],
                    shortTitle: "Folds today",
                    systemImageName: "chart.bar.fill")
        AppShortcut(intent: PlayOpeningSoundIntent(),
                    phrases: ["Play the opening sound in \(.applicationName)"],
                    shortTitle: "Play the opening sound",
                    systemImageName: "speaker.wave.2")
        AppShortcut(intent: PlayClosingSoundIntent(),
                    phrases: ["Play the closing sound in \(.applicationName)"],
                    shortTitle: "Play the closing sound",
                    systemImageName: "speaker.wave.2.fill")
    }
}

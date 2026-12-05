import Charts
import Observation
import SwiftUI

/// La page « Concentration » du panneau : le minuteur Pomodoro, ses durées, les statistiques.
struct FocusPage: View {
    @Bindable var desk: FocusDesk
    let shop: Shop
    let arranger: Arranger

    /// Les couleurs des phases, les mêmes que sur l'objet de la pièce : tomate pour le travail, menthe pour la pause.
    static let warm = Color(red: 0.95, green: 0.36, blue: 0.25)
    static let cool = Color(red: 0.37, green: 0.84, blue: 0.66)

    var body: some View {
        let pro: Bool = shop.allows(.pro)
        Form {
            Section {
                FocusStatus(desk: desk)
            }
            Section {
                durations(pro: pro)
            } header: {
                Text(T("Durées", "Lengths"))
            } footer: {
                Text(pro ? T("Un changement vaut à partir de la phase suivante.", "A change applies from the next phase on.")
                         : T("25 minutes de travail, 5 de pause. Les durées se règlent avec Pro.",
                             "25 minutes of work, 5 of rest. Lengths can be changed with Pro."))
            }
            Section {
                FocusToday(stats: desk.stats)
                FocusBars(bars: dayBars, axis: T("Jour", "Day"),
                          summary: T("Minutes de concentration des 7 derniers jours", "Focus minutes over the last 7 days"))
            } header: {
                Text(T("Cette semaine", "This week"))
            } footer: {
                Text(averageText)
            }
            Section {
                FocusLongRun(stats: desk.stats, unlocked: pro) { _ = shop.require(.pro) }
            } header: {
                Text(T("Sur la durée", "Over time"))
            }
            if desk.phase != .idle {
                Section {
                    Button(T("Déplacer le minuteur", "Move the timer")) {
                        arranger.begin(FocusDesk.key, title: T("Le minuteur", "The timer"))
                    }
                } footer: {
                    Text(T("Glisse-le sur le sol, pince pour changer sa taille, tourne deux doigts pour l'orienter.",
                           "Drag it across the floor, pinch to resize it, twist two fingers to turn it."))
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: Les durées

    @ViewBuilder
    private func durations(pro: Bool) -> some View {
        if pro {
            Stepper(value: $desk.workMinutes, in: 5...90, step: 5) {
                FocusValueRow(title: T("Séance", "Session"), value: FocusPage.minutes(desk.workMinutes))
            }
            Stepper(value: $desk.restMinutes, in: 1...30) {
                FocusValueRow(title: T("Pause", "Break"), value: FocusPage.minutes(desk.restMinutes))
            }
            Stepper(value: $desk.longRestMinutes, in: 5...60, step: 5) {
                FocusValueRow(title: T("Pause longue", "Long break"), value: FocusPage.minutes(desk.longRestMinutes))
            }
            Stepper(value: $desk.roundsBeforeLongBreak, in: 2...8) {
                FocusValueRow(title: T("Séances par cycle", "Sessions per cycle"), value: "\(desk.roundsBeforeLongBreak)")
            }
        } else {
            FocusLockedRow(title: T("Séance", "Session"), value: FocusPage.minutes(25)) { _ = shop.require(.pro) }
            FocusLockedRow(title: T("Pause", "Break"), value: FocusPage.minutes(5)) { _ = shop.require(.pro) }
            FocusLockedRow(title: T("Pause longue", "Long break"), value: T("avec Pro", "with Pro")) { _ = shop.require(.pro) }
        }
        Toggle(T("Enchaîner sans appui", "Continue automatically"), isOn: $desk.autoContinue)
    }

    // MARK: Les sept derniers jours

    private var dayBars: [FocusBar] {
        let days: [FocusStats.Day] = desk.stats.days(7)
        let today: String? = days.last?.key
        return days.map { FocusBar(id: $0.key, label: $0.label, minutes: $0.minutes, strong: $0.key == today) }
    }

    private var averageText: String {
        let days: [FocusStats.Day] = desk.stats.days(7)
        var sum: Int = 0
        for day in days { sum += day.minutes }
        guard sum > 0 else {
            return T("Chaque séance terminée s'ajoute ici.", "Every finished session is added here.")
        }
        let average: Int = Int((Double(sum) / 7).rounded())
        return T("En moyenne \(FocusPage.duration(average)) par jour sur 7 jours.",
                 "\(FocusPage.duration(average)) a day on average over 7 days.")
    }

    // MARK: Écrire les durées

    /// « 12:05 ».
    static func clock(_ seconds: Int) -> String {
        let safe: Int = max(0, seconds)
        return String(format: "%02d:%02d", safe / 60, safe % 60)
    }

    /// « 25 min ».
    static func minutes(_ count: Int) -> String { "\(count) min" }

    /// « 45 min », « 2 h », « 1 h 15 ».
    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours: Int = minutes / 60
        let rest: Int = minutes % 60
        if rest == 0 { return "\(hours) h" }
        return String(format: "%d h %02d", hours, rest)
    }

    /// « séance » ou « séances », « session » ou « sessions ».
    static func sessionWord(_ count: Int) -> String {
        if Lang.french { return count < 2 ? "séance" : "séances" }
        return count == 1 ? "session" : "sessions"
    }

    /// « jour » ou « jours », « day » ou « days ».
    static func dayWord(_ count: Int) -> String {
        if Lang.french { return count < 2 ? "jour" : "jours" }
        return count == 1 ? "day" : "days"
    }
}

// MARK: - L'état en cours

/// Le minuteur : la phase, le temps qui reste, les boutons.
private struct FocusStatus: View {
    let desk: FocusDesk

    var body: some View {
        VStack(spacing: 12) {
            // Le temps qui reste est relu chaque seconde.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                FocusReadout(desk: desk, now: context.date)
            }
            if desk.phase == .idle {
                Button {
                    desk.start()
                } label: {
                    Label(T("Démarrer", "Start"), systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Ink.night)
            } else {
                if desk.isPaused {
                    Button {
                        desk.resume()
                    } label: {
                        Label(desk.isWaiting ? T("Démarrer", "Start") : T("Reprendre", "Resume"), systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Ink.night)
                } else {
                    Button {
                        desk.pause()
                    } label: {
                        Label(T("Pause", "Pause"), systemImage: "pause.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Ink.night)
                }
                HStack(spacing: 10) {
                    Button {
                        desk.skip()
                    } label: {
                        Label(T("Passer", "Skip"), systemImage: "forward.end.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Button(role: .destructive) {
                        desk.stop()
                    } label: {
                        Label(T("Arrêter", "Stop"), systemImage: "stop.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .font(.system(.subheadline, design: .rounded, weight: .semibold))
        .padding(.vertical, 4)
    }
}

/// La phase, le temps qui reste en grand, la séance du cycle. `now` change chaque seconde : c'est lui qui fait
/// redessiner.
private struct FocusReadout: View {
    let desk: FocusDesk
    let now: Date

    var body: some View {
        let left: TimeInterval = desk.timeLeft(at: now)
        let seconds: Int = Int(left.rounded(.up))
        let span: TimeInterval = desk.phase == .idle ? max(1, left) : max(1, desk.total)
        let fill: Double = max(0, min(1, left / span))
        let color: Color = phaseColor
        VStack(spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(color)
            Text(FocusPage.clock(seconds))
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Ink.text)
                .opacity(desk.isPaused ? 0.6 : 1)
                .accessibilityLabel(spoken(seconds))
            ProgressView(value: fill)
                .tint(color)
                .accessibilityHidden(true)
            Text(T("Séance \(desk.round) sur \(desk.rounds)", "Session \(desk.round) of \(desk.rounds)"))
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(Ink.dim)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch desk.phase {
        case .idle:
            return T("Prêt", "Ready")
        case .work:
            if desk.isWaiting { return T("Séance prête", "Session ready") }
            return desk.isPaused ? T("En pause", "Paused") : T("Concentration", "Focus")
        case .rest:
            if desk.isWaiting { return T("Pause prête", "Break ready") }
            if desk.isPaused { return T("En pause", "Paused") }
            return desk.longBreak ? T("Pause longue", "Long break") : T("Pause", "Break")
        }
    }

    private var symbol: String {
        switch desk.phase {
        case .idle: return "timer"
        case .work: return "brain.head.profile"
        case .rest: return "cup.and.saucer.fill"
        }
    }

    private var phaseColor: Color {
        switch desk.phase {
        case .idle: return Ink.glow
        case .work: return FocusPage.warm
        case .rest: return FocusPage.cool
        }
    }

    /// Le temps qui reste, dit en toutes lettres pour VoiceOver.
    private func spoken(_ seconds: Int) -> String {
        let minutes: Int = seconds / 60
        let rest: Int = seconds % 60
        return T("\(minutes) minutes \(rest) secondes restantes", "\(minutes) minutes \(rest) seconds left")
    }
}

// MARK: - Les lignes des durées

/// Le titre d'un réglage et sa valeur.
private struct FocusValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

/// Un réglage réservé à Pro : sa valeur fixe, un cadenas ; un appui ouvre la page d'achat.
private struct FocusLockedRow: View {
    let title: String
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Ink.text)
                Spacer()
                Text(value).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "lock.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Ink.warn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(T("\(title), \(value), à débloquer", "\(title), \(value), locked"))
    }
}

// MARK: - Les statistiques

/// Un chiffre et ce qu'il compte.
private struct FocusTile: View {
    let symbol: String
    let value: String
    let caption: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Ink.glow)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(caption)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Ink.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Aujourd'hui : les minutes et les séances.
private struct FocusToday: View {
    let stats: FocusStats

    var body: some View {
        let sessions: Int = stats.todaySessions
        HStack(spacing: 10) {
            FocusTile(symbol: "timer", value: FocusPage.duration(stats.todayMinutes), caption: T("aujourd'hui", "today"))
            FocusTile(symbol: "checkmark.circle.fill", value: "\(sessions)",
                      caption: FocusPage.sessionWord(sessions) + T(" aujourd'hui", " today"))
        }
    }
}

/// Une barre d'un graphique.
private struct FocusBar: Identifiable {
    let id: String
    /// Ce qui s'écrit sous la barre. Unique dans un graphique.
    let label: String
    let minutes: Int
    /// La barre du moment (aujourd'hui, cette semaine) : en pleine couleur.
    let strong: Bool
}

/// Un graphique en barres sobre : la couleur d'accent, des axes discrets, lisible sur fond sombre.
private struct FocusBars: View {
    let bars: [FocusBar]
    /// Ce que compte l'axe du bas : « Jour », « Semaine ».
    let axis: String
    /// Ce que montre le graphique, pour VoiceOver.
    let summary: String

    /// Le haut de l'axe : il monte par paliers d'une demi-heure, pour ne pas s'écraser quand il n'y a encore rien.
    private var ceiling: Int {
        var peak: Int = 0
        for bar in bars { peak = max(peak, bar.minutes) }
        return max(30, ((peak + 29) / 30) * 30)
    }

    var body: some View {
        Chart(bars) { bar in
            BarMark(x: .value(axis, bar.label), y: .value(T("Minutes", "Minutes"), bar.minutes), width: .ratio(0.62))
                .foregroundStyle(bar.strong ? Ink.glow : Ink.glow.opacity(0.45))
                .cornerRadius(4)
        }
        .chartYScale(domain: 0...ceiling)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Color.white.opacity(0.12))
                AxisValueLabel().foregroundStyle(Ink.dim)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().foregroundStyle(Ink.dim)
            }
        }
        .frame(height: 128)
        .padding(.top, 4)
        .accessibilityLabel(summary)
    }
}

/// Les statistiques de Pro : la série de jours en cours, la meilleure, et les huit dernières semaines. Sans Pro, elles
/// sont floutées sous un bouton « Débloquer ».
private struct FocusLongRun: View {
    let stats: FocusStats
    let unlocked: Bool
    let unlock: () -> Void

    var body: some View {
        let streak: Int = stats.streak
        let best: Int = max(stats.bestStreak, streak)
        ZStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    FocusTile(symbol: "flame.fill", value: "\(streak) \(FocusPage.dayWord(streak))", caption: T("série en cours", "current streak"))
                    FocusTile(symbol: "trophy.fill", value: "\(best) \(FocusPage.dayWord(best))", caption: T("meilleure série", "best streak"))
                }
                FocusBars(bars: weekBars, axis: T("Semaine du", "Week of"),
                          summary: T("Minutes de concentration des 8 dernières semaines", "Focus minutes over the last 8 weeks"))
            }
            .blur(radius: unlocked ? 0 : 7)
            .allowsHitTesting(unlocked)
            .accessibilityHidden(!unlocked)
            if !unlocked {
                VStack(spacing: 8) {
                    Text(T("Les semaines et les séries de jours", "Weeks and day streaks"))
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    Button(action: unlock) {
                        Label(T("Débloquer", "Unlock"), systemImage: "lock.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Ink.night)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var weekBars: [FocusBar] {
        let weeks: [FocusStats.Week] = stats.weeks(8)
        let current: Date? = weeks.last?.start
        return weeks.map { FocusBar(id: $0.label, label: $0.label, minutes: $0.minutes, strong: $0.start == current) }
    }
}

import ActivityKit
import Foundation

/// Démarre, met à jour et arrête le compteur en direct (Live Activity).
enum LiveCounter {
    private static let key = "liveActivity"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    /// iOS autorise-t-il les activités en direct pour Foldly ?
    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    private static var running: [Activity<FoldActivityAttributes>] {
        Activity<FoldActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    /// À appeler depuis l'app au premier plan (iOS refuse de démarrer une activité en arrière-plan).
    @discardableResult
    static func start(_ stats: ClapetStats) -> Bool {
        guard allowed else { return false }
        UserDefaults.standard.set(true, forKey: key)
        if !running.isEmpty {
            refresh(stats)
            return true
        }
        do {
            _ = try Activity.request(attributes: FoldActivityAttributes(), content: content(stats), pushType: nil)
            return true
        } catch {
            UserDefaults.standard.set(false, forKey: key)
            return false
        }
    }

    static func stop() {
        UserDefaults.standard.set(false, forKey: key)
        for activity in Activity<FoldActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// À chaque pli (app ouverte ou action Raccourcis en arrière-plan).
    static func refresh(_ stats: ClapetStats) {
        guard isOn else { return }
        let c = content(stats)
        for activity in running {
            Task { await activity.update(c) }
        }
    }

    /// Au retour dans l'app : iOS arrête une activité au bout de quelques heures, on la relance.
    static func resume(_ stats: ClapetStats) {
        guard isOn else { return }
        if running.isEmpty { start(stats) } else { refresh(stats) }
    }

    /// Depuis une automatisation Raccourcis, l'app hors de l'écran : iOS arrête une activité au bout de quelques heures
    /// (le lendemain, plus de compteur sur l'écran verrouillé tant qu'on n'a pas rouvert Foldly). On la relance d'ici :
    /// iOS ne l'accepte en arrière-plan que depuis une action « LiveActivityIntent ». Un refus ne coupe pas le réglage.
    @MainActor
    static func revive() {
        guard isOn, allowed, running.isEmpty else { return }
        // L'ancienne, terminée par iOS, peut rester affichée quelques heures : on l'enlève, pas de doublon.
        for old in Activity<FoldActivityAttributes>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        let stats = ClapetModel.current?.stats ?? ClapetVault.load()
        do {
            _ = try Activity.request(attributes: FoldActivityAttributes(), content: content(stats), pushType: nil)
            FoldJournal.note("live counter · restarted by automation")
        } catch {
            // Dans le journal, une fois toutes les six heures au plus (sinon chaque pli y ajouterait une ligne).
            let last = UserDefaults.standard.double(forKey: "liveReviveRefused")
            let now = Date().timeIntervalSince1970
            guard now - last > 6 * 3600 else { return }
            UserDefaults.standard.set(now, forKey: "liveReviveRefused")
            FoldJournal.note("live counter · restart refused (\(error.localizedDescription))")
        }
    }

    private static func content(_ stats: ClapetStats) -> ActivityContent<FoldActivityAttributes.ContentState> {
        let cal = Calendar.current
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
        return ActivityContent(state: FoldActivityAttributes.ContentState(stats: stats), staleDate: midnight)
    }
}

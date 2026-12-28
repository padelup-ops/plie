import Foundation
import SwiftUI
import WatchConnectivity
import WidgetKit

/// Le fil avec l'iPhone. L'iPhone envoie la fiche à chaque changement, la montre la garde et la montre : elle marche
/// ensuite sans lui. Rien ne passe par internet, et rien ne revient de la montre.
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var data: WidgetData
    @Published private(set) var today: (day: Int, month: Int)

    /// « -demo fiche.json » et « -day 20801 » (simulateur) : une fiche d'exemple et sa date, pour les captures.
    private let demo: Bool

    override init() {
        let arguments = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> String? {
            guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        #if targetEnvironment(simulator)
        let sample = value("-demo")
        #else
        let sample: String? = nil
        #endif
        demo = sample != nil
        data = WidgetData(text: sample ?? WidgetStore.load())
        today = WidgetData.today(Date())
        if demo, let day = value("-day").flatMap(Int.init), let month = value("-month").flatMap(Int.init) {
            today = (day, month)
        }
        super.init()
        guard !demo else { return }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.checkDay()
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    /// Quand la montre se réveille : le jour a pu changer.
    func checkDay() {
        guard !demo else { return }
        let now = WidgetData.today(Date())
        if now.day != today.day { today = now }
    }

    private func take(_ message: [String: Any]) {
        guard let text = message["s"] as? String else { return }
        DispatchQueue.main.async {
            guard text != WidgetStore.load() || self.data.json == nil else { return }
            WidgetStore.save(text)
            self.data = WidgetData(text: text)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        take(session.receivedApplicationContext)
        // Première ouverture : on demande la fiche à l'iPhone, qui répond même si son app est fermée.
        if session.receivedApplicationContext.isEmpty, session.isReachable {
            session.sendMessage(["ask": true], replyHandler: { [weak self] in self?.take($0) }, errorHandler: { _ in })
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        take(context)
    }
}

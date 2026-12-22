import Foundation
import WatchConnectivity
import WatchKit

// Le fil avec l'iPhone. La montre ne fait qu'écouter : le radar (cinq fois par seconde) et les coups reçus.
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published var state = RadarState.idle
    @Published var live = false          // des nouvelles de l'iPhone depuis moins de deux secondes

    private var lastAt = Date.distantPast
    private var lastTap = Date.distantPast
    private var wasDanger = false
    private var timer: Timer?

    override init() {
        super.init()
        if WCSession.isSupported() {
            let s = WCSession.default
            s.delegate = self
            s.activate()
        }
        // Sans nouvelles, on le dit : un radar figé ferait croire que la voie est libre.
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let fresh = Date().timeIntervalSince(self.lastAt) < 2
            if fresh != self.live { self.live = fresh }
        }
    }

    deinit { timer?.invalidate() }

    private func tap(_ type: WKHapticType, gap: TimeInterval = 0.3) {
        let now = Date()
        guard now.timeIntervalSince(lastTap) >= gap else { return }
        lastTap = now
        WKInterfaceDevice.current().play(type)
    }

    private func apply(_ message: [String: Any]) {
        if let name = message["e"] as? String {
            switch name {
            case "hit": tap(.directionDown)
            case "down": tap(.failure, gap: 0)
            case "kill": tap(.success)
            case "wave": tap(.start)
            case "end": tap(.stop, gap: 0)
            default: break
            }
        }
        guard let text = message["p"] as? String, let data = text.data(using: .utf8),
              let next = try? JSONDecoder().decode(RadarState.self, from: data) else { return }
        lastAt = Date()
        if !live { live = true }
        // Le rôle propre à la montre : prévenir de ce qu'on ne voit pas à l'écran du téléphone.
        let danger = next.playing && next.a == 1 && next.dangerBehind
        if danger && !wasDanger { tap(.retry, gap: 1.2) }
        wasDanger = danger
        if next != state { state = next }
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { self.apply(message) }
    }

    // Reçu à l'ouverture de l'app : l'iPhone a quitté la partie pendant que la montre dormait.
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        DispatchQueue.main.async {
            if (applicationContext["s"] as? String) == "idle" { self.state = RadarState.idle }
        }
    }
}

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

    // Lancée avec « -demo solo | rush | danger | down | lost | idle », l'app affiche une partie figée :
    // c'est ainsi que sont faites les captures d'écran, sur le simulateur, sans iPhone.
    private static let demos: [String: String] = [
        "solo": #"{"v":1,"s":"game","m":"solo","hp":90,"sc":"1250","t":-1,"l":"12","a":1,"b":[[-12,58,0,0],[21,34,1,0],[64,71,0,0],[118,46,1,0],[-150,83,2,0],[-158,86,2,0],[-143,88,2,0],[176,62,0,0]]}"#,
        "rush": #"{"v":1,"s":"game","m":"rush","hp":64,"sc":"2380","t":9,"l":"","a":1,"b":[[8,41,0,0],[-33,66,1,0],[52,30,2,0],[47,36,2,0],[-96,74,0,0],[141,57,1,0]]}"#,
        "danger": #"{"v":1,"s":"game","m":"solo","hp":38,"sc":"3410","t":-1,"l":"15","a":1,"b":[[4,52,3,0],[-28,44,0,0],[35,61,1,0],[128,18,1,0],[-112,49,0,1],[163,77,2,0],[171,80,2,0]]}"#,
        "down": #"{"v":1,"s":"game","m":"versus","hp":0,"sc":"3","t":95,"l":"","a":0,"b":[]}"#,
        "lost": #"{"v":1,"s":"game","m":"solo","hp":70,"sc":"480","t":-1,"l":"4","a":1,"b":[[10,50,0,0],[-70,64,1,0]]}"#
    ]

    override init() {
        super.init()
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-demo"), i + 1 < args.count {
            let demo = args[i + 1]
            if let text = PhoneLink.demos[demo], let data = text.data(using: .utf8),
               let sample = try? JSONDecoder().decode(RadarState.self, from: data) {
                state = sample
                live = demo != "lost"
            }
            return
        }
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

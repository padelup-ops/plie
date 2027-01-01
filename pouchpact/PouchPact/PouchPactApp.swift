import CoreMotion
import SwiftUI
import UIKit

// L'appli : un porte-monnaie qui se remplit avec l'argent des sachets qu'on ne prend plus.
// Tout reste sur l'appareil, aucun compte. Outil d'auto-suivi, pas un avis médical.

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { .portrait }
}

enum Launch {
    static let store = PactStore()
    static let stage = Stage()

    /// Capture demandée au lancement (`-shot nom`) : l'exemple chargé, rien n'est enregistré.
    static let shot: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    static var sheet: Sheet?
    static var sos = false
    static var sosDone = false
    static var step = 0

    static func start() {
        if let shot {
            store.persists = false
            Feel.silent = true
            stage.slowest = 1
            pose(shot)
            later(shot.contains("@") ? 4.5 : 6) { probe(shot) }
        } else {
            store.load()
        }
        Feel.sounds = UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true
        Feel.prepare()
    }

    private static func later(_ s: Double, _ action: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: action) }

    /// Ce que le simulateur a dessiné, pour savoir ce que valent les captures.
    private static func probe(_ shot: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sonde.txt")
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (before + "\(shot) : \(stage.state)\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Un geste, puis la scène figée tant de centièmes de seconde après.
    private static func freeze(_ hundredths: Double, _ action: @escaping () -> Void) {
        later(2) { stage.budget = hundredths / 100; action() }
    }

    /// Les écrans des captures. `billet@70` : l'image figée 0,70 s après l'arrivée du billet.
    private static func pose(_ name: String) {
        let parts = name.split(separator: "@").map(String.init)
        let shot = parts[0], at = parts.count > 1 ? Double(parts[1]) ?? 60 : 60
        let now = Date()
        switch shot {
        case "bienvenue": store.replace(PactState())
        case "onb-sachets": step = 1
        case "onb-prix": step = 2
        case "onb-objectif": step = 3
        case "onb-mode": step = 4
        case "vide": store.replace(Demo.state(now, days: 0.0004))
        case "plan": store.replace(Demo.state(now, taper: true))
        case "plein": store.replace(Demo.state(now, days: 150))
        // Un billet de 20 $ glisse par la fermeture éclair, suivi de sa monnaie.
        case "billet":
            store.replace(Demo.state(now))
            freeze(at) {
                Clock.shift += 20.25 / store.state.dailySpend * 86_400
                stage.show(store.state.purse(Clock.now), full: store.state.billsToGoal + 2, animated: true)
            }
        // L'écart honnête : un sachet déclaré, ses pièces ressortent.
        case "ecart":
            store.replace(Demo.state(now))
            freeze(at) { store.log(1) }
        case "annuler":
            store.replace(Demo.state(now))
            later(1.5) { store.log(1) }
        case "menu":
            store.replace(Demo.state(now, taper: true))
            later(1.5) { withAnimation { stage.menu = true } }
        case "sos": store.replace(Demo.state(now)); sos = true
        case "sos-fin": store.replace(Demo.state(now)); sos = true; sosDone = true
        case "pacte": store.replace(Demo.state(now)); sheet = .pact
        case "pacte-plan": store.replace(Demo.state(now, taper: true)); sheet = .pact
        case "objectif": store.replace(Demo.state(now)); sheet = .goal
        case "duo": store.replace(Demo.state(now)); sheet = .duo
        case "duo-lie": store.replace(Demo.state(now, partner: true)); sheet = .duo
        case "plus": store.replace(Demo.state(now)); sheet = .plus
        case "widgets": store.replace(Demo.state(now)); sheet = .widgets
        case "reglages": store.replace(Demo.state(now)); sheet = .settings
        default: store.replace(Demo.state(now))
        }
    }
}

/// Un pacte d'exemple, pour les captures : douze jours, quelques écarts, un objectif à 400 $.
enum Demo {
    static func state(_ now: Date, days: Double = 12.42, taper: Bool = false, partner: Bool = false) -> PactState {
        var s = PactState()
        s.pouchesPerDay = 8
        s.canPrice = 5.5
        s.pouchesPerCan = 15
        s.goalName = "Weekend trip"
        s.goalAmount = 400
        s.mode = taper ? .taper : .coldTurkey
        s.weekly = [6, 4, 2, 1]
        let start = now.addingTimeInterval(-days * 86_400)
        s.begin(start)
        s.inviteCode = "K7M2QX"
        if days > 3 {
            if taper {
                // Le plan suivi jour après jour, avec un jour au-dessus.
                for d in 0..<Int(days) {
                    let day = start.addingTimeInterval(Double(d) * 86_400 + 3600)
                    let n = d == 4 ? s.limit(on: day) + 2 : max(0, s.limit(on: day) - (d % 3 == 0 ? 1 : 0))
                    if n > 0 { s.log(n, day) }
                }
                s.log(2, now.addingTimeInterval(-5 * 3600))
            } else {
                s.log(1, start.addingTimeInterval(2.3 * 86_400))
                s.log(2, start.addingTimeInterval(5.6 * 86_400))
                s.log(1, now.addingTimeInterval(-3.18 * 86_400))
            }
            for k in 0..<9 { s.beatCraving(start.addingTimeInterval(Double(k) * 1.1 * 86_400)) }
        }
        if partner {
            s.partnerCode = "R4TX9B"
            s.partnerSince = now.addingTimeInterval(-6.2 * 86_400)
        }
        return s
    }
}

struct RootView: View {
    @Environment(PactStore.self) private var store
    @Environment(Stage.self) private var stage
    @Environment(\.scenePhase) private var phase
    @State private var sheet: Sheet? = Launch.sheet
    @State private var sos = Launch.sos
    @State private var tilt = Tilt()

    var body: some View {
        Group {
            if store.state.onboarded {
                GeometryReader { outer in
                    GeometryReader { full in
                        HomeView(sheet: $sheet, sos: $sos, size: full.size, insets: outer.safeAreaInsets)
                    }
                    .ignoresSafeArea()
                }
                .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .background(Look.paper.ignoresSafeArea())
        .animation(.smooth(duration: 0.45), value: store.state.onboarded)
        .sheet(item: $sheet, onDismiss: { stage.wake() }) { Sheets(sheet: $0) }
        .fullScreenCover(isPresented: $sos, onDismiss: { stage.wake() }) { SOSView().environment(\.colorScheme, .light) }
        .onChange(of: phase, initial: true) { _, new in
            if new == .active {
                stage.wake()
                if Launch.shot == nil { tilt.start { stage.lean($0) } }
            } else {
                tilt.stop()
            }
        }
        // Tout effacé : les volets ouverts se ferment, l'accueil revient.
        .onChange(of: store.state.onboarded) { _, on in if !on { sheet = nil; sos = false } }
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: "en_US"))
    }
}

/// L'inclinaison du téléphone : les pièces glissent du côté où l'on penche.
final class Tilt {
    private let motion = CMMotionManager()
    func start(_ send: @escaping (Double) -> Void) {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive, !UIAccessibility.isReduceMotionEnabled else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 12
        motion.startDeviceMotionUpdates(to: .main) { data, _ in if let g = data?.gravity { send(g.x) } }
    }
    func stop() { if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() } }
}

@main
struct PouchPactApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() { Launch.start() }
    var body: some Scene {
        WindowGroup {
            RootView().environment(Launch.store).environment(Launch.stage)
        }
    }
}

import CoreMotion
import SwiftUI
import UIKit
import UserNotifications

// HÉLIUM : le suivi des traitements, un sachet par jour. Tout reste sur l'appareil.

final class AppDelegate: NSObject, UIApplicationDelegate {
    let notify = NotifyDelegate()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = notify
        Notify.setup()
        return true
    }

    // Un iPhone classique reste droit ; un iPhone qui s'ouvre suit l'appareil.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard let size = window?.bounds.size, size.width > 0 else { return .portrait }
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return short >= 430 && long / short < 1.75 ? .all : .portrait
    }
}

enum Launch {
    static let store = Store()
    static let stage = Stage()

    /// Capture demandée au lancement (`-shot nom`) : l'exemple chargé, l'heure figée, rien n'est enregistré.
    static let shot: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    static var sheet: Sheet?

    static func start() {
        if let shot {
            store.persists = false
            Notify.enabled = false
            Feel.silent = true
            Clock.fixed = Day.calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 9, minute: 41))
            store.replace(shot == "vide" ? Book() : Samples.book(today: Day.today))
            stage.slowest = 1
            pose(shot)
            later(6) { probe(shot) }
        } else {
            store.load()
            store.changed = { Notify.sync(store) }
            Notify.sync(store)
        }
        Feel.sounds = store.settings.sounds
        Feel.prepare()
        stage.day = Day.today
        stage.onTake = { id in
            if let d = store.dose(id) { withAnimation(.smooth(duration: 0.3)) { store.take(d) } }
        }
    }

    private static func later(_ s: Double, _ action: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: action) }
    private static func takeFirst(_ n: Int) { for d in store.doses(Day.today).prefix(n) { store.take(d) } }
    private static func open(_ rank: Int) {
        let list = store.doses(Day.today).filter { $0.status == .pending }
        guard list.indices.contains(rank) else { return }
        stage.openDetail(list[rank].id, Composition(list[rank].treatment.components, store.settings.reference))
    }

    /// Combien d'images le simulateur a dessinées, pour savoir ce que valent les captures.
    private static func probe(_ shot: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sonde.txt")
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (before + "\(shot) : \(stage.frames) images en 6 s ; en mouvement : \(stage.awake)\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Un geste, puis la scène figée tant de centièmes de seconde après.
    private static func freeze(_ hundredths: Double, _ action: @escaping () -> Void) {
        later(2) { stage.budget = hundredths / 100; action() }
    }

    /// Les écrans des captures. `vol@45` : la pilule prise, figée 0,45 s plus tard.
    private static func pose(_ name: String) {
        let parts = name.split(separator: "@").map(String.init)
        let shot = parts[0], at = parts.count > 1 ? Double(parts[1]) ?? 50 : 50
        if shot != "vide" { store.update { $0.tookOnce = true } }
        switch shot {
        case "accueil-neuf": store.update { $0.tookOnce = false }
        case "detail": later(1.5) { open(0) }
        case "percer": freeze(at) { let c = stage.world.pocket; stage.touchChanged(CGPoint(x: c.x, y: c.y), start: CGPoint(x: c.x, y: c.y)) }
        case "vol": freeze(at) { if let d = stage.next { stage.pop(d.id) } }
        case "ouverture": freeze(at) { open(0) }
        case "sachets": takeFirst(6); freeze(at) { stage.go(to: Day.add(Day.today, 1)) }
        case "retour": takeFirst(1); freeze(at) { if let d = store.undoable?.dose { stage.bringBack(d); _ = store.undo() } }
        case "detail-gelule": takeFirst(3); store.forgetUndo(); later(1.5) { open(0) }
        case "jour": takeFirst(3); sheet = .day
        case "report": takeFirst(2); store.forgetUndo(); later(1.5) { withAnimation { stage.menu = true } }
        case "apres-prise": later(1.5) { if let d = stage.next { stage.pop(d.id) } }
        case "tout-pris": takeFirst(6)
        case "demain": takeFirst(6); later(1.5) { stage.go(to: Day.add(Day.today, 1)) }
        case "ajout": sheet = .edit(nil)
        case "fiche": sheet = .edit(store.treatments.first?.id)
        case "traitements": sheet = .treatments
        case "reglages": sheet = .settings
        case "film": film()
        default: break
        }
    }

    /// Les gestes de l'app, joués à la suite pour les filmer.
    private static func film() {
        store.update { $0.tookOnce = true }
        later(2) { open(0) }
        later(7) { stage.closeDetail(taking: true) }
        later(11) { if let d = stage.next { stage.pop(d.id) } }
        later(13.5) { withAnimation(.spring(duration: 0.42, bounce: 0.22)) { stage.menu = true } }
        later(15.5) {
            withAnimation { stage.menu = false }
            if let d = store.dose(stage.next?.id ?? "") { withAnimation { store.move(d, to: d.minutes + 240) } }
        }
        later(18) { if let d = store.undoable?.dose { stage.bringBack(d); _ = store.undo() } }
        later(21) { for (i, d) in store.doses(Day.today).filter({ $0.status == .pending }).enumerated() { later(Double(i) * 0.8) { stage.pop(d.id) } } }
        later(27) { stage.go(to: Day.add(Day.today, 1)) }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Stage.self) private var stage
    @Environment(\.scenePhase) private var phase
    @State private var sheet: Sheet? = Launch.sheet
    @State private var tilt = Tilt()
    @State private var today = Day.today

    var body: some View {
        GeometryReader { outer in
            let insets = outer.safeAreaInsets
            GeometryReader { full in
                let wide = full.size.width >= 700
                HStack(spacing: 0) {
                    HomeView(sheet: $sheet, size: CGSize(width: wide ? (full.size.width * 0.5).rounded() : full.size.width, height: full.size.height), insets: insets, alone: !wide)
                    if wide { DayView(sheet: $sheet, beside: true).padding(.top, insets.top * 0.5) }
                }
                .frame(width: full.size.width, height: full.size.height)
            }
            .ignoresSafeArea()
        }
        .background(Look.paper.ignoresSafeArea())
        .sheet(item: $sheet, onDismiss: { stage.wake() }) { Sheets(sheet: $0) }
        .onChange(of: phase, initial: true) { _, new in
            if new == .active {
                turnDay()
                stage.wake()
                if Launch.shot == nil { tilt.start { stage.lean($0) } }
            } else {
                tilt.stop()
            }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in turnDay() }
        .preferredColorScheme(.light)
        .environment(\.locale, Lang.locale)
        .environment(\.calendar, Lang.locale.calendar)
    }

    /// À 3 h du matin, on passe au sachet du jour.
    private func turnDay() {
        let now = Day.today
        guard now != today else { return }
        today = now
        store.forgetUndo()
        if stage.detail == nil { stage.day = now }
        if Launch.shot == nil { Notify.sync(store) }
    }
}

/// L'inclinaison du téléphone : les pilules glissent du côté où l'on penche.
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
struct HeliumApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() { Launch.start() }
    var body: some Scene {
        WindowGroup {
            RootView().environment(Launch.store).environment(Launch.stage)
        }
    }
}

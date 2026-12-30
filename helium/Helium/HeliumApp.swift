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

    // Un iPhone classique reste droit ; l'iPad et l'iPhone Duo suivent l'appareil.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return Duo.fits(window?.bounds.size ?? .zero) ? .all : .portrait
    }
}

/// L'iPhone Duo : fermé, un écran court et large dont l'appareil photo mord sur un coin ; ouvert, deux pages.
enum Duo {
    static func fits(_ size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return UIDevice.current.userInterfaceIdiom == .phone && short >= 430 && long / short < 1.75
    }

    /// L'appareil photo, dans les coordonnées de la vue.
    static func camera(_ geo: GeometryProxy) -> CGRect? {
        #if DUO_SDK
        if #available(iOS 27.1, *), let hole = geo.reservedRegions(kind: .occlusion).first(where: { $0.isActive && $0.frame.width > 4 && $0.frame.height > 4 }) {
            return hole.frame
        }
        #endif
        // Fermé et tenu droit : si le système ne dit rien, il est dans le coin en haut à droite.
        guard geo.size.width < 520, geo.size.height > geo.size.width else { return nil }
        return CGRect(x: geo.size.width - 64, y: 28, width: 38, height: 38)
    }
}

/// L'heure, en petit dans le coin : sur l'iPhone Duo l'app prend tout l'écran, barre d'état comprise.
private struct Corner: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { _ in
            Text(Show.time(Clock.now))
                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Look.ink)
                .padding(.leading, 38).padding(.top, 3)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            // Une scène figée est prête plus tôt ; les autres doivent finir de bouger.
            later(shot.contains("@") || shot == "detail-pli" ? 4.5 : 6.5) { probe(shot) }
            if ProcessInfo.processInfo.arguments.contains("-suivi") { for s in 1...60 { later(Double(s)) { log("suivi.txt", "\(shot) \(s) s : \(stage.state)") } } }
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
        log("sonde.txt", "\(shot) : \(stage.state)")
    }
    private static func log(_ file: String, _ line: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(file)
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (before + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Un geste, puis la scène figée tant de centièmes de seconde après.
    private static func freeze(_ hundredths: Double, _ action: @escaping () -> Void) {
        later(2) { stage.budget = hundredths / 100; action() }
    }

    /// Un doigt qui tire la pilule de la poche de `far` points en trois quarts de seconde.
    private static func pull(_ far: Double) {
        let c = stage.world.pocket, start = CGPoint(x: c.x, y: c.y)
        stage.touchChanged(start, start: start)
        for i in 1...45 { later(Double(i) / 60) { stage.touchChanged(CGPoint(x: c.x + 8 * Double(i) / 45, y: c.y + far * Double(i) / 45), start: start) } }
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
        case "tirer", "rompre": freeze(at) { pull(66) }
        case "retenir": freeze(at) { pull(40) }
        case "vol": freeze(at) { if let d = stage.next { stage.pop(d.id) } }
        case "ouverture": freeze(at) { open(0) }
        case "sachets": takeFirst(6); freeze(at) { stage.go(to: Day.add(Day.today, 1)) }
        case "retour": takeFirst(1); freeze(at) { if let d = store.undoable?.dose { stage.bringBack(d); _ = store.undo() } }
        case "detail-gelule": takeFirst(3); store.forgetUndo(); later(1.5) { open(0) }
        case "detail-pli": later(4) { open(0) }        // les billes tombent encore quand on plie l'appareil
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
            GeometryReader { full in
                let duo = Duo.fits(full.size)
                let wide = full.size.width >= 700
                let insets = duo ? Self.margins(outer.safeAreaInsets, full.size) : outer.safeAreaInsets
                HStack(spacing: 0) {
                    HomeView(sheet: $sheet, size: CGSize(width: wide ? (full.size.width * 0.5).rounded() : full.size.width, height: full.size.height), insets: insets, camera: duo ? Duo.camera(full) : nil, alone: !wide)
                    if wide { DayView(sheet: $sheet, beside: true).padding(.top, insets.top * 0.5) }
                }
                .frame(width: full.size.width, height: full.size.height)
                .overlay(alignment: .topLeading) { if duo { Corner() } }
                .statusBarHidden(duo)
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

    /// Fermé et tenu droit, le Duo réserve toute une colonne à droite pour l'appareil photo : le sachet l'évite de lui-même
    /// et reste au milieu. Tourné, la colonne est gardée libre.
    private static func margins(_ e: EdgeInsets, _ size: CGSize) -> EdgeInsets {
        size.height > size.width ? EdgeInsets(top: e.top, leading: 0, bottom: e.bottom, trailing: 0) : e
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

import SwiftUI
import UIKit

// ROSACE : rendez-vous, tâches, notes, trajets et billets au même endroit, pensé pour l'iPhone Duo.
// Fermé : plein écran jusqu'au bord de l'appareil photo, tout à portée du pouce (rosace et pavé virtuel).
// Ouvert : la liste à gauche, le détail à droite. Tout reste sur l'appareil.

final class AppDelegate: NSObject, UIApplicationDelegate {
    // Un iPhone classique reste droit. L'iPhone Duo et l'iPad suivent l'appareil.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        guard let size = window?.bounds.size, size.width > 0 else { return .allButUpsideDown }
        return ScreenInfo.looksLikeDuo(size) ? .all : .portrait
    }
}

enum Launch {
    static let store = Store()
    static let ui = UI()

    /// Capture d'écran demandée au lancement (`-shot nom`) : exemples chargés, date figée, rien n'est enregistré.
    static let shot: String? = argument("-shot")

    /// Essai automatique (`-essai nom`) : mêmes exemples et même date, mais l'appli se comporte comme en vrai (clavier,
    /// demandes du système).
    static let trial: String? = argument("-essai")
    /// Sonde des essais (provisoire) : ce qui est arrivé à la présentation.
    static var traces: [String] = []
    static func trace(_ what: String) {
        guard trial != nil else { return }
        traces.append(String(format: "%.2f ", ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 1000)) + what)
        try? traces.joined(separator: " ; ").write(toFile: "/tmp/rosace-gestes/traces.txt", atomically: true, encoding: .utf8)
    }

    /// Le temps laissé pour le second toucher qui confirme un effacement. Un essai automatique met parfois dix secondes
    /// entre deux touchers : il a plus de temps.
    static let patience: Double = trial == nil ? 4 : 60

    /// Pour les essais seulement (`-essai … -taille 669x951`) : l'appli dessinée à la taille d'un autre écran, dans le coin
    /// d'un iPad. Le simulateur du Duo ouvert ne sait pas se tourner ; c'est ainsi que l'on voit cette position.
    static let size: CGSize? = {
        guard trial != nil, let parts = argument("-taille")?.split(separator: "x").compactMap({ Double($0) }), parts.count == 2 else { return nil }
        return CGSize(width: parts[0], height: parts[1])
    }()

    /// `-shot intro-2-230` : la présentation arrêtée dans la scène 2, à 2,30 s. `-shot intro-film` : elle se déroule seule.
    static let introPose: (scene: Int, time: Double)? = {
        let parts = (shot ?? "").split(separator: "+").first.map { $0.split(separator: "-") } ?? []
        guard parts.count == 3, parts[0] == "intro", let scene = Int(parts[1]), let time = Double(parts[2]) else { return nil }
        return (min(IntroView.count - 1, max(0, scene)), time / 100)
    }()
    static let introFilm = shot == "intro-film"

    static func argument(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func start() {
        if shot == nil { Sound.prepare() }          // les captures sont muettes
        if let shot = shot ?? trial {
            store.persists = false
            Notify.enabled = false
            store.applySettings()
            Clock.fixed = Cal.date(2026, 12, 28, 9, 41)
            store.loadSamples()
            ui.anchor = Cal.today
            // `+gratuit` : l'appli sans le Pass. `+boutique` : la vraie boutique (celle d'essai, sur un simulateur).
            // Partout ailleurs, les captures et les essais ont le Pass.
            if shot.contains("+boutique") { Task { await Pass.shared.start() } }
            else { Pass.shared.pretend(owned: !shot.contains("+gratuit")) }
            configure(shot)
            if trial == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { writeAreas(shot) } }
        } else {
            store.load()
            store.onChange = { Notify.sync(store.items) }
            Notify.sync(store.items)
            PhoneCalendar.shared.watch(store)
            Task { await Pass.shared.start() }
            ui.intro = !store.settings.introSeen
        }
        Theme.scale = store.settings.bigText ? 1.14 : 1
        ui.anchor = Cal.today
    }

    /// Les écrans des captures : `mois`, `liste`, `roue`, `pave`, `accueil`, `detail`…
    private static func configure(_ shot: String) {
        let parts = shot.split(separator: "+").map(String.init)
        let name = parts.first ?? ""
        if parts.contains("gauche") { store.settings.fabLeft = true }
        if parts.contains("grand") { store.settings.bigText = true }
        func later(_ seconds: Double, _ action: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
        }
        func sample(_ needle: String) -> Item? {
            store.items.first { $0.images.count > 0 } ?? store.items.first { $0.title.contains(needle) }
        }
        ui.screen = .calendar
        if name.hasPrefix("intro") {          // la présentation, sur une appli encore vide
            store.items = []
            store.tags = []
            store.settings.welcomed = false
            ui.screen = .home
            ui.intro = true
            return
        }
        switch name {
        case "mois": ui.calMode = .month
        case "gestes-film":                // les mouvements de l'appli, joués à la suite pour les filmer
            ui.calMode = .month
            later(2.0) { ui.shift(1) }
            later(3.2) { ui.shift(-1) }
            later(4.6) { ui.openWheel() }
            later(6.8) { ui.closeWheel() }
            later(8.0) { ui.calMode = .week }
            later(9.4) { ui.calMode = .list }
            later(10.8) { ui.calMode = .month }
            later(12.2) { ui.go(.notes); ui.notesTab = .todo }
            later(14.0) {
                guard let item = store.items.first(where: { $0.title.contains("plombier") }) else { return }
                ui.toggleDone(item.id.uuidString, done: false) { store.setDone(item.id, true) }
            }
        case "demo-film":                  // un doigt se sert de l'appli, pour la filmer (Demo.swift)
            ui.calMode = .month
            #if DEBUG && targetEnvironment(simulator)
            MainActor.assumeIsolated { Demo.start() }
            #endif
        case "images": ui.calMode = .month; ui.monthImages = true
        case "liste": ui.calMode = .list
        case "semaine": ui.calMode = .week
        case "tags": ui.calMode = .tags
        case "roue": ui.calMode = .month; later(1.2) { ui.openWheel() }
        case "roue-liste": ui.calMode = .list; later(1.2) { ui.openWheel() }
        case "pave": ui.calMode = .month; later(1.2) { ui.openPad(in: lastInfo.size); ui.cursor = CGPoint(x: lastInfo.size.width * 0.5, y: lastInfo.size.height * 0.34) }
        case "jour": ui.calMode = .month; later(1.2) { if lastInfo.wide { ui.paneDay = Cal.today } else { ui.popup = .day(Cal.today) } }
        case "accueil": ui.screen = .home
        case "detail":
            ui.screen = .home
            later(1.0) { if let item = sample("") { ui.open(item) } }
        case "nouveau": ui.calMode = .month; later(1.2) { ui.create(.event) }
        case "nouvelle-tache": ui.calMode = .month; later(1.2) { ui.create(.todo) }
        case "nouvelle-note": ui.calMode = .month; later(1.2) { ui.create(.memo) }
        case "boite": ui.screen = .inbox
        case "taches": ui.screen = .notes; ui.notesTab = .todo
        case "notes": ui.screen = .notes; ui.notesTab = .memo
        case "echeances": ui.screen = .deadlines
        case "reglages": ui.screen = .settings
        case "calendriers": ui.screen = .settings; PhoneCalendar.shared.pretend(store)
        case "essai-calendrier":
            ui.calMode = .list
            #if DEBUG && targetEnvironment(simulator)
            PhoneCalendar.shared.rehearse(store)
            #endif
        case "saisie": ui.screen = .input
        case "scan": ui.screen = .scan
        case "pass": ui.screen = .home; later(1.2) { ui.showPass() }
        case "filtre": ui.calMode = .month; later(1.2) { ui.popup = .tagFilter }
        case "choix-mois": ui.calMode = .month; later(1.2) { ui.popup = .monthPicker }
        case "pave-dates": ui.calMode = .month; later(1.2) { ui.popup = .datePad }
        case "anniversaires": ui.calMode = .month; later(1.2) { ui.popup = .birthdays }
        case "image":
            later(1.0) { if let item = sample("") { ui.viewer = Viewer(images: item.images, index: 0) } }
        case "mois-vide":                  // le film : le mois avant l'arrivée du calendrier de l'iPhone
            store.items = []
            ui.calMode = .month
        case "vide":
            store.items = []
            store.tags = []
            store.settings.welcomed = false
            ui.screen = .home
        default: ui.calMode = .month
        }
    }

    /// Les zones touchables de l'écran capturé, une ligne par capture, écrites dans Documents.
    private static func writeAreas(_ shot: String) {
        let areas = PadRegistry.shared.areas.map { area in
            [area.frame.minX, area.frame.minY, area.frame.width, area.frame.height, CGFloat(area.layer)]
                .map { String(format: "%.1f", Double($0)) }.joined(separator: ",")
        }
        let head = "\(lastInfo.wide ? "ouvert" : "ferme")|\(Lang.current.rawValue)|\(shot)|\(Int(lastInfo.size.width))x\(Int(lastInfo.size.height))"
        let url = Store.documents.appendingPathComponent("cibles.txt")
        let previous = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (previous + head + "|" + areas.sorted().joined(separator: ";") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: Sonde : ce que le système dit de l'écran, écrit dans Documents pour les captures

    static var lastInfo = ScreenInfo()

    static func probe(_ info: ScreenInfo, safeArea: EdgeInsets) {
        lastInfo = info
        guard shot != nil else { return }
        var lines: [String] = []
        lines.append("taille \(Int(info.size.width)) x \(Int(info.size.height)) ; fenêtre \(Int(info.windowHeight))")
        lines.append("marges vues : haut \(safeArea.top) gauche \(safeArea.leading) bas \(safeArea.bottom) droite \(safeArea.trailing)")
        if let insets = PadScroll.window?.safeAreaInsets {
            lines.append("marges fenêtre : haut \(insets.top) gauche \(insets.left) bas \(insets.bottom) droite \(insets.right)")
        }
        lines.append("appareil photo : \(info.camera.map { "\($0)" } ?? "aucun")")
        lines.append("duo \(info.duo) ; large \(info.wide) ; langue \(Lang.current.rawValue)")
        let url = Store.documents.appendingPathComponent("sonde.txt")
        let previous = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (previous + lines.joined(separator: "\n") + "\n---\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

@main
struct RosaceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        Launch.start()
    }

    @ViewBuilder private var page: some View {
        if let size = Launch.size {
            Color.black
                .overlay(alignment: .topLeading) { RootView().frame(width: size.width, height: size.height) }
                .ignoresSafeArea()
        } else {
            RootView()
        }
    }

    var body: some Scene {
        WindowGroup {
            page
                .environment(Launch.store)
                .environment(Launch.ui)
        }
    }
}

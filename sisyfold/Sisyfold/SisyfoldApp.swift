import SwiftUI
import UIKit

// SISYFOLD : Sisyphe pousse son rocher vers le sommet, et la colline, c'est toi.
// Sur l'iPhone Duo, la charnière est le pied de la colline : plier le téléphone dresse le versant, et tout dévale.
// Aucun compte, aucun réseau : rien ne quitte l'appareil.

final class AppDelegate: NSObject, UIApplicationDelegate {
    // Un iPhone ordinaire se joue couché. L'iPhone Duo suit l'appareil : ouvert, c'est le jeu qui se tourne tout seul
    // pour que la charnière coupe toujours le terrain en son milieu.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        let scene = application.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let size = window?.bounds.size ?? scene?.screen.bounds.size ?? .zero
        if Duo.fits(size) { return .all }
        // Captures : le simulateur ne tourne pas tout seul, on lui demande un seul sens.
        return Launch.shot == nil ? .landscape : .landscapeRight
    }
}

/// Ce que demandent les arguments de lancement.
enum Launch {
    static let stage = Stage()

    /// Capture demandée au lancement (`-shot nom`) : le jeu se met dans l'état voulu, figé et muet.
    static let shot: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    private static var opened = false

    static func start() {
        stage.feel.mute = shot != nil
        stage.feel.prepare()
    }

    /// Une fois la taille de l'écran connue : met en scène la capture, puis dit dans un fichier qu'elle est prête.
    static func open() {
        guard !opened, let shot else { return }
        opened = true
        let known = stage.pose(shot)
        later(1.5) { log("sonde.txt", "\(shot)\(known ? "" : " (inconnu)") : \(stage.state)") }
        if shot == "direct" {
            // On suit la partie, deux fois par seconde, pendant qu'on plie le simulateur.
            for i in 1...120 { later(Double(i) / 2) { log("suivi.txt", String(format: "%.1f s : ", Double(i) / 2) + stage.state) } }
        }
    }

    private static func later(_ s: Double, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: action)
    }

    private static func log(_ file: String, _ line: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(file)
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (before + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

struct RootView: View {
    let stage: Stage
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { outer in
            GeometryReader { full in
                let size = full.size
                let upright = size.height > size.width
                let long = max(size.width, size.height), short = max(1, min(size.width, size.height))
                let e = outer.safeAreaInsets
                ZStack {
                    Paint.glaze.color
                    if stage.closed {
                        ClosedPrompt()
                    } else {
                        // Le plateau est toujours dessiné couché ; si l'écran est debout, on le tourne d'un quart de tour.
                        Board(stage: stage,
                              layout: Layout(long: long, short: short, drawnHill: !stage.hasHinge),
                              sideInset: upright ? max(e.top, e.bottom) : max(e.leading, e.trailing),
                              bottomInset: upright ? e.trailing : e.bottom)
                            .rotationEffect(.degrees(upright ? -90 : 0))
                    }
                }
                .frame(width: size.width, height: size.height)
                .onChange(of: size, initial: true) { _, new in
                    let duo = Duo.fits(new)
                    stage.screenChanged(duo: duo, outer: duo && min(new.width, new.height) < 560)
                    stage.fit(Layout(long: max(new.width, new.height), short: max(1, min(new.width, new.height)), drawnHill: !stage.hasHinge))
                    Launch.open()
                }
            }
            .ignoresSafeArea()
        }
        .background(Paint.glaze.color.ignoresSafeArea())
        .onHinge { stage.hingeChanged($0) }
        .onChange(of: phase, initial: true) { _, new in stage.setActive(new == .active) }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

@main
struct SisyfoldApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() { Launch.start() }

    var body: some Scene {
        WindowGroup {
            RootView(stage: Launch.stage)
        }
    }
}

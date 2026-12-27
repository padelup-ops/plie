import SwiftUI
import UIKit

// Le point d'entrée. En temps normal : l'accueil. Les captures automatiques passent des arguments de lancement
// pour ouvrir un écran précis (`-shot`), coucher l'appli (`-orient couche`) ou lui faire rendre ses propres images
// d'essai (`-selftest`).

@main
struct KiaiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var dojo = Dojo()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if let names = Launch.selftest {
                    SelfTestView(names: names)
                } else {
                    RootView().onAppear { Launch.open(dojo) }
                }
            }
            .environmentObject(dojo)
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
            .onChange(of: phase) { _, now in dojo.setActive(now == .active) }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Les sens permis sont ceux du réglage de l'appli, sauf quand une capture demande l'appli couchée : le simulateur
    /// ne sait pas tourner l'appareil, c'est donc l'appli qui se présente dans ce sens.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if Launch.lying { return .landscapeRight }
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }
}

/// Ce que demandent les arguments de lancement.
enum Launch {
    /// `-orient couche` : l'appli se présente couchée, quel que soit le sens de l'appareil.
    static let lying = UserDefaults.standard.string(forKey: "orient") == "couche"
    /// Le système a-t-il couché l'appli comme demandé ? Il le fait sur iPhone, pas sur iPad ni sur iPhone Duo.
    static var turned: Bool {
        UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.interfaceOrientation.isLandscape == true }
    }
    /// `-selftest sonde,demo,mains` (ou `tout`).
    static let selftest: String? = UserDefaults.standard.string(forKey: "selftest")
    /// `-shot écran[:instant][+pli]` : `home`, `demo:22.5`, `panel`, `demo:59+pli`…
    private static let shot: String? = UserDefaults.standard.string(forKey: "shot")
    /// Un angle de charnière imposé (`+pli` : posé à demi ouvert), pour capturer cette disposition sans la manipuler.
    static let hinge: Double? = (shot ?? "").hasSuffix("+pli") ? 100 : nil
    private static var opened = false

    static func open(_ dojo: Dojo) {
        guard !opened, var route = shot else { return }
        opened = true
        if route.hasSuffix("+pli") { route.removeLast(4) }
        let parts = route.split(separator: ":")
        let screen = parts.first.map(String.init) ?? "home"
        let at = parts.count > 1 ? Double(parts[1]) : nil
        switch screen {
        case "demo":
            dojo.setMode(.demo)
            dojo.freezeAt = at ?? 4.3
        case "panel":
            dojo.setMode(.demo)
            dojo.freezeAt = at ?? 22.5
            dojo.panelOpen = true
        default:
            dojo.freezeAt = at ?? 22.5
        }
    }
}

/// L'écran montré pendant que l'appli rend ses images d'essai.
struct SelfTestView: View {
    @EnvironmentObject private var dojo: Dojo
    let names: String
    @State private var report = "Autotest en cours…"

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ink.ink.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 8) {
                Text("KIAI").font(Ink.display(44)).foregroundStyle(Ink.paper)
                Text(report).font(.system(size: 11, design: .monospaced)).foregroundStyle(Ink.paper)
            }
            .padding(16)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                report = SelfTest.run(names, dojo: dojo)
            }
        }
    }
}

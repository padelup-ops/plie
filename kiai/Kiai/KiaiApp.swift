import SwiftUI
import UIKit

// Le point d'entrée. En temps normal : l'accueil. Les captures automatiques passent des arguments de lancement
// pour ouvrir un écran précis (`-shot`) ou faire rendre à l'appli ses propres images d'essai (`-selftest`).

@main
struct KiaiApp: App {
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

/// Ce que demandent les arguments de lancement.
enum Launch {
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

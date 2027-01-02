import SwiftUI
import UIKit

// FOLDNAVY. Le jeu est la page web du dossier Web ; cette app la montre en plein écran et lui donne ce qu'une page
// ne peut pas savoir : l'angle de la charnière de l'iPhone Duo, la position de la tête du joueur, les vibrations.
// Des arguments de lancement servent aux captures automatiques : `-shot` ouvre une position précise, `-fold` impose un
// angle de charnière, `-intro` ouvre l'accueil de l'écran extérieur, `-check` la vérification de la pliure, `-orient tourne`
// dessine l'app tournée d'un quart de tour.

@main
struct FoldNavyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var host = GameHost()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            GameScreen(host: host)
                .ignoresSafeArea()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(.dark)
                .onChange(of: phase) { _, now in
                    host.setActive(now == .active)
                    host.setAway(now == .background)
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }
}

/// Ce que demandent les arguments de lancement.
enum Launch {
    /// `-shot pose`, `-shot combat`, `-shot fin`, `-shot pass` : une position fixe, pour les captures.
    static let shot: String? = UserDefaults.standard.string(forKey: "shot")
    /// `-fold 105` : un angle de charnière imposé, en degrés (le simulateur ne se plie pas à moitié).
    static let fold: Double? = UserDefaults.standard.string(forKey: "fold").flatMap { Double($0) }
    /// `-intro 2` : l'accueil de l'écran extérieur, ouvert à cette page (0 à 4), sur n'importe quel appareil.
    static let intro: Int? = UserDefaults.standard.string(forKey: "intro").flatMap { Int($0) }
    /// `-check 150` : la vérification de la pliure, comme si la charnière était à cet angle (le simulateur ne se plie pas à moitié).
    static let check: Double? = UserDefaults.standard.string(forKey: "check").flatMap { Double($0) }
    /// `-still 7` : pour les captures sur un Mac sans carte graphique. Après ce nombre de secondes la page garde son image,
    /// ne dessine plus, et l'app pose un fichier témoin dans ses caches (`foldnavy-still.txt`) que le script de capture attend.
    static let still: Double? = UserDefaults.standard.string(forKey: "still").flatMap { Double($0) }
    /// `-orient tourne` : l'app se dessine elle-même tournée d'un quart de tour. Le simulateur d'iPhone Duo reste couché,
    /// pliure verticale ; on obtient ainsi l'écran tel qu'il est quand l'appareil est posé, pliure horizontale.
    static let selfTurned = UserDefaults.standard.string(forKey: "orient") == "tourne"
}

struct GameScreen: View {
    let host: GameHost

    var body: some View {
        GeometryReader { geo in
            if Launch.selfTurned {
                let turned = CGSize(width: geo.size.height, height: geo.size.width)
                WebBoard(host: host)
                    .frame(width: turned.width, height: turned.height)
                    .rotationEffect(.degrees(90))
                    .frame(width: geo.size.width, height: geo.size.height)
            } else {
                WebBoard(host: host)
            }
        }
        .background(Color.black)
        .modifier(HingeReader { status, angle in host.setHinge(status, angle) })
    }
}

/// La vue web du jeu, telle quelle.
struct WebBoard: UIViewRepresentable {
    let host: GameHost

    func makeUIView(context: Context) -> UIView { host.webView }
    func updateUIView(_ view: UIView, context: Context) {}
}

/// Lit la charnière de l'iPhone Duo. Sur les autres appareils, et avec un Xcode plus ancien, ne fait rien.
private struct HingeReader: ViewModifier {
    let action: (String, Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                guard let hinge = context.hinge else { action("none", nil); return }
                let degrees = hinge.angle.degrees
                if hinge.status == .closed {
                    action("closed", 0)
                } else if hinge.status == .fullyOpen {
                    action("open", degrees)
                } else if hinge.status == .partiallyOpen {
                    action("partial", degrees)
                } else {
                    action("none", nil)
                }
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

import UIKit
import Capacitor

// Contrôleur racine de l'app : le pont Capacitor, plus les modules natifs propres à Carrure
// (l'achat du Pass, la charnière de l'iPhone Duo).
// Ils vivent dans la cible App (pas dans un paquet npm) : Capacitor ne les découvre donc pas tout seul,
// il faut les lui présenter ici, avant le chargement de la page.
class MainViewController: CAPBridgeViewController {

    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(CarrureStorePlugin())
        bridge?.registerPluginInstance(HingePlugin())
    }

    // Un iPhone classique reste droit : l'app y est dessinée pour une main, en hauteur.
    // L'iPhone Duo fermé peut aussi se tourner en largeur, pour le poser en tente pendant une séance.
    // Ouvert, son écran intérieur suit de toute façon l'appareil, quelle que soit cette réponse.
    // Info.plist autorise les trois orientations ; c'est ici qu'un iPhone classique est retenu en hauteur.
    override open var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return MainViewController.isDuoScreen(view.window?.bounds.size ?? view.bounds.size) ? .allButUpsideDown : .portrait
    }

    // Les deux écrans du Duo sont presque carrés (environ 466 × 678 et 669 × 951 points) ; un iPhone
    // classique est bien plus allongé. La même règle que dans public/js/display.js.
    static func isDuoScreen(_ size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        guard short > 0 else { return false }
        return short >= 430 && long / short < 1.75
    }
}

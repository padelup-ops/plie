import UIKit
import Capacitor

// Contrôleur racine de l'app : le pont Capacitor, plus les trois modules natifs propres au jeu.
// Ils vivent dans la cible App (pas dans un paquet npm) : Capacitor ne les découvre donc pas tout seul,
// il faut les lui présenter ici, avant le chargement de la page.
class MainViewController: CAPBridgeViewController {

    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(LumenStorePlugin())
        bridge?.registerPluginInstance(LumenARPlugin())
        bridge?.registerPluginInstance(LumenWatchPlugin())
    }
}

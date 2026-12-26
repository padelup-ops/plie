import UIKit
import Capacitor

// Contrôleur racine de l'app : le pont Capacitor, plus le module natif propre à Carrure (l'achat du Pass).
// Il vit dans la cible App (pas dans un paquet npm) : Capacitor ne le découvre donc pas tout seul,
// il faut le lui présenter ici, avant le chargement de la page.
class MainViewController: CAPBridgeViewController {

    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(CarrureStorePlugin())
    }
}

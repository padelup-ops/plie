// SAVEGIF : SaveGIF Pro, vu de partout. L'app vérifie l'achat auprès de l'App Store et écrit le résultat ici ;
// le clavier et les raccourcis le lisent. Ce fichier n'utilise que Foundation.
import Foundation

enum ProAccess {
    /// L'achat unique (non consommable) déclaré sur App Store Connect.
    static let productID = "com.padelup.savegif.pro"
    /// Créations Pro offertes avant l'achat (montage, sticker, Live Photo, taille cible).
    static let freeTries = 3

    /// Les réglages partagés par le groupe d'app ; sans lui (build non signé), ceux de l'app seule.
    private static var defaults: UserDefaults { UserDefaults(suiteName: AppGroup.id) ?? .standard }

    /// Pro débloqué, d'après la dernière vérification faite par l'app.
    static var unlocked: Bool {
        get { defaults.bool(forKey: "pro.unlocked") }
        set { defaults.set(newValue, forKey: "pro.unlocked") }
    }

    static var triesUsed: Int {
        get { defaults.integer(forKey: "pro.triesUsed") }
        set { defaults.set(newValue, forKey: "pro.triesUsed") }
    }

    static var lockedText: String {
        tr("This is part of SaveGIF Pro. Open SaveGIF to unlock it.",
           "Cette fonction fait partie de SaveGIF Pro. Ouvre SaveGIF pour la débloquer.")
    }
}

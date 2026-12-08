import CoreGraphics
import Foundation

// MARK: - Le rendu et le pli
//
// Quand la scène s'étend sur les deux moitiés d'un écran plié, chaque moitié est une fenêtre à part : elle a sa
// caméra, sa projection et sa zone de dessin. La limite entre les deux zones est le pli lui-même, là où le système
// le situe, et non le milieu de la vue. Les vues SceneKit (vue unique) et les zones de dessin Metal (deux images
// par œil) sont découpées par la même fonction : les deux chemins de rendu tombent sur la même ligne.
//
// Le pli ne change rien d'autre au rendu. En particulier, ce n'est pas une optique : les deux moitiés montrent la
// même scène vue du même œil (ou de la même paire d'yeux), jamais une image par œil.

/// Les zones de dessin d'une vue : celle du haut (le mur, ou l'écran entier) et, si le pli la traverse, celle du bas.
struct FoldViewports: Equatable {
    var upper: CGRect
    var lower: CGRect?
}

enum FoldAwareRenderer {
    /// Découpe une surface de `size` (en points ou en points d'image, peu importe) à la fraction `split` de sa
    /// hauteur, comptée depuis le haut. La limite tombe sur une unité entière : pas de ligne à cheval sur deux
    /// rangées de points. `nil` : une seule zone.
    static func viewports(size: CGSize, split: CGFloat?) -> FoldViewports {
        let full = CGRect(origin: .zero, size: size)
        guard let split, size.height >= 2 else { return FoldViewports(upper: full, lower: nil) }
        let top = max(1, min(size.height - 1, (size.height * max(0, min(1, split))).rounded()))
        return FoldViewports(upper: CGRect(x: 0, y: 0, width: size.width, height: top),
                             lower: CGRect(x: 0, y: top, width: size.width, height: size.height - top))
    }

    /// Combien de rendus SceneKit un même moteur de rendu peut avoir en attente dans des tampons de commandes pas
    /// encore terminés. Au-delà, SceneKit attend qu'un tampon se termine : s'il n'est pas encore envoyé, il attend
    /// pour toujours. Relevé sur le simulateur (pile d'appels d'une image restée noire) : le quatrième rendu d'un
    /// même tampon ne revenait jamais.
    static let rendersPerBuffer = 2
}

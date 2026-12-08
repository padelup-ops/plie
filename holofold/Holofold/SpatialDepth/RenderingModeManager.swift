import Foundation
import simd

// MARK: - Les modes de rendu

enum RenderMode: Int, CaseIterable, Identifiable {
    /// Une seule image, redessinée pour l'endroit où se trouve la tête. Fonctionne sur l'écran nu.
    case dynamic = 0
    /// Deux images indépendantes côte à côte : visionneuse à lentilles, téléviseur 3D, ou vision libre.
    case sideBySide = 1
    /// Les deux images mêlées en rouge et cyan : lunettes anaglyphes.
    case anaglyph = 2
    /// Les deux images entrelacées en colonnes pour un film lenticulaire ou une barrière de parallaxe posés sur
    /// l'écran, les colonnes suivant la position des yeux.
    case lenticular = 3

    var id: Int { rawValue }

    var isStereo: Bool { self != .dynamic }

    var name: String {
        switch self {
        case .dynamic: return T("Perspective dynamique", "Dynamic perspective")
        case .sideBySide: return T("Côte à côte", "Side by side")
        case .anaglyph: return T("Anaglyphe rouge-cyan", "Red-cyan anaglyph")
        case .lenticular: return T("Optique externe (film lenticulaire)", "External optics (lenticular film)")
        }
    }

    /// Ce qu'il faut avoir entre l'écran et les yeux pour que ce mode donne du relief.
    var needs: String {
        switch self {
        case .dynamic:
            return T("Rien : l'image est redessinée pour l'endroit où se trouve votre tête. Les deux yeux voient la même image ; ce n'est pas de la stéréoscopie.",
                     "Nothing: the picture is redrawn for where your head is. Both eyes see the same picture; this is not stereoscopy.")
        case .sideBySide:
            return T("Une visionneuse à deux lentilles, un téléviseur 3D, ou la vision libre (parallèle ou croisée). Chaque œil reçoit sa propre image.",
                     "A two-lens viewer, a 3D television, or free viewing (parallel or cross-eyed). Each eye gets its own picture.")
        case .anaglyph:
            return T("Des lunettes rouge-cyan (rouge à gauche). Chaque œil reçoit sa propre image, et la perspective continue de suivre votre tête.",
                     "Red-cyan glasses (red on the left). Each eye gets its own picture, and the perspective keeps following your head.")
        case .lenticular:
            return T("Un film lenticulaire ou une barrière de parallaxe posés sur l'écran. Sans cet accessoire, l'image est double. Mode expérimental : il n'a pas pu être essayé sur un vrai film.",
                     "A lenticular film or a parallax barrier laid on the screen. Without this accessory the picture is doubled. Experimental mode: it could not be tried on a real film.")
        }
    }
}

/// Les réglages propres à la sortie en deux images.
struct StereoOptions: Equatable {
    var mode = RenderMode.dynamic
    /// Échange les deux images : vision croisée, ou lunettes montées à l'envers.
    var swapEyes = false
    /// Côte à côte : 0, deux fenêtres aux bonnes proportions (visionneuse, vision libre) ; 1, deux images
    /// comprimées de moitié en largeur (téléviseur 3D).
    var sbsFormat = 0
    /// Côte à côte : de combien écarter (ou rapprocher) les centres des deux images, en mètres.
    var sbsSeparation: Float = 0
    /// Anaglyphe : 0, couleurs (matrices de Dubois) ; 1, gris.
    var anaglyph = 0
    /// Film lenticulaire : le pas des lentilles en mètres, leur distance aux points de l'écran, et un décalage de pose.
    var lensPitch: Float = 0.0254 / 60
    var lensGap: Float = 0.0005
    var lensPhase: Float = 0
}

enum RenderingModeManager {
    struct Verdict: Equatable {
        /// Le mode réellement utilisé.
        var mode: RenderMode
        /// Pourquoi ce n'est pas celui qui était demandé, s'il a fallu en changer.
        var reason: String?
    }

    /// Le mode à utiliser, étant donné ce que l'appareil sait faire et comment il est tenu.
    static func resolve(requested: RenderMode, folded: Bool, metal: Bool) -> Verdict {
        guard requested.isStereo else { return Verdict(mode: .dynamic, reason: nil) }
        if !metal {
            return Verdict(mode: .dynamic, reason: T("Metal n'est pas disponible sur cet appareil : seul le mode Perspective dynamique est possible.",
                                                     "Metal is not available on this device: only the Dynamic perspective mode is possible."))
        }
        if folded, requested == .sideBySide {
            return Verdict(mode: .dynamic, reason: T("Deux images côte à côte n'ont pas de sens sur un écran plié : dépliez l'appareil, ou choisissez l'anaglyphe.",
                                                     "Two side-by-side pictures make no sense on a folded screen: unfold the device, or choose the anaglyph."))
        }
        return Verdict(mode: requested, reason: nil)
    }

    /// Vrai quand l'écran montre deux fenêtres deux fois moins larges que lui.
    static func halvesWindow(_ options: StereoOptions) -> Bool {
        options.mode == .sideBySide && options.sbsFormat == 0
    }
}

extension StereoOptions {
    init(tuning: Tuning, mode: RenderMode) {
        self.init(mode: mode, swapEyes: tuning.swapEyes, sbsFormat: tuning.sbsFormat,
                  sbsSeparation: max(-0.03, min(0.03, tuning.sbsSeparation)), anaglyph: tuning.anaglyph,
                  lensPitch: 0.0254 / max(10, min(400, tuning.lensLPI)),
                  lensGap: max(0.0001, min(0.005, tuning.lensGap)), lensPhase: tuning.lensPhase)
    }
}

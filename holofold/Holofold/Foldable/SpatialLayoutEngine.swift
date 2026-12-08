import CoreGraphics
import UIKit

// MARK: - La mise en page du studio
//
// Où vont la scène 3D et les commandes, selon l'écran en service et la façon dont l'appareil est tenu. Tout est
// calculé à partir de la taille réelle de la fenêtre et des zones que le système réserve : aucune dimension
// d'écran n'est écrite en dur, et rien d'important n'est placé sur le pli.
//
// - Écran extérieur, ou appareil sans charnière : la scène en plein écran, les commandes par-dessus.
// - Écran intérieur ouvert à plat : la scène en grand, un panneau de commandes sur le côté, que l'on peut cacher.
// - À moitié plié, pli horizontal : panneau caché, l'objet tient dans le coin, à cheval sur le pli ; panneau
//   montré, la scène occupe la moitié relevée et les commandes la moitié posée. Dans le coin à points, la moitié
//   posée porte le demi-cercle qui tourne l'objet : les commandes passent sur la moitié relevée.
// - À moitié plié, pli vertical : la scène d'un côté du pli, les commandes de l'autre.

struct SpatialPlan: Equatable {
    enum Kind: String, Equatable {
        /// La scène occupe sa zone entière ; les commandes passent par-dessus et s'effacent seules.
        case overlay
        /// La scène d'un côté, le panneau de commandes de l'autre.
        case side
    }

    var kind = Kind.overlay
    /// Où va la vue 3D, bord à bord.
    var stage = CGRect.zero
    /// Où va le panneau de commandes, s'il y en a un.
    var panel: CGRect?
    /// Où les commandes posées par-dessus la scène ont le droit d'aller : hors des marges du système et du pli.
    var controls = CGRect.zero
    /// La bande du pli, à laisser libre de tout ce qui se touche.
    var band: CGRect?
    /// Cette configuration permet-elle un panneau de commandes à côté de la scène ?
    var panelAvailable = false
    /// Le panneau est sous la scène (et non à côté).
    var panelBelow = false
}

enum SpatialLayoutEngine {
    /// En dessous de cette taille, un panneau de commandes n'est pas utilisable : on garde les commandes par-dessus.
    static let smallestPanel: CGFloat = 220

    /// La part de la fenêtre donnée au panneau quand l'écran est à plat, bornée pour rester lisible sans manger la scène.
    static func panelExtent(along length: CGFloat) -> CGFloat {
        max(280, min(380, length * 0.36))
    }

    /// - `wantsPanel` : le spectateur veut le panneau de commandes à côté de la scène.
    /// - `side` : pli vertical, de quel côté va la scène : 0 automatique, 1 à gauche, 2 à droite.
    /// - `dial` : dans le coin, la moitié posée porte le demi-cercle qui tourne l'objet ; elle doit rester libre.
    static func plan(surface: FoldSurface, state: FoldState, wantsPanel: Bool, side: Int, dial: Bool = false) -> SpatialPlan {
        let full = CGRect(origin: .zero, size: surface.size)
        let safe = full.inset(by: surface.safeArea)
        var plan = SpatialPlan(kind: .overlay, stage: full, panel: nil, controls: safe, band: nil, panelAvailable: false, panelBelow: false)
        guard state.role == .inner, full.width > 1, full.height > 1 else { return plan }

        switch state.posture {
        case .open:
            plan.panelAvailable = true
            guard wantsPanel else { return plan }
            if full.width > full.height {
                let w = panelExtent(along: full.width)
                guard full.width - w >= smallestPanel else { return plan }
                plan.stage = CGRect(x: 0, y: 0, width: full.width - w, height: full.height)
                plan.panel = CGRect(x: full.width - w, y: 0, width: w, height: full.height).intersection(safe)
            } else {
                let h = panelExtent(along: full.height)
                guard full.height - h >= smallestPanel else { return plan }
                plan.stage = CGRect(x: 0, y: 0, width: full.width, height: full.height - h)
                plan.panel = CGRect(x: 0, y: full.height - h, width: full.width, height: h).intersection(safe)
                plan.panelBelow = true
            }
            plan.kind = .side
            plan.controls = plan.stage.intersection(safe)

        case .laptop:
            guard let fold = state.fold else { return plan }
            plan.band = CGRect(x: 0, y: fold.band.lowerBound, width: full.width, height: fold.band.upperBound - fold.band.lowerBound)
            let below = CGRect(x: 0, y: fold.band.upperBound, width: full.width, height: full.maxY - fold.band.upperBound).intersection(safe)
            let above = CGRect(x: 0, y: 0, width: full.width, height: fold.position)
            let roomy = below.height >= smallestPanel && above.height >= smallestPanel
            plan.panelAvailable = roomy
            if wantsPanel, roomy {
                // La scène sur la moitié relevée, les commandes sur la moitié posée.
                plan.kind = .side
                plan.stage = above
                plan.panel = below
                plan.panelBelow = true
                plan.controls = CGRect(x: 0, y: 0, width: full.width, height: fold.band.lowerBound).intersection(safe)
            } else {
                // La scène sur les deux moitiés ; les commandes restent sous le pli, sur la moitié posée. Si
                // elle est trop petite pour elles, elles vont sur l'autre moitié : jamais sur la bande du pli.
                let aboveClear = CGRect(x: 0, y: 0, width: full.width, height: fold.band.lowerBound).intersection(safe)
                plan.controls = below.height >= 160 || below.height >= aboveClear.height ? below : aboveClear
                // Dans le coin à points, le doigt tourne l'objet sur la moitié posée : les commandes vont sur
                // la moitié relevée, si elle est assez haute pour elles.
                if dial, state.holographic, aboveClear.height >= 160 { plan.controls = aboveClear }
            }

        case .book:
            guard let fold = state.fold else { return plan }
            plan.band = CGRect(x: fold.band.lowerBound, y: 0, width: fold.band.upperBound - fold.band.lowerBound, height: full.height)
            let left = CGRect(x: 0, y: 0, width: fold.position, height: full.height)
            let right = CGRect(x: fold.position, y: 0, width: full.maxX - fold.position, height: full.height)
            let leftClear = CGRect(x: 0, y: 0, width: fold.band.lowerBound, height: full.height).intersection(safe)
            let rightClear = CGRect(x: fold.band.upperBound, y: 0, width: full.maxX - fold.band.upperBound, height: full.height).intersection(safe)
            guard leftClear.width >= smallestPanel, rightClear.width >= smallestPanel else {
                // Une des deux moitiés est trop étroite pour porter la scène ou les commandes : la scène garde
                // la fenêtre, et ce qui se touche va du côté le plus large, hors de la bande du pli.
                plan.controls = leftClear.width >= rightClear.width ? leftClear : rightClear
                return plan
            }
            // La scène va du côté de l'objectif quand le système dit où il est ; sinon à gauche, et le spectateur
            // peut changer de côté.
            let onLeft = side == 1 || (side == 0 && state.occludedSide <= 0)
            plan.panelAvailable = true
            plan.stage = onLeft ? left : right
            let other = onLeft ? rightClear : leftClear
            if wantsPanel {
                plan.kind = .side
                plan.panel = other
                plan.controls = onLeft ? leftClear : rightClear
            } else {
                plan.controls = other
            }

        default:
            break
        }
        return plan
    }
}

import CoreGraphics
import SwiftUI
import UIKit

// MARK: - La mise en page
//
// L'app ne montre sa scène que dans une posture : l'iPhone Duo plié en équerre et posé comme un petit ordinateur,
// une moitié à plat, l'autre relevée. L'objet tient alors debout dans le coin, à cheval sur le pli. Dans toute
// autre situation (appareil sans charnière, appareil fermé, ouvert à plat, tenu comme un livre), une consigne
// prend la place de la scène et dit quoi faire.
//
// Tout est calculé à partir de la taille réelle de la fenêtre et des zones que le système réserve : aucune
// dimension d'écran n'est écrite en dur, et rien de ce qui se lit ou se touche n'est placé sur le pli.

/// Ce qui empêche de montrer la scène.
enum FoldGate: String, Equatable {
    /// Rien : l'appareil est plié en équerre, la scène est montrée.
    case none
    /// L'appareil n'a pas de charnière : ce n'est pas un iPhone Duo.
    case noHinge
    /// L'appareil est fermé : la fenêtre est sur l'écran extérieur.
    case closed
    /// L'écran intérieur est ouvert à plat, ou plié trop peu ou trop fort pour que l'objet tienne dans le coin.
    case fold
    /// L'appareil est à moitié plié mais tenu comme un livre, le pli à la verticale.
    case turn
}

struct SpatialPlan: Equatable {
    var gate = FoldGate.none
    /// Où va la vue 3D, bord à bord.
    var stage = CGRect.zero
    /// La moitié relevée, hors des marges du système et du pli : le réglage du pli et l'accueil s'y posent.
    var controls = CGRect.zero
    /// Où va la consigne quand la scène n'est pas montrée : hors des marges du système, d'un seul côté du pli.
    var notice = CGRect.zero
    /// La bande du pli, à laisser libre de tout ce qui se touche.
    var band: CGRect?
    /// La moitié à plat, hors des marges du système et du pli : le nom de l'objet et la barre de commandes y sont
    /// posés, tout en bas, là où la main arrive sans faire basculer l'appareil. Le reste de cette moitié est
    /// libre : le doigt y tourne l'objet.
    var deck = CGRect.zero
}

enum SpatialLayoutEngine {
    /// En dessous de cette hauteur, la moitié relevée ne peut pas porter les commandes : elles vont sur l'autre.
    static let smallestControls: CGFloat = 160

    /// Ce qui empêche de montrer la scène dans cet état de l'appareil, pour une fenêtre de cette taille.
    static func gate(state: FoldState, size: CGSize) -> FoldGate {
        guard state.hinge != .absent else { return .noHinge }
        guard state.role == .inner, state.posture != .closed else { return .closed }
        if state.posture == .book { return .turn }
        guard state.posture == .laptop else { return .fold }
        // Plié, le pli à l'horizontale : encore faut-il que l'angle laisse l'objet tenir debout et que le pli
        // traverse bien la fenêtre.
        let stage = FoldGeometryEngine.stage(frame: CGRect(origin: .zero, size: size), in: size, state: state)
        return stage.split != nil ? .none : .fold
    }

    static func plan(surface: FoldSurface, state: FoldState) -> SpatialPlan {
        let full = CGRect(origin: .zero, size: surface.size)
        let safe = full.inset(by: surface.safeArea)
        var plan = SpatialPlan(gate: gate(state: state, size: surface.size), stage: full, controls: safe, notice: safe, band: nil, deck: safe)
        guard state.role == .inner, let fold = state.fold, full.width > 1, full.height > 1 else { return plan }

        // Les deux côtés du pli, hors de sa bande et hors des marges du système.
        let before: CGRect, after: CGRect
        if fold.axis == .horizontal {
            plan.band = CGRect(x: 0, y: fold.band.lowerBound, width: full.width, height: fold.band.upperBound - fold.band.lowerBound)
            before = CGRect(x: 0, y: 0, width: full.width, height: fold.band.lowerBound).intersection(safe)
            after = CGRect(x: 0, y: fold.band.upperBound, width: full.width, height: full.maxY - fold.band.upperBound).intersection(safe)
        } else {
            plan.band = CGRect(x: fold.band.lowerBound, y: 0, width: fold.band.upperBound - fold.band.lowerBound, height: full.height)
            before = CGRect(x: 0, y: 0, width: fold.band.lowerBound, height: full.height).intersection(safe)
            after = CGRect(x: fold.band.upperBound, y: 0, width: full.maxX - fold.band.upperBound, height: full.height).intersection(safe)
        }
        // La consigne tient d'un seul côté du pli : le premier (en haut, ou à gauche), sauf s'il est le plus petit.
        let first = fold.axis == .horizontal ? before.height : before.width
        let second = fold.axis == .horizontal ? after.height : after.width
        plan.notice = first >= second * 0.8 ? before : after
        if plan.gate == .none {
            // Le réglage du pli sur la moitié relevée, si elle est assez haute pour lui ; les commandes sur la
            // moitié à plat.
            plan.controls = before.height >= smallestControls || before.height >= after.height ? before : after
            plan.deck = after
        } else {
            plan.controls = plan.notice
            plan.deck = plan.notice
        }
        return plan
    }
}

extension View {
    /// Pose la vue dans ce rectangle de la fenêtre (origine en haut à gauche).
    func placed(in rect: CGRect) -> some View {
        let r = rect.isNull || rect.isInfinite ? CGRect.zero : rect
        return frame(width: max(0, r.width), height: max(0, r.height))
            .position(x: r.midX, y: r.midY)
    }
}

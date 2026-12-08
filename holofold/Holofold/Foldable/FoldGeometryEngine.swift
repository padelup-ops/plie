import CoreGraphics
import UIKit
import simd

// MARK: - La géométrie du pli
//
// Ce que l'app sait du pli vient de deux sources publiques, et d'elles seules :
// - la charnière (`onHingeChange`) : fermée, à moitié ouverte ou ouverte à fond, et un angle dont le système ne
//   garantit ni la cadence ni la précision ;
// - les zones réservées de la fenêtre (`reservedRegions`) : la zone de séparation dit où le pli traverse
//   l'interface, les zones masquées disent où un élément (objectif, encoche) cache l'écran.
// Aucun capteur d'angle privé n'est lu, et quand une information manque, le code le dit (`measured`) au lieu de
// l'inventer.
//
// Le pli est une limite de mise en page et un angle entre deux moitiés d'écran. Ce n'est pas une optique : il ne
// sépare pas les images de l'œil gauche et de l'œil droit.

/// Une zone réservée de la fenêtre, en points, dans le repère de la fenêtre (origine en haut à gauche).
struct ReservedZone: Equatable {
    /// La zone, marges comprises.
    var frame: CGRect
    /// Les marges ajoutées autour de la zone pour tenir à l'écart ce qui se touche.
    var margins = UIEdgeInsets.zero
    var active = true
}

/// La fenêtre de l'app telle que le système la décrit à cet instant.
struct FoldSurface: Equatable {
    var size = CGSize.zero
    var safeArea = UIEdgeInsets.zero
    /// La zone de séparation (le pli), active ou non.
    var division: ReservedZone?
    /// Les zones masquées par un élément de l'appareil.
    var occlusions: [ReservedZone] = []
}

enum FoldAxis: String, Equatable {
    /// Le pli va de gauche à droite : une moitié en haut, une en bas.
    case horizontal
    /// Le pli va de haut en bas : une moitié à gauche, une à droite.
    case vertical
}

/// Le pli dans la fenêtre.
struct FoldLine: Equatable {
    var axis: FoldAxis
    /// Où il passe : une hauteur (pli horizontal) ou une abscisse (pli vertical), en points.
    var position: CGFloat
    /// La bande à laisser libre de tout ce qui se touche, le long du même axe.
    var band: ClosedRange<CGFloat>
    /// Vrai quand le système dit que la séparation est en vigueur (appareil à moitié plié).
    var active: Bool
    /// Vrai : la position vient d'une zone de séparation donnée par le système. Faux : elle est supposée au milieu.
    var measured: Bool
}

/// L'état de l'appareil pliable, tel qu'il compte pour la mise en page. Il ne change que par paliers : l'angle
/// exact de la charnière n'en fait pas partie.
struct FoldState: Equatable {
    var hinge = HingeStatus.absent
    var role = DisplayRole.single
    var posture = FoldPosture.single
    var fold: FoldLine?
    /// Pli horizontal, et un angle où l'objet peut tenir debout dans le coin.
    var holographic = false
    /// De quel côté du pli le système signale une zone masquée (souvent l'objectif) : -1 avant le pli (en haut ou à
    /// gauche), +1 après, 0 s'il n'en signale pas.
    var occludedSide = 0
}

/// Où est l'objectif qui suit le visage par rapport aux deux moitiés de l'écran, et d'où on le tient.
struct LensPlacement: Equatable {
    enum Basis: String, Equatable {
        /// Le système signale une zone masquée (le boîtier de l'objectif) d'un côté du pli.
        case system
        /// La place relevée sur un appareil réel de ce modèle.
        case device
        /// Le réglage du spectateur.
        case manual
    }

    /// Le côté du pli : -1 avant (en haut ou à gauche), +1 après, 0 quand c'est le réglage du spectateur qui décide.
    var side = 0
    /// Pli horizontal : l'objectif est sur la moitié du haut, celle qui est relevée.
    var onWall = false
    /// Pli vertical : l'objectif est sur l'autre moitié que celle qui montre la scène.
    var across = false
    var basis = Basis.manual
}

/// Ce que le pli fait à la vue qui montre la scène.
struct StageFold: Equatable {
    enum Edge: String, Equatable {
        case bottom, left, right
    }

    /// Le pli traverse la scène à cette fraction de sa hauteur, comptée depuis le haut : la scène s'étend sur les
    /// deux moitiés.
    var split: CGFloat?
    /// La scène n'occupe qu'une moitié : le pli longe ce bord.
    var edge: Edge?
    /// La profondeur de l'autre moitié, du pli à son bord, en points.
    var adjacent: CGFloat = 0
}

/// La caméra qui suit le visage n'est pas sur la moitié qui montre la scène, mais sur l'autre, repliée vers le
/// spectateur. Ses mesures doivent tourner autour du pli avant de servir.
struct CameraRelay: Equatable {
    /// Le bord de la scène que longe le pli.
    var edge: StageFold.Edge
    /// De combien l'autre moitié est repliée vers le spectateur, en radians (0 : à plat, dans le même plan).
    var fold: Float
    /// La profondeur de l'autre moitié, du pli à son bord, en mètres. L'objectif est supposé en son milieu.
    var depth: Float
}

enum FoldGeometryEngine {
    /// Entre ces deux angles, un appareil à moitié plié tient debout comme un petit ordinateur.
    static let standing: ClosedRange<Double> = 40...150

    // MARK: Le pli et la posture

    /// Le pli dans la fenêtre, s'il y en a un.
    /// - `assume` : si le système ne donne pas de zone de séparation, peut-on supposer le pli au milieu de la
    ///   fenêtre ? Ce n'est vrai que d'une fenêtre qui occupe toute la dalle.
    static func foldLine(surface: FoldSurface, hinge: HingeReading, assume: Bool = true) -> FoldLine? {
        if let zone = surface.division, zone.frame.width > 0 || zone.frame.height > 0 {
            let core = zone.frame.inset(by: zone.margins)
            if zone.frame.width >= zone.frame.height {
                return FoldLine(axis: .horizontal, position: core.midY, band: zone.frame.minY...zone.frame.maxY,
                                active: zone.active, measured: true)
            }
            return FoldLine(axis: .vertical, position: core.midX, band: zone.frame.minX...zone.frame.maxX,
                            active: zone.active, measured: true)
        }
        // Le système ne donne pas de zone de séparation. Si la charnière est ouverte, on suppose le pli au milieu,
        // parallèle au petit côté, et on le dit.
        guard assume, hinge.status == .partiallyOpen || hinge.status == .fullyOpen,
              surface.size.width > 1, surface.size.height > 1 else { return nil }
        let active = hinge.status == .partiallyOpen
        if surface.size.height >= surface.size.width {
            let y = surface.size.height / 2
            return FoldLine(axis: .horizontal, position: y, band: y...y, active: active, measured: false)
        }
        let x = surface.size.width / 2
        return FoldLine(axis: .vertical, position: x, band: x...x, active: active, measured: false)
    }

    /// Sur quel écran la fenêtre se trouve. La taille de la fenêtre comparée à celle des dalles connues est la
    /// preuve la plus directe ; à défaut, un appareil fermé ne montre que son écran extérieur.
    static func role(hinge: HingeReading, size: CGSize, panels: [DisplayPanel]) -> DisplayRole {
        guard hinge.present else { return .single }
        if let match = panels.first(where: { $0.fits(size) }) { return match.role }
        return hinge.status == .closed ? .outer : .inner
    }

    /// L'état de l'appareil, d'après la charnière et la fenêtre.
    static func state(hinge: HingeReading, surface: FoldSurface, panels: [DisplayPanel]) -> FoldState {
        var state = FoldState()
        state.hinge = hinge.status
        guard hinge.present else { return state }
        state.role = role(hinge: hinge, size: surface.size, panels: panels)
        guard state.role == .inner else {
            // L'écran extérieur n'est pas traversé par la charnière.
            state.posture = hinge.status == .closed ? .closed : .open
            return state
        }
        // Sans zone de séparation, le pli n'est supposé au milieu que si la fenêtre occupe toute la dalle intérieure
        // (ou si les dalles de l'appareil ne sont pas connues) : dans une fenêtre partielle, rien ne dit où il passe.
        let whole = panels.isEmpty || panels.contains { $0.role == .inner && $0.fits(surface.size) }
        state.fold = foldLine(surface: surface, hinge: hinge, assume: whole)
        switch hinge.status {
        case .closed:
            state.posture = .closed
        case .partiallyOpen:
            if let fold = state.fold {
                state.posture = fold.axis == .vertical ? .book : .laptop
            } else {
                state.posture = .open
            }
        default:
            state.posture = .open
        }
        state.holographic = state.posture == .laptop && hinge.degrees > standing.lowerBound && hinge.degrees < standing.upperBound
        if let fold = state.fold, let zone = surface.occlusions.first(where: { $0.active }) {
            let at = fold.axis == .horizontal ? zone.frame.midY : zone.frame.midX
            state.occludedSide = at < fold.position ? -1 : 1
        }
        return state
    }

    // MARK: La scène et le pli

    /// Ce que le pli fait à une vue qui occupe `frame` dans une fenêtre de taille `size`.
    static func stage(frame: CGRect, in size: CGSize, state: FoldState) -> StageFold {
        guard state.role == .inner, let fold = state.fold, frame.width > 1, frame.height > 1 else { return StageFold() }
        let slack: CGFloat = 24
        switch state.posture {
        case .laptop:
            if fold.position > frame.minY + slack, fold.position < frame.maxY - slack {
                // Le pli traverse la vue : la scène tient dans le coin, si l'angle s'y prête et si chaque
                // moitié garde au moins un dixième de la hauteur (en dessous, l'objet n'y tiendrait pas).
                let fraction = (fold.position - frame.minY) / frame.height
                guard state.holographic, fraction >= 0.1, fraction <= 0.9 else { return StageFold() }
                return StageFold(split: fraction, edge: nil, adjacent: 0)
            }
            if frame.maxY <= fold.position + slack {
                return StageFold(split: nil, edge: .bottom, adjacent: max(0, size.height - fold.position))
            }
            return StageFold()
        case .book:
            if frame.maxX <= fold.position + slack {
                return StageFold(split: nil, edge: .right, adjacent: max(0, size.width - fold.position))
            }
            if frame.minX >= fold.position - slack {
                return StageFold(split: nil, edge: .left, adjacent: max(0, fold.position))
            }
            return StageFold()
        default:
            return StageFold()
        }
    }

    /// L'angle de la charnière utilisé pour le calcul, correction du spectateur comprise, en degrés.
    static func opening(hinge: Double, trim: Float) -> Float {
        max(50, min(150, Float(hinge) + trim))
    }

    /// Les écrans tels que la scène les voit, en mètres.
    /// - `halved` : vrai quand l'écran montre deux images côte à côte, chacune étant une fenêtre deux fois moins large.
    /// - `objectSize` : la taille imposée à l'objet (0 : au mieux pour cette fenêtre).
    static func layout(_ g: ScreenGeometry, stage: StageFold, hinge: Double?, hingeTrim: Float, halved: Bool, objectSize: Float) -> Layout {
        let w = g.size.x, h = g.size.y
        if let split = stage.split, let hinge {
            let top = h * Float(max(0.1, min(0.9, split)))
            let open = opening(hinge: hinge, trim: hingeTrim)
            return Layout(width: w, wallHeight: top, floorDepth: h - top, lift: (180 - open) * .pi / 180, objectSize: objectSize)
        }
        return Layout(width: halved ? w / 2 : w, wallHeight: h, floorDepth: 0, lift: .pi / 2, objectSize: objectSize)
    }

    // MARK: De quel côté du pli est l'objectif

    /// Un point relevé sur la fenêtre tenue en portrait (fractions, origine en haut à gauche), ramené à la fenêtre
    /// telle qu'elle est tenue. Hors du portrait, c'est une déduction par quarts de tour, pas un relevé.
    static func turned(_ portrait: CGPoint, to orientation: UIInterfaceOrientation) -> CGPoint {
        switch orientation {
        case .portraitUpsideDown: return CGPoint(x: 1 - portrait.x, y: 1 - portrait.y)
        // Le haut de l'appareil est à droite : son bord gauche est en haut.
        case .landscapeLeft: return CGPoint(x: 1 - portrait.y, y: portrait.x)
        // Le haut de l'appareil est à gauche : son bord gauche est en bas.
        case .landscapeRight: return CGPoint(x: portrait.y, y: 1 - portrait.x)
        default: return portrait
        }
    }

    /// De quel côté du pli tombe l'objectif d'après sa place relevée sur ce modèle : -1 avant le pli (en haut ou à
    /// gauche), +1 après, 0 si l'on ne sait pas.
    static func observedSide(lens: CGPoint?, fold: FoldLine?, size: CGSize, orientation: UIInterfaceOrientation) -> Int {
        guard let lens, let fold, size.width > 1, size.height > 1 else { return 0 }
        let at = turned(lens, to: orientation)
        let along = fold.axis == .horizontal ? at.y * size.height : at.x * size.width
        return along < fold.position ? -1 : 1
    }

    /// La place relevée de l'objectif par rapport au centre de la vue qui montre la scène, en mètres (x vers la
    /// droite, y vers le haut). Elle remplace la place nominale d'un iPhone (en haut, au milieu) quand on la connaît.
    /// - `frame` : la vue dans la fenêtre, en points.
    static func observedMount(lens: CGPoint, window: CGSize, frame: CGRect, orientation: UIInterfaceOrientation,
                              pointsPerMeter: Float) -> SIMD2<Float>? {
        guard window.width > 1, window.height > 1, pointsPerMeter > 0 else { return nil }
        let at = turned(lens, to: orientation)
        return SIMD2<Float>(Float(at.x * window.width - frame.midX), Float(frame.midY - at.y * window.height)) / pointsPerMeter
    }

    /// Où est l'objectif par rapport à la scène. Dans l'ordre : ce que le système signale (une zone masquée d'un
    /// côté du pli), sinon la place relevée sur un appareil réel de ce modèle, sinon le réglage du spectateur.
    /// - `observed` : le côté relevé sur ce modèle (0 : inconnu) ;
    /// - `automatic` : faux, le spectateur a pris la main et ses deux réglages décident.
    static func lens(state: FoldState, stage: StageFold, observed: Int, automatic: Bool,
                     manualOnWall: Bool, manualAcross: Bool) -> LensPlacement {
        let side = state.occludedSide != 0 ? state.occludedSide : observed
        guard automatic, side != 0 else {
            return LensPlacement(side: 0, onWall: manualOnWall, across: manualAcross, basis: .manual)
        }
        // Pli vertical : la scène est à gauche du pli quand l'autre moitié est à sa droite, et l'inverse.
        var across = false
        switch stage.edge {
        case .right: across = side > 0
        case .left: across = side < 0
        default: break
        }
        return LensPlacement(side: side, onWall: side < 0, across: across, basis: state.occludedSide != 0 ? .system : .device)
    }

    // MARK: La caméra sur l'autre moitié

    /// Le relais à appliquer aux mesures du visage, si l'objectif n'est pas sur la moitié qui montre la scène.
    /// - `cameraOnWall` : pli horizontal, l'objectif est sur la moitié relevée (celle de la scène).
    /// - `cameraAcross` : pli vertical, l'objectif est sur l'autre moitié.
    static func relay(stage: StageFold, hinge: Double?, hingeTrim: Float, pointsPerMeter: Float,
                      cameraOnWall: Bool, cameraAcross: Bool) -> CameraRelay? {
        guard let edge = stage.edge, let hinge, stage.adjacent > 1, pointsPerMeter > 0 else { return nil }
        let across = edge == .bottom ? !cameraOnWall : cameraAcross
        guard across else { return nil }
        let open = max(30, min(180, Float(hinge) + hingeTrim))
        return CameraRelay(edge: edge, fold: (180 - open) * .pi / 180, depth: Float(stage.adjacent) / pointsPerMeter)
    }

    /// Les trois axes du repère de l'objectif et sa place, exprimés dans le repère de la moitié qui montre la
    /// scène (origine au centre de cette moitié, x vers la droite, y vers le haut, z vers le spectateur).
    static func pose(_ relay: CameraRelay, stage size: SIMD2<Float>) -> CameraPose {
        let s = sin(relay.fold), c = cos(relay.fold)
        switch relay.edge {
        case .bottom:
            // L'autre moitié part du bord du bas et revient vers le spectateur. Le haut de son image pointe vers le pli.
            let away = SIMD3<Float>(0, -c, s)
            return CameraPose(origin: SIMD3<Float>(0, -size.y / 2, 0) + away * (relay.depth / 2),
                              right: SIMD3<Float>(1, 0, 0), up: -away, out: SIMD3<Float>(0, s, c))
        case .left:
            let away = SIMD3<Float>(-c, 0, s)
            return CameraPose(origin: SIMD3<Float>(-size.x / 2, 0, 0) + away * (relay.depth / 2),
                              right: -away, up: SIMD3<Float>(0, 1, 0), out: SIMD3<Float>(s, 0, c))
        case .right:
            let away = SIMD3<Float>(c, 0, s)
            return CameraPose(origin: SIMD3<Float>(size.x / 2, 0, 0) + away * (relay.depth / 2),
                              right: away, up: SIMD3<Float>(0, 1, 0), out: SIMD3<Float>(-s, 0, c))
        }
    }

    // MARK: La taille de l'objet

    /// La taille à donner à l'objet sur un appareil pliable, pour qu'il garde la même taille réelle sur l'écran
    /// extérieur, sur l'écran intérieur à plat et sur l'écran intérieur à moitié plié : la plus petite de celles
    /// que chacune de ces fenêtres choisirait seule. 0 : pas d'appareil pliable connu, chaque fenêtre décide.
    static func objectSize(panels: [DisplayPanel], frame: Float = 0.003) -> Float {
        guard !panels.isEmpty else { return 0 }
        var smallest = Float.greatestFiniteMagnitude
        for panel in panels {
            let short = panel.meters.x, long = panel.meters.y
            // La dalle entière, tenue en hauteur.
            smallest = min(smallest, Layout(width: short, wallHeight: long, floorDepth: 0, lift: .pi / 2).fittedObjectSize(frame: frame))
            guard panel.role == .inner else { continue }
            // À moitié pliée : l'objet dans le coin, puis une seule moitié tenue comme un livre.
            smallest = min(smallest, Layout(width: short, wallHeight: long / 2, floorDepth: long / 2, lift: .pi / 2).fittedObjectSize(frame: frame))
            smallest = min(smallest, Layout(width: long / 2, wallHeight: short, floorDepth: 0, lift: .pi / 2).fittedObjectSize(frame: frame))
        }
        return smallest
    }
}

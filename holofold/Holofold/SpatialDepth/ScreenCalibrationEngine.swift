import UIKit
import simd

// MARK: - La taille réelle de l'écran
//
// La scène est à l'échelle 1 : il faut la taille de l'écran en mètres. iOS ne la donne pas. On la tire de la
// résolution native et de la densité (points d'image par pouce) du modèle, puis le spectateur peut la corriger
// lui-même avec une barre qui doit mesurer exactement 5 cm (réglage « taille réelle »).

enum ScreenCalibrationEngine {
    static let machine: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }()

    struct Density: Equatable {
        var pixelsPerInch: Float
        /// Vrai : la valeur est celle de ce modèle précis. Faux : c'est celle de sa famille, à vérifier avec la barre.
        var verified: Bool
    }

    /// Les modèles dont la densité s'écarte de celle de leur famille.
    private static let known: [String: Float] = [
        "iPhone13,1": 476, "iPhone14,4": 476,
        "iPad11,1": 326, "iPad11,2": 326, "iPad14,1": 326, "iPad14,2": 326, "iPad16,1": 326, "iPad16,2": 326,
    ]

    /// Les points d'image par pouce de l'écran. On ne les déduit jamais de la seule résolution : deux écrans de
    /// même résolution peuvent avoir des tailles différentes.
    static func density(machine: String, scale: Float, pad: Bool) -> Density {
        if let exact = known[machine] { return Density(pixelsPerInch: exact, verified: true) }
        if pad { return Density(pixelsPerInch: 264, verified: false) }
        return Density(pixelsPerInch: scale < 2.5 ? 326 : 460, verified: false)
    }

    /// Combien de points de l'interface tiennent dans un mètre : la résolution native divisée par la taille
    /// physique. Ne dépend pas du zoom d'affichage choisi dans les réglages du téléphone.
    static func pointsPerMeter(nativeLong: Float, pointsLong: Float, pixelsPerInch: Float) -> Float {
        guard nativeLong > 0, pointsLong > 0, pixelsPerInch > 0 else { return 6040 }
        return pointsLong / (nativeLong / pixelsPerInch * 0.0254)
    }

    /// Où est l'objectif de la caméra avant par rapport au centre de l'écran, d'après la façon dont l'appareil est
    /// tenu : au milieu du petit côté du haut, à six millimètres du bord. C'est une position nominale, la même
    /// pour tous les modèles ; elle n'est pas vérifiée appareil par appareil.
    static func nominalMount(size: SIMD2<Float>, orientation: UIInterfaceOrientation) -> SIMD2<Float> {
        let inset: Float = 0.006
        switch orientation {
        case .landscapeRight: return SIMD2<Float>(-(size.x / 2 - inset), 0)
        case .landscapeLeft: return SIMD2<Float>(size.x / 2 - inset, 0)
        case .portraitUpsideDown: return SIMD2<Float>(0, -(size.y / 2 - inset))
        default: return SIMD2<Float>(0, size.y / 2 - inset)
        }
    }

    /// Tout ce que l'on sait de l'écran pour une zone dessinée de `bounds` points.
    /// - `trim` : la correction « taille réelle » du spectateur (1 : rien à corriger).
    static func geometry(bounds: CGSize, safeArea: UIEdgeInsets, screen: UIScreen, orientation: UIInterfaceOrientation,
                         trim: Float, hinge: Double?) -> ScreenGeometry {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let found = density(machine: machine, scale: Float(screen.nativeScale), pad: pad)
        let native = Float(max(screen.nativeBounds.width, screen.nativeBounds.height))
        let long = Float(max(screen.bounds.width, screen.bounds.height))
        let perMeter = pointsPerMeter(nativeLong: native, pointsLong: long, pixelsPerInch: found.pixelsPerInch) / max(0.5, trim)

        var g = ScreenGeometry()
        g.points = SIMD2<Float>(Float(bounds.width), Float(bounds.height))
        g.scale = Float(screen.nativeScale)
        g.pixels = g.points * g.scale
        g.pixelsPerInch = found.pixelsPerInch
        g.densityVerified = found.verified
        g.pointsPerMeter = perMeter
        g.pixelsPerMeter = perMeter * g.scale
        g.size = g.points / perMeter
        g.safeArea = SIMD4<Float>(Float(safeArea.top), Float(safeArea.left), Float(safeArea.bottom), Float(safeArea.right)) / perMeter
        g.orientation = orientation.rawValue
        g.hinge = hinge.map { Float($0) }
        g.cameraMount = nominalMount(size: g.size, orientation: orientation)
        return g
    }

    /// À moitié plié et tenu en hauteur : la pliure traverse l'écran par le milieu, comme un petit ordinateur.
    static func isFolded(_ g: ScreenGeometry) -> Bool {
        guard let hinge = g.hinge else { return false }
        return hinge > 40 && hinge < 150 && g.points.y >= g.points.x
    }

    /// Les écrans tels que la scène les voit.
    /// - `hingeTrim` : la correction de l'angle de la charnière, en degrés.
    /// - `allowCorner` : faux pour les modes de rendu qui n'ont pas de sens sur un écran plié.
    /// - `halved` : vrai quand l'écran montre deux images côte à côte, chacune étant une fenêtre deux fois moins large.
    static func layout(_ g: ScreenGeometry, hingeTrim: Float, allowCorner: Bool = true, halved: Bool = false) -> Layout {
        let w = g.size.x, h = g.size.y
        if allowCorner, isFolded(g), let hinge = g.hinge {
            let open = max(50, min(150, hinge + hingeTrim))
            return Layout(width: w, wallHeight: h / 2, floorDepth: h / 2, lift: (180 - open) * .pi / 180)
        }
        return Layout(width: halved ? w / 2 : w, wallHeight: h, floorDepth: 0, lift: .pi / 2)
    }
}

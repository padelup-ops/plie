import Foundation
import simd

/// La pièce : une boîte aux murs verticaux et au sol horizontal, dans le repère de la pièce, en mètres.
/// Elle contient toujours la vitre : tout rayon qui traverse l'écran finit donc sur un mur, le sol ou le plafond.
public struct RoomBox: Equatable, Sendable {
    public var minX: Float
    public var maxX: Float
    public var floorY: Float
    public var ceilingY: Float
    /// Le mur du fond (z négatif : derrière l'écran).
    public var backZ: Float
    public var frontZ: Float

    public init(minX: Float, maxX: Float, floorY: Float, ceilingY: Float, backZ: Float, frontZ: Float) {
        self.minX = minX
        self.maxX = maxX
        self.floorY = floorY
        self.ceilingY = ceilingY
        self.backZ = backZ
        self.frontZ = frontZ
    }

    /// La pièce qui s'ouvre derrière cette vitre.
    ///
    /// Écran relevé (45° et plus) : le sol est au niveau du bureau et la pièce s'enfonce de `depth` derrière le haut
    /// de l'écran. Écran à plat : la pièce devient un puits de profondeur `depth` creusé sous le bureau.
    /// Entre les deux, on passe de l'un à l'autre en douceur.
    public init(window: ScreenQuad, elevation: Float, depth: Float) {
        let corners = window.corners
        let xs = corners.map(\.x), ys = corners.map(\.y), zs = corners.map(\.z)
        let lying = max(0, min(1, (Float.pi / 4 - min(elevation, .pi - elevation)) / (Float.pi / 4)))
        let sink = lying * lying * (3 - 2 * lying)
        minX = xs.min() ?? 0
        maxX = xs.max() ?? 0
        floorY = (ys.min() ?? 0) - depth * sink
        ceilingY = ys.max() ?? 0
        frontZ = zs.max() ?? 0
        backZ = (zs.min() ?? 0) - depth * (1 - sink)
    }

    /// La scène de l'iPhone Duo à moitié plié, posé comme un ordinateur portable. La vitre a deux pans : la moitié
    /// relevée (`window`, dont le bord bas est la pliure, sur le bureau) et la moitié couchée, qui avance de `deck`
    /// mètres vers le spectateur.
    ///
    /// Le sol de la scène est la moitié couchée elle-même (y = 0) : ce qui est posé dessus se dresse au-dessus de
    /// l'écran, dans le coin des deux moitiés, comme un objet réel. Le mur du fond est `behind` mètres derrière la
    /// pliure (et toujours derrière le haut de l'écran). La scène déborde de l'écran : `apron` de chaque côté et
    /// `rise` au-dessus, pour qu'on ne voie ni ses murs de côté ni son plafond en regardant de face.
    public init(window: ScreenQuad, deck: Float, behind: Float, apron: Float, rise: Float) {
        let corners = window.corners
        let xs = corners.map(\.x), ys = corners.map(\.y), zs = corners.map(\.z)
        minX = (xs.min() ?? 0) - apron
        maxX = (xs.max() ?? 0) + apron
        floorY = ys.min() ?? 0
        ceilingY = (ys.max() ?? 0) + rise
        frontZ = (zs.max() ?? 0) + deck
        backZ = min((zs.min() ?? 0) - 0.008, -behind)
    }

    public var width: Float { maxX - minX }
    public var height: Float { ceilingY - floorY }
    public var depth: Float { frontZ - backZ }
    public var center: Vec3 { Vec3((minX + maxX) / 2, (floorY + ceilingY) / 2, (backZ + frontZ) / 2) }

    public func contains(_ p: Vec3, tolerance: Float = 1e-4) -> Bool {
        p.x >= minX - tolerance && p.x <= maxX + tolerance && p.y >= floorY - tolerance && p.y <= ceilingY + tolerance
            && p.z >= backZ - tolerance && p.z <= frontZ + tolerance
    }
}

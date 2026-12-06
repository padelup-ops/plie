import simd

public typealias Vec3 = SIMD3<Float>
public typealias Vec2 = SIMD2<Float>

/// L'écran vu comme une vitre posée dans la pièce : trois de ses coins, en mètres, dans le repère de la pièce
/// (x vers la droite, y vers le haut, z vers le spectateur). Ce sont les points pa, pb et pc de la méthode de Kooima.
public struct ScreenQuad: Equatable, Sendable {
    public var bottomLeft: Vec3
    public var bottomRight: Vec3
    public var topLeft: Vec3

    public init(bottomLeft: Vec3, bottomRight: Vec3, topLeft: Vec3) {
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
        self.topLeft = topLeft
    }

    /// Un écran bien droit, face au spectateur, dont le bord bas est centré sur l'origine.
    public init(width: Float, height: Float) {
        self.init(bottomLeft: Vec3(-width / 2, 0, 0), bottomRight: Vec3(width / 2, 0, 0), topLeft: Vec3(-width / 2, height, 0))
    }

    public var width: Float { simd_distance(bottomRight, bottomLeft) }
    public var height: Float { simd_distance(topLeft, bottomLeft) }
    /// Le long du bord bas, vers la droite (vr).
    public var right: Vec3 { simd_normalize(bottomRight - bottomLeft) }
    /// Le long du bord gauche, vers le haut de l'écran (vu).
    public var up: Vec3 { simd_normalize(topLeft - bottomLeft) }
    /// La normale n de l'écran : elle sort de la vitre, vers le spectateur (vn).
    public var normal: Vec3 { simd_normalize(simd_cross(right, up)) }
    public var topRight: Vec3 { bottomRight + (topLeft - bottomLeft) }
    public var center: Vec3 { (bottomRight + topLeft) / 2 }
    /// H : le milieu du bord bas, le point de l'écran qui touche le bureau.
    public var bottomCenter: Vec3 { (bottomLeft + bottomRight) / 2 }
    public var corners: [Vec3] { [bottomLeft, bottomRight, topLeft, topRight] }

    /// Le point de l'écran aux coordonnées (u, v), de (0, 0) en bas à gauche à (1, 1) en haut à droite.
    public func point(u: Float, v: Float) -> Vec3 {
        bottomLeft + (bottomRight - bottomLeft) * u + (topLeft - bottomLeft) * v
    }

    /// Les coordonnées (u, v) d'un point du plan de l'écran.
    public func uv(of point: Vec3) -> Vec2 {
        let d = point - bottomLeft
        return Vec2(simd_dot(d, right) / width, simd_dot(d, up) / height)
    }

    /// La moitié couchée de l'iPhone Duo à moitié plié : elle part du bord bas de cet écran (la pliure), à plat sur le
    /// bureau, et avance de `depth` mètres vers le spectateur. Son « haut » est la pliure, sa normale est la verticale.
    public func deck(depth: Float) -> ScreenQuad {
        let toward = Vec3(0, 0, depth)
        return ScreenQuad(bottomLeft: bottomLeft + toward, bottomRight: bottomRight + toward, topLeft: bottomLeft)
    }

    /// Le même écran, déplacé.
    public func translated(by offset: Vec3) -> ScreenQuad {
        ScreenQuad(bottomLeft: bottomLeft + offset, bottomRight: bottomRight + offset, topLeft: topLeft + offset)
    }
}

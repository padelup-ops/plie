import simd

/// La pyramide de vue : ses quatre bords sur le plan proche, et les deux plans de coupe.
public struct Frustum: Equatable, Sendable {
    public var left: Float
    public var right: Float
    public var bottom: Float
    public var top: Float
    public var near: Float
    public var far: Float

    public init(left: Float, right: Float, bottom: Float, top: Float, near: Float, far: Float) {
        self.left = left
        self.right = right
        self.bottom = bottom
        self.top = top
        self.near = near
        self.far = far
    }

    /// La matrice de projection (convention OpenGL, celle qu'attend SceneKit) : elle est asymétrique dès que
    /// `left != -right` ou `bottom != -top`, c'est-à-dire dès que l'œil n'est plus en face du milieu de l'écran.
    public var matrix: simd_float4x4 {
        let w = right - left, h = top - bottom, d = far - near
        return simd_float4x4(columns: (
            SIMD4<Float>(2 * near / w, 0, 0, 0),
            SIMD4<Float>(0, 2 * near / h, 0, 0),
            SIMD4<Float>((right + left) / w, (top + bottom) / h, -(far + near) / d, -1),
            SIMD4<Float>(0, 0, -2 * far * near / d, 0)
        ))
    }
}

/// Ce qu'il faut donner au moteur 3D pour une position de l'œil : où mettre la caméra, comment l'orienter,
/// et quelle pyramide de vue lui donner.
public struct OffAxisView: Equatable, Sendable {
    public let eye: Vec3
    /// Les axes de la caméra dans la pièce : colonnes = droite, haut et normale de l'écran.
    /// La caméra regarde toujours perpendiculairement à l'écran, jamais vers le centre de la pièce.
    public let basis: simd_float3x3
    public let frustum: Frustum

    public var projection: simd_float4x4 { frustum.matrix }

    /// La transformation du nœud « caméra » : repère de l'œil vers repère de la pièce.
    public var cameraTransform: simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4<Float>(basis.columns.0, 0),
            SIMD4<Float>(basis.columns.1, 0),
            SIMD4<Float>(basis.columns.2, 0),
            SIMD4<Float>(eye, 1)
        ))
    }

    /// Repère de la pièce vers repère de l'œil : Mᵀ · T chez Kooima.
    public var view: simd_float4x4 {
        let r = basis.columns.0, u = basis.columns.1, n = basis.columns.2
        return simd_float4x4(rows: [
            SIMD4<Float>(r, -simd_dot(r, eye)),
            SIMD4<Float>(u, -simd_dot(u, eye)),
            SIMD4<Float>(n, -simd_dot(n, eye)),
            SIMD4<Float>(0, 0, 0, 1),
        ])
    }

    public var viewProjection: simd_float4x4 { projection * view }

    /// Où un point de la pièce tombe à l'image : x et y de -1 à 1 d'un bord de l'écran à l'autre, z de -1 (plan proche)
    /// à 1 (plan lointain). `nil` si le point est derrière l'œil.
    public func normalized(_ point: Vec3) -> Vec3? {
        let clip = viewProjection * SIMD4<Float>(point, 1)
        guard clip.w > 1e-6 else { return nil }
        return Vec3(clip.x, clip.y, clip.z) / clip.w
    }
}

/// La projection « fenêtre » : la méthode de la perspective généralisée de Robert Kooima.
///
/// L'écran est une vitre fixe dans la pièce et l'œil se promène devant. La pyramide de vue a son sommet à l'œil
/// et passe exactement par les quatre bords de la vitre : ce qui est dans le plan de l'écran ne bouge pas,
/// ce qui est derrière glisse dans le sens de la tête, ce qui est devant glisse à l'envers.
public enum OffAxis {
    /// En dessous de cette distance au plan de l'écran, il n'y a plus de projection qui tienne.
    public static let minimumEyeDistance: Float = 0.02

    public static func view(eye: Vec3, screen: ScreenQuad, near: Float, far: Float) -> OffAxisView? {
        let vr = screen.right, vu = screen.up, vn = screen.normal
        let va = screen.bottomLeft - eye
        let vb = screen.bottomRight - eye
        let vc = screen.topLeft - eye
        // La distance de l'œil au plan de l'écran.
        let d = -simd_dot(va, vn)
        guard d >= minimumEyeDistance, near > 0, far > near else { return nil }
        // Les bords de l'écran, ramenés sur le plan proche.
        let k = near / d
        let frustum = Frustum(left: simd_dot(vr, va) * k, right: simd_dot(vr, vb) * k,
                              bottom: simd_dot(vu, va) * k, top: simd_dot(vu, vc) * k,
                              near: near, far: far)
        return OffAxisView(eye: eye, basis: simd_float3x3(columns: (vr, vu, vn)), frustum: frustum)
    }

    /// Là où le rayon qui va de l'œil E au point P traverse le plan de l'écran :
    /// S = E + t (P − E), avec t = n·(H − E) / n·(P − E), n la normale de l'écran et H un point de l'écran.
    /// `nil` si le rayon est parallèle à l'écran ou s'en éloigne.
    public static func intersection(eye: Vec3, toward point: Vec3, screen: ScreenQuad) -> Vec3? {
        let n = screen.normal
        let along = simd_dot(n, point - eye)
        guard abs(along) > 1e-7 else { return nil }
        let t = simd_dot(n, screen.bottomCenter - eye) / along
        guard t > 0 else { return nil }
        return eye + (point - eye) * t
    }

    /// Le même point, en coordonnées (u, v) de l'écran : (0, 0) en bas à gauche, (1, 1) en haut à droite.
    public static func screenUV(eye: Vec3, toward point: Vec3, screen: ScreenQuad) -> Vec2? {
        intersection(eye: eye, toward: point, screen: screen).map { screen.uv(of: $0) }
    }
}

import Foundation
import simd

// MARK: - Les matrices d'un œil

/// Ce que reçoit un programme de dessin Metal pour une caméra. Même disposition en mémoire que la structure
/// `CameraUniforms` de Stereo.metal : trois matrices de 64 octets, puis un `float3` qui en occupe 16.
struct CameraUniforms {
    var viewMatrix: simd_float4x4
    var projectionMatrix: simd_float4x4
    var viewProjectionMatrix: simd_float4x4
    var cameraPosition: SIMD3<Float>
}

/// Une caméra virtuelle complète pour un œil et un écran.
struct EyeView {
    /// L'œil, dans le monde.
    var eye: SIMD3<Float>
    var frustum: Frustum
    /// La place de la caméra dans le monde : ses axes sont ceux de l'écran, son origine est l'œil.
    var transform: simd_float4x4
    /// L'inverse : du monde vers la caméra.
    var view: simd_float4x4
    /// La projection, convention OpenGL (profondeur de −1 à 1) : c'est celle qu'attend SceneKit.
    var projection: simd_float4x4

    var near: Float { frustum.near }
    var far: Float { frustum.far }

    /// Les mêmes matrices pour un dessin direct en Metal (profondeur de 0 à 1).
    var uniforms: CameraUniforms {
        let p = ProjectionMatrixBuilder.metal(frustum)
        return CameraUniforms(viewMatrix: view, projectionMatrix: p, viewProjectionMatrix: p * view, cameraPosition: eye)
    }
}

enum ProjectionMatrixBuilder {
    /// Convention OpenGL : caméra qui regarde vers −z, profondeur normalisée de −1 (proche) à 1 (loin).
    ///
    ///     | 2n/(r−l)    0         (r+l)/(r−l)     0         |
    ///     | 0           2n/(t−b)  (t+b)/(t−b)     0         |
    ///     | 0           0        −(f+n)/(f−n)    −2fn/(f−n) |
    ///     | 0           0        −1               0         |
    static func openGL(_ f: Frustum) -> simd_float4x4 {
        let w = f.right - f.left, h = f.top - f.bottom, n = f.near, far = f.far
        var p = matrix_identity_float4x4
        p.columns.0 = SIMD4<Float>(2 * n / w, 0, 0, 0)
        p.columns.1 = SIMD4<Float>(0, 2 * n / h, 0, 0)
        p.columns.2 = SIMD4<Float>((f.right + f.left) / w, (f.top + f.bottom) / h, -(far + n) / (far - n), -1)
        p.columns.3 = SIMD4<Float>(0, 0, -2 * far * n / (far - n), 0)
        return p
    }

    /// Convention Metal : même caméra, mais la profondeur normalisée va de 0 (proche) à 1 (loin).
    /// Seule la troisième ligne change.
    static func metal(_ f: Frustum) -> simd_float4x4 {
        let w = f.right - f.left, h = f.top - f.bottom, n = f.near, far = f.far
        var p = matrix_identity_float4x4
        p.columns.0 = SIMD4<Float>(2 * n / w, 0, 0, 0)
        p.columns.1 = SIMD4<Float>(0, 2 * n / h, 0, 0)
        p.columns.2 = SIMD4<Float>((f.right + f.left) / w, (f.top + f.bottom) / h, -far / (far - n), -1)
        p.columns.3 = SIMD4<Float>(0, 0, -far * n / (far - n), 0)
        return p
    }

    /// La vue de `screen` depuis `eye`. Le plan proche reste tout près de l'œil : ce qui se trouve entre l'œil et
    /// l'écran (ce qui « sort » de l'écran) doit être dessiné aussi.
    static func eyeView(screen: ScreenRect, eye: SIMD3<Float>, near: Float = 0.02, far: Float = 6) -> EyeView {
        let frustum = FrustumCalculator.offAxis(screen: screen, eye: eye, near: near, far: far)
        let vr = screen.right, vu = screen.up, vn = screen.normal

        var m = matrix_identity_float4x4
        m.columns.0 = SIMD4<Float>(vr.x, vr.y, vr.z, 0)
        m.columns.1 = SIMD4<Float>(vu.x, vu.y, vu.z, 0)
        m.columns.2 = SIMD4<Float>(vn.x, vn.y, vn.z, 0)
        m.columns.3 = SIMD4<Float>(eye.x, eye.y, eye.z, 1)

        // L'inverse d'une rotation suivie d'un déplacement : la rotation transposée, et le déplacement ramené.
        var v = matrix_identity_float4x4
        v.columns.0 = SIMD4<Float>(vr.x, vu.x, vn.x, 0)
        v.columns.1 = SIMD4<Float>(vr.y, vu.y, vn.y, 0)
        v.columns.2 = SIMD4<Float>(vr.z, vu.z, vn.z, 0)
        v.columns.3 = SIMD4<Float>(-simd_dot(vr, eye), -simd_dot(vu, eye), -simd_dot(vn, eye), 1)

        return EyeView(eye: eye, frustum: frustum, transform: m, view: v, projection: openGL(frustum))
    }

    /// Où un point du monde se dessine sur l'écran, de 0 à 1 (origine en bas à gauche). Sert aux vérifications.
    static func project(_ point: SIMD3<Float>, on screen: ScreenRect, eye: SIMD3<Float>) -> SIMD2<Float> {
        let v = eyeView(screen: screen, eye: eye)
        let clip = v.projection * (v.view * SIMD4<Float>(point.x, point.y, point.z, 1))
        return SIMD2<Float>(clip.x / clip.w, clip.y / clip.w) * 0.5 + SIMD2<Float>(0.5, 0.5)
    }
}

import simd

// MARK: - La géométrie de l'illusion
//
// Tout est en mètres, à l'échelle 1 : la scène 3D a la taille réelle de l'écran.
// Un écran est une vraie fenêtre posée dans l'espace ; on dessine ce que l'œil verrait à travers elle
// (projection hors axe, méthode de Kooima, « Generalized Perspective Projection »).

/// Un écran physique dans l'espace : trois de ses coins, tels que les voit le spectateur.
struct ScreenRect: Equatable {
    /// Bas gauche, bas droite, haut gauche.
    var pa: SIMD3<Float>
    var pb: SIMD3<Float>
    var pc: SIMD3<Float>

    var right: SIMD3<Float> { simd_normalize(pb - pa) }
    var up: SIMD3<Float> { simd_normalize(pc - pa) }
    /// La normale, tournée vers le spectateur.
    var normal: SIMD3<Float> { simd_normalize(simd_cross(right, up)) }
    var width: Float { simd_length(pb - pa) }
    var height: Float { simd_length(pc - pa) }
    var center: SIMD3<Float> { (pb + pc) * 0.5 }

    /// À quelle distance devant l'écran se trouve ce point (négatif : derrière).
    func distance(to point: SIMD3<Float>) -> Float { simd_dot(point - pa, normal) }
}

/// Ce qu'il faut donner à la caméra virtuelle : où elle est, comment elle est tournée, et sa projection.
struct EyeView {
    /// La place de la caméra dans le monde : ses axes sont ceux de l'écran, son origine est l'œil.
    var transform: simd_float4x4
    var projection: simd_float4x4
    var near: Float
    var far: Float
}

enum Kooima {
    /// La vue de `screen` depuis `eye`. Le plan proche reste tout près de l'œil : ce qui se trouve entre
    /// l'œil et l'écran (ce qui « sort » de l'écran) doit être dessiné aussi.
    static func view(of screen: ScreenRect, eye: SIMD3<Float>, near: Float = 0.02, far: Float = 6) -> EyeView {
        let vr = screen.right, vu = screen.up, vn = screen.normal
        let va = screen.pa - eye, vb = screen.pb - eye, vc = screen.pc - eye
        // La distance de l'œil à l'écran. Jamais nulle : l'œil ne traverse pas la vitre.
        let d = max(0.03, -simd_dot(va, vn))
        let k = near / d
        let l = simd_dot(vr, va) * k, r = simd_dot(vr, vb) * k
        let b = simd_dot(vu, va) * k, t = simd_dot(vu, vc) * k

        var p = matrix_identity_float4x4
        p.columns.0 = SIMD4<Float>(2 * near / (r - l), 0, 0, 0)
        p.columns.1 = SIMD4<Float>(0, 2 * near / (t - b), 0, 0)
        p.columns.2 = SIMD4<Float>((r + l) / (r - l), (t + b) / (t - b), -(far + near) / (far - near), -1)
        p.columns.3 = SIMD4<Float>(0, 0, -2 * far * near / (far - near), 0)

        var m = matrix_identity_float4x4
        m.columns.0 = SIMD4<Float>(vr.x, vr.y, vr.z, 0)
        m.columns.1 = SIMD4<Float>(vu.x, vu.y, vu.z, 0)
        m.columns.2 = SIMD4<Float>(vn.x, vn.y, vn.z, 0)
        m.columns.3 = SIMD4<Float>(eye.x, eye.y, eye.z, 1)
        return EyeView(transform: m, projection: p, near: near, far: far)
    }

    /// Où un point du monde se dessine sur l'écran, de 0 à 1 (origine en bas à gauche). Sert aux vérifications.
    static func project(_ point: SIMD3<Float>, on screen: ScreenRect, eye: SIMD3<Float>) -> SIMD2<Float> {
        let v = view(of: screen, eye: eye)
        let local = simd_inverse(v.transform) * SIMD4<Float>(point.x, point.y, point.z, 1)
        let clip = v.projection * local
        return SIMD2<Float>(clip.x / clip.w, clip.y / clip.w) * 0.5 + SIMD2<Float>(0.5, 0.5)
    }
}

/// Les écrans de l'appareil, posés dans le monde.
enum Rig {
    /// Un seul écran : une vitre debout. L'origine est au milieu de son bord du bas : x vers la droite, y vers le haut,
    /// z vers le spectateur.
    static func window(width w: Float, height h: Float) -> ScreenRect {
        ScreenRect(pa: SIMD3<Float>(-w / 2, 0, 0), pb: SIMD3<Float>(w / 2, 0, 0), pc: SIMD3<Float>(-w / 2, h, 0))
    }

    /// iPhone Duo à moitié plié, posé comme un petit ordinateur portable. L'origine est au milieu de la charnière :
    /// x vers la droite, y vers le haut (la table est le plan y = 0), z vers le spectateur.
    /// - `floorDepth` : la profondeur de la moitié posée à plat, de la charnière vers le spectateur.
    /// - `wallHeight` : la hauteur de la moitié relevée.
    /// - `lift` : de combien la moitié relevée est redressée, en radians (un quart de tour : bien droite ; zéro : à plat).
    static func corner(width w: Float, floorDepth: Float, wallHeight: Float, lift: Float) -> (floor: ScreenRect, wall: ScreenRect) {
        let floor = ScreenRect(pa: SIMD3<Float>(-w / 2, 0, floorDepth), pb: SIMD3<Float>(w / 2, 0, floorDepth), pc: SIMD3<Float>(-w / 2, 0, 0))
        let rise = SIMD3<Float>(0, sin(lift), -cos(lift)) * wallHeight
        let wall = ScreenRect(pa: SIMD3<Float>(-w / 2, 0, 0), pb: SIMD3<Float>(w / 2, 0, 0), pc: SIMD3<Float>(-w / 2, 0, 0) + rise)
        return (floor, wall)
    }
}

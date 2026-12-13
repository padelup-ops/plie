import SceneKit
import UIKit
import simd

// MARK: - Le tunnel lumineux

/// Un tunnel creusé derrière la moitié relevée de l'écran : des cadres de lumière qui s'enfoncent l'un derrière
/// l'autre jusqu'à un fond noir, et sur la moitié à plat une dalle sombre cernée d'un filet de lumière.
///
/// Ce n'est pas un objet posé sur le socle : l'ouverture du tunnel est exactement le bord de la moitié relevée, et
/// c'est la pièce qui le construit, à la place du semis de points (voir `Room`). Comme tout le reste, il est dessiné
/// pour le point de vue suivi : quand la tête bouge, le fond du tunnel se déplace par rapport à son ouverture. Les
/// dizaines de lignes qui convergent rendent ce déplacement très lisible. C'est une perspective qui suit un seul
/// point de vue, pas une image en relief envoyée séparément à chaque œil.
enum Tunnel {
    static let id = "tunnel"
    /// La profondeur du tunnel derrière l'écran, en mètres.
    static let depth: Float = 0.4
    /// Le nombre de cadres de lumière.
    static let rings = 40
    /// La part de l'intervalle entre deux cadres qu'occupe la ligne de lumière.
    static let line: Float = 0.38

    /// L'objet que la galerie expose : un simple repère. Le tunnel lui-même est construit par la pièce.
    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.tunnel = true
        e.accent = UIColor(hex: 0xE04BFF)
        e.silent = true
        let mark = SCNNode()
        mark.name = "tunnel"
        e.node.addChildNode(mark)
        return e
    }

    /// La couleur d'un cadre selon sa profondeur, de 0 (à l'ouverture) à 1 (au fond) : blanc bleuté, cyan,
    /// magenta, violet, puis presque noir. Les valeurs sont linéaires (le rendu les convertit pour l'écran) :
    /// rien ne dépasse 1, sinon la couleur sature en blanc.
    static func tint(_ f: Float) -> SIMD3<Float> {
        let stops: [(Float, SIMD3<Float>)] = [
            (0.0, SIMD3<Float>(0.85, 0.95, 1.0)),
            (0.16, SIMD3<Float>(0.22, 0.75, 1.0)),
            (0.45, SIMD3<Float>(1.0, 0.12, 0.78)),
            (0.75, SIMD3<Float>(0.36, 0.06, 0.92)),
            (1.0, SIMD3<Float>(0.05, 0.01, 0.16)),
        ]
        let x = f.isFinite ? max(0, min(1, f)) : 1
        for i in 1..<stops.count where x <= stops[i].0 {
            let (a, ca) = stops[i - 1], (b, cb) = stops[i]
            let k = (x - a) / max(0.0001, b - a)
            return ca + (cb - ca) * k
        }
        return stops[stops.count - 1].1
    }

    /// Le tunnel et la dalle, dans le repère du monde : l'origine au milieu de la charnière, x vers la droite, y vers
    /// le haut, z vers le spectateur. `width`, `height`, `floor` : la largeur de l'écran, la hauteur de la moitié
    /// relevée et la profondeur de la moitié à plat, en mètres ; `lift` : l'angle de la moitié relevée avec la
    /// moitié à plat ; `eye` : l'œil tant qu'aucun visage n'est suivi. Rend aussi les hauteurs extrêmes de ce qui
    /// est construit, pour l'apparition de bas en haut.
    static func build(width: Float, height: Float, floor: Float, lift: Float, eye: SIMD3<Float>) -> (node: SCNNode, heights: ClosedRange<Float>) {
        let s = sin(lift), c = cos(lift)
        func onWall(_ u: Float, _ v: Float) -> SIMD3<Float> { SIMD3<Float>(u, v * s, -v * c) }
        let behind = axis(height: height, lift: lift, eye: eye)
        var mesh = Mesh()

        // Les quatre parois partent des quatre bords de l'ouverture, chacune vue de l'intérieur.
        let half = width / 2
        let bl = onWall(-half, 0), br = onWall(half, 0), tr = onWall(half, height), tl = onWall(-half, height)
        let edges = [(bl, br), (br, tr), (tr, tl), (tl, bl)]
        let step = depth / Float(rings)
        let start = step * 0.35
        for (a, b) in edges {
            func band(_ d0: Float, _ d1: Float, _ color: SIMD3<Float>) {
                guard d1 > d0 else { return }
                mesh.quad(a + behind * d0, b + behind * d0, b + behind * d1, a + behind * d1, color)
            }
            band(0, start, tint(0) * 0.015)
            for i in 0..<rings {
                let d = start + Float(i) * step
                let f = Float(i) / Float(rings - 1)
                let glow = tint(f)
                band(d, d + step * line, glow)
                band(d + step * line, min(depth, d + step), glow * 0.015)
            }
        }
        // Le fond : du noir.
        mesh.quad(bl + behind * depth, br + behind * depth, tr + behind * depth, tl + behind * depth, SIMD3<Float>(0, 0, 0))

        // La dalle, dans le plan de la moitié à plat : un violet qui sort de l'ombre près du pli, comme la lueur
        // du tunnel, et un filet de lumière en retrait des bords.
        if floor > 0 {
            let warm = SIMD3<Float>(0.13, 0.03, 0.22), dim = SIMD3<Float>(0.025, 0.008, 0.06)
            mesh.quad(SIMD3<Float>(-half, 0, 0), SIMD3<Float>(half, 0, 0), SIMD3<Float>(half, 0, floor), SIMD3<Float>(-half, 0, floor),
                      [warm, warm, dim, dim])
            let inset = min(width, floor) * 0.12, w: Float = 0.0007, y: Float = 0.0001
            let x0 = -half + inset, x1 = half - inset, z0 = inset, z1 = floor - inset
            if x1 - x0 > 2 * w, z1 - z0 > 2 * w {
                let filet = tint(0.42)
                func strip(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
                    mesh.quad(SIMD3<Float>(a.x, y, a.y), SIMD3<Float>(b.x, y, a.y), SIMD3<Float>(b.x, y, b.y), SIMD3<Float>(a.x, y, b.y), filet)
                }
                strip(SIMD2<Float>(x0, z0), SIMD2<Float>(x1, z0 + w))
                strip(SIMD2<Float>(x0, z1 - w), SIMD2<Float>(x1, z1))
                strip(SIMD2<Float>(x0, z0), SIMD2<Float>(x0 + w, z1))
                strip(SIMD2<Float>(x1 - w, z0), SIMD2<Float>(x1, z1))
            }
        }

        let skin = SCNMaterial()
        skin.lightingModel = .constant
        skin.diffuse.contents = UIColor.white
        skin.isDoubleSided = true
        let shape = mesh.geometry()
        shape.materials = [skin]
        let node = SCNNode(geometry: shape)
        node.name = "tunnel"
        node.castsShadow = false
        let ys = mesh.points.map(\.y)
        let low = ys.min() ?? 0, high = ys.max() ?? 0
        return (node, low...max(low + 0.001, high))
    }

    /// La direction dans laquelle le tunnel s'enfonce : de l'œil au repos vers le milieu de la moitié relevée. Le
    /// spectateur regarde le coin de haut : un tunnel qui partirait droit derrière l'écran ne lui montrerait que sa
    /// paroi du bas, et son fond resterait caché au-dessus du bord. Incliné ainsi, son fond est au milieu de
    /// l'ouverture pour l'œil au repos, et c'est en bougeant la tête qu'on le voit se décaler. Toujours derrière
    /// l'écran : si l'œil était derrière lui, le tunnel partirait droit.
    static func axis(height: Float, lift: Float, eye: SIMD3<Float>) -> SIMD3<Float> {
        let s = sin(lift), c = cos(lift)
        let straight = -SIMD3<Float>(0, c, s)
        let centre = SIMD3<Float>(0, height / 2 * s, -height / 2 * c)
        let look = centre - eye
        guard simd_length(look) > 0.01, look.x.isFinite, look.y.isFinite, look.z.isFinite else { return straight }
        let dir = simd_normalize(look)
        // Pas trop rasant non plus : au moins 35° avec le plan de l'écran.
        return simd_dot(dir, straight) > 0.57 ? dir : straight
    }

    /// Des quadrilatères colorés à chaque sommet, réunis en une seule forme.
    struct Mesh {
        private(set) var points: [SIMD3<Float>] = []
        private(set) var colors: [SIMD4<Float>] = []
        private(set) var indices: [UInt32] = []

        mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ color: SIMD3<Float>) {
            quad(a, b, c, d, [color, color, color, color])
        }

        mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ corners: [SIMD3<Float>]) {
            let base = UInt32(points.count)
            points += [a, b, c, d]
            colors += corners.map { SIMD4<Float>($0.x, $0.y, $0.z, 1) }
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }

        func geometry() -> SCNGeometry {
            let vertices = SCNGeometrySource(vertices: points.map { SCNVector3($0.x, $0.y, $0.z) })
            let data = colors.withUnsafeBufferPointer { Data(buffer: $0) }
            let tints = SCNGeometrySource(data: data, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                          componentsPerVector: 4, bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                          dataStride: MemoryLayout<SIMD4<Float>>.stride)
            let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
            return SCNGeometry(sources: [vertices, tints], elements: [element])
        }
    }
}

import Projection
import SceneKit
import UIKit
import simd

/// Le prototype : une pièce nue quadrillée, au centimètre près, avec quelques objets à des profondeurs différentes.
/// Elle ne sert qu'à juger l'effet : les lignes du quadrillage doivent rester immobiles dans l'espace quand la tête
/// bouge, le sol doit rester dans le plan du bureau, et la tige doit sortir de l'écran.
final class GridRoom: Decor {
    let node = SCNNode()

    /// La texture couvre un bloc de 5 cm : 5 × 5 carreaux de 1 cm.
    static let block: Float = 0.05

    private let walls = SCNNode()
    private let props = SCNNode()
    private let ring = SCNNode()
    private let ball = SCNNode()
    private var ballHome = Vec3(0, 0, 0)
    private let gridMaterial: SCNMaterial

    init() {
        gridMaterial = SCNMaterial()
        gridMaterial.lightingModel = .constant
        gridMaterial.diffuse.contents = GridRoom.gridImage()
        gridMaterial.diffuse.wrapS = .repeat
        gridMaterial.diffuse.wrapT = .repeat
        gridMaterial.diffuse.mipFilter = .linear
        gridMaterial.diffuse.maxAnisotropy = 16
        gridMaterial.isDoubleSided = true
        node.addChildNode(walls)
        node.addChildNode(props)
    }

    // MARK: Le quadrillage

    static func gridImage() -> UIImage {
        let side: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let c = context.cgContext
            c.setFillColor(UIColor(red: 0.03, green: 0.06, blue: 0.10, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            // Les lignes de 1 cm
            c.setStrokeColor(UIColor(red: 0.25, green: 0.75, blue: 0.95, alpha: 0.55).cgColor)
            c.setLineWidth(3)
            for i in 1..<5 {
                let p = CGFloat(i) * side / 5
                c.move(to: CGPoint(x: p, y: 0)); c.addLine(to: CGPoint(x: p, y: side))
                c.move(to: CGPoint(x: 0, y: p)); c.addLine(to: CGPoint(x: side, y: p))
            }
            c.strokePath()
            // Le bord du bloc de 5 cm, plus marqué (la moitié du trait est sur le bloc voisin)
            c.setStrokeColor(UIColor(red: 0.45, green: 0.95, blue: 1, alpha: 1).cgColor)
            c.setLineWidth(10)
            c.stroke(CGRect(x: 0, y: 0, width: side, height: side))
        }
    }

    /// Un pan de mur : quatre coins, quadrillés d'après leurs coordonnées (u, v) en mètres, plus ou moins éclairés.
    private func panel(_ corners: [Vec3], uv: [Vec2], shade: [Float]) -> SCNNode {
        let normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[3] - corners[0]))
        let positions = corners.map { SCNVector3($0.x, $0.y, $0.z) }
        let normals = [SCNVector3](repeating: SCNVector3(normal.x, normal.y, normal.z), count: 4)
        let coordinates = uv.map { CGPoint(x: CGFloat($0.x / GridRoom.block), y: CGFloat($0.y / GridRoom.block)) }
        var colors: [Float] = []
        for s in shade { colors += [s, s, s, 1] }
        let colorSource = SCNGeometrySource(data: colors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color,
                                            vectorCount: 4, usesFloatComponents: true, componentsPerVector: 4,
                                            bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                            dataStride: MemoryLayout<Float>.size * 4)
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: coordinates), colorSource],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [gridMaterial]
        return SCNNode(geometry: geometry)
    }

    // MARK: La pièce

    func layout(_ anchors: RoomAnchors) {
        let layout = anchors.layout
        let b = layout.box
        walls.childNodes.forEach { $0.removeFromParentNode() }
        props.childNodes.forEach { $0.removeFromParentNode() }
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }

        // Plus c'est loin, plus c'est sombre : la profondeur se lit d'un coup d'œil, même tête immobile.
        let near: Float = 1, far: Float = 0.22
        let x0 = b.minX, x1 = b.maxX, y0 = b.floorY, y1 = b.ceilingY, z0 = b.frontZ, z1 = b.backZ
        // Les murs partent des bords de la vitre, jamais devant elle : quand l'écran penche en arrière, le plafond
        // commence au bord haut de l'écran (zt) et le devant des murs de côté suit l'écran. Sinon, vu d'en haut,
        // un bout de plafond flotterait devant la vitre et cacherait la pièce.
        let zt = layout.ceilingFrontZ
        func shade(_ z: Float) -> Float { near + (far - near) * min(1, (z0 - z) / max(0.001, z0 - z1)) }
        // Le sol : les lignes partent du bord bas de l'écran (z = 0) et du milieu (x = 0).
        walls.addChildNode(panel([Vec3(x0, y0, z0), Vec3(x1, y0, z0), Vec3(x1, y0, z1), Vec3(x0, y0, z1)],
                                 uv: [Vec2(x0, z0), Vec2(x1, z0), Vec2(x1, z1), Vec2(x0, z1)], shade: [near, near, far, far]))
        // Le plafond
        walls.addChildNode(panel([Vec3(x0, y1, zt), Vec3(x1, y1, zt), Vec3(x1, y1, z1), Vec3(x0, y1, z1)],
                                 uv: [Vec2(x0, zt), Vec2(x1, zt), Vec2(x1, z1), Vec2(x0, z1)], shade: [shade(zt), shade(zt), far, far]))
        // Le mur gauche et le mur droit. Sur l'iPhone Duo plié, la vitre a deux pans : chaque mur est en deux morceaux,
        // sous le bureau puis derrière la moitié relevée. C'est sur leurs lignes qu'on règle l'angle de la pliure :
        // elles doivent passer d'une moitié à l'autre sans se casser.
        for x in [x0, x1] {
            if layout.folded {
                if y0 < -0.0005 {
                    walls.addChildNode(panel([Vec3(x, y0, z0), Vec3(x, y0, z1), Vec3(x, 0, z1), Vec3(x, 0, z0)],
                                             uv: [Vec2(z0, y0), Vec2(z1, y0), Vec2(z1, 0), Vec2(z0, 0)], shade: [near, far, far, near]))
                }
                walls.addChildNode(panel([Vec3(x, 0, 0), Vec3(x, 0, z1), Vec3(x, y1, z1), Vec3(x, y1, zt)],
                                         uv: [Vec2(0, 0), Vec2(z1, 0), Vec2(z1, y1), Vec2(zt, y1)], shade: [shade(0), far, far, shade(zt)]))
            } else {
                walls.addChildNode(panel([Vec3(x, y0, z0), Vec3(x, y0, z1), Vec3(x, y1, z1), Vec3(x, y1, zt)],
                                         uv: [Vec2(z0, y0), Vec2(z1, y0), Vec2(z1, y1), Vec2(zt, y1)], shade: [near, far, far, shade(zt)]))
            }
        }
        // Le mur du fond
        walls.addChildNode(panel([Vec3(x0, y0, z1), Vec3(x1, y0, z1), Vec3(x1, y1, z1), Vec3(x0, y1, z1)],
                                 uv: [Vec2(x0, y0), Vec2(x1, y0), Vec2(x1, y1), Vec2(x0, y1)], shade: [far, far, far, far]))

        let s = min(b.width, b.height)
        let depth = b.depth

        // Une lampe au plafond, vers l'avant
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.intensity = 500
        lamp.attenuationStartDistance = CGFloat(depth * 0.5)
        lamp.attenuationEndDistance = CGFloat(depth * 3 + 0.5)
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = Vec3(b.center.x, y1 - s * 0.08, z0 - depth * 0.2)
        props.addChildNode(lampNode)

        // Deux colonnes posées sur le sol, l'une près, l'autre loin
        props.addChildNode(column(width: s * 0.13, height: b.height * 0.42, color: UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 1),
                                  at: Vec3(x0 + b.width * 0.14, y0, z0 - depth * 0.30)))
        props.addChildNode(column(width: s * 0.13, height: b.height * 0.62, color: UIColor(red: 0.95, green: 0.3, blue: 0.6, alpha: 1),
                                  at: Vec3(x0 + b.width * 0.78, y0, z0 - depth * 0.68)))

        // Une cible sur le mur du fond
        ring.geometry = SCNTorus(ringRadius: CGFloat(s * 0.16), pipeRadius: CGFloat(s * 0.022))
        ring.geometry?.firstMaterial = GridRoom.paint(UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1))
        ring.simdPosition = Vec3(b.center.x, y0 + b.height * 0.55, z1 + s * 0.03)
        ring.simdEulerAngles = Vec3(.pi / 2, 0, 0)
        props.addChildNode(ring)

        // Une boule qui flotte au milieu de la pièce
        ball.geometry = SCNSphere(radius: CGFloat(s * 0.085))
        ball.geometry?.firstMaterial = GridRoom.paint(UIColor(red: 0.4, green: 0.9, blue: 0.6, alpha: 1))
        // Dans le pli, l'horloge tient le milieu de la scène : la boule et la tige se rangent sur les côtés.
        ballHome = layout.folded ? Vec3(x0 + b.width * 0.15, y0 + b.height * 0.42, z0 - depth * 0.62)
                                 : Vec3(x0 + b.width * 0.42, y0 + b.height * 0.5, z0 - depth * 0.48)
        ball.simdPosition = ballHome
        props.addChildNode(ball)

        // Une tige horizontale qui traverse la vitre : son bout sort de l'écran, vers le spectateur.
        let out: Float = 0.04
        let tipZ = layout.window.center.z + out
        let tailZ = z0 - depth * 0.75
        let rod = SCNCylinder(radius: CGFloat(s * 0.012), height: CGFloat(tipZ - tailZ))
        rod.firstMaterial = GridRoom.paint(.white)
        let rodNode = SCNNode(geometry: rod)
        let rodY = layout.window.center.y
        let rodX: Float = x0 + b.width * (layout.folded ? 0.9 : 0.62)
        rodNode.simdPosition = Vec3(rodX, rodY, (tipZ + tailZ) / 2)
        rodNode.simdEulerAngles = Vec3(.pi / 2, 0, 0)
        props.addChildNode(rodNode)
        let tip = SCNSphere(radius: CGFloat(s * 0.04))
        tip.firstMaterial = GridRoom.paint(UIColor(red: 1, green: 0.25, blue: 0.25, alpha: 1))
        let tipNode = SCNNode(geometry: tip)
        tipNode.simdPosition = Vec3(rodX, rodY, tipZ)
        props.addChildNode(tipNode)
    }

    private static func paint(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = UIColor(white: 0.5, alpha: 1)
        m.shininess = 40
        return m
    }

    private func column(width: Float, height: Float, color: UIColor, at foot: Vec3) -> SCNNode {
        let box = SCNBox(width: CGFloat(width), height: CGFloat(height), length: CGFloat(width), chamferRadius: CGFloat(width * 0.08))
        box.firstMaterial = GridRoom.paint(color)
        let n = SCNNode(geometry: box)
        n.simdPosition = foot + Vec3(0, height / 2, 0)
        return n
    }

    func apply(_ light: RoomLight) {}

    func update(_ frame: RoomFrame) {
        // La boule monte et descend doucement : un objet qui bouge aide l'œil à lire la profondeur.
        let bob = Float(sin(frame.time * 1.3)) * 0.004
        ball.simdPosition = ballHome + Vec3(0, bob, 0)
    }
}

import Projection
import SceneKit
import UIKit
import simd

/// Les aides communes aux décors des packs saisonniers : des formes à peu de facettes (la pièce est minuscule, une
/// boule de deux millimètres n'a pas besoin de deux mille triangles), des décalques pour les guirlandes dessinées,
/// des bougies, un tirage au sort reproductible pour les textures.
enum Season {
    // MARK: Les formes

    /// Une boule. `segments` : le nombre de facettes autour ; 8 à 12 suffisent pour une ampoule ou une perle.
    static func ball(_ radius: Float, at center: Vec3, material: SCNMaterial, segments: Int = 16) -> SCNNode {
        let sphere = SCNSphere(radius: CGFloat(radius))
        sphere.segmentCount = segments
        sphere.materials = [material]
        let node = SCNNode(geometry: sphere)
        node.simdPosition = center
        return node
    }

    /// Un cône ou un tronc de cône debout, donné par ses deux rayons, sa hauteur et son centre.
    static func cone(top: Float, bottom: Float, height: Float, at center: Vec3, material: SCNMaterial, segments: Int = 20) -> SCNNode {
        let cone = SCNCone(topRadius: CGFloat(top), bottomRadius: CGFloat(bottom), height: CGFloat(height))
        cone.radialSegmentCount = segments
        cone.materials = [material]
        let node = SCNNode(geometry: cone)
        node.simdPosition = center
        return node
    }

    /// Un anneau couché (son axe est vertical) : le bord d'un chaudron, le cœur d'une rose.
    static func ring(radius: Float, pipe: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let torus = SCNTorus(ringRadius: CGFloat(radius), pipeRadius: CGFloat(pipe))
        torus.ringSegmentCount = 20
        torus.pipeSegmentCount = 8
        torus.materials = [material]
        let node = SCNNode(geometry: torus)
        node.simdPosition = center
        return node
    }

    /// Une tige fine tendue entre deux points : un fil, une tige de fleur.
    static func rod(from a: Vec3, to b: Vec3, radius: Float, material: SCNMaterial) -> SCNNode {
        let span: Vec3 = b - a
        let length: Float = simd_length(span)
        let cylinder = SCNCylinder(radius: CGFloat(radius), height: CGFloat(max(length, 0.00001)))
        cylinder.radialSegmentCount = 6
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (a + b) / 2
        if length > 0.000001 {
            let direction: Vec3 = span / length
            // Un cylindre est debout : on le couche le long de la tige (sauf tête en bas, où la rotation n'est pas définie).
            if direction.y > -0.999 { node.simdOrientation = simd_quatf(from: Vec3(0, 1, 0), to: direction) }
        }
        return node
    }

    /// Des triangles plats (trois points chacun) réunis en une seule géométrie et une seule matière, visibles des deux
    /// côtés : le visage d'une citrouille, des pétales au sol. La matière n'est pas copiée : on peut l'animer.
    static func sheet(_ points: [Vec3], material: SCNMaterial) -> SCNNode {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [UInt16] = []
        let count: Int = points.count / 3
        for i in 0..<count {
            let a: Vec3 = points[i * 3], b: Vec3 = points[i * 3 + 1], c: Vec3 = points[i * 3 + 2]
            let cross: Vec3 = simd_cross(b - a, c - a)
            let length: Float = simd_length(cross)
            let n: Vec3 = length > 0 ? cross / length : Vec3(0, 1, 0)
            for p in [a, b, c] {
                indices.append(UInt16(vertices.count))
                vertices.append(SCNVector3(p.x, p.y, p.z))
                normals.append(SCNVector3(n.x, n.y, n.z))
            }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        material.isDoubleSided = true
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    /// Une image à fond transparent plaquée sur un mur (une guirlande, une toile d'araignée). Les coins se donnent
    /// comme pour `Build.panel` : bas gauche, bas droite, haut droite, haut gauche. Elle se dessine après les murs
    /// et n'écrit pas dans la profondeur : ses parties vides ne cachent rien.
    static func decal(_ image: UIImage, corners: [Vec3]) -> SCNNode {
        let material = Paint.image(image)
        material.writesToDepthBuffer = false
        let node = Build.panel(corners, material: material)
        node.renderingOrder = 5
        node.castsShadow = false
        return node
    }

    /// La vitre penche en arrière : à la hauteur `y`, elle est en retrait du pied de l'écran. Ce qui longe un mur de
    /// côté doit s'arrêter là, sinon il dépasse devant la vitre.
    static func paneZ(_ anchors: RoomAnchors, at y: Float) -> Float {
        let b = anchors.box
        guard b.height > 0.0001 else { return b.frontZ }
        let t: Float = max(0, min(1, (y - b.floorY) / b.height))
        let top: Float = min(b.frontZ, anchors.layout.ceilingFrontZ)
        return b.frontZ + (top - b.frontZ) * t
    }

    /// Une plinthe au pied des trois murs.
    static func skirting(_ anchors: RoomAnchors, height: Float, thick: Float, material: SCNMaterial, into parent: SCNNode) {
        let b = anchors.box
        let y: Float = b.floorY + height / 2
        parent.addChildNode(Build.box(Vec3(b.width, height, thick), at: Vec3(b.center.x, y, b.backZ + thick / 2), material: material))
        let front: Float = paneZ(anchors, at: b.floorY + height)
        for x in [b.minX + thick / 2, b.maxX - thick / 2] as [Float] {
            parent.addChildNode(Build.box(Vec3(thick, height, front - b.backZ), at: Vec3(x, y, (front + b.backZ) / 2), material: material))
        }
    }

    // MARK: Les bougies

    /// La flamme de toutes les bougies : elle éclaire d'elle-même.
    static let fire: SCNMaterial = Paint.glow(UIColor(hex: 0xFFCB6B))

    /// Une bougie posée en `foot` : la cire et la mèche rejoignent `parent` (les objets fixes, qu'on aplatit) ; la
    /// flamme est rendue à part, pour la faire danser dans `update` (voir `dance`).
    static func candle(at foot: Vec3, radius: Float, height: Float, wax: SCNMaterial, into parent: SCNNode) -> SCNNode {
        parent.addChildNode(Build.cylinder(radius: radius, height: height, at: foot + Vec3(0, height / 2, 0), material: wax))
        let wick: Float = radius * 0.5
        parent.addChildNode(Build.cylinder(radius: radius * 0.09, height: wick, at: foot + Vec3(0, height + wick / 2, 0),
                                           material: Paint.matte(UIColor(hex: 0x2A2320))))
        let flame = ball(radius * 0.42, at: foot + Vec3(0, height + wick + radius * 0.45, 0), material: fire, segments: 10)
        flame.simdScale = Vec3(0.75, 1.5, 0.75)
        flame.castsShadow = false
        return flame
    }

    /// Un frémissement entre −1 et 1, sans à-coups : deux ondes de rythmes différents. `phase` décale chaque flamme.
    static func waver(_ time: TimeInterval, _ phase: Double) -> Float {
        let slow: Double = sin(time * 9.0 + phase)
        let fast: Double = sin(time * 21.3 + phase * 2.7)
        return Float(0.6 * slow + 0.4 * fast)
    }

    /// Fait danser une flamme : elle s'étire et s'affine.
    static func dance(_ flame: SCNNode, time: TimeInterval, phase: Double) {
        let k: Float = waver(time, phase)
        let wide: Float = 0.75 - 0.08 * k
        flame.simdScale = Vec3(wide, 1.5 + 0.22 * k, wide)
    }

    // MARK: Les images

    /// Un tirage au sort reproductible : la même texture à chaque lancement.
    struct Dice {
        private var seed: UInt64

        init(_ seed: UInt64) { self.seed = seed }

        /// Un nombre entre 0 et 1.
        mutating func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 10_000) / 10_000
        }

        mutating func float() -> Float { Float(next()) }
    }

    /// Un plancher : `lames` lames dans la largeur de l'image, qui filent vers le fond de la pièce. `tone` : la
    /// couleur du bois ; `grain` : celle du fil ; `joint` : celle des joints entre les lames.
    static func planks(lames: Int, tone: UIColor, grain: UIColor, joint: UIColor, seed: UInt64) -> UIImage {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = tone.getRed(&r, green: &g, blue: &b, alpha: &a)
        let red: CGFloat = r, green: CGFloat = g, blue: CGFloat = b
        return Paint.draw(width: 512, height: 512) { c, size in
            var dice = Dice(seed)
            let w: CGFloat = size.width / CGFloat(lames)
            for i in 0..<lames {
                // Chaque lame a son ton.
                let k: CGFloat = 0.9 + dice.next() * 0.2
                c.setFillColor(UIColor(red: min(1, red * k), green: min(1, green * k), blue: min(1, blue * k), alpha: 1).cgColor)
                c.fill(CGRect(x: CGFloat(i) * w, y: 0, width: w, height: size.height))
                // Le fil du bois
                for _ in 0..<22 {
                    let x: CGFloat = CGFloat(i) * w + dice.next() * w
                    let lean: CGFloat = (dice.next() - 0.5) * 6
                    c.setStrokeColor(grain.withAlphaComponent(0.05 + dice.next() * 0.1).cgColor)
                    c.setLineWidth(1 + dice.next() * 2)
                    c.move(to: CGPoint(x: x, y: 0))
                    c.addLine(to: CGPoint(x: x + lean, y: size.height))
                    c.strokePath()
                }
                // Le joint entre deux lames, et un bout de lame
                let cut: CGFloat = dice.next() * size.height
                c.setFillColor(joint.cgColor)
                c.fill(CGRect(x: CGFloat(i) * w - 1.5, y: 0, width: 3, height: size.height))
                c.fill(CGRect(x: CGFloat(i) * w, y: cut, width: w, height: 2.5))
            }
        }
    }
}

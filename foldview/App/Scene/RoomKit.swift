import Projection
import SceneKit
import UIKit
import simd

// MARK: - La boîte à outils des décors et des objets de la pièce
//
// Tout est en mètres, dans le repère de la pièce : x vers la droite, y vers le haut, z vers le spectateur.
// La pièce est petite (la taille de l'écran) : un objet fait quelques centimètres.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Les matières.
enum Paint {
    /// Une surface mate : murs, bois, tissu.
    static func matte(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = color
        return m
    }

    /// Une surface brillante : plastique, laque, céramique.
    static func gloss(_ color: UIColor, shine: CGFloat = 0.5) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = UIColor(white: shine, alpha: 1)
        m.shininess = 60
        return m
    }

    /// Une surface qui éclaire d'elle-même : néon, chiffres lumineux, écran. Elle ne dépend pas des lampes.
    static func glow(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.emission.contents = color
        return m
    }

    /// Du verre : presque transparent, avec un reflet.
    static func glass(tint: UIColor = UIColor(hex: 0xBFE6F2), opacity: CGFloat = 0.18) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = tint
        m.specular.contents = UIColor.white
        m.shininess = 90
        m.transparency = opacity
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }

    /// Une image posée sur une surface. `tile` : elle se répète.
    static func image(_ image: UIImage, tile: Bool = false, lit: Bool = true) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = lit ? .lambert : .constant
        m.diffuse.contents = image
        if tile {
            m.diffuse.wrapS = .repeat
            m.diffuse.wrapT = .repeat
        }
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 16
        return m
    }

    /// Dessine une image : pour les textures faites en code (bois, papier peint, cadrans).
    static func draw(width: Int, height: Int, opaque: Bool = true, _ body: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        // Toujours 8 bits par couleur : laissé libre, le système choisit parfois un format étendu que le moteur 3D
        // refuse au moment d'en faire une texture, et qui pèse quatre fois plus lourd pour rien.
        format.preferredRange = .standard
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext, size) }
    }
}

/// Les formes.
enum Build {
    /// Un pan plat à quatre coins (dans l'ordre, en tournant). `uv` : les coordonnées de texture de chaque coin ;
    /// sans elles, l'image est étirée sur le pan. Visible des deux côtés. La matière est copiée, sauf si `shared`.
    static func panel(_ corners: [Vec3], uv: [Vec2]? = nil, material: SCNMaterial, shared: Bool = false) -> SCNNode {
        let normal = simd_normalize(simd_cross(corners[1] - corners[0], corners[3] - corners[0]))
        let positions = corners.map { SCNVector3($0.x, $0.y, $0.z) }
        let normals = [SCNVector3](repeating: SCNVector3(normal.x, normal.y, normal.z), count: 4)
        let coordinates = (uv ?? [Vec2(0, 1), Vec2(1, 1), Vec2(1, 0), Vec2(0, 0)]).map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals),
                                             SCNGeometrySource(textureCoordinates: coordinates)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let copy = shared ? material : (material.copy() as? SCNMaterial ?? material)
        copy.isDoubleSided = true
        geometry.materials = [copy]
        return SCNNode(geometry: geometry)
    }

    /// Une boîte, donnée par sa taille et son centre.
    static func box(_ size: Vec3, at center: Vec3, material: SCNMaterial, chamfer: Float = 0) -> SCNNode {
        let box = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: CGFloat(chamfer))
        box.materials = [material]
        let node = SCNNode(geometry: box)
        node.simdPosition = center
        return node
    }

    /// Un cylindre debout (axe vertical), donné par son rayon, sa hauteur et son centre.
    static func cylinder(radius: Float, height: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let cylinder = SCNCylinder(radius: CGFloat(radius), height: CGFloat(height))
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = center
        return node
    }

    static func sphere(radius: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let sphere = SCNSphere(radius: CGFloat(radius))
        sphere.materials = [material]
        let node = SCNNode(geometry: sphere)
        node.simdPosition = center
        return node
    }

    /// Du texte en volume, centré sur son nœud. `height` : la hauteur des capitales, en mètres ; `depth` : l'épaisseur.
    static func text(_ string: String, height: Float, depth: Float, font: UIFont = .systemFont(ofSize: 10, weight: .heavy),
                     material: SCNMaterial) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: CGFloat(depth / height * Float(font.capHeight)))
        text.font = font
        text.flatness = 0.05
        text.materials = [material]
        let shape = SCNNode(geometry: text)
        let (low, high) = text.boundingBox
        let scale = height / Float(max(0.001, font.capHeight))
        shape.simdScale = Vec3(repeating: scale)
        shape.simdPosition = Vec3(-(low.x + high.x) / 2 * scale, -(low.y + high.y) / 2 * scale, -(low.z + high.z) / 2 * scale)
        let holder = SCNNode()
        holder.addChildNode(shape)
        return holder
    }

    /// Les murs, le sol et le plafond d'une pièce ordinaire, d'un seul geste. Les images se répètent tous les `tile`
    /// mètres (une image de plancher de 512 px avec `tile` = 0,04 : quatre centimètres de vrai plancher), à l'endroit
    /// sur les murs. Les murs débordent d'un millimètre autour de la vitre : on ne voit jamais le vide derrière eux.
    ///
    /// Les cinq premiers pans sont toujours, dans l'ordre : le sol, le mur du fond, le mur gauche, le mur droit, le
    /// plafond, chacun avec sa copie de la matière. Sur l'iPhone Duo à moitié plié, le sol est la moitié couchée et
    /// les murs de côté ne commencent qu'à la pliure, derrière la moitié relevée.
    static func shell(_ anchors: RoomAnchors, floor: SCNMaterial, back: SCNMaterial, sides: SCNMaterial,
                      ceiling: SCNMaterial? = nil, tile: Float = 0.05) -> SCNNode {
        let b = anchors.box, m: Float = 0.001
        let x0 = b.minX - m, x1 = b.maxX + m, y0 = b.floorY, y1 = b.ceilingY + m, z0 = b.frontZ, z1 = b.backZ
        // Le plafond et le haut des murs de côté partent du bord haut de l'écran, jamais de devant la vitre.
        let zt = anchors.layout.ceilingFrontZ
        let node = SCNNode()
        func own(_ material: SCNMaterial) -> SCNMaterial { material.copy() as? SCNMaterial ?? material }
        // Le sol brille un peu : le reflet des lampes y glisse quand la tête bouge.
        let ground = own(floor)
        if ground.lightingModel == .lambert {
            ground.lightingModel = .blinn
            ground.specular.contents = UIColor(white: 0.16, alpha: 1)
            ground.shininess = 28
        }
        let left = own(sides), right = own(sides)
        func uv(_ a: Float, _ c: Float) -> Vec2 { Vec2(a / tile, -c / tile) }
        func add(_ corners: [Vec3], _ coordinates: [Vec2], _ material: SCNMaterial, shared: Bool = true) {
            node.addChildNode(panel(corners, uv: coordinates, material: material, shared: shared))
        }
        add([Vec3(x0, y0, z0 + m), Vec3(x1, y0, z0 + m), Vec3(x1, y0, z1), Vec3(x0, y0, z1)],
            [uv(x0, -z0), uv(x1, -z0), uv(x1, -z1), uv(x0, -z1)], ground)
        add([Vec3(x0, y0, z1), Vec3(x1, y0, z1), Vec3(x1, y1, z1), Vec3(x0, y1, z1)],
            [uv(x0, y0), uv(x1, y0), uv(x1, y1), uv(x0, y1)], back, shared: false)
        guard anchors.layout.folded else {
            add([Vec3(x0, y0, z0), Vec3(x0, y0, z1), Vec3(x0, y1, z1), Vec3(x0, y1, zt)],
                [uv(z0, y0), uv(z1, y0), uv(z1, y1), uv(zt, y1)], left)
            add([Vec3(x1, y0, z0), Vec3(x1, y0, z1), Vec3(x1, y1, z1), Vec3(x1, y1, zt)],
                [uv(-z0, y0), uv(-z1, y0), uv(-z1, y1), uv(-zt, y1)], right)
            add([Vec3(x0, y1, zt), Vec3(x1, y1, zt), Vec3(x1, y1, z1), Vec3(x0, y1, z1)],
                [uv(x0, zt), uv(x1, zt), uv(x1, z1), uv(x0, z1)], ceiling ?? sides, shared: false)
            return node
        }
        // Plié : le sol est la moitié couchée, il n'y a rien dessous. Les murs de côté sont derrière la moitié relevée,
        // de la pliure au fond, hors de l'écran quand on regarde de face.
        let desk: Float = max(y0, 0)
        add([Vec3(x0, desk, 0), Vec3(x0, desk, z1), Vec3(x0, y1, z1), Vec3(x0, y1, zt)],
            [uv(0, desk), uv(z1, desk), uv(z1, y1), uv(zt, y1)], left)
        add([Vec3(x1, desk, 0), Vec3(x1, desk, z1), Vec3(x1, y1, z1), Vec3(x1, y1, zt)],
            [uv(0, desk), uv(-z1, desk), uv(-z1, y1), uv(-zt, y1)], right)
        add([Vec3(x0, y1, zt), Vec3(x1, y1, zt), Vec3(x1, y1, z1), Vec3(x0, y1, z1)],
            [uv(x0, zt), uv(x1, zt), uv(x1, z1), uv(x0, z1)], ceiling ?? sides, shared: false)
        return node
    }

    /// Une lampe ponctuelle. `reach` : jusqu'où elle éclaire, en mètres.
    static func lamp(color: UIColor = .white, intensity: CGFloat, reach: Float, at position: Vec3) -> SCNNode {
        let light = SCNLight()
        light.type = .omni
        light.color = color
        light.intensity = intensity
        light.attenuationStartDistance = CGFloat(reach * 0.25)
        light.attenuationEndDistance = CGFloat(reach)
        let node = SCNNode()
        node.light = light
        node.simdPosition = position
        return node
    }
}

/// Où poser un objet : sur quelle surface, à quel endroit, à quelle taille.
struct Placement: Codable, Equatable {
    enum Surface: String, Codable { case floor, backWall, leftWall, rightWall }

    var surface: Surface = .floor
    /// Sur le sol et le mur du fond : de 0 (à gauche) à 1 (à droite). Sur un mur de côté : de 0 (près de l'écran) à 1 (au fond).
    var u: Float = 0.5
    /// Sur le sol : de 0 (au pied de l'écran) à 1 (au fond). Sur un mur : de 0 (le sol) à 1 (le plafond).
    var v: Float = 0.5
    /// 1 : la taille prévue par l'objet.
    var scale: Float = 1
    /// L'objet tourné sur lui-même, en radians : autour de la verticale sur le sol, dans le plan du mur sur un mur.
    var turn: Float = 0

    static func floor(_ u: Float, _ v: Float, scale: Float = 1, turn: Float = 0) -> Placement {
        Placement(surface: .floor, u: u, v: v, scale: scale, turn: turn)
    }

    static func wall(_ surface: Surface, _ u: Float, _ v: Float, scale: Float = 1) -> Placement {
        Placement(surface: surface, u: u, v: v, scale: scale, turn: 0)
    }
}

/// Les places qu'un décor prévoit pour les objets de l'app.
enum Slot: String, CaseIterable, Codable {
    /// L'horloge.
    case clock
    /// Le compte à rebours du minuteur.
    case countdown
    /// L'aquarium.
    case aquarium
    /// Le centre du groupe de cadres photo.
    case frames
    /// La fenêtre par laquelle on voit le ciel et la météo.
    case window
    /// Le personnage et son petit bureau.
    case character
    /// Le pense-bête du prochain rendez-vous.
    case note
    /// L'affiche du morceau en cours.
    case poster
    /// L'enceinte.
    case speaker
    /// Le sablier du mode concentration.
    case focus
}

/// Les endroits de la pièce, pour y poser les choses sans connaître ses dimensions.
///
/// À savoir avant de placer quoi que ce soit : l'écran penche en arrière et le spectateur est assis plus haut que lui.
/// Il regarde donc la pièce d'en haut et de face, comme une maquette : le sol est ce qu'il voit le mieux ; du mur du
/// fond, il ne voit que le bas (`backWallVisible`), le haut étant caché par le bord supérieur de l'écran ; il ne voit
/// jamais le plafond. Ce qui doit se lire d'un coup d'œil (l'heure) se pose sur le sol ou en bas du mur du fond.
struct RoomAnchors: Equatable {
    let layout: RoomLayout
    /// Les places prévues par le décor du moment.
    var spots: [Slot: Placement] = [:]
    /// De combien le décor grossit les modèles 3D importés (1 : la taille ordinaire ; la pièce vide les montre en grand).
    var showcase: Float = 1

    var box: RoomBox { layout.box }
    /// La taille de référence des objets : le petit côté de la pièce.
    var unit: Float { layout.unit ?? min(box.width, box.height) }
    var width: Float { box.width }
    var height: Float { box.height }
    var depth: Float { box.depth }
    var floorY: Float { box.floorY }
    /// iPhone Duo à moitié plié : la pièce est vue par les deux moitiés (voir `RoomLayout.deck`).
    var folded: Bool { layout.folded }

    /// Jusqu'où un mur de côté avance vers le spectateur, à la hauteur `y` (dans la pièce), sans passer devant la
    /// vitre : elle penche en arrière, et sur l'iPhone Duo plié elle a deux pans. Ce qui longe un mur s'arrête là.
    func wallFrontZ(at y: Float) -> Float {
        let top = min(box.frontZ, layout.ceilingFrontZ)
        if folded {
            guard y > 0, box.ceilingY > 0.0001 else { return box.frontZ }
            return layout.ceilingFrontZ * min(1, y / box.ceilingY)
        }
        guard box.height > 0.0001 else { return box.frontZ }
        let t = max(0, min(1, (y - box.floorY) / box.height))
        return box.frontZ + (top - box.frontZ) * t
    }

    /// Jusqu'à quelle hauteur au-dessus du sol monte un mur de côté, à la profondeur `z`, pour la même raison.
    func wallReach(at z: Float) -> Float {
        let top = min(box.frontZ, layout.ceilingFrontZ)
        if folded {
            guard z < 0 else { return -box.floorY }
            guard top < -0.0001 else { return box.height }
            return -box.floorY + box.ceilingY * min(1, z / top)
        }
        let lean = box.frontZ - top
        guard lean > 0.0001 else { return box.height }
        return max(0, min(box.height, box.height * (box.frontZ - z) / lean))
    }

    /// La profondeur d'un point du sol ou d'un mur de côté. `back` : de 0 (au pied de l'écran) à 1 (mur du fond).
    /// Sur l'iPhone Duo plié, 0,5 tombe sur la pliure : la première moitié du chemin est sous la moitié posée à plat,
    /// la seconde derrière la moitié relevée. Ce qu'un décor pose « au milieu » se dresse donc dans le pli.
    func z(back: Float) -> Float {
        guard folded else { return box.frontZ - box.depth * back }
        return back <= 0.5 ? box.frontZ * (1 - back * 2) : box.backZ * (back * 2 - 1)
    }

    /// L'inverse de `z(back:)`.
    func back(z: Float) -> Float {
        guard folded else { return (box.frontZ - z) / max(0.0001, box.depth) }
        return z >= 0 ? 0.5 * (1 - z / max(0.0001, box.frontZ)) : 0.5 * (1 + z / min(-0.0001, box.backZ))
    }

    /// Un point du sol. `across` : de 0 (mur gauche) à 1 (mur droit). `back` : de 0 (au pied de l'écran) à 1 (mur du fond).
    func floor(_ across: Float, _ back: Float) -> Vec3 {
        Vec3(box.minX + box.width * across, box.floorY, z(back: back))
    }

    /// Un point du mur du fond. `up` : de 0 (le sol) à 1 (le plafond).
    func backWall(_ across: Float, _ up: Float) -> Vec3 {
        Vec3(box.minX + box.width * across, box.floorY + box.height * up, box.backZ)
    }

    /// Un point du mur gauche ou du mur droit.
    func leftWall(_ back: Float, _ up: Float) -> Vec3 {
        Vec3(box.minX, box.floorY + box.height * up, z(back: back))
    }

    func rightWall(_ back: Float, _ up: Float) -> Vec3 {
        Vec3(box.maxX, box.floorY + box.height * up, z(back: back))
    }

    /// La part du mur du fond (de 0 à 1 en partant du sol) qu'on voit depuis la position de repos des yeux.
    var backWallVisible: Float {
        let eye = WindowRig.restEye(for: layout.window)
        let top = (layout.window.topLeft + layout.window.topRight) / 2
        // Le rayon qui passe par le bord haut de l'écran : à quelle hauteur touche-t-il le mur du fond ?
        let run = top.z - eye.z
        guard abs(run) > 1e-5, box.height > 1e-5 else { return 1 }
        let y = eye.y + (top.y - eye.y) * (box.backZ - eye.z) / run
        return max(0.1, min(1, (y - box.floorY) / box.height))
    }

    // MARK: Les emplacements

    /// La place que le décor prévoit pour cet objet.
    func spot(_ slot: Slot) -> Placement {
        var place = spots[slot] ?? RoomAnchors.usualSpot(slot, visible: backWallVisible)
        guard folded else { return place }
        if slot == .clock, place.surface == .floor, place.v > 0.3, place.v < 0.75 {
            // iPhone Duo plié : l'horloge se dresse sur la pliure, grande, le pied sur la moitié couchée et le cadran
            // devant la moitié relevée. C'est elle qui donne le relief : elle sort de l'écran comme un objet posé là.
            place.v = 0.46
            place.scale *= 1.5
        }
        // Les murs de côté sont hors de l'écran : ce qui s'y accroche passe sur le mur du fond, près du bord.
        if place.surface == .leftWall || place.surface == .rightWall {
            place = .wall(.backWall, place.surface == .leftWall ? 0.1 : 0.9, place.v, scale: place.scale * 0.85)
        }
        return place
    }

    /// Les places d'une pièce ordinaire. `visible` : la part du mur du fond qu'on voit (voir `backWallVisible`).
    static func usualSpot(_ slot: Slot, visible: Float) -> Placement {
        switch slot {
        case .clock: return .floor(0.5, 0.55)
        case .countdown: return .floor(0.5, 0.16, scale: 0.7)
        case .focus: return .floor(0.2, 0.22, scale: 0.8)
        case .aquarium: return .floor(0.2, 0.7)
        case .character: return .floor(0.8, 0.5)
        case .speaker: return .floor(0.86, 0.86)
        case .frames: return .wall(.backWall, 0.36, visible * 0.58)
        case .window: return .wall(.backWall, 0.76, visible * 0.56)
        case .note: return .wall(.rightWall, 0.55, visible * 0.5)
        case .poster: return .wall(.leftWall, 0.55, visible * 0.5)
        }
    }

    /// Le point de la pièce où se pose un objet.
    func point(_ p: Placement) -> Vec3 {
        switch p.surface {
        case .floor: return floor(p.u, p.v)
        case .backWall: return backWall(p.u, p.v)
        case .leftWall: return leftWall(p.u, p.v)
        case .rightWall: return rightWall(p.u, p.v)
        }
    }

    /// La pose d'un objet dans la pièce : sa place, son orientation et sa taille (1 dans le repère de l'objet = `unit`
    /// mètres × `scale`). Dans son propre repère, un objet posé au sol a les pieds à l'origine, y vers le haut et z vers
    /// le spectateur ; un objet accroché à un mur a le dos à l'origine, y vers le haut et z qui sort du mur.
    func transform(_ p: Placement) -> simd_float4x4 {
        let facing: simd_quatf
        switch p.surface {
        case .floor: facing = simd_quatf(angle: p.turn, axis: Vec3(0, 1, 0))
        case .backWall: facing = simd_quatf(angle: p.turn, axis: Vec3(0, 0, 1))
        case .leftWall: facing = simd_quatf(angle: .pi / 2, axis: Vec3(0, 1, 0)) * simd_quatf(angle: p.turn, axis: Vec3(0, 0, 1))
        case .rightWall: facing = simd_quatf(angle: -.pi / 2, axis: Vec3(0, 1, 0)) * simd_quatf(angle: p.turn, axis: Vec3(0, 0, 1))
        }
        let size = max(0.0001, unit * p.scale)
        var m = simd_float4x4(facing) * simd_float4x4(diagonal: SIMD4<Float>(size, size, size, 1))
        let at = point(p)
        m.columns.3 = SIMD4<Float>(at.x, at.y, at.z, 1)
        return m
    }

    /// Le plan de la surface (un point et sa normale, vers l'intérieur de la pièce) : pour y faire glisser un objet.
    func plane(_ surface: Placement.Surface) -> (point: Vec3, normal: Vec3) {
        switch surface {
        case .floor: return (Vec3(0, box.floorY, 0), Vec3(0, 1, 0))
        case .backWall: return (Vec3(0, 0, box.backZ), Vec3(0, 0, 1))
        case .leftWall: return (Vec3(box.minX, 0, 0), Vec3(1, 0, 0))
        case .rightWall: return (Vec3(box.maxX, 0, 0), Vec3(-1, 0, 0))
        }
    }

    /// L'inverse de `point` : les coordonnées (u, v) d'un point de la pièce sur cette surface.
    func coordinates(of point: Vec3, on surface: Placement.Surface) -> Vec2 {
        let across = (point.x - box.minX) / max(0.0001, box.width)
        let up = (point.y - box.floorY) / max(0.0001, box.height)
        let back = back(z: point.z)
        switch surface {
        case .floor: return Vec2(across, back)
        case .backWall: return Vec2(across, up)
        case .leftWall, .rightWall: return Vec2(back, up)
        }
    }
}

extension SCNNode {
    /// Réunit toutes les pièces du nœud en une seule géométrie par matière, comme `flattenedClone`, mais en comptant
    /// la place de chaque pièce depuis la racine. `flattenedClone` seul oublie la position des nœuds intermédiaires :
    /// un paquet cadeau ou une citrouille montés dans leur propre repère retombaient au centre de la pièce.
    func flat() -> SCNNode {
        let holder = SCNNode()
        if let own = geometry {
            holder.addChildNode(SCNNode(geometry: own))
        }
        func gather(_ parent: SCNNode, _ base: simd_float4x4) {
            for child in parent.childNodes {
                let place: simd_float4x4 = base * child.simdTransform
                if let shape = child.geometry {
                    let piece = SCNNode(geometry: shape)
                    piece.simdTransform = place
                    holder.addChildNode(piece)
                }
                gather(child, place)
            }
        }
        gather(self, matrix_identity_float4x4)
        let result = holder.flattenedClone()
        result.name = name
        result.simdTransform = simdTransform
        result.castsShadow = castsShadow
        result.renderingOrder = renderingOrder
        result.categoryBitMask = categoryBitMask
        result.opacity = opacity
        return result
    }
}

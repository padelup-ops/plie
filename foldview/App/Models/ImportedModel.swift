import Foundation
import Projection
import SceneKit
import UIKit
import simd

/// Un modèle 3D importé par l'utilisateur, posé sur le sol de la pièce.
///
/// Objet de sol (voir `RoomAnchors.transform`) : pieds à l'origine, y vers le haut, face vers +z. Quels que soient les
/// unités et l'origine du fichier, le modèle est recentré (le bas de sa boîte englobante à y = 0, son milieu sur l'axe
/// vertical) et mis à l'échelle pour que son plus grand côté fasse `ImportedModel.size`. Il garde ses matières, ses
/// textures et ses animations, jouées en boucle. Ses lampes et ses caméras sont retirées : la pièce a les siennes.
///
/// Le fichier se lit hors du fil principal (`load`). Ce qui en sort (`Loaded`) devient un objet de la pièce, qu'on ne
/// touche plus ensuite que par `stage.change`.
final class ImportedModel: Placeable {
    let node = SCNNode()
    /// Les décors ne prévoient pas de place pour les objets importés : c'est le pupitre qui leur en donne une
    /// (`ModelDesk`). Celle-ci ne sert que si l'utilisateur « remet » l'objet à la place du décor.
    let slot: Slot = .focus
    var placement: Placement?

    /// L'objet tourne lentement sur lui-même, comme sur un présentoir.
    var spins: Bool
    /// Le nombre de triangles du modèle.
    let triangles: Int
    /// Un modèle très détaillé : il est accepté, mais la pièce peut ralentir.
    var heavy: Bool { triangles > ImportedModel.heavyTriangles }

    /// Le plus grand côté de l'objet, en repère « unité » (1 = le petit côté de la pièce).
    static let size: Float = 0.36
    /// Au-delà, le modèle est signalé comme lourd.
    static let heavyTriangles: Int = 400_000
    /// Les formats qu'on tente de lire, par extension de fichier (en minuscules).
    static let extensions: [String] = ["usdz", "usd", "usda", "usdc", "scn", "obj", "dae"]
    /// La vitesse du présentoir : un tour en vingt-quatre secondes.
    private static let spinRate: Float = 2 * Float.pi / 24

    /// Ce qui tourne quand l'objet est sur son présentoir.
    private let turntable = SCNNode()
    private var angle: Float = 0

    /// La hauteur du modèle dans son propre repère, après mise à l'échelle.
    let height: Float
    /// La diagonale de son empreinte au sol, après mise à l'échelle.
    let girth: Float

    /// L'orientation donnée au doigt dans la scène vide : autour de la verticale, et bascule vers le spectateur (radians).
    private var handYaw: Float = 0
    private var handTilt: Float = 0
    /// L'élan laissé par un geste lancé, en radians par seconde.
    var fling: Float = 0
    /// L'orientation a changé : à reposer à la prochaine image.
    private var dirty = false

    /// Pourquoi un fichier n'a rien donné.
    enum Failure: Error {
        /// SceneKit ne sait pas le lire.
        case unreadable
        /// Il se lit, mais il n'y a rien à montrer dedans.
        case empty
    }

    /// Un modèle lu, recentré et mis à l'échelle, prêt à devenir un objet de la pièce. Il ne sert qu'une fois.
    struct Loaded: @unchecked Sendable {
        fileprivate let node: SCNNode
        let triangles: Int
        let height: Float
        let girth: Float
    }

    init(_ loaded: Loaded, spins: Bool) {
        self.spins = spins
        triangles = loaded.triangles
        height = loaded.height
        girth = loaded.girth
        // L'objet tourne autour de son centre, pas de ses pieds : le plateau est à mi-hauteur, l'objet redescendu d'autant.
        let seat = SCNNode()
        seat.simdPosition = Vec3(0, -height / 2, 0)
        seat.addChildNode(loaded.node)
        turntable.simdPosition = Vec3(0, height / 2, 0)
        turntable.addChildNode(seat)
        node.addChildNode(turntable)
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        // La pièce vide montre les objets en grand : même place, taille multipliée par le décor.
        var place: Placement = placement ?? anchors.spot(slot)
        place.scale *= anchors.showcase
        node.simdTransform = anchors.transform(place)
        // Hors de la scène vide, l'objet se remet droit.
        if anchors.showcase <= 1, handYaw != 0 || handTilt != 0 || fling != 0 { resetHand() }
    }

    /// Le doigt fait tourner l'objet. La bascule s'arrête avant l'horizontale : au-delà, on ne sait plus où est le haut.
    func turnByHand(yaw: Float, tilt: Float) {
        handYaw = (handYaw + yaw).truncatingRemainder(dividingBy: 2 * Float.pi)
        handTilt = max(-1.35, min(1.35, handTilt + tilt))
        fling = 0
        dirty = true
    }

    /// L'objet se remet droit, de face.
    func resetHand() {
        handYaw = 0
        handTilt = 0
        fling = 0
        dirty = true
    }

    func update(_ frame: RoomFrame) {
        let turn: Float = 2 * Float.pi
        let dt: Float = min(frame.dt, 0.1)
        var moved = false
        if spins {
            angle += dt * ImportedModel.spinRate
            if angle >= turn { angle -= turn }
            moved = true
        } else if angle != 0 {
            // Le présentoir s'arrête : l'objet revient de face par le plus court, là où l'utilisateur l'a orienté.
            let target: Float = angle > Float.pi ? turn : 0
            angle += (target - angle) * min(1, dt * 4)
            if abs(target - angle) < 0.002 { angle = 0 }
            moved = true
        }
        // L'élan lancé par le doigt.
        if fling != 0 {
            handYaw = (handYaw + fling * dt).truncatingRemainder(dividingBy: 2 * Float.pi)
            fling *= exp(-1.6 * dt)
            if abs(fling) < 0.05 { fling = 0 }
            moved = true
        }
        guard moved || dirty else { return }
        dirty = false
        pose()
    }

    /// Oriente l'objet : le présentoir, puis ce que le doigt a ajouté.
    private func pose() {
        // Basculé, l'objet passerait à travers le sol : il se soulève juste assez pour que son point le plus bas le frôle.
        let lift: Float = max(0, height / 2 * (cos(handTilt) - 1) + girth / 2 * abs(sin(handTilt)))
        turntable.simdPosition = Vec3(0, height / 2 + lift, 0)
        turntable.simdOrientation = simd_quatf(angle: handTilt, axis: Vec3(1, 0, 0)) * simd_quatf(angle: angle + handYaw, axis: Vec3(0, 1, 0))
    }

    // MARK: Lire un fichier

    /// Lit un fichier de modèle hors du fil principal. Les formats : voir `extensions` ; c'est SceneKit qui dit s'il
    /// sait vraiment lire celui-ci.
    static func load(_ url: URL) async -> Result<Loaded, Failure> {
        let task: Task<Result<Loaded, Failure>, Never> = Task.detached(priority: .userInitiated) {
            ImportedModel.read(url)
        }
        return await task.value
    }

    private static func read(_ url: URL) -> Result<Loaded, Failure> {
        let options: [SCNSceneSource.LoadingOption: Any] = [
            .animationImportPolicy: SCNSceneSource.AnimationImportPolicy.playRepeatedly,
            .convertToYUp: true,
            .createNormalsIfAbsent: true,
        ]
        guard let scene = try? SCNScene(url: url, options: options) else { return .failure(.unreadable) }
        // Tout le contenu de la scène passe dans un seul nœud, sans rien fondre : les matières, les squelettes et
        // les animations restent tels quels.
        let content = SCNNode()
        content.simdTransform = scene.rootNode.simdTransform
        for child in scene.rootNode.childNodes { content.addChildNode(child) }
        guard let loaded = ImportedModel.prepare(content) else { return .failure(.empty) }
        return .success(loaded)
    }

    /// Nettoie le contenu d'un modèle, le mesure, puis le recentre et le met à l'échelle. `nil` s'il n'y a aucune
    /// forme dedans.
    private static func prepare(_ content: SCNNode) -> Loaded? {
        let fitted = SCNNode()
        fitted.addChildNode(content)

        var low = Vec3(repeating: Float.greatestFiniteMagnitude)
        var high = Vec3(repeating: -Float.greatestFiniteMagnitude)
        var triangles: Int = 0
        var boned = false
        func include(_ point: Vec3) {
            guard point.x.isFinite, point.y.isFinite, point.z.isFinite else { return }
            low = simd_min(low, point)
            high = simd_max(high, point)
        }
        ImportedModel.visit(content) { child in
            // La lumière de la pièce est celle de la scène ; une caméra ou un corps physique n'ont rien à faire ici.
            child.light = nil
            child.camera = nil
            child.physicsBody = nil
            child.castsShadow = true
            ImportedModel.loopAnimations(of: child)
            guard let geometry = child.geometry else { return }
            triangles += ImportedModel.triangleCount(geometry)
            if let skinner = child.skinner, skinner.bones.count > 1 {
                // Une forme tenue par un squelette est dessinée là où sont ses os, pas là où est son nœud : on
                // mesure donc les os.
                for bone in skinner.bones {
                    include(bone.simdConvertPosition(Vec3(0, 0, 0), to: fitted))
                }
                boned = true
                return
            }
            let box = geometry.boundingBox
            let a: SCNVector3 = box.min
            let b: SCNVector3 = box.max
            for corner in 0..<8 {
                let x: Float = (corner & 1) == 0 ? a.x : b.x
                let y: Float = (corner & 2) == 0 ? a.y : b.y
                let z: Float = (corner & 4) == 0 ? a.z : b.z
                include(child.simdConvertPosition(Vec3(x, y, z), to: fitted))
            }
        }

        var extent: Vec3 = high - low
        var largest: Float = max(extent.x, max(extent.y, extent.z))
        guard largest.isFinite, largest > 1e-9 else { return nil }
        if boned {
            // Les os s'arrêtent sous la peau : un peu de marge sur les côtés et au-dessus. Pas en dessous, les pieds
            // doivent toucher le sol.
            let pad: Float = largest * 0.06
            low.x -= pad
            low.z -= pad
            high += Vec3(repeating: pad)
            extent = high - low
            largest = max(extent.x, max(extent.y, extent.z))
        }

        // Le bas de la boîte à y = 0, son milieu sur l'axe vertical, son plus grand côté à la taille prévue.
        let scale: Float = ImportedModel.size / largest
        let foot = Vec3((low.x + high.x) / 2, low.y, (low.z + high.z) / 2)
        fitted.simdScale = Vec3(repeating: scale)
        fitted.simdPosition = foot * (-scale)
        // Hauteur et diagonale de l'empreinte, après mise à l'échelle.
        let height: Float = extent.y * scale
        let girth: Float = (extent.x * extent.x + extent.z * extent.z).squareRoot() * scale
        return Loaded(node: fitted, triangles: triangles, height: height, girth: girth)
    }

    /// Parcourt un nœud et ses descendants, sans entrer dans ce qui est caché.
    private static func visit(_ node: SCNNode, _ body: (SCNNode) -> Void) {
        if node.isHidden { return }
        body(node)
        for child in node.childNodes { ImportedModel.visit(child, body) }
    }

    /// Fait jouer en boucle les animations d'un nœud. Elles suivent l'horloge du système et non le temps de la scène
    /// d'origine, qui n'avance plus une fois le modèle sorti de son fichier.
    private static func loopAnimations(of node: SCNNode) {
        for key in node.animationKeys {
            guard let player = node.animationPlayer(forKey: key) else { continue }
            let animation: SCNAnimation = player.animation
            animation.repeatCount = CGFloat.infinity
            animation.isRemovedOnCompletion = false
            animation.usesSceneTimeBase = false
            let fresh = SCNAnimationPlayer(animation: animation)
            node.removeAnimation(forKey: key)
            node.addAnimationPlayer(fresh, forKey: key)
            fresh.play()
        }
    }

    /// Le nombre de triangles d'une forme. Un polygone quelconque compte pour deux.
    private static func triangleCount(_ geometry: SCNGeometry) -> Int {
        var count: Int = 0
        for element in geometry.elements {
            switch element.primitiveType {
            case .triangles, .triangleStrip: count += element.primitiveCount
            case .polygon: count += element.primitiveCount * 2
            default: break
            }
        }
        return count
    }

    // MARK: L'objet d'exemple

    #if DEBUG
    /// Pour les captures : une petite fusée faite de formes simples, sans fichier. Elle passe par le même chemin qu'un
    /// modèle importé (mesure, recentrage, mise à l'échelle).
    static func sample(spins: Bool) -> ImportedModel? {
        let content = SCNNode()
        let hull: SCNMaterial = Paint.gloss(UIColor(hex: 0xF3F1EA), shine: 0.7)
        let red: SCNMaterial = Paint.gloss(UIColor(hex: 0xE2553F), shine: 0.6)
        let dark: SCNMaterial = Paint.gloss(UIColor(hex: 0x2C3440), shine: 0.4)
        let pane: SCNMaterial = Paint.gloss(UIColor(hex: 0x6CC7EA), shine: 0.9)
        let fire: SCNMaterial = Paint.glow(UIColor(hex: 0xFFB648))

        // Le corps et sa bande rouge
        content.addChildNode(Build.cylinder(radius: 0.16, height: 0.5, at: Vec3(0, 0.45, 0), material: hull))
        content.addChildNode(Build.cylinder(radius: 0.164, height: 0.05, at: Vec3(0, 0.655, 0), material: red))
        // La pointe
        let nose = SCNCone(topRadius: 0, bottomRadius: 0.16, height: 0.3)
        nose.materials = [red]
        let noseNode = SCNNode(geometry: nose)
        noseNode.simdPosition = Vec3(0, 0.85, 0)
        content.addChildNode(noseNode)
        // La tuyère et sa flamme
        let nozzle = SCNCone(topRadius: 0.09, bottomRadius: 0.13, height: 0.1)
        nozzle.materials = [dark]
        let nozzleNode = SCNNode(geometry: nozzle)
        nozzleNode.simdPosition = Vec3(0, 0.15, 0)
        content.addChildNode(nozzleNode)
        let flame = SCNCone(topRadius: 0.07, bottomRadius: 0, height: 0.09)
        flame.materials = [fire]
        let flameNode = SCNNode(geometry: flame)
        flameNode.simdPosition = Vec3(0, 0.055, 0)
        content.addChildNode(flameNode)
        // Trois ailerons, sur lesquels elle tient debout. Aucun ne pointe droit vers le spectateur.
        for k in 0..<3 {
            let arm = SCNNode()
            let around: Float = Float(k) * 2 * Float.pi / 3 + Float.pi / 3
            arm.simdEulerAngles = Vec3(0, around, 0)
            arm.addChildNode(Build.box(Vec3(0.03, 0.3, 0.2), at: Vec3(0, 0.15, 0.22), material: red, chamfer: 0.008))
            content.addChildNode(arm)
        }
        // Le hublot et son cerclage, face au spectateur
        let glass: SCNNode = Build.sphere(radius: 0.06, at: Vec3(0, 0.5, 0.142), material: pane)
        glass.simdScale = Vec3(1, 1, 0.35)
        content.addChildNode(glass)
        let ring = SCNTorus(ringRadius: 0.064, pipeRadius: 0.012)
        ring.materials = [dark]
        let ringNode = SCNNode(geometry: ring)
        ringNode.simdPosition = Vec3(0, 0.5, 0.158)
        ringNode.simdEulerAngles = Vec3(Float.pi / 2, 0, 0)
        content.addChildNode(ringNode)

        guard let loaded = ImportedModel.prepare(content) else { return nil }
        return ImportedModel(loaded, spins: spins)
    }
    #endif
}

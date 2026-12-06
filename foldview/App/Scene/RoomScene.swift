import Projection
import SceneKit
import UIKit
import simd

/// La lumière de la pièce. Réglée par l'utilisateur, puis modulée par l'heure du jour, les pauses du mode concentration
/// et le mode nuit (voir `LightDirector`).
struct RoomLight: Equatable {
    /// De 0 (noir) à 1,5 (plein jour).
    var brightness: Float = 1
    /// De 0 (froide, clair de lune) à 1 (chaude, lampe de chevet).
    var warmth: Float = 0.55
    /// D'où vient la lumière principale, en radians : négatif à gauche, positif à droite.
    var azimuth: Float = -0.6
    /// Sa hauteur au-dessus de l'horizon, en radians.
    var height: Float = 0.95
    /// Une teinte imposée (rouge du mode nuit), en rouge, vert, bleu de 0 à 1. `nil` : la couleur vient de `warmth`.
    var tint: SIMD3<Float>?

    var rgb: SIMD3<Float> {
        if let tint { return tint }
        let cold = SIMD3<Float>(0.70, 0.82, 1.0), warm = SIMD3<Float>(1.0, 0.84, 0.64)
        return cold + (warm - cold) * max(0, min(1, warmth))
    }

    var color: UIColor {
        let c = rgb
        return UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }

    /// Un pas vers une autre lumière : les changements se font en fondu.
    func moved(toward other: RoomLight, by k: Float) -> RoomLight {
        var out = other
        out.brightness = brightness + (other.brightness - brightness) * k
        out.warmth = warmth + (other.warmth - warmth) * k
        out.azimuth = azimuth + (other.azimuth - azimuth) * k
        out.height = height + (other.height - height) * k
        // La couleur passe par une teinte tant qu'elle n'est pas arrivée.
        let a = rgb, b = other.rgb
        let color = a + (b - a) * k
        if simd_distance(color, b) < 0.01 { out.tint = other.tint } else { out.tint = color }
        if abs(out.brightness - other.brightness) < 0.003 { out.brightness = other.brightness }
        return out
    }
}

/// Ce qu'un objet de la pièce reçoit à chaque image.
struct RoomFrame {
    let time: TimeInterval
    let dt: Float
    /// Les yeux du spectateur, dans la pièce.
    let eye: Vec3
    /// Un visage est-il suivi en ce moment ?
    let faceVisible: Bool
    let light: RoomLight
}

/// Une chose qui vit dans la pièce : une horloge, un cadre photo, l'aquarium, le personnage…
/// Toutes ses méthodes sont appelées sur le fil du rendu.
protocol RoomFeature: AnyObject {
    var node: SCNNode { get }
    /// La pièce a changé de forme : se replacer. Appelé aussi une première fois à l'arrivée dans la pièce.
    func layout(_ anchors: RoomAnchors)
    func update(_ frame: RoomFrame)
}

/// Un objet que l'utilisateur peut déplacer, agrandir et tourner.
protocol Placeable: RoomFeature {
    /// La place que les décors prévoient pour lui.
    var slot: Slot { get }
    /// La place choisie par l'utilisateur. `nil` : celle du décor.
    var placement: Placement? { get set }
}

extension Placeable {
    /// À appeler dans `layout` : pose le nœud à sa place, à l'échelle de la pièce (voir `RoomAnchors.transform`).
    func settle(_ anchors: RoomAnchors) {
        node.simdTransform = anchors.transform(placement ?? anchors.spot(slot))
    }
}

/// Un décor : les murs, le sol, les meubles, ses lampes.
protocol Decor: RoomFeature {
    /// La lumière de la pièce a changé : le décor règle ses propres lampes et ses matières lumineuses.
    func apply(_ light: RoomLight)
    /// Les places que ce décor réserve aux objets (là où ses meubles laissent de la place). Ce qu'il ne précise pas
    /// prend la place habituelle (`RoomAnchors.usualSpot`).
    func spots(_ anchors: RoomAnchors) -> [Slot: Placement]
    /// De combien ce décor grossit les modèles 3D importés. 1 partout, sauf dans la pièce vide, faite pour les montrer.
    var showcase: Float { get }
}

extension Decor {
    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] { [:] }
    var showcase: Float { 1 }
}

/// La pièce : un décor, des objets, une lumière. C'est elle que la fenêtre montre.
/// On ne la modifie que sur le fil du rendu : depuis l'interface, passer par `WindowRig.perform { … }`.
final class RoomScene: RoomContent {
    let node = SCNNode()

    private var decor: Decor?
    private var features: [String: RoomFeature] = [:]
    private var anchors: RoomAnchors?
    private let key = SCNNode()
    private let ambient = SCNNode()
    /// L'horloge sert de lampe : une lumière douce part d'elle et éclaire le sol et ce qui l'entoure.
    private let glow = SCNNode()
    private var target = RoomLight()
    private var shown = RoomLight()
    private var applied: RoomLight?
    private var layoutNow: RoomLayout?
    var faceVisible = false
    /// Les poussières qui flottent dans la pièce (voir `Motes`).
    private let motes = Motes()
    var showsMotes = true {
        didSet { motes.node.isHidden = !showsMotes }
    }

    private let lock = NSLock()
    private var shared: RoomAnchors?
    /// La forme de la pièce et les places du décor, lisibles depuis n'importe quel fil (pour déplacer un objet au doigt).
    var currentAnchors: RoomAnchors? {
        lock.lock()
        defer { lock.unlock() }
        return shared
    }

    init() {
        let sun = SCNLight()
        sun.type = .directional
        sun.castsShadow = true
        // Un bord net mais pas coupé au couteau. La netteté vient du cadrage de l'ombre sur la pièce (voir `apply`),
        // pas d'une carte plus grande ni de plus d'échantillons : essayés, ils doublaient le temps de rendu.
        sun.shadowRadius = 4
        sun.shadowSampleCount = 8
        sun.shadowColor = UIColor(white: 0, alpha: 0.45)
        sun.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.zNear = 0.01
        sun.zFar = 2
        sun.orthographicScale = 0.3
        sun.shadowBias = 2
        key.light = sun
        node.addChildNode(key)
        let fill = SCNLight()
        fill.type = .ambient
        ambient.light = fill
        node.addChildNode(ambient)
        let lamp = SCNLight()
        lamp.type = .omni
        glow.light = lamp
        glow.isHidden = true
        node.addChildNode(glow)
        node.addChildNode(motes.node)
    }

    /// Pose la lampe de l'horloge juste devant son cadran. À refaire dès que l'horloge change ou bouge.
    private func placeGlow() {
        guard let clock = features[ClockDesk.key], let anchors else {
            glow.isHidden = true
            return
        }
        let at = clock.node.simdTransform * SIMD4<Float>(0, 0.24, 0.3, 1)
        glow.simdPosition = Vec3(at.x, at.y, at.z)
        glow.light?.attenuationStartDistance = CGFloat(anchors.unit * 0.25)
        glow.light?.attenuationEndDistance = CGFloat(anchors.unit * 2.2)
        glow.isHidden = false
    }

    // MARK: Composer la pièce

    func setDecor(_ new: Decor?) {
        decor?.node.removeFromParentNode()
        decor = new
        if let new { node.addChildNode(new.node) }
        // Les places changent avec le décor : tout le monde se replace.
        if let layoutNow { layout(layoutNow) }
        new?.apply(shown)
    }

    /// Pose, remplace ou retire (`nil`) l'objet rangé sous ce nom.
    func setFeature(_ feature: RoomFeature?, key name: String) {
        features[name]?.node.removeFromParentNode()
        features[name] = feature
        guard let feature else {
            if name == ClockDesk.key { placeGlow() }
            return
        }
        node.addChildNode(feature.node)
        if let anchors { feature.layout(anchors) }
        if name == ClockDesk.key { placeGlow() }
    }

    func feature(_ name: String) -> RoomFeature? { features[name] }

    /// Déplace l'objet rangé sous ce nom. `nil` : il retourne à la place prévue par le décor.
    func place(_ name: String, at placement: Placement?) {
        guard let feature = features[name] as? Placeable else { return }
        feature.placement = placement
        if let anchors { feature.layout(anchors) }
        if name == ClockDesk.key { placeGlow() }
    }

    func setLight(_ new: RoomLight, instantly: Bool = false) {
        target = new
        if instantly { shown = new }
    }

    /// Demande à tout le monde de se replacer (après un réglage de position, par exemple).
    func relayout() {
        guard let anchors else { return }
        decor?.layout(anchors)
        for feature in features.values { feature.layout(anchors) }
        placeGlow()
    }

    // MARK: RoomContent

    func layout(_ layout: RoomLayout) {
        layoutNow = layout
        var new = RoomAnchors(layout: layout)
        if let decor {
            new.spots = decor.spots(new)
            new.showcase = decor.showcase
        }
        anchors = new
        lock.lock()
        shared = new
        lock.unlock()
        decor?.layout(new)
        motes.layout(new)
        for feature in features.values { feature.layout(new) }
        placeGlow()
        applied = nil
    }

    func update(time: TimeInterval, dt: Float, eye: Vec3) {
        shown = shown.moved(toward: target, by: dt > 0 ? 1 - exp(-dt * 2.2) : 1)
        if applied != shown {
            applied = shown
            apply(shown)
        }
        let frame = RoomFrame(time: time, dt: dt, eye: eye, faceVisible: faceVisible, light: shown)
        decor?.update(frame)
        if showsMotes { motes.update(frame) }
        for feature in features.values { feature.update(frame) }
    }

    private func apply(_ light: RoomLight) {
        key.light?.color = light.color
        key.light?.intensity = CGFloat(800 * light.brightness)
        ambient.light?.color = light.color
        ambient.light?.intensity = CGFloat(320 * light.brightness)
        // La lampe de l'horloge : un peu plus blanche que la pièce, et elle compte davantage quand la pièce est sombre.
        let c = light.rgb * 0.7 + SIMD3<Float>(repeating: 0.3)
        glow.light?.color = UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
        glow.light?.intensity = CGFloat(260 + 160 * min(1, light.brightness))
        // La lumière vient de devant (du côté du spectateur), de côté et d'en haut.
        let direction = Vec3(sin(light.azimuth) * cos(light.height), sin(light.height), cos(light.azimuth) * cos(light.height))
        let center = anchors?.box.center ?? Vec3(0, 0, 0)
        // Le volume des ombres épouse la pièce : elle ne fait que quelques centimètres, un volume fixe de 60 cm
        // gaspillait presque toute la précision des ombres.
        let reach = max(anchors?.box.width ?? 0.3, max(anchors?.box.height ?? 0.3, anchors?.box.depth ?? 0.3))
        key.light?.orthographicScale = CGFloat(max(0.05, reach * 0.9))
        key.simdPosition = center + direction * max(0.3, reach * 2)
        key.light?.zFar = CGFloat(max(1, reach * 4.5))
        key.simdLook(at: center)
        motes.apply(light)
        decor?.apply(light)
    }
}

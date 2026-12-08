import SceneKit
import UIKit
import simd

// MARK: - La scène

/// Ce qui est montré : la pièce, l'objet exposé et son reflet, les lumières. La scène ne sait rien du spectateur :
/// elle reste où elle est, et c'est le point de vue qui se déplace autour d'elle.
/// Toutes ses méthodes sont appelées par le moteur, sur le fil qui dessine.
final class SceneManager {
    let scene = SCNScene()
    let room = Room()

    private var built: Room.Key?
    private var exhibit: Exhibit?
    private var reflection: Exhibit?
    private var spin: Float = 0
    private var whirl: Float = 0
    /// L'instant où l'objet exposé a été posé sur le plateau.
    private var shownAt: Float = 0
    /// Pour les captures d'écran : l'objet est montré tel qu'il est `clock` secondes après avoir été exposé, et
    /// le temps ne passe plus pour lui.
    var clock: Float?
    private var stretch: Float = 1

    init() {
        scene.background.contents = UIColor.black
        scene.lightingEnvironment.contents = Tex.studio
        scene.lightingEnvironment.intensity = 0.9
        scene.fogColor = UIColor.black
        scene.fogDensityExponent = 1
        scene.rootNode.addChildNode(room.node)
    }

    /// Une caméra virtuelle de plus. Le moteur lui donnera sa place et sa projection à chaque image.
    func makeCamera(named name: String) -> SCNNode {
        let camera = SCNCamera()
        camera.zNear = 0.02
        camera.zFar = 6
        // Les néons et les flammes bavent un peu autour d'eux. Pas d'exposition automatique : toutes les vues
        // (les deux moitiés de l'écran, les deux yeux) doivent avoir exactement la même teinte.
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.bloomThreshold = 1.0
        camera.bloomIntensity = 0.5
        camera.bloomBlurRadius = 10
        let node = SCNNode()
        node.name = name
        node.camera = camera
        scene.rootNode.addChildNode(node)
        return node
    }

    /// Le point autour duquel on regarde l'objet, dans le monde.
    var pivot: SIMD3<Float> {
        let p = room.pivot
        return room.node.simdPosition + SIMD3<Float>(p.x, p.y, p.z * stretch)
    }

    var size: Float { room.size }

    /// Jusqu'où va la scène par rapport au plan de référence : du point le plus en avant (négatif) au plus au fond.
    /// Derrière une vitre seule, la référence est l'écran ; dans le coin, c'est l'objet.
    func depths(layout: Layout, roomDepth: Float) -> ClosedRange<Float> {
        let reach = exhibit?.reach ?? 0.5
        if layout.corner {
            return -(room.size * reach)...(roomDepth * 0.4 + layout.floorDepth * 0.5)
        }
        let front = (room.stand.simdPosition.z + room.size * reach) * stretch
        return min(-0.002, -front)...(roomDepth * stretch)
    }

    /// Met la scène à jour pour l'image qui commence.
    /// - `layout` : les écrans, l'angle du pli déjà lissé et arrondi au demi-degré.
    /// - `pending` : un nouvel objet à exposer (le vrai et son reflet), s'il y en a un.
    /// - `push` : un coup de doigt qui fait tourner l'objet.
    func update(layout: Layout, roomDepth: Float, frame: Float, controls: DepthControls,
                pending: (Exhibit, Exhibit)?, push: Float, dt: Float, t: Float) {
        // La pièce, refaite quand l'écran ou un réglage change.
        let spread = (pending?.0 ?? exhibit)?.spread ?? Exhibit.footprint
        let key = Room.Key(layout: layout, depth: roomDepth, frame: frame, advance: controls.convergenceShift, spread: spread)
        if key != built {
            room.build(key)
            room.settle()
            built = key
        }
        // L'intensité de la profondeur étire ou écrase toute la scène le long de l'axe de l'écran. C'est une
        // vraie déformation géométrique : la perspective et la disparité la suivent d'elles-mêmes.
        let wanted: Float = layout.corner ? 1 : controls.depthIntensity
        if wanted != stretch {
            stretch = wanted
            room.node.simdScale = SIMD3<Float>(1, 1, wanted)
        }

        if let (object, twin) = pending {
            exhibit?.node.removeFromParentNode()
            reflection?.node.removeFromParentNode()
            exhibit = object
            reflection = twin
            room.stand.addChildNode(object.node)
            room.mirrorStand.addChildNode(twin.node)
            room.tint(object.accent)
            spin = 0
            shownAt = t
        }
        whirl += push * 9
        whirl *= exp(-dt * 3)
        if exhibit?.still == true {
            spin = 0
        } else if let clock {
            spin = 0.14 * clock
        } else {
            spin += (0.14 + whirl) * dt
        }
        let gain = room.size * room.size
        exhibit?.gain = gain
        reflection?.gain = gain
        room.stand.eulerAngles.y = spin
        room.mirrorStand.eulerAngles.y = spin
        // Chaque objet commence son mouvement à l'instant où il est exposé.
        let age = clock ?? (t - shownAt)
        exhibit?.animate?(age)
        reflection?.animate?(age)
        room.animate(t)
    }

    /// Une brume légère éteint peu à peu le fond. Elle commence juste derrière l'objet, où que soit le spectateur :
    /// s'en approcher ou s'en éloigner ne change pas l'éclairage de la scène.
    func fog(eye: SIMD3<Float>, roomDepth: Float) {
        let reach = simd_length(eye - pivot) + room.size * 0.6
        scene.fogStartDistance = CGFloat(reach)
        scene.fogEndDistance = CGFloat(reach + roomDepth * 3.2)
    }
}

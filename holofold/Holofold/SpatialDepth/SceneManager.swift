import SceneKit
import UIKit
import simd

// MARK: - La scène

/// Ce qui est montré : le décor, l'objet exposé, les lumières. La scène ne sait rien du spectateur :
/// elle reste où elle est, et c'est le point de vue qui se déplace autour d'elle.
/// Toutes ses méthodes sont appelées par le moteur, sur le fil qui dessine.
/// Ce que le spectateur a choisi pour la mise en scène, en dehors de la profondeur.
struct StageLook: Equatable {
    /// Dans le coin : le grossissement de l'objet.
    var zoom: Float = 1
    /// L'objet tourne tout seul sur lui-même.
    var autoSpin = true
}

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
    /// Pour les captures d'écran : l'objet est tourné de cet angle, en radians, et n'en bouge plus.
    var heading: Float?
    private var stretch: Float = 1

    /// L'objet est-il appelé sur le plateau ? Faux : il n'y a que l'anneau de lumière, qui attend qu'on le touche.
    var summoned = true
    /// Pour les captures d'écran : l'apparition est figée à ce point de sa course, de 0 (rien) à 1 (l'objet est là).
    var frozenRise: Float?
    /// Où en est l'apparition : 0, il n'y a rien ; 1, l'objet est là tout entier.
    private(set) var rise: Float = 1
    /// Ce qui était demandé à l'image d'avant, l'instant où cela a changé et où en était alors l'apparition.
    private var called = true
    private var turnedAt: Float = 0
    private var turnedFrom: Float = 1
    /// Faux tant qu'aucune image n'a été préparée : la première part de ce qui est demandé, sans transition.
    private var started = false
    /// Les matières de l'objet exposé qui portent la coupe, la hauteur de l'objet (en hauteurs d'objet) et la
    /// dernière coupe réglée.
    private var skins: [SCNMaterial] = []
    private var tall: Float = 1.1
    private(set) var cut: Float = .nan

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
        // Dans le coin, l'objet est à cheval sur le pli : il s'étend autant vers le fond que vers l'avant.
        if layout.corner { return -(room.size * reach)...(room.size * reach) }
        let front = (room.stand.simdPosition.z + room.size * reach) * stretch
        return min(-0.002, -front)...(roomDepth * stretch)
    }

    /// Met la scène à jour pour l'image qui commence.
    /// - `layout` : les écrans, l'angle du pli déjà lissé et arrondi au demi-degré.
    /// - `pending` : un nouvel objet à exposer (le vrai et son reflet), s'il y en a un.
    /// - `look` : le grossissement de l'objet, la rotation automatique.
    /// - `push` : un coup de doigt qui fait tourner l'objet ; `nudge` : un angle dont il tourne tout de suite
    ///   (le doigt sur le demi-cercle), en radians.
    func update(layout: Layout, roomDepth: Float, frame: Float, controls: DepthControls, look: StageLook = StageLook(),
                pending: (Exhibit, Exhibit)?, push: Float, nudge: Float = 0, dt: Float, t: Float) {
        // La pièce, refaite quand l'écran ou un réglage change.
        let subject = pending?.0 ?? exhibit
        let spread = subject?.spread ?? Exhibit.footprint
        // Le grossissement est arrondi au centième : glisser le curseur ne refait pas la pièce à chaque image.
        let key = Room.Key(layout: layout, depth: roomDepth, frame: frame, advance: controls.convergenceShift, spread: spread,
                           zoom: (look.zoom * 100).rounded() / 100, middle: subject?.middle ?? Layout.cornerPivot,
                           stance: subject?.stance ?? Layout.cornerStance, tunnel: subject?.tunnel ?? false)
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

        let fresh = pending != nil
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
            // Le nouvel objet arrive comme les autres : révélé de bas en haut. Sa hauteur est celle de sa boîte,
            // entre des bornes raisonnables (une lampe ou une traînée peuvent la fausser).
            skins = Reveal.install(on: object.node)
            cut = .nan
            let top = object.node.boundingBox.max.y
            tall = top.isFinite ? max(1.05, min(2.5, top * 1.04)) : 1.1
        }
        if !started {
            started = true
            called = summoned
            rise = summoned ? 1 : 0
            turnedFrom = rise
            turnedAt = t
        }
        // L'objet est appelé, ou renvoyé : l'apparition repart de là où elle en était. Un objet rappelé reprend
        // son mouvement (et sa voix) du début.
        if summoned != called {
            called = summoned
            turnedAt = t
            turnedFrom = rise
            if summoned { shownAt = t }
        }
        // Un nouvel objet part de rien : appelé, il est révélé de bas en haut ; sinon il attend sans être vu.
        if fresh {
            turnedAt = t
            turnedFrom = 0
        }
        rise = frozenRise.map { max(0, min(1, $0)) } ?? SceneManager.rise(from: turnedFrom, since: t - turnedAt, up: summoned)
        whirl += push * 9
        whirl *= exp(-dt * 3)
        if exhibit?.still == true {
            spin = 0
        } else if let heading {
            spin = heading
        } else if let clock {
            spin = 0.14 * clock
        } else {
            spin += ((look.autoSpin ? 0.14 : 0) + whirl) * dt + nudge
        }
        let gain = room.size * room.size
        exhibit?.gain = gain
        reflection?.gain = gain
        room.stand.eulerAngles.y = spin
        room.mirrorStand.eulerAngles.y = spin
        room.turnHalo(to: spin, shown: exhibit?.still != true && !(exhibit?.bare == true && summoned))
        // Chaque objet commence son mouvement à l'instant où il est exposé.
        let age = clock ?? (t - shownAt)
        let presence = CGFloat(SceneManager.presence(age: age))
        if let node = exhibit?.node, node.opacity != presence { node.opacity = presence }
        // L'apparition. Tant que rien n'est révélé, l'objet n'est pas dessiné du tout ; une fois entier, plus
        // rien n'est coupé. Pendant qu'il repart, il est figé : il ne bouge plus et ne fait plus de bruit.
        let revealed = SceneManager.reveal(rise: rise)
        let gone = revealed <= 0
        if let node = exhibit?.node, node.isHidden != gone { node.isHidden = gone }
        if let twin = reflection?.node, twin.isHidden != gone { twin.isHidden = gone }
        let level = revealed >= 1 ? Reveal.whole : room.node.simdPosition.y + room.size * tall * revealed
        if level != cut {
            cut = level
            Reveal.set(skins, cut: level, band: room.size * 0.045)
        }
        room.revealScenery(revealed)
        // L'anneau respire doucement tant qu'il attend ; il brille quand l'objet est là. Les faisceaux montent
        // d'abord, à plein éclat, puis s'adoucissent une fois l'objet révélé.
        let waiting = 0.62 + 0.2 * sin(t * 2.4)
        let rays = SceneManager.beams(rise: rise)
        room.light(glow: waiting + (1.15 - waiting) * rays, rays: rays,
                   shine: rays * (1 - 0.62 * revealed) * (1 + 0.06 * sin(t * 11)), turn: t * 0.12)
        // L'objet qui arrive lance une vague sur le semis de points.
        let wave = summoned ? SceneManager.ripple(age: age) : (radius: Float(0), gain: Float(0))
        room.ripple(radius: wave.radius, gain: wave.gain)
        if summoned {
            exhibit?.animate?(age)
            reflection?.animate?(age)
        }
        room.animate(t)
    }

    /// La vague du semis dure 1,2 seconde, court à 18 cm par seconde, et part avec une force de 0,8 (les points
    /// y sont alors 2,2 fois plus larges).
    static let rippleTime: Float = 1.2
    static let rippleSpeed: Float = 0.18
    static let rippleGain: Float = 0.8

    /// La vague sur le semis de points, `age` secondes après l'arrivée de l'objet : son rayon, en mètres, et son
    /// éclat, qui s'éteint à mesure qu'elle s'éloigne (0 : plus de vague).
    static func ripple(age: Float) -> (radius: Float, gain: Float) {
        guard age.isFinite, age >= 0, age < rippleTime else { return (0, 0) }
        return (rippleSpeed * age, rippleGain * (1 - age / rippleTime))
    }

    /// Le temps que met l'objet à apparaître, et à repartir, en secondes.
    static let riseTime: Float = 1.25
    static let fallTime: Float = 0.6

    /// Où en est l'apparition `since` secondes après que l'objet a été appelé (`up`) ou renvoyé, partie de
    /// `from` : de 0 (rien) à 1 (l'objet est là).
    static func rise(from: Float, since: Float, up: Bool) -> Float {
        let start = from.isFinite ? max(0, min(1, from)) : (up ? 0 : 1)
        guard since.isFinite, since >= 0 else { return up ? 1 : 0 }
        let moved = since / (up ? riseTime : fallTime)
        return max(0, min(1, up ? start + moved : start - moved))
    }

    /// La hauteur des faisceaux de lumière, de 0 à 1 : ils montent pendant le premier cinquième de l'apparition.
    static func beams(rise: Float) -> Float {
        guard rise.isFinite else { return 1 }
        let x = max(0, min(1, rise / 0.2))
        return x * x * (3 - 2 * x)
    }

    /// La part de l'objet qui est révélée, de 0 (rien) à 1 (tout), de bas en haut : elle commence quand les
    /// faisceaux sont presque montés.
    static func reveal(rise: Float) -> Float {
        guard rise.isFinite else { return 1 }
        return max(0, min(1, (rise - 0.16) / 0.84))
    }

    /// Un objet qui vient d'être exposé se matérialise comme un hologramme : il monte en tremblant, de moins en
    /// moins, et il est tout à fait là au bout de sept dixièmes de seconde. `age` : le temps écoulé depuis qu'il
    /// est exposé, en secondes. Rend son opacité, de 0 à 1.
    static func presence(age: Float) -> Float {
        guard age.isFinite, age >= 0, age < 0.7 else { return 1 }
        let rise = age / 0.7
        let smooth = rise * rise * (3 - 2 * rise)
        let flicker = 0.5 + 0.5 * sin(age * 70)
        return min(1, max(0.04, smooth * (1 - 0.55 * (1 - rise) * flicker)))
    }

    /// Une brume légère éteint peu à peu le fond. Elle commence juste derrière l'objet, où que soit le spectateur :
    /// s'en approcher ou s'en éloigner ne change pas l'éclairage de la scène.
    func fog(eye: SIMD3<Float>, roomDepth: Float) {
        // Dans le coin : pas de brume, les points gardent le même éclat sur les deux moitiés.
        if room.dotted {
            scene.fogStartDistance = 50
            scene.fogEndDistance = 100
            return
        }
        let reach = simd_length(eye - pivot) + room.size * 0.6
        scene.fogStartDistance = CGFloat(reach)
        scene.fogEndDistance = CGFloat(reach + roomDepth * 3.2)
    }
}

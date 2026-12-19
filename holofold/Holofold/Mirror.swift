import QuartzCore
import SceneKit
import UIKit
import simd

// MARK: - Le miroir holographique
//
// Un buste en hologramme qui fait ce que fait le spectateur : il tourne et penche la tête comme lui, ouvre la
// bouche, sourit, cligne des yeux, lève les sourcils. Tout vient du suivi du visage déjà en place : aucune image
// n'est gardée ni envoyée.
//
// D'où viennent les expressions :
// - avec le capteur de profondeur (ARKit), ce sont les coefficients d'expression qu'ARKit donne lui-même ;
// - avec la caméra ordinaire (Vision), elles sont **estimées** à partir des contours du visage dans l'image :
//   hauteur des yeux et de la bouche rapportée à leur largeur, coins de la bouche, hauteur des sourcils. C'est le
//   cas sur l'écran intérieur de l'iPhone Duo. Une estimation de ce genre se trompe quand le visage est de profil
//   ou mal éclairé.
//
// L'idée du miroir, la façon de lire les contours de Vision et les seuils de ces lectures viennent du projet libre
// Ghostlight (copyright 2026 Nyllon LLC, licence MIT, voir LICENSE-Ghostlight.txt). Le buste, son dessin et ce code
// sont ceux de Fold Holo. Les seuils n'ont pas été vérifiés par nous sur un vrai visage.

/// Ce que le visage exprime, chaque valeur de 0 (rien) à 1 (à fond).
struct FaceExpression: Equatable {
    /// La bouche ouverte.
    var jaw: Float = 0
    /// Le sourire.
    var smile: Float = 0
    /// Les yeux fermés : celui que la source nomme « gauche », et l'autre.
    var blinkLeft: Float = 0
    var blinkRight: Float = 0
    /// Les sourcils : de -1 (froncés) à 1 (levés).
    var brow: Float = 0
    /// Vrai : ce sont les coefficients d'ARKit. Faux : une estimation d'après les contours de l'image.
    var measured = false

    /// La même expression, les deux yeux échangés.
    var swapped: FaceExpression {
        var out = self
        out.blinkLeft = blinkRight
        out.blinkRight = blinkLeft
        return out
    }
}

/// Lit une expression dans les contours d'un visage (Vision). Les points sont en pixels de l'image ; seuls des
/// rapports de longueurs sont utilisés, si bien que ni la taille du visage ni son inclinaison ne comptent.
enum FaceReading {
    private static func clamp(_ v: Float) -> Float { v.isFinite ? max(0, min(1, v)) : 0 }

    private static func centre(_ points: [SIMD2<Float>]) -> SIMD2<Float>? {
        guard !points.isEmpty else { return nil }
        var sum = SIMD2<Float>(0, 0)
        for p in points { sum += p }
        return sum / Float(points.count)
    }

    /// Les deux points les plus éloignés d'un contour : ses deux coins.
    static func corners(_ points: [SIMD2<Float>]) -> (a: SIMD2<Float>, b: SIMD2<Float>)? {
        guard points.count >= 2 else { return nil }
        var best: Float = -1
        var pair = (points[0], points[1])
        for i in 0..<points.count {
            for j in (i + 1)..<points.count {
                let d = simd_distance_squared(points[i], points[j])
                if d > best {
                    best = d
                    pair = (points[i], points[j])
                }
            }
        }
        guard best > 0.000001 else { return nil }
        return (pair.0, pair.1)
    }

    /// L'ouverture d'un contour fermé (un œil, une bouche) : sa hauteur rapportée à sa largeur. La largeur est
    /// l'écart de ses deux coins ; la hauteur, l'écart moyen entre ses points du dessus et ceux du dessous, sans
    /// compter ceux qui sont près des coins (`span` : la part gardée de la largeur) ni ceux qui restent sur la
    /// ligne des coins (à moins d'un cinquième de la hauteur du plus haut) : ce sont encore des coins, et le
    /// moindre bruit les ferait passer d'un côté à l'autre. `across` donne les coins s'ils viennent d'un autre
    /// contour (ceux des lèvres du dehors, pour mesurer les lèvres du dedans).
    static func openness(_ points: [SIMD2<Float>], span: ClosedRange<Float>, across: (a: SIMD2<Float>, b: SIMD2<Float>)? = nil) -> Float? {
        guard points.count >= 4, let ends = across ?? corners(points), let middle = centre(points) else { return nil }
        let width = simd_distance(ends.a, ends.b)
        guard width > 0.001 else { return nil }
        let u = (ends.b - ends.a) / width
        let n = SIMD2<Float>(-u.y, u.x)
        var kept: [Float] = []
        var low = Float.greatestFiniteMagnitude, high = -Float.greatestFiniteMagnitude
        for p in points {
            let t = simd_dot(p - middle, n)
            guard t.isFinite else { return nil }
            low = min(low, t)
            high = max(high, t)
            if span.contains(simd_dot(p - ends.a, u) / width) { kept.append(t) }
        }
        let edge = 0.2 * (kept.map { abs($0) }.max() ?? 0)
        var above: Float = 0, below: Float = 0
        var aboveCount: Float = 0, belowCount: Float = 0
        for t in kept where abs(t) > edge {
            if t > 0 {
                above += t
                aboveCount += 1
            } else {
                below += t
                belowCount += 1
            }
        }
        let height = aboveCount > 0 && belowCount > 0 ? above / aboveCount - below / belowCount : high - low
        return max(0, height) / width
    }

    /// De l'ouverture d'un œil à sa fermeture : ouvert au-delà de 0,26, fermé vers 0,10.
    static func blink(openness: Float) -> Float { clamp((0.26 - openness) / 0.16) }

    /// De l'ouverture des lèvres du dedans à celle de la bouche : fermée sous 0,20, grande ouverte vers 0,52.
    static func jaw(openness: Float) -> Float {
        let open = clamp((openness - 0.20) / 0.32)
        return open < 0.02 ? 0 : open
    }

    /// L'expression d'un visage d'après ses contours. `leftEye` et `rightEye` sont rendus dans cet ordre
    /// (`blinkLeft`, `blinkRight`), quel que soit le côté où ils sont dans l'image. Rien si les yeux ou la bouche
    /// manquent.
    static func expression(leftEye: [SIMD2<Float>], rightEye: [SIMD2<Float>], innerLips: [SIMD2<Float>], outerLips: [SIMD2<Float>],
                           leftBrow: [SIMD2<Float>] = [], rightBrow: [SIMD2<Float>] = []) -> FaceExpression? {
        guard let left = centre(leftEye), let right = centre(rightEye), let mouth = centre(outerLips),
              let lips = corners(outerLips) else { return nil }
        let apart = simd_distance(left, right)
        guard apart > 1 else { return nil }
        // Le repère du visage : d'un œil à l'autre, et du menton vers le front.
        let across = (right - left) / apart
        var up = SIMD2<Float>(-across.y, across.x)
        if simd_dot((left + right) / 2 - mouth, up) < 0 { up = -up }

        var out = FaceExpression()
        if let open = openness(leftEye, span: 0.15...0.85) { out.blinkLeft = blink(openness: open) }
        if let open = openness(rightEye, span: 0.15...0.85) { out.blinkRight = blink(openness: open) }
        if let open = openness(innerLips, span: 0.20...0.80, across: lips) { out.jaw = jaw(openness: open) }

        // Le sourire : les coins de la bouche plus hauts que son milieu, et une bouche plus large.
        var low = Float.greatestFiniteMagnitude, high = -Float.greatestFiniteMagnitude
        var first = outerLips[0], last = outerLips[0]
        for p in outerLips {
            let s = simd_dot(p, across)
            if s < low {
                low = s
                first = p
            }
            if s > high {
                high = s
                last = p
            }
        }
        let width = high - low
        if width > 0.001 {
            var middle: Float = 0
            var count: Float = 0
            for p in outerLips {
                let s = (simd_dot(p, across) - low) / width
                if s >= 0.3, s <= 0.7 {
                    middle += simd_dot(p, up)
                    count += 1
                }
            }
            if count > 0 {
                let lift = ((simd_dot(first, up) + simd_dot(last, up)) / 2 - middle / count) / width
                let wide = clamp((width / apart - 0.96) / 0.30)
                out.smile = clamp(0.65 * clamp((lift - 0.015) / 0.13) + 0.35 * wide)
            }
        }

        // Les sourcils : leur hauteur au-dessus de l'œil le plus proche, rapportée à l'écart des yeux.
        var brows: Float = 0
        var sides: Float = 0
        for brow in [leftBrow, rightBrow] {
            guard let at = centre(brow) else { continue }
            let eye = simd_distance_squared(at, left) <= simd_distance_squared(at, right) ? left : right
            var gap: Float = 0
            for p in brow { gap += simd_dot(p - eye, up) }
            gap = gap / Float(brow.count) / apart
            brows += clamp((gap - 0.29) / 0.14) - clamp((0.21 - gap) / 0.09)
            sides += 1
        }
        if sides > 0 { out.brow = max(-1, min(1, brows / sides)) }
        return out
    }
}

/// Le visage du spectateur tel que le miroir le reprend : son expression et la pose de sa tête dans le repère de
/// l'écran, en radians (`turn` : le nez vers la droite de l'écran ; `nod` : vers le haut ; `tilt` : la tête
/// penchée, positif quand son œil droit monte).
struct FaceLook: Equatable {
    var expression = FaceExpression()
    var turn: Float = 0
    var nod: Float = 0
    var tilt: Float = 0
    /// L'instant de la mesure, sur l'horloge de l'appareil.
    var stamp: TimeInterval = 0
}

/// La dernière mesure du visage, partagée entre le suivi (qui l'écrit) et le buste (qui la lit à chaque image).
final class FaceMirror {
    private let lock = NSLock()
    private var look: FaceLook?
    private var pinned = false

    init() {
        #if DEBUG
        // Pour les captures : « -face 0.8,0.6,0,0.5,0.4,0.1,-0.15 » fige la bouche, le sourire, les yeux fermés, les
        // sourcils, puis la tête tournée, levée et penchée.
        if let text = UserDefaults.standard.string(forKey: "face") {
            let v = text.split(separator: ",").map { Float($0) ?? 0 }
            func at(_ i: Int) -> Float { i < v.count ? v[i] : 0 }
            look = FaceLook(expression: FaceExpression(jaw: at(0), smile: at(1), blinkLeft: at(2), blinkRight: at(2), brow: at(3)),
                            turn: at(4), nod: at(5), tilt: at(6))
            pinned = true
        }
        #endif
    }

    /// Vrai : le visage a été figé pour une capture (« -face »), il ne vient pas du suivi.
    var frozen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return pinned
    }

    func set(_ new: FaceLook?) {
        lock.lock()
        if !pinned { look = new }
        lock.unlock()
    }

    /// La mesure, si elle date de moins de `fresh` secondes.
    func current(now: TimeInterval, fresh: TimeInterval = 0.4) -> FaceLook? {
        lock.lock()
        defer { lock.unlock() }
        guard let look else { return nil }
        return pinned || abs(now - look.stamp) <= fresh ? look : nil
    }
}

enum Mirror {
    static let id = "mirror"
    static let face = FaceMirror()
    /// Jusqu'où le buste tourne, lève et penche la tête, en radians.
    static let limits = SIMD3<Float>(0.73, 0.52, 0.44)
    /// Le temps que met la pose de repos à suivre la tenue du spectateur, en secondes.
    static let settle: Float = 8

    /// La pose de la tête que le buste reprend. La caméra ne regarde pas le spectateur de face (sur l'iPhone Duo
    /// plié, elle est au bord de l'écran ou le voit d'en dessous) : une tête droite ne lui paraît pas droite. Le
    /// buste reprend donc l'écart à la tenue habituelle du spectateur, qu'une moyenne lente suit. La tête penchée
    /// (`tilt`), elle, se lit directement sur la ligne des yeux : elle est reprise telle quelle.
    struct Pose: Equatable {
        private(set) var rest: SIMD2<Float>?
        private(set) var shown = SIMD3<Float>(0, 0, 0)

        /// Une mesure de plus (`look`), ou plus de visage (`nil`), `dt` secondes après la précédente. Rend la pose
        /// du buste : tourné, levé, penché.
        mutating func step(_ look: FaceLook?, dt: Float) -> SIMD3<Float> {
            let pace = max(0, min(0.1, dt.isFinite ? dt : 0))
            var wanted = SIMD3<Float>(0, 0, 0)
            if let look, look.turn.isFinite, look.nod.isFinite, look.tilt.isFinite {
                let raw = SIMD2<Float>(look.turn, look.nod)
                var zero = rest ?? raw
                zero += (raw - zero) * (1 - exp(-pace / Mirror.settle))
                rest = zero
                wanted = SIMD3<Float>(raw.x - zero.x, raw.y - zero.y, look.tilt)
            }
            wanted = simd_clamp(wanted, -Mirror.limits, Mirror.limits)
            shown += (wanted - shown) * (1 - exp(-pace * 12))
            return shown
        }
    }

    /// La forme d'une lèvre : neuf points d'un coin à l'autre, dans le plan du visage. `upper` : celle du haut.
    /// Le sourire élargit la bouche et relève ses coins ; la bouche ouverte écarte les deux lèvres.
    static func lip(upper: Bool, jaw: Float, smile: Float) -> [SIMD3<Float>] {
        let open = max(0, min(1, jaw)), glad = max(0, min(1, smile))
        let half = 0.06 * (1 + 0.22 * glad)
        let gap = 0.006 + 0.07 * open
        return (-4...4).map { i in
            let u = Float(i) / 4
            let bow = 1 - u * u
            let y = 0.03 * glad * u * u + (upper ? gap * 0.35 * bow : -gap * bow)
            return SIMD3<Float>(half * u, y, -0.035 * u * u)
        }
    }

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: Tex.holoBlue)
        e.silent = true
        e.still = true
        let glow = Mat.glow(e.accent, power: 2.6)
        let pale = Mat.glow(e.accent, power: 1.3)

        // Le projecteur au sol, comme pour l'hologramme : un disque sombre, un anneau, un faisceau très pâle.
        part(SCNCylinder(radius: 0.24, height: 0.03), Mat.solid(0x14171C, rough: 0.35, metal: 1), at: SIMD3<Float>(0, 0.015, 0), in: e.node)
        let hoop = SCNTorus(ringRadius: 0.19, pipeRadius: 0.008)
        hoop.ringSegmentCount = 72
        part(hoop, glow, at: SIMD3<Float>(0, 0.031, 0), in: e.node).castsShadow = false
        let beam = part(Shape.funnel(bottom: 0.1, top: 0.4, height: 0.92), Mat.light(Tex.beam, power: 0.22),
                        at: SIMD3<Float>(0, 0.036, 0), in: e.node)

        let bust = SCNNode()
        e.node.addChildNode(bust)
        var skins: [(skin: SCNMaterial, rows: Float)] = []
        @discardableResult
        func ghost(_ geometry: SCNGeometry, tall: Float, at position: SIMD3<Float> = SIMD3<Float>(0, 0, 0), in parent: SCNNode) -> SCNNode {
            let rows = max(2, tall * 46)
            let skin = Mat.hologram(rows: rows)
            skins.append((skin, rows))
            return part(geometry, skin, at: position, in: parent)
        }
        func ball(_ radius: CGFloat) -> SCNSphere {
            let sphere = SCNSphere(radius: radius)
            sphere.segmentCount = 56
            return sphere
        }

        // Les épaules et le cou.
        let chest = SCNNode()
        chest.simdPosition = SIMD3<Float>(0, 0.24, 0)
        bust.addChildNode(chest)
        ghost(ball(0.3), tall: 0.26, in: chest).scale = SCNVector3(1.22, 0.44, 0.6)
        ghost(SCNCylinder(radius: 0.07, height: 0.17), tall: 0.17, at: SIMD3<Float>(0, 0.17, -0.01), in: chest)

        // La tête pivote à la base du crâne.
        let head = SCNNode()
        head.name = "head"
        head.simdPosition = SIMD3<Float>(0, 0.5, -0.01)
        bust.addChildNode(head)
        ghost(ball(0.2), tall: 0.4, at: SIMD3<Float>(0, 0.22, 0), in: head).scale = SCNVector3(0.84, 1, 0.94)
        for side in [-1, 1] as [Float] {
            ghost(ball(0.048), tall: 0.1, at: SIMD3<Float>(side * 0.17, 0.2, -0.015), in: head).scale = SCNVector3(0.4, 1, 0.7)
        }
        let nose = ghost(SCNPyramid(width: 0.05, height: 0.085, length: 0.055), tall: 0.085, at: SIMD3<Float>(0, 0.165, 0.178), in: head)
        nose.eulerAngles = SCNVector3(-0.35, 0, 0)

        // La mâchoire pivote sous les oreilles : elle descend quand la bouche s'ouvre.
        let jawPivot = SCNNode()
        jawPivot.name = "jaw"
        jawPivot.simdPosition = SIMD3<Float>(0, 0.15, -0.03)
        head.addChildNode(jawPivot)
        ghost(ball(0.15), tall: 0.19, at: SIMD3<Float>(0, -0.075, 0.05), in: jawPivot).scale = SCNVector3(0.8, 0.62, 0.9)

        // Les yeux : deux pastilles de lumière qui s'aplatissent quand ils se ferment. Les sourcils : deux traits.
        var eyes: [SCNNode] = []
        var brows: [SCNNode] = []
        for side in [-1, 1] as [Float] {
            let eye = SCNNode()
            eye.simdPosition = SIMD3<Float>(side * 0.07, 0.25, 0.168)
            eye.eulerAngles = SCNVector3(0, side * 0.3, 0)
            head.addChildNode(eye)
            let disc = part(SCNCylinder(radius: 0.03, height: 0.008), glow, in: eye)
            disc.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            disc.scale = SCNVector3(1.25, 1, 1)
            eyes.append(eye)
            let brow = SCNNode()
            brow.simdPosition = SIMD3<Float>(side * 0.072, 0.305, 0.172)
            head.addChildNode(brow)
            part(SCNCapsule(capRadius: 0.007, height: 0.075), pale, in: brow).eulerAngles = SCNVector3(0, side * 0.3, Float.pi / 2)
            brows.append(brow)
        }

        // La bouche : deux lèvres en points de lumière. Celle du bas suit la mâchoire.
        let mouth = SCNNode()
        mouth.simdPosition = SIMD3<Float>(0, 0.092, 0.183)
        head.addChildNode(mouth)
        func beads() -> [SCNNode] {
            (0..<9).map { _ in part(SCNSphere(radius: 0.008), glow, in: mouth) }
        }
        let upper = beads(), lower = beads()

        for piece in [bust, beam] {
            piece.enumerateHierarchy { child, _ in
                child.castsShadow = false
                child.renderingOrder = 5
            }
        }

        let lined = skins
        var pose = Pose()
        var shown = FaceExpression()
        var last: Float = -1
        e.animate = { t in
            let dt = last < 0 || t < last ? 0 : min(0.1, t - last)
            last = t
            let shift = (t * 0.9).truncatingRemainder(dividingBy: 1)
            for item in lined {
                var slide = SCNMatrix4MakeScale(1, item.rows, 1)
                slide.m42 = shift
                item.skin.emission.contentsTransform = slide
            }
            let glitch = t.truncatingRemainder(dividingBy: 6.1) < 0.08
            bust.simdPosition = SIMD3<Float>(glitch ? 0.01 * sin(t * 190) : 0, 0.008 * sin(t * 1.4), 0)
            bust.opacity = glitch ? 0.55 : CGFloat(0.93 + 0.07 * sin(t * 37) * sin(t * 5.3))

            // Le visage du spectateur s'il est suivi ; sinon le buste attend : il respire, regarde un peu autour
            // de lui et cligne des yeux.
            let look = Mirror.face.current(now: CACurrentMediaTime())
            var angles = pose.step(look, dt: dt)
            // Pour une capture, la pose figée est montrée telle quelle : il n'y a pas de tenue habituelle à retrancher.
            if let look, Mirror.face.frozen {
                angles = simd_clamp(SIMD3<Float>(look.turn, look.nod, look.tilt), -Mirror.limits, Mirror.limits)
            }
            var wanted = look?.expression ?? FaceExpression()
            if look == nil {
                angles += SIMD3<Float>(0.06 * sin(t * 0.55), 0.03 * sin(t * 0.82), 0)
                let closed: Float = t.truncatingRemainder(dividingBy: 4.2) < 0.14 ? 1 : 0
                wanted.blinkLeft = closed
                wanted.blinkRight = closed
            }
            func ease(_ from: Float, _ to: Float, _ speed: Float) -> Float { from + (to - from) * (1 - exp(-dt * speed)) }
            shown.jaw = ease(shown.jaw, wanted.jaw, 20)
            shown.smile = ease(shown.smile, wanted.smile, 14)
            shown.brow = ease(shown.brow, wanted.brow, 10)
            shown.blinkLeft = ease(shown.blinkLeft, wanted.blinkLeft, 40)
            shown.blinkRight = ease(shown.blinkRight, wanted.blinkRight, 40)

            // Comme dans un miroir : ce qui est à la droite du spectateur est à la droite de l'écran.
            head.eulerAngles = SCNVector3(-angles.y, angles.x, angles.z)
            chest.eulerAngles = SCNVector3(0, angles.x * 0.2, angles.z * 0.15)
            jawPivot.eulerAngles = SCNVector3(0.34 * shown.jaw, 0, 0)
            // `eyes[0]` est à la gauche de l'écran : c'est l'œil gauche du spectateur.
            eyes[0].scale = SCNVector3(1, max(0.08, 1 - 0.92 * shown.blinkLeft), 1)
            eyes[1].scale = SCNVector3(1, max(0.08, 1 - 0.92 * shown.blinkRight), 1)
            for (i, brow) in brows.enumerated() {
                let side: Float = i == 0 ? -1 : 1
                brow.simdPosition = SIMD3<Float>(side * 0.072, 0.305 + 0.022 * shown.brow, 0.172)
                // Froncés, leur bout du milieu descend.
                brow.eulerAngles = SCNVector3(0, 0, -side * 0.3 * min(0, shown.brow))
            }
            let top = Mirror.lip(upper: true, jaw: shown.jaw, smile: shown.smile)
            let bottom = Mirror.lip(upper: false, jaw: shown.jaw, smile: shown.smile)
            for i in 0..<9 {
                upper[i].simdPosition = top[i]
                lower[i].simdPosition = bottom[i]
            }
        }
        return e
    }
}

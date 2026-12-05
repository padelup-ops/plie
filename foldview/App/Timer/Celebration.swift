import Foundation
import Projection
import SceneKit
import UIKit
import simd

/// L'effet qui fête la fin d'un minuteur : pendant six secondes, la pièce se remplit de pétales, d'étoiles, de
/// confettis… puis l'effet signale qu'il a fini (`isFinished`) et `TimerDesk` le retire.
///
/// Ce sont de petits plans recyclés, animés à la main dans `update` : on maîtrise ainsi leur taille (la pièce fait
/// quelques centimètres), leur chute et leur place. Ils vivent dans le repère de la pièce et restent derrière la vitre
/// pour l'essentiel ; un sur huit a le droit de sortir un peu devant, c'est l'effet de relief.
final class Celebration: RoomFeature {
    /// La durée de l'effet, fondu de fin compris.
    static let duration: TimeInterval = 6

    let node = SCNNode()
    /// L'effet est terminé : plus rien n'est affiché. Écrit et lu sur le fil du rendu.
    private(set) var isFinished = false

    private enum Style {
        case petals, stars, confetti, snow, bats, hearts
    }

    /// Une particule : un petit plan et de quoi le faire bouger.
    private struct Mote {
        let node: SCNNode
        var alive = false
        /// L'instant de sa première apparition, en secondes depuis le début de l'effet.
        var due: Float = 0
        var age: Float = 0
        var life: Float = 1
        var position = Vec3(0, 0, 0)
        var velocity = Vec3(0, 0, 0)
        /// Tangage, lacet, roulis, et leurs vitesses.
        var angles = Vec3(0, 0, 0)
        var spin = Vec3(0, 0, 0)
        /// Sa largeur, en mètres.
        var size: Float = 0.004
        var phase: Float = 0
        /// A-t-elle le droit de sortir devant la vitre ?
        var pops = false
        /// Posée sur le sol (confettis).
        var landed = false
        /// L'image affichée (chauves-souris : ailes levées ou baissées).
        var frame = 0
    }

    private let style: Style
    private var motes: [Mote] = []
    private let shapes: [SCNGeometry]
    /// La hauteur d'une particule, en largeurs.
    private let aspect: Float
    /// Après cet instant, plus aucune particule ne naît.
    private let emitUntil: Float

    // La pièce, telle que `layout` l'a donnée
    private var box = RoomBox(minX: 0, maxX: 0, floorY: 0, ceilingY: 0, backZ: 0, frontZ: 0)
    private var unit: Float = 0
    private var visible: Float = 0.6
    /// La profondeur du bord haut de l'écran : au-delà, c'est lui qui borne ce qu'on voit vers le haut.
    private var topZ: Float = 0
    private var glassPoint = Vec3(0, 0, 0)
    private var glassNormal = Vec3(0, 0, 1)

    /// Le temps écoulé depuis la première image, en secondes (négatif : pas encore commencé).
    private var clock: Float = -1
    private var seed: UInt64

    // Les images de chaque style sont dessinées une fois pour toutes, à la première fête de ce style.
    private static let petalImages: [UIImage] = ([0xFFC2D4, 0xFF9EBB, 0xFFDCE7] as [UInt32]).map { Celebration.drawPetal(UIColor(hex: $0)) }
    private static let starImages: [UIImage] = [Celebration.drawStar(points: 5, inner: 0.42, color: UIColor(hex: 0xFFD34E)),
                                                Celebration.drawStar(points: 4, inner: 0.22, color: UIColor(hex: 0xFFF3C4)),
                                                Celebration.drawStar(points: 5, inner: 0.42, color: UIColor(hex: 0xFFB93B))]
    private static let confettiImages: [UIImage] = ([0xFF5A5F, 0xFFC93C, 0x3EC1D3, 0x7BD389, 0xB388EB, 0xFF8FB1] as [UInt32]).map {
        Celebration.drawConfetti(UIColor(hex: $0))
    }
    private static let snowImages: [UIImage] = [Celebration.drawFlake(), Celebration.drawSoftDot(), Celebration.drawFlake()]
    private static let batImages: [UIImage] = [Celebration.drawBat(wingsUp: true), Celebration.drawBat(wingsUp: false)]
    private static let heartImages: [UIImage] = ([0xFF4D6D, 0xFF8FA3, 0xE5383B] as [UInt32]).map { Celebration.drawHeart(UIColor(hex: $0)) }

    // MARK: Construire

    /// `effectID` : un identifiant de `Catalog.effects`. Inconnu : des confettis.
    init(effectID: String) {
        let style: Style
        let images: [UIImage]
        let count: Int
        switch effectID {
        case "petals":
            style = .petals
            images = Celebration.petalImages
            count = 64
            aspect = 1
            emitUntil = 3.1
        case "stars":
            style = .stars
            images = Celebration.starImages
            count = 60
            aspect = 1
            emitUntil = 4.2
        case "snow":
            style = .snow
            images = Celebration.snowImages
            count = 72
            aspect = 1
            emitUntil = 4.6
        case "bats":
            style = .bats
            images = Celebration.batImages
            count = 14
            aspect = 0.5
            emitUntil = 3.4
        case "hearts":
            style = .hearts
            images = Celebration.heartImages
            count = 44
            aspect = 1
            emitUntil = 2.8
        default:
            style = .confetti
            images = Celebration.confettiImages
            count = 80
            aspect = 0.62
            emitUntil = 2.2
        }
        self.style = style
        // Un plan par image, partagé par toutes les particules qui la portent.
        let shapes: [SCNGeometry] = images.map { Celebration.shape($0) }
        self.shapes = shapes
        seed = DispatchTime.now().uptimeNanoseconds | 1

        for i in 0..<count {
            // Les chauves-souris changent d'image en battant des ailes : elles commencent toutes par la première.
            let look: Int = style == .bats ? 0 : i % shapes.count
            let plane = SCNNode(geometry: shapes[look])
            plane.castsShadow = false
            plane.isHidden = true
            // Dessinées après les murs : elles n'écrivent pas dans la profondeur.
            plane.renderingOrder = 10
            node.addChildNode(plane)
            var mote = Mote(node: plane)
            mote.due = firstAppearance(i, of: count)
            motes.append(mote)
        }
    }

    /// Quand la particule numéro `i` apparaît pour la première fois : c'est ce qui donne son rythme à chaque style.
    private func firstAppearance(_ i: Int, of count: Int) -> Float {
        switch style {
        case .petals: return random(0, 2.6)
        case .stars: return random(0, 1) < 0.3 ? random(0, 0.25) : random(0.2, 3.4)
        // Deux salves : la grosse tout de suite, la seconde une seconde et demie après.
        case .confetti: return i % 5 < 3 ? random(0, 0.3) : random(1.4, 1.75)
        // La neige est déjà là : tout le monde part ensemble, réparti dans la hauteur.
        case .snow: return 0
        case .bats: return Float(i) / Float(max(1, count)) * 2.8 + random(0, 0.3)
        case .hearts: return random(0, 2.5)
        }
    }

    private static func shape(_ image: UIImage) -> SCNGeometry {
        let plane = SCNPlane(width: 1, height: 1)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.diffuse.mipFilter = .linear
        m.isDoubleSided = true
        // Sans cela, le coin transparent d'un pétale cacherait ceux de derrière.
        m.writesToDepthBuffer = false
        plane.materials = [m]
        return plane
    }

    // MARK: RoomFeature

    func layout(_ anchors: RoomAnchors) {
        box = anchors.box
        unit = anchors.unit
        visible = anchors.backWallVisible
        topZ = anchors.layout.ceilingFrontZ
        glassPoint = anchors.layout.window.center
        glassNormal = anchors.layout.window.normal
    }

    func update(_ frame: RoomFrame) {
        guard !isFinished, unit > 0.001 else { return }
        if clock < 0 { clock = 0 } else { clock += frame.dt }
        let total = Float(Celebration.duration)
        if clock >= total {
            finish()
            return
        }
        // Tout s'efface ensemble sur la fin : rien ne disparaît d'un coup.
        let closing: Float = min(1, (total - clock) / 0.7)
        let emitting: Bool = clock < emitUntil
        for i in 0..<motes.count {
            var mote = motes[i]
            if !mote.alive {
                guard emitting, clock >= mote.due else { continue }
                spawn(&mote)
            }
            step(&mote, dt: frame.dt, closing: closing)
            motes[i] = mote
        }
    }

    private func finish() {
        for mote in motes { mote.node.isHidden = true }
        isFinished = true
    }

    // MARK: Le hasard et la pièce

    private func random() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float((seed >> 33) % 10_000) / 10_000
    }

    private func random(_ low: Float, _ high: Float) -> Float {
        low + (high - low) * random()
    }

    /// Le plus haut qu'une particule puisse être à cette profondeur tout en étant vue : sous le rayon qui part des yeux
    /// et rase le bord haut de l'écran et, sauf pour celles qui sortent, derrière la vitre penchée.
    private func roof(_ z: Float, pops: Bool) -> Float {
        var y: Float = box.ceilingY
        let span: Float = topZ - box.backZ
        if z < topZ, span > 0.0001 {
            let far: Float = box.floorY + box.height * visible
            y = box.ceilingY + (far - box.ceilingY) * (topZ - z) / span
        }
        if !pops, glassNormal.y > 0.05 {
            let glass: Float = glassPoint.y - glassNormal.z * (z - glassPoint.z) / glassNormal.y
            y = min(y, glass - 0.06 * unit)
        }
        return max(y, box.floorY + 0.2 * unit)
    }

    // MARK: Naître

    private func spawn(_ m: inout Mote) {
        let u: Float = unit
        let ground: Float = box.floorY
        m.alive = true
        m.landed = false
        m.age = 0
        m.phase = random(0, 6.283)
        m.pops = random() < 0.12
        m.angles = Vec3(0, 0, 0)
        m.spin = Vec3(0, 0, 0)
        let across: Float = random(0.05, 0.95)
        let back: Float = random(0.12, 0.94)
        let x: Float = box.minX + box.width * across
        let z: Float = box.frontZ - box.depth * back
        let top: Float = roof(z, pops: m.pops)

        switch style {
        case .petals:
            // Ils tombent du haut en tournoyant, portés d'un côté puis de l'autre.
            m.size = random(0.05, 0.08) * u
            let fall: Float = top - ground
            let speed: Float = max(0.36 * u, fall / 3) * random(0.85, 1.2)
            m.position = Vec3(x, top + 0.03 * u, z)
            m.velocity = Vec3(random(-0.05, 0.05) * u, -speed, 0)
            m.angles = Vec3(random(0, 6.283), random(0, 6.283), random(0, 6.283))
            m.spin = Vec3(random(1.2, 2.8), random(0.6, 1.8), random(-1.2, 1.2))
            m.life = fall / speed + 0.1

        case .stars:
            // Elles jaillissent du sol, montent, ralentissent et retombent un peu en scintillant.
            m.size = random(0.05, 0.09) * u
            m.position = Vec3(x, ground + 0.01 * u, z)
            m.velocity = Vec3(random(-0.25, 0.25) * u, random(1.0, 1.7) * u, random(-0.2, 0.2) * u)
            m.angles = Vec3(-0.45, 0, random(0, 6.283))
            m.spin = Vec3(0, 0, random(-3, 3))
            m.life = random(1.2, 1.8)

        case .confetti:
            // Deux canons, un dans chaque coin : ça monte en gerbe puis ça redescend en papillonnant.
            let left: Bool = random() < 0.5
            let side: Float = left ? 1 : -1
            m.size = random(0.035, 0.055) * u
            let startX: Float = left ? box.minX + box.width * 0.06 : box.maxX - box.width * 0.06
            m.position = Vec3(startX, ground + 0.03 * u, box.frontZ - box.depth * random(0.25, 0.55))
            m.velocity = Vec3(side * random(0.25, 1.0) * u, random(1.5, 2.6) * u, random(-0.45, 0.45) * u)
            m.angles = Vec3(random(0, 6.283), random(0, 6.283), random(0, 6.283))
            m.spin = Vec3(random(4, 9), random(3, 7), random(-4, 4))
            m.life = random(2.7, 3.5)

        case .snow:
            // Des flocons lents. Au tout début ils sont déjà répartis dans la hauteur ; ensuite ils arrivent d'en haut.
            m.size = random(0.03, 0.06) * u
            let speed: Float = random(0.14, 0.24) * u
            let height: Float = clock < 0.05 ? random(0.15, 1) : 1
            let y: Float = ground + (top - ground) * height
            m.position = Vec3(x, y, z)
            m.velocity = Vec3(random(-0.03, 0.03) * u, -speed, 0)
            m.angles = Vec3(-0.35, 0, random(0, 6.283))
            m.spin = Vec3(0, 0, random(-0.8, 0.8))
            m.life = (y - ground) / speed + 0.1

        case .bats:
            // Elles traversent la pièce d'un mur à l'autre, à mi-hauteur.
            let right: Bool = random() < 0.5
            let side: Float = right ? 1 : -1
            m.size = random(0.16, 0.24) * u
            let speed: Float = random(0.45, 0.75) * u
            let y: Float = ground + (top - ground) * random(0.35, 0.8)
            let startX: Float = right ? box.minX + box.width * 0.02 : box.maxX - box.width * 0.02
            m.position = Vec3(startX, y, z)
            m.velocity = Vec3(side * speed, 0, random(-0.08, 0.08) * u)
            m.angles = Vec3(-0.3, 0, -side * 0.12)
            // Ici, `spin.x` sert de cadence au battement d'ailes, en radians par seconde.
            m.spin = Vec3(random(26, 36), 0, 0)
            m.life = box.width * 0.96 / speed

        case .hearts:
            // Ils montent du sol en se balançant et s'effacent en haut.
            m.size = random(0.06, 0.1) * u
            let rise: Float = top - ground
            let speed: Float = max(0.3 * u, rise / 3.2) * random(0.85, 1.25)
            m.position = Vec3(x, ground + 0.02 * u, z)
            m.velocity = Vec3(0, speed, 0)
            m.angles = Vec3(-0.35, 0, 0)
            m.life = rise / speed
        }
        m.node.isHidden = false
    }

    // MARK: Bouger

    private func step(_ m: inout Mote, dt: Float, closing: Float) {
        let u: Float = unit
        m.age += dt
        if m.age >= m.life {
            m.alive = false
            m.node.isHidden = true
            return
        }
        var shown: Vec3 = m.position
        var width: Float = m.size
        // Chacune apparaît et disparaît en fondu.
        let fadeIn: Float = min(1, m.age / 0.25)
        let fadeOut: Float = min(1, (m.life - m.age) / 0.3)
        var fade: Float = fadeIn * fadeOut

        switch style {
        case .petals:
            m.position += m.velocity * dt
            m.position.x += sin(m.phase + m.age * 2.4) * 0.1 * u * dt
            m.angles += m.spin * dt
            shown = m.position

        case .stars:
            m.velocity.y -= 1.7 * u * dt
            m.position += m.velocity * dt
            m.angles.z += m.spin.z * dt
            shown = m.position
            width = m.size * (0.75 + 0.25 * sin(m.age * 16 + m.phase))
            fade *= 0.7 + 0.3 * sin(m.age * 11 + m.phase * 2)

        case .confetti:
            if !m.landed {
                m.velocity.y -= 2.4 * u * dt
                // L'air les freine : ils ne retombent pas comme des cailloux.
                let floatSpeed: Float = -0.55 * u
                if m.velocity.y < floatSpeed { m.velocity.y = floatSpeed }
                let drag: Float = max(0, 1 - 1.2 * dt)
                m.velocity.x *= drag
                m.velocity.z *= drag
                m.position += m.velocity * dt
                if m.velocity.y < 0 {
                    m.position.x += sin(m.phase + m.age * 5) * 0.15 * u * dt
                }
                m.angles += m.spin * dt
                let ground: Float = box.floorY + 0.004 * u
                if m.position.y <= ground, m.velocity.y < 0 {
                    // Arrivé : il reste à plat sur le sol jusqu'à la fin.
                    m.landed = true
                    m.position.y = ground
                    m.angles = Vec3(-Float.pi / 2, 0, m.angles.z)
                }
            }
            shown = m.position

        case .snow:
            m.position += m.velocity * dt
            m.position.x += sin(m.phase + m.age * 1.3) * 0.06 * u * dt
            m.angles.z += m.spin.z * dt
            shown = m.position

        case .bats:
            m.position += m.velocity * dt
            let beat: Float = sin(m.age * m.spin.x + m.phase)
            // Une trajectoire qui ondule, et le corps qui sautille à chaque coup d'aile.
            let wave: Float = sin(m.age * 3 + m.phase) * 0.05 * u
            shown = m.position + Vec3(0, wave + beat * 0.012 * u, 0)
            let look: Int = beat > 0 ? 0 : 1
            if look != m.frame, look < shapes.count {
                m.frame = look
                m.node.geometry = shapes[look]
            }

        case .hearts:
            m.position += m.velocity * dt
            m.position.x += sin(m.phase + m.age * 2.2) * 0.1 * u * dt
            m.angles.z = sin(m.phase + m.age * 2.2) * 0.25
            shown = m.position
            // Ils éclosent : petits à la naissance, à leur taille en une demi-seconde.
            width = m.size * min(1, 0.4 + m.age * 1.5)
        }

        // La vitre : les particules ordinaires s'effacent avant de la traverser ; celles qui ont le droit de sortir
        // s'effacent un peu plus loin devant.
        let ahead: Float = simd_dot(shown - glassPoint, glassNormal)
        let glass: Float = m.pops ? (0.25 * u - ahead) / (0.08 * u) : -ahead / (0.05 * u)
        fade *= max(0, min(1, glass))
        fade *= closing

        let plane = m.node
        plane.simdPosition = shown
        plane.simdEulerAngles = m.angles
        plane.simdScale = Vec3(width, width * aspect, 1)
        plane.opacity = CGFloat(max(0, min(1, fade)))
    }

    // MARK: Les images

    /// Un pétale de cerisier : large, la pointe fendue.
    private static func drawPetal(_ color: UIColor) -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, size in
            let w: CGFloat = size.width
            let h: CGFloat = size.height
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0.5 * w, y: 0.96 * h))
            path.addCurve(to: CGPoint(x: 0.36 * w, y: 0.06 * h), control1: CGPoint(x: 0.0, y: 0.72 * h), control2: CGPoint(x: 0.04 * w, y: 0.2 * h))
            path.addLine(to: CGPoint(x: 0.5 * w, y: 0.17 * h))
            path.addLine(to: CGPoint(x: 0.64 * w, y: 0.06 * h))
            path.addCurve(to: CGPoint(x: 0.5 * w, y: 0.96 * h), control1: CGPoint(x: 0.96 * w, y: 0.2 * h), control2: CGPoint(x: w, y: 0.72 * h))
            path.closeSubpath()
            c.addPath(path)
            c.setFillColor(color.cgColor)
            c.fillPath()
            // Le cœur du pétale, plus soutenu, et sa nervure, plus claire
            c.setFillColor(UIColor(hex: 0xE8648C, alpha: 0.45).cgColor)
            c.fillEllipse(in: CGRect(x: 0.41 * w, y: 0.78 * h, width: 0.18 * w, height: 0.15 * h))
            c.setStrokeColor(UIColor(white: 1, alpha: 0.55).cgColor)
            c.setLineWidth(2.5)
            c.setLineCap(.round)
            c.move(to: CGPoint(x: 0.5 * w, y: 0.8 * h))
            c.addLine(to: CGPoint(x: 0.5 * w, y: 0.36 * h))
            c.strokePath()
        }
    }

    /// Le contour d'une étoile à `points` branches. `inner` : le rayon des creux, en part du rayon des pointes.
    private static func starPath(center: CGPoint, radius: CGFloat, inner: CGFloat, points: Int) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<(points * 2) {
            let reach: CGFloat = i % 2 == 0 ? radius : radius * inner
            let turn: CGFloat = CGFloat.pi / CGFloat(points)
            let angle: CGFloat = CGFloat(i) * turn - CGFloat.pi / 2
            let corner = CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
            if i == 0 { path.move(to: corner) } else { path.addLine(to: corner) }
        }
        path.closeSubpath()
        return path
    }

    /// Une étoile dorée dans son halo. Quatre branches fines : un éclat.
    private static func drawStar(points: Int, inner: CGFloat, color: UIColor) -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            c.setShadow(offset: .zero, blur: 7, color: UIColor(hex: 0xFFE9A8, alpha: 0.9).cgColor)
            c.addPath(Celebration.starPath(center: center, radius: 25, inner: inner, points: points))
            c.setFillColor(color.cgColor)
            c.fillPath()
            c.setShadow(offset: .zero, blur: 0, color: nil)
            // Le cœur, presque blanc
            c.addPath(Celebration.starPath(center: center, radius: 12, inner: inner, points: points))
            c.setFillColor(UIColor(hex: 0xFFFBEA, alpha: 0.9).cgColor)
            c.fillPath()
        }
    }

    /// Un confetti : un petit rectangle de papier, avec un reflet.
    private static func drawConfetti(_ color: UIColor) -> UIImage {
        Paint.draw(width: 24, height: 16) { c, size in
            c.setFillColor(color.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(white: 1, alpha: 0.28).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.4))
        }
    }

    /// Un flocon : six branches, chacune avec deux barbes.
    private static func drawFlake() -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, size in
            c.translateBy(x: size.width / 2, y: size.height / 2)
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(4)
            c.setLineCap(.round)
            for i in 0..<6 {
                c.saveGState()
                c.rotate(by: CGFloat(i) * .pi / 3)
                c.move(to: CGPoint(x: 0, y: 0))
                c.addLine(to: CGPoint(x: 0, y: -27))
                c.move(to: CGPoint(x: 0, y: -15))
                c.addLine(to: CGPoint(x: -8, y: -23))
                c.move(to: CGPoint(x: 0, y: -15))
                c.addLine(to: CGPoint(x: 8, y: -23))
                c.strokePath()
                c.restoreGState()
            }
        }
    }

    /// Un flocon vu de loin : une boule de neige floue.
    private static func drawSoftDot() -> UIImage {
        Paint.draw(width: 32, height: 32, opaque: false) { c, size in
            c.setFillColor(UIColor(white: 1, alpha: 0.22).cgColor)
            for k in 0..<6 {
                let radius: CGFloat = 15 - CGFloat(k) * 2
                c.fillEllipse(in: CGRect(x: size.width / 2 - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2))
            }
        }
    }

    /// Une chauve-souris vue de face, ailes levées ou baissées : deux images font le battement.
    private static func drawBat(wingsUp: Bool) -> UIImage {
        Paint.draw(width: 96, height: 48, opaque: false) { c, size in
            let w: CGFloat = size.width
            let h: CGFloat = size.height
            let middle: CGFloat = w / 2
            // Les points d'une aile, côté droit ; l'autre est son reflet.
            let shoulder = CGPoint(x: 0.04 * w, y: 0.38 * h)
            let elbow = CGPoint(x: 0.25 * w, y: (wingsUp ? 0.0 : 0.16) * h)
            let tip = CGPoint(x: (wingsUp ? 0.47 : 0.45) * w, y: (wingsUp ? 0.12 : 0.82) * h)
            let first = CGPoint(x: (wingsUp ? 0.33 : 0.31) * w, y: (wingsUp ? 0.48 : 0.68) * h)
            let second = CGPoint(x: (wingsUp ? 0.19 : 0.17) * w, y: (wingsUp ? 0.6 : 0.7) * h)
            let hip = CGPoint(x: 0.04 * w, y: 0.66 * h)
            let trailing: [CGPoint] = [tip, first, second, hip]
            c.setFillColor(UIColor(hex: 0x2B1E3F).cgColor)
            let sides: [CGFloat] = [-1, 1]
            for side in sides {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: middle + side * shoulder.x, y: shoulder.y))
                path.addQuadCurve(to: CGPoint(x: middle + side * tip.x, y: tip.y), control: CGPoint(x: middle + side * elbow.x, y: elbow.y))
                // Le bord de fuite, en festons : chaque creux remonte vers l'épaule.
                for k in 1..<trailing.count {
                    let from: CGPoint = trailing[k - 1]
                    let to: CGPoint = trailing[k]
                    let pull = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 - 0.13 * h)
                    path.addQuadCurve(to: CGPoint(x: middle + side * to.x, y: to.y), control: CGPoint(x: middle + side * pull.x, y: pull.y))
                }
                path.closeSubpath()
                c.addPath(path)
                c.fillPath()
            }
            // Le corps, la tête, les oreilles
            c.fillEllipse(in: CGRect(x: middle - 0.055 * w, y: 0.3 * h, width: 0.11 * w, height: 0.46 * h))
            c.fillEllipse(in: CGRect(x: middle - 0.06 * w, y: 0.16 * h, width: 0.12 * w, height: 0.26 * h))
            for side in sides {
                c.move(to: CGPoint(x: middle + side * 0.055 * w, y: 0.26 * h))
                c.addLine(to: CGPoint(x: middle + side * 0.065 * w, y: 0.04 * h))
                c.addLine(to: CGPoint(x: middle + side * 0.012 * w, y: 0.2 * h))
                c.closePath()
                c.fillPath()
            }
            // Deux yeux orange : on la voit même sur un mur sombre.
            c.setFillColor(UIColor(hex: 0xFFA41C).cgColor)
            for side in sides {
                c.fillEllipse(in: CGRect(x: middle + side * 0.026 * w - 1.6, y: 0.26 * h - 1.6, width: 3.2, height: 3.2))
            }
        }
    }

    /// Un cœur, avec un reflet en haut à gauche.
    private static func drawHeart(_ color: UIColor) -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, size in
            let w: CGFloat = size.width
            let h: CGFloat = size.height
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0.5 * w, y: 0.92 * h))
            path.addCurve(to: CGPoint(x: 0.06 * w, y: 0.36 * h), control1: CGPoint(x: 0.36 * w, y: 0.78 * h), control2: CGPoint(x: 0.06 * w, y: 0.6 * h))
            path.addCurve(to: CGPoint(x: 0.5 * w, y: 0.26 * h), control1: CGPoint(x: 0.06 * w, y: 0.04 * h), control2: CGPoint(x: 0.44 * w, y: 0.06 * h))
            path.addCurve(to: CGPoint(x: 0.94 * w, y: 0.36 * h), control1: CGPoint(x: 0.56 * w, y: 0.06 * h), control2: CGPoint(x: 0.94 * w, y: 0.04 * h))
            path.addCurve(to: CGPoint(x: 0.5 * w, y: 0.92 * h), control1: CGPoint(x: 0.94 * w, y: 0.6 * h), control2: CGPoint(x: 0.64 * w, y: 0.78 * h))
            path.closeSubpath()
            c.addPath(path)
            c.setFillColor(color.cgColor)
            c.fillPath()
            c.setFillColor(UIColor(white: 1, alpha: 0.38).cgColor)
            c.fillEllipse(in: CGRect(x: 0.2 * w, y: 0.2 * h, width: 0.18 * w, height: 0.13 * h))
        }
    }
}

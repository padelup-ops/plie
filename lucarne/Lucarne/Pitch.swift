import SceneKit
import simd
import SwiftUI
import UIKit

// MARK: - Les stades

/// L'ambiance d'un stade : la couleur de l'herbe, du ciel et de la lumière.
struct Theme {
    let fr: String
    let en: String
    let grassA: UInt32
    let grassB: UInt32
    let around: UInt32
    let sky: UInt32
    let light: UInt32
    /// Force de la lumière du ciel et du soleil (ou des projecteurs).
    let ambient: CGFloat
    let sun: CGFloat
    /// Ce qui reste de la couleur des tribunes (elles s'assombrissent le soir).
    let crowd: CGFloat
    let panels: [UInt32]

    var name: String { Lang.text(fr, en) }

    static let all: [Theme] = [
        Theme(fr: "Le terrain d'entraînement", en: "The training ground", grassA: 0x4FA64B, grassB: 0x449A43, around: 0x2F7A38,
              sky: 0xBFE3F5, light: 0xFFFFFF, ambient: 620, sun: 780, crowd: 1.0, panels: [0xF4F4F4, 0x2F6FE4, 0xF2C230, 0xE5484D]),
        Theme(fr: "Le stade de quartier", en: "The neighbourhood ground", grassA: 0x6BA445, grassB: 0x5F983D, around: 0x47782F,
              sky: 0xF7D9A8, light: 0xFFE9C4, ambient: 560, sun: 860, crowd: 0.92, panels: [0xF08A24, 0xF4F4F4, 0x2FB67C, 0x30343C]),
        Theme(fr: "Le stade municipal", en: "The city stadium", grassA: 0x3F9460, grassB: 0x378857, around: 0x275F40,
              sky: 0x8E7AB8, light: 0xFFD9D0, ambient: 520, sun: 700, crowd: 0.75, panels: [0x8E5BD0, 0xF4F4F4, 0xD8527A, 0x1F6FEB]),
        Theme(fr: "La nocturne", en: "The night game", grassA: 0x2F8A5A, grassB: 0x287C50, around: 0x163F2C,
              sky: 0x0B1226, light: 0xE6F0FF, ambient: 430, sun: 900, crowd: 0.5, panels: [0x12B5B0, 0x111318, 0xE0B43A, 0xF4F4F4]),
    ]

    static func of(_ level: Level) -> Theme { all[max(0, min(all.count - 1, level.world))] }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// Couleur écrite « RRGGBB » dans Levels.json.
    convenience init(code: String?) {
        self.init(hex: UInt32(code ?? "", radix: 16) ?? 0x808080)
    }

    /// La même couleur, plus sombre (0) ou telle quelle (1).
    func dimmed(_ keep: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * keep, green: g * keep, blue: b * keep, alpha: a)
    }
}

// MARK: - Un joueur

/// Un petit joueur fait de formes simples : il court, tacle, tombe, plonge.
final class Figure {
    enum Pose {
        case upright
        /// En plein tacle glissé.
        case slide
        /// À terre ; `left` est le temps qu'il lui reste avant de se relever.
        case down(left: Double)
        /// Gardien : plongeon ou au sol, vers la droite (1) ou la gauche (-1) du terrain.
        case dive(side: Double, left: Double)
        /// Gardien : ballon dans les mains.
        case hold
    }

    let root = SCNNode()
    private let body = SCNNode()
    private let legs = [SCNNode(), SCNNode()]
    private let arms = [SCNNode(), SCNNode()]
    private let keeper: Bool
    private var stride = 0.0
    private var lean: Float = 0
    private var roll: Float = 0
    private var reach: Float = 0
    private var yaw: Float = 0
    private var lastX = 0.0
    private var lastY = 0.0
    private var placed = false

    private static let skins: [UInt32] = [0xF2C9A0, 0xD9A066, 0x9C6B43, 0x6B4A2F]
    private static let hairs: [UInt32] = [0x2B1D12, 0x111111, 0xB8792F, 0x5A3A1E, 0xE8D9A0]

    private static func paint(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .lambert
        return m
    }

    init(kit: UIColor, shorts: UIColor, look: Int, keeper: Bool = false) {
        self.keeper = keeper
        let skin = Figure.paint(UIColor(hex: Figure.skins[look % Figure.skins.count]))
        let hair = Figure.paint(UIColor(hex: Figure.hairs[(look / 2 + look) % Figure.hairs.count]))
        let shirt = Figure.paint(kit)
        let pants = Figure.paint(shorts)
        let socks = Figure.paint(kit.dimmed(0.82))
        let boots = Figure.paint(UIColor(hex: 0x16181C))

        root.addChildNode(Stage.shade(size: 1.7, strength: 0.42))
        root.addChildNode(body)

        let torso = SCNNode(geometry: SCNCapsule(capRadius: 0.27, height: 0.94))
        torso.geometry?.firstMaterial = shirt
        torso.position = SCNVector3(0, 1.1, 0)
        body.addChildNode(torso)

        let hips = SCNNode(geometry: SCNCylinder(radius: 0.275, height: 0.3))
        hips.geometry?.firstMaterial = pants
        hips.position = SCNVector3(0, 0.7, 0)
        body.addChildNode(hips)

        let head = SCNNode(geometry: SCNSphere(radius: 0.215))
        head.geometry?.firstMaterial = skin
        head.position = SCNVector3(0, 1.77, 0)
        body.addChildNode(head)

        let top = SCNNode(geometry: SCNSphere(radius: 0.222))
        top.geometry?.firstMaterial = hair
        top.scale = SCNVector3(1, 0.72, 1)
        top.position = SCNVector3(0, 1.85, 0.035)
        body.addChildNode(top)

        for (k, side) in [Float(-1), Float(1)].enumerated() {
            let leg = legs[k]
            leg.position = SCNVector3(side * 0.13, 0.64, 0)
            let thigh = SCNNode(geometry: SCNCapsule(capRadius: 0.095, height: 0.4))
            thigh.geometry?.firstMaterial = skin
            thigh.position = SCNVector3(0, -0.16, 0)
            leg.addChildNode(thigh)
            let sock = SCNNode(geometry: SCNCapsule(capRadius: 0.09, height: 0.36))
            sock.geometry?.firstMaterial = socks
            sock.position = SCNVector3(0, -0.42, 0)
            leg.addChildNode(sock)
            let boot = SCNNode(geometry: SCNBox(width: 0.16, height: 0.1, length: 0.3, chamferRadius: 0.04))
            boot.geometry?.firstMaterial = boots
            boot.position = SCNVector3(0, -0.6, -0.06)
            leg.addChildNode(boot)
            body.addChildNode(leg)

            let arm = arms[k]
            arm.position = SCNVector3(side * 0.35, 1.42, 0)
            let sleeve = SCNNode(geometry: SCNCapsule(capRadius: 0.085, height: 0.3))
            sleeve.geometry?.firstMaterial = shirt
            sleeve.position = SCNVector3(0, -0.1, 0)
            arm.addChildNode(sleeve)
            let forearm = SCNNode(geometry: SCNCapsule(capRadius: 0.07, height: 0.4))
            forearm.geometry?.firstMaterial = keeper ? shirt : skin
            forearm.position = SCNVector3(0, -0.36, 0)
            arm.addChildNode(forearm)
            if keeper {
                let glove = SCNNode(geometry: SCNSphere(radius: 0.11))
                glove.geometry?.firstMaterial = Figure.paint(UIColor(hex: 0xF4F4F4))
                glove.position = SCNVector3(0, -0.6, 0)
                arm.addChildNode(glove)
            }
            body.addChildNode(arm)
        }
        root.scale = SCNVector3(1.08, 1.08, 1.08)
    }

    /// Place le joueur à (x, y), tourné vers (fx, fy), dans la posture voulue.
    func show(x: Double, y: Double, fx: Double, fy: Double, pose: Pose, dt: Double) {
        let moved = placed ? hypot(x - lastX, y - lastY) : 0
        lastX = x
        lastY = y
        placed = true
        root.position = SCNVector3(Float(x), 0, Float(-y))
        let ease = Float(min(1, dt * 14))

        // Il se tourne vers là où il va, sans à-coup.
        if keeper {
            yaw = Float.pi
        } else {
            let wanted = Float(atan2(-fx, fy))
            var turn = wanted - yaw
            while turn > Float.pi { turn -= 2 * Float.pi }
            while turn < -Float.pi { turn += 2 * Float.pi }
            yaw += turn * Float(min(1, dt * 12))
        }
        root.eulerAngles = SCNVector3(0, yaw, 0)

        var leanTo: Float = 0, rollTo: Float = 0, reachTo: Float = keeper ? 0.35 : 0
        var running = true
        switch pose {
        case .upright:
            break
        case .slide:
            leanTo = 1.3
            running = false
        case .down(let left):
            leanTo = 1.3 * Float(min(1, left / 0.35))
            running = false
        case .dive(let side, let left):
            rollTo = Float(side) * 1.3 * Float(min(1, left / 0.3))
            reachTo = 1
            running = false
        case .hold:
            reachTo = 0.6
        }
        lean += (leanTo - lean) * ease
        roll += (rollTo - roll) * ease
        reach += (reachTo - reach) * ease
        body.eulerAngles = SCNVector3(lean, 0, roll)

        let speed = dt > 0 ? moved / dt : 0
        stride += moved * 2.7
        let swing = running ? Float(sin(stride) * min(1, speed / 2.5) * 0.85) : 0
        body.position = SCNVector3(0, running ? Float(abs(sin(stride)) * 0.05 * min(1, speed / 2.5)) : 0, 0)
        if lean > 0.4 {
            // À terre : une jambe tendue vers le ballon, l'autre repliée.
            legs[0].eulerAngles = SCNVector3(-0.25, 0, 0)
            legs[1].eulerAngles = SCNVector3(0.75, 0, 0)
            arms[0].eulerAngles = SCNVector3(0.5, 0, -0.9)
            arms[1].eulerAngles = SCNVector3(0.5, 0, 0.9)
        } else {
            legs[0].eulerAngles = SCNVector3(swing, 0, 0)
            legs[1].eulerAngles = SCNVector3(-swing, 0, 0)
            // Les bras balancent à contretemps ; ceux du gardien s'écartent, puis se tendent au-dessus de la tête.
            let up = -reach * 2.7
            arms[0].eulerAngles = SCNVector3(-swing * 0.7 + up, 0, -reach * 0.5)
            arms[1].eulerAngles = SCNVector3(swing * 0.7 + up, 0, reach * 0.5)
        }
    }
}

// MARK: - La scène en 3D

/// Le terrain en 3D (SceneKit), vu de derrière le ballon : l'herbe tondue en bandes, les lignes, les buts,
/// les panneaux, les tribunes, les joueurs.
///
/// Repère de la scène : x vers la droite, y vers le haut, z vers le joueur. Un point (x, y) du terrain, à la
/// hauteur h, se pose en (x, h, -y) : le but adverse est au fond de l'écran.
///
/// La partie avance ici, dans la boucle d'affichage de SceneKit : chaque image montre l'état qu'on vient de calculer.
final class Stage: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    let level: Level
    let theme: Theme
    /// La partie montrée.
    var play: Play?

    private let ball = SCNNode()
    private let ballSkin = SCNNode()
    private let ballShade: SCNNode
    private var spin = simd_quatf(angle: 0, axis: simd_float3(0, 1, 0))
    private var figures: [Int: Figure] = [:]
    private var lastTime: TimeInterval?
    private var eyeX = 0.0
    private var eyeY = 0.0
    private var aspect = 0.46
    private var squash: Float = 0
    private let confetti = SCNNode()

    init(level: Level, skin: String) {
        self.level = level
        theme = Theme.of(level)
        ballShade = Stage.shade(size: 1.5, strength: 0.5)
        super.init()
        buildLight()
        buildGround()
        buildSurroundings()
        buildGoal(far: true)
        if level.duel { buildGoal(far: false) }
        buildActors()
        buildBall(skin: skin)
        scene.rootNode.addChildNode(confetti)
        let start = Match(level: level)
        eyeX = start.x
        eyeY = start.y
        sync(start, dt: 0)
    }

    // MARK: Lumière, caméra

    private func buildLight() {
        scene.background.contents = UIColor(hex: theme.sky)
        scene.fogColor = UIColor(hex: theme.sky)
        scene.fogStartDistance = 55
        scene.fogEndDistance = 130

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = theme.ambient
        ambient.color = UIColor(hex: theme.light)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = theme.sun
        sun.color = UIColor(hex: theme.light)
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-1.05, 0.5, 0)
        scene.rootNode.addChildNode(sunNode)

        let camera = SCNCamera()
        camera.zNear = 1
        camera.zFar = 320
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
    }

    /// Règle l'angle de vue selon la forme de l'écran : sur un écran haut on voit toute la largeur utile du terrain,
    /// sur un écran large on garde la même hauteur de champ qu'un iPad debout.
    func frame(size: CGSize) {
        guard size.width > 1, size.height > 1, let camera = cameraNode.camera else { return }
        aspect = Double(size.width / size.height)
        if aspect < 0.8 {
            camera.projectionDirection = .horizontal
            camera.fieldOfView = aspect < 0.6 ? 34 : 38
        } else {
            camera.projectionDirection = .vertical
            camera.fieldOfView = 46
        }
    }

    private func aim(_ match: Match, dt: Double) {
        // La caméra suit le ballon de derrière, sans jamais tourner : glisser le doigt vers le haut, c'est toujours vers le but.
        let slack = max(0, match.width / 2 - 4.2)
        let wantX = max(-slack, min(slack, match.x * 0.55))
        let wantY = max(2, min(match.length + 1, match.y))
        let ease = dt <= 0 ? 1 : min(1, dt * 4.5)
        eyeX += (wantX - eyeX) * ease
        eyeY += (wantY - eyeY) * ease
        // En match on recule un peu plus : le danger vient aussi de derrière.
        let back = match.duel ? 12.0 : 10.5
        let high = match.duel ? 16.5 : 15.0
        cameraNode.position = SCNVector3(Float(eyeX), Float(high), Float(-(eyeY - back)))
        cameraNode.look(at: SCNVector3(Float(eyeX), 0, Float(-(eyeY + 3.5))), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
    }

    // MARK: Le terrain

    private static let margin = 6.0
    private static let grain = 22.0

    /// L'ombre ronde et douce posée sous un joueur ou sous le ballon. Dessinée juste après l'herbe et sans tenir compte
    /// de la profondeur : jamais de scintillement, et tout le reste se dessine par-dessus.
    static func shade(size: CGFloat, strength: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.diffuse.contents = shadeImage
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        m.transparency = strength
        plane.firstMaterial = m
        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.position = SCNVector3(0, 0.02, 0)
        node.renderingOrder = -5
        return node
    }

    private static let shadeImage: UIImage = {
        let side: CGFloat = 96
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let colors = [UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 0.75).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) else { return }
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: side / 2, y: side / 2), startRadius: 0,
                                             endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side / 2, options: [])
        }
    }()

    /// L'herbe, les lignes, la boue et les flèches, dessinées d'un seul tenant.
    private static func groundImage(_ level: Level, _ theme: Theme) -> UIImage {
        let m = margin, g = CGFloat(grain)
        let size = CGSize(width: CGFloat(level.width + 2 * m) * g, height: CGFloat(level.length + 2 * m) * g)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func px(_ x: Double) -> CGFloat { CGFloat(x + level.width / 2 + m) * g }
        func py(_ y: Double) -> CGFloat { CGFloat(level.length + m - y) * g }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: px(x - w / 2), y: py(y + h / 2), width: CGFloat(w) * g, height: CGFloat(h) * g)
        }
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: theme.around).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            // Les bandes de tonte
            let band = 4.0
            var k = 0
            while Double(k) * band < level.length {
                let from = Double(k) * band, to = min(level.length, from + band)
                UIColor(hex: k % 2 == 0 ? theme.grassA : theme.grassB).setFill()
                c.fill(rect(0, (from + to) / 2, level.width, to - from))
                k += 1
            }
            // Un peu de grain dans l'herbe
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) & 0xFFFF) / 65535
            }
            for n in 0..<5200 {
                (n % 2 == 0 ? UIColor(white: 1, alpha: 0.05) : UIColor(white: 0, alpha: 0.06)).setFill()
                c.fill(CGRect(x: random() * size.width, y: random() * size.height, width: 2 + random() * 3, height: 3 + random() * 6))
            }
            // La boue
            for a in level.actors where a.kind == .mud {
                let r = rect(a.x, a.y, a.w, a.h)
                UIColor(hex: 0x5B4028, alpha: 0.92).setFill()
                UIBezierPath(roundedRect: r, cornerRadius: g * 1.1).fill()
                UIColor(hex: 0x3F2B1A, alpha: 0.55).setFill()
                for _ in 0..<Int(a.w * a.h * 1.2) {
                    let s = g * (0.25 + random() * 0.5)
                    c.fillEllipse(in: CGRect(x: r.minX + random() * (r.width - s), y: r.minY + random() * (r.height - s), width: s, height: s * 0.7))
                }
                UIColor(hex: 0x8A6A45, alpha: 0.5).setFill()
                for _ in 0..<Int(a.w * a.h * 0.5) {
                    let s = g * (0.15 + random() * 0.3)
                    c.fillEllipse(in: CGRect(x: r.minX + random() * (r.width - s), y: r.minY + random() * (r.height - s), width: s, height: s * 0.6))
                }
            }
            // Les flèches
            for a in level.actors where a.kind == .boost {
                let r = rect(a.x, a.y, a.w, a.h)
                UIColor(hex: 0xFFE14A, alpha: 0.22).setFill()
                UIBezierPath(roundedRect: r, cornerRadius: g * 0.5).fill()
                c.saveGState()
                c.translateBy(x: r.midX, y: r.midY)
                c.rotate(by: CGFloat(atan2(a.dx, a.dy)))
                let along = CGFloat(abs(a.dy) > 0.5 ? a.h : a.w) * g
                let across = CGFloat(abs(a.dy) > 0.5 ? a.w : a.h) * g
                UIColor(hex: 0xFFE14A, alpha: 0.95).setStroke()
                c.setLineWidth(g * 0.3)
                c.setLineCap(.round)
                c.setLineJoin(.round)
                for step in [-0.28, 0.0, 0.28] {
                    let cy = -CGFloat(step) * along
                    c.move(to: CGPoint(x: -across * 0.3, y: cy + across * 0.16))
                    c.addLine(to: CGPoint(x: 0, y: cy - across * 0.16))
                    c.addLine(to: CGPoint(x: across * 0.3, y: cy + across * 0.16))
                    c.strokePath()
                }
                c.restoreGState()
            }
            // Les lignes
            UIColor(white: 1, alpha: 0.88).setStroke()
            c.setLineWidth(g * 0.13)
            c.stroke(rect(0, level.length / 2, level.width, level.length))
            let boxWide = min(level.width - 2, level.goal * 2 + 5), boxDeep = 7.0
            let smallWide = level.goal * 2 + 1.6, smallDeep = 2.6
            c.stroke(rect(0, level.length - boxDeep / 2, boxWide, boxDeep))
            c.stroke(rect(0, level.length - smallDeep / 2, smallWide, smallDeep))
            UIColor(white: 1, alpha: 0.88).setFill()
            c.fillEllipse(in: rect(0, level.length - 5, 0.3, 0.3))
            if level.duel {
                c.stroke(rect(0, boxDeep / 2, boxWide, boxDeep))
                c.stroke(rect(0, smallDeep / 2, smallWide, smallDeep))
                c.fillEllipse(in: rect(0, 5, 0.3, 0.3))
                c.move(to: CGPoint(x: px(-level.width / 2), y: py(level.length / 2)))
                c.addLine(to: CGPoint(x: px(level.width / 2), y: py(level.length / 2)))
                c.strokePath()
                c.strokeEllipse(in: rect(0, level.length / 2, 8, 8))
                c.fillEllipse(in: rect(0, level.length / 2, 0.36, 0.36))
            } else {
                // Défi : un rond de départ sous le ballon.
                c.strokeEllipse(in: rect(0, 3, 3, 3))
            }
        }
    }

    private func buildGround() {
        let m = Stage.margin
        // Très loin autour : la même herbe sombre, pour ne jamais voir le bord du monde.
        let far = SCNPlane(width: 400, height: 500)
        let farPaint = SCNMaterial()
        farPaint.diffuse.contents = UIColor(hex: theme.around)
        farPaint.lightingModel = .lambert
        far.firstMaterial = farPaint
        let farNode = SCNNode(geometry: far)
        farNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        farNode.position = SCNVector3(0, -0.05, Float(-level.length / 2))
        farNode.renderingOrder = -11
        scene.rootNode.addChildNode(farNode)

        let plane = SCNPlane(width: CGFloat(level.width + 2 * m), height: CGFloat(level.length + 2 * m))
        let paint = SCNMaterial()
        paint.diffuse.contents = Stage.groundImage(level, theme)
        paint.diffuse.mipFilter = .linear
        paint.diffuse.maxAnisotropy = 8
        paint.lightingModel = .lambert
        plane.firstMaterial = paint
        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.position = SCNVector3(0, 0, Float(-level.length / 2))
        node.renderingOrder = -10
        scene.rootNode.addChildNode(node)
    }

    // MARK: Panneaux et tribunes

    private static let crowdImage: UIImage = {
        let size = CGSize(width: 512, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: 0x2A2F3A).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            var seed: UInt64 = 0xC0FFEE1234
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) & 0xFFFF) / 65535
            }
            let faces: [UInt32] = [0xF2C9A0, 0xD9A066, 0x9C6B43]
            let shirts: [UInt32] = [0xE8E8E8, 0xF2C230, 0xE5484D, 0x3FA7D6, 0x2FB67C, 0xF08A24, 0x8E5BD0, 0x30343C, 0xD9A066, 0xF4F4F4]
            // Des rangées de spectateurs : une tête, des épaules.
            for row in 0..<14 {
                let y = CGFloat(row) * 18 + 6
                UIColor(hex: 0x1D212A).setFill()
                c.fill(CGRect(x: 0, y: y + 13, width: size.width, height: 5))
                var x = random() * 8
                while x < size.width {
                    if random() > 0.12 {
                        UIColor(hex: shirts[Int(random() * 9.99)]).setFill()
                        c.fill(CGRect(x: x, y: y + 6, width: 9, height: 9))
                        UIColor(hex: faces[Int(random() * 2.99)]).setFill()
                        c.fillEllipse(in: CGRect(x: x + 2, y: y, width: 6, height: 6))
                    }
                    x += 12 + random() * 2
                }
            }
        }
    }()

    private func buildSurroundings() {
        let side = level.width / 2 + 1.6
        let from = -4.0, to = level.length + 4.0
        let group = SCNNode()

        // Les panneaux autour du terrain : des blocs de couleur.
        func panel(_ x: Double, _ y: Double, _ long: Double, alongX: Bool, _ k: Int) {
            let box = SCNBox(width: CGFloat(alongX ? long - 0.08 : 0.18), height: 0.85, length: CGFloat(alongX ? 0.18 : long - 0.08), chamferRadius: 0.02)
            let paint = SCNMaterial()
            paint.diffuse.contents = UIColor(hex: theme.panels[k % theme.panels.count]).dimmed(0.55 + 0.45 * theme.crowd)
            paint.lightingModel = .lambert
            box.firstMaterial = paint
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(Float(x), 0.43, Float(-y))
            group.addChildNode(node)
        }
        let long = 4.0
        var y = from, k = 0
        while y < to - 0.01 {
            let piece = min(long, to - y)
            panel(-side, y + piece / 2, piece, alongX: false, k)
            panel(side, y + piece / 2, piece, alongX: false, k + 2)
            y += piece
            k += 1
        }
        var x = -side
        k = 1
        while x < side - 0.01 {
            let piece = min(long, side - x)
            // Derrière chaque but, on laisse la place du filet.
            panel(x + piece / 2, to, piece, alongX: true, k)
            panel(x + piece / 2, from, piece, alongX: true, k + 1)
            x += piece
            k += 1
        }
        scene.rootNode.addChildNode(group.flattenedClone())

        // Les tribunes : trois grands plans inclinés couverts de spectateurs.
        func stand(width: Double, at position: SCNVector3, turn: Float) {
            let deep = 13.0, slope = 0.85
            let plane = SCNPlane(width: CGFloat(width), height: CGFloat(deep))
            let paint = SCNMaterial()
            paint.diffuse.contents = Stage.crowdImage
            paint.diffuse.wrapS = .repeat
            paint.diffuse.wrapT = .repeat
            paint.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(width / 11), 1.6, 1)
            paint.diffuse.mipFilter = .linear
            paint.multiply.contents = UIColor(white: theme.crowd, alpha: 1)
            paint.lightingModel = .constant
            plane.firstMaterial = paint
            let tilt = SCNNode(geometry: plane)
            tilt.eulerAngles = SCNVector3(-Float(slope), 0, 0)
            tilt.position = SCNVector3(0, Float(deep / 2 * cos(slope)) + 0.9, -Float(deep / 2 * sin(slope)))
            let holder = SCNNode()
            holder.addChildNode(tilt)
            holder.position = position
            holder.eulerAngles = SCNVector3(0, turn, 0)
            scene.rootNode.addChildNode(holder)
        }
        let long2 = level.length + 44
        stand(width: long2, at: SCNVector3(Float(side + 1.2), 0, Float(-level.length / 2)), turn: -Float.pi / 2)
        stand(width: long2, at: SCNVector3(Float(-side - 1.2), 0, Float(-level.length / 2)), turn: Float.pi / 2)
        stand(width: level.width + 44, at: SCNVector3(0, 0, Float(-(to + 3.2))), turn: 0)
    }

    // MARK: Les buts

    private static let netImage: UIImage = {
        let side: CGFloat = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            UIColor(white: 1, alpha: 0.75).setStroke()
            ctx.cgContext.setLineWidth(5)
            ctx.cgContext.stroke(CGRect(x: 0, y: 0, width: side, height: side))
        }
    }()

    private func buildGoal(far: Bool) {
        let goal = SCNNode()
        let tall = 2.5, deep = 2.2
        let white = SCNMaterial()
        white.diffuse.contents = UIColor(white: 0.97, alpha: 1)
        white.lightingModel = .lambert
        for side in [-1.0, 1.0] {
            let post = SCNNode(geometry: SCNCylinder(radius: 0.13, height: CGFloat(tall)))
            post.geometry?.firstMaterial = white
            post.position = SCNVector3(Float(side * level.goal), Float(tall / 2), 0)
            goal.addChildNode(post)
        }
        let bar = SCNNode(geometry: SCNCylinder(radius: 0.13, height: CGFloat(level.goal * 2 + 0.26)))
        bar.geometry?.firstMaterial = white
        bar.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        bar.position = SCNVector3(0, Float(tall), 0)
        goal.addChildNode(bar)

        func net(_ width: Double, _ height: Double) -> SCNNode {
            let plane = SCNPlane(width: CGFloat(width), height: CGFloat(height))
            let paint = SCNMaterial()
            paint.diffuse.contents = Stage.netImage
            paint.diffuse.wrapS = .repeat
            paint.diffuse.wrapT = .repeat
            paint.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(width / 0.4), Float(height / 0.4), 1)
            paint.diffuse.mipFilter = .linear
            paint.lightingModel = .constant
            paint.isDoubleSided = true
            paint.writesToDepthBuffer = false
            plane.firstMaterial = paint
            let node = SCNNode(geometry: plane)
            node.renderingOrder = 5
            return node
        }
        let back = net(level.goal * 2, tall)
        back.position = SCNVector3(0, Float(tall / 2), Float(-deep))
        goal.addChildNode(back)
        let roof = net(level.goal * 2, deep)
        roof.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        roof.position = SCNVector3(0, Float(tall), Float(-deep / 2))
        goal.addChildNode(roof)
        for side in [-1.0, 1.0] {
            let wall = net(deep, tall)
            wall.eulerAngles = SCNVector3(0, Float.pi / 2, 0)
            wall.position = SCNVector3(Float(side * level.goal), Float(tall / 2), Float(-deep / 2))
            goal.addChildNode(wall)
        }
        if far {
            goal.position = SCNVector3(0, 0, Float(-level.length))
        } else {
            goal.eulerAngles = SCNVector3(0, Float.pi, 0)
        }
        scene.rootNode.addChildNode(goal)
    }

    // MARK: Obstacles et joueurs

    private func solid(_ color: UInt32) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = UIColor(hex: color)
        m.lightingModel = .lambert
        return m
    }

    private func buildActors() {
        let fixed = SCNNode()
        let kit = level.duel ? UIColor(code: level.kit) : UIColor(hex: 0x2F6FE4)
        let shorts = level.duel ? UIColor(code: level.shorts) : UIColor(hex: 0xF4F4F4)
        for (i, a) in level.actors.enumerated() {
            switch a.kind {
            case .cone:
                let node = SCNNode()
                let cone = SCNNode(geometry: SCNCone(topRadius: 0.05, bottomRadius: 0.3, height: 0.62))
                cone.geometry?.firstMaterial = solid(0xFF7A1A)
                cone.position = SCNVector3(0, 0.33, 0)
                node.addChildNode(cone)
                let foot = SCNNode(geometry: SCNBox(width: 0.72, height: 0.05, length: 0.72, chamferRadius: 0.02))
                foot.geometry?.firstMaterial = solid(0xFF7A1A)
                foot.position = SCNVector3(0, 0.03, 0)
                node.addChildNode(foot)
                let ring = SCNNode(geometry: SCNCylinder(radius: 0.2, height: 0.12))
                ring.geometry?.firstMaterial = solid(0xF4F4F4)
                ring.position = SCNVector3(0, 0.36, 0)
                node.addChildNode(ring)
                node.position = SCNVector3(Float(a.x), 0, Float(-a.y))
                fixed.addChildNode(node)
                scene.rootNode.addChildNode(place(Stage.shade(size: 1.1, strength: 0.35), a.x, a.y))
            case .dummy:
                // Un mannequin d'entraînement : une silhouette plate, jaune, sur un pied.
                let node = SCNNode()
                let trunk = SCNNode(geometry: SCNCapsule(capRadius: 0.36, height: 1.5))
                trunk.geometry?.firstMaterial = solid(0xF2C230)
                trunk.scale = SCNVector3(1, 1, 0.32)
                trunk.position = SCNVector3(0, 0.95, 0)
                node.addChildNode(trunk)
                let head = SCNNode(geometry: SCNSphere(radius: 0.22))
                head.geometry?.firstMaterial = solid(0xF2C230)
                head.scale = SCNVector3(1, 1, 0.4)
                head.position = SCNVector3(0, 1.95, 0)
                node.addChildNode(head)
                let foot = SCNNode(geometry: SCNCylinder(radius: 0.4, height: 0.1))
                foot.geometry?.firstMaterial = solid(0x30343C)
                foot.position = SCNVector3(0, 0.05, 0)
                node.addChildNode(foot)
                node.position = SCNVector3(Float(a.x), 0, Float(-a.y))
                fixed.addChildNode(node)
                scene.rootNode.addChildNode(place(Stage.shade(size: 1.5, strength: 0.4), a.x, a.y))
            case .hurdle:
                let node = SCNNode()
                let bar = SCNNode(geometry: SCNBox(width: CGFloat(a.w), height: 0.1, length: 0.1, chamferRadius: 0.03))
                bar.geometry?.firstMaterial = solid(0xF4F4F4)
                bar.position = SCNVector3(0, 0.44, 0)
                node.addChildNode(bar)
                let feet = max(2, Int(a.w / 2.4) + 1)
                for k in 0..<feet {
                    let x = -a.w / 2 + 0.1 + (a.w - 0.2) * Double(k) / Double(feet - 1)
                    let leg = SCNNode(geometry: SCNBox(width: 0.1, height: 0.44, length: 0.5, chamferRadius: 0.02))
                    leg.geometry?.firstMaterial = solid(0xE5484D)
                    leg.position = SCNVector3(Float(x), 0.22, 0)
                    node.addChildNode(leg)
                }
                node.position = SCNVector3(Float(a.x), 0, Float(-a.y))
                fixed.addChildNode(node)
            case .board:
                let box = SCNNode(geometry: SCNBox(width: CGFloat(a.w), height: 1.15, length: CGFloat(a.h), chamferRadius: 0.05))
                box.geometry?.firstMaterial = solid(theme.panels[i % theme.panels.count])
                box.position = SCNVector3(Float(a.x), 0.58, Float(-a.y))
                fixed.addChildNode(box)
            case .defender, .slider:
                let figure = Figure(kit: kit, shorts: shorts, look: i)
                figures[i] = figure
                scene.rootNode.addChildNode(figure.root)
            case .chaser:
                let figure = Figure(kit: UIColor(hex: 0xF08A24), shorts: UIColor(hex: 0x20242C), look: i)
                figures[i] = figure
                scene.rootNode.addChildNode(figure.root)
            case .player:
                let figure = Figure(kit: kit, shorts: shorts, look: i)
                figures[i] = figure
                scene.rootNode.addChildNode(figure.root)
            case .keeper:
                let figure = Figure(kit: UIColor(hex: 0xB6F03C), shorts: UIColor(hex: 0x1B1E24), look: i, keeper: true)
                figures[i] = figure
                scene.rootNode.addChildNode(figure.root)
            case .mud, .boost:
                break
            }
        }
        scene.rootNode.addChildNode(fixed.flattenedClone())
    }

    private func place(_ node: SCNNode, _ x: Double, _ y: Double) -> SCNNode {
        node.position = SCNVector3(Float(x), 0.02, Float(-y))
        return node
    }

    private func buildBall(skin: String) {
        let sphere = SCNSphere(radius: CGFloat(Match.ball))
        sphere.segmentCount = 40
        let paint = SCNMaterial()
        paint.diffuse.contents = UIImage(named: "ball-" + skin) ?? UIImage(named: "ball-classic") ?? UIColor.white
        paint.diffuse.mipFilter = .linear
        paint.lightingModel = .blinn
        paint.specular.contents = UIColor(white: 0.35, alpha: 1)
        paint.shininess = 0.4
        sphere.firstMaterial = paint
        ballSkin.geometry = sphere
        ball.addChildNode(ballSkin)
        scene.rootNode.addChildNode(ball)
        scene.rootNode.addChildNode(ballShade)
    }

    // MARK: À chaque image

    /// Appelé par SceneKit juste avant de dessiner : la partie avance, puis la scène la recopie.
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard let play else { return }
        let dt = min(0.1, lastTime.map { time - $0 } ?? 0)
        lastTime = time
        let (match, events) = play.advance(at: time)
        for event in events {
            switch event {
            case .goal: burst(at: match.length + 0.8, mine: true)
            case .land: squash = 1
            default: break
            }
        }
        sync(match, dt: dt)
    }

    /// Recopie l'état de la partie dans la scène.
    func sync(_ match: Match, dt: Double) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0

        // Le ballon roule vraiment : il tourne autour de l'axe couché en travers de sa route.
        let speed = hypot(match.vx, match.vy)
        if speed > 0.01, dt > 0, match.held < 0 {
            let axis = simd_normalize(simd_float3(Float(-match.vy), 0, Float(-match.vx)))
            spin = simd_normalize(simd_quatf(angle: Float(speed * dt / Match.ball), axis: axis) * spin)
        }
        ballSkin.simdOrientation = spin
        squash = max(0, squash - Float(dt) * 7)
        ball.scale = SCNVector3(1 + squash * 0.12, 1 - squash * 0.2, 1 + squash * 0.12)
        ball.position = SCNVector3(Float(match.x), Float(match.h + Match.ball) - squash * 0.08, Float(-match.y))
        let size = Float(max(0.55, 1 - match.h * 0.22))
        ballShade.position = SCNVector3(Float(match.x), 0.02, Float(-match.y))
        ballShade.scale = SCNVector3(size, size, size)
        ballShade.opacity = CGFloat(max(0.35, 1 - match.h * 0.35))

        for (i, figure) in figures {
            let s = match.st[i]
            let kind = level.actors[i].kind
            var pose = Figure.Pose.upright
            switch kind {
            case .slider:
                pose = .slide
            case .player:
                if s.mode == 1 { pose = .slide } else if s.mode == 2 { pose = .down(left: s.timer) }
            case .keeper:
                if s.mode == 1 { pose = .dive(side: s.fx, left: 1) }
                else if s.mode == 2 { pose = .dive(side: s.fx, left: s.timer) }
                else if s.mode == 3 { pose = .hold }
            default:
                break
            }
            figure.show(x: s.x, y: s.y, fx: s.fx, fy: s.fy, pose: pose, dt: dt)
        }

        aim(match, dt: dt)
        SCNTransaction.commit()
    }

    /// Les confettis d'un but.
    private func burst(at y: Double, mine: Bool) {
        let system = SCNParticleSystem()
        system.birthRate = 900
        system.emissionDuration = 0.35
        system.loops = false
        system.particleLifeSpan = 2.6
        system.particleLifeSpanVariation = 0.8
        system.particleVelocity = 11
        system.particleVelocityVariation = 5
        system.spreadingAngle = 55
        system.emittingDirection = SCNVector3(0, 1, 0.35)
        system.acceleration = SCNVector3(0, -9, 0)
        system.particleSize = 0.16
        system.particleSizeVariation = 0.08
        system.particleColor = UIColor(hex: 0xFFD75E)
        system.particleColorVariation = SCNVector4(1, 0.2, 0.1, 0)
        system.particleAngularVelocity = 300
        system.particleAngularVelocityVariation = 300
        system.blendMode = .alpha
        let node = SCNNode()
        node.position = SCNVector3(0, 0.5, Float(-y))
        node.addParticleSystem(system)
        confetti.addChildNode(node)
        node.runAction(.sequence([.wait(duration: 4), .removeFromParentNode()]))
    }
}

// MARK: - La vue du jeu

/// La vue 3D : elle prévient quand sa taille change (rotation de l'iPad, iPhone Duo qu'on plie), pour régler l'angle de vue.
final class PitchView: SCNView {
    var onLayout: ((CGSize) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(bounds.size)
    }
}

/// La scène 3D dans SwiftUI. C'est SceneKit qui donne le rythme : l'interface ne fait que lui confier la partie à montrer.
struct PitchScene: UIViewRepresentable {
    let play: Play
    let skin: String

    func makeCoordinator() -> Stage { Stage(level: play.level, skin: skin) }

    func makeUIView(context: Context) -> PitchView {
        let stage = context.coordinator
        let view = PitchView(frame: .zero)
        view.scene = stage.scene
        view.pointOfView = stage.cameraNode
        view.backgroundColor = UIColor(hex: stage.theme.sky)
        // Deux points par point d'écran suffisent : plus de deux fois moins de pixels à dessiner sur les grands iPhone.
        view.contentScaleFactor = min(UIScreen.main.scale, 2)
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        view.onLayout = { [weak stage] size in stage?.frame(size: size) }
        stage.play = play
        view.delegate = stage
        view.isPlaying = true
        return view
    }

    func updateUIView(_ view: PitchView, context: Context) {
        context.coordinator.play = play
        context.coordinator.frame(size: view.bounds.size)
    }
}

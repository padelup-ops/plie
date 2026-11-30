import Metal
import SceneKit
import simd
import SwiftUI
import UIKit

// MARK: - La scène en 3D

/// La poêle sur sa plaque de cuisson, en vraie 3D (SceneKit) : métal qui reflète la pièce, ombres portées,
/// beurre fondu brillant. La poêle s'incline à l'écran comme le téléphone dans la main.
///
/// Repère de la scène : x vers la droite, y vers le haut, z vers le joueur. Le repère de la poêle (x, y de -1 à 1,
/// y vers le bas de l'écran) se pose à plat : (x, y) devient (x, 0, y).
///
/// La partie avance ici, dans la boucle d'affichage de SceneKit (`renderer(_:updateAtTime:)`) : chaque image montre
/// exactement l'état qu'on vient de calculer, sans dépendre du rythme de l'interface.
final class Stage: NSObject, SCNSceneRendererDelegate {
    static let wallHeight: CGFloat = 0.2
    static let rimWidth = 0.075
    /// Hauteur du fond (là où glisse le beurre) au-dessus du centre de la poêle.
    static let floorY: Float = 0.02
    /// Inclinaison maximale de la poêle à l'écran, en radians.
    static let maxTilt: Float = 0.2
    /// Force de l'éclairage ambiant (les reflets de la pièce).
    static let roomLight = 1.0

    let scene = SCNScene()
    let cameraNode = SCNNode()
    private(set) var level: Level
    private(set) var ingredient: Ingredient
    private let withHandle: Bool

    private let pan = SCNNode()
    private let butter = SCNNode()
    private let flames = SCNNode()
    /// La partie montrée (changée depuis l'interface quand on recommence ou qu'on passe à la poêle suivante).
    var game: Game?
    /// Le bonus des crêpes sautées, quand c'est lui qui se joue dans cette poêle.
    var crepeGame: CrepeGame?
    private let crepe = SCNNode()
    private let crepeTurn = SCNNode()
    private let crepeShade = SCNNode()
    private static let device = MTLCreateSystemDefaultDevice()
    private var filmTexture: MTLTexture?
    private var hintTexture: MTLTexture?
    private let butterShade = SCNNode()
    private let filmMaterial = SCNMaterial()
    private let hintNode = SCNNode()
    private let hintMaterial = SCNMaterial()
    private var movers: [(bump: Bump, node: SCNNode)] = []
    private var shownFilm = -1
    private var shownDry = -1
    private var shownGame: ObjectIdentifier?

    /// `thumbnail` : une vue de dessus sans manche, pour les vignettes du menu.
    /// `crepe` : la poêle du bonus, avec une crêpe à faire sauter à la place du beurre.
    init(level: Level, ingredient: Ingredient, thumbnail: Bool = false, crepe: Bool = false) {
        self.level = level
        self.ingredient = ingredient
        withHandle = !thumbnail
        super.init()
        buildRoom(thumbnail: thumbnail)
        buildCooktop()
        buildFlames()
        buildPan(handle: withHandle)
        buildObstacles()
        buildButter()
        if crepe { buildCrepe() }
        scene.rootNode.addChildNode(pan)
    }

    // MARK: Pièce, lumière, caméra

    private func buildRoom(thumbnail: Bool) {
        scene.background.contents = UIColor(red: 0.03, green: 0.03, blue: 0.035, alpha: 1)
        scene.lightingEnvironment.contents = Stage.roomImage
        scene.lightingEnvironment.intensity = CGFloat(Stage.roomLight)

        let camera = SCNCamera()
        camera.projectionDirection = .horizontal
        camera.zNear = 0.1
        camera.zFar = 60
        camera.wantsHDR = true
        // Pas d'exposition automatique : une poêle sombre doit rester sombre, et le beurre garder sa couleur.
        camera.wantsExposureAdaptation = false
        // Pas de halo lumineux : c'est une passe d'image entière pour un effet à peine visible.
        camera.bloomIntensity = 0
        cameraNode.camera = camera
        if thumbnail {
            camera.fieldOfView = 27
            cameraNode.position = SCNVector3(0, 5.0, 0.9)
            cameraNode.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        } else {
            // Vu depuis le joueur : au-dessus de la poêle, un peu en arrière, le manche vers soi.
            // Le cadrage exact dépend de l'écran : voir `frame(size:panel:)`.
            camera.fieldOfView = 31
            cameraNode.position = SCNVector3(0, 4.15, 2.0)
            cameraNode.look(at: SCNVector3(0, 0, 0.42), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        }
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNLight()
        key.type = .directional
        key.intensity = 900
        key.color = UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowRadius = 5
        key.shadowSampleCount = 4
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.shadowColor = UIColor(white: 0, alpha: 0.6)
        key.automaticallyAdjustsShadowProjection = false
        key.orthographicScale = 4.5
        key.zNear = 0.5
        key.zFar = 24
        key.shadowBias = 2
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(-2.6, 7.5, 3.0)
        keyNode.look(at: SCNVector3(0, 0, 0.4), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(keyNode)

        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 40
        let fillNode = SCNNode()
        fillNode.light = fill
        scene.rootNode.addChildNode(fillNode)
    }

    /// La pièce qui se reflète dans le métal et le beurre : un plafond sombre, des fenêtres et des lampes claires.
    private static let roomImage: UIImage = {
        let size = CGSize(width: 1024, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let colors = [UIColor(white: 0.34, alpha: 1).cgColor, UIColor(white: 0.12, alpha: 1).cgColor, UIColor(white: 0.03, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            // Une grande fenêtre, une lampe chaude, un bandeau lumineux : des taches aux bords fondus, pour que leur
            // reflet dans le beurre soit une lueur douce et non un rectangle net.
            func glow(_ color: UIColor, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
                let stops = [color.cgColor, color.withAlphaComponent(0.55).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops, locations: [0, 0.45, 1]) else { return }
                cg.saveGState()
                cg.translateBy(x: x, y: y)
                cg.scaleBy(x: 1, y: height / width)
                cg.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: width, options: [])
                cg.restoreGState()
            }
            glow(UIColor(white: 1, alpha: 1), x: 510, y: 90, width: 230, height: 110)
            glow(UIColor(red: 1, green: 0.86, blue: 0.66, alpha: 1), x: 150, y: 115, width: 110, height: 80)
            glow(UIColor(white: 0.9, alpha: 1), x: 865, y: 107, width: 160, height: 50)
        }
    }()

    // MARK: Plaque de cuisson

    private func buildCooktop() {
        let glass = SCNMaterial()
        glass.lightingModel = .physicallyBased
        glass.diffuse.contents = UIColor(red: 0.035, green: 0.036, blue: 0.04, alpha: 1)
        glass.roughness.contents = NSNumber(value: 0.22)
        glass.metalness.contents = NSNumber(value: 0)
        let top = SCNPlane(width: 30, height: 30)
        top.materials = [glass]
        let topNode = SCNNode(geometry: top)
        topNode.eulerAngles.x = -Float.pi / 2
        topNode.position.y = -0.03
        scene.rootNode.addChildNode(topNode)

        // Une ombre douce sous la poêle
        let shade = SCNPlane(width: 3.3, height: 3.3)
        shade.materials = [Stage.blob]
        let shadeNode = SCNNode(geometry: shade)
        shadeNode.eulerAngles.x = -Float.pi / 2
        shadeNode.position = SCNVector3(0.1, -0.0285, 0.14)
        shadeNode.castsShadow = false
        scene.rootNode.addChildNode(shadeNode)

        flames.position.y = -0.027
        scene.rootNode.addChildNode(flames)
    }

    /// Le brûleur à gaz : une couronne de flammes bleues qui dépasse sous la poêle et palpite. Sa taille suit la poêle.
    private func buildFlames() {
        for old in flames.childNodes { old.removeFromParentNode() }
        let span: CGFloat = 3.6
        let fire = SCNMaterial()
        fire.lightingModel = .constant
        fire.diffuse.contents = Stage.flameImage(reach: min(level.shape.halfWidth, level.shape.halfHeight) / Double(span / 2))
        fire.blendMode = .add
        fire.writesToDepthBuffer = false
        let ring = SCNPlane(width: span, height: span)
        ring.materials = [fire]
        let ringNode = SCNNode(geometry: ring)
        ringNode.eulerAngles.x = -Float.pi / 2
        ringNode.renderingOrder = 1
        ringNode.castsShadow = false
        flames.addChildNode(ringNode)
    }

    /// Change de poêle (ou d'ingrédient) sans changer de scène : on vide la poêle et on la reconstruit sur place.
    /// La vue, la caméra et la pièce restent les mêmes ; rien n'est remplacé sous les pieds de l'affichage.
    private func load(_ level: Level, _ ingredient: Ingredient) {
        self.level = level
        self.ingredient = ingredient
        for old in pan.childNodes { old.removeFromParentNode() }
        for old in hintNode.childNodes { old.removeFromParentNode() }
        for old in butter.childNodes { old.removeFromParentNode() }
        movers = []
        shownGame = nil
        shownFilm = -1
        shownDry = -1
        buildFlames()
        buildPan(handle: withHandle)
        buildObstacles()
        buildButter()
    }

    /// Une tache d'ombre ronde et floue (ombres de contact).
    private static let blob: SCNMaterial = {
        let side: CGFloat = 128
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let picture = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let colors = [UIColor(white: 0, alpha: 0.6).cgColor, UIColor(white: 0, alpha: 0.5).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.62, 1]) {
                let c = CGPoint(x: side / 2, y: side / 2)
                context.cgContext.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: side / 2, options: [])
            }
        }
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = picture
        material.writesToDepthBuffer = false
        return material
    }()

    /// Les flammes vues de dessus. `reach` : rayon de la poêle, en part du demi-côté de l'image.
    private static func flameImage(reach: Double) -> UIImage {
        let side: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let c = CGPoint(x: side / 2, y: side / 2)
            let edge = CGFloat(reach) * side / 2
            // Un halo bleu très doux
            let halo = [UIColor(red: 0.1, green: 0.4, blue: 1, alpha: 0).cgColor,
                        UIColor(red: 0.12, green: 0.45, blue: 1, alpha: 0.22).cgColor,
                        UIColor(red: 0.1, green: 0.4, blue: 1, alpha: 0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: halo, locations: [0, 0.5, 1]) {
                cg.drawRadialGradient(gradient, startCenter: c, startRadius: edge * 0.86, endCenter: c, endRadius: edge * 1.3, options: [])
            }
            // Les langues de feu : bleu sombre dehors, bleu clair au cœur
            let count = 40
            let layers: [(CGFloat, UIColor)] = [(1, UIColor(red: 0.12, green: 0.4, blue: 1, alpha: 0.34)),
                                                (0.68, UIColor(red: 0.3, green: 0.62, blue: 1, alpha: 0.42)),
                                                (0.38, UIColor(red: 0.74, green: 0.9, blue: 1, alpha: 0.5))]
            for tongue in 0..<count {
                let angle = CGFloat(tongue) / CGFloat(count) * 2 * CGFloat.pi
                // Des longueurs un peu irrégulières, toujours les mêmes d'une fois sur l'autre
                let wobble = 0.82 + 0.18 * abs(sin(CGFloat(tongue) * 12.9898))
                let length = edge * 0.27 * wobble
                let width = edge * 0.1
                cg.saveGState()
                cg.translateBy(x: c.x, y: c.y)
                cg.rotate(by: angle)
                for (share, color) in layers {
                    color.setFill()
                    cg.fillEllipse(in: CGRect(x: edge * 0.9, y: -width * share / 2, width: length * share, height: width * share))
                }
                cg.restoreGState()
            }
        }
    }

    // MARK: Poêle

    /// Le contour de la poêle. `scale` et `origin` le placent soit dans la scène (1, 0, y vers le haut),
    /// soit dans une image (pixels, y vers le bas).
    private static func outline(_ shape: PanShape, grow: Double, scale: CGFloat = 1, origin: CGFloat = 0, flip: Bool = true) -> UIBezierPath {
        let cx = origin + CGFloat(shape.x) * scale
        let cy = origin + CGFloat(flip ? -shape.y : shape.y) * scale
        let path = UIBezierPath()
        if shape.k == "c" {
            let r = CGFloat((shape.r ?? 1) + grow) * scale
            path.addArc(withCenter: CGPoint(x: cx, y: cy), radius: r, startAngle: 0, endAngle: 2 * CGFloat.pi, clockwise: true)
        } else {
            let w = CGFloat((shape.w ?? 1) + grow) * scale
            let h = CGFloat((shape.h ?? 1) + grow) * scale
            let c = max(0.001 * scale, min(CGFloat((shape.rad ?? 0) + grow) * scale, min(w, h)))
            let half = CGFloat.pi / 2
            path.addArc(withCenter: CGPoint(x: cx + w - c, y: cy - h + c), radius: c, startAngle: -half, endAngle: 0, clockwise: true)
            path.addArc(withCenter: CGPoint(x: cx + w - c, y: cy + h - c), radius: c, startAngle: 0, endAngle: half, clockwise: true)
            path.addArc(withCenter: CGPoint(x: cx - w + c, y: cy + h - c), radius: c, startAngle: half, endAngle: 2 * half, clockwise: true)
            path.addArc(withCenter: CGPoint(x: cx - w + c, y: cy - h + c), radius: c, startAngle: 2 * half, endAngle: 3 * half, clockwise: true)
        }
        path.close()
        path.flatness = 0.003 * scale
        return path
    }

    private static func surface(_ color: UIColor, roughness: Double, metalness: Double) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = NSNumber(value: roughness)
        material.metalness.contents = NSNumber(value: metalness)
        return material
    }

    /// Un rebord sombre est de la fonte (mate) ; un rebord clair, de l'acier ou du cuivre poli.
    private var rimMaterial: SCNMaterial {
        let color = UIColor(Color(code: level.rim))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        _ = color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let white = 0.3 * red + 0.59 * green + 0.11 * blue
        return white < 0.25 ? Stage.surface(color, roughness: 0.62, metalness: 0.55) : Stage.surface(color, roughness: 0.26, metalness: 1)
    }

    /// Une pièce plate couchée dans la scène : un tracé (x, -y) extrudé vers le haut.
    private func slab(_ path: UIBezierPath, height: CGFloat, bottom: Float, material: SCNMaterial, chamfer: CGFloat = 0) -> SCNNode {
        let shape = SCNShape(path: path, extrusionDepth: height)
        if chamfer > 0 {
            shape.chamferRadius = chamfer
            shape.chamferMode = .front
        }
        shape.materials = [material]
        let node = SCNNode(geometry: shape)
        node.eulerAngles.x = -Float.pi / 2
        node.position.y = bottom + Float(height) / 2
        return node
    }

    /// Les points du contour de la poêle, dans son repère (y vers le bas de l'écran).
    private static func border(_ shape: PanShape, grow: Double) -> [(x: Double, y: Double)] {
        var points: [(x: Double, y: Double)] = []
        if shape.k == "c" {
            let r = (shape.r ?? 1) + grow
            for step in 0..<96 {
                let angle = Double(step) / 96 * 2 * Double.pi
                points.append((shape.x + cos(angle) * r, shape.y + sin(angle) * r))
            }
            return points
        }
        let w = (shape.w ?? 1) + grow, h = (shape.h ?? 1) + grow
        let c = min((shape.rad ?? 0) + grow, min(w, h))
        let corners: [(Double, Double, Double)] = [(w - c, -h + c, -0.5), (w - c, h - c, 0), (-w + c, h - c, 0.5), (-w + c, -h + c, 1)]
        for corner in corners {
            for step in 0...20 {
                let angle = (corner.2 + Double(step) / 20 * 0.5) * Double.pi
                points.append((shape.x + corner.0 + cos(angle) * c, shape.y + corner.1 + sin(angle) * c))
            }
        }
        return points
    }

    /// Une feuille à la forme exacte du fond, posée à plat. Sa texture couvre le carré de -1 à 1, comme la grille du jeu.
    private func sheet(_ material: SCNMaterial, y: Float, order: Int) -> SCNNode {
        let edge = Stage.border(level.shape, grow: 0.012)
        var vertices = [SCNVector3(Float(level.shape.x), 0, Float(level.shape.y))]
        var coordinates = [CGPoint(x: (level.shape.x + 1) / 2, y: (level.shape.y + 1) / 2)]
        for point in edge {
            vertices.append(SCNVector3(Float(point.x), 0, Float(point.y)))
            coordinates.append(CGPoint(x: (point.x + 1) / 2, y: (point.y + 1) / 2))
        }
        var indices: [Int32] = []
        for k in 0..<edge.count {
            indices.append(0)
            indices.append(Int32(1 + (k + 1) % edge.count))
            indices.append(Int32(1 + k))
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                             SCNGeometrySource(normals: Array(repeating: SCNVector3(0, 1, 0), count: vertices.count)),
                                             SCNGeometrySource(textureCoordinates: coordinates)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        material.isDoubleSided = true
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position.y = y
        node.renderingOrder = order
        node.castsShadow = false
        return node
    }

    private func buildPan(handle: Bool) {
        let shape = level.shape
        let rim = rimMaterial

        // Le dessous et la paroi
        let under = Stage.surface(UIColor(white: 0.07, alpha: 1), roughness: 0.7, metalness: 0.2)
        pan.addChildNode(slab(Stage.outline(shape, grow: Stage.rimWidth), height: 0.03, bottom: -0.015, material: under))
        let ring = Stage.outline(shape, grow: Stage.rimWidth)
        ring.append(Stage.outline(shape, grow: 0))
        ring.usesEvenOddFillRule = true
        ring.flatness = 0.003
        pan.addChildNode(slab(ring, height: Stage.wallHeight, bottom: 0.0, material: rim, chamfer: 0.022))

        // Le fond : une image fixe (revêtement, relief, rainures), puis le voile de beurre par-dessus
        let floor = SCNMaterial()
        floor.lightingModel = .physicallyBased
        floor.diffuse.contents = Stage.floorImage(level)
        floor.roughness.contents = NSNumber(value: level.ridges == true ? 0.72 : 0.46)
        floor.metalness.contents = NSNumber(value: 0)
        pan.addChildNode(sheet(floor, y: Stage.floorY, order: 2))

        // Le voile et l'indice sont des textures de la carte graphique : on y recopie les points du jeu, sans passer par une image.
        if filmTexture == nil { filmTexture = Stage.texture(side: Game.fine) }
        if hintTexture == nil { hintTexture = Stage.texture(side: Game.n) }
        Stage.fill(filmTexture, Array(repeating: 0, count: Game.fine * Game.fine * 4), side: Game.fine)
        Stage.fill(hintTexture, Array(repeating: 0, count: Game.n * Game.n * 4), side: Game.n)
        filmMaterial.lightingModel = .physicallyBased
        if let filmTexture { filmMaterial.diffuse.contents = filmTexture } else { filmMaterial.diffuse.contents = UIColor.clear }
        filmMaterial.diffuse.mipFilter = .none
        filmMaterial.roughness.contents = NSNumber(value: ingredient.gloss)
        filmMaterial.clearCoat.contents = NSNumber(value: 1)
        filmMaterial.clearCoatRoughness.contents = NSNumber(value: 0.12)
        filmMaterial.metalness.contents = NSNumber(value: 0)
        filmMaterial.writesToDepthBuffer = false
        pan.addChildNode(sheet(filmMaterial, y: Stage.floorY + 0.003, order: 3))

        hintMaterial.lightingModel = .constant
        if let hintTexture { hintMaterial.diffuse.contents = hintTexture } else { hintMaterial.diffuse.contents = UIColor.clear }
        hintMaterial.diffuse.mipFilter = .none
        hintMaterial.writesToDepthBuffer = false
        let hint = sheet(hintMaterial, y: Stage.floorY + 0.006, order: 4)
        hintNode.addChildNode(hint)
        hintNode.isHidden = true
        pan.addChildNode(hintNode)

        guard handle else { return }
        let edge = Float(shape.y + shape.halfHeight + Stage.rimWidth)
        let neck = SCNBox(width: 0.17, height: 0.05, length: 0.4, chamferRadius: 0.02)
        neck.materials = [rim]
        let neckNode = SCNNode(geometry: neck)
        neckNode.position = SCNVector3(Float(shape.x), Float(Stage.wallHeight) * 0.78, edge + 0.14)
        neckNode.eulerAngles.x = -0.1
        pan.addChildNode(neckNode)

        let grip = SCNCapsule(capRadius: 0.115, height: 1.5)
        grip.materials = [Stage.surface(UIColor(white: 0.045, alpha: 1), roughness: 0.48, metalness: 0)]
        let gripNode = SCNNode(geometry: grip)
        gripNode.eulerAngles.x = Float.pi / 2 - 0.1
        gripNode.scale = SCNVector3(1, 1, 0.62)
        gripNode.position = SCNVector3(Float(shape.x), Float(Stage.wallHeight) * 0.78 + 0.09, edge + 1.02)
        pan.addChildNode(gripNode)
    }

    /// Le fond de la poêle vu de dessus : le revêtement, un relief (creux ou bombé) et les rainures du gril.
    private static func floorImage(_ level: Level) -> UIImage {
        let side: CGFloat = 768
        let half = side / 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let shape = level.shape
            UIColor(Color(code: level.pan)).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))

            let c = CGPoint(x: half + CGFloat(shape.x) * half, y: half + CGFloat(shape.y) * half)
            let reach = CGFloat(max(shape.halfWidth, shape.halfHeight)) * half
            let bowl = level.bowl ?? 0
            let shade: [UIColor]
            if bowl > 0 {
                shade = [UIColor(white: 0, alpha: 0.55), UIColor(white: 0, alpha: 0.1), UIColor(white: 1, alpha: 0.1)]
            } else if bowl < 0 {
                shade = [UIColor(white: 1, alpha: 0.22), UIColor(white: 1, alpha: 0.02), UIColor(white: 0, alpha: 0.32)]
            } else {
                shade = [UIColor(white: 1, alpha: 0.05), UIColor(white: 1, alpha: 0), UIColor(white: 0, alpha: 0.2)]
            }
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shade.map { $0.cgColor } as CFArray, locations: [0, 0.65, 1]) {
                cg.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: reach, options: [.drawsAfterEndLocation])
            }

            // Les stries de tournage du métal, à peine visibles
            UIColor(white: 1, alpha: bowl != 0 ? 0.035 : 0.012).setStroke()
            var radius = reach * 0.12
            while radius < reach * 1.4 {
                let circle = UIBezierPath(ovalIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
                circle.lineWidth = 1
                circle.stroke()
                radius += reach * (bowl != 0 ? 0.11 : 0.06)
            }

            if level.ridges == true {
                var row = -0.9375
                while row < 0.95 {
                    let y = half + CGFloat(row) * half
                    UIColor(white: 0, alpha: 0.55).setFill()
                    cg.fill(CGRect(x: 0, y: y - half * 0.017, width: side, height: half * 0.034))
                    UIColor(white: 1, alpha: 0.1).setFill()
                    cg.fill(CGRect(x: 0, y: y - half * 0.03, width: side, height: half * 0.01))
                    row += 0.125
                }
            }
        }
    }

    // MARK: Obstacles

    private func buildObstacles() {
        for bump in level.obstacles {
            let node = SCNNode()
            let r = CGFloat(bump.r)
            switch bump.look ?? "metal" {
            case "tomato":
                let fruit = SCNSphere(radius: r)
                fruit.segmentCount = 48
                fruit.materials = [Stage.surface(UIColor(red: 0.86, green: 0.1, blue: 0.07, alpha: 1), roughness: 0.16, metalness: 0)]
                let fruitNode = SCNNode(geometry: fruit)
                fruitNode.name = "roll"
                let stem = SCNCone(topRadius: r * 0.05, bottomRadius: r * 0.3, height: r * 0.16)
                stem.materials = [Stage.surface(UIColor(red: 0.16, green: 0.42, blue: 0.14, alpha: 1), roughness: 0.6, metalness: 0)]
                let stemNode = SCNNode(geometry: stem)
                stemNode.position.y = Float(r) * 1.0
                fruitNode.addChildNode(stemNode)
                fruitNode.position.y = Float(r)
                node.addChildNode(fruitNode)
            case "garlic":
                let clove = SCNSphere(radius: r)
                clove.segmentCount = 40
                clove.materials = [Stage.surface(UIColor(red: 0.86, green: 0.8, blue: 0.68, alpha: 1), roughness: 0.55, metalness: 0)]
                let cloveNode = SCNNode(geometry: clove)
                cloveNode.scale = SCNVector3(0.92, 0.8, 1.08)
                cloveNode.position.y = Float(r) * 0.8
                node.addChildNode(cloveNode)
            case "lemon":
                let slice = SCNCylinder(radius: r, height: 0.07)
                slice.radialSegmentCount = 48
                let rind = Stage.surface(UIColor(red: 0.95, green: 0.78, blue: 0.1, alpha: 1), roughness: 0.5, metalness: 0)
                let face = SCNMaterial()
                face.lightingModel = .physicallyBased
                face.diffuse.contents = Stage.lemonImage
                face.roughness.contents = NSNumber(value: 0.22)
                face.metalness.contents = NSNumber(value: 0)
                slice.materials = [rind, face, rind]
                let sliceNode = SCNNode(geometry: slice)
                sliceNode.position.y = 0.035
                node.addChildNode(sliceNode)
            default:
                // La cheminée d'un moule : le même métal que le rebord, avec son trou.
                let height = Stage.wallHeight * 1.25
                let chimney = SCNCone(topRadius: r * 0.66, bottomRadius: r, height: height)
                chimney.radialSegmentCount = 64
                chimney.materials = [rimMaterial]
                let chimneyNode = SCNNode(geometry: chimney)
                chimneyNode.position.y = Float(height) / 2
                let hole = SCNCylinder(radius: r * 0.5, height: 0.004)
                hole.materials = [Stage.surface(UIColor(white: 0.01, alpha: 1), roughness: 0.9, metalness: 0)]
                let holeNode = SCNNode(geometry: hole)
                holeNode.position.y = Float(height) + 0.002
                node.addChildNode(chimneyNode)
                node.addChildNode(holeNode)
            }
            node.position = SCNVector3(Float(bump.x), Stage.floorY, Float(bump.y))
            pan.addChildNode(node)
            if bump.moves { movers.append((bump, node)) }
        }
    }

    private static let lemonImage: UIImage = {
        let side: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let c = CGPoint(x: side / 2, y: side / 2)
            UIColor(red: 0.95, green: 0.78, blue: 0.1, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))
            UIColor(red: 1, green: 0.97, blue: 0.82, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: c.x - 112, y: c.y - 112, width: 224, height: 224)).fill()
            UIColor(red: 0.99, green: 0.87, blue: 0.3, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: c.x - 100, y: c.y - 100, width: 200, height: 200)).fill()
            UIColor(red: 1, green: 0.97, blue: 0.82, alpha: 1).setStroke()
            for slice in 0..<8 {
                let angle = CGFloat(slice) * CGFloat.pi / 4
                let cut = UIBezierPath()
                cut.move(to: c)
                cut.addLine(to: CGPoint(x: c.x + cos(angle) * 100, y: c.y + sin(angle) * 100))
                cut.lineWidth = 8
                cut.stroke()
            }
            UIBezierPath(ovalIn: CGRect(x: c.x - 12, y: c.y - 12, width: 24, height: 24)).fill()
        }
    }()

    // MARK: Beurre

    private func buildButter() {
        // Le morceau : un pavé (beurre, chocolat) ou une goutte bombée (miel, huile), de largeur 1 avant mise à l'échelle.
        let color = UIColor(Color(code: ingredient.piece))
        let body = SCNNode()
        if ingredient.shape == "drop" {
            let drop = SCNSphere(radius: 0.5)
            drop.segmentCount = 48
            let material = Stage.surface(color, roughness: 0.08, metalness: 0)
            material.clearCoat.contents = NSNumber(value: 1)
            material.clearCoatRoughness.contents = NSNumber(value: 0.04)
            drop.materials = [material]
            body.geometry = drop
            body.scale = SCNVector3(1, 0.5, 1)
            body.position.y = 0.2
        } else {
            let pat = SCNBox(width: 1, height: 0.42, length: 1, chamferRadius: 0.1)
            pat.chamferSegmentCount = 6
            let material = Stage.surface(color, roughness: 0.34, metalness: 0)
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            _ = color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            material.emission.contents = UIColor(red: red * 0.1, green: green * 0.1, blue: blue * 0.1, alpha: 1)
            pat.materials = [material]
            body.geometry = pat
            body.position.y = 0.21
        }
        butter.addChildNode(body)
        butter.position = SCNVector3(Float(level.start.first ?? 0), Stage.floorY, Float(level.start.count > 1 ? level.start[1] : 0))
        pan.addChildNode(butter)

        let shade = SCNPlane(width: 1, height: 1)
        shade.materials = [Stage.blob]
        butterShade.geometry = shade
        butterShade.eulerAngles.x = -Float.pi / 2
        butterShade.renderingOrder = 5
        butterShade.castsShadow = false
        pan.addChildNode(butterShade)
    }

    // MARK: Crêpe

    private func buildCrepe() {
        butter.isHidden = true
        butterShade.isHidden = true
        // Une galette fine : un côté bien doré, l'autre plus pâle, pour voir qu'elle s'est retournée.
        let disc = SCNCylinder(radius: CGFloat(CrepeGame.radius), height: 0.035)
        disc.radialSegmentCount = 72
        let edge = Stage.surface(UIColor(red: 0.72, green: 0.46, blue: 0.16, alpha: 1), roughness: 0.6, metalness: 0)
        let top = SCNMaterial()
        top.lightingModel = .physicallyBased
        top.diffuse.contents = Stage.crepeImage(golden: true)
        top.roughness.contents = NSNumber(value: 0.55)
        top.metalness.contents = NSNumber(value: 0)
        let bottom = SCNMaterial()
        bottom.lightingModel = .physicallyBased
        bottom.diffuse.contents = Stage.crepeImage(golden: false)
        bottom.roughness.contents = NSNumber(value: 0.6)
        bottom.metalness.contents = NSNumber(value: 0)
        disc.materials = [edge, top, bottom]
        crepeTurn.geometry = disc
        crepe.addChildNode(crepeTurn)
        crepe.position = SCNVector3(0, Stage.floorY + 0.02, 0)
        pan.addChildNode(crepe)

        let shade = SCNPlane(width: 1, height: 1)
        shade.materials = [Stage.blob]
        crepeShade.geometry = shade
        crepeShade.eulerAngles.x = -Float.pi / 2
        crepeShade.renderingOrder = 5
        crepeShade.castsShadow = false
        pan.addChildNode(crepeShade)
    }

    /// Le dessus d'une crêpe : une pâte dorée, des taches de cuisson plus brunes, un bord croustillant.
    private static func crepeImage(golden: Bool) -> UIImage {
        let side: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let cg = context.cgContext
            let base = golden ? UIColor(red: 0.93, green: 0.72, blue: 0.36, alpha: 1) : UIColor(red: 0.97, green: 0.86, blue: 0.6, alpha: 1)
            base.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))
            var seed: UInt64 = golden ? 0x1234_5678_9ABC_DEF1 : 0x0FED_CBA9_8765_4321
            func next() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 40) / CGFloat(1 << 24)
            }
            // Les taches de cuisson : beaucoup de petites, quelques grandes
            for spot in 0..<(golden ? 150 : 60) {
                let big = spot % 14 == 0
                let r: CGFloat = (big ? 22 : 6) + next() * (big ? 22 : 14)
                let c = CGPoint(x: next() * side, y: next() * side)
                let dark = golden ? UIColor(red: 0.55, green: 0.3, blue: 0.08, alpha: 0.12 + next() * 0.22) : UIColor(red: 0.8, green: 0.58, blue: 0.24, alpha: 0.16 + next() * 0.2)
                dark.setFill()
                cg.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r * (0.7 + next() * 0.5), width: r * 2, height: r * 2 * (0.7 + next() * 0.5)))
            }
            // Le bord, plus cuit
            let middle = CGPoint(x: side / 2, y: side / 2)
            let rim = [UIColor(red: 0.5, green: 0.27, blue: 0.06, alpha: 0).cgColor, UIColor(red: 0.5, green: 0.27, blue: 0.06, alpha: golden ? 0.55 : 0.3).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: rim, locations: [0, 1]) {
                cg.drawRadialGradient(gradient, startCenter: middle, startRadius: side * 0.4, endCenter: middle, endRadius: side * 0.5, options: [.drawsAfterEndLocation])
            }
        }
    }

    /// Recopie l'état du bonus dans la scène.
    func sync(_ crepes: CrepeGame) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0

        let leanX = Float(crepes.tiltY) * Stage.maxTilt
        let leanZ = -Float(crepes.tiltX) * Stage.maxTilt
        pan.eulerAngles = SCNVector3(leanX, 0, leanZ)
        pan.position.y = 0.02 + 1.12 * (abs(sin(leanX)) + abs(sin(leanZ)))

        let x = Float(crepes.x), z = Float(crepes.y), up = Float(crepes.height)
        crepe.position = SCNVector3(x, Stage.floorY + 0.02 + up, z)
        // Elle se retourne autour d'un axe couché, avec un léger dévers qui la rend vivante.
        crepeTurn.eulerAngles = SCNVector3(Float(crepes.turn), Float(crepes.spin), Float(sin(crepes.turn) * 0.12))
        // À l'atterrissage, elle s'écrase un instant.
        let squash = Float(1 + 0.08 * crepes.squash)
        crepe.scale = SCNVector3(squash, 1, squash)
        crepe.opacity = CGFloat(crepes.phase == .missed ? max(0, 1 - crepes.sinceMiss * 1.4) : 1)

        // Son ombre sur la poêle : plus elle est haute, plus l'ombre est large et pâle.
        let wide = Float(CrepeGame.radius * 2.3) * (1 + up * 0.25)
        crepeShade.scale = SCNVector3(wide, wide, 1)
        crepeShade.position = SCNVector3(x + 0.03 + up * 0.08, Stage.floorY + 0.006, z + 0.04 + up * 0.1)
        crepeShade.opacity = CGFloat(max(0.15, 0.85 - Double(up) * 0.45)) * crepe.opacity

        let beat = crepes.clock * 13
        flames.opacity = CGFloat(0.82 + 0.18 * sin(beat) * sin(beat * 0.37 + 1))
        flames.eulerAngles.y = Int(crepes.clock * 14) % 2 == 0 ? 0 : 0.0785
        let puff = Float(1 + 0.025 * sin(crepes.clock * 21))
        flames.scale = SCNVector3(puff, 1, puff)

        SCNTransaction.commit()
    }

    // MARK: Cadrage

    private var framedSize = CGSize.zero
    private var framedPanel: CGFloat = -1

    /// Cadre la poêle selon l'écran. Écran haut (iPhone, iPad debout) : la poêle prend la largeur, sans dépasser
    /// la moitié de la hauteur. Écran large (iPad couché, iPhone Duo déplié) : elle prend la hauteur et se range
    /// à gauche ; `panel` est la part de la largeur laissée à droite pour le chrono et les boutons.
    func frame(size: CGSize, panel: CGFloat) {
        guard size.width > 1, size.height > 1, size != framedSize || panel != framedPanel, let camera = cameraNode.camera else { return }
        framedSize = size
        framedPanel = panel
        let aspect = Double(size.width / size.height)
        // La poêle avec son rebord tient dans un carré de ce côté.
        let pan = 2.17
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        if panel > 0 {
            let room = aspect * Double(1 - panel)
            let visibleHeight = max(pan / 0.8, pan / (0.9 * room))
            let eye = SCNVector3(0, 4.3, 1.5), target = SCNVector3(0, 0, 0.12)
            let distance = Double(hypot(eye.y - target.y, eye.z - target.z))
            let shift = Float(visibleHeight * aspect * Double(panel) / 2)
            camera.projectionDirection = .vertical
            camera.fieldOfView = CGFloat(2 * atan(visibleHeight / 2 / distance) * 180 / Double.pi)
            cameraNode.position = SCNVector3(eye.x + shift, eye.y, eye.z)
            cameraNode.look(at: SCNVector3(target.x + shift, target.y, target.z), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        } else {
            let share = min(0.88, 0.5 / aspect)
            let visibleWidth = pan / share
            let eye = SCNVector3(0, 4.15, 2.0), target = SCNVector3(0, 0, 0.42)
            let distance = Double(hypot(eye.y - target.y, eye.z - target.z))
            camera.projectionDirection = .horizontal
            camera.fieldOfView = CGFloat(2 * atan(visibleWidth / 2 / distance) * 180 / Double.pi)
            cameraNode.position = eye
            cameraNode.look(at: target, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        }
        SCNTransaction.commit()
    }

    // MARK: Textures

    private static func texture(side: Int) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        return device?.makeTexture(descriptor: descriptor)
    }

    private static func fill(_ texture: MTLTexture?, _ pixels: [UInt8], side: Int) {
        guard let texture, pixels.count >= side * side * 4 else { return }
        pixels.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: base, bytesPerRow: side * 4)
        }
    }

    // MARK: Mise à jour à chaque image

    /// Appelé par SceneKit juste avant de dessiner chaque image : la partie avance, puis la scène la recopie.
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if let crepeGame {
            crepeGame.advance(at: time, tilt: Session.tilt(), lift: Session.sensor.lift)
            sync(crepeGame)
            return
        }
        guard let game else { return }
        // Poêle suivante du contre-la-montre : la scène se reconstruit ici, dans la boucle d'affichage elle-même.
        if game.level.id != level.id || game.ingredient.id != ingredient.id { load(game.level, game.ingredient) }
        game.advance(at: time, tilt: Session.tilt())
        sync(game)
    }

    /// Recopie l'état de la partie dans la scène.
    func sync(_ game: Game) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0

        let leanX = Float(game.tiltY) * Stage.maxTilt
        let leanZ = -Float(game.tiltX) * Stage.maxTilt
        pan.eulerAngles = SCNVector3(leanX, 0, leanZ)
        // On soulève la poêle en l'inclinant, pour que son bord ne traverse pas la plaque.
        pan.position.y = 0.02 + 1.12 * (abs(sin(leanX)) + abs(sin(leanZ)))

        let size = Float(game.radius * Game.body * 1.45)
        let x = Float(game.shownX), y = Float(game.shownY)
        butter.scale = SCNVector3(size, size, size)
        butter.position = SCNVector3(x, Stage.floorY, y)
        butter.eulerAngles.y = -Float(game.spin)
        butter.isHidden = game.finished
        butterShade.scale = SCNVector3(size * 1.9, size * 1.9, 1)
        butterShade.position = SCNVector3(x + size * 0.14, Stage.floorY + 0.009, y + size * 0.16)
        butterShade.isHidden = game.finished

        for mover in movers {
            let place = mover.bump.place(at: game.time)
            mover.node.position = SCNVector3(Float(place.x), Stage.floorY, Float(place.y))
            // La tomate roule : elle tourne autour de l'axe qui pointe vers le centre.
            if let roll = mover.node.childNode(withName: "roll", recursively: false) {
                let heading = Float(atan2(place.vy, place.vx))
                let turned = Float(game.time * (mover.bump.orbit ?? 0) * hypot(mover.bump.x, mover.bump.y) / mover.bump.r)
                roll.simdOrientation = simd_quatf(angle: -heading, axis: SIMD3<Float>(0, 1, 0)) * simd_quatf(angle: -turned, axis: SIMD3<Float>(0, 0, 1))
            }
        }

        let identity = ObjectIdentifier(game)
        if shownGame != identity {
            shownGame = identity
            shownFilm = -1
            shownDry = -1
        }
        if shownFilm != game.filmStamp {
            shownFilm = game.filmStamp
            game.readFilm { pixels in Stage.fill(filmTexture, pixels, side: Game.fine) }
        }
        if game.showsDry {
            if shownDry != game.dryStamp {
                shownDry = game.dryStamp
                Stage.fill(hintTexture, game.dryPixels(), side: Game.n)
            }
            hintNode.isHidden = false
            hintNode.opacity = CGFloat(0.35 + 0.4 * (0.5 + 0.5 * sin(game.clock * 7)))
        } else {
            hintNode.isHidden = true
        }

        // Les flammes palpitent : elles sautent d'une demi-langue, respirent, et changent un peu d'éclat.
        let beat = game.clock * 13
        flames.opacity = CGFloat(0.82 + 0.18 * sin(beat) * sin(beat * 0.37 + 1))
        flames.eulerAngles.y = Int(game.clock * 14) % 2 == 0 ? 0 : 0.0785
        let puff = Float(1 + 0.025 * sin(game.clock * 21))
        flames.scale = SCNVector3(puff, 1, puff)

        // Fin de niveau : la poêle bien nappée s'illumine un instant.
        var gleam = Stage.roomLight
        if let end = game.finishedAt {
            let since = Date().timeIntervalSince(end)
            if since >= 0, since < 1.2 { gleam += 1.1 * sin(since / 1.2 * Double.pi) }
        }
        scene.lightingEnvironment.intensity = CGFloat(gleam)

        SCNTransaction.commit()
    }

    /// Montre la poêle entièrement nappée (vignettes du menu).
    func showCoated() {
        Stage.fill(filmTexture, Game.fullFilm(of: ingredient), side: Game.fine)
        butter.isHidden = true
        butterShade.isHidden = true
    }

    /// L'appareil graphique partagé (les vignettes sont dessinées avec le même, pour lire les mêmes textures).
    static var graphics: MTLDevice? { device }
}

// MARK: - La vue du jeu

/// La vue 3D. Elle garde la même scène pendant toute sa vie : d'une poêle à l'autre, c'est la scène qui se reconstruit
/// sur place (remplacer la vue ou la scène la laissait parfois vide). Elle recadre la poêle quand sa taille change
/// (rotation de l'iPad, iPhone Duo qu'on plie), ce que SwiftUI ne signale pas de lui-même.
final class PanView: SCNView {
    private(set) var stage: Stage?
    /// Part de la largeur réservée au panneau de droite (0 sur un écran haut).
    var panel: CGFloat = 0 {
        didSet { if panel != oldValue { reframe() } }
    }

    private var started = false

    override func layoutSubviews() {
        super.layoutSubviews()
        reframe()
        // L'affichage ne démarre qu'une fois la vue en place, avec une vraie taille : lancé trop tôt, sur une vue encore
        // vide, il pouvait ne jamais produire d'image (la poêle restait absente).
        if !started, window != nil, bounds.width > 1, bounds.height > 1 {
            started = true
            isPlaying = true
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    private func reframe() {
        stage?.frame(size: bounds.size, panel: panel)
    }

    /// Les réglages communs au jeu et au bonus, autour de la scène à montrer.
    static func make(showing stage: Stage) -> PanView {
        let view = PanView(frame: .zero)
        view.backgroundColor = UIColor(red: 0.03, green: 0.03, blue: 0.035, alpha: 1)
        // Deux points par point d'écran suffisent (au lieu de trois sur les grands iPhone) : plus de deux fois moins
        // de pixels à dessiner, pour une image à peine différente.
        view.contentScaleFactor = min(UIScreen.main.scale, 2)
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        view.stage = stage
        view.scene = stage.scene
        view.pointOfView = stage.cameraNode
        view.delegate = stage
        return view
    }
}

/// La scène 3D dans SwiftUI. C'est SceneKit qui donne le rythme : l'interface ne fait que lui confier la partie à montrer.
struct PanScene: UIViewRepresentable {
    let game: Game
    /// Part de la largeur réservée au panneau de droite (0 sur un écran haut).
    var panel: CGFloat = 0

    func makeUIView(context: Context) -> PanView {
        let stage = Stage(level: game.level, ingredient: game.ingredient)
        stage.game = game
        stage.sync(game)
        let view = PanView.make(showing: stage)
        view.panel = panel
        return view
    }

    func updateUIView(_ view: PanView, context: Context) {
        view.panel = panel
        // Si la poêle a changé, la scène s'en aperçoit à l'image suivante et se reconstruit.
        view.stage?.game = game
    }
}

// MARK: - Les vignettes du menu

/// Une petite photo de chaque poêle, prise une fois puis gardée en mémoire.
enum Thumbnails {
    private static var cache: [String: UIImage] = [:]
    private static let renderer = SCNRenderer(device: Stage.graphics, options: nil)

    static func image(_ level: Level, _ ingredient: Ingredient, coated: Bool) -> UIImage {
        let key = level.id + (coated ? "+" : "-") + ingredient.id
        if let ready = cache[key] { return ready }
        let stage = Stage(level: level, ingredient: ingredient, thumbnail: true)
        if coated { stage.showCoated() }
        renderer.scene = stage.scene
        renderer.pointOfView = stage.cameraNode
        let picture = renderer.snapshot(atTime: 0, with: CGSize(width: 264, height: 264), antialiasingMode: .multisampling2X)
        renderer.scene = nil
        cache[key] = picture
        return picture
    }
}

/// La vignette d'une poêle : elle se dessine juste après l'apparition, pour ne pas bloquer le menu.
struct Thumbnail: View {
    let level: Level
    let ingredient: Ingredient
    let coated: Bool
    @State private var picture: UIImage?

    var body: some View {
        ZStack {
            Color(hex: 0x0B0B0D)
            if let picture {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: level.id + (coated ? "+" : "-") + ingredient.id) {
            await Task.yield()
            let made = Thumbnails.image(level, ingredient, coated: coated)
            withAnimation(.easeOut(duration: 0.2)) { picture = made }
        }
    }
}

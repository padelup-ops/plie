import MetalKit
import SceneKit
import UIKit
import simd

// MARK: - La pièce

/// La pièce derrière la vitre : un sol, un fond, un plafond et deux murs dont l'ouverture tombe exactement sur les
/// bords de l'écran. Son origine est au niveau du sol, au milieu du bas de l'ouverture ; z négatif s'enfonce dans la
/// pièce, z positif vient vers le spectateur (sur l'iPhone Duo plié, c'est la moitié posée à plat).
final class Room {
    struct Key: Equatable {
        var layout: Layout
        var depth: Float
        var frame: Float
        /// De combien l'objet est avancé vers le spectateur, en mètres (négatif : reculé).
        var advance: Float = 0
        /// Le rayon du socle, en hauteurs d'objet : assez large pour l'objet exposé et pour son reflet.
        var spread: Float = Exhibit.footprint
        /// Écran plié : le décor est un semis de points posé sur les deux moitiés (et non une pièce en retrait).
        var dots = false
        /// Dans le coin à points : le grossissement de l'objet choisi par le spectateur.
        var zoom: Float = 1
    }

    let node = SCNNode()
    /// Là où l'objet est posé. Sa taille (échelle) est celle de l'objet, en mètres.
    let stand = SCNNode()
    /// Le même endroit, dans le monde à l'envers qui sert de reflet sous le sol.
    let mirrorStand = SCNNode()
    /// La taille de l'objet et le point autour duquel on le regarde, dans le repère de la pièce.
    private(set) var size: Float = 0.05
    private(set) var pivot = SIMD3<Float>(0, 0, 0)

    private let shell = SCNNode()
    private let mirror = SCNNode()
    private let key = SCNNode()
    private let rim = SCNNode()
    private let neon = Mat.glow(UIColor(hex: 0x7AD7FF), power: 1.5)
    private var motes: [(node: SCNNode, home: SIMD3<Float>, phase: Float)] = []

    private let floorSkin: SCNMaterial = {
        let m = Mat.solid(0xFFFFFF, rough: 0.6)
        m.diffuse.contents = Tex.tile
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        // Un peu transparent : on devine dessous le reflet de l'objet, comme sur une laque noire.
        m.transparency = 0.8
        return m
    }()
    private let wallSkin = Mat.solid(0x10131A, rough: 0.7)
    private let plinthSide = Mat.solid(0x15181E, rough: 0.32, metal: 0.9)
    private let plinthTop: SCNMaterial = {
        let m = Mat.solid(0x12151B, rough: 0.18)
        m.transparency = 0.78
        return m
    }()
    private let backSkin = Mat.solid(0x0B0D12, rough: 0.85)

    // Le coin à points. Les points sont dessinés dans le plan même des deux moitiés de l'écran : ils ne bougent
    // pas quand la tête bouge, et donnent à l'œil la surface réelle de l'appareil. L'objet se détache devant eux.
    /// La moitié relevée : du noir pur et des points. Elle est dessinée en premier et ne cache rien : ce qui
    /// passerait derrière elle (le bout d'une queue) reste visible au lieu d'être coupé net.
    private let dotWall: SCNMaterial = {
        let m = Mat.black
        Room.sow(m)
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        return m
    }()
    /// La moitié à plat : une surface mate qui reçoit l'ombre de l'objet et un peu de sa lumière. Elle est à demi
    /// transparente sur le fond noir : elle reste sombre, presque autant que la moitié relevée.
    private let dotFloor: SCNMaterial = {
        let m = Mat.solid(0x0C0D10, rough: 0.85)
        m.transparency = 0.34
        return m
    }()
    /// Les points de la moitié à plat, ajoutés par-dessus : ni l'ombre ni la lumière de l'objet ne les changent,
    /// ils ont le même éclat que ceux de la moitié relevée.
    private let dotSheet: SCNMaterial = {
        let m = Mat.black
        Room.sow(m)
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        return m
    }()
    /// Le demi-cercle gradué : une bande gris clair à demi transparente, que l'objet cache là où il passe devant.
    private let dialSkin: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = Tex.dial
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .clamp
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.transparency = 0.62
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }()

    /// Le semis de points d'une matière : un point par carreau, répété.
    private static func sow(_ m: SCNMaterial) {
        m.emission.contents = Tex.dot
        m.emission.wrapS = .repeat
        m.emission.wrapT = .repeat
        m.emission.mipFilter = .linear
        m.emission.maxAnisotropy = 8
        m.emission.intensity = 0.9
    }

    init() {
        node.addChildNode(shell)
        node.addChildNode(stand)
        mirror.scale = SCNVector3(1, -1, 1)
        node.addChildNode(mirror)
        mirror.addChildNode(mirrorStand)

        // La lampe principale : un projecteur au-dessus de l'objet. Sa flaque de lumière s'éteint avant les bords
        // de l'écran, et c'est elle qui porte les ombres.
        let spot = SCNLight()
        spot.type = .spot
        spot.color = UIColor(hex: 0xFFF4E6)
        spot.castsShadow = true
        spot.shadowMapSize = CGSize(width: 2048, height: 2048)
        spot.shadowSampleCount = 16
        spot.shadowRadius = 5
        spot.shadowColor = UIColor(white: 0, alpha: 0.8)
        key.light = spot
        node.addChildNode(key)

        // Un contre-jour froid, pour détacher l'objet du fond.
        let back = SCNLight()
        back.type = .directional
        back.intensity = 220
        back.color = UIColor(hex: 0x8FB4FF)
        rim.light = back
        rim.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 0, -1), to: simd_normalize(SIMD3<Float>(0.5, -0.35, 1)))
        node.addChildNode(rim)

        let soft = SCNLight()
        soft.type = .ambient
        soft.intensity = 70
        soft.color = UIColor(hex: 0x9FB0C8)
        let softNode = SCNNode()
        softNode.light = soft
        node.addChildNode(softNode)

        // Des poussières en suspension, à toutes les profondeurs : en bougeant la tête on les voit glisser les unes
        // devant les autres.
        let speck = Mat.glow(UIColor(hex: 0xBFD4F0), power: 0.7)
        var dice = Dice(seed: 3)
        for _ in 0..<44 {
            let ball = SCNSphere(radius: CGFloat(0.0002 + dice.unit() * 0.00025))
            ball.segmentCount = 8
            let n = part(ball, speck, in: node)
            n.castsShadow = false
            motes.append((n, SIMD3<Float>(dice.unit(), dice.unit(), dice.unit()), dice.unit() * 6.28))
        }
    }

    func tint(_ color: UIColor) {
        neon.emission.contents = color
    }

    /// Vrai quand la pièce construite est le coin à points.
    private(set) var dotted = false
    /// La catégorie d'éclairage de la moitié à plat du coin à points : les lampes que l'objet porte ne
    /// l'éclairent pas (elle reste sombre, comme la moitié relevée) ; le projecteur, lui, y porte l'ombre.
    static let groundCategory = 1 << 5
    /// Le demi-cercle du coin à points, quand il existe.
    private var dial: SCNNode?

    func build(_ k: Key) {
        shell.childNodes.forEach { $0.removeFromParentNode() }
        dial = nil
        dotted = k.layout.corner && k.dots
        // Dans le coin à points, pas de reflet (le sol est une surface mate) ni de poussières (elles se
        // confondraient avec les points).
        mirror.isHidden = dotted
        for mote in motes { mote.node.isHidden = dotted }
        if dotted {
            buildDotted(k)
            return
        }
        let corner = k.layout.corner
        let f = max(0, min(k.frame, k.layout.width * 0.2))
        let W = k.layout.width, half = W / 2 - f
        // Dans le coin, on regarde de haut : un fond trop lointain ne se verrait jamais.
        let D = corner ? k.depth * 0.4 : k.depth
        let F = corner ? k.layout.floorDepth - f : 0
        let top = k.layout.wallHeight - (corner ? f : 2 * f)
        let s = sin(k.layout.lift), c = cos(k.layout.lift)
        let ceiling = top * s, zTop = -top * c
        node.simdPosition = SIMD3<Float>(0, corner ? 0 : f, 0)

        func add(_ geometry: SCNGeometry, _ material: SCNMaterial) {
            let n = part(geometry, material, in: shell)
            n.castsShadow = false
        }
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
        /// Un point de l'écran relevé : `u` vers la droite, `v` le long de l'écran depuis la pliure.
        func onWall(_ u: Float, _ v: Float) -> SIMD3<Float> { SIMD3<Float>(u, v * s, -v * c) }

        // La pièce.
        add(Shape.quad(p(-half, 0, F), p(half, 0, F), p(half, 0, -D), p(-half, 0, -D)), floorSkin)
        add(Shape.quad(p(-half, 0, -D), p(half, 0, -D), p(half, ceiling, -D), p(-half, ceiling, -D)), backSkin)
        add(Shape.quad(p(-half, ceiling, -D), p(half, ceiling, -D), p(half, ceiling, zTop), p(-half, ceiling, zTop)), wallSkin)
        add(Shape.quad(p(-half, 0, 0), p(-half, 0, -D), p(-half, ceiling, -D), p(-half, ceiling, zTop)), wallSkin)
        add(Shape.quad(p(half, 0, -D), p(half, 0, 0), p(half, ceiling, zTop), p(half, ceiling, -D)), wallSkin)

        // Le cadre noir, dans le plan même de l'écran : ce qui sort de l'écran passe devant lui, comme devant le
        // bord du téléphone. Sans lui, un objet coupé net par le bord de l'écran trahit l'illusion.
        if f > 0.0002 {
            let black = Mat.black
            let low: Float = corner ? 0 : -f, high = top + f
            add(Shape.quad(onWall(-W / 2, low), onWall(-half, low), onWall(-half, high), onWall(-W / 2, high)), black)
            add(Shape.quad(onWall(half, low), onWall(W / 2, low), onWall(W / 2, high), onWall(half, high)), black)
            add(Shape.quad(onWall(-half, top), onWall(half, top), onWall(half, high), onWall(-half, high)), black)
            if corner {
                let edge = k.layout.floorDepth
                add(Shape.quad(p(-W / 2, 0, edge), p(-half, 0, edge), p(-half, 0, 0), p(-W / 2, 0, 0)), black)
                add(Shape.quad(p(half, 0, edge), p(W / 2, 0, edge), p(W / 2, 0, 0), p(half, 0, 0)), black)
                add(Shape.quad(p(-half, 0, edge), p(half, 0, edge), p(half, 0, F), p(-half, 0, F)), black)
            } else {
                add(Shape.quad(onWall(-half, low), onWall(half, low), onWall(half, 0), onWall(-half, 0)), black)
            }
        }

        // L'objet : dans le coin, il tient debout sur la moitié à plat, devant la moitié relevée. Derrière une vitre
        // seule, il est juste derrière elle et la dépasse un peu, au milieu, loin des bords ; un socle le monte à
        // hauteur du regard, comme dans une vitrine.
        var plinth: Float = 0
        // Sa taille : celle que la fenêtre choisit, ou celle qui est imposée pour qu'il garde la même taille réelle
        // d'un écran à l'autre (appareil pliable).
        size = k.layout.resolvedObjectSize(frame: k.frame)
        if corner {
            // Avancé ou reculé, il reste sur la moitié posée à plat.
            let room = max(0, k.layout.floorDepth * 0.5 - size * 0.45)
            stand.simdPosition = p(0, 0, k.layout.floorDepth * 0.5 + max(-room, min(room, k.advance)))
        } else {
            plinth = max(0, top * 0.42 - size * 0.5)
            if plinth < 0.004 { plinth = 0 }
            // Avancé, il sort de l'écran ; reculé, il s'enfonce dans la pièce sans toucher le fond.
            let back = max(0, D - size * 0.9)
            stand.simdPosition = p(0, plinth, -size * 0.25 + max(-back, min(0.06, k.advance)))
        }
        stand.scale = SCNVector3(size, size, size)
        // Le reflet : le même objet, tête en bas, sous la surface qui le porte.
        mirror.simdPosition = p(0, plinth, 0)
        mirrorStand.simdPosition = p(stand.simdPosition.x, 0, stand.simdPosition.z)
        mirrorStand.scale = stand.scale
        pivot = stand.simdPosition + p(0, size * 0.45, 0)
        if plinth > 0 {
            // Un objet plus large que les autres a un socle plus large, qui s'arrête avant les murs.
            let usual = size * Exhibit.footprint
            let around = k.spread > Exhibit.footprint ? max(usual, min(size * k.spread, half * 0.94)) : usual
            // Le socle descend sous le sol d'une hauteur d'objet : devant l'écran, là où il n'y a plus de sol, il
            // cache encore le reflet d'un objet plus haut que lui (la tête d'un animal dressé).
            let sunk = size
            let column = SCNCylinder(radius: CGFloat(around), height: CGFloat(plinth + sunk))
            column.radialSegmentCount = 64
            column.materials = [plinthSide, plinthTop, plinthSide]
            let n = SCNNode(geometry: column)
            n.simdPosition = p(0, (plinth - sunk) / 2, stand.simdPosition.z)
            n.castsShadow = false
            shell.addChildNode(n)
            let edge = SCNTorus(ringRadius: CGFloat(around), pipeRadius: 0.0007)
            edge.ringSegmentCount = 96
            part(edge, neon, at: p(0, plinth, stand.simdPosition.z), in: shell).castsShadow = false
        }

        // Des néons à plusieurs profondeurs sur les murs, un anneau au fond et un panneau au plafond : autant de
        // repères qui glissent les uns par rapport aux autres quand on bouge la tête.
        for depth in [0.22, 0.48, 0.74, 0.96] as [Float] {
            for side in [-1, 1] as [Float] {
                let bar = SCNBox(width: 0.0012, height: CGFloat(ceiling * 0.82), length: 0.0022, chamferRadius: 0)
                let n = part(bar, neon, at: p(side * (half - 0.0008), ceiling * 0.5, -D * depth), in: shell)
                n.castsShadow = false
            }
        }
        let hoop = SCNTorus(ringRadius: CGFloat(corner ? min(half * 0.8, ceiling * 0.3) : min(half * 0.9, size * 0.85)), pipeRadius: 0.0011)
        hoop.ringSegmentCount = 96
        let hoopNode = part(hoop, neon, at: p(0, corner ? ceiling * 0.36 : plinth + size * 0.5, -D + 0.003), in: shell)
        hoopNode.eulerAngles.x = Float.pi / 2
        hoopNode.castsShadow = false
        let line = SCNBox(width: CGFloat(half * 2), height: 0.0008, length: 0.0008, chamferRadius: 0)
        part(line, neon, at: p(0, 0.0006, -D + 0.001), in: shell).castsShadow = false
        let panel = Shape.quad(p(-half * 0.5, ceiling - 0.0006, -D * 0.62), p(half * 0.5, ceiling - 0.0006, -D * 0.62),
                               p(half * 0.5, ceiling - 0.0006, -D * 0.34), p(-half * 0.5, ceiling - 0.0006, -D * 0.34))
        add(panel, Mat.glow(UIColor(hex: 0xDCE8FF), power: 0.9))

        // Le projecteur, au-dessus et un peu devant, pile assez large pour l'objet.
        let height = max(size * 4.5, 0.2)
        let from = stand.simdPosition + p(size * 0.5, height, size * 0.9)
        let aim = stand.simdPosition + p(0, size * 0.35, 0)
        key.simdPosition = from
        key.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 0, -1), to: simd_normalize(aim - from))
        if let spot = key.light {
            let far = simd_length(aim - from)
            let reach = corner ? half * 0.98 : half * 1.05
            let wide = 2 * atan(reach / height) * 180 / Float.pi
            spot.spotOuterAngle = CGFloat(wide)
            spot.spotInnerAngle = CGFloat(wide * 0.4)
            // Sa puissance : une lampe éclaire en raison inverse du carré de la distance, et un faisceau étroit
            // concentre toute sa lumière. On compense les deux pour que l'objet soit toujours éclairé pareil.
            let cone = (1 - cos(wide * Float.pi / 360)) / 2
            spot.intensity = CGFloat(1150 * far * far * cone)
            spot.zNear = Double(height * 0.3)
            spot.zFar = Double(height * 1.8)
        }

        // Les poussières se répartissent dans tout le volume.
        let front = corner ? k.layout.floorDepth * 0.7 : -0.004
        for i in motes.indices {
            let h = motes[i].home
            motes[i].node.simdPosition = p((h.x - 0.5) * half * 1.8, 0.004 + h.y * ceiling * 0.9, -D * 0.9 + h.z * (front + D * 0.9))
        }
    }

    /// Le coin à points : la moitié relevée et la moitié à plat portent le même semis, l'objet est posé sur la
    /// moitié à plat et remplit le coin, un demi-cercle gradué l'entoure par devant.
    private func buildDotted(_ k: Key) {
        let W = k.layout.width, F = k.layout.floorDepth, H = k.layout.wallHeight
        let s = sin(k.layout.lift), c = cos(k.layout.lift)
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
        func onWall(_ u: Float, _ v: Float) -> SIMD3<Float> { SIMD3<Float>(u, v * s, -v * c) }
        let plan = k.layout.cornerShow(spread: k.spread, zoom: k.zoom, advance: k.advance)
        node.simdPosition = SIMD3<Float>(0, 0, 0)

        // Les deux moitiés. Les rangées de points partent de la charnière des deux côtés : le semis est le même
        // au-dessus et au-dessous du pli, et aucune rangée ne tombe dessus.
        let tiles = 1 / plan.pitch
        let wall = part(Shape.quad(onWall(-W / 2, 0), onWall(W / 2, 0), onWall(W / 2, H), onWall(-W / 2, H), tiles: tiles), dotWall, in: shell)
        wall.castsShadow = false
        wall.renderingOrder = -20
        // La moitié à plat est dessinée avant l'objet, ses points juste après elle : l'objet passe devant.
        func ground() -> SCNGeometry { Shape.quad(p(W / 2, 0, 0), p(-W / 2, 0, 0), p(-W / 2, 0, F), p(W / 2, 0, F), tiles: tiles) }
        let floor = part(ground(), dotFloor, in: shell)
        floor.castsShadow = false
        floor.renderingOrder = -15
        floor.categoryBitMask = Room.groundCategory
        let sheet = part(ground(), dotSheet, in: shell)
        sheet.castsShadow = false
        sheet.renderingOrder = -14

        // L'objet.
        size = plan.size
        stand.simdPosition = p(0, 0, plan.standDepth)
        stand.scale = SCNVector3(size, size, size)
        mirror.simdPosition = p(0, 0, 0)
        mirrorStand.simdPosition = stand.simdPosition
        mirrorStand.scale = stand.scale
        pivot = stand.simdPosition + p(0, size * 0.45, 0)

        // Le demi-cercle : un grand trait tous les 30°, et ses graduations tournent avec l'objet.
        let step = CornerShow.tick * Float.pi / 180
        let arc = Shape.arc(radius: plan.dialRadius, band: plan.dialBand, sweep: .pi / 2, depth: plan.dialDepth, step: step)
        let ring = part(arc, dialSkin, at: p(0, 0.0003, 0), in: shell)
        ring.castsShadow = false
        ring.renderingOrder = 10
        dial = ring

        // Le projecteur, au-dessus et un peu devant : sa flaque couvre tout ce que l'objet balaie en tournant.
        let height = max(size * 4.5, 0.2)
        let from = stand.simdPosition + p(size * 0.5, height, size * 0.9)
        let aim = stand.simdPosition + p(0, size * 0.35, 0)
        key.simdPosition = from
        key.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 0, -1), to: simd_normalize(aim - from))
        if let spot = key.light {
            let far = simd_length(aim - from)
            let reach = max(W / 2, k.spread * size * 1.4)
            let wide = 2 * atan(reach / height) * 180 / Float.pi
            spot.spotOuterAngle = CGFloat(wide)
            spot.spotInnerAngle = CGFloat(wide * 0.4)
            let cone = (1 - cos(wide * Float.pi / 360)) / 2
            spot.intensity = CGFloat(1150 * far * far * cone)
            spot.zNear = Double(height * 0.3)
            spot.zFar = Double(height * 1.8)
        }
    }

    /// Le demi-cercle tourne avec l'objet : ses graduations glissent le long de la bande. Il n'est pas montré
    /// quand l'objet ne tourne pas (la mire de réglage, la scène d'essai) : il ne servirait à rien.
    func turnDial(to spin: Float, shown: Bool = true) {
        guard dotted else { return }
        dial?.isHidden = !shown
        let step = CornerShow.tick * Float.pi / 180
        let turns = spin / step
        dialSkin.diffuse.contentsTransform = SCNMatrix4MakeTranslation(-(turns - turns.rounded(.down)), 0, 0)
    }

    private var rest: [SIMD3<Float>] = []

    func animate(_ t: Float) {
        guard !dotted else { return }
        if rest.count != motes.count { rest = motes.map { $0.node.simdPosition } }
        for i in motes.indices {
            let ph = motes[i].phase
            let drift = SIMD3<Float>(sin(t * 0.21 + ph), sin(t * 0.17 + ph * 2), cos(t * 0.19 + ph * 3)) * 0.004
            motes[i].node.simdPosition = rest[i] + drift
        }
    }

    /// À appeler après `build` : les poussières ont changé de place.
    func settle() { rest = motes.map { $0.node.simdPosition } }
}

// MARK: - La vue

/// Les vues 3D. Pour la vue unique, deux vues SceneKit : celle du mur (ou de l'écran entier) et, sur l'iPhone Duo
/// plié, celle du sol. Pour le rendu en deux images, une vue Metal qui les remplace ; elle n'est créée que le jour
/// où un de ces modes est choisi.
final class StageView: UIView {
    let wallView = SCNView()
    let floorView = SCNView()
    var onLayout: ((StageView) -> Void)?

    private let stage: SpatialDepthEngine
    /// Où le pli traverse la vue : la fraction de sa hauteur, comptée depuis le haut. `nil` : il ne la traverse pas.
    private var split: CGFloat?
    private var options = StereoOptions()
    private var rate = 120
    private var renderScale: Float = 1
    private var stereoView: MTKView?
    private var renderer: SpatialDepthRenderer?
    private var stereoFailed = false
    private static let hasMetal = MTLCreateSystemDefaultDevice() != nil

    init(stage: SpatialDepthEngine) {
        self.stage = stage
        super.init(frame: .zero)
        backgroundColor = .black
        isUserInteractionEnabled = false
        for (view, camera) in [(wallView, stage.wallCamera), (floorView, stage.floorCamera)] {
            view.scene = stage.scene
            view.pointOfView = camera
            view.delegate = stage
            view.backgroundColor = .black
            view.antialiasingMode = .multisampling4X
            view.preferredFramesPerSecond = 120
            view.rendersContinuously = true
            view.isPlaying = true
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        floorView.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(self)
        arrange(split: split, options: options)
    }

    /// La vue arrive dans une fenêtre, ou la fenêtre change d'écran : la taille réelle est à recalculer.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onLayout?(self) }
    }

    /// Cette vue sait-elle dessiner deux images séparées (une par œil) ?
    var canRenderStereo: Bool { StageView.hasMetal && !stereoFailed }

    /// Crée la vue Metal et son moteur de rendu, la première fois qu'on en a besoin.
    private func makeStereo() -> Bool {
        if renderer != nil { return true }
        guard !stereoFailed, let made = SpatialDepthRenderer(engine: stage) else {
            stereoFailed = true
            return false
        }
        let view = MTKView(frame: bounds, device: made.device)
        view.colorPixelFormat = SpatialDepthRenderer.format
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        view.preferredFramesPerSecond = rate
        view.isPaused = true
        view.isHidden = true
        view.delegate = made
        addSubview(view)
        made.scale = renderScale
        stereoView = view
        renderer = made
        return true
    }

    /// Dispose les vues. `split` : l'écran est plié en deux, le mur au-dessus du pli, le sol en dessous ; c'est
    /// la fraction de la hauteur où passe le pli (`nil` : pas de pli dans la vue).
    /// Rend faux si le rendu en deux images était demandé mais n'a pas pu être mis en place.
    @discardableResult
    func arrange(split now: CGFloat?, options new: StereoOptions) -> Bool {
        split = now
        options = new
        let stereo = new.mode.isStereo && makeStereo()
        let zones = FoldAwareRenderer.viewports(size: bounds.size, split: now)
        let folded = zones.lower != nil
        // Les vues changent de place d'un coup : une image étirée pendant un glissement trahirait l'illusion.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wallView.frame = zones.upper
        floorView.frame = zones.lower ?? CGRect(x: 0, y: bounds.height, width: bounds.width, height: 0)
        CATransaction.commit()
        // Une seule des deux familles de vues dessine à la fois.
        wallView.isHidden = stereo
        floorView.isHidden = stereo || !folded
        wallView.isPlaying = !stereo
        floorView.isPlaying = !stereo && folded
        wallView.rendersContinuously = !stereo
        floorView.rendersContinuously = !stereo && folded
        if let stereoView, let renderer {
            if stereo {
                // Un point d'image de l'écran par point d'image dessiné, quel que soit le zoom d'affichage.
                let native = window?.windowScene?.screen.nativeScale ?? traitCollection.displayScale
                if stereoView.contentScaleFactor != native { stereoView.contentScaleFactor = native }
                if stereoView.frame != bounds { stereoView.frame = bounds }
                renderer.options = new
                renderer.split = now
            }
            stereoView.isPaused = !stereo
            stereoView.isHidden = !stereo
        }
        return stereo == new.mode.isStereo
    }

    /// La cadence de dessin, en images par seconde. `scale` : la part de la résolution gardée par le rendu en deux images.
    func setFrameRate(_ new: Int, scale: Float) {
        rate = new
        renderScale = scale
        wallView.preferredFramesPerSecond = new
        floorView.preferredFramesPerSecond = new
        stereoView?.preferredFramesPerSecond = new
        renderer?.scale = scale
    }
}

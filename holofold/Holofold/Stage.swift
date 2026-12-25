import MetalKit
import SceneKit
import UIKit
import simd

// MARK: - La pièce

/// Ce qui entoure l'objet. Sur l'iPhone Duo plié en équerre : un sol et un mur à points, l'objet debout sur ce
/// sol. Ce décor est reculé derrière les deux moitiés de l'écran, juste assez pour que le milieu de l'objet
/// tombe au milieu de la charnière : l'objet est fixé sur le pli, et c'est le décor qui défile quand le
/// spectateur bouge la tête. L'origine du monde est au milieu de la charnière ; z négatif passe derrière la
/// moitié relevée, z positif vient vers le spectateur (la moitié posée à plat).
/// Derrière un écran qui n'est pas plié, le moteur sait encore construire une pièce en retrait (un sol, un fond,
/// un plafond et deux murs) ; l'app ne la montre plus : elle ne sert qu'aux vérifications de géométrie.
final class Room {
    struct Key: Equatable {
        var layout: Layout
        var depth: Float
        var frame: Float
        /// De combien l'objet est avancé vers le spectateur, en mètres (négatif : reculé).
        var advance: Float = 0
        /// Le rayon du socle, en hauteurs d'objet : assez large pour l'objet exposé et pour son reflet.
        var spread: Float = Exhibit.footprint
        /// Dans le coin : le grossissement de l'objet choisi par le spectateur.
        var zoom: Float = 1
        /// Dans le coin : la hauteur du milieu de l'objet et le rayon de ses appuis, en hauteurs d'objet.
        var middle: Float = Layout.cornerPivot
        var stance: Float = Layout.cornerStance
        /// Dans le coin : le tunnel lumineux remplace l'objet (voir Tunnel.swift).
        var tunnel = false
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

    // Le coin. Les points sont semés sur le sol et sur le mur du décor, derrière les deux moitiés de l'écran :
    // quand la tête bouge, ils défilent comme le fond d'une vitrine, et l'objet, lui, reste fixé sur le pli.
    /// Le mur, derrière la moitié relevée, et le sol, derrière la moitié à plat : du noir pur et un semis fin de
    /// points, sans éclairage. Le sol est du même noir que le mur : rien ne se dessine sur la pliure, d'où que
    /// l'on regarde, ni l'arête du sol et du mur ni le pli de la dalle. Ils sont dessinés en premier et ne
    /// cachent rien : ce qui passe derrière eux (le bout d'une queue) reste visible au lieu d'être coupé.
    private let dotSkin: SCNMaterial = {
        let m = Mat.black
        Room.sow(m, Tex.dots)
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        m.shaderModifiers = [.surface: Room.wave]
        m.setValue(NSNumber(value: Float(0)), forKey: Room.waveKey)
        m.setValue(NSNumber(value: Float(0)), forKey: Room.gainKey)
        return m
    }()
    /// La vague du semis : quand un objet arrive, un anneau de points grossis et éclaircis part du milieu du pli
    /// (l'origine du monde) et s'éloigne, sur le mur comme sur le sol. `dotWave` : son rayon, en mètres ;
    /// `dotGain` : sa force (0 : pas de vague, et le programme ne touche à rien). Dans l'anneau, chaque point est
    /// redessiné à sa place — celle du carreau `Tex.dots`, cinq points de côté, le plus gros au milieu — jusqu'à
    /// 2,2 fois plus large ; il n'est jamais plus sombre que le point d'origine.
    static let waveKey = "dotWave"
    static let gainKey = "dotGain"
    static let wave = """
    #pragma arguments
    float dotWave;
    float dotGain;
    #pragma body
    if (dotGain > 0.001) {
        float3 dotPlace = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float dotAway = (length(dotPlace) - dotWave) / 0.016;
        float dotRing = dotGain * exp(-dotAway * dotAway);
        float2 dotGrid = _surface.emissionTexcoord * \(Tex.dotsAcross).0;
        float2 dotCell = fract(dotGrid) - 0.5;
        float2 dotTile = floor(fract(_surface.emissionTexcoord) * \(Tex.dotsAcross).0);
        float dotBig = (dotTile.x == \(Tex.dotsAcross / 2).0 && dotTile.y == \(Tex.dotsAcross / 2).0) ? 1.0 : 0.0;
        float dotSize = mix(\(Tex.smallDot.radius), \(Tex.bigDot.radius), dotBig) * (1.0 + 1.5 * dotRing);
        float dotSoft = max(length(fwidth(dotGrid)), 0.0001);
        float dotMark = 1.0 - smoothstep(dotSize - dotSoft, dotSize + dotSoft, length(dotCell));
        float dotLight = dotMark * min(1.0, 0.65 + dotRing) * step(0.02, dotRing);
        _surface.emission.rgb = max(_surface.emission.rgb, float3(dotLight));
    }
    """
    /// L'ombre de l'objet sur la moitié à plat : une surface qui ne montre rien d'autre que l'ombre portée. Là
    /// où il n'y a pas d'ombre elle est invisible, et le noir reste le même noir que sur la moitié relevée.
    private let shadowSkin: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .shadowOnly
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        return m
    }()
    /// L'anneau de lumière sous l'objet : il s'ajoute au sol sans rien cacher, et l'objet se dessine par-dessus.
    private let haloSkin: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = Tex.halo
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.multiply.contents = UIColor(hex: Room.haloTint)
        m.blendMode = .add
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }()
    /// La teinte de l'anneau : un bleu très clair.
    static let haloTint: UInt32 = 0x9FD0FF
    /// Les faisceaux de lumière qui montent de l'anneau quand l'objet est appelé. Ils s'ajoutent au décor et sont
    /// dessinés avant l'objet, sans regarder la profondeur : l'objet passe devant eux, ils ne le délavent pas.
    private let beamSkin: SCNMaterial = {
        let m = Mat.light(Tex.beams, power: 0)
        m.diffuse.wrapS = .repeat
        m.diffuse.mipFilter = .linear
        m.multiply.contents = UIColor(hex: Room.haloTint)
        m.readsFromDepthBuffer = false
        return m
    }()

    /// Le semis de points d'une matière : le carreau du semis, répété.
    private static func sow(_ m: SCNMaterial, _ tile: UIImage) {
        m.emission.contents = tile
        m.emission.wrapS = .repeat
        m.emission.wrapT = .repeat
        m.emission.mipFilter = .linear
        m.emission.maxAnisotropy = 8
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

    /// Vrai quand ce qui est construit est le coin de l'écran plié, avec son semis de points.
    private(set) var dotted = false
    /// De combien de points, au moins, le sol et le mur du coin débordent de l'écran, de chaque côté.
    static let overflow: Float = 40
    /// L'anneau de lumière sous l'objet du coin, quand il existe, et les faisceaux qui en montent.
    private var halo: SCNNode?
    private var beams: SCNNode?

    /// Le tunnel lumineux, quand il est construit, ses matières (pour l'apparition), ses hauteurs extrêmes dans le
    /// monde et la dernière coupe réglée.
    private(set) var scenery: SCNNode?
    private var scenerySkins: [SCNMaterial] = []
    private var sceneryHeights: ClosedRange<Float> = 0...0
    private var sceneryCut: Float = .nan

    func build(_ k: Key) {
        shell.childNodes.forEach { $0.removeFromParentNode() }
        halo = nil
        beams = nil
        scenery = nil
        scenerySkins = []
        sceneryCut = .nan
        dotted = k.layout.corner
        // Dans le coin, pas de reflet (il n'y a pas de sol brillant) ni de poussières (elles se confondraient
        // avec les points).
        mirror.isHidden = dotted
        for mote in motes { mote.node.isHidden = dotted }
        if dotted {
            buildDotted(k)
            return
        }
        let f = max(0, min(k.frame, k.layout.width * 0.2))
        let W = k.layout.width, half = W / 2 - f
        let D = k.depth
        let top = k.layout.wallHeight - 2 * f
        let s = sin(k.layout.lift), c = cos(k.layout.lift)
        let ceiling = top * s, zTop = -top * c
        node.simdPosition = SIMD3<Float>(0, f, 0)

        func add(_ geometry: SCNGeometry, _ material: SCNMaterial) {
            let n = part(geometry, material, in: shell)
            n.castsShadow = false
        }
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
        /// Un point de l'écran : `u` vers la droite, `v` le long de l'écran depuis son bord du bas.
        func onWall(_ u: Float, _ v: Float) -> SIMD3<Float> { SIMD3<Float>(u, v * s, -v * c) }

        // La pièce.
        add(Shape.quad(p(-half, 0, 0), p(half, 0, 0), p(half, 0, -D), p(-half, 0, -D)), floorSkin)
        add(Shape.quad(p(-half, 0, -D), p(half, 0, -D), p(half, ceiling, -D), p(-half, ceiling, -D)), backSkin)
        add(Shape.quad(p(-half, ceiling, -D), p(half, ceiling, -D), p(half, ceiling, zTop), p(-half, ceiling, zTop)), wallSkin)
        add(Shape.quad(p(-half, 0, 0), p(-half, 0, -D), p(-half, ceiling, -D), p(-half, ceiling, zTop)), wallSkin)
        add(Shape.quad(p(half, 0, -D), p(half, 0, 0), p(half, ceiling, zTop), p(half, ceiling, -D)), wallSkin)

        // Le cadre noir, dans le plan même de l'écran : ce qui sort de l'écran passe devant lui, comme devant le
        // bord du téléphone. Sans lui, un objet coupé net par le bord de l'écran trahit l'illusion.
        if f > 0.0002 {
            let black = Mat.black
            let low: Float = -f, high = top + f
            add(Shape.quad(onWall(-W / 2, low), onWall(-half, low), onWall(-half, high), onWall(-W / 2, high)), black)
            add(Shape.quad(onWall(half, low), onWall(W / 2, low), onWall(W / 2, high), onWall(half, high)), black)
            add(Shape.quad(onWall(-half, top), onWall(half, top), onWall(half, high), onWall(-half, high)), black)
            add(Shape.quad(onWall(-half, low), onWall(half, low), onWall(half, 0), onWall(-half, 0)), black)
        }

        // L'objet : juste derrière la vitre, qu'il dépasse un peu, au milieu, loin des bords ; un socle le monte à
        // hauteur du regard. Sa taille : celle que la fenêtre choisit, ou celle qui est imposée pour qu'il garde
        // la même taille réelle d'un écran à l'autre (appareil pliable).
        size = k.layout.resolvedObjectSize(frame: k.frame)
        var plinth = max(0, top * 0.42 - size * 0.5)
        if plinth < 0.004 { plinth = 0 }
        // Avancé, il sort de l'écran ; reculé, il s'enfonce dans la pièce sans toucher le fond.
        let back = max(0, D - size * 0.9)
        stand.simdPosition = p(0, plinth, -size * 0.25 + max(-back, min(0.06, k.advance)))
        stand.scale = SCNVector3(size, size, size)
        // Le reflet : le même objet, tête en bas, sous la surface qui le porte.
        mirror.simdPosition = p(0, plinth, 0)
        mirrorStand.simdPosition = p(stand.simdPosition.x, 0, stand.simdPosition.z)
        mirrorStand.scale = stand.scale
        pivot = stand.simdPosition + p(0, size * Layout.cornerPivot, 0)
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
        let hoop = SCNTorus(ringRadius: CGFloat(min(half * 0.9, size * 0.85)), pipeRadius: 0.0011)
        hoop.ringSegmentCount = 96
        let hoopNode = part(hoop, neon, at: p(0, plinth + size * 0.5, -D + 0.003), in: shell)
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
            let wide = 2 * atan(half * 1.05 / height) * 180 / Float.pi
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
        for i in motes.indices {
            let h = motes[i].home
            motes[i].node.simdPosition = p((h.x - 0.5) * half * 1.8, 0.004 + h.y * ceiling * 0.9, -D * 0.9 + h.z * (D * 0.9 - 0.004))
        }
    }

    /// Le coin : un mur et un sol noirs portent le même semis de points, l'objet est posé sur ce sol au milieu
    /// d'un anneau de lumière, et tout ce décor est reculé derrière l'écran pour que le milieu de l'objet tombe
    /// sur le pli.
    private func buildDotted(_ k: Key) {
        let W = k.layout.width, F = k.layout.floorDepth, H = k.layout.wallHeight
        let s = sin(k.layout.lift), c = cos(k.layout.lift)
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
        func onWall(_ u: Float, _ v: Float) -> SIMD3<Float> { SIMD3<Float>(u, v * s, -v * c) }
        let plan = k.layout.cornerShow(spread: k.spread, zoom: k.zoom, advance: k.advance, middle: k.middle, stance: k.stance)
        // Dans le repère de la pièce, le mur est le plan de la moitié relevée et le sol celui de la moitié à
        // plat ; c'est la pièce entière qui recule.
        node.simdPosition = -plan.anchor

        // Le sol et le mur. Ils débordent largement des deux moitiés de l'écran : en bougeant la tête, le
        // spectateur en découvre ce qui était caché derrière les bords. Les rangées de points partent de l'arête
        // des deux côtés : le semis est le même sur le mur et sur le sol, et aucune rangée ne tombe sur l'arête.
        // Leurs côtés sont à un nombre entier de carreaux et demi de l'axe de l'écran : un grand point, au
        // milieu de son carreau, tombe sur l'axe, et le semis est le même à gauche et à droite.
        let tile = Float(Tex.dotsAcross) * plan.pitch, tiles = 1 / tile
        let more = Room.overflow * plan.pitch
        let side = ((W / 2 + more) / tile).rounded(.up) * tile + tile / 2
        let wall = part(Shape.quad(onWall(-side, 0), onWall(side, 0), onWall(side, H + more), onWall(-side, H + more), tiles: tiles), dotSkin, in: shell)
        wall.castsShadow = false
        wall.renderingOrder = -20
        let sheet = part(Shape.quad(p(side, 0, 0), p(-side, 0, 0), p(-side, 0, F + more), p(side, 0, F + more), tiles: tiles), dotSkin, in: shell)
        sheet.castsShadow = false
        sheet.renderingOrder = -19
        // L'ombre de l'objet, par-dessus les points du sol et avant l'objet.
        let shade = part(Shape.quad(p(W / 2, 0, 0), p(-W / 2, 0, 0), p(-W / 2, 0, F), p(W / 2, 0, F)), shadowSkin, at: p(0, 0.0001, 0), in: shell)
        shade.castsShadow = false
        shade.renderingOrder = -18

        // L'objet.
        size = plan.size
        stand.simdPosition = p(0, 0, plan.standDepth)
        stand.scale = SCNVector3(size, size, size)
        mirror.simdPosition = p(0, 0, 0)
        mirrorStand.simdPosition = stand.simdPosition
        mirrorStand.scale = stand.scale
        pivot = stand.simdPosition + p(0, plan.anchor.y, 0)

        // L'anneau de lumière : posé sur le sol du décor, sous l'objet, il tourne avec lui. Il reste devant le
        // mur : son rayon ne dépasse pas la distance de l'objet au mur.
        let reach = plan.haloRadius
        let disc = Shape.quad(p(-reach, 0, reach), p(reach, 0, reach), p(reach, 0, -reach), p(-reach, 0, -reach), tiles: 1 / (2 * reach))
        let ring = part(disc, haloSkin, at: p(0, 0.0002, plan.standDepth), in: shell)
        ring.castsShadow = false
        ring.renderingOrder = -17
        halo = ring
        // Les faisceaux : un rideau de lumière qui monte de l'anneau en s'évasant un peu, plus haut que l'objet.
        // Il tient devant le mur, comme l'anneau.
        let rays = part(Shape.funnel(bottom: reach * 0.74, top: reach * 0.96, height: plan.size * 1.3), beamSkin,
                        at: p(0, 0.0003, plan.standDepth), in: shell)
        rays.castsShadow = false
        rays.renderingOrder = -16
        rays.isHidden = true
        beams = rays

        // Le tunnel lumineux : construit dans le repère du monde (l'origine au milieu de la charnière), il est
        // ramené dans celui de la pièce, qui est reculée de `plan.anchor`. Son ouverture est donc exactement le
        // bord de la moitié relevée. Il cache le semis de points et l'anneau, dessinés avant lui sans profondeur.
        if k.tunnel {
            let built = Tunnel.build(width: W, height: H, floor: F, lift: k.layout.lift, eye: plan.restEye)
            built.node.simdPosition = plan.anchor
            shell.addChildNode(built.node)
            scenery = built.node
            sceneryHeights = built.heights
            scenerySkins = Reveal.install(on: built.node)
        }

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

    /// L'apparition du tunnel, de bas en haut comme celle d'un objet : `revealed`, de 0 (rien) à 1 (tout).
    func revealScenery(_ revealed: Float) {
        guard let scenery else { return }
        let gone = !(revealed > 0)
        if scenery.isHidden != gone { scenery.isHidden = gone }
        let low = sceneryHeights.lowerBound - 0.001, span = sceneryHeights.upperBound + 0.002 - low
        let level = revealed >= 1 ? Reveal.whole : low + span * max(0, revealed)
        guard level != sceneryCut else { return }
        sceneryCut = level
        Reveal.set(scenerySkins, cut: level, band: 0.004)
    }

    /// L'anneau de lumière tourne avec l'objet. Il n'est pas montré quand l'objet ne tourne pas (la mire de
    /// réglage, la scène d'essai) : il gênerait la lecture.
    func turnHalo(to spin: Float, shown: Bool = true) {
        guard dotted else { return }
        halo?.isHidden = !shown
        halo?.simdEulerAngles = SIMD3<Float>(0, spin, 0)
    }

    /// L'éclat de l'anneau et des faisceaux. `glow` : l'éclat de l'anneau (1 : celui de tous les jours) ; `rays` :
    /// la hauteur des faisceaux, de 0 (aucun) à 1 (toute leur hauteur) ; `shine` : leur éclat ; `turn` : de
    /// combien ils ont tourné sur eux-mêmes, en radians (ils vivent un peu).
    func light(glow: Float, rays: Float, shine: Float, turn: Float) {
        guard dotted else { return }
        let wanted = CGFloat(max(0, glow))
        if haloSkin.diffuse.intensity != wanted { haloSkin.diffuse.intensity = wanted }
        guard let beams else { return }
        let tall = max(0, min(1, rays)), bright = CGFloat(max(0, shine))
        let off = tall <= 0.001 || bright <= 0.001 || halo?.isHidden == true
        if beams.isHidden != off { beams.isHidden = off }
        guard !off else { return }
        beams.simdScale = SIMD3<Float>(1, tall, 1)
        beams.simdEulerAngles = SIMD3<Float>(0, turn, 0)
        if beamSkin.diffuse.intensity != bright { beamSkin.diffuse.intensity = bright }
    }

    private var rippled: (radius: Float, gain: Float) = (0, 0)

    /// La vague sur le semis de points : son rayon, en mètres, et son éclat (0 : pas de vague).
    func ripple(radius: Float, gain: Float) {
        guard dotted else { return }
        let wanted = (radius: max(0, radius), gain: max(0, gain))
        guard wanted != rippled else { return }
        rippled = wanted
        dotSkin.setValue(NSNumber(value: wanted.radius), forKey: Room.waveKey)
        dotSkin.setValue(NSNumber(value: wanted.gain), forKey: Room.gainKey)
    }

    /// Pour les essais : la vague telle qu'elle est réglée.
    var rippleLevels: (radius: Float, gain: Float) { rippled }

    /// Pour les essais : l'éclat de l'anneau et celui des faisceaux, tels qu'ils sont réglés.
    var lightLevels: (glow: Float, shine: Float) { (Float(haloSkin.diffuse.intensity), Float(beamSkin.diffuse.intensity)) }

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
    /// Faux : la scène n'est pas montrée (l'appareil n'est pas plié en équerre) et rien n'est dessiné.
    private var live = true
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
        wallView.isHidden = stereo || !live
        floorView.isHidden = stereo || !folded || !live
        wallView.isPlaying = !stereo && live
        floorView.isPlaying = !stereo && folded && live
        wallView.rendersContinuously = !stereo && live
        floorView.rendersContinuously = !stereo && folded && live
        if let stereoView, let renderer {
            if stereo {
                // Un point d'image de l'écran par point d'image dessiné, quel que soit le zoom d'affichage.
                let native = window?.windowScene?.screen.nativeScale ?? traitCollection.displayScale
                if stereoView.contentScaleFactor != native { stereoView.contentScaleFactor = native }
                if stereoView.frame != bounds { stereoView.frame = bounds }
                renderer.options = new
                renderer.split = now
            }
            stereoView.isPaused = !stereo || !live
            stereoView.isHidden = !stereo || !live
        }
        return stereo == new.mode.isStereo
    }

    /// Montre la scène et la dessine, ou la cache et arrête de la dessiner.
    func setLive(_ new: Bool) {
        guard new != live else { return }
        live = new
        arrange(split: split, options: options)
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

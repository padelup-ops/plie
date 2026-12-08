import SceneKit
import UIKit
import simd

// MARK: - La disposition des écrans

/// Les écrans, en mètres. Avec `floorDepth` nul, il n'y a qu'un écran : une vitre debout. Sinon c'est un iPhone Duo
/// à moitié plié : une moitié à plat (le sol), l'autre relevée de `lift` radians (le mur).
struct Layout: Equatable {
    var width: Float = 0.07
    var wallHeight: Float = 0.15
    var floorDepth: Float = 0
    var lift: Float = .pi / 2

    var corner: Bool { floorDepth > 0 }
}

/// D'où l'on regarde quand le point de vue est fixé à la main (pour filmer) : un tour autour de l'objet, en radians,
/// une hauteur, et une distance en mètres.
struct Viewpoint: Equatable {
    var turn: Float = 0
    var rise: Float = 0.8
    var distance: Float = 0.42
}

// MARK: - La pièce

/// La pièce derrière la vitre : un sol, un fond, un plafond et deux murs dont l'ouverture tombe exactement sur les
/// bords de l'écran. Son origine est au niveau du sol, au milieu du bas de l'ouverture ; z négatif s'enfonce dans la
/// pièce, z positif vient vers le spectateur (sur l'iPhone Duo plié, c'est la moitié posée à plat).
final class Room {
    struct Key: Equatable {
        var layout: Layout
        var depth: Float
        var frame: Float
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

    func build(_ k: Key) {
        shell.childNodes.forEach { $0.removeFromParentNode() }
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
        if corner {
            size = min(k.layout.floorDepth * 0.8, W * 0.62, k.layout.wallHeight * 0.8)
            stand.simdPosition = p(0, 0, k.layout.floorDepth * 0.5)
        } else {
            size = min(half * 2 * 0.72, top * 0.5, 0.09)
            plinth = max(0, top * 0.42 - size * 0.5)
            if plinth < 0.004 { plinth = 0 }
            stand.simdPosition = p(0, plinth, -size * 0.25)
        }
        stand.scale = SCNVector3(size, size, size)
        // Le reflet : le même objet, tête en bas, sous la surface qui le porte.
        mirror.simdPosition = p(0, plinth, 0)
        mirrorStand.simdPosition = p(stand.simdPosition.x, 0, stand.simdPosition.z)
        mirrorStand.scale = stand.scale
        pivot = stand.simdPosition + p(0, size * 0.45, 0)
        if plinth > 0 {
            let column = SCNCylinder(radius: CGFloat(size * 0.52), height: CGFloat(plinth))
            column.radialSegmentCount = 64
            column.materials = [plinthSide, plinthTop, plinthSide]
            let n = SCNNode(geometry: column)
            n.simdPosition = p(0, plinth / 2, stand.simdPosition.z)
            n.castsShadow = false
            shell.addChildNode(n)
            let edge = SCNTorus(ringRadius: CGFloat(size * 0.52), pipeRadius: 0.0007)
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

    private var rest: [SIMD3<Float>] = []

    func animate(_ t: Float) {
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

// MARK: - La scène

/// La scène 3D et ses deux caméras. À chaque image : où est l'œil ? puis, pour chaque écran, la vue de cet écran
/// depuis cet œil. Les deux moitiés de l'iPhone Duo partagent le même œil et la même scène : la jointure au niveau
/// du pli est donc juste par construction.
final class Stage: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let wallCamera = SCNNode()
    let floorCamera = SCNNode()

    private let room = Room()
    private let lock = NSLock()

    // Tout ce qui suit est lu et écrit sous le verrou : l'interface écrit, les fils de dessin lisent.
    private var layout = Layout()
    private var tuning = Tuning()
    private var pad = false
    private var sample: HeadTracker.Sample?
    private var pace: Float = 30
    private var viewpoint: Viewpoint?
    private var pending: (Exhibit, Exhibit)?
    private var push: Float = 0

    // L'état des fils de dessin.
    private var built: Room.Key?
    private var exhibit: Exhibit?
    private var reflection: Exhibit?
    private var lift: Float = .pi / 2
    private var eye: SIMD3<Float>?
    private var stamp: TimeInterval = 0
    private var start: TimeInterval = 0
    private var spin: Float = 0
    private var whirl: Float = 0
    private var frame: (wall: EyeView, floor: EyeView?)?

    override init() {
        super.init()
        scene.background.contents = UIColor.black
        scene.lightingEnvironment.contents = Tex.studio
        scene.lightingEnvironment.intensity = 0.9
        scene.fogColor = UIColor.black
        scene.fogDensityExponent = 1
        scene.rootNode.addChildNode(room.node)
        for node in [wallCamera, floorCamera] {
            let camera = SCNCamera()
            camera.zNear = 0.02
            camera.zFar = 6
            // Les néons et les flammes bavent un peu autour d'eux. Pas d'exposition automatique : les deux moitiés
            // de l'écran doivent avoir exactement la même teinte.
            camera.wantsHDR = true
            camera.wantsExposureAdaptation = false
            camera.bloomThreshold = 1.0
            camera.bloomIntensity = 0.5
            camera.bloomBlurRadius = 10
            node.camera = camera
            scene.rootNode.addChildNode(node)
        }
    }

    // MARK: Ce que l'interface règle

    func set(layout new: Layout, pad isPad: Bool) {
        lock.lock()
        layout = new
        pad = isPad
        lock.unlock()
    }

    func set(tuning new: Tuning) {
        lock.lock()
        tuning = new
        lock.unlock()
    }

    /// Une mesure de l'œil (ou `nil` : plus personne). `pace` : à quelle vitesse la vue la rejoint.
    func feed(_ new: HeadTracker.Sample?, pace newPace: Float) {
        lock.lock()
        sample = new
        pace = newPace
        lock.unlock()
    }

    func set(viewpoint new: Viewpoint?) {
        lock.lock()
        viewpoint = new
        lock.unlock()
    }

    /// Change l'objet exposé. Les deux exemplaires (le vrai et son reflet) sont déjà construits.
    func show(_ object: Exhibit, reflection twin: Exhibit) {
        lock.lock()
        pending = (object, twin)
        lock.unlock()
    }

    /// Un coup de doigt fait tourner l'objet sur lui-même.
    func turn(by angle: Float) {
        lock.lock()
        push += angle
        lock.unlock()
    }

    // MARK: À chaque image

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let views = solve(time)
        guard let node = renderer.pointOfView, let camera = node.camera else { return }
        guard let view = node === floorCamera ? views.floor : views.wall else { return }
        node.simdTransform = view.transform
        camera.projectionTransform = SCNMatrix4(view.projection)
    }

    /// La vue de chaque écran pour l'image qui commence à `time`. Les deux écrans demandent la même image à
    /// quelques millièmes de seconde d'écart (moins d'une demi-image) : le calcul n'est fait qu'une fois, ils reçoivent le même œil.
    private func solve(_ time: TimeInterval) -> (wall: EyeView, floor: EyeView?) {
        lock.lock()
        defer { lock.unlock() }
        if let frame, abs(time - stamp) < 0.004 { return frame }
        let dt = Float(min(0.1, max(0.001, time - stamp)))
        stamp = time
        if start == 0 { start = time }
        let t = Float(time - start)

        // 1. La charnière. Son angle arrive par à-coups : on le suit en douceur, sinon l'objet tressaute.
        if layout.corner {
            lift += (layout.lift - lift) * (1 - exp(-dt * 14))
        } else {
            lift = .pi / 2
        }

        // 2. La pièce, refaite quand l'écran ou un réglage change (l'angle au demi-degré près).
        var shown = layout
        shown.lift = (lift * 360 / Float.pi).rounded() * Float.pi / 360
        let key = Room.Key(layout: shown, depth: tuning.roomDepth, frame: tuning.frame)
        if key != built {
            room.build(key)
            room.settle()
            built = key
        }

        // 3. L'objet.
        if let (object, twin) = pending {
            pending = nil
            exhibit?.node.removeFromParentNode()
            reflection?.node.removeFromParentNode()
            exhibit = object
            reflection = twin
            room.stand.addChildNode(object.node)
            room.mirrorStand.addChildNode(twin.node)
            room.tint(object.accent)
            spin = 0
        }
        whirl += push * 9
        push = 0
        whirl *= exp(-dt * 3)
        if exhibit?.still == true {
            spin = 0
        } else {
            spin += (0.14 + whirl) * dt
        }
        let gain = room.size * room.size
        exhibit?.gain = gain
        reflection?.gain = gain
        room.stand.eulerAngles.y = spin
        room.mirrorStand.eulerAngles.y = spin
        exhibit?.animate?(t)
        reflection?.animate?(t)
        room.animate(t)

        // 4. L'œil.
        let origin = room.node.simdPosition
        let goal = target(origin: origin)
        let speed: Float = viewpoint != nil ? 12 : (sample != nil ? pace : 1.6)
        var now = eye ?? goal
        now += (goal - now) * (1 - exp(-dt * speed))

        // 5. Les écrans, et la vue de chacun depuis l'œil.
        let result: (wall: EyeView, floor: EyeView?)
        if layout.corner {
            let rig = Rig.corner(width: layout.width, floorDepth: layout.floorDepth, wallHeight: layout.wallHeight, lift: lift)
            // L'œil reste devant les deux écrans.
            now.y = max(now.y, 0.05)
            let behind = 0.05 - rig.wall.distance(to: now)
            if behind > 0 { now += rig.wall.normal * behind }
            result = (Kooima.view(of: rig.wall, eye: now), Kooima.view(of: rig.floor, eye: now))
        } else {
            let screen = Rig.window(width: layout.width, height: layout.wallHeight)
            now.z = max(now.z, 0.12)
            result = (Kooima.view(of: screen, eye: now), nil)
        }
        // Une brume légère éteint peu à peu le fond. Elle commence juste derrière l'objet, où que soit le spectateur :
        // s'en approcher ou s'en éloigner ne change pas l'éclairage de la scène.
        let reach = simd_length(now - (room.pivot + origin)) + room.size * 0.6
        scene.fogStartDistance = CGFloat(reach)
        scene.fogEndDistance = CGFloat(reach + tuning.roomDepth * 3.2)
        eye = now
        frame = result
        return result
    }

    /// Où l'œil devrait être, dans le monde.
    private func target(origin: SIMD3<Float>) -> SIMD3<Float> {
        let gain = tuning.sensitivity
        if !layout.corner {
            // Une vitre seule : le zéro du suivi est « bien en face du milieu de l'écran ».
            let centre = SIMD3<Float>(0, layout.wallHeight / 2, 0)
            let usual: Float = pad ? 0.5 : 0.4
            if let v = viewpoint {
                return centre + direction(turn: v.turn, rise: v.rise) * v.distance
            }
            guard let s = sample else { return centre + SIMD3<Float>(0, 0, usual) }
            let distance = s.hasDistance ? max(0.15, min(1.2, s.camera.z)) : usual
            return centre + SIMD3<Float>(s.offset.x * gain, s.offset.y * gain, distance)
        }

        // Le coin de l'iPhone Duo : on regarde l'objet d'en haut et de devant.
        let pivot = room.pivot + origin
        let trim = tuning.tiltTrim * Float.pi / 180
        let usual = pivot + direction(turn: 0, rise: 0.87 + trim) * 0.42
        if let v = viewpoint {
            return pivot + direction(turn: v.turn, rise: v.rise) * v.distance
        }
        guard let s = sample, s.hasDistance else { return usual }
        // La caméra voit le visage depuis l'écran : ce qu'elle mesure « vers le haut de l'image » et « en
        // profondeur » se lit dans le repère de la moitié d'écran qui la porte.
        var seen: SIMD3<Float>
        if tuning.cameraOnWall {
            let up = SIMD3<Float>(0, sin(lift), -cos(lift)), out = SIMD3<Float>(0, cos(lift), sin(lift))
            seen = up * (layout.wallHeight * 0.5) + up * s.camera.y + out * s.camera.z
        } else {
            // Posée à plat, elle regarde le plafond : sa profondeur est notre hauteur, et le haut de son image
            // (le front du spectateur) pointe vers le fond.
            seen = SIMD3<Float>(0, s.camera.z, layout.floorDepth * 0.5 - s.camera.y)
        }
        seen.x = s.offset.x
        // Le réglage « hauteur du regard » fait tourner cette mesure autour de l'objet.
        var arm = seen - pivot
        arm = SIMD3<Float>(arm.x, arm.y * cos(trim) + arm.z * sin(trim), -arm.y * sin(trim) + arm.z * cos(trim))
        arm = (usual - pivot) + (arm - (usual - pivot)) * gain
        // Garde-fou : l'œil reste dans une zone plausible, devant et au-dessus de l'objet.
        let length = max(0.18, min(1.2, simd_length(arm)))
        let rise = max(0.2, min(1.48, asin(max(-1, min(1, arm.y / max(0.0001, simd_length(arm)))))))
        let turn = max(-1.05, min(1.05, atan2(arm.x, max(0.0001, arm.z))))
        return pivot + direction(turn: turn, rise: rise) * length
    }

    /// Une direction : `turn` radians autour de la verticale (0 : droit devant), `rise` radians au-dessus de l'horizon.
    private func direction(turn: Float, rise: Float) -> SIMD3<Float> {
        SIMD3<Float>(sin(turn) * cos(rise), sin(rise), cos(turn) * cos(rise))
    }
}

// MARK: - La vue

/// Les deux vues 3D : celle du mur (ou de l'écran entier) et, sur l'iPhone Duo plié, celle du sol.
final class StageView: UIView {
    let wallView = SCNView()
    let floorView = SCNView()
    var onLayout: ((StageView) -> Void)?
    private var split = false

    init(stage: Stage) {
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
        arrange(split: split)
    }

    /// `split` : l'écran est plié en deux, le mur en haut, le sol en bas.
    func arrange(split now: Bool) {
        split = now
        let half = bounds.height / 2
        wallView.frame = now ? CGRect(x: 0, y: 0, width: bounds.width, height: half) : bounds
        floorView.frame = CGRect(x: 0, y: half, width: bounds.width, height: bounds.height - half)
        floorView.isHidden = !now
    }

    /// En veille, une image par seconde suffit.
    func slow(_ asleep: Bool) {
        let rate = asleep ? 1 : 120
        wallView.preferredFramesPerSecond = rate
        floorView.preferredFramesPerSecond = rate
    }
}

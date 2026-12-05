import Projection
import SceneKit
import UIKit
import simd

/// La fenêtre de la pièce : un cadre de bois accroché au mur, par lequel on voit le ciel qu'il fait dehors.
///
/// Objet de mur (voir `RoomAnchors.transform`) : le dos à l'origine, y vers le haut, z qui sort du mur ; le cadre est
/// centré sur l'origine et fait 0,34 × 0,30 (l'unité vaut le petit côté de la pièce).
///
/// Le mur n'est pas percé. Derrière la vitre, cinq pans sont posés à quelques dixièmes de millimètre les uns des
/// autres : le dégradé du ciel, les étoiles, le soleil ou la lune, les nuages lointains, les nuages proches. Chacun a
/// une profondeur imaginaire (de quelques centimètres à quelques dizaines) ; à chaque image, on fait glisser son dessin
/// comme si le pan était vraiment à cette distance derrière le mur, vu depuis les yeux du spectateur. C'est ce
/// glissement, différent pour chaque pan, qui donne l'impression de regarder dehors quand la tête bouge.
///
/// Par-dessus : la pluie ou la neige qui tombent, le voile du brouillard, l'éclair de l'orage, des gouttes sur la
/// vitre. Une petite lampe fait tomber la lueur du ciel dans la pièce.
final class WeatherWindow: Placeable {
    let node = SCNNode()
    let slot: Slot = .window
    var placement: Placement?

    /// La météo du moment. `nil` : ciel dégagé, d'après l'heure seulement.
    var sky: Sky? { didSet { if oldValue != sky { dirty = true } } }
    /// De 0 (nuit) à 1 (plein jour).
    var daylight: Float = 1 { didSet { if oldValue != daylight { dirty = true } } }
    /// La chaleur de la lumière du moment (voir `Daytime`) : au-dessus de 0,55, le ciel rosit comme à l'aube.
    var warmth: Float = 0.5 { didSet { if oldValue != warmth { dirty = true } } }
    /// Une petite étiquette « 12° » posée sur le rebord.
    var showTemperature: Bool = true { didSet { if oldValue != showTemperature { dirty = true } } }

    #if DEBUG
    /// Pour les captures : le ciel imposé, quelle que soit la météo.
    var forcedCondition: Sky.Condition? { didSet { dirty = true } }
    #endif

    // MARK: Les mesures (repère « unité »)

    static let width: Float = 0.34
    static let height: Float = 0.30
    /// La largeur des montants et la saillie du cadre.
    private static let bar: Float = 0.024
    private static let deep: Float = 0.034
    /// Les pans du ciel : l'ouverture du cadre, plus un rien caché sous les montants.
    private static let paneWidth: Float = 0.30
    private static let paneHeight: Float = 0.26
    private static let sillTop: Float = -0.146
    private static let sillHeight: Float = 0.016
    private static let sillDepth: Float = 0.078

    /// Un pan du ciel et sa profondeur imaginaire.
    private final class Layer {
        let node: SCNNode
        let paint: SCNMaterial
        /// Le dessin se répète-t-il (nuages, étoiles, pluie) ?
        let repeats: Bool
        /// À quelle distance derrière la vitre on fait croire qu'il est, en mètres.
        let depth: Float
        /// Ce que couvre une image sur ce plan lointain, en repère « unité ».
        var span: Vec2
        /// Le point de la vitre où l'on voit le milieu de l'image depuis la place de repos.
        let anchor: Vec2
        /// La profondeur, en repère « unité » (recalculée quand la fenêtre change de taille).
        var reach: Float = 1
        /// Le milieu de l'image sur le plan lointain.
        var center = Vec2(0, 0)
        /// Le défilement (nuages qui dérivent, pluie qui tombe), en tours d'image, et sa vitesse par seconde.
        var scroll = Vec2(0, 0)
        var speed = Vec2(0, 0)
        /// Un petit décalage en plus (la neige qui se balance).
        var nudge = Vec2(0, 0)

        init(node: SCNNode, paint: SCNMaterial, repeats: Bool, depth: Float, span: Vec2, anchor: Vec2) {
            self.node = node
            self.paint = paint
            self.repeats = repeats
            self.depth = depth
            self.span = span
            self.anchor = anchor
        }
    }

    private let skyLayer: Layer
    private let starLayer: Layer
    private let orbLayer: Layer
    private let farLayer: Layer
    private let nearLayer: Layer
    private let fallLayer: Layer
    private let layers: [Layer]
    private let veil: SCNNode
    private let veilPaint: SCNMaterial
    private let drops: SCNNode
    private let dropsPaint: SCNMaterial
    private let lamp: SCNNode
    private let tag: SCNNode
    private let tagPaint: SCNMaterial
    private let degrees: MeasurementFormatter = Sky.degreesFormatter()

    // L'état du rendu
    private var dirty = true
    private var dressed = false
    private var toLocal = matrix_identity_float4x4
    private var scale: Float = 0.07
    private var skyTop = SIMD3<Float>(-1, -1, -1)
    private var skyLow = SIMD3<Float>(-1, -1, -1)
    /// 0 : rien ; 1 : le soleil ; 100 et plus : la lune, à telle phase.
    private var orbKind = 0
    /// 0 : rien ; 1 : la pluie ; 2 : la neige.
    private var fallKind = 0
    private var tagText = ""
    private var lampBase: Float = 0
    /// La pièce est-elle baissée (mode nuit) ? La lueur de la fenêtre baisse avec elle.
    private var roomDim: Float = 1
    private var stormy = false
    private var flash: Float = 0
    private var flashStart: TimeInterval = -10
    private var nextFlash: TimeInterval = 0

    // Les images qui ne changent jamais : dessinées une fois pour toutes.
    private static let starImage: UIImage = WeatherWindow.drawStars()
    private static let sunImage: UIImage = WeatherWindow.drawSun()
    private static let farImage: UIImage = WeatherWindow.drawClouds(count: 13, size: 30, seed: 11)
    private static let nearImage: UIImage = WeatherWindow.drawClouds(count: 7, size: 52, seed: 29)
    private static let rainImage: UIImage = WeatherWindow.drawRain()
    private static let snowImage: UIImage = WeatherWindow.drawSnow()
    private static let dropsImage: UIImage = WeatherWindow.drawDrops()

    // MARK: Construire

    init() {
        let w: Float = WeatherWindow.paneWidth
        let h: Float = WeatherWindow.paneHeight
        // Du plus lointain au plus proche. Le ciel est opaque ; les autres se posent dessus, dans l'ordre.
        let skyPane: Layer = WeatherWindow.layer(z: 0.004, order: 1, depth: 0.30, span: Vec2(1.9, 1.9), repeats: false, opaque: true)
        let starPane: Layer = WeatherWindow.layer(z: 0.007, order: 2, depth: 0.25, span: Vec2(0.55, 0.55), repeats: true)
        let orbPane: Layer = WeatherWindow.layer(z: 0.010, order: 3, depth: 0.25, span: Vec2(0.8, 0.8), repeats: false,
                                                 anchor: Vec2(w * 0.24, h * 0.22))
        let farPane: Layer = WeatherWindow.layer(z: 0.012, order: 4, depth: 0.10, span: Vec2(1.34, 0.67), repeats: true)
        let nearPane: Layer = WeatherWindow.layer(z: 0.014, order: 5, depth: 0.045, span: Vec2(0.94, 0.47), repeats: true)
        let fallPane: Layer = WeatherWindow.layer(z: 0.016, order: 6, depth: 0.012, span: Vec2(0.21, 0.42), repeats: true)
        farPane.speed = Vec2(0.008, 0)
        nearPane.speed = Vec2(0.02, 0)
        fallPane.node.isHidden = true
        let all: [Layer] = [skyPane, starPane, orbPane, farPane, nearPane, fallPane]
        skyLayer = skyPane
        starLayer = starPane
        orbLayer = orbPane
        farLayer = farPane
        nearLayer = nearPane
        fallLayer = fallPane
        layers = all

        // Le voile : le brouillard, ou l'éclair qui blanchit tout le ciel un instant.
        let mist = SCNMaterial()
        mist.lightingModel = .constant
        mist.diffuse.contents = UIColor.white
        mist.writesToDepthBuffer = false
        let veilPane: SCNNode = WeatherWindow.pane(z: 0.0175, order: 7, material: mist)
        veilPane.isHidden = true
        veil = veilPane
        veilPaint = veilPane.geometry?.firstMaterial ?? mist

        // Les gouttes restées sur la vitre.
        let wet = SCNMaterial()
        wet.lightingModel = .constant
        wet.diffuse.contents = UIColor.clear
        wet.writesToDepthBuffer = false
        let dropsPane: SCNNode = WeatherWindow.pane(z: 0.019, order: 8, material: wet)
        dropsPane.isHidden = true
        drops = dropsPane
        dropsPaint = dropsPane.geometry?.firstMaterial ?? wet

        let glass: SCNNode = WeatherWindow.pane(z: 0.0195, order: 9, material: Paint.glass(opacity: 0.1))

        // La lueur qui tombe dans la pièce ; l'éclair passe par elle aussi.
        let bulb: SCNNode = Build.lamp(color: .white, intensity: 0, reach: 0.1, at: Vec3(0, -0.02, 0.12))
        lamp = bulb

        // L'étiquette de la température, debout sur le rebord, penchée vers le spectateur qui regarde d'en haut.
        let card: SCNMaterial = Paint.matte(.white)
        let tagAt = Vec3(-WeatherWindow.width / 2 + 0.075, WeatherWindow.sillTop + 0.0225, 0.054)
        let label: SCNNode = Build.box(Vec3(0.09, 0.046, 0.004), at: tagAt, material: card, chamfer: 0.001)
        label.simdEulerAngles = Vec3(-0.35, 0, 0)
        label.isHidden = true
        tagPaint = card
        tag = label

        node.addChildNode(WeatherWindow.makeFrame())
        for layer in all { node.addChildNode(layer.node) }
        node.addChildNode(veilPane)
        node.addChildNode(dropsPane)
        node.addChildNode(glass)
        node.addChildNode(bulb)
        node.addChildNode(label)
    }

    /// Un pan de la taille de l'ouverture, à plat devant le mur. `order` : son rang dans l'empilement.
    private static func pane(z: Float, order: Int, material: SCNMaterial) -> SCNNode {
        let w: Float = paneWidth / 2
        let h: Float = paneHeight / 2
        let panel = Build.panel([Vec3(-w, -h, z), Vec3(w, -h, z), Vec3(w, h, z), Vec3(-w, h, z)], material: material)
        panel.renderingOrder = order
        panel.castsShadow = false
        return panel
    }

    private static func layer(z: Float, order: Int, depth: Float, span: Vec2, repeats: Bool, opaque: Bool = false,
                              anchor: Vec2 = Vec2(0, 0)) -> Layer {
        let paint = SCNMaterial()
        // Le ciel éclaire de lui-même : il ne dépend pas des lampes de la pièce.
        paint.lightingModel = .constant
        paint.diffuse.contents = UIColor.clear
        paint.diffuse.wrapS = repeats ? .repeat : .clamp
        paint.diffuse.wrapT = repeats ? .repeat : .clamp
        paint.diffuse.mipFilter = .linear
        paint.writesToDepthBuffer = opaque
        let panel = pane(z: z, order: order, material: paint)
        let used: SCNMaterial = panel.geometry?.firstMaterial ?? paint
        return Layer(node: panel, paint: used, repeats: repeats, depth: depth, span: span, anchor: anchor)
    }

    /// Le cadre : quatre montants, deux croisillons, un linteau et un rebord, en vrai volume, fondus en un seul objet.
    private static func makeFrame() -> SCNNode {
        let wood = Paint.matte(UIColor(hex: 0x8F623C))
        let w: Float = width, h: Float = height, t: Float = bar, d: Float = deep
        let holder = SCNNode()
        for side in [-1, 1] as [Float] {
            holder.addChildNode(Build.box(Vec3(t, h, d), at: Vec3(side * (w / 2 - t / 2), 0, d / 2), material: wood, chamfer: 0.004))
            holder.addChildNode(Build.box(Vec3(w - 2 * t, t, d), at: Vec3(0, side * (h / 2 - t / 2), d / 2), material: wood, chamfer: 0.004))
        }
        // Les croisillons passent juste devant la vitre.
        holder.addChildNode(Build.box(Vec3(0.010, h - 2 * t, 0.012), at: Vec3(0, 0, 0.026), material: wood))
        holder.addChildNode(Build.box(Vec3(w - 2 * t, 0.010, 0.012), at: Vec3(0, 0, 0.026), material: wood))
        // Le linteau, et le rebord qui avance dans la pièce : c'est lui qu'on voit le mieux, d'en haut.
        holder.addChildNode(Build.box(Vec3(w + 0.024, 0.014, 0.042), at: Vec3(0, h / 2 + 0.007, 0.021), material: wood, chamfer: 0.003))
        holder.addChildNode(Build.box(Vec3(w + 0.05, sillHeight, sillDepth), at: Vec3(0, sillTop - sillHeight / 2, sillDepth / 2),
                                      material: wood, chamfer: 0.004))
        return holder.flattenedClone()
    }

    // MARK: Se placer

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
        let spot: Placement = placement ?? anchors.spot(slot)
        scale = max(0.0001, anchors.unit * spot.scale)
        toLocal = node.simdTransform.inverse

        // Depuis la place de repos, chaque pan montre son milieu là où on l'a prévu (le soleil dans un carreau du haut).
        let rest: Vec3 = WindowRig.restEye(for: anchors.layout.window)
        let seen: SIMD4<Float> = toLocal * SIMD4<Float>(rest.x, rest.y, rest.z, 1)
        let restSide = Vec2(seen.x, seen.y)
        let restAway: Float = max(0.3, seen.z)
        for layer in layers {
            layer.reach = layer.depth / scale
            let k: Float = layer.reach / restAway
            layer.center = layer.anchor * (1 + k) - restSide * k
        }

        // La lampe compte en mètres, quelle que soit la taille donnée à la fenêtre.
        lamp.simdScale = Vec3(repeating: 1 / scale)
        let reach: Float = max(0.02, anchors.unit * 1.5)
        lamp.light?.attenuationStartDistance = CGFloat(reach * 0.2)
        lamp.light?.attenuationEndDistance = CGFloat(reach)
    }

    // MARK: Vivre

    func update(_ frame: RoomFrame) {
        if dirty {
            dirty = false
            restyle()
        }
        // Les yeux du spectateur, dans le repère de la fenêtre. Jamais dans le mur ni derrière.
        let seen: SIMD4<Float> = toLocal * SIMD4<Float>(frame.eye.x, frame.eye.y, frame.eye.z, 1)
        let eye = Vec3(seen.x, seen.y, max(0.3, seen.z))
        fallLayer.nudge.x = fallKind == 2 ? 0.05 * Float(sin(frame.time * 0.7)) : 0
        for layer in layers { shift(layer, eye: eye, dt: frame.dt) }
        let dim: Float = max(0.2, min(1, frame.light.brightness))
        if abs(dim - roomDim) > 0.01 {
            roomDim = dim
            lamp.light?.intensity = CGFloat(lampBase * roomDim + 1700 * flash)
        }
        if stormy { strike(frame.time) }
    }

    /// Fait glisser le dessin d'un pan comme s'il était à sa profondeur imaginaire derrière la vitre.
    ///
    /// Le rayon qui part de l'œil `e` et traverse la vitre au point `p` touche le plan lointain, à la distance `d`
    /// derrière elle, en `q = p·(1 + k) − e·k`, avec `k = d / e.z`. On donne donc au point `p` de la vitre la couleur
    /// que l'image a en `q` : une mise à l'échelle et un décalage des coordonnées de texture, rien de plus.
    private func shift(_ layer: Layer, eye: Vec3, dt: Float) {
        if layer.node.isHidden { return }
        if layer.speed.x != 0 || layer.speed.y != 0 {
            var turned: Vec2 = layer.scroll + layer.speed * dt
            turned.x -= turned.x.rounded(.down)
            turned.y -= turned.y.rounded(.down)
            layer.scroll = turned
        }
        let k: Float = layer.reach / eye.z
        let grow: Float = 1 + k
        let w: Float = WeatherWindow.paneWidth
        let h: Float = WeatherWindow.paneHeight
        let scaleX: Float = w * grow / layer.span.x
        let scaleY: Float = h * grow / layer.span.y
        // En x, l'image va de gauche à droite ; en y, de haut en bas : d'où les signes.
        var moveX: Float = 0.5 - (0.5 * w * grow + eye.x * k + layer.center.x) / layer.span.x
        var moveY: Float = 0.5 - (0.5 * h * grow - eye.y * k - layer.center.y) / layer.span.y
        moveX += layer.scroll.x + layer.nudge.x
        moveY += layer.scroll.y + layer.nudge.y
        if layer.repeats {
            moveX -= moveX.rounded(.down)
            moveY -= moveY.rounded(.down)
        }
        var m = SCNMatrix4Identity
        m.m11 = scaleX
        m.m22 = scaleY
        m.m41 = moveX
        m.m42 = moveY
        layer.paint.diffuse.contentsTransform = m
    }

    /// L'éclair : un flash bref, suivi d'un second plus faible, de temps en temps.
    private func strike(_ time: TimeInterval) {
        if nextFlash == 0 { nextFlash = time + 1.5 }
        if time >= nextFlash {
            flashStart = time
            nextFlash = time + Double.random(in: 4...11)
        }
        let since: Float = Float(time - flashStart)
        var power: Float = 0
        if since >= 0, since < 0.7 {
            let first: Float = exp(-since * 16)
            let late: Float = since - 0.14
            let second: Float = late >= 0 ? 0.75 * exp(-late * 12) : 0
            power = max(first, second)
            if power < 0.01 { power = 0 }
        }
        guard power != flash else { return }
        flash = power
        veilPaint.transparency = CGFloat(power * 0.7)
        lamp.light?.intensity = CGFloat(lampBase * roomDim + 1700 * power)
    }

    // MARK: Le ciel du moment

    private var condition: Sky.Condition {
        #if DEBUG
        if let forcedCondition { return forcedCondition }
        #endif
        return sky?.condition ?? .clear
    }

    private func show(_ layer: Layer, _ alpha: Float) {
        let visible: Bool = alpha > 0.01
        layer.node.isHidden = !visible
        if visible { layer.paint.transparency = CGFloat(min(1, alpha)) }
    }

    /// Règle tout d'après la météo et l'heure. Appelé seulement quand l'une des deux change.
    private func restyle() {
        if !dressed {
            dressed = true
            starLayer.paint.diffuse.contents = WeatherWindow.starImage
            farLayer.paint.diffuse.contents = WeatherWindow.farImage
            nearLayer.paint.diffuse.contents = WeatherWindow.nearImage
            dropsPaint.diffuse.contents = WeatherWindow.dropsImage
        }
        let now: Sky.Condition = condition
        let d: Float = LivingKit.clamp(daylight)
        let golden: Float = LivingKit.clamp((warmth - 0.55) / 0.35)

        // À quel point le ciel est bouché, et ce qu'on voit des deux couches de nuages.
        var cover: Float = 0
        var far: Float = 0
        var near: Float = 0
        var shade: Float = 1
        var wind: Float = 1
        switch now {
        case .clear:
            far = LivingKit.clamp(Float(sky?.cloudCover ?? 0) * 1.5) * 0.5
        case .partlyCloudy:
            cover = 0.15
            far = 0.8
            near = 0.55
        case .cloudy:
            cover = 0.7
            far = 1
            near = 0.95
            shade = 0.86
        case .fog:
            cover = 0.85
            far = 0.6
            near = 0.45
            shade = 0.95
            wind = 0.5
        case .rain:
            cover = 0.85
            far = 1
            near = 1
            shade = 0.72
            wind = 1.8
        case .storm:
            cover = 0.95
            far = 1
            near = 1
            shade = 0.46
            wind = 3
        case .snow:
            cover = 0.8
            far = 1
            near = 0.9
            shade = 0.93
            wind = 0.7
        }
        farLayer.speed = Vec2(0.008 * wind, 0)
        nearLayer.speed = Vec2(0.02 * wind, 0)

        // Le dégradé : nuit bleu profond, aube rose-orangé, jour bleu ; gris quand c'est couvert.
        var top: SIMD3<Float> = LivingKit.mix(LivingKit.rgb(0x040A1F), LivingKit.rgb(0x2E7FD9), d)
        var low: SIMD3<Float> = LivingKit.mix(LivingKit.rgb(0x14234A), LivingKit.rgb(0xA8D3F5), d)
        top = LivingKit.mix(top, LivingKit.rgb(0x6C74B5), golden * 0.8)
        low = LivingKit.mix(low, LivingKit.rgb(0xFF9A6A), golden)
        var greyDay: SIMD3<Float> = LivingKit.rgb(0x9FA8B2)
        if now == .storm { greyDay = LivingKit.rgb(0x4C535E) }
        if now == .snow { greyDay = LivingKit.rgb(0xBBC2CA) }
        var grey: SIMD3<Float> = LivingKit.mix(LivingKit.rgb(0x12151C), greyDay, d)
        // Même sous les nuages, l'aube réchauffe un peu le gris.
        grey = LivingKit.mix(grey, LivingKit.rgb(0xC9A08C), golden * 0.25)
        top = LivingKit.mix(top, grey * 0.85, cover)
        low = LivingKit.mix(low, grey, cover)
        if simd_distance(top, skyTop) > 0.004 || simd_distance(low, skyLow) > 0.004 {
            skyTop = top
            skyLow = low
            skyLayer.paint.diffuse.contents = WeatherWindow.drawSky(top: top, low: low)
        }

        // Les étoiles, puis le soleil ou la lune. Ni l'un ni l'autre au crépuscule : ils sont sous l'horizon.
        let clearing: Float = LivingKit.clamp(1 - cover * 1.4)
        show(starLayer, LivingKit.clamp((0.42 - d) / 0.3) * clearing * (1 - 0.6 * far))
        if d >= 0.5 {
            let alpha: Float = LivingKit.clamp((d - 0.55) / 0.25) * clearing
            if alpha > 0.01, orbKind != 1 {
                orbKind = 1
                orbLayer.paint.diffuse.contents = WeatherWindow.sunImage
            }
            show(orbLayer, orbKind == 1 ? alpha : 0)
        } else {
            let alpha: Float = LivingKit.clamp((0.45 - d) / 0.25) * clearing
            let step: Int = WeatherWindow.moonStep(ClockSource.frozen ?? Date())
            if alpha > 0.01, orbKind != 100 + step {
                orbKind = 100 + step
                orbLayer.paint.diffuse.contents = WeatherWindow.drawMoon(step: step)
            }
            show(orbLayer, orbKind >= 100 ? alpha : 0)
        }

        // Les nuages prennent la couleur de l'heure : blancs le jour, rosés à l'aube, bleu sombre la nuit.
        var cloud: SIMD3<Float> = LivingKit.mix(LivingKit.rgb(0x2A3352), LivingKit.rgb(0xFFFFFF), d)
        cloud = LivingKit.mix(cloud, LivingKit.rgb(0xFFC4A0), golden * 0.7)
        cloud = cloud * shade
        farLayer.paint.multiply.contents = LivingKit.color(cloud)
        nearLayer.paint.multiply.contents = LivingKit.color(cloud * 0.9)
        show(farLayer, far)
        show(nearLayer, near)

        // Ce qui tombe
        switch now {
        case .rain, .storm:
            if fallKind != 1 {
                fallKind = 1
                fallLayer.paint.diffuse.contents = WeatherWindow.rainImage
                fallLayer.span = Vec2(0.21, 0.42)
                // Les traits penchent : la pluie file le long de leur pente.
                fallLayer.speed = Vec2(0.38, -1.6)
            }
            show(fallLayer, now == .storm ? 0.95 : 0.8)
        case .snow:
            if fallKind != 2 {
                fallKind = 2
                fallLayer.paint.diffuse.contents = WeatherWindow.snowImage
                fallLayer.span = Vec2(0.4, 0.4)
                fallLayer.speed = Vec2(0, -0.11)
            }
            show(fallLayer, 0.95)
        case .clear, .partlyCloudy, .cloudy, .fog:
            fallLayer.node.isHidden = true
        }
        drops.isHidden = !(now == .rain || now == .storm)

        // Le voile
        switch now {
        case .fog:
            let mist: SIMD3<Float> = LivingKit.mix(LivingKit.rgb(0x1A1E26), LivingKit.rgb(0xDCE1E6), d)
            veilPaint.diffuse.contents = LivingKit.color(mist)
            veilPaint.transparency = 0.62
            veil.isHidden = false
        case .storm:
            veilPaint.diffuse.contents = UIColor(hex: 0xEAF0FF)
            veilPaint.transparency = 0
            veil.isHidden = false
        case .clear, .partlyCloudy, .cloudy, .rain, .snow:
            veil.isHidden = true
        }
        stormy = now == .storm
        flash = 0

        // La lueur qui tombe dans la pièce : de la couleur du ciel, plus forte le jour, presque rien la nuit.
        let glow: SIMD3<Float> = LivingKit.mix(low, top, 0.3)
        let peak: Float = max(0.05, max(glow.x, max(glow.y, glow.z)))
        let tint: SIMD3<Float> = LivingKit.mix(glow / peak, SIMD3<Float>(1, 1, 1), 0.25)
        lamp.light?.color = LivingKit.color(tint)
        let level: Float = (0.1 + 0.9 * d) * (1 - 0.5 * cover)
        lampBase = 50 + 270 * level
        lamp.light?.intensity = CGFloat(lampBase * roomDim)

        // L'étiquette
        if showTemperature, let sky {
            let text: String = sky.temperatureText(degrees)
            if text != tagText {
                tagText = text
                tagPaint.diffuse.contents = WeatherWindow.drawTag(text)
            }
            tag.isHidden = false
        } else {
            tag.isHidden = true
        }
    }

    /// Où en est la lune, en vingt-quatrièmes de lunaison (0 : nouvelle lune, 12 : pleine lune).
    private static func moonStep(_ date: Date) -> Int {
        // Une lunaison dure 29,53 jours. Nouvelle lune de référence : le 6 janvier 2000 à 18 h 14 (temps universel).
        let days: Double = (date.timeIntervalSince1970 - 947_182_440) / 86_400
        let turns: Double = days / 29.530588853
        let phase: Double = turns - turns.rounded(.down)
        return max(0, min(23, Int(phase * 24)))
    }

    // MARK: Les images

    private static func drawSky(top: SIMD3<Float>, low: SIMD3<Float>) -> UIImage {
        Paint.draw(width: 4, height: 128) { c, size in
            LivingKit.fade(c, in: CGRect(origin: .zero, size: size), top: LivingKit.color(top), bottom: LivingKit.color(low))
        }
    }

    /// Un semis d'étoiles qui se répète sans raccord visible : aucune ne touche le bord.
    private static func drawStars() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            var dice = LivingKit.Dice(seed: 5)
            for i in 0..<64 {
                let x: CGFloat = 5 + dice.next() * (size.width - 10)
                let y: CGFloat = 5 + dice.next() * (size.height - 10)
                // Quelques étoiles plus grosses, un peu bleutées ou dorées.
                let big: Bool = i % 9 == 0
                let chance: CGFloat = dice.next()
                let glint: CGFloat = dice.next()
                var radius: CGFloat = 1.1 + chance * 1.2
                var alpha: CGFloat = 0.55 + glint * 0.45
                if big {
                    radius = 2.6 + chance * 1.4
                    alpha = 1
                }
                let hue: CGFloat = dice.next()
                let red: CGFloat = hue > 0.7 ? 1 : 0.86
                let blue: CGFloat = hue < 0.3 ? 1 : 0.88
                let color = UIColor(red: red, green: 0.92, blue: blue, alpha: alpha)
                LivingKit.softDot(c, at: CGPoint(x: x, y: y), radius: radius, color: color, core: 0.3)
            }
        }
    }

    /// Le soleil : un disque clair dans un grand halo.
    private static func drawSun() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            LivingKit.softDot(c, at: middle, radius: size.width * 0.46, color: UIColor(red: 1, green: 0.96, blue: 0.78, alpha: 0.32))
            LivingKit.softDot(c, at: middle, radius: size.width * 0.2, color: UIColor(red: 1, green: 0.97, blue: 0.82, alpha: 0.6))
            LivingKit.softDot(c, at: middle, radius: size.width * 0.075, color: UIColor(red: 1, green: 0.99, blue: 0.9, alpha: 1), core: 0.82)
        }
    }

    /// La lune, à la phase voulue (vue de l'hémisphère nord : le croissant grandit par la droite).
    private static func drawMoon(step: Int) -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            let phase: Double = (Double(step) + 0.5) / 24
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius: CGFloat = size.width * 0.075
            let lit = UIColor(red: 0.97, green: 0.96, blue: 0.88, alpha: 1)
            let dark = UIColor(red: 0.09, green: 0.12, blue: 0.22, alpha: 1)
            // Le halo, d'autant plus fort que la lune est pleine.
            let full: CGFloat = CGFloat(0.5 - 0.5 * cos(phase * 2 * .pi))
            LivingKit.softDot(c, at: middle, radius: size.width * 0.3, color: UIColor(red: 0.8, green: 0.86, blue: 1, alpha: 0.05 + 0.2 * full))

            let disc = CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)
            c.saveGState()
            c.addEllipse(in: disc)
            c.clip()
            c.setFillColor(dark.cgColor)
            c.fill(disc)
            // La moitié éclairée, puis l'ellipse du terminateur qui la creuse (croissant) ou la complète (gibbeuse).
            let waxing: Bool = phase < 0.5
            let halfLeft: CGFloat = waxing ? middle.x : middle.x - radius
            let half = CGRect(x: halfLeft, y: middle.y - radius, width: radius, height: radius * 2)
            c.setFillColor(lit.cgColor)
            c.fill(half)
            let bulge: CGFloat = radius * CGFloat(abs(cos(phase * 2 * .pi)))
            let gibbous: Bool = phase > 0.25 && phase < 0.75
            c.setFillColor(gibbous ? lit.cgColor : dark.cgColor)
            c.fillEllipse(in: CGRect(x: middle.x - bulge, y: middle.y - radius, width: bulge * 2, height: radius * 2))
            c.restoreGState()
        }
    }

    /// Des nuages faits de boules fondues, qui se raccordent d'un bord à l'autre de l'image.
    private static func drawClouds(count: Int, size: CGFloat, seed: UInt64) -> UIImage {
        Paint.draw(width: 512, height: 256, opaque: false) { c, canvas in
            var dice = LivingKit.Dice(seed: seed)
            let white = UIColor(white: 1, alpha: 0.5)
            let acrossShifts: [CGFloat] = [-canvas.width, 0, canvas.width]
            let downShifts: [CGFloat] = [-canvas.height, 0, canvas.height]
            for _ in 0..<count {
                let cx: CGFloat = dice.next() * canvas.width
                let cy: CGFloat = dice.next() * canvas.height
                let spread: CGFloat = size * (0.8 + dice.next() * 0.8)
                let puffs: Int = 5 + Int(dice.next() * 4)
                for _ in 0..<puffs {
                    let x: CGFloat = cx + (dice.next() - 0.5) * spread * 2.4
                    let y: CGFloat = cy + (dice.next() - 0.5) * spread * 0.5
                    let radius: CGFloat = spread * (0.45 + dice.next() * 0.45)
                    for across in acrossShifts {
                        for down in downShifts {
                            let p = CGPoint(x: x + across, y: y + down)
                            if p.x + radius < 0 || p.x - radius > canvas.width { continue }
                            if p.y + radius < 0 || p.y - radius > canvas.height { continue }
                            LivingKit.softDot(c, at: p, radius: radius, color: white, core: 0.35)
                        }
                    }
                }
            }
        }
    }

    /// La pluie : des traits penchés, qui se raccordent en haut et en bas.
    private static func drawRain() -> UIImage {
        Paint.draw(width: 128, height: 256, opaque: false) { c, size in
            var dice = LivingKit.Dice(seed: 3)
            c.setLineCap(.round)
            let acrossShifts: [CGFloat] = [-size.width, 0, size.width]
            let downShifts: [CGFloat] = [-size.height, 0, size.height]
            for _ in 0..<22 {
                let x: CGFloat = dice.next() * size.width
                let y: CGFloat = dice.next() * size.height
                let length: CGFloat = 22 + dice.next() * 26
                let alpha: CGFloat = 0.3 + dice.next() * 0.4
                c.setStrokeColor(UIColor(red: 0.86, green: 0.92, blue: 1, alpha: alpha).cgColor)
                c.setLineWidth(1.2 + dice.next() * 0.9)
                for across in acrossShifts {
                    for down in downShifts {
                        c.move(to: CGPoint(x: x + across, y: y + down))
                        c.addLine(to: CGPoint(x: x + across - length * 0.12, y: y + down + length))
                    }
                }
                c.strokePath()
            }
        }
    }

    /// La neige : des flocons flous de toutes tailles.
    private static func drawSnow() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            var dice = LivingKit.Dice(seed: 17)
            let acrossShifts: [CGFloat] = [-size.width, 0, size.width]
            let downShifts: [CGFloat] = [-size.height, 0, size.height]
            for _ in 0..<44 {
                let x: CGFloat = dice.next() * size.width
                let y: CGFloat = dice.next() * size.height
                let radius: CGFloat = 1.8 + dice.next() * 4
                let color = UIColor(white: 1, alpha: 0.6 + dice.next() * 0.4)
                for across in acrossShifts {
                    for down in downShifts {
                        let p = CGPoint(x: x + across, y: y + down)
                        if p.x + radius < 0 || p.x - radius > size.width { continue }
                        if p.y + radius < 0 || p.y - radius > size.height { continue }
                        LivingKit.softDot(c, at: p, radius: radius, color: color, core: 0.4)
                    }
                }
            }
        }
    }

    /// Les gouttes restées sur la vitre, et deux ou trois coulures.
    private static func drawDrops() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            var dice = LivingKit.Dice(seed: 41)
            for _ in 0..<30 {
                let x: CGFloat = 10 + dice.next() * (size.width - 20)
                let y: CGFloat = 10 + dice.next() * (size.height - 24)
                let w: CGFloat = 3 + dice.next() * 5
                let h: CGFloat = w * (1.15 + dice.next() * 0.5)
                let drop = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                c.setFillColor(UIColor(white: 1, alpha: 0.10).cgColor)
                c.fillEllipse(in: drop)
                c.setStrokeColor(UIColor(white: 1, alpha: 0.32).cgColor)
                c.setLineWidth(0.8)
                c.strokeEllipse(in: drop)
                // Le reflet, en haut à gauche de la goutte
                c.setFillColor(UIColor(white: 1, alpha: 0.8).cgColor)
                c.fillEllipse(in: CGRect(x: x - w * 0.28, y: y - h * 0.3, width: w * 0.28, height: w * 0.28))
            }
            c.setLineCap(.round)
            for _ in 0..<3 {
                let x: CGFloat = 20 + dice.next() * (size.width - 40)
                let y: CGFloat = 12 + dice.next() * size.height * 0.4
                let length: CGFloat = 30 + dice.next() * 60
                c.setStrokeColor(UIColor(white: 1, alpha: 0.16).cgColor)
                c.setLineWidth(1.6)
                c.move(to: CGPoint(x: x, y: y))
                c.addLine(to: CGPoint(x: x + 1.5, y: y + length))
                c.strokePath()
            }
        }
    }

    /// L'étiquette de la température : un petit carton bordé de rouge.
    private static func drawTag(_ text: String) -> UIImage {
        Paint.draw(width: 180, height: 92) { c, size in
            c.setFillColor(UIColor(hex: 0xFBF6EA).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setStrokeColor(UIColor(hex: 0xC2553A).cgColor)
            c.setLineWidth(6)
            c.stroke(CGRect(x: 5, y: 5, width: size.width - 10, height: size.height - 10))
            let line: NSAttributedString = LivingKit.line(text, font: "AvenirNext-Heavy", size: 58, color: UIColor(hex: 0x2A2F3A),
                                                          width: size.width - 30)
            let box: CGSize = line.size()
            line.draw(at: CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2))
        }
    }
}

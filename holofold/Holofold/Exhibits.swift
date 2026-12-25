import SceneKit
import UIKit
import simd

// MARK: - Les objets exposés
//
// Chaque objet est construit dans un repère où il mesure 1 de haut, posé sur y = 0, et tient dans un cylindre de
// rayon 0,42. La scène le met ensuite à la bonne taille (en mètres) et à sa place. Presque tout est fait de formes
// simples ; seuls les deux dinosaures animés viennent de fichiers embarqués (voir Dinosaurs.swift).

final class Exhibit {
    let node = SCNNode()
    /// La couleur de la lumière que l'objet répand autour de lui : les néons de la pièce la reprennent.
    var accent = UIColor(hex: 0x7AD7FF)
    /// Appelé à chaque image avec le temps écoulé depuis que l'objet est exposé, en secondes. Ne dépend que du
    /// temps : deux exemplaires du même objet (le vrai et son reflet) bougent donc exactement ensemble.
    var animate: ((Float) -> Void)?
    /// La taille réelle de l'objet au carré. Une lampe éclaire en raison inverse du carré de la distance : dans une
    /// scène de quelques centimètres, il lui faut des milliers de fois moins de puissance que dans une pièce.
    var gain: Float = 0.0025
    /// Vrai : l'objet ne tourne pas sur lui-même (la grille de réglage, la scène de test).
    var still = false
    /// Vrai : l'objet est le tunnel lumineux, que la pièce creuse derrière la moitié relevée (voir Tunnel.swift).
    var tunnel = false
    /// Vrai : une fois l'objet appelé, l'anneau et ses faisceaux s'effacent (les monuments en paillettes, que leurs
    /// traits de lumière brouilleraient). Avant, l'anneau reste là : c'est lui qu'on touche pour appeler l'objet.
    var bare = false
    /// Jusqu'où l'objet s'avance vers le spectateur depuis son origine, en hauteurs d'objet.
    var reach: Float = 0.5
    /// Vrai : l'objet ne fait aucun bruit. Un reflet se tait toujours : seul le vrai objet se fait entendre.
    var silent = false
    /// Le rayon du socle qu'il lui faut, en hauteurs d'objet. Le reflet vit sous le dessus du socle : un objet
    /// plus large que son socle laisserait dépasser son reflet sur les côtés.
    var spread: Float = Exhibit.footprint
    /// Le rayon du socle ordinaire.
    static let footprint: Float = 0.52
    /// La hauteur du milieu de l'objet, en hauteurs d'objet. Dans le coin, c'est ce point qui est amené sur le
    /// pli : l'objet est alors à cheval sur les deux moitiés de l'écran. Un animal bas a son milieu plus bas.
    var middle: Float = Layout.cornerPivot
    /// Le rayon de ses appuis au sol, en hauteurs d'objet : ils restent sur la moitié à plat.
    var stance: Float = Layout.cornerStance

    /// Règle une lampe de l'objet. `unit` : sa puissance si l'objet mesurait un mètre de haut.
    func power(_ light: SCNLight, _ unit: Float) {
        light.intensity = CGFloat(unit * gain)
    }

    /// Le reflet dans le sol : le même objet, sans lumière, sans ombre et sans bruit.
    func asReflection() -> Exhibit {
        silent = true
        node.enumerateHierarchy { child, _ in
            child.light = nil
            child.castsShadow = false
        }
        node.castsShadow = false
        return self
    }
}

/// Les fêtes de fin d'année. Du 1er décembre au 6 janvier, le premier toucher après l'ouverture de l'app ne fait
/// pas apparaître l'objet habituel mais le sapin, avec des vœux : une surprise, une fois par ouverture.
enum Festive {
    static func inSeason(_ date: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        return month == 12 || (month == 1 && day <= 6)
    }
}

/// Les rayons de la galerie : ses onglets.
enum Shelf: String, CaseIterable, Identifiable {
    case featured, objects, space, scenes

    var id: String { rawValue }

    var name: String {
        switch self {
        case .featured: return T("À la une", "Featured")
        case .objects: return T("Objets", "Objects")
        case .space: return T("Espace", "Space")
        case .scenes: return T("Expériences", "Experiences")
        }
    }
}

struct ExhibitInfo: Identifiable, Equatable {
    let id: String
    let symbol: String
    let name: String
}

enum Gallery {
    static let imported = "model"
    static let grid = "grid"

    /// Le premier objet montré.
    static let first = "earth"
    /// Le sapin des fêtes : c'est lui que projette la surprise de fin d'année (voir `Festive`).
    static let festive = "festive"
    /// Les objets offerts. Les autres, et l'importation de modèles 3D, viennent avec Fold Holo Pro (voir Shop.swift).
    static let free: Set<String> = [first, festive, SpaceRun.id, Tunnel.id, Monuments.id, Mirror.id, TestCube.id, CardPack.id, Twist.id,
                                    "simfan", "simclock"]

    /// Cet objet est-il offert ? La mire de réglage n'est pas un objet à vendre.
    static func isFree(_ id: String) -> Bool { free.contains(id) || id == grid }
    /// La hauteur à laquelle flotte le centre d'un astre, en hauteurs d'objet : à peu près celle du pli.
    static let afloat: Float = 0.5

    static var all: [ExhibitInfo] {
        let opening = [
            ExhibitInfo(id: "earth", symbol: "globe.europe.africa.fill", name: T("Terre", "Earth")),
            ExhibitInfo(id: Mirror.id, symbol: "face.smiling", name: T("Miroir holographique", "Holo mirror")),
            ExhibitInfo(id: CardPack.id, symbol: "rectangle.stack.fill", name: T("Pochette surprise", "Card pack")),
            ExhibitInfo(id: Twist.id, symbol: "square.grid.3x3.fill", name: T("Cube casse-tête", "Puzzle cube")),
            ExhibitInfo(id: Monuments.id, symbol: "building.columns.fill", name: T("Monuments dorés", "Golden landmarks")),
            ExhibitInfo(id: Tunnel.id, symbol: "square.stack.3d.down.right", name: T("Tunnel lumineux", "Light tunnel")),
            ExhibitInfo(id: SpaceRun.id, symbol: "scope", name: T("Bataille spatiale", "Space battle")),
            ExhibitInfo(id: festive, symbol: "gift.fill", name: T("Sapin de Noël", "Christmas tree")),
        ]
        // Les objets de NVIDIA SimReady (voir SimReady.swift) : de vrais objets, avec leurs matières.
        let objects = SimReady.items.map { ExhibitInfo(id: $0.id, symbol: $0.symbol, name: T($0.french, $0.english)) }
        return opening + objects + [
            ExhibitInfo(id: "holo", symbol: "sparkles", name: T("Hologramme", "Hologram")),
            ExhibitInfo(id: Robot.id, symbol: "cpu", name: T("Robot", "Robot")),
            ExhibitInfo(id: Chart.id, symbol: "chart.line.uptrend.xyaxis", name: T("Courbes en relief", "3D chart")),
            ExhibitInfo(id: "moon", symbol: "moon.fill", name: T("Lune", "Moon")),
            ExhibitInfo(id: "planet", symbol: "moon.stars.fill", name: T("Saturne", "Saturn")),
            ExhibitInfo(id: "jupiter", symbol: "hurricane", name: T("Jupiter", "Jupiter")),
            ExhibitInfo(id: "mars", symbol: "mountain.2.fill", name: T("Mars", "Mars")),
            ExhibitInfo(id: "trex", symbol: "pawprint.fill", name: T("T-Rex", "T-Rex")),
            ExhibitInfo(id: "diplodocus", symbol: "lizard.fill", name: T("Diplodocus", "Diplodocus")),
            ExhibitInfo(id: "rocket", symbol: "airplane.departure", name: T("Fusée", "Rocket")),
            ExhibitInfo(id: "lighthouse", symbol: "light.beacon.max.fill", name: T("Phare", "Lighthouse")),
            ExhibitInfo(id: "gyro", symbol: "gyroscope", name: T("Astrolabe", "Astrolabe")),
            ExhibitInfo(id: "crystal", symbol: "diamond.fill", name: T("Cristaux", "Crystals")),
            ExhibitInfo(id: "bonsai", symbol: "tree.fill", name: T("Bonsaï", "Bonsai")),
            ExhibitInfo(id: TestCube.id, symbol: "cube.transparent", name: T("Cube de test", "Test cube")),
        ]
    }

    private static let inSpace: Set<String> = ["earth", "moon", "planet", "jupiter", "mars", "rocket", SpaceRun.id]
    private static let amongObjects: Set<String> = ["lighthouse", "gyro", "crystal", "bonsai", festive]

    /// Le rayon où l'objet est rangé. « À la une » n'est pas un rangement : c'est un choix parmi les autres rayons.
    static func shelf(of id: String) -> Shelf {
        if inSpace.contains(id) { return .space }
        if amongObjects.contains(id) || SimReady.isOne(id) || id == imported { return .objects }
        return .scenes
    }

    /// Les objets d'un rayon, dans l'ordre de la galerie. « À la une » : ceux qui sont offerts, sauf le cube de
    /// test, qui est un instrument.
    static func items(on shelf: Shelf) -> [ExhibitInfo] {
        if shelf == .featured { return all.filter { free.contains($0.id) && $0.id != TestCube.id } }
        return all.filter { Gallery.shelf(of: $0.id) == shelf }
    }

    /// Où est rangé le modèle 3D choisi par le spectateur.
    static var modelURL: URL { ModelLoader.url }

    static var hasModel: Bool { ModelLoader.exists }

    static func build(_ id: String) -> Exhibit {
        switch id {
        case "earth": return earth()
        case "moon": return moon()
        case "mars": return mars()
        case "jupiter": return jupiter()
        case "holo": return holo()
        case "gyro": return gyro()
        case "lighthouse": return lighthouse()
        case "crystal": return crystal()
        case "rocket": return rocket()
        case "bonsai": return bonsai()
        case festive: return festiveTree()
        case SpaceRun.id: return SpaceRun.exhibit()
        case Tunnel.id: return Tunnel.exhibit()
        case Monuments.id: return Monuments.exhibit()
        case Mirror.id: return Mirror.exhibit()
        case CardPack.id: return CardPack.exhibit()
        case Twist.id: return Twist.exhibit()
        case Robot.id: return Robot.exhibit()
        case Chart.id: return Chart.exhibit()
        case TestCube.id: return TestCube.exhibit()
        case "trex", "diplodocus": return Dinosaur.exhibit(id) ?? planet()
        case _ where SimReady.isOne(id): return SimReady.exhibit(id) ?? planet()
        case grid: return testGrid()
        case DepthScene.id: return DepthScene.build()
        case imported: return model() ?? planet()
        default: return planet()
        }
    }

    // MARK: Astres

    /// Un astre : une sphère habillée de sa carte, penchée sur son axe, qui flotte à la hauteur du pli. Les cartes
    /// viennent de relevés du domaine public (NASA, USGS). `bands` : les couleurs d'une carte de secours, dessinée
    /// sur place, si le fichier manquait.
    private static func globe(_ map: String, bands: [UInt32], radius: CGFloat, lean: Float, rough: Double, accent: UInt32)
        -> (exhibit: Exhibit, float: SCNNode, axis: SCNNode, body: SCNNode) {
        let e = Exhibit()
        e.accent = UIColor(hex: accent)
        let float = SCNNode()
        float.simdPosition = SIMD3<Float>(0, afloat, 0)
        e.node.addChildNode(float)
        let axis = SCNNode()
        axis.eulerAngles = SCNVector3(0, 0, lean)
        float.addChildNode(axis)
        let sphere = SCNSphere(radius: radius)
        sphere.segmentCount = 96
        let skin = Mat.solid(0xFFFFFF, rough: rough)
        skin.diffuse.contents = Tex.map(map) ?? Tex.bands(bands, seed: 7)
        skin.diffuse.mipFilter = .linear
        let body = part(sphere, skin, in: axis)
        return (e, float, axis, body)
    }

    /// Une petite lune sans carte : une boule mate d'une seule couleur.
    private static func pebble(_ radius: CGFloat, _ hex: UInt32, in parent: SCNNode) -> SCNNode {
        let ball = SCNSphere(radius: radius)
        ball.segmentCount = 24
        return part(ball, Mat.solid(hex, rough: 0.9), in: parent)
    }

    private static func earth() -> Exhibit {
        let g = globe("astre-terre", bands: [0x1F4E8C, 0x2E6FB0, 0x3F8F5A, 0xD9D2B8, 0x245C9E], radius: 0.30, lean: 0.409,
                      rough: 0.72, accent: 0x6FB7FF)
        let e = g.exhibit, float = g.float, body = g.body
        e.reach = 0.54

        // L'atmosphère : un liseré bleu sur le bord du disque, là où le regard rase la sphère.
        let air = SCNSphere(radius: 0.307)
        air.segmentCount = 72
        let veil = part(air, Mat.halo(0x4FA8FF, edge: 3), in: g.axis)
        veil.castsShadow = false
        veil.renderingOrder = 5

        // La Lune, à sa vraie taille par rapport à la Terre. Pas à sa vraie distance : trente fois le diamètre
        // de la Terre, elle sortirait de l'écran.
        let orbit = SCNNode()
        orbit.eulerAngles = SCNVector3(0.09, 0, 0)
        float.addChildNode(orbit)
        let rock = SCNSphere(radius: 0.082)
        rock.segmentCount = 48
        let dust = Mat.solid(0xFFFFFF, rough: 0.95)
        dust.diffuse.contents = Tex.map("astre-lune") ?? UIColor(hex: 0xBFC3CA)
        dust.diffuse.mipFilter = .linear
        let companion = part(rock, dust, in: orbit)

        e.animate = { t in
            float.simdPosition = SIMD3<Float>(0, afloat + 0.014 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.3
            let a = t * 0.42 + 0.9
            companion.simdPosition = SIMD3<Float>(sin(a) * 0.43, 0, cos(a) * 0.43)
            // Elle montre toujours la même face à la Terre.
            companion.eulerAngles.y = a
        }
        return e
    }

    private static func moon() -> Exhibit {
        let g = globe("astre-lune", bands: [0xBFC3CA, 0xA9ADB5, 0x8E929A, 0xCFD3DA], radius: 0.36, lean: 0.117,
                      rough: 0.95, accent: 0xCFD3DA)
        let float = g.float, body = g.body
        g.exhibit.animate = { t in
            float.simdPosition = SIMD3<Float>(0, afloat + 0.014 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.22
        }
        return g.exhibit
    }

    private static func mars() -> Exhibit {
        let g = globe("astre-mars", bands: [0xC1673F, 0xA9512E, 0xD98A5A, 0x8E4426, 0xE2A070], radius: 0.33, lean: 0.44,
                      rough: 0.9, accent: 0xFF9A6B)
        let float = g.float, body = g.body
        // Ses deux lunes, Phobos et Déimos : deux cailloux, grossis pour rester visibles.
        let phobos = pebble(0.016, 0x8A8078, in: float), deimos = pebble(0.012, 0x9A9088, in: float)
        g.exhibit.animate = { t in
            float.simdPosition = SIMD3<Float>(0, afloat + 0.014 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.3
            let a = t * 1.1, b = t * 0.5 + 2
            phobos.simdPosition = SIMD3<Float>(sin(a) * 0.40, 0.02 * sin(a), cos(a) * 0.40)
            deimos.simdPosition = SIMD3<Float>(sin(b) * 0.48, -0.03 * sin(b), cos(b) * 0.48)
        }
        return g.exhibit
    }

    private static func jupiter() -> Exhibit {
        let g = globe("astre-jupiter", bands: [0xD8C3A5, 0xB98A62, 0xE6D7BF, 0xA8744F, 0xCDB08C], radius: 0.36, lean: 0.054,
                      rough: 0.7, accent: 0xFFC98A)
        let float = g.float, body = g.body
        g.exhibit.reach = 0.54
        // Jupiter tourne si vite qu'il est aplati aux pôles.
        body.scale = SCNVector3(1, 0.935, 1)
        // Ses quatre grandes lunes : Io, Europe, Ganymède, Callisto.
        let moons: [(node: SCNNode, orbit: Float, pace: Float, start: Float)] = [
            (pebble(0.016, 0xE8D27A, in: float), 0.41, 1.3, 0.3),
            (pebble(0.014, 0xD9CDB8, in: float), 0.44, 0.9, 2.1),
            (pebble(0.022, 0x9C8F80, in: float), 0.47, 0.6, 4.0),
            (pebble(0.020, 0x6E6358, in: float), 0.50, 0.4, 5.2),
        ]
        g.exhibit.animate = { t in
            float.simdPosition = SIMD3<Float>(0, afloat + 0.014 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.5
            for moon in moons {
                let a = t * moon.pace + moon.start
                moon.node.simdPosition = SIMD3<Float>(sin(a) * moon.orbit, 0, cos(a) * moon.orbit)
            }
        }
        return g.exhibit
    }

    // MARK: Hologramme

    /// Un petit robot, personnage maison, projeté par un socle : bleu, translucide, strié de lignes qui défilent,
    /// avec un liseré clair sur ses bords. Il salue de la main, cligne des yeux et grésille de temps en temps.
    private static func holo() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: Tex.holoBlue)
        let glow = Mat.glow(e.accent, power: 2.6)

        // Le projecteur : un disque sombre, un anneau et une lentille qui éclairent.
        part(SCNCylinder(radius: 0.2, height: 0.03), Mat.solid(0x14171C, rough: 0.35, metal: 1), at: SIMD3<Float>(0, 0.015, 0), in: e.node)
        let hoop = SCNTorus(ringRadius: 0.155, pipeRadius: 0.008)
        hoop.ringSegmentCount = 72
        part(hoop, glow, at: SIMD3<Float>(0, 0.031, 0), in: e.node).castsShadow = false
        part(SCNCylinder(radius: 0.06, height: 0.006), glow, at: SIMD3<Float>(0, 0.032, 0), in: e.node).castsShadow = false

        // Le faisceau : un entonnoir de lumière très pâle, du socle vers le haut.
        let beam = part(Shape.funnel(bottom: 0.06, top: 0.36, height: 0.9), Mat.light(Tex.beam, power: 0.3),
                        at: SIMD3<Float>(0, 0.036, 0), in: e.node)

        // Le personnage. Chaque pièce a ses lignes, au même pas : leur nombre suit la hauteur de la pièce.
        let figure = SCNNode()
        e.node.addChildNode(figure)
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
            sphere.segmentCount = 48
            return sphere
        }

        // La tête : une grosse boule un peu aplatie, deux oreilles rondes, une antenne.
        let head = SCNNode()
        head.simdPosition = SIMD3<Float>(0, 0.74, 0)
        figure.addChildNode(head)
        ghost(ball(0.15), tall: 0.28, in: head).scale = SCNVector3(1.12, 0.92, 1)
        for side in [-1, 1] as [Float] {
            ghost(SCNCylinder(radius: 0.045, height: 0.03), tall: 0.09, at: SIMD3<Float>(side * 0.172, 0, 0), in: head)
                .eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        }
        ghost(SCNCylinder(radius: 0.008, height: 0.09), tall: 0.09, at: SIMD3<Float>(0, 0.175, 0), in: head)
        let tip = part(ball(0.022), glow, at: SIMD3<Float>(0, 0.228, 0), in: head)
        // Les yeux : deux pastilles pleines de lumière, sur le devant.
        var eyes: [SCNNode] = []
        for side in [-1, 1] as [Float] {
            let lid = SCNNode()
            lid.simdPosition = SIMD3<Float>(side * 0.062, 0.012, 0.14)
            head.addChildNode(lid)
            part(SCNCylinder(radius: 0.032, height: 0.012), glow, in: lid).eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            eyes.append(lid)
        }

        // Le corps : un cou, un torse en gélule, un losange sur la poitrine, deux jambes et deux pieds.
        ghost(SCNCylinder(radius: 0.04, height: 0.05), tall: 0.05, at: SIMD3<Float>(0, 0.59, 0), in: figure)
        ghost(SCNCapsule(capRadius: 0.115, height: 0.31), tall: 0.31, at: SIMD3<Float>(0, 0.43, 0), in: figure)
        part(SCNBox(width: 0.045, height: 0.045, length: 0.008, chamferRadius: 0), glow, at: SIMD3<Float>(0, 0.47, 0.113), in: figure)
            .eulerAngles = SCNVector3(0, 0, Float.pi / 4)
        for side in [-1, 1] as [Float] {
            ghost(SCNCapsule(capRadius: 0.042, height: 0.2), tall: 0.2, at: SIMD3<Float>(side * 0.062, 0.2, 0), in: figure)
            ghost(ball(0.055), tall: 0.06, at: SIMD3<Float>(side * 0.062, 0.115, 0.02), in: figure).scale = SCNVector3(1, 0.5, 1.4)
        }

        // Les bras pendent de l'épaule ; celui de droite est levé et salue.
        func arm(_ side: Float) -> SCNNode {
            let shoulder = SCNNode()
            shoulder.simdPosition = SIMD3<Float>(side * 0.14, 0.535, 0)
            figure.addChildNode(shoulder)
            ghost(SCNCapsule(capRadius: 0.034, height: 0.21), tall: 0.21, at: SIMD3<Float>(0, -0.095, 0), in: shoulder)
            ghost(ball(0.042), tall: 0.084, at: SIMD3<Float>(0, -0.215, 0), in: shoulder)
            return shoulder
        }
        let resting = arm(1), waving = arm(-1)
        resting.eulerAngles = SCNVector3(0, 0, 0.3)

        // Un hologramme ne porte pas d'ombre, et il se dessine après tout ce qui est plein.
        for piece in [figure, beam] {
            piece.enumerateHierarchy { child, _ in
                child.castsShadow = false
                child.renderingOrder = 5
            }
        }

        let lined = skins
        e.animate = { t in
            // Les lignes défilent, toutes du même pas.
            let shift = (t * 0.9).truncatingRemainder(dividingBy: 1)
            for item in lined {
                var slide = SCNMatrix4MakeScale(1, item.rows, 1)
                slide.m42 = shift
                item.skin.emission.contentsTransform = slide
            }
            // Il flotte, penche la tête, salue.
            let glitch = t.truncatingRemainder(dividingBy: 5.3) < 0.09
            figure.simdPosition = SIMD3<Float>(glitch ? 0.012 * sin(t * 190) : 0, 0.012 * sin(t * 1.6), 0)
            figure.opacity = glitch ? 0.55 : CGFloat(0.93 + 0.07 * sin(t * 37) * sin(t * 5.3))
            head.eulerAngles = SCNVector3(0, 0.25 * sin(t * 0.7), 0.08 * sin(t * 1.1))
            waving.eulerAngles = SCNVector3(0, 0, -(2.45 + 0.35 * sin(t * 5)))
            // Un clignement des yeux de temps en temps ; la pointe de l'antenne bat.
            let open: Float = t.truncatingRemainder(dividingBy: 3.4) < 0.12 ? 0.15 : 1
            for eye in eyes { eye.scale = SCNVector3(1, open, 1) }
            tip.opacity = CGFloat(0.6 + 0.4 * sin(t * 3))
        }
        return e
    }

    // MARK: Saturne

    private static func planet() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFB36B)
        let float = SCNNode()
        e.node.addChildNode(float)
        let tilt = SCNNode()
        tilt.eulerAngles = SCNVector3(0.32, 0, 0.22)
        float.addChildNode(tilt)

        let globe = SCNSphere(radius: 0.24)
        globe.segmentCount = 72
        let skin = Mat.solid(0xFFFFFF, rough: 0.62)
        skin.diffuse.contents = Tex.bands([0xE8C28A, 0xD9A066, 0xF2DDB0, 0xC98850, 0xEFD0A0, 0xB9744A], seed: 11)
        let body = part(globe, skin, in: tilt)

        // Les anneaux : trois couronnes plates, un peu transparentes.
        for (inner, outer, hex, alpha) in [(0.30, 0.345, 0x9A8A70, 0.9), (0.355, 0.42, 0xB8A888, 0.8), (0.43, 0.47, 0x7D6F5A, 0.6)] as [(Double, Double, UInt32, Double)] {
            let ring = SCNTube(innerRadius: inner, outerRadius: outer, height: 0.003)
            ring.radialSegmentCount = 96
            let m = Mat.solid(hex, rough: 1)
            m.transparency = alpha
            m.isDoubleSided = true
            part(ring, m, in: tilt)
        }

        // Deux lunes : elles passent devant puis derrière la planète, c'est ce qui donne le plus de relief.
        let moonA = part(SCNSphere(radius: 0.042), Mat.solid(0xCFD3DA, rough: 0.9), in: float)
        let moonB = part(SCNSphere(radius: 0.028), Mat.solid(0x9FC4E8, rough: 0.7, glow: 0x3A6FA8, glowPower: 0.4), in: float)

        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, 0, 0)
        tilt.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            e.power(lamp, 22)
            float.simdPosition = SIMD3<Float>(0, afloat + 0.018 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.35
            let a = t * 0.9, b = t * 0.55 + 2
            moonA.simdPosition = SIMD3<Float>(cos(a) * 0.40, sin(a) * 0.10, sin(a) * 0.40)
            moonB.simdPosition = SIMD3<Float>(cos(b) * 0.36, 0.2 * cos(b) + 0.05, -sin(b) * 0.36)
        }
        return e
    }

    // MARK: Astrolabe

    private static func gyro() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x6FE3FF)
        let dark = Mat.solid(0x1B1E24, rough: 0.35, metal: 1)
        part(SCNCylinder(radius: 0.2, height: 0.035), dark, at: SIMD3<Float>(0, 0.0175, 0), in: e.node)
        part(SCNCylinder(radius: 0.06, height: 0.03), dark, at: SIMD3<Float>(0, 0.05, 0), in: e.node)
        part(SCNCylinder(radius: 0.016, height: 0.15), Mat.solid(0xC9D1DC, rough: 0.25, metal: 1), at: SIMD3<Float>(0, 0.125, 0), in: e.node)

        let core = SCNNode()
        core.simdPosition = SIMD3<Float>(0, 0.585, 0)
        e.node.addChildNode(core)
        func ring(_ radius: CGFloat, _ hex: UInt32, in parent: SCNNode) -> SCNNode {
            let torus = SCNTorus(ringRadius: radius, pipeRadius: 0.015)
            torus.ringSegmentCount = 96
            torus.pipeSegmentCount = 24
            return part(torus, Mat.solid(hex, rough: 0.2, metal: 1), in: parent)
        }
        let outer = ring(0.36, 0xE8B04A, in: core)
        let middle = ring(0.29, 0xC9D1DC, in: outer)
        let inner = ring(0.22, 0xD9825B, in: middle)

        let orb = SCNSphere(radius: 0.075)
        orb.segmentCount = 48
        let heart = part(orb, Mat.glow(e.accent, power: 3), in: core)
        heart.castsShadow = false
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        heart.light = lamp

        e.animate = { [unowned e] t in
            outer.eulerAngles = SCNVector3(t * 0.55 + 1.2, 0, 0.3)
            middle.eulerAngles = SCNVector3(0, 0, t * 0.85)
            inner.eulerAngles = SCNVector3(t * 1.25, 0, 0.6)
            e.power(lamp, 70 + 14 * sin(t * 2.1))
        }
        return e
    }

    // MARK: Phare

    private static func lighthouse() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFD88A)
        let rock = Mat.solid(0x3A3F47, rough: 0.95)
        for (x, z, r) in [(0.0, 0.0, 0.24), (0.14, 0.06, 0.15), (-0.13, -0.05, 0.16), (-0.02, 0.15, 0.12)] as [(Float, Float, CGFloat)] {
            let lump = SCNSphere(radius: r)
            lump.segmentCount = 24
            let n = part(lump, rock, at: SIMD3<Float>(x, 0.03, z), in: e.node)
            n.scale = SCNVector3(1, 0.42, 1)
        }
        let tower = SCNCone(topRadius: 0.072, bottomRadius: 0.118, height: 0.56)
        tower.radialSegmentCount = 48
        let paint = Mat.solid(0xFFFFFF, rough: 0.55)
        paint.diffuse.contents = Tex.stripes(0xF4F1EA, 0xD6453D, count: 5)
        part(tower, paint, at: SIMD3<Float>(0, 0.38, 0), in: e.node)
        part(SCNCylinder(radius: 0.105, height: 0.02), Mat.solid(0x23262B, rough: 0.5, metal: 0.6), at: SIMD3<Float>(0, 0.67, 0), in: e.node)
        let lantern = part(SCNCylinder(radius: 0.058, height: 0.09), Mat.glow(e.accent, power: 3.5), at: SIMD3<Float>(0, 0.725, 0), in: e.node)
        lantern.castsShadow = false
        part(SCNCone(topRadius: 0, bottomRadius: 0.088, height: 0.09), Mat.solid(0xD6453D, rough: 0.45), at: SIMD3<Float>(0, 0.815, 0), in: e.node)
        part(SCNSphere(radius: 0.013), Mat.solid(0xE8B04A, rough: 0.2, metal: 1), at: SIMD3<Float>(0, 0.868, 0), in: e.node)

        // Le faisceau tourne : sa lumière balaie les murs et le sol.
        let pivot = SCNNode()
        pivot.simdPosition = SIMD3<Float>(0, 0.725, 0)
        e.node.addChildNode(pivot)
        let haze = SCNMaterial()
        haze.lightingModel = .constant
        haze.diffuse.contents = e.accent
        haze.transparency = 0.09
        haze.blendMode = .add
        haze.isDoubleSided = true
        haze.writesToDepthBuffer = false
        for side: Float in [1, -1] {
            let beam = SCNCone(topRadius: 0.1, bottomRadius: 0.012, height: 0.4)
            beam.radialSegmentCount = 32
            let n = part(beam, haze, at: SIMD3<Float>(side * 0.255, 0, 0), in: pivot)
            n.eulerAngles.z = -side * Float.pi / 2
            n.castsShadow = false
        }
        let beamLight = SCNLight()
        beamLight.type = .spot
        beamLight.color = e.accent
        beamLight.spotInnerAngle = 8
        beamLight.spotOuterAngle = 30
        let beamNode = SCNNode()
        beamNode.light = beamLight
        beamNode.eulerAngles.y = -Float.pi / 2
        pivot.addChildNode(beamNode)
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        lantern.light = lamp

        e.animate = { [unowned e] t in
            pivot.eulerAngles.y = t * 0.9
            e.power(beamLight, 60)
            e.power(lamp, 6)
        }
        return e
    }

    // MARK: Cristaux

    private static func crystal() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xA98BFF)
        let base = SCNSphere(radius: 0.25)
        base.segmentCount = 32
        let rock = part(base, Mat.solid(0x25232C, rough: 0.9), at: SIMD3<Float>(0, 0.02, 0), in: e.node)
        rock.scale = SCNVector3(1, 0.22, 1)

        // (x, z, hauteur, largeur, penché vers l'avant, penché de côté)
        let shards: [(Float, Float, Float, Float, Float, Float)] = [
            (0, 0, 0.80, 0.12, 0.05, -0.04), (0.13, 0.04, 0.52, 0.085, 0.10, -0.45), (-0.14, 0.02, 0.58, 0.09, -0.05, 0.40),
            (0.03, 0.14, 0.40, 0.07, 0.50, 0.05), (-0.05, -0.13, 0.47, 0.075, -0.45, -0.10), (0.17, -0.10, 0.30, 0.055, -0.30, -0.60),
            (-0.17, 0.12, 0.28, 0.055, 0.40, 0.55),
        ]
        var skins: [SCNMaterial] = []
        for (i, s) in shards.enumerated() {
            let m = Mat.solid(i % 2 == 0 ? 0x6B4CE6 : 0x4C7BE6, rough: 0.12, glow: i % 2 == 0 ? 0x9B7BFF : 0x6FA8FF, glowPower: 0.9)
            m.transparency = 0.93
            skins.append(m)
            let shard = SCNNode()
            shard.simdPosition = SIMD3<Float>(s.0, 0.035, s.1)
            shard.eulerAngles = SCNVector3(s.4, Float(i) * 0.7, s.5)
            e.node.addChildNode(shard)
            let h = CGFloat(s.2), w = CGFloat(s.3)
            part(SCNBox(width: w, height: h * 0.8, length: w, chamferRadius: 0), m, at: SIMD3<Float>(0, s.2 * 0.4, 0), in: shard)
            part(SCNPyramid(width: w, height: h * 0.2, length: w), m, at: SIMD3<Float>(0, s.2 * 0.8, 0), in: shard)
        }
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, 0.3, 0.42)
        e.node.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            for (i, m) in skins.enumerated() {
                m.emission.intensity = CGFloat(0.8 + 0.45 * sin(t * 1.3 + Float(i) * 0.9))
            }
            e.power(lamp, 45 + 14 * sin(t * 1.3))
        }
        return e
    }

    // MARK: Fusée

    private static func rocket() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFF9A4D)
        let hover = SCNNode()
        e.node.addChildNode(hover)
        let white = Mat.solid(0xF2F4F7, rough: 0.28, metal: 0.1)
        let red = Mat.solid(0xE5484D, rough: 0.35)
        let steel = Mat.solid(0xAEB6C2, rough: 0.25, metal: 1)

        let hull = SCNCylinder(radius: 0.1, height: 0.42)
        hull.radialSegmentCount = 48
        part(hull, white, at: SIMD3<Float>(0, 0.30, 0), in: hover)
        let nose = SCNCone(topRadius: 0.012, bottomRadius: 0.1, height: 0.2)
        nose.radialSegmentCount = 48
        part(nose, red, at: SIMD3<Float>(0, 0.61, 0), in: hover)
        part(SCNSphere(radius: 0.014), steel, at: SIMD3<Float>(0, 0.712, 0), in: hover)
        let band = SCNCylinder(radius: 0.102, height: 0.035)
        band.radialSegmentCount = 48
        part(band, red, at: SIMD3<Float>(0, 0.45, 0), in: hover)

        let rim = part(SCNTorus(ringRadius: 0.036, pipeRadius: 0.008), steel, at: SIMD3<Float>(0, 0.35, 0.098), in: hover)
        rim.eulerAngles.x = Float.pi / 2
        part(SCNSphere(radius: 0.031), Mat.solid(0x18324A, rough: 0.05, glow: 0x7AD7FF, glowPower: 0.7), at: SIMD3<Float>(0, 0.35, 0.082), in: hover)

        for k in 0..<3 {
            let a = Float(k) * 2 * Float.pi / 3 + 0.5
            let fin = part(SCNBox(width: 0.012, height: 0.17, length: 0.13, chamferRadius: 0.004), red,
                           at: SIMD3<Float>(sin(a) * 0.135, 0.15, cos(a) * 0.135), in: hover)
            fin.eulerAngles = SCNVector3(0, a, 0)
        }
        part(SCNCone(topRadius: 0.05, bottomRadius: 0.075, height: 0.06), Mat.solid(0x2A2D33, rough: 0.4, metal: 1), at: SIMD3<Float>(0, 0.06, 0), in: hover)

        let flame = SCNNode()
        flame.simdPosition = SIMD3<Float>(0, 0.035, 0)
        hover.addChildNode(flame)
        let outer = part(SCNCone(topRadius: 0.055, bottomRadius: 0, height: 0.2), Mat.glow(UIColor(hex: 0xFF7A2E), power: 2.6), at: SIMD3<Float>(0, -0.1, 0), in: flame)
        let inner = part(SCNCone(topRadius: 0.03, bottomRadius: 0, height: 0.12), Mat.glow(UIColor(hex: 0xFFF0B0), power: 4), at: SIMD3<Float>(0, -0.06, 0), in: flame)
        outer.castsShadow = false
        inner.castsShadow = false
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, -0.08, 0)
        flame.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            hover.simdPosition = SIMD3<Float>(0, 0.21 + 0.022 * sin(t * 1.4), 0)
            hover.eulerAngles = SCNVector3(0.025 * sin(t * 0.9), 0, 0.03 * cos(t * 1.1))
            let flicker = 1 + 0.16 * sin(t * 23) + 0.1 * sin(t * 37 + 1)
            flame.scale = SCNVector3(1, flicker, 1)
            e.power(lamp, 26 * flicker)
        }
        return e
    }

    // MARK: Bonsaï

    private static func bonsai() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xC8F0A0)
        let glaze = Mat.solid(0x2F4858, rough: 0.22)
        let pot = SCNCone(topRadius: 0.2, bottomRadius: 0.15, height: 0.11)
        pot.radialSegmentCount = 48
        part(pot, glaze, at: SIMD3<Float>(0, 0.055, 0), in: e.node)
        let lip = SCNTorus(ringRadius: 0.2, pipeRadius: 0.012)
        lip.ringSegmentCount = 64
        part(lip, glaze, at: SIMD3<Float>(0, 0.11, 0), in: e.node)
        part(SCNCylinder(radius: 0.19, height: 0.01), Mat.solid(0x2B2019, rough: 1), at: SIMD3<Float>(0, 0.108, 0), in: e.node)

        let bark = Mat.solid(0x5B4030, rough: 0.9)
        func spine(_ s: Float) -> SIMD3<Float> {
            SIMD3<Float>(0.1 * sin(s * 2.6) * (1 - 0.3 * s) - 0.02, 0.11 + 0.5 * s, 0.05 * sin(s * 4 + 1))
        }
        func girth(_ s: Float) -> Float { 0.042 * (1 - 0.65 * s) }
        let steps = 9
        for i in 0..<steps {
            let s0 = Float(i) / Float(steps), s1 = Float(i + 1) / Float(steps)
            limb(from: spine(s0), to: spine(s1), r0: girth(s0), r1: girth(s1), bark, in: e.node)
        }
        let tips = [spine(1) + SIMD3<Float>(0, 0.03, 0), SIMD3<Float>(0.22, 0.47, 0.06), SIMD3<Float>(-0.2, 0.6, -0.05)]
        limb(from: spine(0.42), to: tips[1] - SIMD3<Float>(0, 0.03, 0), r0: 0.02, r1: 0.008, bark, in: e.node)
        limb(from: spine(0.68), to: tips[2] - SIMD3<Float>(0, 0.03, 0), r0: 0.016, r1: 0.007, bark, in: e.node)

        // Le feuillage : des coussins faits de quelques boules aplaties.
        let greens: [UInt32] = [0x4E9A51, 0x3F8346, 0x6DB56B]
        var pads: [SCNNode] = []
        var rng = Dice(seed: 5)
        for (k, tip) in tips.enumerated() {
            let pad = SCNNode()
            pad.simdPosition = tip
            e.node.addChildNode(pad)
            pads.append(pad)
            let count = k == 0 ? 7 : 5
            for j in 0..<count {
                let r = 0.06 + rng.unit() * 0.035
                let leaf = SCNSphere(radius: CGFloat(r))
                leaf.segmentCount = 20
                let a = Float(j) / Float(count) * 2 * Float.pi
                let spread: Float = j == 0 ? 0 : 0.085
                let n = part(leaf, Mat.solid(greens[(j + k) % 3], rough: 0.85),
                             at: SIMD3<Float>(cos(a) * spread, rng.unit() * 0.03, sin(a) * spread), in: pad)
                n.scale = SCNVector3(1, 0.62, 1)
            }
        }

        // Des lucioles tournent autour de l'arbre.
        var flies: [SCNNode] = []
        for _ in 0..<5 {
            let fly = part(SCNSphere(radius: 0.008), Mat.glow(e.accent, power: 4), in: e.node)
            fly.castsShadow = false
            flies.append(fly)
        }
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        flies[0].light = lamp

        e.animate = { [unowned e] t in
            e.power(lamp, 14)
            for (k, pad) in pads.enumerated() {
                pad.eulerAngles = SCNVector3(0.03 * sin(t * 0.7 + Float(k)), 0, 0.035 * sin(t * 0.9 + Float(k) * 2))
            }
            for (k, fly) in flies.enumerated() {
                let f = Float(k)
                let a = t * (0.5 + 0.13 * f) + f * 1.3
                fly.simdPosition = SIMD3<Float>(cos(a) * (0.26 + 0.03 * f), 0.4 + 0.18 * sin(t * 0.6 + f * 2), sin(a) * (0.26 + 0.03 * f))
            }
        }
        return e
    }

    // MARK: Fêtes

    /// Un sapin de fêtes : quatre étages de branches, une guirlande de lampes qui s'allument à tour de rôle, des
    /// boules, une étoile qui tourne au sommet, des cadeaux qui sautillent au pied et de la neige qui tombe. Tout
    /// est construit ici, avec des cônes, des boules et des boîtes : rien n'est repris d'ailleurs.
    private static func festiveTree() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFD9A0)
        e.stance = 0.38

        // Le pied : un tapis de neige et le tronc.
        let mound = SCNSphere(radius: 0.4)
        mound.segmentCount = 48
        let drift = part(mound, Mat.solid(0xF4F8FF, rough: 0.9), in: e.node)
        drift.scale = SCNVector3(1, 0.06, 1)
        part(SCNCylinder(radius: 0.04, height: 0.14), Mat.solid(0x6B4A32, rough: 0.9), at: SIMD3<Float>(0, 0.07, 0), in: e.node)

        // Les branches : des cônes empilés, du plus large au plus étroit.
        let tiers: [(base: Float, radius: Float, height: Float)] = [(0.11, 0.3, 0.3), (0.27, 0.245, 0.27), (0.43, 0.19, 0.25), (0.58, 0.135, 0.23)]
        let greens: [UInt32] = [0x1F6B3A, 0x237A42, 0x2A8A4B, 0x319A55]
        for (k, tier) in tiers.enumerated() {
            let cone = SCNCone(topRadius: 0, bottomRadius: CGFloat(tier.radius), height: CGFloat(tier.height))
            cone.radialSegmentCount = 48
            part(cone, Mat.solid(greens[k], rough: 0.85), at: SIMD3<Float>(0, tier.base + tier.height / 2, 0), in: e.node)
        }
        // Le rayon du sapin à une hauteur donnée : celui de l'étage le plus large à cet endroit.
        func girth(_ y: Float) -> Float {
            var widest: Float = 0
            for tier in tiers where y >= tier.base && y <= tier.base + tier.height {
                widest = max(widest, tier.radius * (1 - (y - tier.base) / tier.height))
            }
            return widest
        }

        // La guirlande : des lampes le long d'une spirale, cinq couleurs qui passent l'une après l'autre.
        let hues: [UInt32] = [0xFF4B4B, 0xFFC83D, 0x4BA3FF, 0x5BE37A, 0xFFFFFF]
        let lamps: [SCNMaterial] = hues.map { Mat.solid($0, rough: 0.4, glow: $0, glowPower: 1.5) }
        let bulbs = 44
        for i in 0..<bulbs {
            let s = Float(i) / Float(bulbs - 1)
            let y: Float = 0.15 + 0.62 * s
            let a: Float = s * 2 * Float.pi * 5.5
            let r: Float = girth(y) + 0.012
            let bulb = SCNSphere(radius: 0.013)
            bulb.segmentCount = 12
            let node = part(bulb, lamps[i % lamps.count], at: SIMD3<Float>(cos(a) * r, y, sin(a) * r), in: e.node)
            node.castsShadow = false
        }

        // Les boules : accrochées au bord de chaque étage.
        let baubles: [UInt32] = [0xD62B3A, 0xE8B43A, 0xC9D3E0]
        var rng = Dice(seed: 24)
        for (k, tier) in tiers.enumerated() {
            let count = 6 - k
            for j in 0..<count {
                let a: Float = (Float(j) + rng.unit() * 0.5) / Float(count) * 2 * Float.pi + Float(k) * 0.7
                let r: Float = tier.radius * 0.93
                let ball = SCNSphere(radius: 0.024)
                ball.segmentCount = 20
                part(ball, Mat.solid(baubles[(j + k) % baubles.count], rough: 0.18, metal: 1),
                     at: SIMD3<Float>(cos(a) * r, tier.base + 0.012, sin(a) * r), in: e.node)
            }
        }

        // L'étoile, au sommet : une étoile à cinq branches, épaisse de deux millièmes de la hauteur du sapin.
        let outline = UIBezierPath()
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5 + .pi / 2
            let r: CGFloat = i % 2 == 0 ? 0.075 : 0.032
            let point = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { outline.move(to: point) } else { outline.addLine(to: point) }
        }
        outline.close()
        let gold = Mat.solid(0xFFD86B, rough: 0.3, metal: 1, glow: 0xFFC94A, glowPower: 1.4)
        let star = part(SCNShape(path: outline, extrusionDepth: 0.022), gold, at: SIMD3<Float>(0, 0.865, 0), in: e.node)
        star.castsShadow = false
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = UIColor(hex: 0xFFD9A0)
        star.light = lamp

        // Les cadeaux, au pied : une boîte, un ruban en croix, un nœud.
        let wraps: [(side: Float, tall: Float, paper: UInt32, ribbon: UInt32, turn: Float)] =
            [(0.11, 0.09, 0xC8283C, 0xFFE08A, 0.5), (0.09, 0.12, 0x2D6FD1, 0xFFFFFF, 2.6), (0.085, 0.07, 0xF2C94C, 0xC8283C, 4.5)]
        var gifts: [SCNNode] = []
        for wrap in wraps {
            let gift = SCNNode()
            gift.simdPosition = SIMD3<Float>(cos(wrap.turn) * 0.3, 0, sin(wrap.turn) * 0.3)
            gift.simdEulerAngles = SIMD3<Float>(0, 0.4 - wrap.turn, 0)
            e.node.addChildNode(gift)
            gifts.append(gift)
            let side = CGFloat(wrap.side), tall = CGFloat(wrap.tall)
            let paper = Mat.solid(wrap.paper, rough: 0.45), band = Mat.solid(wrap.ribbon, rough: 0.35)
            let middle = SIMD3<Float>(0, wrap.tall / 2, 0)
            part(SCNBox(width: side, height: tall, length: side, chamferRadius: 0.006), paper, at: middle, in: gift)
            part(SCNBox(width: side * 1.02, height: tall * 1.02, length: side * 0.2, chamferRadius: 0.003), band, at: middle, in: gift)
            part(SCNBox(width: side * 0.2, height: tall * 1.02, length: side * 1.02, chamferRadius: 0.003), band, at: middle, in: gift)
            for lean in [Float(-1), Float(1)] {
                let loop = SCNSphere(radius: side * 0.16)
                loop.segmentCount = 14
                let knot = part(loop, band, at: SIMD3<Float>(lean * wrap.side * 0.13, wrap.tall + wrap.side * 0.07, 0), in: gift)
                knot.scale = SCNVector3(1, 0.6, 0.7)
            }
        }

        // La neige : des flocons qui tombent en se balançant, chacun à sa vitesse, et recommencent en haut.
        let frost = Mat.glow(UIColor.white, power: 1.6)
        var flakes: [(node: SCNNode, x: Float, z: Float, speed: Float, phase: Float)] = []
        for _ in 0..<46 {
            let a: Float = rng.unit() * 2 * Float.pi
            let r: Float = 0.08 + 0.4 * rng.unit().squareRoot()
            let flake = SCNSphere(radius: CGFloat(0.0045 + 0.003 * rng.unit()))
            flake.segmentCount = 8
            let node = part(flake, frost, in: e.node)
            node.castsShadow = false
            let speed: Float = 0.07 + 0.06 * rng.unit()
            flakes.append((node: node, x: cos(a) * r, z: sin(a) * r, speed: speed, phase: rng.unit()))
        }

        e.animate = { [unowned e] t in
            e.power(lamp, 22)
            // La guirlande : chaque couleur passe à son tour.
            for (k, skin) in lamps.enumerated() {
                let wave: Float = 0.5 + 0.5 * sin(t * 3.2 - Float(k) * 2 * Float.pi / Float(lamps.count))
                skin.emission.intensity = CGFloat(0.35 + 2.4 * wave * wave)
            }
            // L'étoile tourne lentement et palpite.
            let beat: Float = 1 + 0.07 * sin(t * 2.6)
            star.simdEulerAngles = SIMD3<Float>(0, t * 0.9, 0)
            star.simdScale = SIMD3<Float>(beat, beat, beat)
            gold.emission.intensity = CGFloat(1.2 + 0.5 * sin(t * 2.6))
            // Les cadeaux : un petit saut toutes les trois secondes, chacun son tour.
            for (k, gift) in gifts.enumerated() {
                let turn: Float = (t / 3 + Float(k) / Float(gifts.count)).truncatingRemainder(dividingBy: 1)
                let hop: Float = turn >= 0 && turn < 0.16 ? sin(turn / 0.16 * Float.pi) : 0
                gift.simdPosition.y = 0.035 * hop
                gift.simdScale = SIMD3<Float>(1 - 0.05 * hop, 1 + 0.08 * hop, 1 - 0.05 * hop)
            }
            for flake in flakes {
                let fall: Float = abs((t * flake.speed + flake.phase).truncatingRemainder(dividingBy: 1))
                let swayX: Float = 0.018 * sin(t * 1.3 + flake.phase * 20)
                let swayZ: Float = 0.018 * cos(t * 1.1 + flake.phase * 14)
                flake.node.simdPosition = SIMD3<Float>(flake.x + swayX, 0.98 * (1 - fall), flake.z + swayZ)
            }
        }
        return e
    }

    // MARK: Grille de réglage

    /// Un cube en fil de fer, un mât vertical et deux rails qui filent du spectateur vers le fond. Si l'angle du pli
    /// est mal réglé, les rails ont l'air cassés au niveau du pli ; si le regard est mal placé, le mât penche.
    private static func testGrid() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x6FE3FF)
        let wire = Mat.glow(e.accent, power: 1.6)
        let hot = Mat.glow(UIColor(hex: 0xFFD27A), power: 1.8)
        let t: CGFloat = 0.012, side: Float = 0.5, h = side / 2
        for a in [-h, h] {
            for b in [-h, h] {
                part(SCNBox(width: CGFloat(side), height: t, length: t, chamferRadius: 0), wire, at: SIMD3<Float>(0, h + a, b), in: e.node)
                part(SCNBox(width: t, height: CGFloat(side), length: t, chamferRadius: 0), wire, at: SIMD3<Float>(a, h, b), in: e.node)
                part(SCNBox(width: t, height: t, length: CGFloat(side), chamferRadius: 0), wire, at: SIMD3<Float>(a, h + b, 0), in: e.node)
            }
        }
        part(SCNCylinder(radius: 0.009, height: 1), hot, at: SIMD3<Float>(0, 0.5, 0), in: e.node)
        for x in [-0.36, 0.36] as [Float] {
            part(SCNBox(width: 0.008, height: 0.004, length: 2.6, chamferRadius: 0), hot, at: SIMD3<Float>(x, 0.002, -0.8), in: e.node)
        }
        e.node.enumerateHierarchy { child, _ in child.castsShadow = false }
        e.still = true
        return e
    }

    // MARK: Le modèle du spectateur

    /// Un fichier USDZ choisi par le spectateur, ramené à la taille des autres objets et posé au centre.
    private static func model() -> Exhibit? {
        guard let holder = ModelLoader.load() else { return nil }
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFFFFF)
        e.node.addChildNode(holder)
        let lamp = SCNLight()
        lamp.type = .omni
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.2, 0.9, 0.5)
        e.node.addChildNode(lampNode)
        e.animate = { [unowned e] _ in e.power(lamp, 350) }
        return e
    }
}

// MARK: - Les briques

@discardableResult
func part(_ geometry: SCNGeometry, _ material: SCNMaterial, at position: SIMD3<Float> = SIMD3<Float>(0, 0, 0), in parent: SCNNode) -> SCNNode {
    geometry.materials = [material]
    let node = SCNNode(geometry: geometry)
    node.simdPosition = position
    parent.addChildNode(node)
    return node
}

/// Une branche : un tronc de cône tendu d'un point à un autre, avec une boule à chaque bout pour arrondir les coudes.
func limb(from a: SIMD3<Float>, to b: SIMD3<Float>, r0: Float, r1: Float, _ material: SCNMaterial, in parent: SCNNode) {
    let d = b - a
    let length = simd_length(d)
    guard length > 0.0001 else { return }
    let cone = SCNCone(topRadius: CGFloat(r1), bottomRadius: CGFloat(r0), height: CGFloat(length))
    cone.radialSegmentCount = 20
    let node = part(cone, material, at: (a + b) / 2, in: parent)
    node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: d / length)
    let knot = SCNSphere(radius: CGFloat(r1))
    knot.segmentCount = 16
    part(knot, material, at: b, in: parent)
}

/// Des nombres au hasard, toujours les mêmes pour une même graine : le reflet d'un objet lui ressemble trait pour trait.
struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }

    /// Entre 0 et 1.
    mutating func unit() -> Float { Float(next() % 10000) / 10000 }
}

enum Mat {
    /// Une matière ordinaire. `rough` : de 0 (miroir) à 1 (mat). `metal` : 1 pour un métal.
    static func solid(_ hex: UInt32, rough: Double = 0.5, metal: Double = 0, glow: UInt32? = nil, glowPower: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.roughness.contents = NSNumber(value: rough)
        m.metalness.contents = NSNumber(value: metal)
        if let glow {
            m.emission.contents = UIColor(hex: glow)
            m.emission.intensity = glowPower
        }
        return m
    }

    /// Une matière qui éclaire : un néon, une flamme. Au-dessus de 1, elle bave un peu autour d'elle (halo).
    static func glow(_ color: UIColor, power: CGFloat = 2.5) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.black
        m.roughness.contents = NSNumber(value: 1.0)
        m.emission.contents = color
        m.emission.intensity = power
        return m
    }

    /// Un liseré de lumière : rien au centre de la forme, de plus en plus clair vers son bord, là où le regard la
    /// rase. Il s'ajoute à ce qui est derrière lui sans rien cacher.
    static func halo(_ hex: UInt32, edge: CGFloat, power: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = UIColor.black
        m.reflective.contents = UIColor(hex: hex)
        m.reflective.intensity = power
        m.fresnelExponent = edge
        m.blendMode = .add
        m.writesToDepthBuffer = false
        return m
    }

    /// La matière d'un hologramme : des lignes claires, `rows` sur la hauteur de la pièce, un liseré sur les
    /// bords, et tout cela s'ajoute au fond sans le cacher.
    static func hologram(rows: Float) -> SCNMaterial {
        let m = halo(Tex.holoBlue, edge: 2.2)
        m.emission.contents = Tex.scan
        m.emission.wrapS = .repeat
        m.emission.wrapT = .repeat
        m.emission.mipFilter = .linear
        m.emission.contentsTransform = SCNMatrix4MakeScale(1, rows, 1)
        return m
    }

    /// De la lumière pure : l'image s'ajoute à ce qui est derrière elle. Là où elle est noire, elle n'ajoute rien.
    static func light(_ image: UIImage, power: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.diffuse.intensity = power
        m.blendMode = .add
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        return m
    }

    /// Du noir pur : sur un écran OLED, des points éteints.
    static var black: SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor.black
        return m
    }
}

enum Tex {
    private static func draw(_ width: CGFloat, _ height: CGFloat, _ body: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext, size) }
    }

    private static func fill(_ c: CGContext, _ hex: UInt32, _ alpha: CGFloat = 1) {
        c.setFillColor(UIColor(hex: hex, alpha: alpha).cgColor)
    }

    /// Le bleu des hologrammes.
    static let holoBlue: UInt32 = 0x58C8FF

    private static let lock = NSLock()
    private static var maps: [String: UIImage] = [:]

    /// La carte d'un astre, embarquée dans l'app (domaine public : NASA, USGS) et lue une seule fois.
    static func map(_ name: String) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        if let known = maps[name] { return known }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let image = UIImage(contentsOfFile: url.path) else { return nil }
        maps[name] = image
        return image
    }

    /// Une ligne d'hologramme : une bande claire aux bords fondus sur un bleu presque éteint. Elle se répète.
    static let scan: UIImage = draw(4, 32) { c, size in
        fill(c, 0x102C3A)
        c.fill(CGRect(origin: .zero, size: size))
        fill(c, 0x2C6E90)
        c.fill(CGRect(x: 0, y: 8, width: size.width, height: 16))
        fill(c, 0x4BAAD9)
        c.fill(CGRect(x: 0, y: 11, width: size.width, height: 10))
    }

    /// Le faisceau d'un projecteur : clair sur le premier rang de l'image (le bas du faisceau), éteint au dernier.
    static let beam: UIImage = draw(4, 128) { c, size in
        let colors = [UIColor(hex: 0x58C8FF).cgColor, UIColor(hex: 0x16425A).cgColor, UIColor(hex: 0x000000).cgColor] as CFArray
        if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1]) {
            c.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    /// Des bandes de nuages pour une planète géante.
    static func bands(_ colors: [UInt32], seed: UInt64) -> UIImage {
        draw(512, 256) { c, size in
            var dice = Dice(seed: seed)
            var y: CGFloat = 0
            while y < size.height {
                let h = CGFloat(5 + dice.next() % 22)
                fill(c, colors[Int(dice.next() % UInt64(colors.count))])
                c.fill(CGRect(x: 0, y: y, width: size.width, height: h))
                y += h
            }
            for _ in 0..<40 {
                fill(c, colors[Int(dice.next() % UInt64(colors.count))], 0.35)
                let w = CGFloat(30 + dice.next() % 90), h = CGFloat(3 + dice.next() % 7)
                c.fillEllipse(in: CGRect(x: CGFloat(dice.next() % 512), y: CGFloat(dice.next() % 256), width: w, height: h))
            }
            fill(c, 0xB5523A, 0.8)
            c.fillEllipse(in: CGRect(x: 300, y: 150, width: 46, height: 22))
        }
    }

    /// Des bandes horizontales de deux couleurs (la tour d'un phare).
    static func stripes(_ a: UInt32, _ b: UInt32, count: Int) -> UIImage {
        draw(8, 256) { c, size in
            let h = size.height / CGFloat(count)
            for i in 0..<count {
                fill(c, i % 2 == 0 ? a : b)
                c.fill(CGRect(x: 0, y: CGFloat(i) * h, width: size.width, height: h + 1))
            }
        }
    }

    /// Un carreau du sol : un centimètre de côté dans la scène, avec un trait fin sur deux bords.
    static let tile: UIImage = draw(128, 128) { c, size in
        fill(c, 0x1B2029)
        c.fill(CGRect(origin: .zero, size: size))
        fill(c, 0x3D4A5C)
        c.fill(CGRect(x: 0, y: 0, width: size.width, height: 3))
        c.fill(CGRect(x: 0, y: 0, width: 3, height: size.height))
    }

    /// Le semis du coin, celui du mur comme celui du sol : un carreau noir de cinq points sur cinq, de petits
    /// points gris clair et, en son milieu, un grand point blanc. Répété, il donne un semis fin où un point sur
    /// cinq, dans les deux sens, est plus gros : l'œil y lit des distances, comme sur un papier quadrillé dont une
    /// ligne sur cinq est plus forte.
    static let dots: UIImage = draw(CGFloat(dotsAcross) * 128, CGFloat(dotsAcross) * 128) { c, size in
        fill(c, 0x000000)
        c.fill(CGRect(origin: .zero, size: size))
        let cell = size.width / CGFloat(dotsAcross)
        for row in 0..<dotsAcross {
            for column in 0..<dotsAcross {
                let kind = row == dotsAcross / 2 && column == dotsAcross / 2 ? bigDot : smallDot
                fill(c, kind.grey)
                let r = cell * kind.radius
                let x = (CGFloat(column) + 0.5) * cell, y = (CGFloat(row) + 0.5) * cell
                c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }
    /// Le nombre de points d'un côté du carreau du semis : un grand point tous les cinq.
    static let dotsAcross = 5
    /// Les deux sortes de points : leur rayon, en écarts entre deux points, et leur gris.
    static let smallDot: (radius: CGFloat, grey: UInt32) = (0.07, 0xA6A6A6)
    static let bigDot: (radius: CGFloat, grey: UInt32) = (0.105, 0xF5F5F5)

    /// L'anneau de lumière posé sous l'objet du coin : deux cercles fins, entre eux une couronne de petits traits
    /// de longueurs inégales, et une lueur au centre. Du blanc sur du noir : la matière qui le porte l'ajoute à
    /// ce qu'il y a dessous (le noir n'ajoute rien) et lui donne sa teinte.
    static let halo: UIImage = draw(512, 512) { c, size in
        fill(c, 0x000000)
        c.fill(CGRect(origin: .zero, size: size))
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let unit = size.width / 2
        let glow = [UIColor(white: 1, alpha: 0.2).cgColor, UIColor(white: 1, alpha: 0.05).cgColor,
                    UIColor(white: 1, alpha: 0).cgColor] as CFArray
        if let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glow, locations: [0, 0.6, 1]) {
            c.drawRadialGradient(ramp, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: unit * 0.74, options: [])
        }
        func circle(_ radius: CGFloat, _ width: CGFloat, _ alpha: CGFloat) {
            let r = radius * unit
            c.setStrokeColor(UIColor(white: 1, alpha: alpha).cgColor)
            c.setLineWidth(width)
            c.strokeEllipse(in: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))
        }
        circle(0.93, 5, 0.95)
        circle(0.72, 3, 0.5)
        var dice = Dice(seed: 11)
        c.setLineCap(.round)
        c.setLineWidth(3)
        c.setStrokeColor(UIColor(white: 1, alpha: 0.7).cgColor)
        for k in 0..<72 {
            let angle = CGFloat(k) / 72 * 2 * CGFloat.pi
            let from: CGFloat = 0.76 * unit
            let to = from + (0.04 + 0.11 * CGFloat(dice.unit())) * unit
            c.move(to: CGPoint(x: centre.x + cos(angle) * from, y: centre.y + sin(angle) * from))
            c.addLine(to: CGPoint(x: centre.x + cos(angle) * to, y: centre.y + sin(angle) * to))
            c.strokePath()
        }
    }

    /// Les faisceaux de lumière qui montent de l'anneau quand l'objet est appelé : des raies verticales de
    /// largeurs et d'éclats inégaux, vives au pied (le haut de l'image) et éteintes au sommet (le bas). Du blanc
    /// sur du noir, à ajouter au fond. L'image se raccorde à elle-même de gauche à droite : elle fait le tour
    /// d'un cylindre.
    static let beams: UIImage = draw(512, 256) { c, size in
        fill(c, 0x000000)
        c.fill(CGRect(origin: .zero, size: size))
        c.setBlendMode(.plusLighter)
        var dice = Dice(seed: 29)
        let space = CGColorSpaceCreateDeviceRGB()
        for _ in 0..<34 {
            let x = CGFloat(dice.unit()) * size.width
            let width = 5 + CGFloat(dice.unit()) * 22
            let shine = 0.16 + 0.5 * CGFloat(dice.unit())
            let reach = 0.55 + 0.45 * CGFloat(dice.unit())
            let stops = [UIColor(white: 1, alpha: shine).cgColor, UIColor(white: 1, alpha: shine * 0.4).cgColor,
                         UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let ramp = CGGradient(colorsSpace: space, colors: stops, locations: [0, 0.5, 1]) else { continue }
            // La raie, et ses deux moitiés de l'autre côté du raccord quand elle touche un bord.
            for shift in [-size.width, 0, size.width] {
                // Trois épaisseurs, de la plus large à la plus fine : les bords de la raie sont doux.
                for (part, share) in [(1.0, 0.34), (0.6, 0.33), (0.25, 0.33)] as [(CGFloat, CGFloat)] {
                    c.saveGState()
                    c.clip(to: CGRect(x: x + shift - width * part / 2, y: 0, width: width * part, height: size.height))
                    c.setAlpha(share)
                    c.drawLinearGradient(ramp, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: size.height * reach), options: [])
                    c.restoreGState()
                }
            }
        }
    }

    /// Ce qui se reflète dans les objets brillants : un studio sombre avec quelques panneaux lumineux.
    static let studio: UIImage = draw(512, 256) { c, size in
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [UIColor(hex: 0x1A2230).cgColor, UIColor(hex: 0x07090D).cgColor, UIColor(hex: 0x020203).cgColor] as CFArray
        if let sky = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
            c.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        func panel(_ rect: CGRect, _ hex: UInt32, _ alpha: CGFloat) {
            for k in 0..<6 {
                fill(c, hex, alpha / 6)
                c.fillEllipse(in: rect.insetBy(dx: -CGFloat(k) * 5, dy: -CGFloat(k) * 4))
            }
        }
        panel(CGRect(x: 60, y: 30, width: 110, height: 44), 0xFFFFFF, 0.9)
        panel(CGRect(x: 330, y: 50, width: 70, height: 60), 0xCFE4FF, 0.7)
        panel(CGRect(x: 220, y: 8, width: 60, height: 18), 0xFFE9C8, 0.8)
        panel(CGRect(x: 440, y: 110, width: 40, height: 26), 0x9FB8FF, 0.35)
    }
}

enum Shape {
    /// Un rectangle (ou un quadrilatère plat) tendu entre quatre coins, donnés dans le sens inverse des aiguilles
    /// d'une montre quand on le regarde de face. La texture s'y répète `tiles` fois par mètre.
    static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, tiles: Float = 100) -> SCNGeometry {
        let n = simd_normalize(simd_cross(b - a, d - a))
        let u = simd_normalize(b - a), v = simd_cross(n, u)
        let corners = [a, b, c, d]
        let vertices = SCNGeometrySource(vertices: corners.map { SCNVector3($0.x, $0.y, $0.z) })
        let normals = SCNGeometrySource(normals: [SCNVector3](repeating: SCNVector3(n.x, n.y, n.z), count: 4))
        let coords = SCNGeometrySource(textureCoordinates: corners.map {
            CGPoint(x: CGFloat(simd_dot($0 - a, u) * tiles), y: CGFloat(simd_dot($0 - a, v) * tiles))
        })
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [vertices, normals, coords], elements: [element])
    }

    /// Un entonnoir ouvert, sans fond ni couvercle, autour de l'axe y : de rayon `bottom` en y = 0 à `top` en
    /// y = `height`. La texture va de 0 (en bas) à 1 (en haut).
    static func funnel(bottom: Float, top: Float, height: Float, segments: Int = 64) -> SCNGeometry {
        var points: [SCNVector3] = [], normals: [SCNVector3] = [], coords: [CGPoint] = [], indices: [UInt16] = []
        let count = max(3, segments)
        let slope = simd_normalize(SIMD2<Float>(height, bottom - top))
        for i in 0...count {
            let angle = 2 * Float.pi * Float(i) / Float(count)
            let x = sin(angle), z = cos(angle)
            points.append(SCNVector3(bottom * x, 0, bottom * z))
            points.append(SCNVector3(top * x, height, top * z))
            let n = SCNVector3(slope.x * x, slope.y, slope.x * z)
            normals += [n, n]
            let u = CGFloat(i) / CGFloat(count)
            coords += [CGPoint(x: u, y: 0), CGPoint(x: u, y: 1)]
            if i > 0 {
                let a = UInt16(2 * i - 2), b = UInt16(2 * i - 1), c = UInt16(2 * i), d = UInt16(2 * i + 1)
                indices += [a, c, d, a, d, b]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: coords)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }
}

// MARK: - L'apparition

/// Un objet appelé sur le plateau est révélé de bas en haut, comme un hologramme que l'on projette : rien n'est
/// dessiné au-dessus d'une hauteur qui monte, et la tranche à cette hauteur brille. C'est un petit programme
/// ajouté aux matières de l'objet (un « shader modifier » de SceneKit) ; il ne coupe rien tant que la hauteur
/// est au-dessus de l'objet.
enum Reveal {
    /// La hauteur au-dessus de laquelle rien n'est dessiné, et l'épaisseur de la tranche qui brille, en mètres
    /// dans le monde.
    static let cutKey = "holoCut"
    static let bandKey = "holoBand"
    /// Une hauteur au-dessus de tout : l'objet est entier.
    static let whole: Float = 10_000

    static let surface = """
    #pragma arguments
    float holoCut;
    float holoBand;
    #pragma body
    float holoHeight = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).y;
    if (holoHeight > holoCut) {
        discard_fragment();
    }
    float holoEdge = 1.0 - smoothstep(0.0, max(holoBand, 0.00001), holoCut - holoHeight);
    _surface.emission.rgb += float3(0.72, 0.9, 1.0) * (holoEdge * holoEdge * 2.6);
    """

    /// Ajoute la coupe à toutes les matières de l'objet, une seule fois chacune, et les rend. Une matière qui a
    /// déjà son propre programme est laissée telle quelle : elle ne sera pas coupée.
    static func install(on node: SCNNode) -> [SCNMaterial] {
        var seen = Set<ObjectIdentifier>()
        var skins: [SCNMaterial] = []
        node.enumerateHierarchy { child, _ in
            for skin in child.geometry?.materials ?? [] where seen.insert(ObjectIdentifier(skin)).inserted {
                if skin.shaderModifiers?[.surface] == nil {
                    var programs = skin.shaderModifiers ?? [:]
                    programs[.surface] = surface
                    skin.shaderModifiers = programs
                    skin.setValue(NSNumber(value: whole), forKey: cutKey)
                    skin.setValue(NSNumber(value: Float(0.001)), forKey: bandKey)
                }
                if skin.shaderModifiers?[.surface] == surface { skins.append(skin) }
            }
        }
        return skins
    }

    /// Règle la coupe de ces matières : `cut`, la hauteur dans le monde ; `band`, l'épaisseur de la tranche qui brille.
    static func set(_ skins: [SCNMaterial], cut: Float, band: Float) {
        let height = NSNumber(value: cut), edge = NSNumber(value: band)
        for skin in skins {
            skin.setValue(height, forKey: cutKey)
            skin.setValue(edge, forKey: bandKey)
        }
    }
}

import Projection
import SceneKit
import UIKit
import simd

/// L'aquarium : un bac de verre posé au sol, cinq poissons de trois espèces inventées (la braise, la flèche, la lune),
/// deux plantes, un rocher percé, des bulles, des filets de lumière sur le sable.
///
/// Il se construit une fois, dans son repère « unité » (pieds à l'origine, face vers +z, environ 0,42 × 0,26 × 0,24),
/// puis tout bouge dans `update`, par le calcul : pas d'action SceneKit, pas d'allocation à chaque image.
///
/// L'ordre du rendu : ce qui est opaque d'abord (sable, poissons, socle), puis les filets de lumière (1), l'eau (10),
/// les bulles (11), la surface (12), le verre (20, 21) et les reflets (30). Rien de transparent n'écrit dans le tampon
/// de profondeur : on voit les poissons à travers le verre, et le verre ne cache pas l'eau.
final class Aquarium: Placeable {
    let node = SCNNode()
    let slot: Slot = .aquarium
    var placement: Placement?
    /// `false` : le mode nuit. Les poissons ralentissent, la rampe et les filets de lumière baissent.
    var lively: Bool = true

    // MARK: Les mesures

    private static let width: Float = 0.42
    private static let depth: Float = 0.24
    /// Le dessus du socle, du sable, de l'eau et du verre.
    private static let baseTop: Float = 0.024
    private static let sandTop: Float = 0.052
    private static let waterTop: Float = 0.218
    private static let glassTop: Float = 0.238
    /// L'épaisseur du verre.
    private static let pane: Float = 0.006
    /// Le rocher percé (les poissons passent par-dessus) et la pierre d'où montent les bulles.
    private static let rockX: Float = -0.125
    private static let rockZ: Float = -0.045
    private static let springX: Float = 0.168
    private static let springZ: Float = -0.082
    private static let up = Vec3(0, 1, 0)
    private static let across = Vec3(1, 0, 0)
    private static let out = Vec3(0, 0, 1)

    // MARK: Ce qui bouge

    /// Un poisson : son nœud (nez vers +x), sa queue, et la promenade qui lui est propre.
    private struct Swimmer {
        let node: SCNNode
        let tail: SCNNode
        let home: Vec3
        let reach: Vec3
        let rate: Vec3
        let phase: Vec3
        var yaw: Float = 0
        var beat: Float = 0
        var speed: Float = 0
    }

    /// Une feuille en deux morceaux : le haut suit le bas avec un temps de retard, d'où l'ondulation.
    private struct Blade {
        let lower: SCNNode
        let upper: SCNNode
        let yaw: Float
        let lean: Float
        let rate: Float
        let phase: Float
    }

    /// Un voile de lumière ajouté par-dessus le reste : un reflet, une couche de filets de lumière.
    private struct Veil {
        let node: SCNNode
        let paint: SCNMaterial
    }

    private var school: [Swimmer] = []
    private var blades: [Blade] = []
    private var bubbles: [SCNNode] = []
    private var caustics: [Veil] = []
    private var frontGlint: Veil?
    private var sideGlint: Veil?
    private var topGlint: Veil?
    private var ripple: SCNMaterial?
    private let surface = SCNNode()
    private let lampHolder = SCNNode()
    private let lamp: SCNNode = Build.lamp(color: UIColor(hex: 0x8FD8FF), intensity: 100, reach: 0.05, at: Vec3(0, 0, 0))
    private var lampLevel: Float = -1
    /// De la pièce vers le repère de l'aquarium : pour savoir d'où le spectateur et la lumière le regardent.
    private var toLocal: simd_float4x4 = matrix_identity_float4x4
    /// L'horloge des poissons (elle ralentit la nuit) et leur allure, de 0,28 (nuit) à 1.
    private var swim: Double = 0
    private var pace: Float = 1

    // Les images sont dessinées une fois pour toutes.
    private static let sand: UIImage = Aquarium.drawSand()
    private static let web: UIImage = Aquarium.drawWeb()
    private static let ripples: UIImage = Aquarium.drawRipples()
    private static let streak: UIImage = Aquarium.drawStreak()
    private static let sheen: UIImage = Aquarium.drawSheen()

    init() {
        buildTank()
        buildBed()
        buildLife()
        buildLight()
    }

    // MARK: Construire

    /// Le socle, le couvercle, les cinq parois de verre et leurs arêtes.
    private func buildTank() {
        let w: Float = Aquarium.width, d: Float = Aquarium.depth, t: Float = Aquarium.pane
        let dark = Paint.gloss(UIColor(hex: 0x1B2026), shine: 0.25)
        let shell = SCNNode()
        shell.addChildNode(Build.box(Vec3(w + 0.02, Aquarium.baseTop, d + 0.02), at: Vec3(0, Aquarium.baseTop / 2, 0), material: dark, chamfer: 0.004))
        // Le couvercle est bas et ouvert : un cadre, plus une bande au fond qui abrite la rampe. Vu d'en haut, on
        // regarde l'eau par-dessus.
        let rimHeight: Float = 0.022, bar: Float = 0.018, lid: Float = 0.07
        let rimY: Float = Aquarium.glassTop - 0.004 + rimHeight / 2
        let ox: Float = w / 2 + 0.006, oz: Float = d / 2 + 0.006
        shell.addChildNode(Build.box(Vec3(ox * 2, rimHeight, bar), at: Vec3(0, rimY, oz - bar / 2), material: dark))
        shell.addChildNode(Build.box(Vec3(ox * 2, rimHeight, lid), at: Vec3(0, rimY, -oz + lid / 2), material: dark))
        for side in [-1, 1] as [Float] {
            shell.addChildNode(Build.box(Vec3(bar, rimHeight, oz * 2 - bar - lid), at: Vec3(side * (ox - bar / 2), rimY, (lid - bar) / 2), material: dark))
        }
        node.addChildNode(shell.flattenedClone())
        // La rampe : un trait de lumière sous le bord de la bande du fond.
        let ramp = Build.box(Vec3(w * 0.8, 0.004, 0.006), at: Vec3(0, Aquarium.glassTop - 0.008, -oz + lid - 0.004), material: Paint.glow(UIColor(hex: 0xD6F6FF)))
        ramp.castsShadow = false
        node.addChildNode(ramp)

        // Le verre : une seule face dessinée par paroi, sinon les couches s'additionnent et le bac s'opacifie.
        let glass = Paint.glass()
        glass.isDoubleSided = false
        let height: Float = Aquarium.glassTop - Aquarium.baseTop
        let y: Float = Aquarium.baseTop + height / 2
        let panes = SCNNode()
        for side in [-1, 1] as [Float] {
            panes.addChildNode(Build.box(Vec3(w, height, t), at: Vec3(0, y, side * (d / 2 - t / 2)), material: glass))
            panes.addChildNode(Build.box(Vec3(t, height, d - 2 * t), at: Vec3(side * (w / 2 - t / 2), y, 0), material: glass))
        }
        panes.addChildNode(Build.box(Vec3(w - 2 * t, t, d - 2 * t), at: Vec3(0, Aquarium.baseTop + t / 2, 0), material: glass))
        let sheet = panes.flattenedClone()
        sheet.renderingOrder = 20
        sheet.castsShadow = false
        node.addChildNode(sheet)
        // Les arêtes : quatre montants d'un verre plus dense.
        let edge = Paint.glass(tint: UIColor(hex: 0xDFF6FB), opacity: 0.42)
        edge.isDoubleSided = false
        let posts = SCNNode()
        for sx in [-1, 1] as [Float] {
            for sz in [-1, 1] as [Float] {
                posts.addChildNode(Build.box(Vec3(0.008, height, 0.008), at: Vec3(sx * (w / 2 - 0.004), y, sz * (d / 2 - 0.004)), material: edge))
            }
        }
        let corners = posts.flattenedClone()
        corners.renderingOrder = 21
        corners.castsShadow = false
        node.addChildNode(corners)
    }

    /// Le fond : le sable, les galets, le rocher percé, la pierre à bulles. Rien n'y bouge : un seul nœud.
    private func buildBed() {
        let top: Float = Aquarium.sandTop, bottom: Float = Aquarium.baseTop + Aquarium.pane
        let bed = SCNNode()
        let grain = Paint.image(Aquarium.sand, tile: true)
        grain.diffuse.contentsTransform = SCNMatrix4MakeScale(4, 2.4, 1)
        let size = Vec3(Aquarium.width - 2 * Aquarium.pane - 0.002, top - bottom, Aquarium.depth - 2 * Aquarium.pane - 0.002)
        bed.addChildNode(Build.box(size, at: Vec3(0, (top + bottom) / 2, 0), material: grain))
        // Une petite dune sous le rocher
        let dune = Build.sphere(radius: 0.045, at: Vec3(Aquarium.rockX, top - 0.002, Aquarium.rockZ), material: grain)
        dune.simdScale = Vec3(1.25, 0.2, 0.9)
        bed.addChildNode(dune)

        let pebbles: [(Vec3, Float, UInt32)] = [(Vec3(0.10, 0, 0.06), 0.016, 0x8E9499), (Vec3(0.135, 0, 0.042), 0.011, 0x6F7A82),
                                                (Vec3(0.072, 0, 0.076), 0.009, 0xB8B2A6)]
        for (at, radius, tone) in pebbles {
            let pebble = Build.sphere(radius: radius, at: at + Vec3(0, top + radius * 0.3, 0), material: Paint.gloss(UIColor(hex: tone), shine: 0.2))
            pebble.simdScale = Vec3(1.2, 0.6, 1)
            bed.addChildNode(pebble)
        }

        // Le rocher percé : un anneau dressé, à demi enfoui, épaulé par deux blocs.
        let stone = Paint.matte(UIColor(hex: 0x6B6258))
        let ring = SCNTorus(ringRadius: 0.028, pipeRadius: 0.013)
        ring.materials = [stone]
        let arch = SCNNode(geometry: ring)
        arch.simdPosition = Vec3(Aquarium.rockX, top + 0.02, Aquarium.rockZ)
        arch.simdOrientation = simd_quatf(angle: 0.5, axis: Aquarium.up) * simd_quatf(angle: Float.pi / 2 - 0.15, axis: Aquarium.across)
        arch.simdScale = Vec3(1.15, 1.3, 1)
        bed.addChildNode(arch)
        let shoulder = Build.sphere(radius: 0.024, at: Vec3(Aquarium.rockX - 0.036, top + 0.012, Aquarium.rockZ + 0.006), material: stone)
        shoulder.simdScale = Vec3(1.2, 0.8, 1)
        bed.addChildNode(shoulder)
        bed.addChildNode(Build.sphere(radius: 0.016, at: Vec3(Aquarium.rockX + 0.04, top + 0.007, Aquarium.rockZ - 0.012), material: stone))

        bed.addChildNode(Build.cylinder(radius: 0.012, height: 0.01, at: Vec3(Aquarium.springX, top + 0.004, Aquarium.springZ),
                                        material: Paint.matte(UIColor(hex: 0x2B3138))))
        node.addChildNode(bed.flattenedClone())
    }

    /// Les plantes, les poissons, les bulles.
    private func buildLife() {
        plant(at: Vec3(0.075, Aquarium.sandTop, -0.072), count: 5, height: 0.135, tones: [0x2E9E5B, 0x45BF6E, 0x23805A], seed: 0.4)
        plant(at: Vec3(-0.035, Aquarium.sandTop, -0.086), count: 4, height: 0.095, tones: [0xC2456B, 0xD9627E, 0x9E3558], seed: 2.3)

        for role in Aquarium.cast {
            let fish = Aquarium.fish(Aquarium.looks[role.kind % Aquarium.looks.count], size: role.size)
            node.addChildNode(fish.root)
            school.append(Swimmer(node: fish.root, tail: fish.tail, home: role.home, reach: role.reach, rate: role.rate, phase: role.phase))
        }

        // Les bulles : dix nœuds pour une seule forme, recyclés sans fin.
        let pearl = SCNSphere(radius: 0.0055)
        pearl.segmentCount = 10
        let film = SCNMaterial()
        film.lightingModel = .constant
        film.diffuse.contents = UIColor(hex: 0xE8FBFF)
        film.transparency = 0.55
        film.writesToDepthBuffer = false
        pearl.materials = [film]
        for _ in 0..<10 {
            let bubble = SCNNode(geometry: pearl)
            bubble.renderingOrder = 11
            bubble.castsShadow = false
            node.addChildNode(bubble)
            bubbles.append(bubble)
        }
    }

    /// L'eau, sa surface, les filets de lumière sur le sable, les reflets du verre et la lueur du bac.
    private func buildLight() {
        let ix: Float = Aquarium.width / 2 - Aquarium.pane - 0.001, iz: Float = Aquarium.depth / 2 - Aquarium.pane - 0.001
        // L'eau : un volume à peine teinté, qui ne dépend pas des lampes (le bac a sa propre rampe).
        let tint = SCNMaterial()
        tint.lightingModel = .constant
        tint.diffuse.contents = UIColor(hex: 0x3FA9D6)
        tint.transparency = 0.12
        tint.writesToDepthBuffer = false
        let water = Build.box(Vec3(ix * 2, Aquarium.waterTop - Aquarium.sandTop, iz * 2),
                              at: Vec3(0, (Aquarium.waterTop + Aquarium.sandTop) / 2, 0), material: tint)
        water.renderingOrder = 10
        water.castsShadow = false
        node.addChildNode(water)

        // La surface : des rides qui défilent sur un plan qui tangue à peine.
        let skin = Paint.image(Aquarium.ripples, tile: true, lit: false)
        skin.writesToDepthBuffer = false
        let plane = Build.panel([Vec3(-ix, 0, iz), Vec3(ix, 0, iz), Vec3(ix, 0, -iz), Vec3(-ix, 0, -iz)],
                                uv: [Vec2(0, 1.25), Vec2(2.2, 1.25), Vec2(2.2, 0), Vec2(0, 0)], material: skin)
        plane.renderingOrder = 12
        plane.castsShadow = false
        ripple = plane.geometry?.firstMaterial
        surface.simdPosition = Vec3(0, Aquarium.waterTop, 0)
        surface.addChildNode(plane)
        node.addChildNode(surface)

        // Les filets de lumière : deux couches de la même image, tournées l'une par rapport à l'autre, qui glissent en
        // sens contraires. Là où elles se croisent, le sable s'allume.
        let y: Float = Aquarium.sandTop + 0.0015
        let first = Aquarium.veil([Vec3(-ix, y, iz), Vec3(ix, y, iz), Vec3(ix, y, -iz), Vec3(-ix, y, -iz)],
                                  uv: [Vec2(0, 0.9), Vec2(1.6, 0.9), Vec2(1.6, 0), Vec2(0, 0)], image: Aquarium.web, order: 1)
        let second = Aquarium.veil([Vec3(-ix, y + 0.0005, iz), Vec3(ix, y + 0.0005, iz), Vec3(ix, y + 0.0005, -iz), Vec3(-ix, y + 0.0005, -iz)],
                                   uv: [Vec2(0.2, 1.3), Vec2(2.0, 0.6), Vec2(2.4, 1.5), Vec2(0.6, 2.2)], image: Aquarium.web, order: 1)
        caustics = [first, second]
        node.addChildNode(first.node)
        node.addChildNode(second.node)

        // Les reflets : un éclat sur la face avant, un sur le flanc que l'on voit, un sur l'eau. `update` les fait
        // glisser avec la tête du spectateur.
        let front = Aquarium.veil([Vec3(-0.065, -0.085, 0), Vec3(0.065, -0.085, 0), Vec3(0.065, 0.085, 0), Vec3(-0.065, 0.085, 0)],
                                  image: Aquarium.streak, order: 30)
        let flank = Aquarium.veil([Vec3(0, -0.08, 0.045), Vec3(0, -0.08, -0.045), Vec3(0, 0.08, -0.045), Vec3(0, 0.08, 0.045)],
                                  image: Aquarium.streak, order: 30)
        let above = Aquarium.veil([Vec3(-0.08, 0, 0.045), Vec3(0.08, 0, 0.045), Vec3(0.08, 0, -0.045), Vec3(-0.08, 0, -0.045)],
                                  image: Aquarium.sheen, order: 30)
        frontGlint = front
        sideGlint = flank
        topGlint = above
        node.addChildNode(front.node)
        node.addChildNode(flank.node)
        node.addChildNode(above.node)

        // La lueur du bac. Son support annule l'échelle de l'aquarium (voir `layout`) : la portée reste en mètres.
        lampHolder.simdPosition = Vec3(0, 0.2, 0)
        lampHolder.addChildNode(lamp)
        node.addChildNode(lampHolder)
    }

    /// Un pan de lumière ajoutée (le noir de l'image n'ajoute rien), qui ne cache rien et ne fait pas d'ombre.
    private static func veil(_ corners: [Vec3], uv: [Vec2]? = nil, image: UIImage, order: Int) -> Veil {
        let base = Paint.image(image, tile: true, lit: false)
        base.blendMode = .add
        base.writesToDepthBuffer = false
        let panel = Build.panel(corners, uv: uv, material: base)
        panel.renderingOrder = order
        panel.castsShadow = false
        // `Build.panel` copie la matière : c'est la copie qu'on anime.
        return Veil(node: panel, paint: panel.geometry?.firstMaterial ?? base)
    }

    /// Une plante : des feuilles en fer de lance, en deux morceaux articulés, plantées en rond.
    private func plant(at foot: Vec3, count: Int, height: Float, tones: [UInt32], seed: Float) {
        for i in 0..<count {
            let k: Float = Float(i)
            let turn: Float = k * 2.4 + seed
            let tall: Float = height * (0.7 + 0.3 * abs(sin(k * 2.1 + seed)))
            let wide: Float = 0.011
            let leaf = Paint.matte(UIColor(hex: tones[i % tones.count]))
            let lower = SCNNode()
            lower.simdPosition = foot + Vec3(cos(turn) * 0.008, 0, sin(turn) * 0.008)
            let upper = SCNNode()
            upper.simdPosition = Vec3(0, tall * 0.5, 0)
            lower.addChildNode(upper)
            let stem = SCNCone(topRadius: CGFloat(wide), bottomRadius: CGFloat(wide * 0.45), height: CGFloat(tall * 0.5))
            let tip = SCNCone(topRadius: 0, bottomRadius: CGFloat(wide), height: CGFloat(tall * 0.5))
            for (shape, holder) in [(stem, lower), (tip, upper)] {
                shape.radialSegmentCount = 8
                shape.materials = [leaf]
                let part = SCNNode(geometry: shape)
                part.simdPosition = Vec3(0, tall * 0.25, 0)
                part.simdScale = Vec3(1, 1, 0.18)
                holder.addChildNode(part)
            }
            node.addChildNode(lower)
            blades.append(Blade(lower: lower, upper: upper, yaw: turn, lean: 0.1 + 0.1 * abs(cos(k * 1.3)), rate: 0.9 + 0.12 * k, phase: k * 1.1 + seed))
        }
    }

    // MARK: Les poissons

    /// L'allure d'une espèce. Les proportions sont données pour un corps de demi-longueur 1.
    private struct Look {
        let body: UInt32
        let fins: UInt32
        let mark: UInt32
        /// La hauteur et l'épaisseur du corps.
        let tall: Float
        let thick: Float
        /// La marque (ventre clair, bande) : sa taille et sa place.
        let markSize: Vec3
        let markAt: Vec3
        /// La queue : fourchue ou en éventail, sa longueur, son ouverture.
        let forked: Bool
        let tail: Float
        let fan: Float
        /// La nageoire du dos et celle du ventre (0 : pas de nageoire).
        let crest: Float
        let keel: Float
    }

    /// La braise (ronde, corail, queue fourchue jaune), la flèche (effilée, turquoise, nageoires magenta) et la lune
    /// (un disque doré, haut, aux grandes nageoires violettes).
    private static let looks: [Look] = [
        Look(body: 0xFF5236, fins: 0xFFC531, mark: 0xFFE7C2, tall: 0.72, thick: 0.46, markSize: Vec3(0.72, 0.40, 0.475), markAt: Vec3(0.04, -0.36, 0),
             forked: true, tail: 0.95, fan: 0.3, crest: 0.5, keel: 0),
        Look(body: 0x12CFC0, fins: 0xE83E8C, mark: 0xF2FFFB, tall: 0.44, thick: 0.32, markSize: Vec3(0.78, 0.11, 0.335), markAt: Vec3(0.02, 0.05, 0),
             forked: false, tail: 1.1, fan: 0.42, crest: 0.4, keel: 0.3),
        Look(body: 0xFFD034, fins: 0x7B4FE0, mark: 0x7B4FE0, tall: 1.05, thick: 0.30, markSize: Vec3(0.15, 1.0, 0.315), markAt: Vec3(-0.2, 0, 0),
             forked: false, tail: 0.8, fan: 0.7, crest: 0.75, keel: 0.6),
    ]

    /// Un rôle : quelle espèce, quelle taille, et sa promenade (centre, amplitude, pulsations, phases).
    private struct Role {
        let kind: Int
        let size: Float
        let home: Vec3
        let reach: Vec3
        let rate: Vec3
        let phase: Vec3
    }

    /// Les amplitudes laissent toujours un poisson entier entre la promenade et le verre, le sable ou la surface :
    /// c'est ainsi qu'ils évitent les parois.
    private static let cast: [Role] = [
        Role(kind: 0, size: 0.028, home: Vec3(0.02, 0.150, 0.01), reach: Vec3(0.135, 0.030, 0.050), rate: Vec3(0.47, 0.31, 0.39), phase: Vec3(0.0, 1.3, 2.1)),
        Role(kind: 0, size: 0.022, home: Vec3(-0.03, 0.125, -0.01), reach: Vec3(0.125, 0.028, 0.055), rate: Vec3(0.39, 0.27, 0.52), phase: Vec3(2.4, 0.2, 4.0)),
        Role(kind: 1, size: 0.032, home: Vec3(0, 0.170, 0), reach: Vec3(0.125, 0.018, 0.045), rate: Vec3(0.61, 0.36, 0.44), phase: Vec3(4.1, 3.0, 0.7)),
        Role(kind: 1, size: 0.027, home: Vec3(0.01, 0.105, 0.02), reach: Vec3(0.130, 0.016, 0.040), rate: Vec3(0.55, 0.42, 0.33), phase: Vec3(1.1, 5.2, 3.3)),
        Role(kind: 2, size: 0.026, home: Vec3(-0.01, 0.132, -0.02), reach: Vec3(0.120, 0.030, 0.040), rate: Vec3(0.29, 0.22, 0.35), phase: Vec3(5.5, 2.2, 1.6)),
    ]

    /// Une couleur vive, qui reste lisible quand la pièce s'assombrit.
    private static func vivid(_ hex: UInt32) -> SCNMaterial {
        let color = UIColor(hex: hex)
        let m = Paint.gloss(color, shine: 0.45)
        m.emission.contents = color
        m.emission.intensity = 0.22
        return m
    }

    /// Une nageoire : un cône aplati. Sa pointe est en `tip` ; elle s'ouvre dans le plan du poisson, dans la direction
    /// `angle` (0 : vers l'arrière ; positif : vers le haut).
    private static func fin(length: Float, spread: Float, angle: Float, tip: Vec3, material: SCNMaterial) -> SCNNode {
        let cone = SCNCone(topRadius: 0, bottomRadius: CGFloat(spread), height: CGFloat(length))
        cone.radialSegmentCount = 10
        cone.materials = [material]
        let fin = SCNNode(geometry: cone)
        fin.simdScale = Vec3(1, 1, 0.12)
        fin.simdEulerAngles = Vec3(0, 0, -Float.pi / 2 - angle)
        fin.simdPosition = tip + Vec3(-cos(angle), sin(angle), 0) * (length / 2)
        return fin
    }

    /// Une nageoire du dos ou du ventre : sa base est sur le corps, en `base`, et sa pointe part dans la direction `angle`.
    private static func crest(length: Float, spread: Float, angle: Float, base: Vec3, material: SCNMaterial) -> SCNNode {
        fin(length: length, spread: spread, angle: angle + Float.pi, tip: base + Vec3(-cos(angle), sin(angle), 0) * length, material: material)
    }

    /// Un poisson, le nez vers +x. `size` : la demi-longueur du corps. Seule la queue reste un nœud à part : elle bat.
    private static func fish(_ look: Look, size r: Float) -> (root: SCNNode, tail: SCNNode) {
        let skin = vivid(look.body), fins = vivid(look.fins)
        let fixed = SCNNode()
        let ball = SCNSphere(radius: CGFloat(r))
        ball.segmentCount = 20
        ball.materials = [skin]
        let body = SCNNode(geometry: ball)
        body.simdScale = Vec3(1, look.tall, look.thick)
        fixed.addChildNode(body)
        let mark = Build.sphere(radius: r, at: look.markAt * r, material: vivid(look.mark))
        mark.simdScale = look.markSize
        fixed.addChildNode(mark)
        let top: Float = r * look.tall * 0.85
        fixed.addChildNode(crest(length: r * look.crest, spread: r * 0.4, angle: 1.25, base: Vec3(0, top, 0), material: fins))
        if look.keel > 0 {
            fixed.addChildNode(crest(length: r * look.keel, spread: r * 0.32, angle: -1.25, base: Vec3(r * 0.05, -top, 0), material: fins))
        }
        // Les yeux : un blanc, une pupille, de chaque côté.
        let white = Paint.matte(UIColor(hex: 0xFDFDF8)), pupil = Paint.gloss(UIColor(hex: 0x10151C), shine: 0.8)
        for side in [-1, 1] as [Float] {
            let z: Float = side * r * look.thick * 0.74
            let eye = SCNSphere(radius: CGFloat(r * 0.13))
            eye.segmentCount = 10
            eye.materials = [white]
            let socket = SCNNode(geometry: eye)
            socket.simdPosition = Vec3(r * 0.6, r * look.tall * 0.2, z)
            fixed.addChildNode(socket)
            let dot = SCNSphere(radius: CGFloat(r * 0.08))
            dot.segmentCount = 8
            dot.materials = [pupil]
            let iris = SCNNode(geometry: dot)
            iris.simdPosition = Vec3(r * 0.64, r * look.tall * 0.2, z + side * r * 0.075)
            fixed.addChildNode(iris)
        }
        let root = SCNNode()
        root.addChildNode(fixed.flattenedClone())
        let tail = SCNNode()
        tail.simdPosition = Vec3(-r * 0.9, 0, 0)
        if look.forked {
            for lobe in [-0.5, 0.5] as [Float] {
                tail.addChildNode(fin(length: r * look.tail, spread: r * look.fan, angle: lobe, tip: Vec3(0, 0, 0), material: fins))
            }
        } else {
            tail.addChildNode(fin(length: r * look.tail, spread: r * look.fan, angle: 0, tip: Vec3(0, 0, 0), material: fins))
        }
        root.addChildNode(tail)
        return (root, tail)
    }

    // MARK: Se placer

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
        let spot: Placement = placement ?? anchors.spot(slot)
        let size: Float = max(0.0001, anchors.unit * spot.scale)
        toLocal = anchors.transform(spot).inverse
        // La lampe garde sa vraie taille : elle éclaire le sol jusqu'à 0,8 fois la taille du bac autour d'elle.
        lampHolder.simdScale = Vec3(repeating: 1 / size)
        lamp.light?.attenuationStartDistance = CGFloat(size * 0.15)
        lamp.light?.attenuationEndDistance = CGFloat(size * 0.8)
    }

    // MARK: Vivre

    /// Une promenade douce entre −1 et 1 (deux sinus de périodes sans rapport simple), et sa vitesse.
    private static func stroll(_ t: Double, rate: Float, phase: Float) -> (at: Float, slope: Float) {
        let a: Double = t * Double(rate) + Double(phase)
        let b: Double = t * Double(rate) * 1.9 + Double(phase) * 2.3 + 1
        let at: Double = 0.68 * sin(a) + 0.32 * sin(b)
        let slope: Double = Double(rate) * (0.68 * cos(a) + 0.608 * cos(b))
        return (Float(at), Float(slope))
    }

    /// La partie décimale de `t × rate` : pour ce qui défile en boucle.
    private static func loop(_ t: Double, _ rate: Double) -> Float {
        Float((t * rate).truncatingRemainder(dividingBy: 1))
    }

    func update(_ frame: RoomFrame) {
        let dt: Float = frame.dt
        let now: Double = frame.time
        // La nuit, tout ralentit en douceur.
        let goal: Float = lively ? 1 : 0.28
        pace += (goal - pace) * (1 - exp(-dt * 1.5))
        swim += Double(dt * pace)
        let awake: Float = max(0, min(1, (pace - 0.28) / 0.72))
        let dark: Float = max(0, min(1, 1.1 - frame.light.brightness))

        // Les poissons : chacun suit sa promenade, regarde où il va, et bat de la queue d'autant plus vite qu'il file.
        let ease: Float = dt > 0 ? 1 - exp(-dt * 5) : 1
        for i in 0..<school.count {
            var s: Swimmer = school[i]
            let x = Aquarium.stroll(swim, rate: s.rate.x, phase: s.phase.x)
            let y = Aquarium.stroll(swim, rate: s.rate.y, phase: s.phase.y)
            let z = Aquarium.stroll(swim, rate: s.rate.z, phase: s.phase.z)
            var at: Vec3 = s.home + s.reach * Vec3(x.at, y.at, z.at)
            let v: Vec3 = s.reach * Vec3(x.slope, y.slope, z.slope) * pace
            // Près du rocher, il passe par-dessus.
            let dx: Float = at.x - Aquarium.rockX, dz: Float = at.z - Aquarium.rockZ
            let near: Float = max(0, 1 - (dx * dx + dz * dz) / 0.0049)
            at.y = max(at.y, Aquarium.sandTop + 0.03 + near * near * 0.09)

            let speed: Float = simd_length(v)
            let flat: Float = max(0.0001, (v.x * v.x + v.z * v.z).squareRoot())
            if speed > 0.0005 {
                var turn: Float = atan2(-v.z, v.x) - s.yaw
                if turn > Float.pi { turn -= 2 * Float.pi } else if turn < -Float.pi { turn += 2 * Float.pi }
                s.yaw += turn * ease
                if s.yaw > Float.pi { s.yaw -= 2 * Float.pi } else if s.yaw < -Float.pi { s.yaw += 2 * Float.pi }
            }
            let pitch: Float = max(-0.5, min(0.5, atan2(v.y, flat)))
            let surge: Float = dt > 0 ? max(0, min(0.15, (speed - s.speed) / dt)) : 0
            s.speed = speed
            s.beat += dt * (4 + 110 * speed + 60 * surge)
            if s.beat > 2 * Float.pi { s.beat -= 2 * Float.pi }
            let swing: Float = sin(s.beat)
            s.node.simdPosition = at
            // Le corps ondule à contre-temps de la queue.
            s.node.simdOrientation = simd_quatf(angle: s.yaw + swing * 0.07, axis: Aquarium.up) * simd_quatf(angle: pitch, axis: Aquarium.out)
            s.tail.simdEulerAngles = Vec3(0, -swing * (0.45 + 2 * speed), 0)
            school[i] = s
        }

        // Les plantes ondulent dans le courant.
        for i in 0..<blades.count {
            let b: Blade = blades[i]
            let a: Double = now * Double(b.rate) + Double(b.phase)
            let low: Float = Float(sin(a)) * 0.09
            let high: Float = Float(sin(a - 0.9)) * 0.2
            b.lower.simdOrientation = simd_quatf(angle: b.yaw, axis: Aquarium.up) * simd_quatf(angle: b.lean + low, axis: Aquarium.across)
            b.upper.simdEulerAngles = Vec3(high, 0, 0)
        }

        // Les bulles montent de la pierre en zigzaguant, grossissent, crèvent sous la surface et repartent du fond.
        let rise: Float = Aquarium.waterTop - Aquarium.sandTop - 0.02
        for i in 0..<bubbles.count {
            let n: Double = Double(i)
            let k: Float = Float((now * (0.16 + 0.013 * n) + n * 0.37).truncatingRemainder(dividingBy: 1))
            let sway: Float = Float(sin(now * 2.3 + n * 1.9)) * 0.006 * k
            let bubble: SCNNode = bubbles[i]
            bubble.simdPosition = Vec3(Aquarium.springX + sway, Aquarium.sandTop + 0.012 + k * rise, Aquarium.springZ + sway * 0.6)
            bubble.simdScale = Vec3(repeating: 0.55 + 0.8 * k)
            bubble.opacity = CGFloat(k > 0.93 ? (1 - k) / 0.07 : 1)
        }

        // La surface : les rides défilent, le plan tangue à peine.
        ripple?.diffuse.contentsTransform = SCNMatrix4MakeTranslation(Aquarium.loop(now, 0.021), Aquarium.loop(now, 0.008), 0)
        surface.simdPosition = Vec3(0, Aquarium.waterTop + Float(sin(now * 0.9)) * 0.0012, 0)
        surface.simdEulerAngles = Vec3(Float(sin(now * 0.7)) * 0.006, 0, Float(sin(now * 0.53 + 1)) * 0.008)
        surface.opacity = CGFloat(0.45 + 0.55 * min(1, frame.light.brightness))

        // Les filets de lumière : les deux couches glissent en sens contraires et se relaient.
        if caustics.count == 2 {
            let glow: Float = (0.5 + 0.3 * dark) * (0.5 + 0.5 * awake)
            let pulse: Float = Float(sin(now * 1.1)) * 0.25
            caustics[0].paint.diffuse.contentsTransform = SCNMatrix4MakeTranslation(Aquarium.loop(now, 0.031), Aquarium.loop(now, 0.019), 0)
            caustics[0].paint.diffuse.intensity = CGFloat(glow * (0.75 + pulse))
            caustics[1].paint.diffuse.contentsTransform = SCNMatrix4MakeTranslation(1 - Aquarium.loop(now, 0.023), Aquarium.loop(now, 0.027), 0)
            caustics[1].paint.diffuse.intensity = CGFloat(glow * (0.75 - pulse))
        }

        // Les reflets du verre. Un vrai reflet de la lampe de la pièce ne reviendrait pas vers le spectateur (elle est
        // de son côté) : on triche comme un reflet de fenêtre, qui glisse sur le verre du côté où va la tête et penche
        // du côté d'où vient la lumière.
        let e4: SIMD4<Float> = toLocal * SIMD4<Float>(frame.eye.x, frame.eye.y, frame.eye.z, 1)
        let eye = Vec3(e4.x, e4.y, e4.z)
        let azimuth: Float = frame.light.azimuth, elevation: Float = frame.light.height
        let s4: SIMD4<Float> = toLocal * SIMD4<Float>(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation), 0)
        let sun: Vec3 = simd_normalize(Vec3(s4.x, s4.y, s4.z))
        let shine: Float = max(0, min(0.9, frame.light.brightness * 0.75))
        if let glint = frontGlint {
            let seen: Float = max(0, min(1, (eye.z - Aquarium.depth / 2) * 2))
            let gx: Float = max(-0.135, min(0.135, 0.06 * eye.x + 0.1 * sun.x))
            let gy: Float = max(0.116, min(0.146, 0.131 + 0.008 * (eye.y - 3)))
            glint.node.simdPosition = Vec3(gx, gy, Aquarium.depth / 2 + 0.002)
            glint.node.isHidden = shine * seen < 0.02
            glint.paint.diffuse.intensity = CGFloat(shine * seen)
        }
        if let glint = sideGlint {
            let side: Float = eye.x >= 0 ? 1 : -1
            let seen: Float = max(0, min(1, (abs(eye.x) - Aquarium.width / 2) * 1.2))
            let gz: Float = max(-0.06, min(0.06, 0.03 * (eye.z - 5) + 0.06 * sun.z))
            glint.node.simdPosition = Vec3(side * (Aquarium.width / 2 + 0.002), 0.131, gz)
            glint.node.isHidden = shine * seen < 0.02
            glint.paint.diffuse.intensity = CGFloat(shine * seen * 0.8)
        }
        if let glint = topGlint {
            let seen: Float = max(0, min(1, (eye.y - 0.3) * 0.6))
            let gx: Float = max(-0.12, min(0.12, 0.05 * eye.x + 0.1 * sun.x))
            let gz: Float = max(-0.01, min(0.055, 0.02 + 0.01 * (eye.z - 5)))
            glint.node.simdPosition = Vec3(gx, Aquarium.waterTop + 0.003, gz)
            glint.node.isHidden = shine * seen < 0.02
            glint.paint.diffuse.intensity = CGFloat(shine * seen * 0.9)
        }

        // La lueur du bac : plus la pièce est sombre, plus elle compte. La nuit, elle se fait discrète.
        let level: Float = (70 + 520 * dark) * (0.45 + 0.55 * awake)
        if abs(level - lampLevel) > 1 {
            lampLevel = level
            lamp.light?.intensity = CGFloat(level)
        }
    }

    // MARK: Les images

    /// Un tirage au sort toujours le même : les images ne changent pas d'un lancement à l'autre.
    private struct Dice {
        var seed: UInt64
        mutating func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 10_000) / 10_000
        }
    }

    private static func drawSand() -> UIImage {
        Paint.draw(width: 128, height: 128) { c, size in
            c.setFillColor(UIColor(hex: 0xDCC79A).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var dice = Dice(seed: 91)
            for _ in 0..<700 {
                let tone: UInt32 = dice.next() > 0.45 ? 0x9C8558 : 0xFFF4D6
                c.setFillColor(UIColor(hex: tone, alpha: 0.28).cgColor)
                let r: CGFloat = 0.8 + dice.next() * 1.8
                c.fillEllipse(in: CGRect(x: dice.next() * size.width, y: dice.next() * size.height, width: r, height: r))
            }
        }
    }

    /// Les filets de lumière : un réseau de boucles claires sur fond noir, qui se raccorde d'un bord à l'autre.
    private static func drawWeb() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor.black.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var dice = Dice(seed: 33)
            let cells: Int = 4, points: Int = 7
            let step: CGFloat = size.width / CGFloat(cells)
            // Une boucle par case, décalée et cabossée au hasard.
            var loops: [[CGPoint]] = []
            for _ in 0..<(cells * cells) {
                let shift = CGPoint(x: (dice.next() - 0.5) * step * 0.5, y: (dice.next() - 0.5) * step * 0.5)
                var loop: [CGPoint] = []
                for m in 0..<points {
                    let angle: CGFloat = CGFloat(m) / CGFloat(points) * 2 * .pi
                    let radius: CGFloat = step * (0.5 + dice.next() * 0.22)
                    loop.append(CGPoint(x: shift.x + cos(angle) * radius, y: shift.y + sin(angle) * radius))
                }
                loops.append(loop)
            }
            c.setLineJoin(.round)
            for pass in 0..<2 {
                // Un halo large et pâle, puis le filet lui-même.
                c.setStrokeColor(UIColor(hex: 0xBFF6FF, alpha: pass == 0 ? 0.16 : 0.75).cgColor)
                c.setLineWidth(pass == 0 ? 7 : 2)
                // Les cases du bord sont redessinées de l'autre côté : l'image se répète sans couture.
                for i in -1...cells {
                    for j in -1...cells {
                        let loop: [CGPoint] = loops[((i + cells) % cells) * cells + (j + cells) % cells]
                        let ox: CGFloat = (CGFloat(i) + 0.5) * step, oy: CGFloat = (CGFloat(j) + 0.5) * step
                        func corner(_ m: Int) -> CGPoint {
                            let p: CGPoint = loop[m % points]
                            return CGPoint(x: ox + p.x, y: oy + p.y)
                        }
                        func middle(_ m: Int) -> CGPoint {
                            let a: CGPoint = corner(m), b: CGPoint = corner(m + 1)
                            return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                        }
                        c.move(to: middle(0))
                        for m in 1...points { c.addQuadCurve(to: middle(m), control: corner(m)) }
                        c.closePath()
                        c.strokePath()
                    }
                }
            }
        }
    }

    /// Les rides de la surface : des vagues claires sur un voile bleuté presque transparent. L'image se répète.
    private static func drawRipples() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            c.setFillColor(UIColor(hex: 0x8FDDFF, alpha: 0.1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setLineCap(.round)
            let rows: Int = 6
            for row in 0..<rows {
                let y0: CGFloat = (CGFloat(row) + 0.5) * size.height / CGFloat(rows)
                let waves: CGFloat = CGFloat(2 + row % 2)
                let shift: CGFloat = CGFloat(row) * 1.7
                for pass in 0..<2 {
                    c.setStrokeColor(UIColor(white: 1, alpha: pass == 0 ? 0.1 : 0.3).cgColor)
                    c.setLineWidth(pass == 0 ? 9 : 2.5)
                    var x: CGFloat = 0
                    c.move(to: CGPoint(x: x, y: y0 + sin(shift) * 9))
                    while x < size.width {
                        x += 8
                        let angle: CGFloat = x / size.width * 2 * .pi * waves + shift
                        c.addLine(to: CGPoint(x: x, y: y0 + sin(angle) * 9))
                    }
                    c.strokePath()
                }
            }
        }
    }

    /// Le reflet du verre : deux traits penchés, un large et un fin, aux bords fondus, sur fond noir.
    private static func drawStreak() -> UIImage {
        Paint.draw(width: 128, height: 128) { c, size in
            c.setFillColor(UIColor.black.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setLineCap(.round)
            c.setStrokeColor(UIColor(white: 1, alpha: 0.07).cgColor)
            let lines: [(CGFloat, CGFloat)] = [(0.40, 26), (0.66, 10)]
            for (x, width) in lines {
                // Des traits de plus en plus fins, empilés : le cœur est clair, le bord s'éteint.
                for layer in 0..<10 {
                    c.setLineWidth(width * (1 - CGFloat(layer) / 10))
                    c.move(to: CGPoint(x: size.width * (x - 0.14), y: size.height * 0.8))
                    c.addLine(to: CGPoint(x: size.width * (x + 0.14), y: size.height * 0.2))
                    c.strokePath()
                }
            }
        }
    }

    /// Le reflet sur l'eau : une tache ovale très douce, sur fond noir.
    private static func drawSheen() -> UIImage {
        Paint.draw(width: 128, height: 64) { c, size in
            c.setFillColor(UIColor.black.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor)
            for layer in 0..<12 {
                let k: CGFloat = 1 - CGFloat(layer) / 12
                let w: CGFloat = size.width * 0.8 * k, h: CGFloat = size.height * 0.7 * k
                c.fillEllipse(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
            }
        }
    }
}

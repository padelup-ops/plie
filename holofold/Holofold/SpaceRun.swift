import SceneKit
import SwiftUI
import UIKit
import simd

// MARK: - La bataille spatiale
//
// Un petit jeu de tir dans le coin de l'iPhone Duo plié en équerre. Des drones arrivent du fond de l'espace, derrière
// la moitié relevée, et foncent vers le spectateur ; le vaisseau du joueur vole au-dessus de la moitié à plat, suit
// le doigt posé sur cette moitié et tire tout seul. Comme tout le reste de la scène, le jeu est redessiné pour
// l'endroit d'où le spectateur regarde : en bougeant la tête, on voit les drones arriver de côté.
//
// La règle du jeu (`SpaceRun`) ne connaît ni SceneKit ni l'interface : elle avance d'un pas de temps et dit ce qui
// s'est passé. Elle se vérifie donc sans écran (SpaceRunTests). Tout est dans le repère des objets exposés : une
// hauteur d'objet vaut 1, y = 0 est le sol, z positif vient vers le spectateur.

struct SpaceRun {
    static let id = "spacerun"

    struct Foe {
        var pos = SIMD3<Float>(0, 0, 0)
        var speed: Float = 0
        var phase: Float = 0
        var live = false
    }

    struct Bolt {
        var pos = SIMD3<Float>(0, 0, 0)
        var live = false
    }

    struct Burst {
        var pos = SIMD3<Float>(0, 0, 0)
        var age: Float = 0
        var live = false
    }

    enum Event: Equatable {
        case shot, kill, hurt, over, restart
    }

    static let foeSlots = 10
    static let boltSlots = 20
    static let burstSlots = 6
    /// Là où le vaisseau peut aller : de côté, en hauteur. Il vole toujours à la même distance du pli.
    static let xRange: ClosedRange<Float> = -0.38...0.38
    static let yRange: ClosedRange<Float> = 0.12...0.62
    static let shipZ: Float = 0.3
    /// Les drones naissent loin derrière la moitié relevée et disparaissent passé le vaisseau.
    static let spawnZ: Float = -1.3
    static let goneZ: Float = 0.62
    static let boltSpeed: Float = 2.4
    static let shotEvery: Float = 0.2
    static let foeRadius: Float = 0.08
    static let shipRadius: Float = 0.07
    static let lifeCount = 3
    /// Après la dernière vie : le temps de lire son score, puis une nouvelle partie commence toute seule.
    static let restartDelay: Float = 3
    /// Après un choc, le vaisseau clignote et ne peut plus être touché pendant ce temps.
    static let shield: Float = 1.6
    static let burstLife: Float = 0.5
    static let points = 10

    var ship = SIMD3<Float>(0, 0.32, SpaceRun.shipZ)
    /// Là où le doigt envoie le vaisseau (x, y).
    var target = SIMD2<Float>(0, 0.32)
    var foes = [Foe](repeating: Foe(), count: SpaceRun.foeSlots)
    var bolts = [Bolt](repeating: Bolt(), count: SpaceRun.boltSlots)
    var bursts = [Burst](repeating: Burst(), count: SpaceRun.burstSlots)
    var score = 0
    var lives = SpaceRun.lifeCount
    var best = 0
    /// Le temps écoulé dans la partie en cours, en secondes : la difficulté monte avec lui.
    var clock: Float = 0
    var nextFoe: Float = 1.2
    var nextShot: Float = 0.3
    var shielded: Float = 0
    /// Depuis combien de temps la partie est perdue ; `nil` pendant qu'on joue.
    var overFor: Float?
    private var dice: Dice

    init(seed: UInt64 = 1, best: Int = 0) {
        dice = Dice(seed: seed)
        self.best = best
    }

    /// Le temps entre deux drones, et leur vitesse : de plus en plus vite au fil de la partie, jusqu'à un plafond.
    var spawnEvery: Float { max(0.45, 1.25 - clock * 0.012) }
    var foeSpeed: Float { 0.42 + min(0.5, clock * 0.007) }

    /// Le doigt sur la moitié à plat, ramené à l'endroit où va le vaisseau. `u` : de -0,5 (bord gauche) à 0,5
    /// (bord droit) ; `v` : de 0 (le pli) à 1 (le bord avant). Près du pli, le vaisseau monte ; près du bord
    /// avant, il descend. Les bords de l'écran ne sont pas nécessaires : le vaisseau va au bout de sa course avant.
    static func aim(u: Float, v: Float) -> SIMD2<Float> {
        let side = u.isFinite ? max(-1, min(1, u / 0.42)) : 0
        let down = v.isFinite ? max(0, min(1, (v - 0.1) / 0.75)) : 0.5
        return SIMD2<Float>(side * xRange.upperBound, yRange.upperBound - down * (yRange.upperBound - yRange.lowerBound))
    }

    /// Une nouvelle partie. Le meilleur score reste.
    mutating func reset() {
        ship = SIMD3<Float>(target.x, target.y, SpaceRun.shipZ)
        foes = [Foe](repeating: Foe(), count: SpaceRun.foeSlots)
        bolts = [Bolt](repeating: Bolt(), count: SpaceRun.boltSlots)
        bursts = [Burst](repeating: Burst(), count: SpaceRun.burstSlots)
        score = 0
        lives = SpaceRun.lifeCount
        clock = 0
        nextFoe = 1.2
        nextShot = 0.3
        shielded = 0
        overFor = nil
    }

    /// Fait avancer le jeu de `dt` secondes et rend ce qui s'est passé (pour les sons et les vibrations).
    mutating func step(dt raw: Float) -> [Event] {
        guard raw.isFinite, raw > 0 else { return [] }
        let dt = min(raw, 0.05)
        var events: [Event] = []
        ageBursts(dt)
        if let over = overFor {
            overFor = over + dt
            if over + dt >= SpaceRun.restartDelay {
                reset()
                events.append(.restart)
            }
            return events
        }
        clock += dt

        // Le vaisseau rejoint le doigt en douceur.
        let wanted = SIMD2<Float>(max(SpaceRun.xRange.lowerBound, min(SpaceRun.xRange.upperBound, target.x)),
                                  max(SpaceRun.yRange.lowerBound, min(SpaceRun.yRange.upperBound, target.y)))
        let k = 1 - exp(-12 * dt)
        ship.x += (wanted.x - ship.x) * k
        ship.y += (wanted.y - ship.y) * k
        ship.z = SpaceRun.shipZ
        shielded = max(0, shielded - dt)

        // Il tire tout seul, droit devant lui (vers le fond).
        nextShot -= dt
        if nextShot <= 0 {
            nextShot += SpaceRun.shotEvery
            if let i = bolts.firstIndex(where: { !$0.live }) {
                bolts[i] = Bolt(pos: ship + SIMD3<Float>(0, 0, -0.1), live: true)
                events.append(.shot)
            }
        }

        // Un nouveau drone, quelque part au fond.
        nextFoe -= dt
        if nextFoe <= 0 {
            nextFoe += spawnEvery
            if let i = foes.firstIndex(where: { !$0.live }) {
                let x = SpaceRun.xRange.lowerBound + dice.unit() * (SpaceRun.xRange.upperBound - SpaceRun.xRange.lowerBound)
                let y = 0.18 + dice.unit() * 0.5
                foes[i] = Foe(pos: SIMD3<Float>(x * 0.95, y, SpaceRun.spawnZ), speed: foeSpeed * (0.85 + 0.3 * dice.unit()),
                              phase: dice.unit() * 2 * .pi, live: true)
            }
        }

        for i in foes.indices where foes[i].live {
            foes[i].pos.z += foes[i].speed * dt
            // Ils louvoient un peu de côté.
            let sway = sin(foes[i].phase + clock * 1.7) * 0.14 * dt
            foes[i].pos.x = max(SpaceRun.xRange.lowerBound, min(SpaceRun.xRange.upperBound, foes[i].pos.x + sway))
            if foes[i].pos.z > SpaceRun.goneZ { foes[i].live = false }
        }

        // Les tirs : chacun balaie le chemin parcouru pendant ce pas, pour ne jamais passer à travers un drone.
        for b in bolts.indices where bolts[b].live {
            let from = bolts[b].pos.z
            bolts[b].pos.z -= SpaceRun.boltSpeed * dt
            let to = bolts[b].pos.z
            for f in foes.indices where foes[f].live {
                let foe = foes[f].pos
                let near = simd_distance(SIMD2<Float>(foe.x, foe.y), SIMD2<Float>(bolts[b].pos.x, bolts[b].pos.y))
                    < SpaceRun.foeRadius + 0.012
                if near, foe.z >= to - SpaceRun.foeRadius, foe.z <= from + SpaceRun.foeRadius {
                    foes[f].live = false
                    bolts[b].live = false
                    score += SpaceRun.points
                    best = max(best, score)
                    explode(at: foe)
                    events.append(.kill)
                    break
                }
            }
            if bolts[b].live, to < SpaceRun.spawnZ - 0.2 { bolts[b].live = false }
        }

        // Un drone qui atteint le vaisseau lui coûte une vie.
        if shielded <= 0 {
            for f in foes.indices where foes[f].live
                && simd_distance(foes[f].pos, ship) < SpaceRun.foeRadius + SpaceRun.shipRadius {
                foes[f].live = false
                explode(at: foes[f].pos)
                lives -= 1
                shielded = SpaceRun.shield
                events.append(.hurt)
                if lives <= 0 {
                    lives = 0
                    overFor = 0
                    best = max(best, score)
                    explode(at: ship)
                    events.append(.over)
                }
                break
            }
        }
        return events
    }

    private mutating func explode(at p: SIMD3<Float>) {
        let i = bursts.firstIndex(where: { !$0.live }) ?? bursts.indices.max(by: { bursts[$0].age < bursts[$1].age }) ?? 0
        bursts[i] = Burst(pos: p, age: 0, live: true)
    }

    private mutating func ageBursts(_ dt: Float) {
        for i in bursts.indices where bursts[i].live {
            bursts[i].age += dt
            if bursts[i].age >= SpaceRun.burstLife { bursts[i].live = false }
        }
    }
}

// MARK: - Ce que le doigt et l'écran échangent avec le jeu

/// Le doigt, posé depuis le fil principal, lu par le fil qui dessine.
final class SpaceInput {
    private let lock = NSLock()
    private var aim: SIMD2<Float>?

    func set(_ new: SIMD2<Float>) {
        lock.lock()
        aim = new
        lock.unlock()
    }

    func take() -> SIMD2<Float>? {
        lock.lock()
        defer { lock.unlock() }
        let value = aim
        aim = nil
        return value
    }
}

/// Le score, les vies et le meilleur score, pour l'interface. Mis à jour sur le fil principal, et seulement quand
/// ils changent.
final class SpaceBoard: ObservableObject {
    @Published private(set) var score = 0
    @Published private(set) var lives = SpaceRun.lifeCount
    @Published private(set) var best = UserDefaults.standard.integer(forKey: SpaceBoard.bestKey)
    @Published private(set) var over = false

    static let bestKey = "spacerun.best"

    /// Pour les captures de mise au point : l'état réel de la partie dessinée.
    @Published private(set) var diagnostic = ""

    func note(_ text: String) {
        if text != diagnostic { diagnostic = text }
    }

    func apply(score: Int, lives: Int, best: Int, over: Bool) {
        if score != self.score { self.score = score }
        if lives != self.lives { self.lives = lives }
        if over != self.over { self.over = over }
        if best > self.best {
            self.best = best
            UserDefaults.standard.set(best, forKey: SpaceBoard.bestKey)
        }
    }
}

extension SpaceRun {
    static let input = SpaceInput()
    static let board = SpaceBoard()
    #if DEBUG
    /// Le nombre de parties construites (chaque exposition du jeu en construit une).
    static var built = 0
    /// Vrai pour les captures d'écran : le tableau de bord montre l'état réel de la partie.
    static let diagnose = UserDefaults.standard.string(forKey: "shot") != nil
    #endif

    // MARK: - La scène du jeu

    /// Le jeu, prêt à être exposé dans le coin. Tous les éléments sont créés d'avance (pas de création pendant la
    /// partie) : chaque image ne fait que les déplacer, les montrer ou les cacher.
    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x58C8FF)
        // Le jeu ne tourne pas sur lui-même : la rotation automatique ferait tourner tout le champ de bataille.
        e.still = true
        e.reach = 0.62
        e.spread = 0.42
        e.middle = 0.4

        let world = SCNNode()
        e.node.addChildNode(world)
        #if DEBUG
        SpaceRun.built += 1
        let instance = SpaceRun.built
        var noted = ""
        #endif

        // Les étoiles qui filent vers le spectateur : elles donnent la vitesse.
        let streak = SCNBox(width: 0.004, height: 0.004, length: 0.06, chamferRadius: 0)
        streak.materials = [Mat.glow(UIColor(hex: 0x8FA6BF), power: 0.7)]
        var starDice = Dice(seed: 41)
        let stars: [(node: SCNNode, home: SIMD3<Float>)] = (0..<36).map { _ in
            let node = SCNNode(geometry: streak)
            node.castsShadow = false
            world.addChildNode(node)
            let home = SIMD3<Float>(-0.6 + 1.2 * starDice.unit(), 0.03 + 1.15 * starDice.unit(), starDice.unit())
            return (node, home)
        }

        // Le vaisseau du joueur : un fuselage effilé, deux ailes, un cockpit et un réacteur qui brillent.
        let ship = SCNNode()
        world.addChildNode(ship)
        let hullSkin = Mat.solid(0xD9E2EC, rough: 0.35, metal: 0.6)
        let hull = SCNCone(topRadius: 0.004, bottomRadius: 0.035, height: 0.2)
        hull.radialSegmentCount = 16
        let hullNode = part(hull, hullSkin, in: ship)
        hullNode.eulerAngles.x = -.pi / 2
        let wing = SCNBox(width: 0.2, height: 0.008, length: 0.07, chamferRadius: 0.003)
        part(wing, hullSkin, at: SIMD3<Float>(0, -0.004, 0.04), in: ship)
        let fin = SCNBox(width: 0.006, height: 0.05, length: 0.05, chamferRadius: 0.002)
        part(fin, Mat.glow(UIColor(hex: 0x58C8FF), power: 1.6), at: SIMD3<Float>(0, 0.025, 0.07), in: ship)
        let cockpit = SCNSphere(radius: 0.02)
        cockpit.segmentCount = 16
        part(cockpit, Mat.glow(UIColor(hex: 0x7AF0FF), power: 2.2), at: SIMD3<Float>(0, 0.016, -0.01), in: ship)
        let engine = SCNSphere(radius: 0.024)
        engine.segmentCount = 16
        let flame = part(engine, Mat.glow(UIColor(hex: 0xFFA040), power: 3), at: SIMD3<Float>(0, 0, 0.1), in: ship)
        for side: Float in [-1, 1] {
            let tip = SCNSphere(radius: 0.01)
            part(tip, Mat.glow(UIColor(hex: 0xFF5A7A), power: 2.4), at: SIMD3<Float>(side * 0.1, -0.004, 0.05), in: ship)
        }

        // Les drones : deux pyramides tête-bêche dans un anneau, d'un rose qui tranche sur le bleu du joueur.
        let foeCore = Mat.solid(0x3A0F2A, rough: 0.4, metal: 0.5, glow: 0xFF3FA0, glowPower: 1.3)
        let ringSkin = Mat.glow(UIColor(hex: 0xFF6FC4), power: 2)
        let foes: [(node: SCNNode, spin: SCNNode)] = (0..<SpaceRun.foeSlots).map { _ in
            let node = SCNNode()
            SpaceRun.park(node)
            world.addChildNode(node)
            let spin = SCNNode()
            node.addChildNode(spin)
            let top = SCNPyramid(width: 0.1, height: 0.07, length: 0.1)
            part(top, foeCore, in: spin)
            let bottom = SCNPyramid(width: 0.1, height: 0.07, length: 0.1)
            let under = part(bottom, foeCore, in: spin)
            under.eulerAngles.x = .pi
            let ring = SCNTorus(ringRadius: 0.085, pipeRadius: 0.007)
            ring.ringSegmentCount = 32
            ring.pipeSegmentCount = 8
            part(ring, ringSkin, in: spin)
            return (node, spin)
        }

        // Les tirs : de courts traits de lumière.
        let bolt = SCNCapsule(capRadius: 0.018, height: 0.13)
        bolt.materials = [Mat.glow(UIColor(hex: 0x3DF5FF), power: 3.5)]
        let bolts: [SCNNode] = (0..<SpaceRun.boltSlots).map { _ in
            let node = SCNNode(geometry: bolt)
            node.eulerAngles.x = .pi / 2
            SpaceRun.park(node)
            node.castsShadow = false
            world.addChildNode(node)
            return node
        }

        // Les explosions : une boule de feu qui gonfle et s'éteint.
        let fire = SCNSphere(radius: 0.06)
        fire.segmentCount = 16
        fire.materials = [Mat.glow(UIColor(hex: 0xFFB040), power: 3)]
        let bursts: [SCNNode] = (0..<SpaceRun.burstSlots).map { _ in
            let node = SCNNode(geometry: fire)
            SpaceRun.park(node)
            node.castsShadow = false
            world.addChildNode(node)
            return node
        }

        var game: SpaceRun?
        var last: Float = -1
        var posted: (score: Int, lives: Int, over: Bool)?

        e.animate = { age in
            if game == nil {
                // Pour les captures d'écran (temps figé), la partie est rejouée jusqu'à cet instant, toujours la même.
                let replay = age > 0.05
                var fresh = SpaceRun(seed: replay ? 7 : UInt64(Date().timeIntervalSince1970 * 1000) | 1,
                                     best: UserDefaults.standard.integer(forKey: SpaceBoard.bestKey))
                if replay {
                    // Le vaisseau reste sur le côté droit : les drones qui arrivent ailleurs sont encore à l'écran.
                    var t: Float = 0
                    while t < min(age, 30) {
                        let aim = SpaceRun.aim(u: 0.42 - 0.06 * sin(t * 0.7), v: 0.55)
                        fresh.target = aim
                        _ = fresh.step(dt: 1 / 60)
                        t += 1 / 60
                    }
                }
                game = fresh
                last = age
            }
            guard var run = game else { return }
            // L'objet rappelé recommence son temps à zéro : c'est une nouvelle partie.
            if age + 0.05 < last { run.reset() }
            let dt = max(0, age - last)
            last = age
            if let aim = SpaceRun.input.take() { run.target = aim }
            let events = run.step(dt: dt)
            game = run

            for star in stars {
                let z = (star.home.z + age * 0.55).truncatingRemainder(dividingBy: 1)
                star.node.simdPosition = SIMD3<Float>(star.home.x, star.home.y, -1.6 + z * 2.2)
            }

            let lost = run.overFor != nil
            if lost {
                SpaceRun.park(ship)
            } else {
                ship.simdScale = SIMD3<Float>(repeating: 1)
                ship.simdPosition = run.ship
            }
            ship.eulerAngles.z = max(-0.6, min(0.6, (run.ship.x - run.target.x) * 4))
            ship.eulerAngles.x = max(-0.3, min(0.3, (run.target.y - run.ship.y) * 2))
            ship.opacity = run.shielded > 0 && sin(age * 40) > 0 ? 0.25 : 1
            flame.simdScale = SIMD3<Float>(repeating: 0.85 + 0.25 * sin(age * 37))

            for (i, foe) in run.foes.enumerated() {
                let node = foes[i].node
                guard foe.live else { SpaceRun.park(node); continue }
                node.simdScale = SIMD3<Float>(repeating: 1)
                node.simdPosition = foe.pos
                foes[i].spin.eulerAngles.y = age * 2.4 + foe.phase
                foes[i].spin.eulerAngles.z = 0.25 * sin(age * 1.3 + foe.phase)
            }
            for (i, b) in run.bolts.enumerated() {
                if b.live {
                    bolts[i].simdScale = SIMD3<Float>(repeating: 1)
                    bolts[i].simdPosition = b.pos
                } else {
                    SpaceRun.park(bolts[i])
                }
            }
            for (i, burst) in run.bursts.enumerated() {
                let node = bursts[i]
                guard burst.live else { SpaceRun.park(node); continue }
                let x = burst.age / SpaceRun.burstLife
                node.simdPosition = burst.pos
                node.simdScale = SIMD3<Float>(repeating: 0.4 + 1.8 * x)
                node.opacity = CGFloat(max(0, 1 - x))
            }

            #if DEBUG
            if SpaceRun.diagnose {
                // Pour les captures : ce que contient vraiment la partie dessinée, et l'état des nœuds à l'écran.
                let live = run.foes.indices.filter { run.foes[$0].live }
                let first = live.first.map { foes[$0].node }
                let note = String(format: "#%d/%d âge %.2f drones %d tirs %d éclats %d | drone éch %.3f→%.3f y %.2f | vaisseau x %.2f→%.2f | caché %d opac %.2f",
                                  instance, SpaceRun.built, age, live.count, run.bolts.filter { $0.live }.count,
                                  run.bursts.filter { $0.live }.count,
                                  first?.simdScale.x ?? -1, first?.presentation.simdScale.x ?? -1,
                                  first?.simdWorldPosition.y ?? -9,
                                  ship.simdPosition.x, ship.presentation.simdPosition.x,
                                  e.node.isHidden ? 1 : 0, e.node.opacity)
                if note != noted {
                    noted = note
                    DispatchQueue.main.async { SpaceRun.board.note(note) }
                }
            }
            #endif
            let now = (score: run.score, lives: run.lives, over: lost)
            let changed = posted.map { $0 != now } ?? true
            guard changed || !events.isEmpty else { return }
            posted = now
            let best = run.best
            DispatchQueue.main.async {
                SpaceRun.board.apply(score: now.score, lives: now.lives, best: best, over: now.over)
                SpaceRun.feedback(events)
            }
        }
        return e
    }

    /// Là où attend un élément qui ne sert pas : au milieu de la scène, mais si petit qu'il ne couvre aucun pixel.
    /// Il reste ainsi dans le champ et SceneKit le dessine dès l'arrivée du jeu, ce qui prépare ses matières en
    /// même temps que celles du vaisseau. Caché (`isHidden`) ou rangé hors du champ, un drone n'était préparé qu'à
    /// sa première apparition : sur les captures du simulateur, drones et tirs manquaient le plus souvent alors que
    /// la partie les comptait (le vaisseau, lui, toujours dessiné, s'affichait).
    static let parking = SIMD3<Float>(0, 0.35, -0.6)
    static let parkedScale: Float = 0.0001

    static func park(_ node: SCNNode) {
        if node.simdPosition != parking { node.simdPosition = parking }
        if node.simdScale.x != parkedScale { node.simdScale = SIMD3<Float>(repeating: parkedScale) }
    }

    /// Les sons et les vibrations, sur le fil principal.
    static func feedback(_ events: [Event]) {
        guard !events.isEmpty else { return }
        if events.contains(.over) {
            SoundBoard.shared.play(.spaceBoom, volume: 1)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        } else if events.contains(.hurt) {
            SoundBoard.shared.play(.spaceHurt, volume: 0.9)
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        } else if events.contains(.kill) {
            SoundBoard.shared.play(.spaceBoom, volume: 0.7)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else if events.contains(.shot) {
            SoundBoard.shared.play(.spaceShot, volume: 0.22)
        }
    }
}

// MARK: - Le tableau de bord

/// Le score, les vies et le meilleur score, en haut de la moitié relevée. Il ne prend aucun toucher.
struct SpaceHUD: View {
    @ObservedObject var board: SpaceBoard

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(board.score)")
                    .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: 0x7AF0FF))
                Spacer()
                HStack(spacing: 4) {
                    ForEach(0..<SpaceRun.lifeCount, id: \.self) { i in
                        Image(systemName: i < board.lives ? "heart.fill" : "heart")
                            .foregroundStyle(Color(hex: 0xFF6FC4))
                    }
                }
                .font(.footnote)
            }
            HStack {
                Text(TF("Record %@", "Best %@", "\(board.best)"))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
                Spacer()
            }
            #if DEBUG
            if SpaceRun.diagnose {
                Text(board.diagnostic)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.yellow)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            #endif
            if board.over {
                Text(T("Partie terminée", "Game over"))
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xFF6FC4))
                    .padding(.top, 8)
            } else if board.score == 0 {
                Text(T("Glissez un doigt sur la moitié à plat pour piloter. Le vaisseau tire tout seul.",
                       "Slide a finger on the flat half to steer. The ship fires on its own."))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
            }
        }
        .padding(.top, 18)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .shadow(color: Color(hex: 0x58C8FF, opacity: 0.4), radius: 8)
        .allowsHitTesting(false)
        .accessibilityIdentifier("space.hud")
    }
}

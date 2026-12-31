import Foundation

// MARK: - SISYPHE : le moteur
//
// Tu es la colline. Sisyphe pousse son rocher d'un bout à l'autre de l'écran, par-dessus la charnière.
// La moitié du fond est la colline : plus on plie le Duo, plus elle se redresse. Quand la pente est
// plus forte que lui, le rocher repart en arrière, le renverse et dévale jusqu'en bas.
// Il se relève et il recommence, un peu plus rapide et plus solide sur ses jambes à chaque chute.
// Pas de score : s'il arrive au bout, il a gagné, et tout repart du début.
//
// Tout se joue sur une seule ligne, le chemin : 0 au bord de départ, 1 au bord du sommet,
// la charnière à 0,5. Les vitesses sont en « chemins par seconde » : la partie dure donc
// pareil sur tous les écrans.
//
// Ce fichier n'utilise que Foundation : il se compile et se teste tout seul (Tests/Sisyphe).

struct SisypheEngine {
    enum Mode: Equatable { case playing, over }
    enum Hero: Equatable { case pushing, tumbling, dazed, rising, cheering }

    /// Ce qui vient de se passer, pour les sons et les vibrations.
    enum Event: Equatable {
        /// Il prend son élan : il va accélérer.
        case sprint
        /// Le rocher repart en arrière, Sisyphe résiste encore.
        case rollback
        /// Sisyphe est renversé.
        case knocked
        /// Le rocher tape en bas (force de 0 à 1).
        case bump(Double)
        /// Le rocher s'arrête, à cette hauteur (0 en bas, 1 au sommet).
        case landed(height: Double)
        /// Il est arrivé au sommet.
        case summit
    }

    // MARK: Réglages

    static let hinge = 0.5
    /// Accélération du rocher sur une pente à la verticale.
    static let gravity = 3.0
    /// Frottement de roulement, et frein proportionnel à la vitesse.
    static let friction = 0.22
    static let drag = 0.35
    /// Vitesse de recul à laquelle Sisyphe perd pied.
    static let tipSpeed = 0.07
    static let bumpSpeed = 0.12
    static let bounce = 0.22
    /// Second souffle : quand la pente le freine, il s'arc-boute et tient de plus en plus.
    static let windRate = 0.45
    static let windMax = 0.7
    static let windupTime = 0.3
    static let sprintTime = 0.55
    static let sprintBoost = 1.6
    static let riseTime = 0.45

    /// Vitesse de marche (chemins par seconde) : 6 % de plus à chaque chute. Au bout d'une trentaine
    /// de chutes, il court plus vite qu'on ne plie : il finit toujours par arriver au bout.
    static func walkSpeed(level: Int) -> Double {
        0.095 * pow(1.06, Double(min(100, max(0, level))))
    }

    /// La pente (son sinus) à laquelle il résiste sans forcer.
    static func grip(level: Int) -> Double {
        min(0.5, 0.2 + 0.022 * Double(max(0, level)))
    }

    /// Temps passé sonné par terre : il se relève plus vite avec l'habitude.
    static func dazeTime(level: Int) -> Double {
        max(0.5, 0.9 - 0.02 * Double(max(0, level)))
    }

    // MARK: Géométrie (en chemins)

    private(set) var radius = 0.105
    /// Demi-longueur de Sisyphe couché, et distance entre lui et le rocher quand il pousse.
    private(set) var heroHalf = 0.064
    private(set) var pushGap = 0.056
    private(set) var stride = 0.056
    private(set) var heroFloor = 0.09
    /// Le rocher ne descend pas plus bas (il bute sur Sisyphe) et le sommet est atteint à `topX`.
    private(set) var floorX = 0.26
    private(set) var topX = 0.86

    // MARK: État

    private(set) var mode: Mode = .playing
    private(set) var hero: Hero = .pushing
    private(set) var time = 0.0
    private(set) var stateTime = 0.0
    private(set) var rockX = 0.26
    private(set) var rockV = 0.0
    /// Angle du rocher (radians, sens des aiguilles d'une montre quand il avance).
    private(set) var rockAngle = 0.0
    private(set) var heroX = 0.1
    private(set) var heroSpin = 0.0
    private(set) var walkCycle = 0.0
    /// Pente de la colline, en degrés (0 à plat, 90 à la verticale).
    private(set) var tilt = 0.0
    /// Le nombre de chutes depuis le début, et sa forme (elle monte d'un cran à chaque chute).
    private(set) var falls = 0
    private(set) var level = 0
    /// L'effort de Sisyphe (0 à 1), pour le dessin.
    private(set) var strain = 0.0
    private(set) var overpowered = false
    private(set) var windup = 0.0
    private(set) var sprintLeft = 0.0
    private(set) var events: [Event] = []

    private var secondWind = 0.0
    private var sprintAt: Double?
    private var sinTilt = 0.0
    private var rng: UInt64

    init(seed: UInt64 = 0x51_5E_F0_1D) {
        rng = seed
        resetScene()
    }

    // MARK: Mise en place

    /// `aspect` : grand côté de l'écran divisé par le petit. `lead` et `trail` : marges à laisser
    /// aux deux bouts du chemin (encoche, coins arrondis), en fraction du grand côté.
    mutating func configure(aspect: Double, lead: Double = 0, trail: Double = 0) {
        let a = min(2.6, max(1.25, aspect))
        radius = 0.14 / a
        heroHalf = 0.085 / a
        pushGap = 0.075 / a
        stride = 0.075 / a
        heroFloor = max(0, lead) + 0.03 / a + heroHalf
        floorX = heroFloor + heroHalf + radius
        topX = 1 - max(0, trail) - 0.02 / a - radius
        // Écran trop court pour tout loger : on garde au moins un bout de colline.
        topX = max(topX, Self.hinge + radius)
        floorX = min(floorX, Self.hinge - radius * 0.6)
        heroFloor = min(heroFloor, floorX - radius - heroHalf)
        if hero != .cheering { rockX = min(max(rockX, floorX), topX) }
        placeHero()
    }

    mutating func setTilt(_ degrees: Double) {
        let t = min(90, max(0, degrees.isFinite ? degrees : 0))
        tilt = t < 4 ? 0 : t
        sinTilt = sin(tilt * .pi / 180)
    }

    /// Tout repart du début : le rocher en bas, Sisyphe reposé.
    mutating func restart() {
        mode = .playing
        falls = 0
        level = 0
        resetScene()
    }

    mutating func drainEvents() -> [Event] {
        let list = events
        events.removeAll(keepingCapacity: true)
        return list
    }

    private mutating func resetScene() {
        hero = .pushing
        stateTime = 0
        rockX = floorX
        rockV = 0
        heroSpin = 0
        strain = 0
        overpowered = false
        secondWind = 0
        windup = 0
        sprintLeft = 0
        sprintAt = nil
        placeHero()
    }

    private mutating func placeHero() {
        switch hero {
        case .pushing: heroX = rockX - radius - pushGap
        case .cheering: heroX = topX - radius - pushGap
        default: heroX = max(heroFloor, min(heroX, rockX - radius - heroHalf))
        }
    }

    // MARK: Mesures

    /// Hauteur d'un point du chemin : 0 en bas, 1 au sommet.
    func height(_ x: Double) -> Double {
        min(1, max(0, (x - floorX) / max(0.0001, topX - floorX)))
    }

    var rockHeight: Double { height(rockX) }

    /// La pente (son sinus) sous le rocher : nulle sur la moitié à plat, entière passé la charnière.
    func slope(at x: Double) -> Double {
        guard sinTilt > 0 else { return 0 }
        let start = Self.hinge - radius * 0.4
        return sinTilt * min(1, max(0, (x - start) / (radius * 0.8)))
    }

    /// La pente à laquelle il résiste en ce moment (avec son second souffle).
    var hold: Double { Self.grip(level: level) * (1 + secondWind) }

    // MARK: Une image

    mutating func tick(dt: Double) {
        guard dt > 0, dt.isFinite else { return }
        time += dt
        stateTime += dt
        let before = rockX

        switch hero {
        case .pushing:
            push(dt)
        case .tumbling:
            roll(dt)
            heroX = max(heroFloor, rockX - radius - heroHalf)
            if rockV == 0 && stateTime > 0.12 { land() }
        case .dazed:
            roll(dt)
            if rockV < -0.02 {
                tumbleAgain()
            } else if stateTime >= Self.dazeTime(level: level) {
                hero = .rising
                stateTime = 0
            }
        case .rising:
            roll(dt)
            if rockV < -0.02 {
                tumbleAgain()
            } else {
                // Il se remet debout et vient se placer derrière le rocher.
                let target = rockX - radius - pushGap
                heroX += (target - heroX) * min(1, dt * 10)
                if stateTime >= Self.riseTime { beginPush() }
            }
        case .cheering:
            // Le rocher bascule de l'autre côté et sort de l'écran.
            rockV = max(rockV, 0.3)
            rockX = min(rockX + rockV * dt, 2)
        }

        let dx = rockX - before
        rockAngle += dx / radius
        if hero == .pushing { walkCycle += dx / stride }
        if hero == .tumbling { heroSpin += dx / (heroHalf * 0.9) }
        if hero != .pushing { strain += (0 - strain) * min(1, dt * 6) }
    }

    // MARK: Il pousse

    private mutating func push(_ dt: Double) {
        let s = slope(at: rockX)
        let limit = hold
        let ratio = limit > 0 ? s / limit : 0
        if ratio > 0.3 {
            secondWind = min(Self.windMax, secondWind + Self.windRate * dt)
        } else {
            secondWind = max(0, secondWind - dt)
        }
        strain += (min(1, ratio) - strain) * min(1, dt * 8)

        // Le coup de rein : un temps d'élan, puis il fonce.
        if windup > 0 {
            windup -= dt
            if windup <= 0 {
                windup = 0
                sprintLeft = Self.sprintTime
            }
        } else if sprintLeft > 0 {
            sprintLeft = max(0, sprintLeft - dt)
        } else if let at = sprintAt, rockX >= at, ratio < 0.3 {
            sprintAt = nil
            windup = Self.windupTime
            events.append(.sprint)
        }

        if ratio < 1 {
            overpowered = false
            var target = Self.walkSpeed(level: level) * (1 - 0.7 * ratio)
            if windup > 0 {
                target *= 0.35
            } else if sprintLeft > 0 {
                target *= Self.sprintBoost
            }
            rockV += (target - rockV) * min(1, dt * 6)
        } else {
            // La pente est plus forte que lui : le rocher le repousse.
            overpowered = true
            let was = rockV
            rockV -= Self.gravity * (s - 0.4 * limit) * dt
            if was >= 0 && rockV < 0 { events.append(.rollback) }
            if rockV < -Self.tipSpeed {
                knockOver()
                return
            }
        }

        rockX += rockV * dt
        if rockX < floorX {
            rockX = floorX
            rockV = max(0, rockV)
        }
        heroX = rockX - radius - pushGap

        if rockX >= topX {
            mode = .over
            hero = .cheering
            stateTime = 0
            overpowered = false
            windup = 0
            sprintLeft = 0
            rockV = max(rockV, 0.3)
            heroX = topX - radius - pushGap
            events.append(.summit)
        }
    }

    private mutating func knockOver() {
        hero = .tumbling
        stateTime = 0
        overpowered = false
        secondWind = 0
        windup = 0
        sprintLeft = 0
        sprintAt = nil
        falls += 1
        level += 1
        heroX = max(heroFloor, rockX - radius - heroHalf)
        events.append(.knocked)
    }

    /// Le rocher s'est arrêté : Sisyphe reste un moment sonné par terre.
    private mutating func land() {
        hero = .dazed
        stateTime = 0
        events.append(.landed(height: height(rockX)))
    }

    /// Le rocher lui retombe dessus alors qu'il était par terre : la chute continue.
    private mutating func tumbleAgain() {
        hero = .tumbling
        stateTime = 0
        heroX = max(heroFloor, rockX - radius - heroHalf)
    }

    private mutating func beginPush() {
        hero = .pushing
        stateTime = 0
        rockV = 0
        heroSpin = 0
        heroX = rockX - radius - pushGap
        planSprint()
    }

    /// À partir de la 3e montée, il lui arrive d'accélérer d'un coup, quelque part sur la colline.
    private mutating func planSprint() {
        sprintAt = nil
        guard level >= 2 else { return }
        let chance = min(0.75, 0.2 + 0.06 * Double(level))
        guard random() < chance else { return }
        let from = Self.hinge + radius * 0.6
        let to = topX - (topX - Self.hinge) * 0.2
        let at = from + (to - from) * random()
        if at > rockX + 0.02 { sprintAt = at }
    }

    // MARK: Le rocher roule tout seul

    private mutating func roll(_ dt: Double) {
        let pull = Self.gravity * slope(at: rockX)
        var v = rockV
        if v == 0 {
            // À l'arrêt : il ne repart que si la pente est plus forte que le frottement.
            if pull > Self.friction { v = -(pull - Self.friction) * dt }
        } else {
            let direction = v > 0 ? 1.0 : -1.0
            let next = v + (-pull - direction * Self.friction - v * Self.drag) * dt
            v = (next * v <= 0 && pull <= Self.friction) ? 0 : next
        }
        rockV = v
        rockX += v * dt
        if rockX <= floorX {
            rockX = floorX
            if rockV < -Self.bumpSpeed {
                events.append(.bump(min(1, -rockV / 1.2)))
                rockV = -rockV * Self.bounce
            } else if rockV < 0 {
                rockV = 0
            }
        }
    }

    // MARK: Hasard (toujours le même pour une même graine)

    private mutating func random() -> Double {
        rng &+= 0x9E37_79B9_7F4A_7C15
        var z = rng
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}

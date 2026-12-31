import Foundation

// Le monde du jeu : une plaine à gauche de la charnière, un versant à droite, un rocher, et Sisyphe qui le pousse
// vers le sommet. Le joueur est la colline : l'angle du pli (`fold`) est la pente du versant.
// Tout est mesuré le long du sol, en « petits côtés d'écran » : 1 = la hauteur de l'écran tenu couché.
// Ce fichier ne dépend que de Foundation : les essais (Tests/main.swift) le font tourner sans écran.

enum Mode: String {
    /// Sans fin et sans score : au sommet, le rocher repart tout seul, comme dans le mythe.
    case eternity
    /// On marque des points à chaque chute ; la partie s'arrête si Sisyphe atteint le sommet.
    case challenge
}

/// Ce que fait Sisyphe.
enum Act: Equatable {
    case walking     // il rejoint le rocher
    case pushing     // il pousse
    case straining   // la pente est trop forte : il peine, ses pieds glissent
    case waiting     // la pente est levée devant lui : il attend, agacé
    case tumbling    // il a lâché prise et dévale avec le rocher
    case dazed       // sonné, sur le dos
    case rising      // il se relève
    case cheering    // au sommet
}

/// Ce qui vient d'arriver, pour le son, les vibrations et les textes à l'écran.
enum Happening: Equatable {
    case step
    case strain
    case slip(points: Int, surprise: Bool, close: Bool)
    case bump(Double)
    case squash
    case dazed
    case up
    case push
    case summit
    case curse
    case free
    case grumble
}

/// Un grain de poussière, une goutte de sueur, une bouffée de colère.
struct Bit {
    enum Kind { case dust, sweat, puff, chip }
    var kind: Kind
    var x: Double       // le long du sol
    var y: Double       // au-dessus du sol
    var vx: Double
    var vy: Double
    var age = 0.0
    var life: Double
    var size: Double
}

struct World {
    // MARK: Réglages

    static let radius = 0.105          // rayon du rocher
    static let reach = 0.10            // de la hanche de Sisyphe au bord du rocher, bras tendus
    static let border = 0.035          // largeur des bandes noires de chaque côté
    static let stride = 0.14           // chemin parcouru en deux pas
    static let gravity = 3.0
    static let rollPushed = 0.12       // ce que le rocher oppose quand on le pousse
    static let rollPlain = 0.55        // ce que la plaine oppose au rocher lâché
    static let rollFlank = 0.22        // ce que le versant lui oppose
    static let grip = 2.0              // ce que les pieds retiennent quand ils glissent
    static let slipSpeed = 0.22        // au-delà, il lâche prise
    static let flatLimit = 3.5 * Double.pi / 180
    /// L'angle de pli le plus grand dont le jeu tienne compte.
    static let maxFold = 75 * Double.pi / 180

    // MARK: Le terrain

    let width: Double
    let mode: Mode

    var hinge: Double { width / 2 }
    /// Le plus à gauche que Sisyphe puisse aller.
    var floorLeft: Double { World.border + 0.14 }
    /// Où se tient le centre du rocher quand il est au sommet.
    var summit: Double { width - World.border - 0.088 - World.radius }

    // MARK: L'état

    var b: Double                 // centre du rocher
    var vb = 0.0
    var turn = 0.0                // rotation du rocher (radians, sens trigonométrique)
    var h: Double                 // hanches de Sisyphe
    var act = Act.pushing
    var actTime = 0.0
    var gait = 0.0                // phase de la marche, 0…1
    var spin = 0.0                // rotation de Sisyphe quand il dévale
    var squash = 0.0              // écrasé contre le bord : 1, puis retour à 0
    var stamina = 1.0
    var rage = 0.0
    var fold = 0.0                // pente du versant, lissée
    private var foldSlow = 0.0    // la même, lissée plus lentement : l'écart mesure la secousse
    var peak = 0.0                // le plus haut atteint pendant cette montée, 0…1
    private var raisedAt: Double?
    private var cursed = false
    private var stalled = 0.0
    private var stepped = 0.0
    private var sweat = 0.0
    private var dust = 0.0
    private var steam = 0.0

    var falls = 0
    var score = 0
    var days = 1
    var over = false
    var time = 0.0
    var shake = 0.0
    var lastPoints = 0
    var happenings: [Happening] = []
    var bits: [Bit] = []
    private var dice = Dice(11)

    init(width: Double, mode: Mode) {
        self.width = max(1.2, width)
        self.mode = mode
        b = 0.42
        h = 0.42 - World.radius - World.reach
    }

    // MARK: Le niveau

    /// La difficulté : elle monte à chaque chute dans le Défi, à peine dans l'Éternité.
    var level: Double {
        mode == .challenge ? Double(falls) : min(Double(falls), 8) * 0.25
    }

    /// La vitesse à laquelle il pousse sur le plat.
    var pace: Double {
        min(0.42, 0.12 * (1 + 0.10 * level)) * (1 + 0.5 * rage)
    }

    /// La pente qu'il arrive encore à tenir.
    var holdAngle: Double {
        min(30, 9 + 1.1 * level) * Double.pi / 180
    }

    private var dazeTime: Double {
        max(0.7, 1.5 - 0.05 * level)
    }

    /// La pente du sol à cet endroit : nulle sur la plaine, celle du pli sur le versant.
    func slope(at x: Double) -> Double {
        fold * smoothstep((x - (hinge - 0.02)) / 0.04)
    }

    /// Où en est le rocher sur le versant : 0 au pied, 1 au sommet.
    var progress: Double {
        clamp((b - hinge) / (summit - hinge), 0, 1)
    }

    var onFlank: Bool { b > hinge + 0.02 }

    // MARK: Le temps qui passe

    /// Avance le monde de `dt` secondes. `foldTarget` est l'angle du pli en radians (0 = à plat).
    mutating func advance(_ dt: Double, fold foldTarget: Double) {
        var left = min(max(dt, 0), 0.1)
        let target = clamp(foldTarget, 0, World.maxFold)
        while left > 1e-6 {
            let d = min(left, 1.0 / 120)
            tick(d, target)
            left -= d
        }
    }

    private mutating func tick(_ d: Double, _ target: Double) {
        time += d
        actTime += d
        fold += (target - fold) * (1 - exp(-d / 0.045))
        foldSlow += (fold - foldSlow) * (1 - exp(-d / 0.16))
        shake = max(0, shake - d * 3.2)
        squash = max(0, squash - d * 3.5)

        let before = h
        switch act {
        case .pushing, .straining: push(d)
        case .walking: walk(d)
        case .waiting: wait(d)
        case .tumbling: tumble(d)
        case .dazed: daze(d)
        case .rising: rise(d)
        case .cheering: cheer(d)
        }
        turn -= vb * d / World.radius

        // Les pas : la phase avance avec le chemin parcouru, pour que les pieds ne patinent pas.
        if act == .pushing || act == .walking || act == .straining {
            let moved = abs(h - before)
            let old = gait
            gait = (gait + moved / World.stride).truncatingRemainder(dividingBy: 1)
            if (old < 0.5) != (gait < 0.5) && moved > 0 {
                stepped += 1
                happenings.append(.step)
            }
        }
        age(d)
    }

    // MARK: Pousser

    private mutating func push(_ d: Double) {
        let hold = holdAngle
        let th = slope(at: b)
        let pull = World.gravity * sin(th)
        let strength = World.gravity * sin(hold) + World.rollPushed
        // Plus la pente approche de sa limite, plus il ralentit.
        let ease = max(0, 1 - 0.9 * pow(min(1, sin(th) / sin(hold)), 1.5))
        let force = clamp(14 * (pace * ease - vb), 0, strength)
        var acc = force - pull
        if vb > 1e-4 {
            acc -= World.rollPushed
        } else if vb < -1e-4 {
            acc += World.rollPushed + World.grip * -vb
        } else if abs(acc) <= World.rollPushed {
            acc = 0
        } else {
            acc -= World.rollPushed * (acc > 0 ? 1 : -1)
        }
        let old = vb
        vb += acc * d
        if old < 0 && vb > 0 && pull > strength { vb = 0 }
        b += vb * d
        h = b - World.radius - World.reach

        // Bloqué par le bord gauche : il ne peut pas reculer plus loin.
        if h < floorLeft {
            h = floorLeft
            b = h + World.radius + World.reach
            vb = max(vb, 0)
        }

        if onFlank {
            peak = max(peak, progress)
            if fold > World.flatLimit && raisedAt == nil { raisedAt = time }
        } else if vb >= 0 && b < hinge + 0.01 {
            // Une nouvelle montée commence au pied du versant.
            peak = 0
            raisedAt = nil
        }

        let hard = th > hold * 0.92 || vb < -0.01
        if hard && act == .pushing {
            act = .straining
            actTime = 0
            happenings.append(.strain)
        } else if !hard && act == .straining && actTime > 0.25 {
            act = .pushing
            actTime = 0
        }

        if act == .straining {
            if onFlank {
                let excess = clamp((pull - World.gravity * sin(hold)) / (World.gravity * 0.15), 0, 1)
                stamina -= d * (0.25 + 1.2 * excess)
            }
            sweat += d * 7
            if sweat >= 1 {
                sweat -= 1
                bits.append(Bit(kind: .sweat, x: h + 0.04, y: 0.19, vx: dice.range(-0.25, 0.05), vy: dice.range(0.15, 0.4),
                                life: 0.55, size: dice.range(0.008, 0.012)))
            }
            if vb < -0.02 {
                dust += d * 14
                if dust >= 1 {
                    dust -= 1
                    bits.append(Bit(kind: .dust, x: h - 0.03, y: 0.008, vx: dice.range(-0.2, -0.05), vy: dice.range(0.05, 0.2),
                                    life: 0.45, size: dice.range(0.008, 0.016)))
                }
            }
            rage = min(1, rage + d * 0.12)
        } else {
            stamina = min(1, stamina + d * 0.6)
            if fold < World.flatLimit { rage = max(0, rage - d * 0.08) }
        }

        // Au pied d'une pente qu'il ne peut pas monter : il finit par attendre.
        if !onFlank && fold > hold && abs(vb) < 0.02 {
            stalled += d
            if stalled > 1.2 {
                stalled = 0
                act = .waiting
                actTime = 0
                happenings.append(.grumble)
                return
            }
        } else {
            stalled = 0
        }

        // Il lâche prise : pente bien trop forte, forces épuisées, ou secousse.
        let jolt = fold - foldSlow > max(0.14, hold * 0.45) && fold > hold * 0.5
        if onFlank && (vb < -World.slipSpeed || stamina <= 0 || jolt) {
            slip()
            return
        }

        if b >= summit {
            b = summit
            vb = 0
            act = .cheering
            actTime = 0
            happenings.append(.summit)
        }
    }

    private mutating func slip() {
        let close = peak >= 0.88
        let surprise = raisedAt.map { time - $0 <= 1.2 } ?? true
        var points = 0
        if peak > 0.04 {
            points = max(5, Int((100 * pow(peak, 1.6) / 5).rounded()) * 5)
            points *= (surprise ? 2 : 1) * (close ? 3 : 1)
        }
        falls += 1
        score += points
        lastPoints = points
        happenings.append(.slip(points: points, surprise: surprise && points > 0, close: close))
        act = .tumbling
        actTime = 0
        stamina = 1
        peak = 0
        raisedAt = nil
        vb = min(vb, -0.14)
        shake = max(shake, 0.35)
        for _ in 0..<6 {
            bits.append(Bit(kind: .dust, x: h + dice.range(-0.03, 0.05), y: 0.01, vx: dice.range(-0.3, 0.2), vy: dice.range(0.1, 0.35),
                            life: 0.5, size: dice.range(0.01, 0.018)))
        }
    }

    // MARK: Le rocher lâché

    /// Le rocher roule tout seul : la pente l'entraîne, le sol le freine.
    private mutating func roll(_ d: Double) {
        let th = slope(at: b)
        var acc = -World.gravity * sin(th)
        if cursed && b > hinge { acc -= 1.3 }
        let brake = b < hinge ? World.rollPlain : World.rollFlank
        if abs(vb) < 0.004 && abs(acc) <= brake {
            vb = 0
            return
        }
        let old = vb
        let direction = abs(vb) >= 0.004 ? (vb > 0 ? 1.0 : -1.0) : (acc > 0 ? 1.0 : -1.0)
        acc -= brake * direction + 0.15 * vb
        vb += acc * d
        if old * vb < 0 && abs(World.gravity * sin(th)) <= brake { vb = 0 }
        b += vb * d
        if b > summit {
            b = summit
            vb = min(vb, 0)
        }
        if cursed && b <= hinge { cursed = false }
    }

    /// Le rocher ne traverse pas Sisyphe : il le pousse, ou l'emporte s'il arrive vite.
    private mutating func collide(carry: Bool) {
        let gap = carry ? 0.07 : 0.02
        guard b - World.radius - gap < h else { return }
        if !carry && vb < -0.18 {
            act = .tumbling
            actTime = 0
            shake = max(shake, 0.3)
            happenings.append(.bump(0.4))
        }
        h = b - World.radius - gap
        if h < floorLeft {
            // Coincé contre le bord : le rocher rebondit sur lui.
            h = floorLeft
            b = h + World.radius + gap
            if vb < -0.12 {
                let hit = min(1, -vb / 1.2)
                happenings.append(.bump(hit))
                happenings.append(.squash)
                squash = 1
                shake = max(shake, 0.4 + 0.6 * hit)
                for _ in 0..<8 {
                    bits.append(Bit(kind: .chip, x: h + dice.range(0, 0.12), y: dice.range(0.02, 0.16),
                                    vx: dice.range(0.1, 0.7), vy: dice.range(0.2, 0.8), life: 0.6, size: dice.range(0.006, 0.012)))
                }
                vb = -vb * 0.3
            } else {
                vb = max(vb, 0)
            }
        }
    }

    private mutating func tumble(_ d: Double) {
        roll(d)
        collide(carry: true)
        spin -= vb * d / 0.085
        dust += d * abs(vb) * 30
        if dust >= 1 {
            dust -= 1
            bits.append(Bit(kind: .dust, x: h + dice.range(-0.04, 0.04), y: 0.01, vx: dice.range(-0.1, 0.3), vy: dice.range(0.08, 0.3),
                            life: 0.5, size: dice.range(0.008, 0.018)))
        }
        if abs(vb) < 0.05 && actTime > 0.3 {
            act = .dazed
            actTime = 0
            happenings.append(.dazed)
        }
    }

    private mutating func daze(_ d: Double) {
        roll(d)
        collide(carry: false)
        if act == .dazed && actTime > dazeTime {
            act = .rising
            actTime = 0
            happenings.append(.up)
        }
    }

    private mutating func rise(_ d: Double) {
        roll(d)
        collide(carry: false)
        if act == .rising && actTime > 0.45 {
            act = .walking
            actTime = 0
        }
    }

    private mutating func walk(_ d: Double) {
        roll(d)
        collide(carry: false)
        guard act == .walking else { return }
        let goal = max(floorLeft, b - World.radius - World.reach)
        let speed = 0.16 + pace * 1.6
        let gapToGoal = goal - h
        if abs(gapToGoal) <= speed * d {
            h = goal
            if abs(vb) < 0.05 {
                act = .pushing
                actTime = 0
                stalled = 0
                happenings.append(.push)
            }
        } else {
            h += (gapToGoal > 0 ? 1 : -1) * speed * d
        }
        if fold < World.flatLimit { rage = max(0, rage - d * 0.05) }
    }

    private mutating func wait(_ d: Double) {
        roll(d)
        collide(carry: false)
        guard act == .waiting else { return }
        rage = min(1, rage + d * 0.22)
        steam += d * 3
        if steam >= 1 {
            steam -= 1
            bits.append(Bit(kind: .puff, x: h + 0.01, y: 0.235, vx: dice.range(-0.05, 0.05), vy: dice.range(0.1, 0.2),
                            life: 0.8, size: dice.range(0.012, 0.02)))
        }
        if fold < holdAngle * 0.8 {
            act = .walking
            actTime = 0
        }
    }

    private mutating func cheer(_ d: Double) {
        if mode == .challenge {
            if !over && actTime > 0.1 {
                over = true
                happenings.append(.free)
            }
            return
        }
        if actTime > 1.9 {
            // Le mythe : à peine posé, le rocher repart.
            days += 1
            cursed = true
            vb = -0.3
            act = .tumbling
            actTime = 0
            happenings.append(.curse)
            shake = max(shake, 0.5)
        }
    }

    private mutating func age(_ d: Double) {
        guard !bits.isEmpty else { return }
        for i in bits.indices {
            bits[i].age += d
            bits[i].x += bits[i].vx * d
            bits[i].y += bits[i].vy * d
            switch bits[i].kind {
            case .sweat, .chip: bits[i].vy -= 1.6 * d
            case .dust: bits[i].vy -= 0.5 * d
            case .puff: bits[i].vx *= 1 - d
            }
            if bits[i].y < 0 {
                bits[i].y = 0
                bits[i].vy = 0
            }
        }
        bits.removeAll { $0.age >= $0.life }
    }

    /// Vide la liste de ce qui vient d'arriver.
    mutating func drain() -> [Happening] {
        let out = happenings
        happenings.removeAll(keepingCapacity: true)
        return out
    }
}

import SwiftUI

extension Theme {
    static let sisyphe = Color(hex: 0xE8603F)
}

// MARK: - SISYPHE : la partie
//
// Pas de menu, pas de score : le bonhomme pousse son rocher, on plie, le rocher le renverse,
// il se relève et il recommence. S'il arrive au bout, il saute de joie et tout repart du début.
//
// Fait le lien entre le moteur (SisypheEngine), la charnière ou le doigt, les sons et l'écran.
// Sur un iPhone Duo, la pente est l'angle de la charnière. Sur les autres iPhone, on glisse le doigt
// vers le haut, et l'écran dessine lui-même la moitié de feuille qui se relève.

@Observable
final class SisypheGame {
    /// Poussière et gouttes de sueur. x en chemins, y en hauteurs d'écran au-dessus du sol.
    struct Puff {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        var size: Double
        var life: Double
        var sweat = false
        var age = 0.0
    }

    private(set) var frame = 0
    /// Vrai quand une charnière ouverte fait la pente. Sinon, c'est le doigt.
    private(set) var hasHinge = false
    /// Tant qu'il n'est pas tombé une fois, on explique le geste.
    private(set) var needsHint = true
    /// Le nombre de montées qui comptent comme une partie jouée : avant d'arriver au bout,
    /// il a été renversé au moins trois fois, chaque fois par un nouveau geste du joueur.
    /// (S'il arrive au bout tout seul, téléphone posé à plat, ça ne compte pas.)
    private(set) var plays = 0

    // Lus à chaque image par le dessin.
    @ObservationIgnored private(set) var engine = SisypheEngine(seed: UInt64(Date().timeIntervalSince1970 * 1000))
    @ObservationIgnored private(set) var puffs: [Puff] = []
    @ObservationIgnored private(set) var shake = 0.0
    /// La pente lissée (degrés), celle que voit le moteur.
    @ObservationIgnored private(set) var tilt = 0.0
    /// La feuille qui blanchit avant de recommencer (0 à 1).
    @ObservationIgnored private(set) var fade = 0.0
    @ObservationIgnored private var hingeTilt = 0.0
    @ObservationIgnored private var fingerTilt = 0.0
    @ObservationIgnored private var fingerDown = false
    @ObservationIgnored private var simulatedHinge = false
    /// La colline est dressée (un geste en cours), et ce geste n'a encore renversé personne.
    @ObservationIgnored private var lifted = false
    @ObservationIgnored private var freshLift = false
    /// Les chutes de cette montée dues à un nouveau geste.
    @ObservationIgnored private var knocks = 0
    @ObservationIgnored private var restartIn = 0.0
    @ObservationIgnored private var dustClock = 0.0
    @ObservationIgnored private var sweatClock = 0.0
    @ObservationIgnored private var spark: UInt64 = 0x2545_F491_4F6C_DD1D
    #if DEBUG
    @ObservationIgnored private var demoFold = false
    @ObservationIgnored private var demoHold = 0.0
    @ObservationIgnored private var demoCycle = 0
    #endif

    #if DEBUG
    init() {
        // En démo, la charnière est jouée par l'app : on dessine la feuille qui se relève.
        simulatedHinge = Demo.hingeFrames != nil || Demo.isScene("sisyphe")
    }
    #endif

    /// Vrai si l'écran doit dessiner lui-même la feuille qui se relève (pas de vraie charnière).
    var drawsFold: Bool { !hasHinge || simulatedHinge }

    /// L'image du moment : tout ce que lit le dessin, copié.
    /// SwiftUI ne redessine la feuille que s'il voit une valeur changer. Quand le dessin lisait
    /// le jeu « en direct », rien ne changeait à ses yeux et l'écran restait figé.
    struct Picture {
        let engine: SisypheEngine
        let puffs: [Puff]
        let shake: Double
        let fade: Double
    }

    var picture: Picture { Picture(engine: engine, puffs: puffs, shake: shake, fade: fade) }

    // MARK: Mise en page

    func configure(size: CGSize, leading: CGFloat, trailing: CGFloat) {
        guard size.width > 0, size.height > 0 else { return }
        engine.configure(aspect: Double(size.width / size.height),
                         lead: Double((leading + 6) / size.width),
                         trail: Double((trailing + 6) / size.width))
    }

    // MARK: Charnière et doigt

    /// Angle de la charnière en degrés (180 = à plat), ou nil si l'appareil n'en a pas.
    func hinge(_ degrees: Double?) {
        // Pas de charnière, ou Duo fermé (on joue sur l'écran extérieur) : la colline se fait au doigt.
        guard let degrees, HingeMapping.isOpen(degrees) else {
            if hasHinge { hasHinge = false }
            return
        }
        if !hasHinge { hasHinge = true }
        hingeTilt = min(90, max(0, 180 - degrees))
    }

    /// Le doigt glisse vers le haut : `up` va de 0 (à plat) à 1 (colline bien dressée).
    func drag(up: Double) {
        fingerDown = true
        fingerTilt = min(1, max(0, up)) * 75
    }

    func release() {
        fingerDown = false
    }

    // MARK: Une image

    func tick(dt: Double) {
        frame &+= 1
        var target = hasHinge ? hingeTilt : (fingerDown ? fingerTilt : 0)
        #if DEBUG
        if Demo.isScene("sisyphe") && Demo.hingeFrames == nil { target = demoTilt(dt) }
        #endif
        // Un geste : la colline passe de « à plat » à « dressée ».
        if target >= 15 {
            if !lifted {
                lifted = true
                freshLift = true
            }
        } else if target <= 3 {
            lifted = false
        }
        tilt += (target - tilt) * min(1, dt * (hasHinge ? 30 : 18))
        if target == 0 && tilt < 0.3 { tilt = 0 }
        engine.setTilt(tilt)
        engine.tick(dt: dt)
        for event in engine.drainEvents() { handle(event) }
        animate(dt)

        if engine.mode == .over {
            // Il saute de joie, la feuille blanchit, et on repart du début.
            restartIn -= dt
            fade = min(1, max(0, 1 - restartIn / 0.4))
            if restartIn <= 0 {
                engine.restart()
                puffs.removeAll()
            }
        } else if fade > 0 {
            fade = max(0, fade - dt * 2.5)
        }
    }

    private func handle(_ event: SisypheEngine.Event) {
        switch event {
        case .landed:
            break
        case .sprint:
            SoundPlayer.shared.play(.whoosh, volume: 0.45)
            Haptics.tap()
        case .rollback:
            SoundPlayer.shared.play(.tock, volume: 0.4)
        case .knocked:
            if needsHint { needsHint = false }
            if freshLift {
                freshLift = false
                knocks += 1
            }
            SoundPlayer.shared.play(.thud, volume: 0.8)
            Haptics.tap()
            burst(at: engine.heroX, count: 6, speed: 0.18)
        case .bump(let strength):
            SoundPlayer.shared.play(.clunk, volume: Float(0.35 + 0.6 * strength))
            Haptics.correct(subtle: strength < 0.5)
            shake = max(shake, strength)
            burst(at: engine.rockX - engine.radius * 0.6, count: 4 + Int(strength * 8), speed: 0.12 + 0.2 * strength)
        case .summit:
            if knocks >= 3 { plays += 1 }
            knocks = 0
            restartIn = 2.2
            SoundPlayer.shared.play(.win, volume: 0.7)
            Haptics.success()
        }
    }

    // MARK: Poussière, sueur, secousse

    private func animate(_ dt: Double) {
        if shake > 0 { shake = max(0, shake - dt * 3.5) }

        for i in puffs.indices {
            puffs[i].age += dt
            puffs[i].x += puffs[i].vx * dt
            puffs[i].y += puffs[i].vy * dt
            if puffs[i].sweat {
                puffs[i].vy -= 0.9 * dt
            } else {
                puffs[i].vx *= pow(0.2, dt)
                puffs[i].vy *= pow(0.3, dt)
            }
        }
        puffs.removeAll { $0.age >= $0.life || $0.y < -0.01 }

        // Le rocher qui dévale soulève de la poussière.
        if engine.hero != .pushing && engine.hero != .cheering && abs(engine.rockV) > 0.3 {
            dustClock -= dt
            if dustClock <= 0 {
                dustClock = 0.045
                puffs.append(Puff(x: engine.rockX + engine.radius * 0.3, y: 0.005, vx: 0.05 + 0.05 * rand(),
                                  vy: 0.05 + 0.08 * rand(), size: 0.012 + 0.014 * rand(), life: 0.45 + 0.25 * rand()))
            }
        }
        // Quand il peine, il transpire.
        if engine.hero == .pushing && engine.strain > 0.45 {
            sweatClock -= dt
            if sweatClock <= 0 {
                sweatClock = 0.16
                puffs.append(Puff(x: engine.heroX + engine.pushGap * 0.2, y: 0.17, vx: -0.05 - 0.05 * rand(),
                                  vy: 0.16 + 0.1 * rand(), size: 0.007, life: 0.6, sweat: true))
            }
        }
        if puffs.count > 80 { puffs.removeFirst(puffs.count - 80) }
    }

    private func burst(at x: Double, count: Int, speed: Double) {
        for _ in 0..<count {
            puffs.append(Puff(x: x, y: 0.004, vx: (rand() - 0.5) * speed, vy: 0.04 + speed * rand(),
                              size: 0.012 + 0.018 * rand(), life: 0.4 + 0.4 * rand()))
        }
    }

    /// Petit hasard pour le dessin seulement (le moteur a le sien).
    private func rand() -> Double {
        spark ^= spark << 13
        spark ^= spark >> 7
        spark ^= spark << 17
        return Double(spark >> 11) / Double(1 << 53)
    }

    // MARK: Démo

    #if DEBUG
    /// Le jeu se joue tout seul : une chute de haut, puis une chute de mi-pente où la colline
    /// reste dressée un bon moment (pour la voir sur les captures). Rend la pente voulue, en degrés.
    private func demoTilt(_ dt: Double) -> Double {
        let threshold = demoCycle % 2 == 0 ? 0.8 : 0.55
        if !demoFold && engine.hero == .pushing && engine.rockHeight >= threshold {
            demoFold = true
            demoHold = demoCycle % 2 == 0 ? 0 : 3.2
        }
        if demoFold && (engine.hero == .dazed || engine.hero == .rising || (engine.hero == .pushing && engine.rockHeight < 0.45)) {
            demoHold -= dt
            if demoHold <= 0 {
                demoFold = false
                demoCycle += 1
            }
        }
        return demoFold ? 54 : 0
    }
    #endif
}

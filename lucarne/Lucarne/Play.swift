import Foundation

// MARK: - Une partie en cours

/// Une partie qui tourne : elle avance dans la boucle d'affichage 3D (un autre fil que l'interface), reçoit les gestes
/// du joueur depuis l'interface, et rend à chaque image une copie de son état.
final class Play {
    private let lock = NSLock()
    private var match = Match()
    private var pending: [Match.Action] = []
    private var bot: Bot?
    private var lastTime: TimeInterval?
    private var carry = 0.0
    private var halted = false
    private var restartIn = 0.0
    private var pulled: (angle: Double, power: Double)?
    /// La partie de l'accueil : elle recommence toute seule quand le ballon est sorti.
    private let loops: Bool
    /// Le film de présentation : la frappe du robot s'arme sous nos yeux, comme un doigt qui tire en arrière.
    private let aims: Bool
    private var aimFor = 0
    private var count = 0

    /// Le nombre de pas de jeu joués depuis le début (le journal du film s'en sert).
    var ticks: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    /// Un temps fort : quelques secondes de jeu autour d'un but ou d'un beau geste, gardées pour le ralenti de fin de partie.
    private struct Clip {
        var frames: [Match]
        /// C'est un but (sinon, un beau geste en plein jeu).
        let goal: Bool
        /// Le geste qui lui donne son nom, le niveau où il a eu lieu, et ce qu'il a rapporté (pour garder les meilleurs).
        var trick: Trick
        let level: Int
        var worth: Int
        /// Images encore à enregistrer après le geste.
        var left: Int
        let order: Int
    }

    /// Les dernières secondes de jeu, en continu : c'est là qu'on découpe un temps fort quand il se produit.
    private var tape: [Match] = []
    private var clips: [Clip] = []
    private var open: Clip?
    private var taken = 0
    /// Le ralenti de fin de partie : quel temps fort, et où on en est dedans.
    private var replaying = false
    private var reel = 0
    private var reelAt = 0.0

    /// Ce qui vient de se passer (sons, vibrations, fin de partie), rendu sur le fil de l'interface.
    var onEvents: (([Match.Event], Match) -> Void)?

    /// `pace` : la vitesse du ballon réglée par le joueur. `calm` : le tutoriel, où l'équipe d'en face ne bouge pas.
    init(bot: Bot? = nil, loops: Bool = false, pace: Double = 1, calm: Bool = false, aims: Bool = false) {
        self.bot = bot
        self.loops = loops
        self.aims = aims
        match.pace = pace
        match.calm = calm
    }

    /// Le film : la jauge de feu déjà remplie (en partie ou en entier) au coup d'envoi.
    func prime(gauge: Double) {
        lock.lock()
        match.gauge = max(0, min(1, gauge))
        lock.unlock()
    }

    /// Change la vitesse du ballon en cours de partie (le curseur du menu pause).
    func tune(pace: Double) {
        lock.lock()
        match.pace = pace
        lock.unlock()
    }

    /// L'état de la partie en ce moment.
    var now: Match {
        lock.lock()
        defer { lock.unlock() }
        return match
    }

    /// La frappe que le joueur est en train d'armer (son doigt tire en arrière), pour la montrer dans la scène.
    var pull: (angle: Double, power: Double)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return pulled
        }
        set {
            lock.lock()
            pulled = newValue
            lock.unlock()
        }
    }

    func send(_ action: Match.Action) {
        lock.lock()
        guard !halted else {
            lock.unlock()
            return
        }
        // Les élans d'un même balayage qui n'ont pas encore été joués s'additionnent : aucun mouvement du doigt n'est perdu.
        if case .nudge(let dx, let dy) = action, case .nudge(let ox, let oy)? = pending.last {
            pending[pending.count - 1] = .nudge(dx: ox + dx, dy: oy + dy)
        } else if pending.count < 4 {
            pending.append(action)
        }
        lock.unlock()
    }

    /// Met la partie en pause (ou la fige pour une capture d'écran).
    func halt(_ on: Bool) {
        lock.lock()
        halted = on
        if on { pending = [] }
        lock.unlock()
    }

    /// Lance le ralenti des temps forts (à la fin de la partie). Sans temps fort, il ne se passe rien.
    func startReplay() {
        lock.lock()
        if let last = open {
            clips.append(last)
            open = nil
        }
        clips.sort { $0.order < $1.order }
        replaying = !clips.isEmpty
        reel = 0
        reelAt = 0
        lock.unlock()
    }

    /// Le temps fort qu'on est en train de revoir : son rang, combien il y en a, son geste et son niveau.
    var highlight: (index: Int, count: Int, trick: Trick, level: Int)? {
        lock.lock()
        defer { lock.unlock() }
        guard replaying, reel < clips.count else { return nil }
        return (reel + 1, clips.count, clips[reel].trick, clips[reel].level)
    }

    /// Fait avancer la partie jusqu'à l'heure `time` de la boucle d'affichage.
    func advance(at time: TimeInterval) -> (Match, [Match.Event]) {
        lock.lock()
        let elapsed = min(0.1, lastTime.map { time - $0 } ?? 0)
        lastTime = time
        if replaying, reel < clips.count {
            // Le ralenti : les temps forts défilent l'un après l'autre, un peu moins vite que le jeu, et recommencent.
            reelAt += elapsed * 60 * 0.7
            let frames = clips[reel].frames
            if Int(reelAt) >= frames.count + 30 {
                reel = (reel + 1) % clips.count
                reelAt = 0
            }
            let shown = clips[reel].frames[min(clips[reel].frames.count - 1, Int(reelAt))]
            lock.unlock()
            return (shown, [])
        }
        var events: [Match.Event] = []
        if !halted {
            carry += elapsed
            while carry >= Match.dt {
                carry -= Match.dt
                events += tick()
            }
        }
        let shown = match
        lock.unlock()
        if !events.isEmpty, let onEvents {
            DispatchQueue.main.async { onEvents(events, shown) }
        }
        return (shown, events)
    }

    /// Captures d'écran : le robot joue `seconds` secondes d'un coup (ou jusqu'à ce que le ballon sorte).
    /// Avec `untilAim`, il s'arrête dès que le jeu se fige dans la surface, frappe à armer.
    func fastForward(seconds: Double, bot player: Bot = Bot(), untilAim: Bool = false) {
        lock.lock()
        let kept = bot
        bot = player
        var left = Int(seconds / Match.dt)
        while left > 0, match.state != .over, !(untilAim && match.state == .aim) {
            _ = tick()
            left -= 1
        }
        bot = kept
        lock.unlock()
    }

    private func tick() -> [Match.Event] {
        count += 1
        var action: Match.Action?
        if !pending.isEmpty {
            action = pending.removeFirst()
        } else if bot != nil {
            action = bot?.action(for: match)
        }
        if aims { showAim(action) }
        if Shot.filming, let action { Shot.log("act \(action) \(Play.spot(match)) tick=\(count)") }
        match.events = []
        match.step(action)
        let events = match.events
        match.events = []
        if Shot.filming { for event in events { Shot.log("ev \(event) \(Play.spot(match)) tick=\(count)") } }
        if !loops, !match.calm { record(events) }
        if loops, match.state == .over {
            restartIn += Match.dt
            if restartIn > 2.5 {
                restartIn = 0
                let pace = match.pace
                match = Match()
                match.pace = pace
            }
        }
        return events
    }

    /// Le film : pendant que le robot arme sa frappe, la scène montre la cible et la trajectoire qui montent peu à peu,
    /// du milieu du but vers le coin visé.
    private func showAim(_ action: Match.Action?) {
        guard match.state == .aim else {
            if aimFor > 0 {
                aimFor = 0
                pulled = nil
            }
            return
        }
        aimFor += 1
        if case .shoot? = action {
            pulled = nil
            return
        }
        guard aimFor >= 8 else { return }
        let k = min(1, Double(aimFor - 8) / 30)
        let ease = 1 - pow(1 - k, 3)
        let shot = Bot.aim(match)
        pulled = (angle: shot.angle * ease, power: 0.1 + (shot.power - 0.1) * ease)
    }

    /// Le film : où en est la partie, pour le journal.
    private static func spot(_ m: Match) -> String {
        String(format: "t=%.3f x=%.2f y=%.2f h=%.2f state=%ld level=%ld points=%ld gauge=%.2f", m.t, m.x, m.y, m.h, m.state.rawValue, m.level, m.points, m.gauge)
    }

    /// Garde la partie en mémoire, et découpe un temps fort autour de chaque but et de chaque beau geste.
    private func record(_ events: [Match.Event]) {
        // Le jeu figé dans la surface ne s'enregistre pas : au ralenti, la frappe part sans attendre.
        guard match.state != .aim else { return }
        tape.append(match)
        if tape.count > 210 { tape.removeFirst(tape.count - 210) }
        if open != nil {
            open?.frames.append(match)
            open?.left -= 1
        }
        for event in events {
            guard case .trick(let trick, let gain) = event else { continue }
            if trick == .goal {
                // Un but : il prend la place de ce qui s'enregistrait, et garde les trois secondes qui l'ont amené.
                if let last = open, !last.goal { keep(last) }
                taken += 1
                // Le niveau a déjà monté d'un cran au moment où le but est compté : c'est celui d'avant qu'on retient.
                open = Clip(frames: tape, goal: true, trick: .goal, level: max(1, match.level - 1), worth: 2000 + gain, left: 110, order: taken)
            } else if var scored = open, scored.goal, match.net {
                // Les gestes du but lui donnent son nom : la lucarne, la volée, le boulet de canon…
                scored.worth += gain
                if scored.trick == .goal || trick.points > scored.trick.points { scored.trick = trick }
                open = scored
            } else if open == nil, gain >= 250 {
                taken += 1
                open = Clip(frames: Array(tape.suffix(120)), goal: false, trick: trick, level: match.level, worth: gain, left: 50, order: taken)
            }
        }
        if let done = open, done.left <= 0 {
            keep(done)
            open = nil
        }
    }

    /// Range un temps fort terminé, et ne garde que les cinq meilleurs.
    private func keep(_ clip: Clip) {
        clips.append(clip)
        if clips.count > 5, let weakest = clips.indices.min(by: { clips[$0].worth < clips[$1].worth }) {
            clips.remove(at: weakest)
        }
    }
}

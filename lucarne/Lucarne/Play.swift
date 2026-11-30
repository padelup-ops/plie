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
    private var steered: (dx: Double, dy: Double, power: Double)?
    /// La partie de l'accueil : elle recommence toute seule quand le ballon est sorti.
    private let loops: Bool

    /// Ce qui vient de se passer (sons, vibrations, fin de partie), rendu sur le fil de l'interface.
    var onEvents: (([Match.Event], Match) -> Void)?

    /// `pace` : la vitesse du ballon réglée par le joueur. `calm` : le tutoriel, où l'équipe d'en face ne bouge pas.
    init(bot: Bot? = nil, loops: Bool = false, pace: Double = 1, calm: Bool = false) {
        self.bot = bot
        self.loops = loops
        match.pace = pace
        match.calm = calm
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

    /// Le doigt posé sur l'écran : la direction et la vitesse qu'il demande, appliquées à chaque pas de la partie.
    var stick: (dx: Double, dy: Double, power: Double)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return steered
        }
        set {
            lock.lock()
            steered = newValue
            lock.unlock()
        }
    }

    func send(_ action: Match.Action) {
        lock.lock()
        if !halted, pending.count < 4 { pending.append(action) }
        lock.unlock()
    }

    /// Met la partie en pause (ou la fige pour une capture d'écran).
    func halt(_ on: Bool) {
        lock.lock()
        halted = on
        if on {
            pending = []
            steered = nil
        }
        lock.unlock()
    }

    /// Fait avancer la partie jusqu'à l'heure `time` de la boucle d'affichage.
    func advance(at time: TimeInterval) -> (Match, [Match.Event]) {
        lock.lock()
        let elapsed = min(0.1, lastTime.map { time - $0 } ?? 0)
        lastTime = time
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
        var action: Match.Action?
        if !pending.isEmpty {
            action = pending.removeFirst()
        } else if let steered, match.state == .play || match.state == .ready {
            action = .steer(dx: steered.dx, dy: steered.dy, power: steered.power)
        } else if bot != nil {
            action = bot?.action(for: match)
        }
        match.events = []
        match.step(action)
        let events = match.events
        match.events = []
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
}

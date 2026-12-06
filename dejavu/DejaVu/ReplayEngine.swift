import Foundation
import Observation
import QuartzCore

// MARK: - Ce que l'écran montre

/// Choisit, à chaque rafraîchissement de l'écran, l'image du passé à montrer, et la pose dans les vues abonnées
/// (l'écran intérieur et, sur iPhone Duo ouvert, l'écran extérieur).
@Observable @MainActor
final class Replay {
    enum Mode: Equatable {
        /// Le miroir différé : on voit ce qu'on faisait il y a `delay` secondes.
        case delayed
        /// Les dernières secondes tournent en boucle, au ralenti.
        case loop
        /// L'image est arrêtée ; on se promène dans les dernières secondes.
        case frozen
    }

    /// Ce que la boucle au ralenti reprend en plus du différé, pour rattraper le temps de réaction.
    static let margin: Double = 2
    /// Ce qu'on garde en mémoire avant l'image affichée : le passé où la pause et la molette peuvent remonter.
    static let history: Double = 10

    private(set) var mode: Mode = .delayed
    /// Le différé, en secondes.
    private(set) var delay: Double = 5
    /// La vitesse de la boucle : 1, 0,5 ou 0,25.
    private(set) var rate: Double = 0.5
    /// Les secondes entières qui restent avant que la première image différée existe (0 quand le différé tourne).
    private(set) var warmup: Int = 0
    /// La position dans le clip arrêté, de 0 (le plus ancien) à 1 (le plus récent).
    private(set) var scrub: Double = 1
    /// La durée du clip en boucle ou arrêté.
    private(set) var clipSeconds: Double = 0

    @ObservationIgnored private let store: FrameStore
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private let decodeQueue = DispatchQueue(label: "app.dejavu.decode")
    @ObservationIgnored private var sinks: [Sink] = []
    @ObservationIgnored private var isDecoding = false
    @ObservationIgnored private var shownTime: CFTimeInterval = -1
    @ObservationIgnored private var clip: [StoredFrame] = []
    @ObservationIgnored private var clipStart: CFTimeInterval = 0
    @ObservationIgnored private var clipClock: CFTimeInterval = 0
    /// La molette : la position visée, que l'image rejoint en douceur (la charnière n'annonce son angle que par à-coups).
    @ObservationIgnored private var scrubTarget: Double?

    private struct Sink {
        weak var layer: CALayer?
    }

    init(store: FrameStore) {
        self.store = store
        store.horizon = delay + Replay.history + 1
    }

    // MARK: Marche, arrêt

    func start() {
        guard link == nil else { return }
        let newLink = CADisplayLink(target: DisplayLinkProxy(target: self), selector: #selector(DisplayLinkProxy.tick(_:)))
        newLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        newLink.add(to: .main, forMode: .common)
        link = newLink
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    /// Oublie tout ce qui a été filmé (retour dans l'app, changement d'objectif) : le différé repart de zéro.
    func reset() {
        store.removeAll()
        shownTime = -1
    }

    func handleMemoryWarning() {
        store.trim(keeping: delay + 1)
    }

    // MARK: Les vues abonnées

    func attach(_ layer: CALayer) {
        sinks.removeAll { $0.layer == nil || $0.layer === layer }
        sinks.append(Sink(layer: layer))
        shownTime = -1
    }

    func detach(_ layer: CALayer) {
        sinks.removeAll { $0.layer == nil || $0.layer === layer }
    }

    // MARK: Réglages

    func setDelay(_ seconds: Double) {
        let value = min(60, max(1, seconds))
        guard value != delay else { return }
        delay = value
        store.horizon = value + Replay.history + 1
    }

    func setRate(_ value: Double) {
        if value != rate { rate = value }
    }

    // MARK: Ralenti, pause, retour au différé

    /// Les dernières secondes filmées, copiées à part : elles survivent au ménage du `FrameStore`.
    private func snapshot(back: Double) -> Bool {
        let now = CACurrentMediaTime()
        let frames = store.frames(from: now - delay - back, to: now)
        guard frames.count >= 2, let first = frames.first, let last = frames.last, last.time > first.time else { return false }
        clip = frames
        clipStart = first.time
        clipSeconds = last.time - first.time
        return true
    }

    /// Passe les dernières secondes en boucle. Faux s'il n'y a encore rien à montrer.
    @discardableResult
    func startLoop() -> Bool {
        if mode == .delayed, !snapshot(back: Replay.margin) { return false }
        guard clipSeconds > 0 else { return false }
        clipClock = mode == .frozen ? scrub * clipSeconds : 0
        mode = .loop
        return true
    }

    /// Arrête l'image là où elle en est. Faux s'il n'y a encore rien à montrer.
    @discardableResult
    func freeze() -> Bool {
        switch mode {
        case .frozen:
            return true
        case .loop:
            guard clipSeconds > 0 else { return false }
            scrub = min(1, max(0, clipClock / clipSeconds))
        case .delayed:
            let shown = CACurrentMediaTime() - delay
            guard snapshot(back: Replay.history) else { return false }
            scrub = min(1, max(0, (shown - clipStart) / clipSeconds))
        }
        scrubTarget = nil
        mode = .frozen
        return true
    }

    /// Image arrêtée : à combien de secondes du présent elle se trouve (le clip finit à l'instant de l'arrêt).
    var frozenOffset: Double {
        (1 - scrub) * clipSeconds
    }

    func setScrub(_ value: Double) {
        let clamped = min(1, max(0, value))
        scrubTarget = nil
        if clamped != scrub { scrub = clamped }
    }

    /// Comme `setScrub`, mais l'image glisse jusqu'à la position au lieu d'y sauter.
    func glideScrub(to value: Double) {
        scrubTarget = min(1, max(0, value))
    }

    func resume() {
        guard mode != .delayed else { return }
        mode = .delayed
        scrubTarget = nil
        clip = []
        clipSeconds = 0
        shownTime = -1
    }

    /// Les images à garder dans un clip : le clip en cours, ou les dernières secondes du différé.
    func exportFrames() -> [StoredFrame] {
        if mode != .delayed { return clip }
        let now = CACurrentMediaTime()
        return store.frames(from: now - delay - Replay.margin, to: now)
    }

    // MARK: À chaque rafraîchissement

    fileprivate func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let wanted: StoredFrame?
        switch mode {
        case .delayed:
            let target = now - delay
            if let frame = store.frame(atOrBefore: target) {
                wanted = frame
                if warmup != 0 { warmup = 0 }
            } else {
                // Le différé n'existe pas encore : on montre le direct, le temps de se placer, avec un compte à rebours.
                wanted = store.frame(atOrBefore: now)
                let oldest = store.oldestTime ?? now
                let remaining = max(1, Int((oldest - target).rounded(.up)))
                if warmup != remaining { warmup = remaining }
            }
        case .loop:
            clipClock += (link.targetTimestamp - link.timestamp) * rate
            if clipClock >= clipSeconds { clipClock = 0 }
            wanted = FrameStore.last(in: clip, atOrBefore: clipStart + clipClock) ?? clip.first
        case .frozen:
            if let target = scrubTarget {
                let next = scrub + (target - scrub) * min(1, (link.targetTimestamp - link.timestamp) * 14)
                // À moins d'une image de la cible, on y est.
                if abs(target - next) * clipSeconds < 0.02 {
                    scrub = target
                    scrubTarget = nil
                } else {
                    scrub = next
                }
            }
            wanted = FrameStore.last(in: clip, atOrBefore: clipStart + scrub * clipSeconds) ?? clip.first
        }
        guard let frame = wanted, frame.time != shownTime, !isDecoding else { return }
        shownTime = frame.time
        isDecoding = true
        let data = frame.jpeg
        decodeQueue.async { [weak self] in
            let image = decodeJPEG(data)
            Task { @MainActor [weak self] in
                self?.present(image)
            }
        }
    }

    private func present(_ image: CGImage?) {
        isDecoding = false
        guard let image else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sink in sinks {
            sink.layer?.contents = image
        }
        CATransaction.commit()
    }
}

/// `CADisplayLink` garde sa cible : ce relais évite qu'il garde le `Replay` en vie.
@MainActor
private final class DisplayLinkProxy: NSObject {
    private weak var target: Replay?

    init(target: Replay) {
        self.target = target
        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        target?.tick(link)
    }
}

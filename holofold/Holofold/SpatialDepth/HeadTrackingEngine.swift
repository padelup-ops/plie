import AVFoundation
import UIKit
import simd

// MARK: - Le suivi de la tête
//
// Le moteur de suivi choisit une source (capteur de profondeur, caméra ordinaire, inclinaison, simulation), reçoit
// ses mesures sur le fil de cette source, en tire la position lissée des deux yeux et garde la plus récente.
// Il ne connaît ni la scène ni le rendu : qui veut dessiner vient lire la dernière mesure (`currentSample`).

/// Ce dont le rendu a besoin : la dernière position des yeux, ou `nil` s'il n'y a personne à suivre.
/// Le moteur de suivi en est une source ; une source écrite à la main en est une autre, pour les essais.
protocol EyeSampleSource: AnyObject {
    func currentSample() -> TrackingSample?
}

enum TrackingState: String {
    /// Aucune source ne fonctionne (pas de caméra, accès refusé et pas de capteur de mouvement).
    case unavailable
    /// Une source démarre, aucun visage n'a encore été vu.
    case initializing
    case tracking
    /// On suit, mais mal : pièce sombre, mesure peu sûre, ou simple inclinaison de l'appareil.
    case limited
    /// Le visage n'est plus vu.
    case lost
    /// Le visage vient de revenir : la vue le rejoint en douceur.
    case recovering
}

/// L'état du suivi à un instant, pour l'interface et le diagnostic.
struct TrackingSnapshot {
    var state = TrackingState.unavailable
    var sample: TrackingSample?
    /// Mesures reçues par seconde.
    var rate: Float = 0
    /// Le retard d'une mesure quand elle arrive, en secondes.
    var latency: Float = 0
    var interrupted = false
    /// De combien de quarts de tour l'image de la caméra est tournée par rapport à l'écran.
    var quarter = 0
    var neutralReady = false
}

final class HeadTrackingEngine: EyeSampleSource {
    enum Mode {
        case none, face, camera, tilt, simulated
    }

    /// Appelés sur le fil principal, et seulement quand la valeur change.
    var onMode: ((Mode) -> Void)?
    var onSeen: ((Bool) -> Void)?
    var onState: ((TrackingState) -> Void)?
    /// Un geste de la main devant l'écran. Appelé sur le fil principal.
    var onHand: ((HandGesture) -> Void)?
    /// Une main est vue (ou ne l'est plus) devant l'écran. Appelé sur le fil principal, seulement quand cela change.
    var onHandNear: ((HandPresence) -> Void)?
    /// Cherche une main dans les images de la caméra qui suit le visage. Éteint tant qu'on ne l'allume pas.
    let hands = HandWatcher()

    init() {
        hands.sink = { [weak self] sighting in self?.handSeen(sighting) }
    }

    // MARK: Réglages (fil principal)

    /// De 0 (vif) à 1 (très calme).
    var smoothing: Float = 0.5 {
        didSet {
            guard oldValue != smoothing else { return }
            lock.lock()
            estimator.filter.smoothing = smoothing
            lock.unlock()
        }
    }
    var mapping = AxisMapping() {
        didSet {
            guard oldValue != mapping else { return }
            lock.lock()
            estimator.converter.mapping = mapping
            estimator.recenter()
            lock.unlock()
        }
    }
    var fromBelow = false {
        didSet {
            guard oldValue != fromBelow else { return }
            lock.lock()
            estimator.converter.fromBelow = fromBelow
            estimator.recenter()
            lock.unlock()
        }
    }
    /// L'écart des yeux du spectateur, en mètres.
    var interocular: Float = 0.063 {
        didSet {
            guard oldValue != interocular else { return }
            lock.lock()
            estimator.calibratedInterocular = interocular
            lock.unlock()
            (provider as? VisionFaceProvider)?.interocular = interocular
            (provider as? SimulatedFaceProvider)?.interocular = interocular
        }
    }
    /// Personne devant l'écran depuis longtemps : on ne regarde plus qu'une image de temps en temps.
    var idle = false {
        didSet { provider?.idle = idle }
    }
    var orientation: UIInterfaceOrientation = .portrait {
        didSet {
            guard oldValue != orientation else { return }
            (provider as? TiltProvider)?.orientation = orientation
            recenter()
        }
    }
    /// Vrai : on n'essaie pas ARKit, on prend tout de suite la caméra ordinaire.
    var prefersCamera = false
    /// La caméra à utiliser, choisie par `AdaptiveCameraManager` : celle qui regarde le spectateur sur l'écran en
    /// service. `nil` : la caméra avant par défaut. Si elle change pendant le suivi, le suivi repart de zéro sur
    /// la nouvelle (jamais deux caméras à la fois).
    var camera: CameraChoice? {
        didSet {
            guard running, mode == .face || mode == .camera || mode == .tilt,
                  oldValue?.uniqueID != camera?.uniqueID || oldValue?.depth != camera?.depth else { return }
            restart()
        }
    }
    /// Un scénario : le suivi ne regarde plus la caméra, il rejoue un visage simulé.
    var simulation: SimulatedFaceProvider.Script? {
        didSet {
            guard oldValue != simulation, running else { return }
            restart()
        }
    }

    private(set) var mode = Mode.none
    private var provider: FaceTrackingProvider?
    private var running = false
    private var watchdog: Timer?

    // MARK: État partagé avec les fils des sources (sous le verrou)

    private let lock = NSLock()
    private var estimator = EyePositionEstimator()
    private var handReader = HandGestureReader()
    private var handPresence = HandPresence.away
    private var latest: TrackingSample?
    private var state = TrackingState.unavailable
    private var generation = 0
    private var seen = false
    /// Vrai quand la vue a été remise en face faute de visage.
    private var parked = true
    private var wasLost = false
    private var interrupted = false
    private var lastSeen: TimeInterval = 0
    private var regained: TimeInterval = 0
    private var lastArrival: TimeInterval = 0
    private var rate: Float = 0
    private var latency: Float = 0

    // MARK: Marche, arrêt

    func start() {
        guard !running else { return }
        running = true
        if let simulation {
            startSimulated(simulation)
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startCameraTracking()
        case .notDetermined:
            // L'accès à la caméra est demandé explicitement, la première fois.
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.running, self.mode == .none else { return }
                    if granted { self.startCameraTracking() } else { self.startTilt() }
                }
            }
        default:
            startTilt()
        }
    }

    func stop() {
        guard running else { return }
        running = false
        watchdog?.invalidate()
        watchdog = nil
        provider?.stop()
        provider?.sink = nil
        provider = nil
        lock.lock()
        generation += 1
        latest = nil
        parked = true
        let wasSeen = seen
        seen = false
        wasLost = false
        interrupted = false
        state = .unavailable
        rate = 0
        lock.unlock()
        set(.none)
        if wasSeen { onSeen?(false) }
        onState?(.unavailable)
    }

    /// Arrête tout et repart de zéro : après une erreur, ou quand on change de source.
    func restart() {
        guard running else { return }
        stop()
        start()
    }

    /// La position actuelle de la tête redevient « bien en face ».
    func recenter() {
        lock.lock()
        estimator.recenter()
        lock.unlock()
    }

    // MARK: Lecture (n'importe quel fil)

    func currentSample() -> TrackingSample? {
        lock.lock()
        defer { lock.unlock() }
        return parked ? nil : latest
    }

    func snapshot() -> TrackingSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return TrackingSnapshot(state: state, sample: parked ? nil : latest, rate: rate, latency: latency,
                                interrupted: interrupted, quarter: estimator.converter.quarter,
                                neutralReady: estimator.neutralReady)
    }

    /// À appeler de temps en temps : si la source ne donne plus rien du tout (caméra coupée sans prévenir), le
    /// visage est déclaré perdu comme s'il était sorti du champ.
    func heartbeat(now: TimeInterval = CACurrentMediaTime()) {
        ingest(.noFace(now), now: now, onlyIfSilent: true)
    }

    // MARK: Les sources

    private func set(_ new: Mode) {
        guard new != mode else { return }
        mode = new
        onMode?(new)
    }

    private func use(_ new: FaceTrackingProvider, mode newMode: Mode, profile: HeadPoseFilter.Profile) {
        provider?.stop()
        provider?.sink = nil
        lock.lock()
        generation += 1
        let stamp = generation
        estimator.filter.profile = profile
        estimator.recenter()
        latest = nil
        parked = true
        wasLost = false
        interrupted = false
        state = .initializing
        lastSeen = CACurrentMediaTime()
        handReader.reset()
        lock.unlock()
        new.idle = idle
        new.sink = { [weak self] event in self?.ingest(event, from: stamp) }
        provider = new
        set(newMode)
        onState?(.initializing)
        new.start()
    }

    private func startCameraTracking() {
        // Le suivi en 3D d'ARKit n'est tenté que s'il sait travailler avec la caméra retenue. Sans choix exprimé,
        // on fait comme sur un appareil ordinaire : ARKit s'il est annoncé.
        let depth = camera?.depth ?? true
        if ARKitFaceProvider.isSupported, !prefersCamera, depth { startFace() } else { startCamera() }
    }

    private func startFace() {
        let face = ARKitFaceProvider()
        face.preferredType = camera?.type
        face.hands = hands
        use(face, mode: .face, profile: .depth)
        // Si ARKit n'a toujours vu personne au bout de quelques secondes, on passe à la caméra ordinaire.
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
            guard let self, self.running, self.mode == .face else { return }
            self.lock.lock()
            let nobody = !self.seen
            self.lock.unlock()
            if nobody { self.startCamera() }
        }
    }

    private func startCamera() {
        watchdog?.invalidate()
        watchdog = nil
        let vision = VisionFaceProvider()
        vision.interocular = interocular
        vision.cameraID = camera?.uniqueID
        vision.hands = hands
        use(vision, mode: .camera, profile: .image)
    }

    private func startTilt() {
        watchdog?.invalidate()
        watchdog = nil
        let tilt = TiltProvider()
        tilt.orientation = orientation
        use(tilt, mode: .tilt, profile: .image)
    }

    private func startSimulated(_ script: SimulatedFaceProvider.Script) {
        watchdog?.invalidate()
        watchdog = nil
        let fake = SimulatedFaceProvider(script: script)
        fake.interocular = interocular
        use(fake, mode: .simulated, profile: .depth)
    }

    /// Une source a échoué : on passe à la suivante, de la plus précise à la plus simple.
    private func fallBack() {
        guard running else { return }
        switch mode {
        case .face: startCamera()
        case .camera: startTilt()
        default:
            provider?.stop()
            provider?.sink = nil
            provider = nil
            lock.lock()
            generation += 1
            latest = nil
            parked = true
            state = .unavailable
            lock.unlock()
            set(.none)
            onState?(.unavailable)
        }
    }

    // MARK: Les mesures (fil de la source)

    /// Une main vue, ou pas, sur le fil de la main. Les gestes reconnus partent vers le fil principal.
    func handSeen(_ sighting: HandSighting) {
        lock.lock()
        let converter = estimator.converter
        let frame = sighting.palm.map { palm in
            HandFrame(palm: converter.screen(upright: palm),
                      grip: sighting.grip.map { converter.screen(upright: $0) },
                      pinch: sighting.pinch,
                      tip: sighting.tip.map { converter.screen(upright: $0) })
        }
        let gestures = handReader.feed(frame, at: sighting.timestamp)
        let now: HandPresence = handReader.holding ? .holding : (frame != nil ? .near : .away)
        let presence = now != handPresence ? now : nil
        handPresence = now
        lock.unlock()
        guard !gestures.isEmpty || presence != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let presence { self.onHandNear?(presence) }
            for gesture in gestures { self.onHand?(gesture) }
        }
    }

    private func ingest(_ event: ProviderEvent, from stamp: Int) {
        lock.lock()
        let current = stamp == generation
        lock.unlock()
        guard current else { return }
        ingest(event, now: CACurrentMediaTime())
    }

    /// Prend en compte un événement d'une source. Public pour les essais : on peut y injecter des mesures écrites
    /// à la main, avec leur propre horloge, sans caméra.
    func ingest(_ event: ProviderEvent, now: TimeInterval, onlyIfSilent: Bool = false) {
        var seenChange: Bool?
        var stateChange: TrackingState?
        var failed = false

        lock.lock()
        let before = state
        switch event {
        case .face(let face):
            if let sample = estimator.estimate(face) {
                // La main se cherche dans l'image remise droite, d'après la façon dont le visage est tourné.
                if !face.upright { hands.quarter = estimator.converter.quarter }
                if lastArrival > 0, now > lastArrival {
                    rate += (Float(1 / (now - lastArrival)) - rate) * 0.1
                }
                lastArrival = now
                let late = Float(now - face.timestamp)
                if late >= 0, late < 1 { latency += (late - latency) * 0.1 }
                // Le miroir holographique reprend l'expression et la pose de la tête, dans le repère de l'écran.
                if let expression = face.expression {
                    let half = sample.eyes.half
                    Mirror.face.set(FaceLook(expression: estimator.swapped ? expression.swapped : expression,
                                             turn: sample.angles?.y ?? 0, nod: sample.angles?.x ?? 0,
                                             tilt: atan2(half.y, max(0.0001, abs(half.x))), stamp: now))
                }
                latest = sample
                parked = false
                lastSeen = now
                if !seen {
                    seen = true
                    seenChange = true
                    regained = now
                }
                if wasLost, now - regained < 0.4 {
                    state = .recovering
                } else {
                    wasLost = false
                    state = sample.confidence < 0.5 || sample.lowLight ? .limited : .tracking
                }
            } else {
                noFace(now, &seenChange)
            }
        case .noFace:
            // Appelé par le battement de cœur : on ne fait rien tant que la source parle encore.
            if !onlyIfSilent || now - max(lastSeen, lastArrival) > 1 {
                noFace(now, &seenChange)
            }
        case .tilt(let shift, let stamp):
            latest = estimator.tilted(shift, at: stamp)
            parked = false
            lastSeen = now
            lastArrival = now
            state = .limited
        case .interrupted:
            interrupted = true
            if seen {
                seen = false
                seenChange = false
            }
            wasLost = true
            estimator.drop()
            state = .lost
        case .resumed:
            interrupted = false
            lastSeen = now
            if state == .lost { state = .recovering }
        case .failed:
            failed = true
        }
        if state != before { stateChange = state }
        lock.unlock()

        guard seenChange != nil || stateChange != nil || failed else { return }
        // Vers le fil principal, uniquement quand quelque chose change : jamais une tâche par image.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let seenChange { self.onSeen?(seenChange) }
            if let stateChange { self.onState?(stateChange) }
            if failed { self.fallBack() }
        }
    }

    /// Sous le verrou. Le visage sort du champ de la caméra, typiquement quand on se penche loin sur le côté.
    /// La vue ne revient pas au centre : elle reste où elle était, comme si la tête s'était arrêtée là.
    /// Ce n'est qu'au bout de quelques secondes sans personne qu'elle se remet doucement à sa place.
    private func noFace(_ now: TimeInterval, _ seenChange: inout Bool?) {
        let gone = now - lastSeen
        if seen, gone > 0.6 {
            seen = false
            seenChange = false
            wasLost = true
            estimator.drop()
            rate = 0
        }
        if !seen, state != .initializing, state != .unavailable { state = .lost }
        if !parked, gone > 6 {
            parked = true
            latest = nil
        }
    }
}

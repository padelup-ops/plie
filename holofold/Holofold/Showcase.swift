import SceneKit
import SwiftUI
import UIKit
import simd

/// Le chef d'orchestre : il relie le suivi de l'œil, le moteur de relief et l'interface. Tout se passe sur le fil
/// principal ; les mesures du visage et le dessin ont chacun leur fil et ne passent jamais par ici.
final class Showcase: ObservableObject {
    let engine = SpatialDepthEngine()
    let tracker = HeadTrackingEngine()
    let diagnostics = TrackingDiagnostics()
    /// L'appareil pliable : quel écran, quelle posture, où passe le pli.
    let device = FoldableDeviceManager()
    /// La caméra qui regarde le spectateur, sur l'écran en service.
    let cameras = AdaptiveCameraManager()
    /// Ce qu'il faut refaire, et dans quel ordre, quand l'appareil s'ouvre, se plie ou se ferme.
    let transitions = FoldTransitionCoordinator()
    weak var view: StageView?

    @Published private(set) var mode: HeadTrackingEngine.Mode = .none
    @Published private(set) var seen = false
    @Published private(set) var state = TrackingState.unavailable
    /// Vrai sur un iPhone Duo plié en équerre : l'objet est dans le coin, à cheval sur le pli, avec le demi-cercle,
    /// le curseur de taille et l'angle de la charnière.
    @Published private(set) var corner = false
    /// L'objet est-il appelé sur le plateau ? Au lancement, non : seul l'anneau de lumière attend qu'on le touche.
    @Published private(set) var summoned = false
    @Published private(set) var asleep = false
    @Published private(set) var pointsPerMeter: Float = 6040
    /// Le mode de rendu réellement utilisé, et pourquoi ce n'est pas celui demandé s'il a fallu en changer.
    @Published private(set) var renderMode = RenderMode.dynamic
    @Published private(set) var modeNote: String?
    @Published private(set) var geometry = ScreenGeometry()
    /// L'état de l'appareil pliable. Il ne change que par paliers (autre écran, autre posture), jamais à chaque
    /// degré de la charnière : l'interface ne se redessine pas pendant qu'on plie.
    @Published private(set) var fold = FoldState()
    /// L'écran en service, sa taille et d'où vient le chiffre, en une ligne.
    @Published private(set) var displayLine = ""
    /// De quel côté du pli est l'objectif qui suit le visage, et d'où on le tient.
    @Published private(set) var lens = LensPlacement()
    /// L'angle de la charnière, pour l'afficher. À part : il change à chaque degré, et seul son petit cartouche
    /// se redessine alors.
    let readout = CornerReadout()
    /// Ce qu'il faut corriger dans la position de l'écran ou du spectateur, pour l'afficher. À part, lui aussi.
    let pose = PoseReadout()

    /// L'app vient de changer d'écran : les réglages doivent passer à la calibration de cet écran. Rend les
    /// réglages une fois passés, ou `nil` s'il n'y a rien à changer.
    var adoptCalibration: ((DisplayRole) -> Tuning?)?
    /// Le profil de l'écran en service, refait à chaque mise en place des écrans.
    private(set) var profile: (any FoldableDisplayProfile)?

    private(set) var tuning = Tuning()
    private var shown = ""
    /// L'objet exposé, ou qui attend sous l'anneau.
    var showing: String { shown }
    private var running = false
    private var stereo = false
    private var lastSeen = CACurrentMediaTime()
    private var lastTouch = CACurrentMediaTime()
    private var timer: Timer?
    private var coachTimer: Timer?
    private var debugView: Viewpoint?
    private var debugScript: String?
    private var debugZoom: Float?
    /// Faux : la scène est cachée derrière une consigne (appareil fermé, ouvert à plat ou tenu autrement) ; rien
    /// n'est dessiné et la caméra est éteinte.
    private var live = true
    /// Le coin tel qu'il est disposé, pour retrouver le demi-cercle sous le doigt.
    private var cornerLayout: Layout?
    private var cornerSplit: CGFloat = 0.5
    /// Le rayon que l'objet exposé balaie en tournant, en hauteurs d'objet.
    private var shownSpread = Exhibit.footprint
    /// L'objet exposé ne tourne pas (la mire de réglage) : le demi-cercle n'est pas proposé.
    private var shownStill = false

    init() {
        engine.eyeSource = tracker
        diagnostics.attach(tracker: tracker, engine: engine)
        tracker.onMode = { [weak self] mode in self?.mode = mode }
        tracker.onState = { [weak self] state in self?.state = state }
        tracker.onSeen = { [weak self] seen in
            guard let self else { return }
            self.seen = seen
            self.lastSeen = CACurrentMediaTime()
            if seen { self.wake() }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keepAwake()
        }
        // Un appareil qui chauffe ou qui économise sa batterie dessine moins d'images.
        center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pace()
        }
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.pace()
        }
        // L'appareil pliable. Un changement d'état passe par le coordinateur, qui refait dans l'ordre la
        // calibration, la géométrie et le suivi ; un simple mouvement de la charnière ne refait que la géométrie.
        device.onState = { [weak self] state in self?.foldChanged(state) }
        device.onAngle = { [weak self] in self?.relayout() }
        transitions.adoptCalibration = { [weak self] role in
            guard let self, let next = self.adoptCalibration?(role) else { return }
            self.apply(next, relayout: false)
        }
        transitions.relayout = { [weak self] in self?.relayout() }
        transitions.recenter = { [weak self] in self?.tracker.recenter() }
        transitions.restartTracking = { [weak self] in self?.tracker.restart() }
        transitions.soften = { [weak self] seconds in self?.engine.soften(for: seconds) }
        cameras.onChange = { [weak self] choice in self?.tracker.camera = choice }
        #if DEBUG
        // Pour les captures d'écran : « -fold 95 » plie l'écran, « -view 20,50,42 » fixe le point de vue (tour et
        // hauteur en degrés, distance en centimètres), « -sim sway » rejoue un visage simulé, « -clock 2.9 » fige
        // l'objet exposé tel qu'il est 2,9 s après son arrivée (un animal en plein mouvement), « -spin 40 » le
        // tourne de 40° et l'y laisse, « -zoom 1.4 » le grossit.
        let defaults = UserDefaults.standard
        if let clock = defaults.string(forKey: "clock").flatMap({ Float($0) }) { engine.set(clock: clock) }
        if let spin = defaults.string(forKey: "spin").flatMap({ Float($0) }) { engine.set(heading: spin * .pi / 180) }
        debugZoom = defaults.string(forKey: "zoom").flatMap { Float($0) }
        if let fold = defaults.string(forKey: "fold").flatMap({ Double($0) }) { device.force(degrees: fold) }
        if let parts = defaults.string(forKey: "view")?.split(separator: ",").compactMap({ Float($0) }), parts.count == 3 {
            debugView = Viewpoint(turn: parts[0] * .pi / 180, rise: parts[1] * .pi / 180, distance: parts[2] / 100)
            engine.set(viewpoint: debugView)
        }
        debugScript = defaults.string(forKey: "sim")
        // Pour les captures d'écran, l'objet est là d'emblée. « -summon idle » : l'anneau attend ; « -summon 0.5 » :
        // l'apparition est figée à mi-course.
        if defaults.string(forKey: "shot") != nil {
            let wanted = defaults.string(forKey: "summon")
            summoned = wanted != "idle"
            if let point = wanted.flatMap({ Float($0) }) { engine.set(rise: point) }
        }
        #endif
        engine.summon(summoned)
    }

    // MARK: Marche, arrêt, veille

    func start() {
        guard !running else { return }
        running = true
        follow()
        keepAwake()
        lastSeen = CACurrentMediaTime()
        lastTouch = lastSeen
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.doze() }
        coachTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.coach() }
    }

    func stop() {
        guard running else { return }
        running = false
        tracker.stop()
        timer?.invalidate()
        timer = nil
        coachTimer?.invalidate()
        coachTimer = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Le suivi tourne si le spectateur le veut (ou si un visage simulé est demandé), et seulement à ce moment-là :
    /// suivi coupé, la caméra est éteinte.
    private func follow() {
        guard running else { return }
        if tuning.tracking || tracker.simulation != nil {
            tracker.start()
        } else {
            tracker.stop()
        }
    }

    /// La bonne position : l'ouverture lue sur la charnière et, quand un visage est suivi avec sa distance, la
    /// place de l'œil par rapport à l'objet. Deux ou trois fois par seconde suffisent.
    private func coach() {
        guard corner, live else {
            pose.set(nil)
            return
        }
        var eye: SIMD3<Float>?
        var pivot = SIMD3<Float>(0, 0, 0)
        if seen, mode == .face || mode == .camera, debugView == nil, let frame = engine.lastFrame() {
            eye = frame.tracked.center
            pivot = engine.pivot
        }
        pose.set(PoseCoach.advice(degrees: readout.degrees, eye: eye, pivot: pivot, last: pose.advice))
    }

    /// Personne devant l'écran depuis un moment : une image par seconde, et la caméra ne regarde plus que de temps
    /// en temps. Tout repart dès qu'un visage revient ou qu'on touche l'écran.
    private func doze() {
        tracker.heartbeat()
        let now = CACurrentMediaTime()
        // Après un changement d'écran, un suivi resté sans caméra est relancé (la caméra a pu être indisponible
        // le temps de la bascule).
        transitions.recover(now: now, wanted: tuning.tracking && tracker.simulation == nil,
                            cameraLess: mode == .tilt || mode == .none)
        let watching = mode == .face || mode == .camera
        let quiet = watching && !seen && now - lastSeen > 45 && now - lastTouch > 45
        // L'écran n'annonce plus la même cadence qu'au dernier réglage (autre écran, ou écran qui vient de
        // s'allumer) : le réglage est refait.
        if let told = view?.window?.windowScene?.screen.maximumFramesPerSecond, told != pacedRate, quiet == asleep { pace() }
        guard quiet != asleep else { return }
        asleep = quiet
        tracker.idle = quiet
        pace()
    }

    func wake() {
        lastTouch = CACurrentMediaTime()
        guard asleep else { return }
        asleep = false
        tracker.idle = false
        pace()
    }

    /// La cadence annoncée par l'écran au dernier réglage de la cadence de dessin.
    private var pacedRate = 0

    /// La cadence de dessin, selon l'écran, la température, la batterie et la veille.
    private func pace() {
        guard let view else { return }
        // La cadence la plus haute est celle de l'écran qui montre la fenêtre, pas d'un écran « principal ». Ce que
        // l'écran annonce est gardé tel quel dans `pacedRate` : `doze` refait le réglage dès que cela change.
        pacedRate = view.window?.windowScene?.screen.maximumFramesPerSecond ?? 60
        let maximum = DeviceCapabilityManager.screenRate(told: pacedRate)
        let info = ProcessInfo.processInfo
        let rate = DeviceCapabilityManager.frameRate(maximum: maximum, thermal: info.thermalState,
                                                     lowPower: info.isLowPowerModeEnabled, asleep: asleep)
        view.setFrameRate(rate, scale: DeviceCapabilityManager.renderScale(thermal: info.thermalState))
        engine.monitor.set(target: rate)
    }

    private func keepAwake() {
        let state = UIDevice.current.batteryState
        let charging = state == .charging || state == .full
        UIApplication.shared.isIdleTimerDisabled = running && (tuning.awake == 1 || (tuning.awake == 0 && charging))
    }

    // MARK: Réglages

    func apply(_ new: Tuning, relayout again: Bool = true) {
        var wanted = new
        // L'app ne propose plus que la perspective qui suit le regard, sur l'écran plié : des réglages gardés
        // d'une version plus ancienne (deux images, diagnostic, visage simulé) ne sont pas repris.
        wanted.mode = RenderMode.dynamic.rawValue
        wanted.dynamic = true
        wanted.diagnostics = false
        wanted.simulation = debugScript ?? ""
        if let debugZoom { wanted.cornerZoom = debugZoom }
        tuning = wanted
        engine.set(tuning: wanted)
        SoundBoard.shared.muted = !wanted.sound
        // Les deux sons de l'anneau sont ouverts à l'avance : le premier toucher doit sonner tout de suite.
        SoundBoard.shared.prepare([.holoRise, .holoFall])
        tracker.smoothing = wanted.smoothing
        tracker.mapping = AxisMapping(swapped: wanted.swapAxes, signX: wanted.flipX ? -1 : 1, signY: wanted.flipY ? -1 : 1)
        tracker.interocular = max(0.05, min(0.075, wanted.ipd))
        tracker.simulation = SimulatedFaceProvider.Script(rawValue: wanted.simulation)
        follow()
        followHands()
        keepAwake()
        if again { relayout() }
    }

    /// Montre un objet. Dans le coin il n'y a pas de sol brillant : aucun reflet n'est construit.
    func show(_ id: String) {
        shown = id
        // L'objet précédent se tait tout de suite : sa voix ne déborde pas sur le suivant. Les sons du nouveau
        // sont ouverts à l'avance.
        SoundBoard.shared.stop()
        if let kind = Dinosaur.kinds[id] { SoundBoard.shared.prepare([kind.voice, .step]) }
        if id == SpaceRun.id { SoundBoard.shared.prepare([.spaceShot, .spaceBoom, .spaceHurt]) }
        awaitedLock.lock()
        awaited = id
        awaitedLock.unlock()
        guard SimReady.isOne(id) else { return expose(Gallery.build(id), as: id) }
        // Un objet de NVIDIA SimReady se lit dans un fichier de plusieurs mégaoctets, avec ses images : il est
        // construit et préparé à part, sans figer l'interface, et l'objet d'avant reste exposé en attendant.
        // (Relevé sur le simulateur de la CI, pas sur un iPhone : de 0,15 à 0,8 s pour le construire, jusqu'à
        // 0,5 s pour sa première image.)
        Showcase.workshop.async { [weak self] in
            // Entre-temps, un autre objet a pu être choisi : celui-ci n'est plus attendu, on ne le construit pas.
            guard let self, self.awaits(id) else { return }
            // Ce fil n'a pas de boucle d'événements : ce qu'il règle sur l'objet est validé ici, explicitement.
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            let object = Gallery.build(id)
            _ = Reveal.install(on: object.node)
            SCNTransaction.commit()
            SCNTransaction.flush()
            DispatchQueue.main.async { self.warm(object, as: id) }
        }
    }

    /// L'atelier où les gros objets sont construits, l'un après l'autre, hors du fil de l'interface.
    private static let workshop = DispatchQueue(label: "com.padelup.holofold.atelier", qos: .userInitiated)
    private let awaitedLock = NSLock()
    /// Le dernier objet demandé (sous `awaitedLock` : l'atelier le lit depuis son propre fil).
    private var awaited = ""

    private func awaits(_ id: String) -> Bool {
        awaitedLock.lock()
        defer { awaitedLock.unlock() }
        return awaited == id
    }

    /// Remet d'avance à la carte graphique les images et les programmes de l'objet (SceneKit le fait sur un fil à
    /// lui), puis l'expose : sa première image ne fait pas attendre les suivantes. Si SceneKit ne répond pas,
    /// l'objet est exposé quand même au bout d'une seconde et demie.
    private func warm(_ object: Exhibit, as id: String) {
        guard shown == id else { return }
        guard let wall = view?.wallView else { return expose(object, as: id) }
        var exposed = false
        let finish: () -> Void = { [weak self] in
            guard !exposed else { return }
            exposed = true
            self?.expose(object, as: id)
        }
        wall.prepare([object.node]) { _ in DispatchQueue.main.async(execute: finish) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: finish)
    }

    /// Expose l'objet construit — s'il est toujours celui qu'on attend.
    private func expose(_ object: Exhibit, as id: String) {
        guard shown == id else { return }
        // Un objet choisi pendant que la scène est appelée se dessine lui aussi de bas en haut : même son, plus bas.
        if summoned && live { SoundBoard.shared.play(.holoRise, volume: 0.7) }
        shownSpread = object.spread
        shownStill = object.still
        engine.show(object, reflection: Exhibit().asReflection())
    }

    /// Appelle l'objet sur le plateau : des faisceaux montent de l'anneau et il est révélé de bas en haut. Ou le
    /// renvoie : il repart de haut en bas, se tait, et l'anneau attend de nouveau.
    func summon(_ on: Bool) {
        wake()
        guard on != summoned else { return }
        summoned = on
        followHands()
        // L'objet renvoyé se tait ; l'anneau, lui, a un son pour chaque sens.
        SoundBoard.shared.stop()
        SoundBoard.shared.play(on ? .holoRise : .holoFall, volume: on ? 1 : 0.8)
        engine.summon(on)
    }

    /// Montre la scène et la dessine, ou la cache (une consigne prend sa place) et arrête de la dessiner.
    func present(_ shown: Bool) {
        live = shown
        view?.setLive(shown)
    }

    /// La scène est-elle montrée ?
    var presenting: Bool { live }

    // MARK: Tourner l'objet du doigt

    /// La moitié à plat telle qu'elle est à l'écran en ce moment, dans les points de la vue qui montre la scène.
    func cornerDial() -> CornerDial? {
        guard corner, !shownStill, let layout = cornerLayout, let view, view.bounds.width > 1, view.bounds.height > 1 else { return nil }
        let plan = layout.cornerShow(spread: shownSpread, zoom: tuning.cornerZoom,
                                     advance: DepthControls(tuning: tuning).convergenceShift)
        return CornerDial(show: plan, width: view.bounds.width, foldY: view.bounds.height * cornerSplit,
                          floorHeight: view.bounds.height * (1 - cornerSplit),
                          meters: SIMD2<Float>(layout.width, layout.floorDepth))
    }

    /// Le doigt se pose-t-il sur la moitié à plat ? Un glissement parti de là tient l'objet.
    func floorGrabs(_ point: CGPoint) -> Bool {
        guard let dial = cornerDial() else { return false }
        return dial.onFloor(point)
    }

    /// Le doigt touche-t-il l'anneau de lumière, là où le spectateur le voit en ce moment ?
    func haloGrabs(_ point: CGPoint) -> Bool {
        guard let dial = cornerDial() else { return false }
        return dial.onHalo(point, eye: engine.lastFrame()?.tracked.center)
    }

    /// Le doigt glisse sur la moitié à plat : l'objet tourne avec lui, d'un demi-tour pour toute la largeur.
    func sweep(from: CGPoint, to: CGPoint) {
        wake()
        guard let dial = cornerDial() else { return }
        engine.rotate(by: dial.sweep(from: from, to: to))
    }

    /// La bataille spatiale : le doigt pilote le vaisseau. Le point est ramené à la moitié à plat (de gauche à
    /// droite, et du pli au bord avant) ; au-dessus du pli, le vaisseau reste en haut.
    func steer(_ point: CGPoint) {
        wake()
        guard corner, let view, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let foldY = view.bounds.height * cornerSplit
        let floor = max(1, view.bounds.height - foldY)
        SpaceRun.input.set(SpaceRun.aim(u: Float(point.x / view.bounds.width - 0.5), v: Float((point.y - foldY) / floor)))
    }

    /// Copie le fichier choisi dans les documents de l'app.
    func importModel(from url: URL) -> Bool {
        ModelLoader.importFile(from: url)
    }

    func recenter() {
        tracker.recenter()
    }

    /// Ce que le système dit de l'écran qui montre la fenêtre. Tant que la vue n'est dans aucune fenêtre, on ne
    /// sait que l'échelle annoncée à la vue : aucun écran « principal » n'est supposé.
    private func reading(for view: UIView) -> DisplayReading {
        let pad = view.traitCollection.userInterfaceIdiom == .pad
        if let screen = view.window?.windowScene?.screen { return DisplayReading(screen: screen, pad: pad) }
        var reading = DisplayReading()
        reading.nativeScale = Float(view.traitCollection.displayScale)
        reading.pad = pad
        return reading
    }

    // MARK: Les écrans

    /// La charnière a bougé (`onHingeChange`).
    func setHinge(_ reading: HingeReading) {
        device.update(hinge: reading)
    }

    /// La fenêtre a changé : sa taille, ses marges ou ses zones réservées.
    func setSurface(_ surface: FoldSurface) {
        device.update(surface: surface)
    }

    /// L'état de l'appareil pour une fenêtre donnée, sans rien modifier : la mise en page le demande pendant
    /// qu'elle se calcule.
    func foldState(for surface: FoldSurface) -> FoldState {
        device.resolve(surface: surface)
    }

    /// L'appareil a changé d'état : le coordinateur refait ce qui dépend de l'écran, dans l'ordre, puis
    /// l'interface est prévenue.
    private func foldChanged(_ state: FoldState) {
        transitions.move(to: state, now: CACurrentMediaTime())
        if fold != state { fold = state }
    }

    /// La taille réelle des écrans et le mode de rendu, à refaire quand la vue change de taille ou de place, quand
    /// la charnière bouge ou quand un réglage change. Rien de la scène n'est reconstruit ici : l'objet, sa
    /// rotation et les réglages de profondeur restent ce qu'ils sont.
    /// Vrai pendant le second calcul qui suit l'échec du rendu en deux images : il n'y en a jamais de troisième.
    private var retrying = false

    func relayout() {
        guard let view, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let orientation = view.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
        let seen = reading(for: view)
        let state = device.state
        let hinge = device.angle
        // 1. Où est la vue dans la fenêtre, et ce que le pli lui fait.
        let frame = view.window == nil ? view.bounds : view.convert(view.bounds, to: nil)
        let window = device.surface.size.width > 1 ? device.surface.size : (view.window?.bounds.size ?? view.bounds.size)
        let stage = FoldGeometryEngine.stage(frame: frame, in: window, state: state)
        // 2. La taille réelle, avec la dalle et la calibration de l'écran en service.
        let measure = MultiDisplayCalibrationEngine.measure(bounds: view.bounds.size, safeArea: view.safeAreaInsets, reading: seen,
                                                            orientation: orientation, machine: device.machine, role: state.role,
                                                            trim: tuning.scale, hinge: hinge)
        var found = measure.geometry
        // L'objectif de l'écran intérieur n'est pas en haut au milieu comme sur un iPhone : quand sa place a été
        // relevée sur ce modèle, c'est elle qui sert (elle ne compte que pour la « position absolue »).
        if state.role == .inner, let lens = FoldableCatalog.innerLens(machine: device.machine),
           let mount = FoldGeometryEngine.observedMount(lens: lens, window: window, frame: frame, orientation: orientation,
                                                        pointsPerMeter: found.pointsPerMeter) {
            found.cameraMount = mount
        }
        let folded = stage.split != nil
        // 3. Le mode de rendu, puis la projection.
        let verdict = RenderingModeManager.resolve(requested: RenderMode(rawValue: tuning.mode) ?? .dynamic,
                                                   folded: folded, metal: view.canRenderStereo)
        let options = StereoOptions(tuning: tuning, mode: verdict.mode)
        let layout = FoldGeometryEngine.layout(found, stage: stage, hinge: hinge, hingeTrim: tuning.hingeTrim,
                                               halved: RenderingModeManager.halvesWindow(options), objectSize: device.objectSize)
        // De quel côté du pli est l'objectif : ce que le système signale, sinon ce qui a été relevé sur ce modèle,
        // sinon le réglage du spectateur.
        let observed = state.role == .inner
            ? FoldGeometryEngine.observedSide(lens: FoldableCatalog.innerLens(machine: device.machine), fold: state.fold,
                                              size: window, orientation: orientation) : 0
        let placed = FoldGeometryEngine.lens(state: state, stage: stage, observed: observed, automatic: tuning.cameraAuto,
                                             manualOnWall: tuning.cameraOnWall, manualAcross: tuning.cameraAcross)
        let relay = FoldGeometryEngine.relay(stage: stage, hinge: hinge, hingeTrim: tuning.hingeTrim,
                                             pointsPerMeter: found.pointsPerMeter, cameraOnWall: placed.onWall,
                                             cameraAcross: placed.across)
        engine.set(layout: layout, mount: found.cameraMount, pad: seen.pad, relay: relay, cameraOnWall: placed.onWall)
        if verdict.mode.isStereo != stereo {
            stereo = verdict.mode.isStereo
            engine.set(stereo: stereo)
        }
        // 4. Le rendu : une zone de dessin par moitié d'écran, coupées là où passe le pli.
        if !view.arrange(split: stage.split, options: options), !retrying {
            // Le rendu en deux images n'a pas pu démarrer : on refait le calcul, une seule fois, et il retombe sur
            // la vue unique.
            retrying = true
            defer { retrying = false }
            relayout()
            return
        }
        pace()
        // 5. Le suivi : comment la caméra voit le visage.
        tracker.fromBelow = (folded && !placed.onWall) || relay?.edge == .bottom
        tracker.orientation = orientation
        let made = MultiDisplayCalibrationEngine.profile(state: state, stage: stage, measure: measure, usable: frame, layout: layout,
                                                         calibration: MultiDisplayCalibrationEngine.working(tuning), hinge: hinge)
        profile = made
        let line = made.summary
        // Ce qu'il faut pour retrouver le demi-cercle sous le doigt, et l'angle à afficher (celui qui sert au
        // dessin, correction du spectateur comprise).
        cornerLayout = folded ? layout : nil
        cornerSplit = stage.split ?? 0.5
        let degrees = folded ? hinge.map { Int(FoldGeometryEngine.opening(hinge: $0, trim: tuning.hingeTrim).rounded()) } : nil
        if degrees != readout.degrees {
            DispatchQueue.main.async { self.readout.set(degrees) }
        }
        if folded != corner || found != geometry || verdict.mode != renderMode || verdict.reason != modeNote || line != displayLine
            || placed != lens {
            // Hors de la mise en page en cours : l'interface se redessine au tour suivant.
            DispatchQueue.main.async {
                self.corner = folded
                self.geometry = found
                self.pointsPerMeter = found.pointsPerMeter
                self.renderMode = verdict.mode
                self.modeNote = verdict.reason
                self.displayLine = line
                self.lens = placed
            }
        }
    }

    // MARK: Les gestes de la main

    /// Un geste de la main devant l'écran, sur le fil principal.
    var onHand: ((HandGesture) -> Void)? {
        get { tracker.onHand }
        set { tracker.onHand = newValue }
    }

    /// Une main est vue (ou ne l'est plus) devant l'écran, sur le fil principal.
    var onHandNear: ((HandPresence) -> Void)? {
        get { tracker.onHandNear }
        set { tracker.onHandNear = newValue }
    }

    /// Ce que le suivi de la main coûte, mesuré sur l'appareil ; rien tant qu'aucune image n'a été analysée.
    var handMeasure: HandMeasure? { tracker.hands.measure }

    /// La main n'est cherchée que si le réglage le veut et que l'objet est appelé : l'anneau qui attend se
    /// touche du doigt.
    private func followHands() {
        tracker.hands.engine = tuning.handEngine
        tracker.hands.enabled = tuning.hands && tuning.tracking && summoned
    }

    /// La main fait tourner l'objet, tout de suite et sans élan, comme le doigt sur la moitié à plat.
    func turnByHand(_ angle: Float) {
        wake()
        engine.rotate(by: angle)
    }

    /// Un glissement du doigt hors du demi-cercle : il fait tourner l'objet, avec de l'élan.
    func drag(dx: Float) {
        wake()
        engine.turn(by: dx * 0.012)
    }
}

/// L'angle de la charnière tel qu'il est affiché dans le coin, en degrés entiers.
final class CornerReadout: ObservableObject {
    @Published private(set) var degrees: Int?

    func set(_ new: Int?) {
        if new != degrees { degrees = new }
    }
}

/// La moitié à plat du coin à points, dans les points de la vue qui montre la scène : elle y est vue bien à plat,
/// de sorte qu'un point de l'écran est un point de la table. Le doigt y tourne l'objet en glissant de côté.
struct CornerDial: Equatable {
    var show: CornerShow
    /// La largeur de la vue, la hauteur où passe le pli et la hauteur de la moitié à plat, en points.
    var width: CGFloat
    var foldY: CGFloat
    var floorHeight: CGFloat
    /// La largeur de l'écran et la profondeur de la moitié à plat, en mètres.
    var meters: SIMD2<Float>

    /// Un point de la vue, ramené sur la moitié à plat : en mètres, x vers la droite depuis le milieu, z depuis
    /// la charnière vers le spectateur. `nil` : le point est au-dessus du pli.
    func floorPoint(_ p: CGPoint) -> SIMD2<Float>? {
        guard width > 1, floorHeight > 1, p.y >= foldY else { return nil }
        return SIMD2<Float>(Float(p.x / width - 0.5) * meters.x, Float((p.y - foldY) / floorHeight) * meters.y)
    }

    /// Ce point de la vue est-il sur la moitié à plat ?
    func onFloor(_ p: CGPoint) -> Bool { floorPoint(p) != nil }

    /// L'angle dont l'objet tourne quand le doigt glisse de `a` à `b` sur la moitié à plat, en radians : un
    /// demi-tour pour toute la largeur de l'écran, vers la droite quand le doigt va à droite. Sorti de la moitié
    /// à plat, le doigt ne tourne plus rien.
    func sweep(from a: CGPoint, to b: CGPoint) -> Float {
        guard width > 1, onFloor(a), onFloor(b) else { return 0 }
        return Float((b.x - a.x) / width) * .pi
    }

    /// Le doigt posé là touche-t-il l'anneau de lumière, tel que le voit un œil placé en `eye` (dans le monde) ?
    /// Sans œil connu, c'est le point de vue par défaut. La marge autour de l'anneau est celle d'un doigt.
    func onHalo(_ p: CGPoint, eye: SIMD3<Float>? = nil) -> Bool {
        guard let at = floorPoint(p), let seen = eye.flatMap({ show.haloSeen(from: $0) }) ?? show.haloSeen(from: show.restEye) else {
            return false
        }
        let slack = Float(16 / floorHeight) * meters.y
        return simd_distance(at, seen.centre) <= seen.radius + slack
    }

    /// Le doigt posé là est-il sur le demi-cercle qui entoure l'objet ? La marge autour de la bande est celle d'un doigt.
    func grabs(_ p: CGPoint) -> Bool {
        guard let at = floorPoint(p) else { return false }
        let slack = Float(14 / floorHeight) * meters.y
        return show.onDial(x: at.x, z: at.y, slack: slack)
    }

    /// L'angle dont l'objet tourne quand le doigt passe de `a` à `b`, en radians : celui que le doigt parcourt
    /// autour de l'objet.
    func turn(from a: CGPoint, to b: CGPoint) -> Float {
        guard let from = floorPoint(a), let to = floorPoint(b) else { return 0 }
        var angle = show.bearing(x: to.x, z: to.y) - show.bearing(x: from.x, z: from.y)
        if angle > .pi { angle -= 2 * .pi }
        if angle < -.pi { angle += 2 * .pi }
        return angle
    }
}

/// La scène 3D dans l'interface.
struct StageHost: UIViewRepresentable {
    let show: Showcase

    func makeUIView(context: Context) -> StageView {
        let view = StageView(stage: show.engine)
        show.view = view
        view.setLive(show.presenting)
        view.onLayout = { [weak show] _ in show?.relayout() }
        // Les caméras sont cherchées par rapport à cette vue : celle qui regarde le spectateur dépend de l'écran
        // sur lequel elle se trouve.
        show.cameras.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: StageView, context: Context) {}
}

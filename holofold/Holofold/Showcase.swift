import SwiftUI
import UIKit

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
    /// Vrai sur un iPhone Duo à moitié plié : l'objet est dans le coin.
    @Published private(set) var corner = false
    @Published private(set) var asleep = false
    /// Le point de vue est fixé à la main, pour filmer : la caméra ne suit plus personne.
    @Published var filming = false {
        didSet { if oldValue != filming { applyViewpoint(reset: true) } }
    }
    @Published private(set) var viewpoint = Viewpoint()
    @Published private(set) var pointsPerMeter: Float = 6040
    /// Le mode de rendu réellement utilisé, et pourquoi ce n'est pas celui demandé s'il a fallu en changer.
    @Published private(set) var renderMode = RenderMode.dynamic
    @Published private(set) var modeNote: String?
    @Published private(set) var geometry = ScreenGeometry()
    /// Le panneau de diagnostic est-il affiché par-dessus la scène ?
    @Published private(set) var showsDiagnostics = false
    /// L'état de l'appareil pliable. Il ne change que par paliers (autre écran, autre posture), jamais à chaque
    /// degré de la charnière : l'interface ne se redessine pas pendant qu'on plie.
    @Published private(set) var fold = FoldState()
    /// L'écran en service, sa taille et d'où vient le chiffre, en une ligne.
    @Published private(set) var displayLine = ""
    /// De quel côté du pli est l'objectif qui suit le visage, et d'où on le tient.
    @Published private(set) var lens = LensPlacement()
    /// Vrai quand l'objet est dans le coin et que le décor est le semis de points : le demi-cercle, le curseur
    /// de taille et l'angle de la charnière sont proposés.
    @Published private(set) var dotted = false
    /// L'angle de la charnière, pour l'afficher. À part : il change à chaque degré, et seul son petit cartouche
    /// se redessine alors.
    let readout = CornerReadout()

    /// L'app vient de changer d'écran : les réglages doivent passer à la calibration de cet écran. Rend les
    /// réglages une fois passés, ou `nil` s'il n'y a rien à changer.
    var adoptCalibration: ((DisplayRole) -> Tuning?)?
    /// Le profil de l'écran en service, refait à chaque mise en place des écrans.
    private(set) var profile: (any FoldableDisplayProfile)?

    private(set) var tuning = Tuning()
    private var shown = ""
    private var running = false
    private var stereo = false
    private var lastSeen = CACurrentMediaTime()
    private var lastTouch = CACurrentMediaTime()
    private var timer: Timer?
    private var debugView: Viewpoint?
    private var debugMode: Int?
    private var debugScript: String?
    private var debugDiagnostics = false
    private var debugDecor: Int?
    private var debugZoom: Float?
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
        // hauteur en degrés, distance en centimètres), « -mode 2 » choisit le mode de rendu, « -sim sway » rejoue un
        // visage simulé, « -diag 1 » montre le diagnostic, « -clock 2.9 » fige l'objet exposé tel qu'il est 2,9 s
        // après son arrivée (un animal en plein mouvement), « -spin 40 » le tourne de 40° et l'y laisse,
        // « -decor 1 » remet la pièce en retrait sur l'écran plié, « -zoom 1.4 » grossit l'objet dans le coin.
        let defaults = UserDefaults.standard
        if let clock = defaults.string(forKey: "clock").flatMap({ Float($0) }) { engine.set(clock: clock) }
        if let spin = defaults.string(forKey: "spin").flatMap({ Float($0) }) { engine.set(heading: spin * .pi / 180) }
        debugDecor = defaults.string(forKey: "decor").flatMap { Int($0) }
        debugZoom = defaults.string(forKey: "zoom").flatMap { Float($0) }
        if let fold = defaults.string(forKey: "fold").flatMap({ Double($0) }) { device.force(degrees: fold) }
        if let parts = defaults.string(forKey: "view")?.split(separator: ",").compactMap({ Float($0) }), parts.count == 3 {
            debugView = Viewpoint(turn: parts[0] * .pi / 180, rise: parts[1] * .pi / 180, distance: parts[2] / 100)
            engine.set(viewpoint: debugView)
        }
        debugMode = defaults.string(forKey: "mode").flatMap { Int($0) }
        debugScript = defaults.string(forKey: "sim")
        debugDiagnostics = defaults.string(forKey: "diag") == "1"
        #endif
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
    }

    func stop() {
        guard running else { return }
        running = false
        tracker.stop()
        timer?.invalidate()
        timer = nil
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
        let quiet = watching && !seen && !filming && now - lastSeen > 45 && now - lastTouch > 45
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
        if let debugMode { wanted.mode = debugMode }
        if let debugScript { wanted.simulation = debugScript }
        if debugDiagnostics { wanted.diagnostics = true }
        if let debugDecor { wanted.cornerDecor = debugDecor }
        if let debugZoom { wanted.cornerZoom = debugZoom }
        tuning = wanted
        if showsDiagnostics != wanted.diagnostics { showsDiagnostics = wanted.diagnostics }
        engine.set(tuning: wanted)
        SoundBoard.shared.muted = !wanted.sound
        tracker.smoothing = wanted.smoothing
        tracker.mapping = AxisMapping(swapped: wanted.swapAxes, signX: wanted.flipX ? -1 : 1, signY: wanted.flipY ? -1 : 1)
        tracker.interocular = max(0.05, min(0.075, wanted.ipd))
        tracker.simulation = SimulatedFaceProvider.Script(rawValue: wanted.simulation)
        follow()
        keepAwake()
        if again { relayout() }
    }

    /// Montre un objet. Il est construit en double : le vrai, et son reflet dans le sol.
    func show(_ id: String) {
        shown = id
        // L'objet précédent se tait tout de suite : sa voix ne déborde pas sur le suivant. Les sons du nouveau
        // sont ouverts à l'avance.
        SoundBoard.shared.stop()
        if let kind = Dinosaur.kinds[id] { SoundBoard.shared.prepare([kind.voice, .step]) }
        let object = Gallery.build(id)
        shownSpread = object.spread
        shownStill = object.still
        engine.show(object, reflection: Gallery.build(id).asReflection())
    }

    // MARK: Le coin à points

    /// Le décor voulu pour l'écran plié est-il le semis de points ?
    var wantsDots: Bool { tuning.cornerDecor == 0 }

    /// Le demi-cercle tel qu'il est à l'écran en ce moment, dans les points de la vue qui montre la scène.
    func cornerDial() -> CornerDial? {
        guard dotted, !shownStill, let layout = cornerLayout, let view, view.bounds.width > 1, view.bounds.height > 1 else { return nil }
        let plan = layout.cornerShow(spread: shownSpread, zoom: tuning.cornerZoom,
                                     advance: DepthControls(tuning: tuning).convergenceShift)
        return CornerDial(show: plan, width: view.bounds.width, foldY: view.bounds.height * cornerSplit,
                          floorHeight: view.bounds.height * (1 - cornerSplit),
                          meters: SIMD2<Float>(layout.width, layout.floorDepth))
    }

    /// Le doigt se pose-t-il sur le demi-cercle ?
    func dialGrabs(_ point: CGPoint) -> Bool {
        guard !filming, let dial = cornerDial() else { return false }
        return dial.grabs(point)
    }

    /// Le doigt glisse le long du demi-cercle : l'objet tourne du même angle, vu de sa place.
    func dial(from: CGPoint, to: CGPoint) {
        wake()
        guard let dial = cornerDial() else { return }
        engine.rotate(by: dial.turn(from: from, to: to))
    }

    var showing: String { shown }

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

    /// Ce que cet appareil sait faire, demandé au système à l'instant.
    func capabilities() -> DeviceCapabilities {
        var found = DeviceCapabilityManager.probe(reading: view.map { reading(for: $0) } ?? DisplayReading())
        if device.hinge.present {
            var line = fold.role.name + " · " + fold.posture.name
            if let angle = device.angle { line += String(format: " · %.0f°", angle) }
            if let fold = fold.fold, !fold.measured { line += " · " + T("pli supposé au milieu", "fold assumed in the middle") }
            found.display = line
        }
        if cameras.choice.basis != .none || device.hinge.present {
            found.camera = cameras.summary
            if let line = fold.fold, cameras.choice.basis != .none { found.lens = lensLine(axis: line.axis) }
        }
        return found
    }

    /// Où est l'objectif par rapport au pli, et d'où on le tient, en une ligne.
    private func lensLine(axis: FoldAxis) -> String {
        let basis: String
        switch lens.basis {
        case .system: basis = T("zone signalée par le système", "zone reported by the system")
        case .device: basis = T("relevé sur un appareil de ce modèle", "observed on a device of this model")
        case .manual: return T("réglage manuel", "manual setting")
        }
        let half: String
        if axis == .horizontal {
            half = lens.side < 0 ? T("moitié du haut", "top half") : T("moitié du bas", "bottom half")
        } else {
            half = lens.side < 0 ? T("moitié gauche", "left half") : T("moitié droite", "right half")
        }
        return half + " · " + basis
    }

    /// Pour le diagnostic posé sur la scène : l'écran en service, le pli et la caméra du suivi, tels qu'ils sont
    /// à l'instant.
    var deviceLines: [String] {
        var out: [String] = []
        if device.hinge.present {
            var line = "ÉCRAN  " + fold.role.name + " · " + fold.posture.name
            if let angle = device.angle { line += String(format: " · %.0f°", angle) }
            out.append(line)
            let window = device.surface.size
            let turned = view?.window?.windowScene?.effectiveGeometry.interfaceOrientation
            let held = turned.map { $0.isPortrait ? "portrait" : ($0.isLandscape ? "paysage" : "inconnue") } ?? "?"
            out.append(String(format: "       fenêtre %.0f × %.0f pt · interface ", Double(window.width), Double(window.height))
                       + held + " · \(transitions.count) transition(s)")
            if let f = fold.fold {
                out.append("       pli " + (f.axis == .horizontal ? "horizontal" : "vertical")
                           + String(format: " à %.0f pt · ", Double(f.position))
                           + (f.measured ? "zone du système" : "supposé au milieu")
                           + (f.active ? " · actif" : " · à plat"))
            }
        }
        out.append("CAMÉRA " + cameras.summary)
        if fold.fold != nil {
            let half: String
            switch (fold.fold?.axis, lens.side) {
            case (.horizontal?, -1): half = "moitié du haut"
            case (.horizontal?, 1): half = "moitié du bas"
            case (.vertical?, -1): half = "moitié gauche"
            case (.vertical?, 1): half = "moitié droite"
            default: half = lens.onWall ? "moitié relevée" : "moitié à plat"
            }
            let basis: String
            switch lens.basis {
            case .system: basis = "zone du système"
            case .device: basis = "relevé sur ce modèle"
            case .manual: basis = "réglage manuel"
            }
            out.append("       objectif " + half + " · " + basis)
        }
        return out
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
        // Le coin à points : ce qu'il faut pour retrouver le demi-cercle sous le doigt, et l'angle à afficher
        // (celui qui sert au dessin, correction du spectateur comprise).
        let dots = folded && tuning.cornerDecor == 0
        cornerLayout = folded ? layout : nil
        cornerSplit = stage.split ?? 0.5
        let degrees = folded ? hinge.map { Int(FoldGeometryEngine.opening(hinge: $0, trim: tuning.hingeTrim).rounded()) } : nil
        if degrees != readout.degrees {
            DispatchQueue.main.async { self.readout.set(degrees) }
        }
        if folded != corner || found != geometry || verdict.mode != renderMode || verdict.reason != modeNote || line != displayLine
            || placed != lens || dots != dotted {
            // Hors de la mise en page en cours : l'interface se redessine au tour suivant.
            DispatchQueue.main.async {
                let changed = self.corner != folded
                self.corner = folded
                self.dotted = dots
                self.geometry = found
                self.pointsPerMeter = found.pointsPerMeter
                self.renderMode = verdict.mode
                self.modeNote = verdict.reason
                self.displayLine = line
                self.lens = placed
                if changed { self.applyViewpoint(reset: true) }
            }
        }
    }

    // MARK: Le point de vue fixe

    private func applyViewpoint(reset: Bool) {
        if reset {
            // La place de repos de la caméra virtuelle est celle du profil de l'écran en service.
            viewpoint = profile?.rest ?? (corner ? Viewpoint(turn: 0, rise: 0.87, distance: 0.42) : Viewpoint(turn: 0, rise: 0, distance: 0.4))
        }
        if let debugView {
            engine.set(viewpoint: debugView)
        } else {
            engine.set(viewpoint: filming ? viewpoint : nil)
        }
    }

    /// Un glissement du doigt : en tournage, il déplace le point de vue ; sinon il fait tourner l'objet.
    func drag(dx: Float, dy: Float) {
        wake()
        guard filming else {
            engine.turn(by: dx * 0.012)
            return
        }
        viewpoint.turn = max(-1.05, min(1.05, viewpoint.turn - dx * 0.006))
        let range: ClosedRange<Float> = corner ? 0.2...1.45 : -0.7...0.7
        viewpoint.rise = max(range.lowerBound, min(range.upperBound, viewpoint.rise + dy * 0.005))
        applyViewpoint(reset: false)
    }

    func zoom(to distance: Float) {
        guard filming else { return }
        viewpoint.distance = max(0.2, min(1, distance))
        applyViewpoint(reset: false)
    }
}

/// L'angle de la charnière tel qu'il est affiché dans le coin, en degrés entiers.
final class CornerReadout: ObservableObject {
    @Published private(set) var degrees: Int?

    func set(_ new: Int?) {
        if new != degrees { degrees = new }
    }
}

/// Le demi-cercle du coin à points, dans les points de la vue qui montre la scène : la moitié à plat y est vue
/// bien à plat, de sorte qu'un point de l'écran est un point de la table.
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

    /// Le doigt posé là prend-il le demi-cercle ? La marge autour de la bande est celle d'un doigt.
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
        view.onLayout = { [weak show] _ in show?.relayout() }
        // Les caméras sont cherchées par rapport à cette vue : celle qui regarde le spectateur dépend de l'écran
        // sur lequel elle se trouve.
        show.cameras.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: StageView, context: Context) {}
}

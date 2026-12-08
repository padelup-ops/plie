import SwiftUI
import UIKit

/// Le chef d'orchestre : il relie le suivi de l'œil, le moteur de relief et l'interface. Tout se passe sur le fil
/// principal ; les mesures du visage et le dessin ont chacun leur fil et ne passent jamais par ici.
final class Showcase: ObservableObject {
    let engine = SpatialDepthEngine()
    let tracker = HeadTrackingEngine()
    let diagnostics = TrackingDiagnostics()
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

    private(set) var tuning = Tuning()
    private var shown = ""
    private var hinge: Double?
    private var running = false
    private var stereo = false
    private var lastSeen = CACurrentMediaTime()
    private var lastTouch = CACurrentMediaTime()
    private var timer: Timer?
    private var debugView: Viewpoint?
    private var debugMode: Int?
    private var debugScript: String?
    private var debugDiagnostics = false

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
        #if DEBUG
        // Pour les captures d'écran : « -fold 95 » plie l'écran, « -view 20,50,42 » fixe le point de vue (tour et
        // hauteur en degrés, distance en centimètres), « -mode 2 » choisit le mode de rendu, « -sim sway » rejoue un
        // visage simulé, « -diag 1 » montre le diagnostic.
        let defaults = UserDefaults.standard
        if let fold = defaults.string(forKey: "fold").flatMap({ Double($0) }) { hinge = fold }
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
        let watching = mode == .face || mode == .camera
        let quiet = watching && !seen && !filming && now - lastSeen > 45 && now - lastTouch > 45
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

    /// La cadence de dessin, selon l'écran, la température, la batterie et la veille.
    private func pace() {
        guard let view else { return }
        let screen = view.window?.windowScene?.screen ?? UIScreen.main
        let info = ProcessInfo.processInfo
        let rate = DeviceCapabilityManager.frameRate(maximum: screen.maximumFramesPerSecond, thermal: info.thermalState,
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

    func apply(_ new: Tuning) {
        var wanted = new
        if let debugMode { wanted.mode = debugMode }
        if let debugScript { wanted.simulation = debugScript }
        if debugDiagnostics { wanted.diagnostics = true }
        tuning = wanted
        if showsDiagnostics != wanted.diagnostics { showsDiagnostics = wanted.diagnostics }
        engine.set(tuning: wanted)
        tracker.smoothing = wanted.smoothing
        tracker.mapping = AxisMapping(swapped: wanted.swapAxes, signX: wanted.flipX ? -1 : 1, signY: wanted.flipY ? -1 : 1)
        tracker.interocular = max(0.05, min(0.075, wanted.ipd))
        tracker.simulation = SimulatedFaceProvider.Script(rawValue: wanted.simulation)
        follow()
        keepAwake()
        relayout()
    }

    /// Montre un objet. Il est construit en double : le vrai, et son reflet dans le sol.
    func show(_ id: String) {
        shown = id
        engine.show(Gallery.build(id), reflection: Gallery.build(id).asReflection())
    }

    var showing: String { shown }

    /// Copie le fichier choisi dans les documents de l'app.
    func importModel(from url: URL) -> Bool {
        ModelLoader.importFile(from: url)
    }

    func recenter() {
        tracker.recenter()
    }

    /// Ce que cet appareil sait faire, demandé au système à l'instant.
    func capabilities() -> DeviceCapabilities {
        DeviceCapabilityManager.probe(screen: view?.window?.windowScene?.screen ?? UIScreen.main)
    }

    // MARK: Les écrans

    func setHinge(_ angle: Double?) {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "fold") != nil { return }
        #endif
        hinge = angle
        relayout()
    }

    /// La taille réelle des écrans et le mode de rendu, à refaire quand la vue change de taille, quand la charnière
    /// bouge ou quand un réglage change.
    func relayout() {
        guard let view, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let screen = view.window?.windowScene?.screen ?? UIScreen.main
        let orientation = view.window?.windowScene?.interfaceOrientation ?? .portrait
        let found = ScreenCalibrationEngine.geometry(bounds: view.bounds.size, safeArea: view.safeAreaInsets, screen: screen,
                                                     orientation: orientation, trim: tuning.scale, hinge: hinge)
        let folded = ScreenCalibrationEngine.isFolded(found)
        let verdict = RenderingModeManager.resolve(requested: RenderMode(rawValue: tuning.mode) ?? .dynamic,
                                                   folded: folded, metal: view.canRenderStereo)
        let options = StereoOptions(tuning: tuning, mode: verdict.mode)
        let layout = ScreenCalibrationEngine.layout(found, hingeTrim: tuning.hingeTrim,
                                                    halved: RenderingModeManager.halvesWindow(options))
        engine.set(layout: layout, mount: found.cameraMount, pad: UIDevice.current.userInterfaceIdiom == .pad)
        if verdict.mode.isStereo != stereo {
            stereo = verdict.mode.isStereo
            engine.set(stereo: stereo)
        }
        if !view.arrange(split: folded, options: options) {
            // Le rendu en deux images n'a pas pu démarrer : on refait le calcul, qui retombera sur la vue unique.
            relayout()
            return
        }
        pace()
        tracker.fromBelow = folded && !tuning.cameraOnWall
        tracker.orientation = orientation
        if folded != corner || found != geometry || verdict.mode != renderMode || verdict.reason != modeNote {
            // Hors de la mise en page en cours : l'interface se redessine au tour suivant.
            DispatchQueue.main.async {
                let changed = self.corner != folded
                self.corner = folded
                self.geometry = found
                self.pointsPerMeter = found.pointsPerMeter
                self.renderMode = verdict.mode
                self.modeNote = verdict.reason
                if changed { self.applyViewpoint(reset: true) }
            }
        }
    }

    // MARK: Le point de vue fixe

    private func applyViewpoint(reset: Bool) {
        if reset {
            viewpoint = corner ? Viewpoint(turn: 0, rise: 0.87, distance: 0.42) : Viewpoint(turn: 0, rise: 0, distance: 0.4)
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

/// La scène 3D dans l'interface.
struct StageHost: UIViewRepresentable {
    let show: Showcase

    func makeUIView(context: Context) -> StageView {
        let view = StageView(stage: show.engine)
        show.view = view
        view.onLayout = { [weak show] _ in show?.relayout() }
        return view
    }

    func updateUIView(_ uiView: StageView, context: Context) {}
}

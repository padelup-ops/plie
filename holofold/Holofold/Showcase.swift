import SwiftUI
import UIKit

/// Le chef d'orchestre : il relie le suivi de l'œil, la scène et l'interface. Tout se passe sur le fil principal.
final class Showcase: ObservableObject {
    let stage = Stage()
    let tracker = HeadTracker()
    weak var view: StageView?

    @Published private(set) var mode: HeadTracker.Mode = .none
    @Published private(set) var seen = false
    /// Vrai sur un iPhone Duo à moitié plié : l'objet est dans le coin.
    @Published private(set) var corner = false
    @Published private(set) var asleep = false
    /// Le point de vue est fixé à la main, pour filmer : la caméra ne suit plus personne.
    @Published var filming = false {
        didSet { if oldValue != filming { applyViewpoint(reset: true) } }
    }
    @Published private(set) var viewpoint = Viewpoint()
    @Published private(set) var pointsPerMeter: Float = 6040

    private var tuning = Tuning()
    private var shown = ""
    private var hinge: Double?
    private var running = false
    private var lastSeen = CACurrentMediaTime()
    private var lastTouch = CACurrentMediaTime()
    private var timer: Timer?
    private var debugView: Viewpoint?

    init() {
        tracker.onEye = { [weak self] sample in
            guard let self else { return }
            // Le capteur 3D donne 60 mesures par seconde, la caméra ordinaire 30 : la vue rejoint la mesure plus
            // ou moins vite pour rester fluide entre deux mesures.
            self.stage.feed(sample, pace: self.tracker.mode == .face ? 45 : 28)
        }
        tracker.onMode = { [weak self] mode in self?.mode = mode }
        tracker.onSeen = { [weak self] seen in
            guard let self else { return }
            self.seen = seen
            self.lastSeen = CACurrentMediaTime()
            if seen { self.wake() }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        NotificationCenter.default.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keepAwake()
        }
        #if DEBUG
        // Pour les captures d'écran : « -fold 95 » plie l'écran, « -view 20,50,42 » fixe le point de vue
        // (tour et hauteur en degrés, distance en centimètres).
        let defaults = UserDefaults.standard
        if let fold = defaults.string(forKey: "fold").flatMap({ Double($0) }) { hinge = fold }
        if let parts = defaults.string(forKey: "view")?.split(separator: ",").compactMap({ Float($0) }), parts.count == 3 {
            debugView = Viewpoint(turn: parts[0] * .pi / 180, rise: parts[1] * .pi / 180, distance: parts[2] / 100)
            stage.set(viewpoint: debugView)
        }
        #endif
    }

    // MARK: Marche, arrêt, veille

    func start() {
        guard !running else { return }
        running = true
        tracker.start()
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

    /// Personne devant l'écran depuis un moment : une image par seconde, et la caméra ne regarde plus que de temps
    /// en temps. Tout repart dès qu'un visage revient ou qu'on touche l'écran.
    private func doze() {
        let now = CACurrentMediaTime()
        let watching = mode == .face || mode == .camera
        let quiet = watching && !seen && !filming && now - lastSeen > 45 && now - lastTouch > 45
        guard quiet != asleep else { return }
        asleep = quiet
        view?.slow(quiet)
        tracker.idle = quiet
    }

    func wake() {
        lastTouch = CACurrentMediaTime()
        guard asleep else { return }
        asleep = false
        view?.slow(false)
        tracker.idle = false
    }

    private func keepAwake() {
        let state = UIDevice.current.batteryState
        let charging = state == .charging || state == .full
        UIApplication.shared.isIdleTimerDisabled = running && (tuning.awake == 1 || (tuning.awake == 0 && charging))
    }

    // MARK: Réglages

    func apply(_ new: Tuning) {
        tuning = new
        stage.set(tuning: new)
        tracker.dominant = new.eye
        tracker.smoothing = new.smoothing
        tracker.mapping = HeadTracker.Mapping(swapped: new.swapAxes, signX: new.flipX ? -1 : 1, signY: new.flipY ? -1 : 1)
        keepAwake()
        relayout()
    }

    /// Montre un objet. Il est construit en double : le vrai, et son reflet dans le sol.
    func show(_ id: String) {
        shown = id
        stage.show(Gallery.build(id), reflection: Gallery.build(id).asReflection())
    }

    var showing: String { shown }

    /// Copie le fichier choisi dans les documents de l'app, puis l'expose.
    func importModel(from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let target = Gallery.modelURL
        try? FileManager.default.removeItem(at: target)
        do {
            try FileManager.default.copyItem(at: url, to: target)
        } catch {
            return false
        }
        return true
    }

    func recenter() {
        tracker.recenter()
    }

    // MARK: Les écrans

    func setHinge(_ angle: Double?) {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "fold") != nil { return }
        #endif
        hinge = angle
        relayout()
    }

    /// La taille réelle des écrans, à refaire quand la vue change de taille, quand la charnière bouge ou quand un
    /// réglage change.
    func relayout() {
        guard let view, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let screen = view.window?.windowScene?.screen ?? UIScreen.main
        let perMeter = Device.pointsPerMeter(screen: screen) / max(0.5, tuning.scale)
        let w = Float(view.bounds.width) / perMeter, h = Float(view.bounds.height) / perMeter
        // À moitié plié et tenu en hauteur : la pliure traverse l'écran par le milieu, comme un petit ordinateur.
        let folded = (hinge.map { $0 > 40 && $0 < 150 } ?? false) && view.bounds.height >= view.bounds.width
        var layout = Layout(width: w, wallHeight: h, floorDepth: 0, lift: .pi / 2)
        if folded, let hinge {
            let open = max(50, min(150, hinge + Double(tuning.hingeTrim)))
            layout = Layout(width: w, wallHeight: h / 2, floorDepth: h / 2, lift: Float((180 - open) * .pi / 180))
        }
        stage.set(layout: layout, pad: UIDevice.current.userInterfaceIdiom == .pad)
        view.arrange(split: folded)
        tracker.fromBelow = folded && !tuning.cameraOnWall
        tracker.orientation = view.window?.windowScene?.interfaceOrientation ?? .portrait
        if folded != corner || perMeter != pointsPerMeter {
            // Hors de la mise en page en cours : l'interface se redessine au tour suivant.
            DispatchQueue.main.async {
                let changed = self.corner != folded
                self.corner = folded
                self.pointsPerMeter = perMeter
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
            stage.set(viewpoint: debugView)
        } else {
            stage.set(viewpoint: filming ? viewpoint : nil)
        }
    }

    /// Un glissement du doigt : en tournage, il déplace le point de vue ; sinon il fait tourner l'objet.
    func drag(dx: Float, dy: Float) {
        wake()
        guard filming else {
            stage.turn(by: dx * 0.012)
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
        let view = StageView(stage: show.stage)
        show.view = view
        view.onLayout = { [weak show] _ in show?.relayout() }
        return view
    }

    func updateUIView(_ uiView: StageView, context: Context) {}
}

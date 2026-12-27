import AVFoundation
import CoreGraphics
import MetalKit
import QuartzCore
import SwiftUI
import UIKit

// Le cœur de l'appli : à chaque image, la caméra (ou le mannequin de la démonstration) entre, les gestes sont lus,
// les effets et le son sortent. Les écrans SwiftUI ne font qu'afficher ce que cet objet publie.

enum Mode: String { case home, demo, live }

/// Comment l'accueil se dispose selon la place : la feuille à gauche et le mannequin à droite, ou le mannequin
/// en haut et la feuille qui défile dessous.
struct HomeLayout: Equatable {
    var wide: Bool
    /// Écran large : la largeur de la feuille, depuis le bord gauche.
    var sheetWidth: CGFloat
    /// Écran étroit : la hauteur laissée au mannequin au-dessus de la feuille.
    var peek: CGFloat

    static func make(_ size: CGSize, half: Bool = false) -> HomeLayout {
        let wide = !half && (size.width >= 860 || (size.width >= 640 && size.width >= size.height * 1.2))
        return HomeLayout(wide: wide, sheetWidth: min(580, size.width * 0.5),
                          peek: half ? size.height * 0.5 : max(190, size.height * 0.34))
    }
}

final class Dojo: NSObject, ObservableObject, MTKViewDelegate {
    // Ce que les écrans affichent.
    @Published private(set) var mode: Mode = .home
    @Published private(set) var hint = ""
    @Published private(set) var activeTech: String?
    @Published var panelOpen = false
    @Published private(set) var status = ""
    @Published private(set) var statusWarn = false
    @Published private(set) var needsSettings = false
    @Published private(set) var toast: String?
    @Published private(set) var recording = false
    @Published private(set) var recSeconds = 0
    @Published private(set) var canFlip = false
    /// Vrai tant que la caméra tourne : c'est ce qui allume l'écran extérieur de l'iPhone Duo.
    @Published var cameraOn = false
    @Published var muted: Bool { didSet { sound.muted = muted; UserDefaults.standard.set(muted, forKey: "kiai.muted") } }
    @Published var energy: String { didSet { fx.energy = energy; UserDefaults.standard.set(energy, forKey: "kiai.energy") } }
    @Published var skeleton: Bool { didSet { UserDefaults.standard.set(skeleton, forKey: "kiai.skeleton") } }
    /// L'iPhone Duo est posé à demi ouvert : l'image tient sur la moitié du haut, les commandes sur celle du bas.
    @Published var half = false { didSet { if half != oldValue { placeDemo() } } }

    let engine = Engine()
    let fx = Effects()
    let demo = Demo()
    let renderer: Renderer?
    let camera = Camera()
    let tracker = Tracker()
    let recorder = Recorder()
    let sound = Sound.shared

    private(set) var W = 0
    private(set) var H = 0
    private var stagePoints = CGSize.zero
    private var insetLeft = 0.0, insetBottom = 0.0
    private var last = CACurrentMediaTime()
    private var sinceStart = 0.0
    private var lastHands = CACurrentMediaTime()
    private var lastCount = -1
    private var lastDetTime = 0.0
    private var facing: AVCaptureDevice.Position = .front
    private var opening = false
    /// Change chaque fois que la caméra est arrêtée : une ouverture demandée avant ne doit plus aboutir.
    private var cameraEpoch = 0
    /// Le système a suspendu la caméra (une autre appli l'utilise, un appel arrive).
    private var cameraPaused = false
    private var recStart = 0.0
    private var wantPhoto = false
    private var toastToken = 0

    // Le mannequin de la démonstration, redessiné à chaque image puis envoyé à la carte graphique.
    private var picture: CGContext?
    private var pictureScale = 1.0
    private var pictureTextures: [MTLTexture?] = [nil, nil, nil]
    private var pictureIndex = 0
    private var maskContext: CGContext?
    private var demoMask: MaskImage?

    /// Pour les captures automatiques : avancer la démonstration jusqu'à cet instant, puis figer l'image.
    var freezeAt: Double?
    private var frozen = false
    /// L'image figée est-elle déjà dessinée ? Tant qu'elle l'est, on la remontre telle quelle.
    private var frozenDrawn = false

    override init() {
        let d = UserDefaults.standard
        muted = d.bool(forKey: "kiai.muted")
        let saved = d.string(forKey: "kiai.energy") ?? "auto"
        energy = saved == "auto" || COLORS[saved] != nil ? saved : "auto"
        skeleton = d.bool(forKey: "kiai.skeleton")
        renderer = Renderer()
        super.init()
        fx.energy = energy
        sound.muted = muted
        sound.active = false
        camera.onFrame = { [weak self] buffer, _ in self?.tracker.feed(buffer) }
        camera.onInterruption = { [weak self] paused in self?.cameraPaused = paused }
    }

    // MARK: - Écrans

    func setMode(_ m: Mode) {
        if recording { stopRecording() }
        mode = m
        panelOpen = false
        engine.reset()
        fx.clear()
        sound.active = m != .home
        sinceStart = 0
        lastHands = CACurrentMediaTime()
        frozen = false
        frozenDrawn = false
        if m == .demo { demo.seek(0.6) }
        placeDemo()
        UIApplication.shared.isIdleTimerDisabled = m == .live
    }

    func goHome(keepStatus: Bool = false) {
        stopCamera()
        if !keepStatus { status = ""; statusWarn = false; needsSettings = false }
        setMode(.home)
    }

    func showDemo() {
        sound.start()
        status = ""; statusWarn = false; needsSettings = false
        setMode(.demo)
    }

    /// Touche sur une technique de la liste : la démonstration saute à ce geste.
    func show(_ tech: String) {
        guard mode != .live, let at = DEMO_STARTS[tech] else { return }
        demo.seek(at)
        engine.reset()
        frozen = false
        frozenDrawn = false
        if mode == .demo { panelOpen = false }
    }

    func say(_ text: String) {
        toast = text
        toastToken += 1
        let token = toastToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.toastToken == token { self?.toast = nil }
        }
    }

    // MARK: - Caméra

    func startCamera() {
        sound.start()
        guard !opening else { return }
        opening = true
        status = L("Ouverture de la caméra…"); statusWarn = false; needsSettings = false
        let epoch = cameraEpoch
        camera.start(facing) { [weak self] failure in
            guard let self = self else { return }
            self.opening = false
            // « Accueil » a été touché pendant l'ouverture : la caméra ne doit pas revenir toute seule.
            guard epoch == self.cameraEpoch else {
                self.camera.stop()
                if self.mode != .live { self.status = "" }
                return
            }
            if let failure = failure {
                switch failure {
                case .denied: self.status = L("La caméra n’est pas autorisée. Ouvre Réglages, puis Kiai, et active Caméra.")
                case .missing: self.status = L("Aucune caméra trouvée sur cet appareil. La démo montre toutes les techniques.")
                case .busy: self.status = L("La caméra n’a pas démarré. Ferme les autres applis qui l’utilisent, puis relance.")
                }
                self.statusWarn = true
                self.needsSettings = failure == .denied
                if self.mode == .live { self.goHome(keepStatus: true) }
                return
            }
            self.status = ""
            self.tracker.reset()
            self.cameraPaused = false
            self.cameraOn = true
            self.canFlip = Camera.hasBothSides
            if self.mode != .live { self.setMode(.live) } else { self.engine.reset() }
        }
    }

    func flipCamera() {
        // Tant qu'une ouverture est en cours, un second appui ne compte pas : le côté voulu resterait faux.
        guard !opening else { return }
        facing = facing == .front ? .back : .front
        startCamera()
    }

    private func stopCamera() {
        cameraEpoch += 1
        camera.stop()
        tracker.reset()
        cameraPaused = false
        if cameraOn { cameraOn = false }
        if canFlip { canFlip = false }
    }

    /// L'appli passe à l'arrière-plan ou revient.
    func setActive(_ active: Bool) {
        if !active {
            if recording { stopRecording() }
            sound.pause()
        } else {
            sound.resume()
            last = CACurrentMediaTime()
        }
    }

    // MARK: - Photo et film

    func takePhoto() { wantPhoto = true }

    func toggleRecording() {
        if recording { stopRecording(); return }
        guard W > 0, recorder.start(width: W, height: H, sound: sound.format) else { say(L("L’enregistrement a échoué.")); return }
        sound.onBuffer = { [weak self] buffer, when in self?.recorder.add(buffer, when) }
        recStart = CACurrentMediaTime()
        recSeconds = 0
        recording = true
    }

    private func stopRecording() {
        guard recording else { return }
        recording = false
        sound.onBuffer = nil
        // Si l'appli passe à l'arrière-plan à ce moment, le système lui laisse le temps de finir le film et de le ranger.
        var task = UIBackgroundTaskIdentifier.invalid
        let release = {
            if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid }
        }
        task = UIApplication.shared.beginBackgroundTask(expirationHandler: release)
        recorder.stop { [weak self] outcome in
            self?.report(outcome, saved: L("Vidéo enregistrée dans Photos"))
            release()
        }
    }

    private func report(_ outcome: Recorder.Outcome, saved: String) {
        switch outcome {
        case .saved: say(saved)
        case .denied: say(L("Autorise l’ajout à Photos dans Réglages pour garder tes images."))
        case .failed: say(L("L’enregistrement a échoué."))
        }
    }

    // MARK: - Taille de l'image et place du mannequin

    /// L'image de travail suit la taille de la vue, plafonnée : au-delà, l'œil ne voit plus la différence.
    private func fit(_ points: CGSize, scale: CGFloat, safe: UIEdgeInsets) {
        var w = Double(points.width * scale), h = Double(points.height * scale)
        let cap = 1920 / max(w, h)
        if cap < 1 { w *= cap; h *= cap }
        let iw = max(2, Int(w.rounded()) / 2 * 2), ih = max(2, Int(h.rounded()) / 2 * 2)
        let k = Double(iw) / Double(points.width)
        insetLeft = Double(safe.left) * k
        insetBottom = Double(safe.bottom) * k
        guard iw != W || ih != H || points != stagePoints else { return }
        if recording && (iw != W || ih != H) { stopRecording() }
        W = iw; H = ih; stagePoints = points
        renderer?.resize(width: W, height: H)
        placeDemo()
    }

    /// Pour l'autotest : fixe la taille de l'image sans vue à l'écran.
    func offscreen(width: Int, height: Int, points: CGSize) {
        W = width; H = height; stagePoints = points
        renderer?.resize(width: W, height: H)
        placeDemo()
    }

    private func placeDemo() {
        frozenDrawn = false
        demo.cx = 0.5; demo.cy = 0.52; demo.u = 0; demo.flip = false
        guard mode == .home, stagePoints.width > 0, W > 0 else { return }
        let width = Double(stagePoints.width), k = Double(W) / width
        let layout = HomeLayout.make(stagePoints, half: half)
        if layout.wide {
            demo.flip = true
            let right = Double(layout.sheetWidth), free = width - right * 0.82
            demo.cx = (right * 0.82 + free / 2) / width
            demo.u = min(Double(H), free * k * 1.45)
        } else if half {
            // Posé à demi ouvert, la vue n'occupe que la moitié du haut : le mannequin la remplit.
            demo.cy = 0.42
            demo.u = min(Double(H) * 1.5, Double(W) * 1.4)
        } else {
            let ph = Double(layout.peek)
            demo.cy = (ph * 0.6) / Double(stagePoints.height)
            demo.u = min(ph * 1.25 * k, Double(W) * 1.4)
        }
    }

    // MARK: - Une image

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let renderer = renderer else { return }
        let now = CACurrentMediaTime()
        var dt = clamp(now - last, 0.001, 0.1)
        last = now
        let points = view.bounds.size
        guard points.width > 1, points.height > 1 else { return }
        fit(points, scale: view.contentScaleFactor, safe: view.safeAreaInsets)

        if let target = freezeAt, mode != .live, !frozen {
            // Captures automatiques : on déroule la démonstration d'un trait, sans attendre l'horloge.
            var guardCount = 0
            while demo.t < target, guardCount < 6000 { advance(1.0 / 30, now, draws: false); guardCount += 1 }
            frozen = true
        }
        if frozen { dt = 0.001 }
        // Une image figée n'est calculée qu'une fois : la recalculer ferait s'accumuler les étincelles.
        if !(frozen && frozenDrawn) { advance(dt, now, draws: true) }
        frozenDrawn = frozen

        var capture: ((MTLTexture) -> Void)?
        let filming = recording, snap = wantPhoto
        if filming || snap {
            wantPhoto = false
            capture = { [weak self] texture in
                guard let self = self else { return }
                if filming { self.recorder.add(texture) }
                if snap, let shot = self.renderer?.read(texture) {
                    self.recorder.photo(bytes: shot.bytes, width: shot.width, height: shot.height) { outcome in
                        self.report(outcome, saved: L("Photo enregistrée dans Photos"))
                    }
                }
            }
        }
        renderer.commit(drawable: view.currentDrawable, capture: capture)

        if recording {
            let s = Int(now - recStart)
            if s != recSeconds { recSeconds = s }
            if s >= 30 { stopRecording() }
        }
    }

    /// Fait avancer le monde de `dt` secondes et prépare l'image. `draws` : faux pendant une avance rapide, où
    /// seul l'état compte.
    func advance(_ dt: Double, _ now: Double, draws: Bool) {
        guard let renderer = renderer, W > 0, H > 0 else { return }
        sinceStart += dt
        let Wd = Double(W), Hd = Double(H)
        var view = Framing(W: Wd, H: Hd, sw: Wd, sh: Hd, mirror: false)
        var frame = FrameInput(W: Wd, H: Hd, fresh: false, dtDet: 0.033, hands: [], pose: nil, mask: nil)
        var source: MTLTexture?
        var mask: MaskImage?

        if mode == .live {
            if let cam = camera.latest() {
                let sw = Double(CVPixelBufferGetWidth(cam.buffer)), sh = Double(CVPixelBufferGetHeight(cam.buffer))
                view = Framing(W: Wd, H: Hd, sw: sw, sh: sh, mirror: camera.position == .front)
                source = renderer.texture(from: cam.buffer)
                let det = tracker.latest()
                if det.count != lastCount {
                    frame.fresh = true
                    frame.dtDet = clamp(det.time - lastDetTime, 0.008, 0.2)
                    lastCount = det.count; lastDetTime = det.time
                    if !det.hands.isEmpty { lastHands = now }
                    if let m = det.mask {
                        m.bytes.withUnsafeBytes { renderer.setMask(bytes: $0.baseAddress, width: m.w, height: m.h, bytesPerRow: m.w) }
                    } else {
                        renderer.setMask(bytes: nil, width: 0, height: 0, bytesPerRow: 0)
                    }
                }
                frame.hands = det.hands.map { hand in HandInput(pts: hand.map { view.map($0.x, $0.y) }, world: nil, sign: nil) }
                frame.pose = det.pose.map { pts in
                    PoseInput(pts: pts.map { p in
                        let at = view.map(p.x, p.y)
                        return PosePoint(x: at.x, y: at.y, v: p.v)
                    })
                }
                mask = det.mask
                frame.mask = mask.map { MaskInput(w: $0.w, h: $0.h) }
            } else {
                renderer.setMask(bytes: nil, width: 0, height: 0, bytesPerRow: 0)
            }
        } else {
            frame = demo.step(dt, Wd, Hd)
            mask = drawDemoMask()
            if draws { source = drawDemoPicture() } else { source = pictureTextures[pictureIndex] }
            lastCount = -1
        }

        engine.update(frame, dt)
        if mode != .home {
            sound.sync(engine)
            for ev in engine.events { sound.event(ev) }
        }
        var opt = Effects.Options()
        opt.skeleton = skeleton && mode != .home
        opt.hud = mode != .home
        opt.calm = mode == .home || UIAccessibility.isReduceMotionEnabled
        opt.insetLeft = insetLeft
        opt.insetBottom = insetBottom
        fx.render(renderer, source: source, st: engine, pose: frame.pose, mask: mask, view: view, dt: dt, opt: opt)

        // Les écrans ne sont prévenus que lorsque quelque chose change.
        let text: String
        switch mode {
        case .home: text = ""
        case .demo: text = L(demo.caption)
        case .live:
            text = opening ? L("Ouverture de la caméra…") : cameraPaused ? L("La caméra est en pause.")
                : (now - lastHands > 3.5 ? L("Montre tes mains à la caméra") : "")
        }
        if text != hint { hint = text }
        let on = mode == .live ? engine.label : demo.tech
        if on != activeTech { activeTech = on }
    }

    // MARK: - Le mannequin de la démonstration

    private func drawDemoPicture() -> MTLTexture? {
        guard let renderer = renderer else { return nil }
        let k = min(1, 1280 / Double(max(W, H)))
        let pw = max(2, Int((Double(W) * k).rounded())), ph = max(2, Int((Double(H) * k).rounded()))
        if picture == nil || picture!.width != pw || picture!.height != ph {
            picture = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            pictureScale = Double(pw) / Double(W)
        }
        guard let g = picture, let bytes = g.data else { return nil }
        g.saveGState()
        // Le dessin se fait en pixels de la scène, y vers le bas.
        g.translateBy(x: 0, y: CGFloat(ph))
        g.scaleBy(x: CGFloat(pictureScale), y: -CGFloat(Double(ph) / Double(H)))
        demo.draw(in: g, W: Double(W), H: Double(H))
        g.restoreGState()
        // Trois textures à tour de rôle : la carte graphique peut encore lire la précédente.
        pictureIndex = (pictureIndex + 1) % pictureTextures.count
        pictureTextures[pictureIndex] = renderer.texture(bgra: bytes, width: pw, height: ph, bytesPerRow: g.bytesPerRow,
                                                         reuse: pictureTextures[pictureIndex])
        return pictureTextures[pictureIndex]
    }

    private func drawDemoMask() -> MaskImage? {
        guard let renderer = renderer else { return nil }
        let size = Demo.maskSize(Double(W), Double(H))
        if maskContext == nil || maskContext!.width != size.w || maskContext!.height != size.h {
            maskContext = CGContext(data: nil, width: size.w, height: size.h, bitsPerComponent: 8, bytesPerRow: size.w,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            demoMask = MaskImage(w: size.w, h: size.h, bytes: [UInt8](repeating: 0, count: size.w * size.h))
        }
        guard let g = maskContext, let bytes = g.data, let out = demoMask else { return nil }
        g.saveGState()
        g.setFillColor(gray: 0, alpha: 1)
        g.fill(CGRect(x: 0, y: 0, width: size.w, height: size.h))
        g.translateBy(x: 0, y: CGFloat(size.h))
        g.scaleBy(x: 1, y: -1)
        demo.drawMask(in: g, W: Double(W), H: Double(H))
        g.restoreGState()
        let row = g.bytesPerRow
        out.bytes.withUnsafeMutableBytes { dst in
            for y in 0..<size.h { memcpy(dst.baseAddress! + y * size.w, bytes + y * row, size.w) }
        }
        out.bytes.withUnsafeBytes { renderer.setMask(bytes: $0.baseAddress, width: size.w, height: size.h, bytesPerRow: size.w) }
        return out
    }
}

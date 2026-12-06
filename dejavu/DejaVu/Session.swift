import AVFoundation
import Observation
import SwiftUI
import UIKit

// MARK: - L'état de l'app

/// Tout ce que les vues partagent : la caméra, le différé, la boutique, la posture du téléphone, les réglages.
@Observable @MainActor
final class Session {
    enum CameraState {
        case asking, running, denied
    }

    /// Les différés offerts, puis ceux de Déjà Vu Pro.
    static let freeDelays: [Double] = [2, 3, 5, 8]
    static let proDelays: [Double] = [12, 20, 30, 60]
    static let rates: [Double] = [1, 0.5, 0.25]

    @ObservationIgnored let camera: CameraEngine
    @ObservationIgnored private let store: FrameStore
    let replay: Replay
    let shop = Store()

    private(set) var cameraState: CameraState = .asking
    private(set) var lens: CameraEngine.Lens = .front
    /// Change à chaque fois que la caméra vient d'être réglée (l'aperçu en direct recale sa rotation).
    private(set) var cameraToken = 0
    /// L'image est retournée comme dans un miroir (réglé d'office selon l'objectif, modifiable).
    private(set) var mirrored = true
    private(set) var fill = true
    private(set) var showGrid = false

    /// L'appareil a une charnière (iPhone Duo).
    private(set) var hasHinge = false
    private(set) var posture: Posture = .single
    var outerEnabled = true
    var outerAvailable = false

    var showPaywall = false
    var showSettings = false
    private(set) var toast: String?
    private(set) var isSaving = false

    @ObservationIgnored private var hingeAngle: Double?
    /// La molette : l'angle et la position au moment où l'image s'est arrêtée.
    @ObservationIgnored private var jogAngle: Double?
    @ObservationIgnored private var jogScrub = 0.0
    @ObservationIgnored private var jogEngaged = false

    init() {
        let store = FrameStore()
        self.store = store
        camera = CameraEngine(store: store)
        replay = Replay(store: store)
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "dv.delay") != nil { replay.setDelay(defaults.double(forKey: "dv.delay")) }
        if defaults.object(forKey: "dv.rate") != nil, Session.rates.contains(defaults.double(forKey: "dv.rate")) {
            replay.setRate(defaults.double(forKey: "dv.rate"))
        }
        if defaults.object(forKey: "dv.fill") != nil { fill = defaults.bool(forKey: "dv.fill") }
        if defaults.object(forKey: "dv.grid") != nil { showGrid = defaults.bool(forKey: "dv.grid") }
    }

    // MARK: Caméra

    func start() {
        guard cameraState != .running else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        #if DEBUG
        if DemoFeed.isOn {
            startDemo()
            return
        }
        #endif
        camera.start(lens: lens) { [weak self] ok in
            guard let self else { return }
            self.cameraState = ok ? .running : .denied
            self.cameraToken += 1
            guard ok else { return }
            self.replay.start()
            // La posture a pu changer pendant la demande d'autorisation.
            if self.camera.lens != self.lens { self.select(self.lens) }
        }
    }

    #if DEBUG
    /// Simulateur : des images dessinées à la place de la caméra, puis l'écran demandé par `-shot`.
    private func startDemo() {
        cameraState = .running
        cameraToken += 1
        // Pas d'effet miroir : le chrono dessiné doit rester lisible.
        mirrored = false
        DemoFeed.shared.start(store: store)
        replay.start()
        let route = DemoFeed.route
        Task {
            try? await Task.sleep(nanoseconds: UInt64((replay.delay + 2) * 1_000_000_000))
            switch route {
            case "loop":
                replay.startLoop()
            case "frozen":
                if replay.freeze() { replay.setScrub(0.4) }
            case "grid":
                showGrid = true
            case "paywall":
                showPaywall = true
            case "settings":
                showSettings = true
            default:
                break
            }
        }
    }
    #endif

    /// L'app passe au premier plan ou le quitte.
    func setActive(_ active: Bool) {
        camera.isPaused = !active
        UIApplication.shared.isIdleTimerDisabled = active
        if active {
            switch cameraState {
            case .running:
                // Ce qui a été filmé avant la pause n'a plus de sens : le différé repart de zéro.
                replay.reset()
                replay.start()
            case .denied:
                start()
            case .asking:
                break
            }
        } else {
            replay.stop()
        }
    }

    /// Passe à l'objectif suivant : avant, arrière, puis ultra grand-angle avec Déjà Vu Pro.
    func cycleLens() {
        let order: [CameraEngine.Lens] = shop.isPro ? [.front, .back, .ultraWide] : [.front, .back]
        let index = order.firstIndex(of: lens) ?? 0
        select(order[(index + 1) % order.count])
        Haptic.tap()
    }

    private func select(_ next: CameraEngine.Lens) {
        lens = next
        mirrored = next == .front
        guard cameraState == .running else { return }
        #if DEBUG
        if DemoFeed.isOn {
            mirrored = false
            return
        }
        #endif
        camera.switchTo(next) { [weak self] _ in
            guard let self else { return }
            // Les images de l'ancien objectif n'ont plus leur place dans le différé.
            if self.replay.mode == .delayed { self.replay.reset() }
            self.cameraToken += 1
        }
    }

    // MARK: Charnière et posture

    func hingeChanged(_ angle: Double?, size: CGSize) {
        hingeAngle = angle
        if hasHinge != (angle != nil) { hasHinge = angle != nil }
        updatePosture(size: size)
        jog(angle)
    }

    func sizeChanged(_ size: CGSize) {
        updatePosture(size: size)
    }

    private func updatePosture(size: CGSize) {
        let next = Posture.from(angle: hingeAngle, size: size)
        guard next != posture else { return }
        // Image arrêtée : la charnière sert de molette, on ne change pas de mise en page sous les doigts.
        if replay.mode == .frozen && next != .single { return }
        posture = next
        // Ouvert : les caméras arrière et l'écran extérieur regardent la personne filmée.
        // Fermé ou à moitié plié : on se regarde soi-même, avec la caméra avant.
        let wanted: CameraEngine.Lens = next == .open ? .back : .front
        if next == .open && lens == .ultraWide { return }
        if lens != wanted { select(wanted) }
    }

    /// Image arrêtée : plier ou déplier le téléphone fait reculer ou avancer dans le temps (un quart de tour = tout le clip).
    private func jog(_ angle: Double?) {
        guard replay.mode == .frozen, let angle else { return }
        guard let base = jogAngle else {
            anchorJog()
            return
        }
        let delta = angle - base
        if !jogEngaged && abs(delta) < 4 { return }
        jogEngaged = true
        replay.setScrub(jogScrub + delta / 90)
    }

    private func anchorJog() {
        jogAngle = hingeAngle
        jogScrub = replay.scrub
        jogEngaged = false
    }

    // MARK: Différé, ralenti, pause

    func chooseDelay(_ seconds: Double) {
        Haptic.tap()
        if Session.proDelays.contains(seconds) && !shop.isPro {
            showPaywall = true
            return
        }
        replay.setDelay(seconds)
        replay.resume()
        UserDefaults.standard.set(seconds, forKey: "dv.delay")
    }

    func toggleLoop() {
        if replay.mode == .loop {
            replay.resume()
            Haptic.tap()
        } else {
            requirePro {
                if !replay.startLoop() { showToast(T("Encore un instant : rien à rejouer pour le moment.", "One moment: nothing to replay yet.")) }
            }
        }
    }

    func chooseRate(_ rate: Double) {
        replay.setRate(rate)
        UserDefaults.standard.set(rate, forKey: "dv.rate")
        Haptic.tap()
    }

    func toggleFreeze() {
        if replay.mode == .frozen {
            replay.resume()
            Haptic.tap()
        } else {
            requirePro {
                if replay.freeze() {
                    anchorJog()
                } else {
                    showToast(T("Encore un instant : rien à arrêter pour le moment.", "One moment: nothing to pause yet."))
                }
            }
        }
    }

    /// Le curseur déplace l'image arrêtée ; la molette repart de cette position.
    func scrubTo(_ value: Double) {
        replay.setScrub(value)
        anchorJog()
    }

    func saveClip() {
        requirePro {
            guard !isSaving else { return }
            let frames = replay.exportFrames()
            isSaving = true
            Task {
                do {
                    try await ClipExporter.save(frames)
                    showToast(T("Clip enregistré dans Photos", "Clip saved to Photos"))
                    Haptic.success()
                } catch ClipExporter.ExportError.denied {
                    showToast(T("Autorise l'ajout à Photos dans Réglages pour garder tes clips.", "Allow adding to Photos in Settings to keep your clips."))
                } catch ClipExporter.ExportError.notEnoughFrames {
                    showToast(T("Encore un instant : rien à garder pour le moment.", "One moment: nothing to keep yet."))
                } catch {
                    showToast(T("Le clip n'a pas pu être enregistré.", "The clip could not be saved."))
                }
                isSaving = false
            }
        }
    }

    /// Lance l'action avec Déjà Vu Pro, sinon propose l'achat.
    func requirePro(_ action: () -> Void) {
        Haptic.tap()
        if shop.isPro {
            action()
        } else {
            showPaywall = true
        }
    }

    // MARK: Réglages

    func toggleMirror() {
        mirrored.toggle()
        Haptic.tap()
    }

    func setFill(_ on: Bool) {
        fill = on
        UserDefaults.standard.set(on, forKey: "dv.fill")
    }

    func setGrid(_ on: Bool) {
        showGrid = on
        UserDefaults.standard.set(on, forKey: "dv.grid")
    }

    // MARK: Messages

    private func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast == text { toast = nil }
        }
    }
}

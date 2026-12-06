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

    /// Les différés offerts, puis ceux de Rewind Mirror Pro.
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

    /// La présentation : les planches animées, puis le guide posé sur l'interface, puis plus rien.
    enum Intro: Equatable {
        case scenes, guide(Int), done
    }
    /// Ce que le guide montre, dans l'ordre.
    static let guideSteps: [CoachSpot] = [.mirror, .ruler, .keys, .settings]
    private(set) var intro: Intro = .done
    private(set) var introPage = 0
    private(set) var toast: String?
    private(set) var isSaving = false

    /// La molette temporelle (iPhone Duo) : plier le téléphone remonte le temps, le déplier ramène au miroir.
    private(set) var wheelOn = true
    /// La molette tient l'image en ce moment.
    private(set) var wheelActive = false
    /// La personne a déjà remonté le temps avec la charnière : plus besoin de lui souffler le geste.
    private(set) var wheelDiscovered = UserDefaults.standard.bool(forKey: "dv.wheelUsed")

    @ObservationIgnored private var hingeAngle: Double?
    @ObservationIgnored private var lastSize: CGSize = .zero
    /// Les dernières mesures de la charnière (une seconde et demie) : la molette ne prend l'image que sur un pli franc,
    /// pas quand le téléphone se détend lentement dans les mains.
    @ObservationIgnored private var hingeTrail: [(time: CFTimeInterval, angle: Double)] = []
    /// L'angle où le recul vaut zéro, la course qui parcourt tout l'historique, et la position de départ dans le clip.
    @ObservationIgnored private var wheelBase = 0.0
    @ObservationIgnored private var wheelTravel = 60.0
    @ObservationIgnored private var wheelStartScrub = 0.0
    @ObservationIgnored private var wheelStep = 0
    @ObservationIgnored private var wheelMaxBend = 0.0
    @ObservationIgnored private var wheelStopTask: Task<Void, Never>?
    /// La molette tenue sans bouger : au bout de quelques secondes, le miroir reprend tout seul.
    @ObservationIgnored private var wheelHeldAngle = 0.0
    @ObservationIgnored private var wheelIdleTask: Task<Void, Never>?
    /// Le changement d'objectif attend que la posture soit posée.
    @ObservationIgnored private var lensTask: Task<Void, Never>?
    @ObservationIgnored private var wasAway = false
    /// Pause au bouton : l'angle et la position au moment où l'image s'est arrêtée.
    @ObservationIgnored private var jogAngle: Double?
    @ObservationIgnored private var jogScrub = 0.0
    @ObservationIgnored private var jogEngaged = false

    /// La molette est à l'écran : l'image est arrêtée par la charnière.
    var wheelShowing: Bool { wheelActive && replay.mode == .frozen }
    /// Souffler le geste : un Duo entrouvert ou ouvert, le miroir qui tourne, et personne n'a encore essayé.
    var showWheelHint: Bool {
        hasHinge && wheelOn && !wheelDiscovered && posture != .single && replay.mode == .delayed && replay.warmup == 0
    }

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
        if defaults.object(forKey: "dv.wheel") != nil { wheelOn = defaults.bool(forKey: "dv.wheel") }
        intro = defaults.bool(forKey: "dv.onboarded") ? .done : .scenes
        #if DEBUG
        // Simulateur : `-shot intro3` montre la troisième planche, `-shot guide2` la deuxième étape du guide.
        if DemoFeed.isOn {
            let route = DemoFeed.route
            if route.hasPrefix("intro"), let number = Int(route.dropFirst(5)) {
                intro = .scenes
                introPage = max(0, number - 1)
            } else if route.hasPrefix("guide"), let number = Int(route.dropFirst(5)) {
                intro = .guide(min(Session.guideSteps.count, max(1, number)) - 1)
            } else {
                intro = .done
            }
        }
        #endif
    }

    // MARK: Présentation

    /// Planche suivante ; après la dernière, la caméra démarre et le guide prend le relais.
    func introNext(count: Int) {
        Haptic.tap()
        if introPage + 1 < count {
            introPage += 1
        } else {
            introPage = 0
            intro = .guide(0)
            start()
        }
    }

    /// « Passer » : droit au miroir, sans le guide.
    func skipIntro() {
        Haptic.tap()
        endIntro()
        start()
    }

    func advanceGuide() {
        guard case .guide(let step) = intro else { return }
        Haptic.tap()
        if step + 1 < Session.guideSteps.count {
            intro = .guide(step + 1)
        } else {
            endIntro()
        }
    }

    func endIntro() {
        intro = .done
        introPage = 0
        UserDefaults.standard.set(true, forKey: "dv.onboarded")
    }

    /// Depuis les réglages : tout revoir depuis le début.
    func replayIntro() {
        showSettings = false
        introPage = 0
        intro = .scenes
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
            case "wheel":
                // La molette telle qu'elle s'affiche, sans charnière à plier.
                if replay.freeze() {
                    wheelActive = true
                    replay.setScrub(replay.scrub - 1.4 / max(replay.clipSeconds, 0.1))
                }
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

    /// L'app passe au premier plan, est recouverte un instant, ou part à l'arrière-plan.
    func phaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            camera.isPaused = false
            UIApplication.shared.isIdleTimerDisabled = true
            switch cameraState {
            case .running:
                // Ce qui a été filmé avant le départ n'a plus de sens : le différé repart de zéro.
                // Un simple voile (centre de contrôle, bannière, téléphone qu'on déplie) ne remet rien à zéro.
                if wasAway { replay.reset() }
                camera.ensureRunning()
                replay.start()
            case .denied:
                start()
            case .asking:
                break
            }
            wasAway = false
        case .background:
            wasAway = true
            camera.isPaused = true
            UIApplication.shared.isIdleTimerDisabled = false
            replay.stop()
        default:
            break
        }
    }

    /// Passe à l'objectif suivant : avant, arrière, puis ultra grand-angle avec Rewind Mirror Pro.
    func cycleLens() {
        let order: [CameraEngine.Lens] = shop.isPro ? [.front, .back, .ultraWide] : [.front, .back]
        let index = order.firstIndex(of: lens) ?? 0
        select(order[(index + 1) % order.count])
        Haptic.tap()
    }

    private func select(_ next: CameraEngine.Lens) {
        lensTask?.cancel()
        lensTask = nil
        let changed = next != lens || camera.lens != next
        lens = next
        mirrored = next == .front
        guard cameraState == .running, changed else { return }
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
        lastSize = size
        if hasHinge != (angle != nil) { hasHinge = angle != nil }
        // La molette d'abord : si elle prend l'image, la mise en page ne bouge pas sous les doigts.
        turnWheel(angle)
        updatePosture(size: size)
        jog(angle)
    }

    func sizeChanged(_ size: CGSize) {
        lastSize = size
        updatePosture(size: size)
    }

    private func updatePosture(size: CGSize) {
        let next = Posture.from(angle: hingeAngle, size: size, current: posture)
        guard next != posture else { return }
        // Image arrêtée : la charnière sert de molette, on ne change pas de mise en page sous les doigts.
        if replay.mode == .frozen && next != .single { return }
        posture = next
        // Changer d'objectif coûte cher et remet le différé à zéro : on attend que le téléphone soit posé dans sa posture.
        lensTask?.cancel()
        lensTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.lensTask = nil
            self.matchLensToPosture()
        }
    }

    /// Ouvert : les caméras arrière et l'écran extérieur regardent la personne filmée.
    /// Fermé ou à moitié plié : on se regarde soi-même, avec la caméra avant.
    private func matchLensToPosture() {
        let wanted: CameraEngine.Lens = posture == .open ? .back : .front
        if posture == .open && lens == .ultraWide { return }
        if lens != wanted { select(wanted) }
    }

    // MARK: La molette temporelle

    /// Le miroir tourne et quelqu'un plie le téléphone : l'image s'arrête et remonte le temps, d'autant plus loin
    /// qu'on plie. En dépliant, on revient vers le présent ; revenu à l'angle de départ, le miroir reprend tout seul.
    private func turnWheel(_ angle: Double?) {
        guard wheelOn, cameraState == .running, let angle else {
            releaseWheel(at: angle, resume: true)
            return
        }
        let now = CACurrentMediaTime()
        if wheelActive {
            // Un bouton a repris la main (reprendre, ralenti, autre différé).
            guard replay.mode == .frozen else {
                releaseWheel(at: angle, resume: false)
                return
            }
            // Refermé, ou revenu à peu près à l'angle de départ : le miroir reprend. Personne ne retombe au degré près,
            // et la marge grandit avec le chemin parcouru.
            let tolerance = min(6, max(2.5, wheelMaxBend * 0.15))
            if angle < 30 || angle >= wheelBase - tolerance {
                releaseWheel(at: angle, resume: true)
                Haptic.tap()
                return
            }
            let bend = max(0, wheelBase - angle)
            // Bien au-delà de la course : ce n'est plus la molette, c'est quelqu'un qui change la posture du téléphone.
            if bend > wheelTravel + 20 {
                releaseWheel(at: angle, resume: true)
                return
            }
            wheelMaxBend = max(wheelMaxBend, bend)
            applyWheel(bend: bend)
            // En butée sans en sortir : même conclusion, un peu plus tard.
            if bend < wheelTravel {
                wheelStopTask?.cancel()
                wheelStopTask = nil
            } else if wheelStopTask == nil {
                wheelStopTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    guard !Task.isCancelled, let self, self.wheelShowing else { return }
                    self.releaseWheel(at: self.hingeAngle, resume: true)
                    self.updatePosture(size: self.lastSize)
                }
            }
            if abs(angle - wheelHeldAngle) > 1.5 { holdWheel(at: angle) }
            return
        }
        // Au repos. La référence est l'angle le plus ouvert de la dernière seconde et demie : un pli franc prend l'image,
        // un téléphone qui se referme lentement dans les mains ne prend rien.
        let cut = now - 1.5
        while hingeTrail.count > 1, hingeTrail[1].time <= cut { hingeTrail.removeFirst() }
        let rest = hingeTrail.map(\.angle).max()
        hingeTrail.append((time: now, angle: angle))
        guard replay.mode == .delayed, replay.warmup == 0, angle >= 40, let rest, rest - angle >= 9 else { return }
        guard replay.freeze() else { return }
        wheelActive = true
        wheelBase = rest - 4
        // Toute l'histoire tient avant que le téléphone ne soit refermé.
        wheelTravel = min(60, max(20, wheelBase - 40))
        wheelStartScrub = replay.scrub
        wheelStep = Int.max
        wheelMaxBend = max(0, wheelBase - angle)
        if !wheelDiscovered {
            wheelDiscovered = true
            UserDefaults.standard.set(true, forKey: "dv.wheelUsed")
        }
        holdWheel(at: angle)
        applyWheel(bend: max(0, wheelBase - angle))
    }

    /// La molette vient de bouger : si elle reste là huit secondes, le miroir reprend (l'image ne reste jamais coincée).
    private func holdWheel(at angle: Double) {
        wheelHeldAngle = angle
        wheelIdleTask?.cancel()
        wheelIdleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled, let self, self.wheelShowing else { return }
            self.releaseWheel(at: self.hingeAngle, resume: true)
            Haptic.tap()
        }
    }

    private func applyWheel(bend: Double) {
        guard replay.clipSeconds > 0 else { return }
        let back = min(1, bend / wheelTravel) * Replay.history
        let target = min(1, max(0, wheelStartScrub - back / replay.clipSeconds))
        replay.glideScrub(to: target)
        // Un cran sous le doigt toutes les demi-secondes parcourues.
        let step = Int(((1 - target) * replay.clipSeconds * 2).rounded())
        if step != wheelStep {
            if wheelStep != Int.max { Haptic.tick() }
            wheelStep = step
        }
    }

    private func releaseWheel(at angle: Double?, resume: Bool) {
        wheelStopTask?.cancel()
        wheelStopTask = nil
        wheelIdleTask?.cancel()
        wheelIdleTask = nil
        if resume && wheelShowing { replay.resume() }
        wheelActive = false
        // On repart de l'angle où l'on est : il faudra un nouveau pli franc pour reprendre l'image.
        hingeTrail = angle.map { [(time: CACurrentMediaTime(), angle: $0)] } ?? []
    }

    func setWheel(_ on: Bool) {
        wheelOn = on
        UserDefaults.standard.set(on, forKey: "dv.wheel")
        if !on { releaseWheel(at: hingeAngle, resume: true) }
    }

    /// Pause au bouton : plier ou déplier le téléphone fait reculer ou avancer dans le temps (un quart de tour = tout le clip).
    private func jog(_ angle: Double?) {
        guard replay.mode == .frozen, !wheelActive, let angle else { return }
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
        releaseWheel(at: hingeAngle, resume: false)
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
                releaseWheel(at: hingeAngle, resume: false)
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
            releaseWheel(at: hingeAngle, resume: false)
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

    /// Lance l'action avec Rewind Mirror Pro, sinon propose l'achat.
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

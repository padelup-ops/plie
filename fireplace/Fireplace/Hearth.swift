import SwiftUI
import WebKit
import AVFoundation
import UIKit

// MARK: - Le foyer
//
// Tout ce qui vit autour du dessin : les réglages, la veille, les sons, les vibrations, la charnière.

@Observable
final class Hearth {
    // Les réglages, gardés d'un lancement à l'autre.
    private(set) var soundOn: Bool
    private(set) var catOn: Bool

    /// L'heure à laquelle le feu s'éteindra, si une veille est réglée.
    private(set) var timerEnd: Date?
    /// Il ne reste que des braises : l'écran a le droit de s'éteindre.
    private(set) var asleep = false

    private(set) var showControls = false
    private(set) var showHint = false
    /// Le feu est dessiné : on peut lever le noir du lancement.
    private(set) var lit = false

    /// L'angle de la pliure, en degrés, quand l'appareil sait le dire.
    @ObservationIgnored var hinge: Double? {
        didSet { if oldValue != hinge { pushFold() } }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let bridge = Bridge()
    @ObservationIgnored private let sounds = Sounds()
    @ObservationIgnored private weak var web: WKWebView?
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var active = true
    @ObservationIgnored private var timerMinutes = 0
    @ObservationIgnored private var timerClock: Timer?
    @ObservationIgnored private var purrClock: Timer?
    @ObservationIgnored private var controlsTurn = 0
    @ObservationIgnored private var powerWatch: NSObjectProtocol?

    /// `-shot <écran>` : l'app se fige sur un écran, pour les captures. Vide en temps normal.
    @ObservationIgnored let shot: String = UserDefaults.standard.string(forKey: "shot") ?? ""

    init() {
        let saved = UserDefaults.standard
        soundOn = saved.object(forKey: "sound") as? Bool ?? true
        catOn = saved.object(forKey: "cat") as? Bool ?? true
        bridge.hearth = self
        powerWatch = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.pushRate()
        }
    }

    // MARK: Le dessin

    func makeWeb() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(bridge, name: "fire")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = bridge
        view.isOpaque = true
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsLinkPreview = false
        web = view
        load()
        return view
    }

    /// Charge la scène. Rappelé si le système a dû arrêter le moteur de rendu pour reprendre de la mémoire.
    func load() {
        guard let page = Bundle.main.url(forResource: "index", withExtension: "html") else { return }
        ready = false
        web?.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    private func js(_ code: String) {
        guard ready else { return }
        web?.evaluateJavaScript("window.fireplace && window.fireplace." + code, completionHandler: nil)
    }

    /// Un message de la scène : elle est prête, ou un doigt a touché quelque chose.
    func received(_ type: String, on: Bool) {
        switch type {
        case "ready":
            ready = true
            pushFold()
            pushRate()
            js("setCat(\(catOn))")
            js("setLevel(\(asleep ? 0 : 1))")
            js("setPaused(\(!active))")
            staged()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.lit = true }
            firstHint()
        case "poke":
            poked()
        case "pet":
            petting(on)
        case "tap":
            tapped()
        default:
            break
        }
    }

    /// Plié sur une table, la pliure fait elle-même le coin entre le mur et le sol. À plat, c'est une ombre qui le dessine.
    private func pushFold() {
        let folded = hinge.map { $0 > 40 && $0 < 155 } ?? false
        js("setFold(0.5, \(folded ? 0.18 : 0.55))")
    }

    /// En mode économie d'énergie : deux fois moins d'images par seconde.
    private func pushRate() {
        js("setRate(\(ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60))")
    }

    // MARK: L'app passe devant ou derrière

    func setActive(_ now: Bool) {
        active = now
        js("setPaused(\(!now))")
        if now {
            // La veille a pu sonner pendant l'absence.
            if let end = timerEnd, end <= Date() { fallAsleep() }
            updateSound(over: 0.6)
        } else {
            sounds.setFire(0, over: 0.15)
            petting(false)
        }
        updateWake()
    }

    /// Tant que le feu brûle, l'écran reste allumé.
    private func updateWake() {
        UIApplication.shared.isIdleTimerDisabled = active && !asleep
    }

    private func updateSound(over seconds: TimeInterval) {
        let volume: Float = !soundOn || !active ? 0 : (asleep ? 0.10 : 0.85)
        sounds.setFire(volume, over: seconds)
    }

    // MARK: Les doigts

    private func poked() {
        if asleep { wake() }
        Haptics.poke()
        if soundOn { sounds.crackle() }
        hideHint()
    }

    private func petting(_ on: Bool) {
        purrClock?.invalidate()
        purrClock = nil
        sounds.setPurr(on && soundOn && active ? 0.9 : 0)
        guard on, active else { return }
        hideHint()
        // Le ronronnement se sent aussi sous le doigt.
        Haptics.purr()
        purrClock = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { _ in Haptics.purr() }
    }

    private func tapped() {
        if asleep {
            wake()
            return
        }
        if shot.isEmpty { setControls(!showControls) }
    }

    private func setControls(_ shown: Bool) {
        showControls = shown
        if shown { hideHint() }
        controlsTurn += 1
        guard shown else { return }
        let turn = controlsTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.controlsTurn == turn, self.shot.isEmpty else { return }
            self.showControls = false
        }
    }

    // MARK: Les réglages

    func toggleSound() {
        soundOn.toggle()
        defaults.set(soundOn, forKey: "sound")
        updateSound(over: 0.4)
        setControls(true)
    }

    func toggleCat() {
        catOn.toggle()
        defaults.set(catOn, forKey: "cat")
        js("setCat(\(catOn))")
        if !catOn { petting(false) }
        setControls(true)
    }

    /// La veille : rien, puis 15, 30, 60 ou 120 minutes.
    func cycleTimer() {
        let steps = [0, 15, 30, 60, 120]
        let index = steps.firstIndex(of: timerMinutes) ?? 0
        timerMinutes = steps[(index + 1) % steps.count]
        timerClock?.invalidate()
        timerClock = nil
        if timerMinutes > 0 {
            timerEnd = Date().addingTimeInterval(Double(timerMinutes) * 60)
            timerClock = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                guard let self, let end = self.timerEnd, end <= Date() else { return }
                self.fallAsleep()
            }
        } else {
            timerEnd = nil
        }
        setControls(true)
    }

    var timerLabel: String {
        guard let end = timerEnd else { return T("Veille", "Sleep") }
        let minutes = max(1, Int((end.timeIntervalSinceNow / 60).rounded(.up)))
        return minutes >= 120 ? "2 h" : "\(minutes) min"
    }

    /// Le feu retombe : il ne reste que des braises, et l'écran peut s'éteindre.
    private func fallAsleep() {
        timerClock?.invalidate()
        timerClock = nil
        timerEnd = nil
        timerMinutes = 0
        asleep = true
        showControls = false
        js("setLevel(0)")
        updateSound(over: 12)
        updateWake()
    }

    /// On ranime le feu.
    private func wake() {
        asleep = false
        js("setLevel(1)")
        updateSound(over: 1.5)
        updateWake()
    }

    // MARK: La première fois

    private func firstHint() {
        guard shot.isEmpty else { return }
        let seen = defaults.integer(forKey: "hints")
        guard seen < 2 else { return }
        defaults.set(seen + 1, forKey: "hints")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self, !self.showControls else { return }
            self.showHint = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.showHint = false }
        }
    }

    private func hideHint() {
        if showHint { showHint = false }
    }

    // MARK: Les captures d'écran

    /// Fige l'app sur l'écran demandé par `-shot`.
    private func staged() {
        guard !shot.isEmpty else { return }
        switch shot {
        case "controls":
            js("still(12.0, 1)")
            showControls = true
        case "embers":
            js("still(31.4, 0.04)")
        case "alone":
            js("setCat(false)")
            js("still(47.0, 1)")
        case "hint":
            js("still(12.0, 1)")
            showHint = true
        default:
            js("still(31.4, 1)")
        }
    }
}

// MARK: - Le pont avec la scène

/// Reçoit les messages de la page et relance la scène si le système l'a arrêtée.
final class Bridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var hearth: Hearth?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        hearth?.received(type, on: body["on"] as? Bool ?? false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        hearth?.load()
    }
}

struct FireView: UIViewRepresentable {
    let hearth: Hearth

    func makeUIView(context: Context) -> WKWebView { hearth.makeWeb() }

    func updateUIView(_ view: WKWebView, context: Context) {}
}

// MARK: - Les sons

/// Le feu et le ronronnement tournent en boucle ; les craquements se jouent une fois.
final class Sounds {
    private let fire = Sounds.player("fire", loops: true)
    private let purr = Sounds.player("purr", loops: true)
    private let crackles = ["crackle1", "crackle2", "crackle3"].compactMap { Sounds.player($0, loops: false) }
    private var next = 0
    private var fireTurn = 0
    private var purrTurn = 0

    private static func player(_ name: String, loops: Bool) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.numberOfLoops = loops ? -1 : 0
        player.volume = loops ? 0 : 0.9
        player.prepareToPlay()
        return player
    }

    func setFire(_ volume: Float, over seconds: TimeInterval) {
        guard let fire else { return }
        fireTurn += 1
        if volume > 0 {
            if !fire.isPlaying {
                // Jamais le même début : on entre dans la boucle n'importe où.
                fire.currentTime = Double.random(in: 0..<max(1, fire.duration - 1))
                fire.play()
            }
            fire.setVolume(volume, fadeDuration: seconds)
        } else {
            fire.setVolume(0, fadeDuration: seconds)
            let turn = fireTurn
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.1) { [weak self] in
                guard let self, self.fireTurn == turn else { return }
                fire.pause()
            }
        }
    }

    func setPurr(_ volume: Float) {
        guard let purr else { return }
        purrTurn += 1
        if volume > 0 {
            if !purr.isPlaying { purr.play() }
            purr.setVolume(volume, fadeDuration: 0.35)
        } else if purr.isPlaying {
            purr.setVolume(0, fadeDuration: 0.6)
            let turn = purrTurn
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                guard let self, self.purrTurn == turn else { return }
                purr.pause()
            }
        }
    }

    /// Une gerbe de craquements, jamais deux fois la même de suite.
    func crackle() {
        guard !crackles.isEmpty else { return }
        let player = crackles[next % crackles.count]
        next += 1
        player.currentTime = 0
        player.play()
    }
}

// MARK: - Les vibrations

enum Haptics {
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)

    /// Un coup de tisonnier.
    static func poke() {
        medium.impactOccurred(intensity: 0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { soft.impactOccurred(intensity: 0.6) }
    }

    /// Un battement du ronronnement.
    static func purr() { soft.impactOccurred(intensity: 0.42) }
}

// MARK: - La charnière de l'iPhone Duo

/// La charnière du Duo : son angle en degrés (180 = à plat), ou `nil` sur un appareil qui n'en a pas.
struct HingeReader: ViewModifier {
    let action: (Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                action(context.hinge?.angle.degrees)
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func onHinge(_ action: @escaping (Double?) -> Void) -> some View { modifier(HingeReader(action: action)) }
}

import SwiftUI
import WebKit
import AVFoundation
import CoreMotion
import CoreHaptics
import UIKit

// MARK: - Le foyer
//
// Tout ce qui vit autour du dessin : les réglages, la veille, les sons, les vibrations, la charnière.

@Observable
final class Hearth {
    // Les réglages, gardés d'un lancement à l'autre.
    private(set) var soundOn: Bool
    private(set) var catOn: Bool
    /// Le décor de Noël est mis (il fait partie de Fireplace+).
    private(set) var xmasOn = false
    /// La carte de Fireplace+ est affichée.
    private(set) var showPlus = false
    /// Les claquements de doigts sont écoutés : deux éteignent le feu, un seul le rallume. Éteint tant qu'on ne l'a pas demandé.
    private(set) var snapOn: Bool
    /// Le micro a été refusé : l'écran extérieur le dit, à la place du bouton.
    private(set) var micRefused = false
    /// Le feu est éteint (deux claquements de doigts) : la pièce est dans le noir, un claquement ou un doigt le rallume.
    private(set) var out = false
    /// Quelques mots passagers, sous l'écran : ce que fait un réglage qu'on vient de toucher.
    private(set) var note: String?

    /// L'heure à laquelle le feu s'éteindra, si une veille est réglée.
    private(set) var timerEnd: Date?
    /// Il ne reste que des braises : l'écran a le droit de s'éteindre.
    private(set) var asleep = false

    private(set) var showControls = false
    private(set) var showHint = false
    /// Le feu est dessiné : on peut lever le noir du lancement.
    private(set) var lit = false

    /// Le feu n'est pas à sa place : on est sur l'écran extérieur du Duo fermé (ou sur un autre iPhone),
    /// et un écran calme invite à ouvrir le Duo.
    private(set) var cover = false
    /// Cet appareil n'a pas l'air d'être un iPhone Duo : l'écran le dit, et propose un aperçu.
    private(set) var foreign = false
    /// Sur l'écran extérieur, le petit Duo du dessin est ouvert et son feu a pris : le texte se réchauffe avec lui.
    private(set) var coverLit = false

    /// L'angle de la pliure, en degrés, quand l'appareil sait le dire.
    @ObservationIgnored private var hinge: Double?
    /// Ce que la charnière dit d'elle-même : fermée, ouverte, ou rien.
    @ObservationIgnored private var closed: Bool?
    /// Le plus petit côté de l'écran où l'app est affichée, en points.
    @ObservationIgnored private var shortSide: Double = 0
    /// L'app est sur l'écran intérieur du Duo (le seul écran d'iPhone aussi large).
    @ObservationIgnored private var innerScreen = false
    /// Sur un autre iPhone, on a demandé à voir le feu quand même.
    @ObservationIgnored private var previewing = false
    /// Fireplace+ est acheté (dit par la boutique).
    @ObservationIgnored private var plus = false
    /// La carte de Fireplace+ a été ouverte par le bouton Noël : le décor se montre derrière, le temps de choisir.
    @ObservationIgnored private var tasting = false

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let bridge = Bridge()
    @ObservationIgnored private let sounds = Sounds()
    @ObservationIgnored private let motion = Motion()
    @ObservationIgnored private let ears = Ears()
    /// L'heure du dernier claquement resté seul, sur l'horloge du micro.
    @ObservationIgnored private var lastSnap = -10.0
    /// On n'écoute pas tout de suite après avoir éteint ou rallumé : le geste est fini.
    @ObservationIgnored private var deafUntil: TimeInterval = 0
    /// Le feu est éteint depuis longtemps : l'écran a le droit de s'éteindre aussi.
    @ObservationIgnored private var outLong = false
    @ObservationIgnored private var outTurn = 0
    @ObservationIgnored private var noteTurn = 0
    @ObservationIgnored private weak var web: WKWebView?
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var active = true
    @ObservationIgnored private var timerMinutes = 0
    @ObservationIgnored private var timerClock: Timer?
    @ObservationIgnored private let purr = Purr()
    @ObservationIgnored private var purring = false
    @ObservationIgnored private var controlsTurn = 0
    @ObservationIgnored private var powerWatch: NSObjectProtocol?

    /// `-shot <écran>` : l'app se fige sur un écran, pour les captures. Vide en temps normal.
    @ObservationIgnored let shot: String = UserDefaults.standard.string(forKey: "shot") ?? ""

    init() {
        let saved = UserDefaults.standard
        soundOn = saved.object(forKey: "sound") as? Bool ?? true
        catOn = saved.object(forKey: "cat") as? Bool ?? true
        // Le micro a pu être refusé depuis, dans Réglages : l'option retombe.
        snapOn = saved.bool(forKey: "snap") && Ears.allowed
        bridge.hearth = self
        ears.onSnap = { [weak self] time in self?.snapped(at: time) }
        ears.onSessionChange = { [weak self] in self?.sounds.resume() }
        motion.onTilt = { [weak self] x, y in
            self?.js(String(format: "setTilt(%.3f, %.3f)", x, y))
        }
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
            js("setXmas(\(xmasOn))")
            js("setLevel(\(asleep ? 0 : 1))")
            js("setOut(\(out))")
            pushCover()
            pushPaused()
            updateMotion()
            updateEars()
            updateWake()
            updateXmas()
            staged()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.lit = true }
            firstHint()
        case "poke":
            poked()
        case "pet":
            petting(on)
        case "touch":
            touching(on)
        case "tap":
            tapped()
        case "gift":
            // Un doigt sur les cadeaux : la boîte à musique.
            if plus && xmasOn { playMusic() }
        case "lit":
            coverLit = on
        default:
            break
        }
    }

    // MARK: La charnière

    /// La charnière a bougé (ou l'appareil n'en a pas : tout est `nil`).
    func hingeChanged(angle: Double?, closed: Bool?) {
        if angle != nil, !defaults.bool(forKey: "duo") { defaults.set(true, forKey: "duo") }
        let moved = angle != hinge
        hinge = angle
        self.closed = closed
        if moved { pushFold() }
        updateCover()
    }

    /// L'écran a changé de taille : le Duo vient peut-être de s'ouvrir ou de se fermer.
    func screenChanged(shortSide: Double) {
        self.shortSide = shortSide
        updateCover()
    }

    /// Le feu se regarde Duo ouvert, à moitié plié. Fermé, l'app est sur l'écran extérieur : on y met une invitation
    /// à l'ouvrir, pas le feu coupé en deux. Sur un autre iPhone, la même invitation dit pour quel appareil l'app est faite.
    private func updateCover() {
        // L'écran intérieur du Duo est le seul écran d'iPhone dont le petit côté dépasse 600 points.
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        let inner = phone && shortSide >= 600
        if inner, !defaults.bool(forKey: "duo") { defaults.set(true, forKey: "duo") }
        if inner != innerScreen {
            innerScreen = inner
            updateMotion()
        }
        var now = cover
        var other = false
        if shot == "cover" {
            now = true
        } else if shot == "foreign" {
            now = true
            other = true
        } else if !shot.isEmpty {
            now = false
        } else if let closed {
            now = closed
        } else if let hinge {
            now = hinge < 35
        } else if shortSide > 0 {
            if inner {
                now = false
            } else if defaults.bool(forKey: "duo") {
                // La charnière n'a encore rien dit, mais ce Duo a déjà été vu ouvert : un écran étroit, c'est l'extérieur.
                now = true
            } else {
                other = true
                now = !previewing
            }
        }
        if other != foreign { foreign = other }
        guard now != cover else { return }
        cover = now
        if now {
            showControls = false
            hideHint()
            petting(false)
        }
        if showPlus { setPlus(false) }
        if now { sounds.stopMusic() }
        pushCover()
        updateMotion()
        updateEars()
        updateSound(over: 0.8)
        updateWake()
    }

    /// Duo fermé, le dessin change : un petit Duo s'ouvre tout seul sur une table, et le feu prend dedans.
    /// Pour les captures, et pour qui a demandé moins d'animations, il reste ouvert.
    private func pushCover() {
        js("setCover(\(cover), \(!shot.isEmpty || UIAccessibility.isReduceMotionEnabled))")
    }

    /// Sur un autre iPhone : voir le feu quand même, coupé au milieu de l'écran.
    func preview() {
        previewing = true
        updateCover()
    }

    /// Le dessin s'arrête quand personne ne le voit : l'app est derrière.
    private func pushPaused() {
        js("setPaused(\(!active))")
    }

    /// Le gyroscope tourne tant qu'on regarde : devant le feu, et devant le petit Duo de l'écran extérieur.
    private func updateMotion() {
        // Sur l'écran intérieur, ses axes ne sont pas ceux de l'image (voir Motion).
        motion.inner = !cover && (innerScreen || hinge != nil)
        if active && shot.isEmpty { motion.start() } else { motion.stop() }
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
        pushPaused()
        updateMotion()
        updateEars()
        if now {
            // La veille a pu sonner pendant l'absence.
            if let end = timerEnd, end <= Date() { fallAsleep() }
            updateSound(over: 0.6)
        } else {
            sounds.setFire(0, over: 0.15)
            sounds.stopMusic()
            petting(false)
        }
        updateWake()
    }

    /// Tant que le feu brûle, l'écran reste allumé.
    private func updateWake() {
        UIApplication.shared.isIdleTimerDisabled = active && !asleep && !cover && !(out && outLong)
    }

    private func updateSound(over seconds: TimeInterval) {
        // Duo fermé : on entend déjà le feu, de loin.
        let volume: Float = !soundOn || !active || (out && !cover) ? 0 : (asleep ? 0.10 : (cover ? 0.30 : 0.85))
        sounds.setFire(volume, over: seconds)
    }

    // MARK: Les doigts

    private func poked() {
        if out && !cover {
            relight()
            return
        }
        if asleep && !cover { wake() }
        Haptics.poke()
        crackle()
        hideHint()
    }

    /// La gerbe de craquements du feu qu'on attise ou qu'on rallume. Elle sort du haut-parleur, tout près du micro :
    /// le temps qu'elle dure, on n'écoute pas les claquements de doigts.
    private func crackle() {
        guard soundOn else { return }
        sounds.crackle()
        deafUntil = max(deafUntil, ProcessInfo.processInfo.systemUptime + 1.6)
        lastSnap = -10
    }

    /// Le chat ronronne tant qu'on le caresse, et encore un instant après.
    private func petting(_ on: Bool) {
        let wanted = on && active && !cover && !out
        sounds.setPurr(wanted && soundOn ? 0.9 : 0)
        guard wanted else {
            if purring { purr.stop() }
            purring = false
            return
        }
        hideHint()
        // Le ronronnement se sent aussi sous le doigt, battement par battement, en même temps que le son.
        purring = true
        purr.start(at: sounds.purrTime)
    }

    /// Le doigt se pose sur le chat, ou le quitte.
    private func touching(_ on: Bool) {
        guard active, !cover, !out else { return }
        // Un petit coup sourd quand le doigt arrive ; puis le ronronnement est plein sous le doigt, plus léger sans lui.
        if on { Haptics.touch() }
        purr.press(on)
    }

    private func tapped() {
        if out {
            relight()
            return
        }
        if asleep {
            wake()
            return
        }
        if showPlus {
            if shot.isEmpty { setPlus(false) }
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
        if !soundOn { sounds.stopMusic() }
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

    // MARK: Les claquements de doigts

    /// Le bouton : la première fois, le système demande le micro.
    func toggleSnap() {
        // Sur l'écran extérieur, le bouton est dans les mots : les réglages restent cachés.
        if !cover { setControls(true) }
        if snapOn {
            snapOn = false
            defaults.set(false, forKey: "snap")
            updateEars()
            say(nil)
            return
        }
        Ears.ask { [weak self] granted in
            guard let self else { return }
            self.micRefused = !granted
            guard granted else {
                self.say(T("Le micro est refusé. Pour les claquements de doigts, autorisez-le dans Réglages › Fireplace.",
                           "The microphone is off. For finger snaps, allow it in Settings › Fireplace."))
                return
            }
            self.snapOn = true
            self.defaults.set(true, forKey: "snap")
            self.updateEars()
            self.say(T("Deux claquements de doigts : le feu s'éteint.\nUn claquement : il se rallume.",
                       "Snap your fingers twice: the fire goes out.\nSnap once: it lights again."))
        }
    }

    /// Le micro n'est ouvert que devant le feu, l'app au premier plan.
    private func updateEars() {
        ears.listen(snapOn && active && !cover && ready && shot.isEmpty)
    }

    /// Un claquement de doigts, à `time` sur l'horloge du micro.
    private func snapped(at time: Double) {
        // Un doigt sur le chat : le téléphone vibre, ce n'est pas le moment d'écouter. La boîte à musique non plus :
        // ses lames pincées, sorties du haut-parleur, sont ce qui ressemble le plus à un doigt qui claque.
        guard snapOn, active, !cover, !purring, !sounds.musicPlaying else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= deafUntil else { return }
        if out || asleep {
            // Un seul suffit pour rallumer.
            lastSnap = -10
            deafUntil = now + 1.2
            relight()
            return
        }
        let gap = time - lastSnap
        if gap > 0.12 && gap < 0.9 {
            lastSnap = -10
            deafUntil = now + 1.2
            putOut()
        } else {
            lastSnap = time
        }
    }

    /// Deux claquements : les flammes retombent, les braises s'éteignent, la pièce est dans le noir.
    private func putOut() {
        guard !out else { return }
        out = true
        outLong = false
        showControls = false
        hideHint()
        say(nil)
        petting(false)
        // La veille n'a plus rien à éteindre.
        timerClock?.invalidate()
        timerClock = nil
        timerEnd = nil
        timerMinutes = 0
        js("setOut(true)")
        updateSound(over: 1.8)
        updateWake()
        // L'écran reste allumé deux minutes, le temps de rallumer d'un claquement ; ensuite il a le droit de s'éteindre.
        outTurn += 1
        let turn = outTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in
            guard let self, self.outTurn == turn, self.out else { return }
            self.outLong = true
            self.updateWake()
        }
    }

    /// Un claquement, ou un doigt sur l'écran : une petite flamme reprend, puis tout le feu.
    private func relight() {
        if asleep { wake() }
        guard out else { return }
        out = false
        outLong = false
        outTurn += 1
        js("setOut(false)")
        Haptics.poke()
        crackle()
        updateSound(over: 2.2)
        updateWake()
    }

    /// Affiche quelques mots sous l'écran, six secondes ; `nil` les retire.
    private func say(_ text: String?) {
        noteTurn += 1
        note = text
        guard text != nil else { return }
        let turn = noteTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.noteTurn == turn else { return }
            self.note = nil
        }
    }

    // MARK: Fireplace+

    /// La boutique dit si Fireplace+ est acheté : au lancement, puis après un achat ou une restauration.
    func plusChanged(_ owned: Bool) {
        plus = owned
        // Acheté depuis le bouton Noël : le décor qu'on regardait reste, même hors saison.
        if owned && tasting { defaults.set(true, forKey: "xmas") }
        updateXmas()
    }

    /// L'achat vient d'aboutir : la boîte à musique joue pour dire merci.
    func thank() {
        Haptics.thanks()
        playMusic()
    }

    /// « Douce nuit », sur une boîte à musique : à l'achat, quand on met le décor de Noël, quand on touche les cadeaux.
    private func playMusic() {
        guard soundOn, active else { return }
        sounds.playMusic()
    }

    /// Le décor de Noël : choisi à la main, sinon mis tout seul du 1er décembre au 6 janvier.
    private var wantsXmas: Bool {
        if let chosen = defaults.object(forKey: "xmas") as? Bool { return chosen }
        let day = Calendar.current.dateComponents([.month, .day], from: Date())
        return day.month == 12 || (day.month == 1 && (day.day ?? 31) <= 6)
    }

    private func updateXmas() {
        let now: Bool
        if shot == "xmas" || shot == "plus" {
            now = true
        } else if !shot.isEmpty {
            now = false
        } else {
            now = (plus && wantsXmas) || tasting
        }
        guard now != xmasOn else { return }
        xmasOn = now
        js("setXmas(\(now))")
    }

    func toggleXmas() {
        guard plus else {
            // Pas encore acheté : on montre le décor derrière la carte, pour donner envie.
            tasting = true
            updateXmas()
            setPlus(true)
            return
        }
        defaults.set(!xmasOn, forKey: "xmas")
        updateXmas()
        if xmasOn { playMusic() } else { sounds.stopMusic() }
        setControls(true)
    }

    func setPlus(_ shown: Bool) {
        showPlus = shown
        if shown {
            showControls = false
            hideHint()
        } else if tasting {
            tasting = false
            updateXmas()
        }
    }

    /// La veille : rien, puis 15 minutes ; avec Fireplace+, 30, 60 ou 120 minutes aussi.
    func cycleTimer() {
        let steps = [0, 15, 30, 60, 120]
        let index = steps.firstIndex(of: timerMinutes) ?? 0
        let next = steps[(index + 1) % steps.count]
        if next > 15 && !plus {
            // Les veilles longues font partie de Fireplace+ : on propose l'achat, et la veille repart de zéro.
            timerMinutes = 0
            timerClock?.invalidate()
            timerClock = nil
            timerEnd = nil
            setPlus(true)
            return
        }
        timerMinutes = next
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
            guard let self, !self.showControls, !self.cover else { return }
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
        case "cover", "foreign":
            js("still(31.4, 1)")
        case "xmas":
            js("still(31.4, 1)")
        case "plus":
            js("still(31.4, 1)")
            showPlus = true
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
    private let music = Sounds.player("musicbox", loops: false)
    private var next = 0
    private var fireTurn = 0
    private var fireVolume: Float = 0
    private var purrTurn = 0
    private var musicTurn = 0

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
        fireVolume = volume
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

    /// Le micro vient de s'ouvrir ou de se refermer : le système a pu couper le feu au passage, on le relance.
    func resume() {
        guard let fire, fireVolume > 0, !fire.isPlaying else { return }
        fire.play()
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

    /// Où en est le ronronnement dans sa boucle, pour que les vibrations battent avec lui.
    var purrTime: TimeInterval { purr?.currentTime ?? 0 }

    /// La boîte à musique de Fireplace+, depuis le début.
    /// La boîte à musique joue en ce moment.
    var musicPlaying: Bool { music?.isPlaying ?? false }

    func playMusic() {
        guard let music else { return }
        musicTurn += 1
        music.currentTime = 0
        music.volume = 0.8
        music.play()
    }

    func stopMusic() {
        guard let music, music.isPlaying else { return }
        music.setVolume(0, fadeDuration: 0.5)
        musicTurn += 1
        let turn = musicTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.musicTurn == turn else { return }
            music.stop()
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

    /// Un merci, après l'achat.
    static func thanks() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Un coup de tisonnier.
    static func poke() {
        medium.impactOccurred(intensity: 0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { soft.impactOccurred(intensity: 0.6) }
    }

    /// Le doigt se pose sur le chat.
    static func touch() { soft.impactOccurred(intensity: 1.0) }

    /// Un battement du ronronnement, quand le moteur de vibrations fines n'est pas là.
    static func purr() { soft.impactOccurred(intensity: 0.7) }
}

// MARK: - Le ronronnement sous le doigt
//
// Le moteur de vibrations joue le ronronnement battement par battement, aux mêmes instants que le son
// (tools/sounds.py, purr) : 26 battements par seconde quand le chat inspire, 22 quand il expire, plus fort à
// l'inspiration, avec un creux entre les deux temps de la respiration.

final class Purr {
    private static let breathIn = 1.15
    private static let breathOut = 1.45
    private static let period = breathIn + breathOut

    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?
    private var clock: Timer?
    private var turn = 0
    private var pressed = true

    /// Le chat se met à ronronner ; `time` dit où en est le son dans sa boucle.
    func start(at time: TimeInterval) {
        turn += 1
        halt()
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            fallback()
            return
        }
        do {
            let engine = try ready()
            try engine.start()
            let pattern = try CHHapticPattern(events: Purr.events(from: time), parameters: [])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            player.loopEnabled = true
            player.loopEnd = Purr.period
            try player.start(atTime: CHHapticTimeImmediate)
            self.player = player
            press(pressed)
        } catch {
            fallback()
        }
    }

    /// Le doigt est sur le chat (le ronronnement est plein) ou vient de le quitter (il s'éloigne).
    func press(_ on: Bool) {
        pressed = on
        guard let player else { return }
        let level = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: on ? 1.0 : 0.5, relativeTime: 0)
        try? player.sendParameters([level], atTime: CHHapticTimeImmediate)
    }

    /// Le chat se tait : le ronronnement retombe avec le son.
    func stop() {
        turn += 1
        clock?.invalidate()
        clock = nil
        guard let player else { return }
        let lower = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.3, relativeTime: 0)
        let lowest = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.14, relativeTime: 0.25)
        try? player.sendParameters([lower, lowest], atTime: CHHapticTimeImmediate)
        let fading = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.turn == fading else { return }
            self.halt()
        }
    }

    private func halt() {
        clock?.invalidate()
        clock = nil
        guard let player else { return }
        try? player.stop(atTime: CHHapticTimeImmediate)
        self.player = nil
    }

    private func ready() throws -> CHHapticEngine {
        if let engine { return engine }
        let made = try CHHapticEngine()
        // Que des vibrations : le moteur ne touche pas au son de l'app, et s'endort tout seul quand il ne sert pas.
        made.playsHapticsOnly = true
        made.isAutoShutdownEnabled = true
        // Si le système le réinitialise, on en refera un au prochain ronronnement.
        made.resetHandler = { [weak self] in
            DispatchQueue.main.async { self?.engine = nil }
        }
        engine = made
        return made
    }

    /// Sans moteur de vibrations fines : de petits coups réguliers.
    private func fallback() {
        Haptics.purr()
        clock = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { _ in Haptics.purr() }
    }

    /// Les battements d'une respiration entière, en partant de l'instant `offset` de la boucle du son.
    private static func events(from offset: TimeInterval) -> [CHHapticEvent] {
        let start = max(0, offset).truncatingRemainder(dividingBy: period)
        func shifted(_ time: Double) -> Double {
            let moved = time - start
            return moved < 0 ? moved + period : moved
        }
        var events: [CHHapticEvent] = []
        // 30 battements à l'inspiration, 32 à l'expiration, aux mêmes instants que dans le son.
        var beats: [Double] = (0..<30).map { Double($0) / 26.0 }
        beats += (30..<62).map { breathIn + (Double($0) - 29.9) / 22.0 }
        for time in beats {
            let inhale = time < breathIn
            let wave: Double = inhale
                ? 0.85 + 0.15 * sin(Double.pi * time / breathIn)
                : 0.62 + 0.14 * sin(Double.pi * (time - breathIn) / breathOut)
            let nearest: Double = min(abs(time - breathIn), min(time, period - time))
            let edge: Double = min(1.0, nearest / 0.05)
            let strength: Double = wave * (0.55 + 0.45 * edge)
            let sharpness: Float = inhale ? 0.22 : 0.12
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(strength)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ], relativeTime: shifted(time)))
        }
        // Dessous, un grondement sourd pour chacun des deux temps de la respiration.
        let beds: [(Double, Double, Float)] = [(0.03, breathIn - 0.03, 0.34), (breathIn + 0.03, period - 0.03, 0.25)]
        for bed in beds {
            let begin: Double = shifted(bed.0)
            let length: Double = bed.1 - bed.0
            // Un temps qui passe la fin de la boucle se joue en deux morceaux.
            var pieces: [(Double, Double)] = [(begin, min(length, period - begin))]
            if begin + length > period { pieces.append((0.0, begin + length - period)) }
            for piece in pieces where piece.1 > 0.02 {
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: bed.2),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.05)
                ], relativeTime: piece.0, duration: piece.1))
            }
        }
        return events
    }
}

// MARK: - Le relief
//
// Quand on tourne le téléphone, l'œil se déplace devant le mur : on voit une joue du foyer, puis l'autre, comme
// dans une vraie niche. Le gyroscope donne la rotation ; elle revient doucement à zéro, pour que la pose de
// repos, quelle qu'elle soit, redevienne la vue de face.

final class Motion {
    /// Où l'œil est parti : vers la droite et vers le haut, de -1 à 1.
    var onTilt: ((Double, Double) -> Void)?

    private let manager = CMMotionManager()
    private var turn = 0.0
    private var nod = 0.0
    private var last: TimeInterval = 0
    private var sentX = 0.0
    private var sentY = 0.0
    private var orientation: UIInterfaceOrientation = .portrait
    private var orientationAt: TimeInterval = -10
    /// L'image est sur l'écran intérieur du Duo. Le gyroscope, lui, parle dans le repère du téléphone fermé : vu de
    /// l'intérieur, ses axes sont retournés et croisés (essayé sur l'appareil : pencher à gauche faisait descendre).
    var inner = false {
        didSet {
            guard inner != oldValue else { return }
            turn = 0
            nod = 0
        }
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        last = 0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.read(motion)
        }
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
        turn = 0
        nod = 0
        last = 0
        if sentX != 0 || sentY != 0 {
            sentX = 0
            sentY = 0
            onTilt?(0, 0)
        }
    }

    private func read(_ motion: CMDeviceMotion) {
        let dt = last > 0 ? min(max(motion.timestamp - last, 0), 0.1) : 0
        last = motion.timestamp
        if motion.timestamp - orientationAt > 0.5 {
            orientationAt = motion.timestamp
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            orientation = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.interfaceOrientation ?? .portrait
        }
        // La rotation dans le repère de l'écran qu'on regarde : autour de son axe horizontal, de son axe vertical,
        // et autour de la perpendiculaire à l'écran.
        var rate = (x: motion.rotationRate.x, y: motion.rotationRate.y, z: motion.rotationRate.z)
        if inner { rate = (x: -rate.y, y: -rate.x, z: -rate.z) }
        var across = rate.x
        var along = rate.y
        switch orientation {
        case .landscapeRight:
            across = -rate.y
            along = rate.x
        case .landscapeLeft:
            across = rate.y
            along = -rate.x
        case .portraitUpsideDown:
            across = -rate.x
            along = -rate.y
        default:
            break
        }
        // Posé à plat sur la table (le volet couché du Duo, par exemple), tourner l'appareil sur lui-même
        // revient au même geste : on regarde le feu depuis le côté.
        let around = along + rate.z * abs(motion.gravity.z)
        let ease = exp(-dt / 6.0)
        turn = max(-0.6, min(0.6, (turn + around * dt) * ease))
        nod = max(-0.6, min(0.6, (nod + across * dt) * ease))
        // Tourner l'écran vers la droite, c'est se retrouver à sa gauche.
        let x = max(-1, min(1, -turn / 0.30))
        let y = max(-1, min(1, nod / 0.30))
        if abs(x - sentX) > 0.004 || abs(y - sentY) > 0.004 {
            sentX = x
            sentY = y
            onTilt?(x, y)
        }
    }
}

// MARK: - La charnière de l'iPhone Duo

/// La charnière du Duo : son angle en degrés (180 = à plat) et si elle se dit fermée ; `nil` sur un appareil qui n'en a pas.
struct HingeReader: ViewModifier {
    let action: (Double?, Bool?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                guard let hinge = context.hinge else {
                    action(nil, nil)
                    return
                }
                let closed: Bool?
                if hinge.status == .closed {
                    closed = true
                } else if hinge.status == .fullyOpen || hinge.status == .partiallyOpen {
                    closed = false
                } else {
                    closed = nil
                }
                action(hinge.angle.degrees, closed)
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
    func onHinge(_ action: @escaping (Double?, Bool?) -> Void) -> some View { modifier(HingeReader(action: action)) }
}

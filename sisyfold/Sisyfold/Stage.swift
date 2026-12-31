import SwiftUI
import UIKit

// Le chef d'orchestre : il fait avancer le monde à chaque image, lit le pli (charnière ou doigt), déclenche les sons
// et tient ce que les écrans affichent (score, record, écran en cours).
// Ce qui change à chaque image n'est pas observé par SwiftUI : seule la toile se redessine. Le reste (score, écran…)
// n'est modifié qu'en dehors du dessin, pour que les écrans ne se recalculent que lorsqu'il le faut.

@Observable
final class Stage {
    enum Screen: Equatable { case title, playing, paused, over }

    // MARK: Ce que les écrans lisent

    var screen = Screen.title
    var mode = Mode.eternity
    var score = 0
    var best = 0
    var falls = 0
    var days = 1
    var record = false
    var hint = true
    /// Sisyphe attend au pied de la colline que la pente retombe : on le dit au joueur.
    var stalled = false
    var help = false
    /// L'appareil a une charnière : c'est elle qui lève la colline. Sinon, c'est le doigt.
    var hasHinge = false
    /// L'iPhone Duo est refermé (ou presque) : on ne voit plus l'écran du jeu.
    var closed = false
    var soundOn = true
    var musicOn = true
    var hapticsOn = true

    // MARK: Le moteur (jamais observé)

    @ObservationIgnored var layout = Layout(long: 951, short: 669, drawnHill: true)
    @ObservationIgnored var world = World(width: 1.42, mode: .eternity)
    @ObservationIgnored var figure = Figure()
    @ObservationIgnored var popups: [Popup] = []
    @ObservationIgnored var pen = Pen()
    let feel = Feel()
    /// Figé pour une capture d'écran : le monde n'avance plus.
    @ObservationIgnored var frozen = false
    /// Une capture est en cours (`-shot`) : rien n'est enregistré sur l'appareil.
    @ObservationIgnored private var posing = false
    /// Un pli imposé (captures), en radians.
    @ObservationIgnored var forced: Double?
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var hinge: Double?
    @ObservationIgnored private var finger = 0.0
    @ObservationIgnored private var pausedByClosing = false
    @ObservationIgnored private var hingeSeen = false
    @ObservationIgnored private var hingeDegrees: Double?
    @ObservationIgnored private var hingeShut = false
    @ObservationIgnored private var duoScreen = false
    @ObservationIgnored private var outerScreen = false
    /// Captures : l'appareil est tenu pour ouvert (ou refermé), quoi que dise la charnière du simulateur.
    @ObservationIgnored private var staged: Bool?
    @ObservationIgnored private var active = true

    init() {
        let d = UserDefaults.standard
        best = d.integer(forKey: "sisyfold.record")
        soundOn = d.object(forKey: "sisyfold.son") as? Bool ?? true
        musicOn = d.object(forKey: "sisyfold.musique") as? Bool ?? true
        hapticsOn = d.object(forKey: "sisyfold.vibrations") as? Bool ?? true
        figure = Figure.wanted(world)
        feel.soundOn = soundOn
        feel.hapticsOn = hapticsOn
    }

    // MARK: Le pli

    /// L'angle du pli, en radians : imposé, lu sur la charnière, ou donné par le doigt.
    var fold: Double {
        forced ?? hinge ?? finger
    }

    /// La charnière a bougé. Appelé par le système, jamais pendant un dessin.
    func hingeChanged(_ reading: HingeReading?) {
        // Un instant sans charnière (pendant le passage d'un écran à l'autre) : on ne change rien.
        guard let reading else { return }
        hingeSeen = true
        hingeDegrees = reading.degrees
        // À plat, la charnière ne lit pas toujours 180° tout rond : les premiers degrés ne comptent pas.
        hinge = max(0, 180 - reading.degrees - 2.5) * Double.pi / 180
        hingeShut = reading.closed || reading.degrees < 60
        settle()
    }

    /// Ce que dit la taille de l'écran, avant même que la charnière ait parlé : c'est un iPhone Duo, et on est
    /// sur son petit écran du dehors.
    func screenChanged(duo: Bool, outer: Bool) {
        duoScreen = duo
        outerScreen = outer
        settle()
    }

    /// Décide s'il y a une charnière et si l'appareil est refermé, et met le jeu en pause quand on le referme.
    private func settle() {
        let has = hingeSeen || duoScreen
        if has != hasHinge { hasHinge = has }
        var shut = has && (hingeShut || outerScreen)
        if let staged { shut = staged }
        guard shut != closed else { return }
        closed = shut
        last = nil
        if shut {
            if screen == .playing {
                pausedByClosing = true
                screen = .paused
            }
            feel.hush()
        } else {
            if pausedByClosing && screen == .paused { screen = .playing }
            pausedByClosing = false
        }
        tune()
    }

    /// Le doigt glisse vers le haut : `lift` de 0 à 1.
    func fingerMoved(_ lift: Double) {
        finger = clamp(lift, 0, 1) * 42 * Double.pi / 180
    }

    func fingerReleased() {
        finger = 0
    }

    // MARK: Les écrans

    func begin(_ mode: Mode) {
        self.mode = mode
        world = World(width: layout.width, mode: mode)
        figure = Figure.wanted(world)
        popups = []
        score = 0
        falls = 0
        days = 1
        record = false
        hint = true
        stalled = false
        help = false
        screen = .playing
        feel.play("clic")
        tune()
    }

    func pause() {
        guard screen == .playing else { return }
        pausedByClosing = false
        screen = .paused
        feel.play("clic")
        tune()
    }

    func resume() {
        guard screen == .paused else { return }
        screen = .playing
        feel.play("clic")
        tune()
    }

    /// Retour à l'accueil, où Sisyphe pousse sans fin derrière le titre.
    func quit() {
        mode = .eternity
        world = World(width: layout.width, mode: .eternity)
        figure = Figure.wanted(world)
        popups = []
        screen = .title
        feel.play("clic")
        tune()
    }

    func setSound(_ on: Bool) {
        soundOn = on
        feel.soundOn = on
        UserDefaults.standard.set(on, forKey: "sisyfold.son")
        if on { feel.play("clic") }
    }

    func setMusic(_ on: Bool) {
        musicOn = on
        UserDefaults.standard.set(on, forKey: "sisyfold.musique")
        tune()
    }

    func setHaptics(_ on: Bool) {
        hapticsOn = on
        feel.hapticsOn = on
        UserDefaults.standard.set(on, forKey: "sisyfold.vibrations")
        if on { feel.tap(.medium) }
    }

    /// L'app passe au premier plan ou le quitte.
    func setActive(_ on: Bool) {
        active = on
        last = nil
        if !on && screen == .playing && !frozen { pause() }
        tune()
    }

    /// Règle la musique et la veille de l'écran sur l'état du moment.
    private func tune() {
        let live = active && !closed && !frozen
        feel.music(live && musicOn && screen != .paused)
        if !live || screen == .paused { feel.hush() }
        // On joue sans toucher l'écran : il ne doit pas s'éteindre.
        UIApplication.shared.isIdleTimerDisabled = live && (screen == .playing || screen == .title)
    }

    // MARK: La taille de l'écran

    /// L'écran a changé de taille (on a déplié le Duo, tourné l'appareil). Appelé pendant le calcul des vues :
    /// ne touche qu'au moteur.
    func fit(_ new: Layout) {
        guard new != layout else { return }
        layout = new
        if abs(new.width - world.width) > 0.004 {
            var fresh = World(width: new.width, mode: world.mode)
            fresh.score = world.score
            fresh.falls = world.falls
            fresh.days = world.days
            fresh.fold = world.fold
            world = fresh
            figure = Figure.wanted(world)
            popups = []
        }
        pen = Art.scene(world, figure, layout, popups: popups)
    }

    // MARK: À chaque image

    /// Avance jusqu'à `date` et prépare le dessin. Appelé par la toile, juste avant de se peindre.
    func advance(to date: Date) {
        let dt = last.map { clamp(date.timeIntervalSince($0), 0, 0.05) } ?? 0
        last = date
        guard !frozen, active, !closed, screen != .paused else { return }
        step(dt)
        feel.roll(world.act == .tumbling || abs(world.vb) > 0.3 ? min(1, abs(world.vb) / 0.9) : 0)
        if world.act == .straining { feel.strain(1 - world.stamina, at: world.time) }
        pen = Art.scene(world, figure, layout, popups: popups)
    }

    private func step(_ dt: Double) {
        world.advance(dt, fold: fold)
        let quick = world.act == .tumbling ? 0.018 : 0.05
        figure = figure.blended(Figure.wanted(world), 1 - exp(-dt / quick))
        for i in popups.indices { popups[i].age += dt }
        popups.removeAll { $0.age > 1.3 }
        react(world.drain())
    }

    private func react(_ happenings: [Happening]) {
        for e in happenings {
            switch e {
            case .step:
                if screen != .title { feel.play("pas", volume: 0.3) }
            case .strain:
                feel.play("effort", volume: 0.55)
            case .slip(let points, let surprise, let close):
                feel.play("chute", volume: 0.9)
                feel.tap(.medium)
                if mode == .challenge && screen == .playing && points > 0 {
                    let x = clamp(world.b, 0.3, world.width - 0.3)
                    popups.append(Popup(text: "+\(points)", x: x, y: 0.34, big: close || surprise))
                    if close {
                        popups.append(Popup(text: T("SI PRÈS ! ×3", "SO CLOSE! ×3"), x: x, y: 0.43))
                    }
                    if surprise {
                        popups.append(Popup(text: T("PAR SURPRISE ×2", "BY SURPRISE ×2"), x: x, y: close ? 0.5 : 0.43))
                    }
                    feel.play(close || surprise ? "bonus" : "points", volume: 0.8)
                }
                publish()
            case .bump(let force):
                feel.play("choc", volume: Float(0.45 + 0.55 * force))
                feel.tap(.heavy, strength: 0.4 + 0.6 * force)
            case .squash, .push:
                break
            case .dazed:
                feel.play("etoiles", volume: 0.6)
            case .up:
                feel.play("debout", volume: 0.5)
            case .summit:
                feel.play("sommet", volume: 0.9)
                feel.tap(.win)
            case .curse:
                feel.tap(.lose)
                publish()
            case .free:
                finish()
            case .grumble:
                feel.play("grogne", volume: 0.6)
            }
        }
    }

    /// Recopie le score et les compteurs vers les écrans, une fois le dessin terminé.
    private func publish() {
        let s = world.score, f = world.falls, d = world.days
        let w = world.act == .waiting && world.actTime > 1.2
        DispatchQueue.main.async { [self] in
            if score != s { score = s }
            if falls != f { falls = f }
            if days != d { days = d }
            if hint && f > 0 { hint = false }
            if stalled != w { stalled = w }
        }
    }

    /// Sisyphe a atteint le sommet : on le laisse fêter ça, puis la partie se termine.
    private func finish() {
        let s = world.score
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [self] in
            guard screen == .playing, world.over else { return }
            record = s > best && s > 0
            if record {
                best = s
                if !posing { UserDefaults.standard.set(s, forKey: "sisyfold.record") }
            }
            score = s
            screen = .over
            tune()
        }
    }

    // MARK: Les captures d'écran

    /// Fait tourner le monde sans attendre l'horloge, jusqu'à ce que `stop` soit vrai (ou 90 secondes de jeu).
    private func run(fold: (World) -> Double, until stop: (World) -> Bool) {
        var t = 0.0
        let dt = 1.0 / 60
        while t < 90 && !stop(world) {
            forced = fold(world)
            step(dt)
            t += dt
        }
        forced = fold(world)
        score = world.score
        falls = world.falls
        days = world.days
        hint = world.falls == 0
        stalled = world.act == .waiting && world.actTime > 1.2
        pen = Art.scene(world, figure, layout, popups: popups)
    }

    /// Met le jeu dans l'état d'une capture (`-shot nom`), figé. Renvoie faux si le nom est inconnu.
    func pose(_ name: String) -> Bool {
        feel.mute = true
        posing = true
        best = 0
        let rad = Double.pi / 180
        func play(_ mode: Mode) {
            self.mode = mode
            world = World(width: layout.width, mode: mode)
            figure = Figure.wanted(world)
            popups = []
            screen = .playing
        }
        /// Laisse monter Sisyphe, le fait tomber `count` fois de la hauteur `part`, à plat entre deux chutes.
        func drops(_ count: Int, at part: Double) {
            var folded = false
            for n in 1...max(count, 1) {
                run(fold: { w in
                    if w.progress >= part && (w.act == .pushing || w.act == .straining) { folded = true }
                    if w.act == .dazed { folded = false }
                    return folded ? 30 * rad : 0
                }, until: { $0.falls >= n && $0.act == .pushing && $0.actTime > 0.2 })
            }
        }
        switch name {
        case "accueil":
            screen = .title
            run(fold: { _ in 0 }, until: { $0.time > 2.4 })
        case "pousse":
            play(.challenge)
            run(fold: { _ in 0 }, until: { $0.progress > 0.42 })
        case "peine":
            play(.challenge)
            drops(3, at: 0.7)
            run(fold: { $0.progress > 0.4 ? $0.holdAngle * 0.97 : 0 }, until: { $0.act == .straining && $0.actTime > 0.7 })
        case "chute":
            play(.challenge)
            drops(2, at: 0.75)
            var folded = false
            run(fold: { w in
                if w.progress >= 0.8 { folded = true }
                return folded ? 32 * rad : 0
            }, until: { $0.act == .tumbling && $0.actTime > 0.38 })
        case "pres":
            play(.challenge)
            drops(4, at: 0.8)
            var folded = false
            run(fold: { w in
                if w.progress >= 0.93 { folded = true }
                return folded ? 34 * rad : 0
            }, until: { $0.act == .tumbling && $0.actTime > 0.3 })
        case "sonne":
            play(.challenge)
            drops(1, at: 0.8)
            var folded = false
            run(fold: { w in
                if w.progress >= 0.85 && w.act == .pushing { folded = true }
                if w.act == .dazed { folded = false }
                return folded ? 30 * rad : 0
            }, until: { $0.falls >= 2 && $0.act == .dazed && $0.actTime > 0.6 })
        case "attend":
            play(.challenge)
            run(fold: { _ in 36 * rad }, until: { $0.act == .waiting && $0.actTime > 2.2 })
        case "sommet":
            play(.eternity)
            run(fold: { _ in 0 }, until: { $0.act == .cheering && $0.actTime > 0.67 })
        case "fin":
            play(.challenge)
            drops(6, at: 0.82)
            run(fold: { _ in 0 }, until: { $0.act == .cheering && $0.actTime > 0.67 })
            best = max(best, score + 240)
            record = false
            screen = .over
        case "pause":
            play(.challenge)
            drops(2, at: 0.7)
            run(fold: { _ in 0 }, until: { $0.progress > 0.3 })
            screen = .paused
        case "aide":
            screen = .title
            run(fold: { _ in 0 }, until: { $0.time > 2.4 })
            help = true
        case "ferme":
            // L'iPhone Duo refermé : l'invitation à le déplier.
            staged = true
            settle()
            frozen = true
            return true
        case "direct":
            // Une vraie partie, qui suit la charnière : sert à essayer le pli du simulateur.
            play(.challenge)
            forced = nil
            return true
        default:
            return false
        }
        frozen = true
        staged = false
        settle()
        return true
    }

    /// Une ligne qui dit où en est le jeu, pour le journal des captures.
    var state: String {
        String(format: "%@ %@ b=%.2f pli=%.1f° chutes=%d score=%d charnière=%@ lue=%@ fermé=%@ %dx%d", "\(screen)", "\(world.act)",
               world.b, world.fold * 180 / Double.pi, world.falls, world.score, hasHinge ? "oui" : "non",
               hingeDegrees.map { String(format: "%.1f°", $0) } ?? "jamais", closed ? "oui" : "non",
               Int(layout.long), Int(layout.short))
    }
}

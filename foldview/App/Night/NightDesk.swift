import Observation
import SwiftUI
import UIKit

/// Le mode nuit, vu depuis l'interface : l'app posée sur la table de chevet. Lumière rouge très douce, écran au
/// minimum, un son pour s'endormir qui s'arrête tout seul, et un réveil progressif avant l'alarme.
///
/// Tout vit sur le fil principal. La lumière de la pièce passe par `stage.light` (`night`, `wake`), les sons par
/// `SoundBox`. L'alarme vient du module minuteur, par la fermeture `nextAlarm` qu'`AppModel` fournit.
@Observable
final class NightDesk {
    /// La luminosité de l'écran pendant la nuit.
    static let minimumBrightness: CGFloat = 0.02
    /// Les durées proposées pour la minuterie d'arrêt, en minutes (0 : sans arrêt).
    static let sleepTimers: [Int] = [0, 15, 30, 45, 60, 90]
    /// Le réveil progressif commence dix minutes avant l'alarme ; les oiseaux, trois minutes avant.
    static let wakeLead: TimeInterval = 600
    static let birdsLead: TimeInterval = 180
    /// Si personne n'arrête l'alarme, le réveil ne dure pas toute la matinée.
    private static let wakeGrace: TimeInterval = 900
    private static let birds: String = "birds"

    private enum Keys {
        static let dim = "night.dim"
        static let auto = "night.auto"
        static let startHour = "night.startHour"
        static let startMinute = "night.startMinute"
        static let endHour = "night.endHour"
        static let endMinute = "night.endMinute"
        static let ambience = "night.ambience"
        static let volume = "night.volume"
        static let sleepTimer = "night.sleepTimer"
        static let gentleWake = "night.gentleWake"
        /// La luminosité à rendre, tant que l'écran est baissé : si l'app meurt entre-temps, elle la rend au lancement.
        static let screen = "night.screenBrightness"
        /// Quand l'utilisateur a éteint le mode nuit à la main : la programmation ne le rallume pas dans la même plage.
        static let dismissed = "night.dismissed"
    }

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard

    // MARK: Le mode nuit

    /// Le mode nuit est en marche.
    private(set) var active: Bool = false

    /// Met la luminosité de l'écran au minimum pendant la nuit.
    var dimScreen: Bool {
        didSet {
            guard oldValue != dimScreen else { return }
            store.set(dimScreen, forKey: Keys.dim)
            if dimScreen { dimBrightness() } else { releaseBrightness(animated: true) }
        }
    }

    /// S'allume et s'éteint tout seul, aux heures ci-dessous.
    var autoSchedule: Bool {
        didSet {
            guard oldValue != autoSchedule else { return }
            store.set(autoSchedule, forKey: Keys.auto)
            // Comme à l'arrivée : si l'on est déjà dans la plage, le prochain battement allume.
            insideBefore = nil
            scheduleEdited = false
            pendingEnd = false
        }
    }

    var startHour: Int {
        didSet {
            guard oldValue != startHour else { return }
            store.set(startHour, forKey: Keys.startHour)
            scheduleEdited = true
        }
    }

    var startMinute: Int {
        didSet {
            guard oldValue != startMinute else { return }
            store.set(startMinute, forKey: Keys.startMinute)
            scheduleEdited = true
        }
    }

    var endHour: Int {
        didSet {
            guard oldValue != endHour else { return }
            store.set(endHour, forKey: Keys.endHour)
            scheduleEdited = true
        }
    }

    var endMinute: Int {
        didSet {
            guard oldValue != endMinute else { return }
            store.set(endMinute, forKey: Keys.endMinute)
            scheduleEdited = true
        }
    }

    // MARK: Les sons pour dormir

    /// Le son choisi (un identifiant de `SoundBox.ambiences`). `nil` : silence.
    var ambienceID: String? {
        didSet {
            guard oldValue != ambienceID else { return }
            store.set(ambienceID, forKey: Keys.ambience)
            // Rien ne joue : le choix attend `playAmbience()`.
            guard let old = playingID else { return }
            // Fondu croisé de l'ancien son vers le nouveau ; la minuterie continue.
            SoundBox.shared.stop(old, fade: 2)
            if let new = ambienceID {
                SoundBox.shared.fadeIn(new, to: level, over: 3)
                playingID = new
                fadingOut = false
            } else {
                clearAmbience()
            }
        }
    }

    /// Le volume du son pour dormir, de 0 à 1. Se règle en direct.
    var ambienceVolume: Double {
        didSet {
            guard oldValue != ambienceVolume else { return }
            store.set(ambienceVolume, forKey: Keys.volume)
            // Pendant la dernière minute, le son est en train de s'éteindre : on ne le remonte pas.
            if let id = playingID, !fadingOut { SoundBox.shared.setVolume(id, level) }
        }
    }

    /// La minuterie d'arrêt, en minutes. 0 : le son joue jusqu'à ce qu'on l'arrête.
    var sleepTimerMinutes: Int {
        didSet {
            guard oldValue != sleepTimerMinutes else { return }
            store.set(sleepTimerMinutes, forKey: Keys.sleepTimer)
            guard let id = playingID else { return }
            // Le son joue : la minuterie repart de maintenant (et le son remonte s'il s'éteignait déjà).
            if fadingOut {
                fadingOut = false
                SoundBox.shared.fadeIn(id, to: level, over: 1)
            }
            armSleepTimer()
        }
    }

    /// Quand le son s'arrêtera. `nil` : rien ne joue, ou sans arrêt.
    private(set) var ambienceEndsAt: Date? = nil
    /// Le son qui joue en ce moment.
    private var playingID: String? = nil
    /// Un son pour dormir joue-t-il ?
    var ambiencePlaying: Bool { playingID != nil }
    /// La dernière minute de la minuterie : le son baisse.
    @ObservationIgnored private var fadingOut: Bool = false

    // MARK: Le réveil progressif

    /// La lumière monte dix minutes avant l'alarme.
    var gentleWake: Bool {
        didSet {
            guard oldValue != gentleWake else { return }
            store.set(gentleWake, forKey: Keys.gentleWake)
        }
    }

    /// La prochaine alarme du module minuteur. Fournie par `AppModel`.
    @ObservationIgnored var nextAlarm: (() -> Date?)?
    /// La prochaine alarme, telle que `nextAlarm` l'a donnée au dernier battement : pour l'afficher.
    private(set) var alarm: Date? = nil
    /// Le réveil progressif est en cours.
    private(set) var waking: Bool = false
    /// L'alarme vers laquelle le réveil en cours monte.
    @ObservationIgnored private var wakeTarget: Date?
    /// Où en est le réveil, de 0 (nuit) à 1 (plein jour) : la luminosité de l'écran le suit.
    @ObservationIgnored private var wakeLevel: CGFloat = 0
    @ObservationIgnored private var birdsOn: Bool = false

    /// Le mode nuit vient de s'allumer (`true`) ou de s'éteindre : `AppModel` y branche l'aquarium et le personnage.
    @ObservationIgnored var onChange: ((Bool) -> Void)?

    // MARK: L'état interne

    /// L'app est au premier plan : on ne touche à la luminosité de l'écran que dans ce cas.
    @ObservationIgnored private var foreground: Bool = true
    /// La luminosité d'avant la nuit. Non `nil` : l'écran est baissé, il faudra la rendre.
    @ObservationIgnored private var originalBrightness: CGFloat?
    /// L'écran qu'on a baissé.
    @ObservationIgnored private var dimmedScreen: UIScreen?

    // Le fondu de luminosité en cours.
    @ObservationIgnored private var fadeTimer: Timer?
    @ObservationIgnored private var fadeScreen: UIScreen?
    @ObservationIgnored private var fadeFrom: CGFloat = 0
    @ObservationIgnored private var fadeTo: CGFloat = 0
    @ObservationIgnored private var fadeStart: CFTimeInterval = 0
    @ObservationIgnored private var fadeLength: CFTimeInterval = 1
    /// Ce fondu rend la luminosité d'origine (et ne descend pas vers la nuit).
    @ObservationIgnored private var fadeIsRelease: Bool = false

    // La programmation.
    /// Était-on dans la plage au dernier battement ? `nil` : premier battement.
    @ObservationIgnored private var insideBefore: Bool?
    /// Les heures viennent d'être réglées : on se recale sans rien allumer ni éteindre.
    @ObservationIgnored private var scheduleEdited: Bool = false
    /// L'heure de fin est passée pendant un réveil : on éteindra dès qu'il sera fini.
    @ObservationIgnored private var pendingEnd: Bool = false

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        let defaults = UserDefaults.standard
        dimScreen = defaults.object(forKey: Keys.dim) as? Bool ?? true
        autoSchedule = defaults.object(forKey: Keys.auto) as? Bool ?? false
        startHour = defaults.object(forKey: Keys.startHour) as? Int ?? 22
        startMinute = defaults.object(forKey: Keys.startMinute) as? Int ?? 30
        endHour = defaults.object(forKey: Keys.endHour) as? Int ?? 7
        endMinute = defaults.object(forKey: Keys.endMinute) as? Int ?? 0
        let savedAmbience: String = defaults.string(forKey: Keys.ambience) ?? ""
        let known: Bool = SoundBox.ambiences.contains { $0.id == savedAmbience }
        ambienceID = known ? savedAmbience : nil
        ambienceVolume = defaults.object(forKey: Keys.volume) as? Double ?? 0.6
        sleepTimerMinutes = defaults.object(forKey: Keys.sleepTimer) as? Int ?? 30
        gentleWake = defaults.object(forKey: Keys.gentleWake) as? Bool ?? true
    }

    deinit { fadeTimer?.invalidate() }

    // MARK: Allumer, éteindre

    /// L'interrupteur. Le mode nuit fait partie de « Pro » : sans lui, la page d'achat s'ouvre.
    func toggle() {
        if active {
            end(byUser: true)
            return
        }
        guard shop.require(.pro) else { return }
        begin(sound: true)
    }

    /// `sound` : lance aussi le son pour dormir choisi (quand c'est l'utilisateur qui allume : il se couche).
    private func begin(sound: Bool) {
        guard !active else { return }
        active = true
        pendingEnd = false
        store.removeObject(forKey: Keys.dismissed)
        stage.light.night = true
        dimBrightness()
        if sound { startAmbience() }
        onChange?(true)
    }

    /// `byUser` : éteint à la main (ou en arrêtant l'alarme), et non par l'heure de fin.
    private func end(byUser: Bool) {
        guard active else { return }
        active = false
        pendingEnd = false
        if byUser { store.set(Date(), forKey: Keys.dismissed) }
        stage.light.night = false
        clearWake()
        releaseBrightness(animated: true)
        stopAmbience()
        onChange?(false)
    }

    /// L'alarme a été arrêtée : fin du réveil, fin du mode nuit.
    func alarmStopped() {
        if active {
            end(byUser: true)
        } else {
            clearWake()
        }
    }

    /// L'app passe au premier plan (`true`) ou le quitte : la luminosité de l'écran est rendue en partant, et
    /// rabaissée au retour si le mode nuit est toujours en marche.
    func setActive(_ on: Bool) {
        foreground = on
        if on {
            recoverBrightness()
            dimBrightness()
        } else {
            // Les minuteries s'arrêtent à l'arrière-plan : on ne laisse pas un fondu en plan.
            finishFade()
            releaseBrightness(animated: false)
        }
    }

    #if DEBUG
    /// Pour les captures : impose le mode nuit sans rien vérifier.
    func force(_ on: Bool) {
        if on { begin(sound: false) } else { end(byUser: false) }
    }
    #endif

    // MARK: Le battement

    /// Appelé chaque seconde par `AppModel`.
    func tick(_ now: Date) {
        refreshAlarm()
        tickSchedule(now)
        tickAmbience(now)
        tickWake(now)
    }

    /// Relit la prochaine alarme (la page le demande en s'ouvrant, sans attendre le battement).
    func refreshAlarm() {
        let next: Date? = nextAlarm?()
        if next != alarm { alarm = next }
    }

    // MARK: La programmation

    private func minuteOfDay(_ date: Date) -> Int {
        let parts: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour: Int = parts.hour ?? 0
        let minute: Int = parts.minute ?? 0
        return hour * 60 + minute
    }

    /// Est-on entre l'heure de début et l'heure de fin ? La plage peut passer minuit.
    private func insideSchedule(_ now: Date) -> Bool {
        let start: Int = startHour * 60 + startMinute
        let end: Int = endHour * 60 + endMinute
        let minute: Int = minuteOfDay(now)
        if start == end { return false }
        if start < end { return minute >= start && minute < end }
        return minute >= start || minute < end
    }

    /// L'utilisateur a-t-il éteint le mode nuit à la main depuis le début de la plage en cours ?
    private func dismissedThisPass(_ now: Date) -> Bool {
        guard let at = store.object(forKey: Keys.dismissed) as? Date else { return false }
        let start: Int = startHour * 60 + startMinute
        var minutes: Int = minuteOfDay(now) - start
        if minutes < 0 { minutes += 24 * 60 }
        let sinceStart: TimeInterval = Double(minutes + 1) * 60
        let sinceDismissed: TimeInterval = now.timeIntervalSince(at)
        return sinceDismissed >= 0 && sinceDismissed <= sinceStart
    }

    /// Allume au passage de l'heure de début, éteint au passage de l'heure de fin : une fois par passage. Éteint à
    /// la main dans la plage, le mode nuit ne se rallume pas avant le passage suivant.
    private func tickSchedule(_ now: Date) {
        guard autoSchedule else {
            insideBefore = nil
            pendingEnd = false
            return
        }
        let inside: Bool = insideSchedule(now)
        let before: Bool? = insideBefore
        insideBefore = inside
        if scheduleEdited {
            scheduleEdited = false
            return
        }
        if pendingEnd, !waking {
            pendingEnd = false
            if !inside { end(byUser: false) }
            return
        }
        guard let before else {
            // Premier battement (lancement de l'app, programmation tout juste activée) : déjà dans la plage ?
            guard inside, !active else { return }
            // Au lancement, la boutique n'a pas encore relu les achats : on réessaie au battement suivant.
            guard shop.allows(.pro) else {
                insideBefore = nil
                return
            }
            if !dismissedThisPass(now) { begin(sound: false) }
            return
        }
        if inside, !before {
            if !active, shop.allows(.pro) { begin(sound: false) }
        } else if !inside, before, active {
            // Pendant un réveil, c'est l'arrêt de l'alarme qui éteint.
            if waking { pendingEnd = true } else { end(byUser: false) }
        }
    }

    // MARK: Les sons pour dormir

    private var level: Float { Float(max(0, min(1, ambienceVolume))) }

    /// Lance le son choisi (ou relance sa minuterie d'arrêt s'il joue déjà). Fait partie de « Pro ».
    func playAmbience() {
        guard shop.require(.pro) else { return }
        startAmbience()
    }

    private func startAmbience() {
        guard let id = ambienceID else { return }
        SoundBox.shared.fadeIn(id, to: level, over: 3)
        // Le fichier manque ou le son ne part pas : on n'annonce rien.
        guard SoundBox.shared.isPlaying(id) else { return }
        playingID = id
        fadingOut = false
        armSleepTimer()
    }

    func stopAmbience() {
        guard let id = playingID else { return }
        SoundBox.shared.stop(id, fade: 2)
        clearAmbience()
    }

    private func armSleepTimer() {
        if sleepTimerMinutes > 0 {
            ambienceEndsAt = Date().addingTimeInterval(Double(sleepTimerMinutes) * 60)
        } else {
            ambienceEndsAt = nil
        }
    }

    private func clearAmbience() {
        playingID = nil
        fadingOut = false
        ambienceEndsAt = nil
    }

    /// La minuterie d'arrêt : le son baisse sur la dernière minute, puis s'arrête.
    private func tickAmbience(_ now: Date) {
        guard let id = playingID, let end = ambienceEndsAt else { return }
        let left: TimeInterval = end.timeIntervalSince(now)
        if left <= 0 {
            SoundBox.shared.stop(id)
            clearAmbience()
        } else if left <= 60, !fadingOut {
            fadingOut = true
            SoundBox.shared.stop(id, fade: left)
        }
    }

    // MARK: Le réveil progressif

    private func tickWake(_ now: Date) {
        if let target = wakeTarget, now >= target {
            // L'heure est passée : l'alarme sonne. On reste au plein jour jusqu'à `alarmStopped()`.
            showWake(1)
            if now.timeIntervalSince(target) > NightDesk.wakeGrace { alarmStopped() }
            return
        }
        guard active, gentleWake, let next = alarm else {
            cancelWake()
            return
        }
        let lead: TimeInterval = next.timeIntervalSince(now)
        guard lead > 0, lead <= NightDesk.wakeLead else {
            cancelWake()
            return
        }
        if !waking {
            waking = true
            // Le son pour dormir s'efface.
            if let id = playingID {
                SoundBox.shared.stop(id, fade: 30)
                clearAmbience()
            }
        }
        wakeTarget = next
        showWake(1 - lead / NightDesk.wakeLead)
        // Les trois dernières minutes : des oiseaux montent doucement (et sont arrivés avant que l'alarme sonne).
        if lead <= NightDesk.birdsLead, lead > 10, !birdsOn {
            birdsOn = true
            let rise: TimeInterval = min(120, lead - 5)
            SoundBox.shared.fadeIn(NightDesk.birds, to: 0.5, over: rise)
        }
    }

    /// Montre le réveil à ce point d'avancement (de 0 à 1) : la lumière de la pièce et celle de l'écran.
    private func showWake(_ progress: Double) {
        let p: Double = max(0, min(1, progress))
        // Courbe douce : départ et arrivée sans à-coup.
        let eased: Double = p * p * (3 - 2 * p)
        wakeLevel = CGFloat(eased)
        stage.light.wake = Float(eased)
        guard foreground, fadeTimer == nil, let original = originalBrightness, let screen = dimmedScreen else { return }
        screen.brightness = nightBrightness(original)
    }

    /// Oublie le réveil : la lumière revient à ce que le reste décide, les oiseaux se taisent.
    private func clearWake() {
        if waking { waking = false }
        wakeTarget = nil
        wakeLevel = 0
        stage.light.wake = nil
        if birdsOn {
            birdsOn = false
            SoundBox.shared.stop(NightDesk.birds, fade: 2)
        }
    }

    /// Le réveil n'a plus lieu (alarme retirée ou repoussée, réglage coupé) : retour à la nuit.
    private func cancelWake() {
        guard waking || wakeTarget != nil else { return }
        clearWake()
        guard active, foreground, let original = originalBrightness, let screen = dimmedScreen else { return }
        fadeBrightness(on: screen, to: nightBrightness(original), release: false)
    }

    // MARK: La luminosité de l'écran

    /// L'écran de la scène au premier plan (à défaut, celui de la première scène de l'app).
    private func currentScreen() -> UIScreen? {
        var fallback: UIScreen?
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            guard windowScene.session.role == .windowApplication else { continue }
            if windowScene.activationState == .foregroundActive { return windowScene.screen }
            if fallback == nil { fallback = windowScene.screen }
        }
        return fallback
    }

    /// La luminosité de nuit : le minimum (jamais plus que la luminosité d'origine), puis elle remonte avec le réveil.
    private func nightBrightness(_ original: CGFloat) -> CGFloat {
        let low: CGFloat = min(NightDesk.minimumBrightness, original)
        return low + (original - low) * wakeLevel
    }

    /// Baisse l'écran si le mode nuit le demande, en mémorisant d'abord la luminosité du moment.
    private func dimBrightness() {
        guard active, dimScreen, foreground, originalBrightness == nil else { return }
        recoverBrightness()
        guard let screen = currentScreen() else { return }
        var original: CGFloat = screen.brightness
        // On rallume pendant que la luminosité remontait : la vraie valeur d'origine est celle où elle allait.
        if fadeTimer != nil, fadeIsRelease { original = fadeTo }
        originalBrightness = original
        dimmedScreen = screen
        store.set(Double(original), forKey: Keys.screen)
        fadeBrightness(on: screen, to: nightBrightness(original), release: false)
    }

    /// Rend la luminosité d'origine. `animated` : en douceur (sinon tout de suite : l'app s'en va).
    private func releaseBrightness(animated: Bool) {
        guard let original = originalBrightness else { return }
        originalBrightness = nil
        store.removeObject(forKey: Keys.screen)
        let held: UIScreen? = dimmedScreen ?? currentScreen()
        dimmedScreen = nil
        guard let screen = held else {
            stopFade()
            return
        }
        if animated, foreground {
            fadeBrightness(on: screen, to: original, release: true)
        } else {
            stopFade()
            screen.brightness = original
        }
    }

    /// L'app est morte la dernière fois avec l'écran baissé : on rend la luminosité qu'elle avait mémorisée.
    private func recoverBrightness() {
        guard originalBrightness == nil, let saved = store.object(forKey: Keys.screen) as? Double else { return }
        guard let screen = currentScreen() else { return }
        store.removeObject(forKey: Keys.screen)
        // Si l'écran n'est plus au minimum, le système (ou l'utilisateur) l'a déjà remonté.
        if screen.brightness <= NightDesk.minimumBrightness + 0.02 { screen.brightness = CGFloat(saved) }
    }

    /// Amène la luminosité à `target` par petits pas, sur une seconde.
    private func fadeBrightness(on screen: UIScreen, to target: CGFloat, release: Bool) {
        stopFade()
        let from: CGFloat = screen.brightness
        guard abs(from - target) > 0.004 else {
            screen.brightness = target
            return
        }
        fadeScreen = screen
        fadeFrom = from
        fadeTo = target
        fadeStart = CACurrentMediaTime()
        fadeLength = 1
        fadeIsRelease = release
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in self?.stepFade() }
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }

    private func stepFade() {
        guard let screen = fadeScreen else {
            stopFade()
            return
        }
        let elapsed: CFTimeInterval = CACurrentMediaTime() - fadeStart
        let k: Double = max(0, min(1, elapsed / fadeLength))
        let eased: Double = k * k * (3 - 2 * k)
        screen.brightness = fadeFrom + (fadeTo - fadeFrom) * CGFloat(eased)
        if k >= 1 { stopFade() }
    }

    /// Termine tout de suite le fondu en cours, à sa valeur d'arrivée.
    private func finishFade() {
        guard fadeTimer != nil, let screen = fadeScreen else { return }
        screen.brightness = fadeTo
        stopFade()
    }

    private func stopFade() {
        fadeTimer?.invalidate()
        fadeTimer = nil
        fadeScreen = nil
        fadeIsRelease = false
    }
}

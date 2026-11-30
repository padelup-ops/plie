import AudioToolbox
import CoreHaptics
import UIKit
import simd

// MARK: - Le toucher : vibrations fines et grondement continu

/// Un grondement continu dans la main pendant que l'ingrédient glisse : plus il va vite, plus ça vibre,
/// et c'est plus sec sur une poêle encore sèche. Fait avec Core Haptics (le moteur de vibration de l'iPhone).
final class Rumble {
    private var engine: CHHapticEngine?
    private var player: CHHapticAdvancedPatternPlayer?
    private var strength: Float = -1
    private var wanted = false

    private var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    func start() {
        wanted = true
        guard supported, engine == nil else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            // Après une interruption (appel, autre app), le moteur s'arrête : on repart de zéro au prochain réglage.
            engine.stoppedHandler = { [weak self] _ in
                DispatchQueue.main.async { self?.forget() }
            }
            engine.resetHandler = { [weak self] in
                DispatchQueue.main.async { self?.forget() }
            }
            try engine.start()
            let event = CHHapticEvent(eventType: .hapticContinuous,
                                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)],
                                      relativeTime: 0, duration: 30)
            let player = try engine.makeAdvancedPlayer(with: CHHapticPattern(events: [event], parameters: []))
            player.loopEnabled = true
            try player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0, relativeTime: 0)],
                                      atTime: CHHapticTimeImmediate)
            try player.start(atTime: CHHapticTimeImmediate)
            self.engine = engine
            self.player = player
            strength = 0
        } catch {
            forget()
        }
    }

    /// Force de 0 à 1, et « sec » de 0 (doux, sur le beurre fondu) à 1 (sec, sur la poêle nue).
    func set(_ value: Double, dry: Double) {
        if wanted, engine == nil { start() }
        guard let player else { return }
        let next = Float(max(0, min(1, value)))
        if abs(next - strength) < 0.015 { return }
        strength = next
        try? player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: next, relativeTime: 0),
                                    CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(dry * 0.5 - 0.1), relativeTime: 0)],
                                   atTime: CHHapticTimeImmediate)
    }

    func stop() {
        wanted = false
        try? player?.stop(atTime: CHHapticTimeImmediate)
        engine?.stop()
        forget()
    }

    private func forget() {
        player = nil
        engine = nil
        strength = -1
    }
}

/// Ce qui tourne tant qu'un écran de jeu est affiché : le capteur, les ambiances sonores, le grondement, l'écran qui
/// ne se met pas en veille et qui ne pivote pas.
///
/// Quand on passe d'une poêle à la suivante, le nouvel écran arrive avant que l'ancien ne parte. On compte donc les
/// écrans présents : rien ne s'arrête tant qu'il en reste un (sinon l'ancien couperait le son du nouveau).
enum Session {
    static let sensor = TiltSensor()
    static let rumble = Rumble()
    /// L'inclinaison donnée au doigt : elle ne sert que sur un appareil sans capteur.
    static var touch: (x: Double, y: Double)?
    private static var screens = 0

    /// L'inclinaison voulue par le joueur en ce moment (lue par la boucle d'affichage).
    static func tilt() -> (x: Double, y: Double) { sensor.available ? sensor.value : (touch ?? (0, 0)) }

    static func enter() {
        screens += 1
        UIApplication.shared.isIdleTimerDisabled = true
        screenChanged()
        AppDelegate.hold(sensor.orientation)
        sensor.start()
        Sound.startLoops()
        rumble.start()
    }

    static func leave() {
        screens = max(0, screens - 1)
        guard screens == 0 else { return }
        UIApplication.shared.isIdleTimerDisabled = false
        AppDelegate.release()
        sensor.stop()
        Sound.stopLoops()
        rumble.stop()
        touch = nil
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    /// Dans quel sens l'écran est affiché en ce moment.
    static func interfaceOrientation() -> UIInterfaceOrientation {
        activeScene()?.interfaceOrientation ?? .portrait
    }

    // MARK: Le sens du capteur sur l'écran intérieur de l'iPhone Duo
    //
    // Partout ailleurs, le sens annoncé par l'écran suffit pour lire l'inclinaison. Sur le grand écran intérieur
    // du Duo, non : essayé sur un vrai Duo, le beurre partait de travers dès qu'on tournait le téléphone.
    // On ne demande donc plus rien au système. Tenu incliné, l'appareil garde son image à l'endroit : le bas de
    // l'image est du côté où tire la pesanteur. On le relit à chaque changement d'écran et tant qu'on ne joue pas ;
    // pendant une partie le sens ne bouge plus (pencher la poêle ne doit pas passer pour un demi-tour).
    // Si l'appareil est à plat et qu'on ne sait rien, le joueur penche une fois vers la droite (voir `AimCard`).

    private static let aimStore = "tiltQuarterInner"
    private static let wideStore = "tiltQuarterInnerWide"
    private static let biasStore = "tiltQuarterInnerBias"
    private static var aimSkipped = false
    /// Est-on sur l'écran intérieur du Duo, avec un capteur ?
    private static var inner = false
    /// L'image est-elle plus large que haute en ce moment ?
    private static var wide = false
    /// 1 si l'axe z du capteur sort de l'écran qu'on regarde, -1 s'il y entre (le capteur peut être posé dos à l'écran).
    private static var facing = 1.0
    /// Le capteur vient de démarrer : on regarde la pesanteur dès la première mesure.
    private static var firstLook = false
    private static var pending: Int?
    private static var pendingSince = Date()
    private static var quietUntil = Date.distantPast
    private static var wasIdle = true
    /// Ce que la pesanteur disait quand la carte de réglage s'est ouverte, avant le geste du joueur.
    private static var restLook: Int?

    /// Est-on sur l'écran intérieur du Duo ? Un iPhone dont le petit côté dépasse 600 points : aucun autre n'y arrive.
    private static func onInnerDisplay(_ scene: UIWindowScene?) -> Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone, let scene else { return false }
        let screen = scene.screen.bounds.size
        let window = scene.windows.first?.bounds.size ?? .zero
        return max(min(screen.width, screen.height), min(window.width, window.height)) >= 600
    }

    private static func wrap(_ quarter: Int) -> Int { (quarter % 4 + 4) % 4 }

    /// Ce que la pesanteur dit du sens de l'image en ce moment, si l'appareil est assez incliné (`minimum`).
    private static func look(minimum: Double) -> Int? {
        guard let g = sensor.gravityNow else { return nil }
        if abs(g.z) > 0.25 { facing = g.z < 0 ? 1 : -1 }
        return TiltSensor.quarter(bottomAlong: g, facing: facing, minimum: minimum)
    }

    /// La même lecture, corrigée de l'écart appris quand le joueur a fait le réglage à la main : son geste a
    /// toujours le dernier mot sur ce que l'on croit lire dans la pesanteur.
    private static func seen(minimum: Double) -> Int? {
        look(minimum: minimum).map { wrap($0 + UserDefaults.standard.integer(forKey: biasStore)) }
    }

    /// Le sens retenu la dernière fois, s'il vaut encore : l'image doit être couchée ou debout comme alors.
    private static func remembered() -> Int? {
        guard let saved = UserDefaults.standard.object(forKey: aimStore) as? Int,
              UserDefaults.standard.bool(forKey: wideStore) == wide else { return nil }
        return saved
    }

    private static func adopt(_ quarter: Int) {
        sensor.quarter = quarter
        UserDefaults.standard.set(quarter, forKey: aimStore)
        UserDefaults.standard.set(wide, forKey: wideStore)
        pending = nil
        if Aim.shared.asking { quietUntil = Date() }
        Aim.shared.asking = false
    }

    /// L'écran a changé (taille, sens, Duo ouvert ou fermé) : on reprend la lecture du capteur qui lui correspond.
    static func screenChanged() {
        let scene = activeScene()
        sensor.orientation = scene?.interfaceOrientation ?? .portrait
        let aim = Aim.shared
        inner = onInnerDisplay(scene) && sensor.available
        pending = nil
        if Shot.route == "aim" {
            // Capture d'écran : la carte de réglage s'affiche sur n'importe quel écran, pour la vérifier.
            aim.offered = true
            aim.asking = true
            return
        }
        guard inner else {
            sensor.quarter = nil
            aim.offered = false
            aim.asking = false
            return
        }
        aim.offered = true
        let size = scene?.windows.first?.bounds.size ?? scene?.screen.bounds.size ?? .zero
        wide = size.width > size.height
        // Si l'image vient de tourner, l'appareil est incliné et la pesanteur montre déjà le nouveau bas.
        if let quarter = seen(minimum: 0.34) {
            adopt(quarter)
        } else if sensor.gravityNow == nil {
            // Le capteur n'a encore rien mesuré : on regardera à sa première mesure, avant de demander quoi que ce soit.
            sensor.quarter = remembered()
            firstLook = true
        } else if let saved = remembered() {
            sensor.quarter = saved
        } else {
            sensor.quarter = nil
            aim.asking = !aimSkipped
        }
    }

    /// À appeler régulièrement tant qu'un écran de jeu est affiché. `idle` : aucune partie n'est en cours.
    static func watch(idle: Bool) {
        guard inner else {
            // Ailleurs, un demi-tour de l'écran ne change pas sa taille : il faut le guetter.
            if interfaceOrientation() != sensor.orientation { screenChanged() }
            return
        }
        guard sensor.gravityNow != nil else { return }
        // Une partie vient de finir : la main est peut-être encore penchée, on la laisse revenir.
        if idle, !wasIdle { quietUntil = max(quietUntil, Date().addingTimeInterval(2.5)) }
        wasIdle = idle
        if firstLook {
            firstLook = false
            if let quarter = seen(minimum: 0.34) {
                adopt(quarter)
            } else if sensor.quarter == nil {
                Aim.shared.asking = !aimSkipped
            }
            return
        }
        // Hors partie, si l'appareil est franchement incliné et que le bas n'est pas où on le croyait, c'est que
        // l'image a tourné sans prévenir (un demi-tour ne change pas la taille de l'écran).
        guard idle, Date() > quietUntil, let quarter = seen(minimum: 0.5), quarter != sensor.quarter else {
            pending = nil
            return
        }
        if pending != quarter {
            pending = quarter
            pendingSince = Date()
        } else if Date().timeIntervalSince(pendingSince) > 0.8 {
            adopt(quarter)
        }
    }

    /// La carte de réglage s'ouvre : on note ce que dit la pesanteur avant que le joueur ne penche.
    static func aimStarted() {
        restLook = look(minimum: 0.34)
        quietUntil = Date().addingTimeInterval(600)
    }

    /// Le joueur vient de pencher vers la droite : `quarter` est la bonne lecture pour l'image telle qu'elle est.
    static func aimed(_ quarter: Int) {
        // Si la pesanteur disait autre chose avant son geste, on retient l'écart : c'est lui qui a raison.
        if let restLook { UserDefaults.standard.set(wrap(quarter - restLook), forKey: biasStore) }
        adopt(quarter)
        // Il est encore penché : on laisse sa main revenir avant de relire la pesanteur.
        quietUntil = Date().addingTimeInterval(3)
    }

    /// Le joueur demande à refaire le réglage.
    static func askAim() {
        Aim.shared.asking = true
    }

    /// « Plus tard » : on ne redemande pas avant le prochain lancement.
    static func skipAim() {
        aimSkipped = true
        quietUntil = Date()
        Aim.shared.asking = false
    }

    /// Pour comprendre un sens faux sur un vrai appareil : ce que le jeu sait, en une ligne
    /// (quarts de tour retenus, sens annoncé par le système, côté du capteur, pesanteur, mesure brute).
    static func aimReport() -> String {
        func short(_ v: Double) -> String { String(Int((v * 100).rounded())) }
        let g = sensor.gravityNow ?? SIMD3<Double>(0, 0, 0)
        let raw = sensor.raw
        let quarter = sensor.quarter.map { String($0) } ?? "-"
        let bias = UserDefaults.standard.integer(forKey: biasStore)
        return "q\(quarter) b\(bias) w\(wide ? 1 : 0) o\(sensor.orientation.rawValue) f\(Int(facing)) g \(short(g.x)) \(short(g.y)) \(short(g.z)) r \(short(raw.x)) \(short(raw.y))"
    }
}

enum Haptics {
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let light = UIImpactFeedbackGenerator(style: .light)

    static func tap() { light.impactOccurred() }

    /// Un choc contre le rebord ou un obstacle : sec s'il est fort, sourd s'il est léger.
    static func bump(_ strength: Double) {
        if strength > 1.4 { heavy.impactOccurred(intensity: 1) }
        else if strength > 0.8 { rigid.impactOccurred(intensity: CGFloat(min(1, 0.5 + strength / 2.4))) }
        else { soft.impactOccurred(intensity: CGFloat(min(1, 0.45 + strength / 1.6))) }
    }

    /// Un quart de poêle nappé de plus.
    static func step() { rigid.impactOccurred(intensity: 0.7) }

    /// Le chocolat fige ou se décolle.
    static func snap() { heavy.impactOccurred(intensity: 0.9) }

    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }

    /// La grande vibration du téléphone : la poêle est entièrement nappée.
    static func buzz() { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
}

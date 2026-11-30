import AudioToolbox
import CoreHaptics
import UIKit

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
    // du Duo, il ne dit pas comment le capteur est posé : le joueur penche une fois vers la droite (voir `AimCard`)
    // et on retient la réponse pour ce sens de l'écran. Les autres sens s'en déduisent, et se corrigent de la même façon.

    private static let aimStore = "tiltQuarters"
    private static var aimKey = ""
    private static var aimSkipped = false

    /// Est-on sur l'écran intérieur du Duo ? Un iPhone dont le petit côté dépasse 600 points : aucun autre n'y arrive.
    private static func onInnerDisplay(_ scene: UIWindowScene?) -> Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone, let scene else { return false }
        let screen = scene.screen.bounds.size
        let window = scene.windows.first?.bounds.size ?? .zero
        return max(min(screen.width, screen.height), min(window.width, window.height)) >= 600
    }

    /// L'écran a changé (taille, sens, Duo ouvert ou fermé) : on reprend la lecture du capteur qui lui correspond.
    static func screenChanged() {
        let scene = activeScene()
        let orientation = scene?.interfaceOrientation ?? .portrait
        sensor.orientation = orientation
        let aim = Aim.shared
        // `-shot aim` : la carte de réglage s'affiche sur n'importe quel écran, pour la vérifier en capture.
        guard (onInnerDisplay(scene) && sensor.available) || Shot.route == "aim" else {
            sensor.quarter = nil
            aimKey = ""
            aim.offered = false
            aim.asking = false
            return
        }
        aimKey = "inner/\(orientation.rawValue)"
        aim.offered = true
        let saved = UserDefaults.standard.dictionary(forKey: aimStore) as? [String: Int] ?? [:]
        if let quarter = saved[aimKey] {
            sensor.quarter = quarter
            aim.asking = false
        } else if let other = saved.first(where: { $0.key.hasPrefix("inner/") }),
                  let raw = Int(other.key.dropFirst(6)), let known = UIInterfaceOrientation(rawValue: raw) {
            // Déjà réglé dans un autre sens : l'écart entre le sens annoncé et le vrai sens reste le même.
            let gap = other.value - TiltSensor.quarters(for: known)
            sensor.quarter = ((TiltSensor.quarters(for: orientation) + gap) % 4 + 4) % 4
            aim.asking = false
        } else {
            sensor.quarter = nil
            aim.asking = !aimSkipped
        }
    }

    /// Le joueur vient de pencher vers la droite : `quarter` est la bonne lecture pour ce sens de l'écran.
    static func aimed(_ quarter: Int) {
        sensor.quarter = quarter
        if !aimKey.isEmpty {
            var saved = UserDefaults.standard.dictionary(forKey: aimStore) as? [String: Int] ?? [:]
            saved[aimKey] = quarter
            UserDefaults.standard.set(saved, forKey: aimStore)
        }
        Aim.shared.asking = false
    }

    /// Le joueur demande à refaire le réglage.
    static func askAim() {
        Aim.shared.asking = true
    }

    /// « Plus tard » : on ne redemande pas avant le prochain lancement.
    static func skipAim() {
        aimSkipped = true
        Aim.shared.asking = false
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

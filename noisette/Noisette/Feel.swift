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

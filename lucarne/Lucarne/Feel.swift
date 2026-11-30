import AudioToolbox
import UIKit

// MARK: - Le toucher

enum Haptics {
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let light = UIImpactFeedbackGenerator(style: .light)

    static func tap() { light.impactOccurred() }

    /// Un glissement du doigt : le ballon part.
    static func push() { soft.impactOccurred(intensity: 0.7) }

    /// Le ballon décolle, retombe, ou cogne un obstacle.
    static func bump() { rigid.impactOccurred(intensity: 0.6) }

    /// Un adversaire a touché le ballon.
    static func hit() { heavy.impactOccurred(intensity: 1) }

    /// Une esquive de justesse.
    static func dodge() { rigid.impactOccurred(intensity: 1) }

    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }

    static func failure() { UINotificationFeedbackGenerator().notificationOccurred(.error) }

    /// La grande vibration du téléphone : but !
    static func buzz() { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
}

import UIKit

/// Ce que le jeu fait sentir dans la main : une touche, un tir, un navire coulé.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    static func play(_ kind: String) {
        switch kind {
        case "select":
            selection.selectionChanged()
        case "place":
            medium.impactOccurred()
        case "fire":
            rigid.impactOccurred(intensity: 0.8)
        case "miss":
            light.impactOccurred()
        case "hit":
            heavy.impactOccurred()
        case "sunk":
            heavy.impactOccurred(intensity: 1.0)
            notification.notificationOccurred(.warning)
        case "win":
            notification.notificationOccurred(.success)
        case "lose":
            notification.notificationOccurred(.error)
        case "error":
            light.impactOccurred(intensity: 0.6)
        default:
            break
        }
    }
}

import SwiftUI
import UIKit

// Ce que l'on sent sous le doigt : un appui, une réussite.

enum Feel {
    static var silent = false
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func prepare() {
        soft.prepare()
        rigid.prepare()
    }

    static func press(_ strength: Double = 0.7) { if !silent { soft.impactOccurred(intensity: strength) } }
    static func tick() { if !silent { rigid.impactOccurred(intensity: 0.5) } }
    static func success() { if !silent { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
}

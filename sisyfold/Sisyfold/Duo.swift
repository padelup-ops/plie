import SwiftUI
import UIKit

// Ce qui est propre à l'iPhone Duo (iOS 27.1) : l'angle de sa charnière. Tout est entouré de `#if DUO_SDK` :
// sans ce drapeau (Xcode plus ancien), l'app compile quand même et se joue au doigt, comme sur un iPhone ordinaire.

/// Ce que dit la charnière : son angle en degrés (180 = à plat) et si l'appareil est refermé.
struct HingeReading: Equatable {
    var degrees: Double
    var closed: Bool
}

private struct HingeReader: ViewModifier {
    let action: (HingeReading?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                if let hinge = context.hinge {
                    action(HingeReading(degrees: hinge.angle.degrees, closed: hinge.status == .closed))
                } else {
                    action(nil)
                }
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
    /// Appelé à chaque mouvement de la charnière de l'iPhone Duo ; `nil` si l'appareil n'en a pas.
    func onHinge(_ action: @escaping (HingeReading?) -> Void) -> some View {
        modifier(HingeReader(action: action))
    }
}

enum Duo {
    /// L'écran d'un iPhone Duo, ouvert ou fermé : un téléphone dont l'écran est bien plus trapu que les autres.
    static func fits(_ size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return UIDevice.current.userInterfaceIdiom == .phone && short >= 430 && long / short < 1.75
    }
}

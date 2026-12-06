import SwiftUI

// MARK: - Support iPhone Duo
//
// Tout le code qui appelle les API de l'iPhone Duo (iOS 27.1) est entouré de `#if DUO_SDK`.
// Ce drapeau est activé dans les réglages du projet (Build Settings > Swift Compiler - Custom Flags).
// Il faut Xcode 27.1 ou plus récent pour compiler avec.

// MARK: - Charnière

/// Transmet l'angle de la charnière en degrés (180 = à plat), ou nil si l'appareil n'en a pas.
struct HingeAngleReader: ViewModifier {
    let action: (Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, newContext in
                action(newContext.hinge?.angle.degrees)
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
    /// Appelé à chaque mouvement de la charnière de l'iPhone Duo.
    func onHinge(_ action: @escaping (Double?) -> Void) -> some View {
        modifier(HingeAngleReader(action: action))
    }
}

// MARK: - Écran extérieur pendant la capture caméra

/// Affiche `outer` sur l'écran extérieur du Duo ouvert, pendant que la caméra tourne.
/// C'est le seul moyen prévu par iOS 27.1 pour utiliser l'écran extérieur quand le Duo est ouvert :
/// il est pensé pour montrer quelque chose à la personne filmée, ce qui est exactement le cas ici.
struct OuterScreenAccessory<Outer: View>: ViewModifier {
    @Binding var isEnabled: Bool
    let onAvailabilityChange: (Bool) -> Void
    let outer: () -> Outer

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content
                .sceneAccessory {
                    CameraCaptureAccessory(isEnabled: $isEnabled) {
                        outer()
                    }
                    .onAvailabilityChange { available in
                        onAvailabilityChange(available)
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
    func outerScreen<Outer: View>(isEnabled: Binding<Bool>,
                                  onAvailabilityChange: @escaping (Bool) -> Void,
                                  @ViewBuilder content: @escaping () -> Outer) -> some View {
        modifier(OuterScreenAccessory(isEnabled: isEnabled,
                                      onAvailabilityChange: onAvailabilityChange,
                                      outer: content))
    }
}

// MARK: - Postures

/// Les trois postures possibles de l'iPhone Duo.
enum Posture: Equatable {
    case single   // téléphone classique ou Duo fermé
    case tabletop // à moitié plié, posé comme un ordinateur portable
    case open     // Duo grand ouvert (écrans dos à dos)

    /// Déduit la posture depuis l'angle de la charnière et la taille de la fenêtre.
    /// - nil angle ou angle < 40° → .single
    /// - angle 40°..<150° et height > width → .tabletop
    /// - sinon → .open
    static func from(angle: Double?, size: CGSize) -> Posture {
        guard let angle else { return .single }
        if angle < 40 { return .single }
        if angle < 150 && size.height > size.width { return .tabletop }
        return .open
    }
}
import SwiftUI

// Ce qui est propre à l'iPhone Duo (iOS 27.1) : l'angle de la charnière, et l'écran extérieur quand le téléphone
// est ouvert. Tout est entouré de `#if DUO_SDK` : sans ce drapeau (Xcode plus ancien), l'appli compile quand même
// et se comporte comme sur un iPhone ordinaire.

/// Transmet l'angle de la charnière en degrés (180 = à plat), ou nil si l'appareil n'en a pas.
private struct HingeReader: ViewModifier {
    let action: (Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                action(context.hinge?.angle.degrees)
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Montre `outer` sur l'écran extérieur du Duo ouvert pendant que la caméra tourne : la personne filmée se voit.
/// C'est l'usage que le système prévoit pour cet écran ; il s'éteint dès que la caméra s'arrête.
private struct OuterScreen<Outer: View>: ViewModifier {
    @Binding var isEnabled: Bool
    let onAvailabilityChange: (Bool) -> Void
    let outer: () -> Outer

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.sceneAccessory {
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
    /// Appelé à chaque mouvement de la charnière de l'iPhone Duo.
    func onHingeAngle(_ action: @escaping (Double?) -> Void) -> some View {
        modifier(HingeReader(action: action))
    }

    func outerScreen<Outer: View>(isEnabled: Binding<Bool>, onAvailabilityChange: @escaping (Bool) -> Void,
                                  @ViewBuilder content: @escaping () -> Outer) -> some View {
        modifier(OuterScreen(isEnabled: isEnabled, onAvailabilityChange: onAvailabilityChange, outer: content))
    }
}

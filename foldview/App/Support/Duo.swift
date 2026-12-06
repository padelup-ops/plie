import SwiftUI

// MARK: - L'iPhone Duo
//
// Le code qui appelle les API de l'iPhone Duo (iOS 27.1) est entouré de `#if DUO_SDK`. Le drapeau est activé dans
// project.yml ; il faut Xcode 27.1 ou plus récent. Avec un Xcode plus ancien, retire DUO_SDK : l'app compile et marche
// partout, sans la lecture de la charnière.

/// La charnière du Duo : son angle en degrés (180 = ouvert à plat, 90 = en équerre), ou `nil` sur un appareil sans charnière.
struct HingeReader: ViewModifier {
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

extension View {
    func onHinge(_ action: @escaping (Double?) -> Void) -> some View { modifier(HingeReader(action: action)) }
}

/// Le réglage de la pliure : l'app décide d'après la charnière, ou l'utilisateur impose les deux moitiés (si
/// l'iPhone ne donne pas son angle) ou une seule vitre.
enum FoldMode: String, CaseIterable {
    case auto, on, off
}

/// Comment l'appareil est posé.
enum Posture: Equatable {
    /// Un écran d'un seul tenant : iPhone ordinaire, ou iPhone Duo fermé ou grand ouvert, sur un support.
    case single
    /// iPhone Duo à moitié plié, posé comme un ordinateur portable : la moitié basse est couchée sur le bureau et sert
    /// de support, la moitié haute est la fenêtre.
    case stand
    /// iPhone Duo à moitié plié, debout comme un livre ouvert : la pliure est verticale.
    case book
    /// iPhone Duo fermé : on est sur le petit écran extérieur. L'effet se joue à l'intérieur ; ici, on invite à ouvrir.
    case cover

    /// Entre ces deux angles de charnière, on considère l'appareil « à moitié plié ».
    static let halfFolded: ClosedRange<Double> = 40...150
    /// En dessous, il est fermé.
    static let closed: Double = 30

    /// `size` : la taille de la fenêtre de l'app. `duo` : l'appareil a une charnière (on l'a déjà vue).
    /// Pour les captures : le simulateur présente l'écran intérieur en large ; on y impose quand même les deux moitiés.
    static var forcedStand = false

    static func from(hinge: Double?, size: CGSize, duo: Bool, mode: FoldMode = .auto) -> Posture {
        if forcedStand, let hinge, halfFolded.contains(hinge) { return .stand }
        if mode == .on {
            // Réglage « toujours deux moitiés » : seul l'écran extérieur y échappe.
            if let hinge { return hinge < closed ? .cover : .stand }
            let narrow = min(size.width, size.height) / max(1, max(size.width, size.height)) < 0.6
            return duo && narrow ? .cover : .stand
        }
        if mode == .off, let hinge, hinge >= closed { return .single }
        guard let hinge else {
            // Fermé, la charnière peut ne plus rien dire : l'écran extérieur se reconnaît à sa forme, bien plus
            // allongée que celle de l'écran intérieur.
            let narrow = min(size.width, size.height) / max(1, max(size.width, size.height)) < 0.6
            return duo && narrow ? .cover : .single
        }
        if hinge < closed { return .cover }
        guard halfFolded.contains(hinge) else { return .single }
        return size.width > size.height ? .book : .stand
    }
}

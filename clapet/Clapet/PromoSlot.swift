import SwiftUI

// MARK: - La place des annonces sur l'accueil
//
// Une seule carte à la fois, fermée d'une croix : d'abord RetroFold, notre console de poche pour le Duo, puis
// Foldboard. Les deux restent dans les Réglages (« Aussi pour ton Duo »).

enum RetroFoldPromoRule {
    static let key = "retrofoldPromoHidden"
    static let appURL = URL(string: "https://apps.apple.com/app/id6836120890")!
    static var shouldShow: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func hide() { UserDefaults.standard.set(true, forKey: key) }
}

enum PromoSlot {
    case foldboard, retrofold

    static var current: PromoSlot? {
        // RetroFold d'abord (la nouveauté), puis Foldboard pour ceux qui ne l'ont pas encore fermée.
        if RetroFoldPromoRule.shouldShow { return .retrofold }
        if FoldboardPromoRule.shouldShow { return .foldboard }
        return nil
    }
    static var shouldShow: Bool { current != nil }
    static var url: URL { current == .retrofold ? RetroFoldPromoRule.appURL : FoldboardPromoRule.url }
    static func hide() {
        switch current {
        case .foldboard?: FoldboardPromoRule.hide()
        case .retrofold?: RetroFoldPromoRule.hide()
        case nil: break
        }
    }
    /// Le titre court (thème Minimal).
    static var title: Text {
        switch current {
        case .retrofold?: return Text("New: RetroFold")
        default: return FoldboardPromoRule.pack ? Text("Duo Pack: Foldboard Pro for €1.99") : Text("New: Foldboard")
        }
    }
}

struct PromoSlotCard: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        if PromoSlot.current == .retrofold {
            RetroFoldPromo(onOpen: onOpen, onHide: onHide)
        } else {
            FoldboardPromo(onOpen: onOpen, onHide: onHide)
        }
    }
}

struct RetroFoldPromo: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "gamecontroller.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New: RetroFold")
                        .font(.headline)
                    Text("Our 90s pocket console for the Duo: pick a cartridge on the cover, unfold, play. The screen above the fold, the buttons below. 12 games.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            Button(action: onOpen) {
                Label { Text("See RetroFold") } icon: { Image(systemName: "arrow.up.right") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.dfAccent)
            .foregroundStyle(Color.dfOnAccent)
        }
    }
}

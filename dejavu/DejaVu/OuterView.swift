import SwiftUI

// MARK: - L'écran extérieur de l'iPhone Duo

/// Ce que voit la personne filmée quand le Duo est ouvert : son reflet d'il y a quelques secondes, en plein écran,
/// et une étiquette lisible de loin. Aucune commande : l'écran extérieur ne fait qu'afficher.
struct OuterView: View {
    let session: Session

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
            ReplayView(replay: session.replay, mirrored: session.mirrored, fill: true)
            if session.replay.mode == .delayed && session.replay.warmup > 0 {
                WarmupOverlay(seconds: session.replay.warmup, numberSize: 150)
            }
            // Lisible de loin : des chiffres de compteur sur un cartouche sombre, le voyant devant.
            HStack(spacing: 12) {
                Circle()
                    .fill(Tint.signal)
                    .frame(width: 12, height: 12)
                Text(label)
                    .font(Face.digits(30, weight: .semibold))
                    .foregroundStyle(Tint.text)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.66)))
            .padding(18)
        }
        .ignoresSafeArea()
    }

    private var label: String {
        switch session.replay.mode {
        case .delayed:
            return "−\(Int(session.replay.delay)) s"
        case .loop:
            return T("RALENTI", "SLOW-MO") + " ×" + rateText(session.replay.rate)
        case .frozen:
            return session.wheelShowing ? offsetText(session.replay.frozenOffset) : "PAUSE"
        }
    }
}

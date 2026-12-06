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
            Text(label)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Tint.ink)
                .padding(.horizontal, 18)
                .frame(height: 50)
                .background(Capsule().fill(session.replay.mode == .frozen && !session.wheelShowing ? Tint.red : Tint.lime))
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

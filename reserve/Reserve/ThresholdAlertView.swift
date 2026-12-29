import ReserveEngine
import SwiftUI

/// Les seuils qu'un encaissement vient de faire passer.
struct ThresholdAlert: Identifiable {
    let gauges: [ThresholdGauge]
    let year: Int
    var id: [ThresholdGauge] { gauges }

    /// Nil si aucun seuil n'est passé. Le plus sérieux d'abord.
    init?(_ gauges: [ThresholdGauge], year: Int) {
        guard !gauges.isEmpty else { return nil }
        self.gauges = gauges.sorted { $0.level > $1.level }
        self.year = year
    }
}

/// Montré juste après l'encaissement qui passe un seuil. Dit la règle générale, sans conseil personnalisé.
struct ThresholdAlertView: View {
    let alert: ThresholdAlert
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isShown = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(alert.gauges[0].level.color)
                    .padding(.top, 32)
                    .accessibilityHidden(true)
                ForEach(alert.gauges, id: \.self) { gauge in
                    VStack(spacing: 8) {
                        Text(title(gauge))
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("alerte-seuil")
                        Text("\(Fmt.euros(gauge.used)) sur \(Fmt.euros(gauge.limit)) en \(String(alert.year))")
                            .fontWeight(.medium)
                        Text(rule(gauge)).foregroundStyle(Theme.secondary)
                    }
                }
                Link("Vérifier sur autoentrepreneur.urssaf.fr", destination: Copy.urssaf).font(.subheadline).frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .frame(maxWidth: Theme.maxWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) {
            Button("Compris") { dismiss() }
                .buttonStyle(MainButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Theme.background)
        }
        .presentationDetents(alert.gauges.count > 1 || typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.warning, trigger: isShown)
        .onAppear { isShown = true }
    }

    private func title(_ gauge: ThresholdGauge) -> String {
        let scope = gauge.scope == .services ? " des services" : ""
        switch (gauge.kind, gauge.level) {
        case (.microCeiling, .reached), (.microCeiling, .raisedExceeded): return "Tu as atteint le plafond micro\(scope)"
        case (.microCeiling, _): return "Tu as passé 80 % du plafond micro\(scope)"
        case (.vatExemption, .raisedExceeded): return "Tu as dépassé le seuil majoré de TVA"
        case (.vatExemption, .reached): return "Tu as atteint le seuil de TVA"
        case (.vatExemption, _): return "Tu as passé 80 % du seuil de TVA"
        }
    }

    private func rule(_ gauge: ThresholdGauge) -> String {
        let left = "Il te reste \(Fmt.euros(gauge.remaining)) avant le seuil. "
        switch (gauge.kind, gauge.level) {
        case (.microCeiling, let level):
            return (level == .near ? left : "") + "On quitte le régime micro après deux années de suite au-dessus."
        case (.vatExemption, .raisedExceeded):
            return "En général, la TVA s'applique dès le jour du dépassement."
        case (.vatExemption, let level):
            return (level == .near ? left : "")
                + "En général, la TVA s'applique au 1er janvier qui suit le dépassement, ou tout de suite au-dessus de \(Fmt.euros(gauge.raisedLimit ?? gauge.limit))."
        }
    }
}

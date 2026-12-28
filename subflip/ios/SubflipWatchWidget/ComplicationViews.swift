// Ce que les complications dessinent. Compilé aussi dans l'app de la montre, qui les montre dans les captures.

import SwiftUI
import WidgetKit

/// Le prochain paiement sur le cadran. Les complications, comme les widgets, font partie de Subflip Pro.
struct ComplicationView: View {
    let data: WidgetData
    let today: Int
    let month: Int
    let family: WidgetFamily

    var body: some View {
        let state = data.state(today: today)
        let next = state == .ready ? data.next(today, count: 1).first : nil
        switch family {
        case .accessoryRectangular: rectangular(state, next)
        case .accessoryInline: Text(line(state, next))
        default: round(state, next)
        }
    }

    /// Une phrase d'une ligne.
    private func line(_ state: WidgetData.State, _ next: Payment?) -> String {
        guard let next = next else { return note(state) }
        return "\(next.name) \(next.price), \(data.when(next, today))"
    }

    private func note(_ state: WidgetData.State) -> String {
        switch state {
        case .setup: return french ? "Ouvrez Subflip" : "Open Subflip"
        case .locked: return data.text("lock")
        case .stale: return data.text("stale")
        case .ready: return data.text(data.empty ? "empty" : "none")
        }
    }

    /// Le rond : la pièce, et un anneau qui se remplit à mesure que le paiement approche (un mois avant : vide).
    @ViewBuilder
    private func round(_ state: WidgetData.State, _ next: Payment?) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            if let next = next {
                GeometryReader { box in
                    let size = min(box.size.width, box.size.height)
                    ZStack {
                        Circle()
                            .trim(from: 0, to: max(0.03, 1 - CGFloat(min(30, next.day - today)) / 30))
                            .stroke(threadGreen, style: StrokeStyle(lineWidth: size * 0.085, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .padding(size * 0.05)
                            .widgetAccentable()
                        CoinView(payment: next, size: size * 0.68, onFace: true)
                    }
                    .frame(width: box.size.width, height: box.size.height)
                }
            } else {
                Image(systemName: state == .locked ? "lock.fill" : "circle.dashed")
                    .font(.system(size: 18, weight: .semibold))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(line(state, next))
    }

    @ViewBuilder
    private func rectangular(_ state: WidgetData.State, _ next: Payment?) -> some View {
        if let next = next {
            HStack(spacing: 8) {
                CoinView(payment: next, size: 36, onFace: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(next.name)
                        .font(.system(size: 16, weight: .semibold))
                        .widgetAccentable()
                    Text("\(next.price), \(data.when(next, today))")
                        .font(.system(size: 14))
                    Text("\(data.text("left")) \(data.amount(today: today, month: month))")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Label("Subflip", systemImage: state == .locked ? "lock.fill" : "calendar")
                    .font(.system(size: 15, weight: .semibold))
                    .widgetAccentable()
                Text(note(state))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

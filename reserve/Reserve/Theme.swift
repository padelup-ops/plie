import ReserveEngine
import SwiftUI

/// Deux couleurs portent tout le sens de l'app : l'indigo pour ce qui est mis de côté, le vert pour ce qui est vraiment à toi.
enum Theme {
    static let accent = Color("AccentColor")
    static let yours = accent
    static let aside = Color(light: 0x3B4CB8, dark: 0xA9B8FF)
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x06281C)
    static let background = Color("LaunchBackground")
    static let card = Color(light: 0xFFFFFF, dark: 0x19201E)
    static let track = Color(light: 0xE1E7E4, dark: 0x2B3532)
    static let secondary = Color(light: 0x55605C, dark: 0xA5B1AC)
    static let near = Color(light: 0x8F5200, dark: 0xF5B75C)
    static let reached = Color(light: 0xB3261E, dark: 0xFF9A90)

    static let maxWidth: CGFloat = 620
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

extension ThresholdGauge.Level {
    var color: Color {
        switch self {
        case .calm: return Theme.yours
        case .near: return Theme.near
        case .reached, .raisedExceeded: return Theme.reached
        }
    }
}

/// Un gros montant. Suit la taille de texte choisie sur l'iPhone et rétrécit plutôt que de se couper.
struct BigAmount: View {
    let amount: Money
    let color: Color
    @ScaledMetric private var size: CGFloat

    init(_ amount: Money, size: CGFloat, color: Color) {
        self.amount = amount
        self.color = color
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    var body: some View {
        Text(Fmt.euros(amount))
            .font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.35)
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }
}

/// La barre de partage : la part mise de côté, puis celle qui reste.
struct SplitBar: View {
    let split: Split
    var height: CGFloat = 22

    private var share: Double {
        split.amount > .zero ? Double(split.setAside.cents) / Double(split.amount.cents) : 0
    }

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = share > 0 ? 4 : 0
            HStack(spacing: gap) {
                if share > 0 {
                    RoundedRectangle(cornerRadius: 6).fill(Theme.aside)
                        .frame(width: max(8, (geometry.size.width - gap) * share))
                }
                RoundedRectangle(cornerRadius: 6).fill(split.amount > .zero ? Theme.yours : Theme.track)
            }
        }
        .frame(height: height)
        .animation(.snappy, value: share)
        .accessibilityHidden(true)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Un intitulé à gauche, une valeur à droite ; l'un sous l'autre quand le texte est agrandi.
struct ValueRow<Label: View>: View {
    let value: String
    var bold = false
    @ViewBuilder let label: Label
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            label.frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .monospacedDigit()
                .fontWeight(bold ? .semibold : .regular)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Le détail d'un partage, ligne par ligne.
struct Breakdown: View {
    let split: Split
    let engine: Engine
    /// L'encaissement en cours de saisie : ajoute les taux. Nil pour un total, qui peut en mélanger plusieurs.
    var receipt: Receipt?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("Cotisations sociales", split.contributions,
                note: receipt.map { Fmt.percent(engine.contributionRate(for: $0.activity, on: $0.day)) + (engine.isAcreActive(on: $0.day) ? ", ACRE comprise" : "") })
            row("Formation professionnelle (CFP)", split.training,
                note: receipt.map { Fmt.percent(engine.trainingRate(for: $0.activity, on: $0.day)) })
            if split.consularTax > .zero || consularRate != nil {
                row("Taxe de chambre consulaire", split.consularTax, note: consularRate.map { Fmt.percent($0) })
            }
            if engine.profile.paysIncomeTaxAtSource {
                row("Impôt (versement libératoire)", split.incomeTax,
                    note: receipt.map { Fmt.percent(engine.incomeTaxRate(for: $0.activity, on: $0.day)) })
            }
        }
        .font(.subheadline)
    }

    private var consularRate: Rate? { receipt.flatMap { engine.consularRate(for: $0.activity, on: $0.day) } }

    private func row(_ title: String, _ amount: Money, note: String?) -> some View {
        ValueRow(value: Fmt.euros(amount)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let note { Text(note).font(.caption).foregroundStyle(Theme.secondary) }
            }
        }
    }
}

/// L'intitulé d'un groupe de lignes, plus lisible que le gris du système.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary).textCase(nil)
    }
}

struct Disclaimer: View {
    var body: some View {
        Text(Copy.disclaimer)
            .font(.footnote)
            .foregroundStyle(Theme.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Le bouton principal, large et en bas de l'écran.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: Theme.maxWidth, minHeight: 54)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

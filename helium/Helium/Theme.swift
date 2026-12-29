import SwiftUI

// Les couleurs et les pièces communes : fond blanc cassé, boutons ronds gris clair, noir pour l'action.

enum Look {
    static let paper = Color(white: 0.992)
    static let button = Color(white: 0.949)
    static let ink = Color.black
    static let grey = Color(white: 0.45)
    static let hair = Color(white: 0.90)
}

struct RoundButton: View {
    var icon: String
    var label: String
    var size: CGFloat = 64
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.31, weight: .medium))
                .foregroundStyle(Look.ink)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .background(Circle().fill(Look.button))
                .contentShape(Circle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

/// Un bouton qui s'enfonce légèrement.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct BlackCapsule: ButtonStyle {
    var height: CGFloat = 64
    var width: CGFloat?
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 26)
            .frame(minWidth: width)
            .frame(height: height)
            .background(Capsule().fill(Look.ink))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// L'anneau d'une journée : une part par prise, colorée quand elle est prise.
struct DayRing: View {
    struct Slice: Identifiable, Equatable { var id: String; var color: Color; var filled: Bool }
    var slices: [Slice]
    var size: CGFloat
    var line: CGFloat

    init(_ doses: [Dose], hidden: Set<String> = [], size: CGFloat, line: CGFloat) {
        slices = doses.map { Slice(id: $0.id, color: $0.treatment.tint.ringColor, filled: $0.status == .taken && !hidden.contains($0.id)) }
        self.size = size
        self.line = line
    }

    var body: some View {
        let n = max(slices.count, 1)
        let step = 1.0 / Double(n)
        let gap = n == 1 ? 0 : min(step * 0.42, Double((line * 0.55 + (size > 40 ? 3.4 : 1.6)) / (.pi * (size - line))) + Double(line / (.pi * (size - line))))
        ZStack {
            if slices.isEmpty { Circle().stroke(Look.hair, style: StrokeStyle(lineWidth: line, dash: [line, line * 1.6])) }
            ForEach(Array(slices.enumerated()), id: \.element.id) { i, s in
                let a = Double(i) * step + gap / 2, b = Double(i + 1) * step - gap / 2
                Circle().trim(from: a, to: b).stroke(Color(white: 0.875), style: StrokeStyle(lineWidth: line, lineCap: .round))
                Circle().trim(from: a, to: s.filled ? b : a + 0.0001).stroke(s.color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .opacity(s.filled ? 1 : 0)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(line / 2)
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.4), value: slices)
        .accessibilityHidden(true)
    }
}

/// Une taille de caractère qui s'anime sans flou.
struct GrowingFont: ViewModifier, Animatable {
    var size: Double
    var animatableData: Double {
        get { size }
        set { size = newValue }
    }
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .semibold)).tracking(-size * 0.022)
    }
}

/// La pastille imprimée sur le sachet.
struct PouchBadge: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color(white: 0.36))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 31)
            .background(
                Capsule()
                    .fill(Color(white: 0.905).shadow(.inner(color: .black.opacity(0.20), radius: 1.6, y: 1.2)))
                    .shadow(color: .white, radius: 0.4, y: 1.2)
            )
    }
}

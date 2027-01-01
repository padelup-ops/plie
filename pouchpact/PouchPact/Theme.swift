import SwiftUI

// Les couleurs et les pièces communes, reprises d'Hélium : fond blanc cassé, boutons ronds gris clair, noir pour l'action.

enum Look {
    static let paper = Color(white: 0.992)
    static let button = Color(white: 0.949)
    static let ink = Color.black
    static let grey = Color(white: 0.45)
    static let hair = Color(white: 0.90)
    static let faint = Color(white: 0.62)
    /// Le galon du porte-monnaie : 0 tissu clair, 1 cuir.
    static let trim = 1.0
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
        Face(configuration: configuration, height: height, width: width)
    }

    /// Une vue à part : elle seule sait si le bouton est actif.
    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        var height: CGFloat
        var width: CGFloat?
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 26)
                .frame(minWidth: width)
                .frame(height: height)
                .background(Capsule().fill(enabled ? Look.ink : Color(white: 0.78)))
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.spring(duration: 0.25), value: configuration.isPressed)
        }
    }
}

/// La pastille en creux, comme imprimée.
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

/// L'anneau de la semaine : une part par jour, noire quand le jour a été tenu.
struct WeekRing: View {
    /// Du plus ancien au plus récent ; nil : avant le départ.
    var days: [Bool?]
    var size: CGFloat
    var line: CGFloat

    var body: some View {
        let n = max(days.count, 1)
        let step = 1.0 / Double(n)
        let gap = min(step * 0.42, Double((line * 1.55 + 3.4) / (.pi * (size - line))))
        ZStack {
            ForEach(Array(days.enumerated()), id: \.offset) { i, kept in
                let a = Double(i) * step + gap / 2, b = Double(i + 1) * step - gap / 2
                Circle().trim(from: a, to: b)
                    .stroke(kept == true ? Look.ink : Color(white: kept == nil ? 0.90 : 0.80), style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Le rond d'un jour dans la semaine : plein et coché quand il a été tenu, le nombre de sachets sinon.
struct DayDot: View {
    var line: DayLine?
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            if let line {
                if line.onPlan {
                    Circle().fill(Look.ink)
                    if line.used == 0 {
                        Image(systemName: "checkmark").font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(.white)
                    } else {
                        Text("\(line.used)").font(.system(size: size * 0.40, weight: .semibold)).foregroundStyle(.white)
                    }
                } else {
                    Circle().strokeBorder(Color(white: 0.42), lineWidth: 1.4)
                    Text("\(line.used)").font(.system(size: size * 0.40, weight: .medium)).foregroundStyle(Look.ink)
                }
            } else {
                Circle().strokeBorder(Look.hair, style: StrokeStyle(lineWidth: 1.4, dash: [3, 3]))
            }
        }
        .frame(width: size, height: size)
    }
}

/// Une ligne grise à toucher, avec sa flèche (comme « Traitements » dans Hélium).
struct GreyRow: View {
    var title: String
    var detail: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 17, weight: .medium))
                Spacer(minLength: 8)
                Text(detail).font(.system(size: 17)).foregroundStyle(Look.grey).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.7))
            }
            .foregroundStyle(Look.ink)
            .padding(.horizontal, 20).frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
        }
        .buttonStyle(Press())
    }
}

/// Un choix à cocher : un cadre fin, noir quand il est choisi.
struct ChoiceCard<Content: View>: View {
    var chosen: Bool
    var action: () -> Void
    @ViewBuilder var content: Content
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                content
                Spacer(minLength: 0)
                ZStack {
                    if chosen {
                        Circle().fill(Look.ink)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    } else {
                        Circle().strokeBorder(Color(white: 0.72), lineWidth: 1.4)
                    }
                }
                .frame(width: 26, height: 26)
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(chosen ? Look.button : Look.paper))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(chosen ? Look.ink : Look.hair, lineWidth: chosen ? 1.6 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Moins, un nombre, plus : les deux boutons ronds d'Hélium autour d'une grande valeur.
struct BigStepper: View {
    var text: String
    var caption: String
    var minus: () -> Void
    var plus: () -> Void
    var canMinus = true
    var canPlus = true
    var body: some View {
        HStack(spacing: 0) {
            RoundButton(icon: "minus", label: "Less", action: minus).disabled(!canMinus).opacity(canMinus ? 1 : 0.35)
            VStack(spacing: 2) {
                Text(text)
                    .font(.system(size: 64, weight: .semibold)).tracking(-2).monospacedDigit()
                    .foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text(caption).font(.system(size: 17)).foregroundStyle(Look.grey)
            }
            .frame(maxWidth: .infinity)
            RoundButton(icon: "plus", label: "More", action: plus).disabled(!canPlus).opacity(canPlus ? 1 : 0.35)
        }
        .accessibilityElement(children: .contain)
    }
}

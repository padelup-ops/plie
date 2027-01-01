import SwiftUI
import UIKit

// L'allure de Tacot vient de la route : le verdict est un panneau, le nom de la voiture est écrit sur une plaque.

extension Color {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Theme {
    static let ground = Color.dyn(0xEEF1F4, 0x0E1216)
    static let card = Color.dyn(0xFFFFFF, 0x1A2027)
    static let ink = Color.dyn(0x12181F, 0xEEF2F5)
    static let soft = Color.dyn(0x55616D, 0x9FABB7)
    static let line = Color.dyn(0xD5DBE1, 0x2C343D)
    static let blue = Color.dyn(0x1B4F9C, 0x7AAEF7)
    static let red = Color.dyn(0xBE1E2D, 0xFF7A7A)
    static let amber = Color.dyn(0x8A5A00, 0xFFC94A)
    static let green = Color.dyn(0x1C7446, 0x62CE95)
    static let radius: CGFloat = 16

    static func color(_ level: Level) -> Color {
        switch level {
        case .alert: return red
        case .caution: return amber
        case .info: return blue
        case .good: return green
        }
    }
    static func icon(_ level: Level) -> String {
        switch level {
        case .alert: return "exclamationmark.octagon.fill"
        case .caution: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        case .good: return "checkmark.circle.fill"
        }
    }
    static func word(_ level: Level) -> String {
        switch level {
        case .alert: return tr("Alerte")
        case .caution: return tr("À vérifier")
        case .info: return tr("À savoir")
        case .good: return tr("Bon signe")
        }
    }
}

extension Font {
    /// Le lettrage des panneaux : étroit et gras.
    static func sign(_ style: Font.TextStyle) -> Font { .system(style, design: .default).weight(.heavy).width(.condensed) }
}

struct Octagon: Shape {
    func path(in r: CGRect) -> Path {
        let c = 0.2929
        var p = Path()
        let points = [(c, 0), (1 - c, 0), (1, c), (1, 1 - c), (1 - c, 1), (c, 1), (0, 1 - c), (0, c)]
        for (i, q) in points.enumerated() {
            let at = CGPoint(x: r.minX + r.width * q.0, y: r.minY + r.height * q.1)
            if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
        }
        p.closeSubpath()
        return p
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let a = CGPoint(x: r.midX, y: r.minY), b = CGPoint(x: r.maxX, y: r.maxY), c = CGPoint(x: r.minX, y: r.maxY)
        let round = r.width * 0.09
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addArc(tangent1End: c, tangent2End: a, radius: round)
        p.addArc(tangent1End: a, tangent2End: b, radius: round)
        p.addArc(tangent1End: b, tangent2End: c, radius: round)
        p.closeSubpath()
        return p
    }
}

/// Le verdict, en panneau. Les couleurs sont celles de la route : elles ne changent pas la nuit.
struct RoadSign: View {
    let verdict: Verdict
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            switch verdict {
            case .stop:
                Octagon().fill(Color(UIColor(hex: 0xC4202E)))
                Octagon().stroke(.white, lineWidth: size * 0.045).padding(size * 0.06)
                Text("STOP").font(.system(size: size * 0.31, weight: .heavy).width(.condensed)).foregroundStyle(.white)
            case .careful:
                Triangle().fill(Color(UIColor(hex: 0xC4202E))).frame(width: size, height: size * 0.88)
                Triangle().fill(.white).frame(width: size * 0.7, height: size * 0.61).offset(y: size * 0.045)
                Text("!").font(.system(size: size * 0.46, weight: .black)).foregroundStyle(Color(UIColor(hex: 0x12181F))).offset(y: size * 0.09)
            case .fine:
                Circle().fill(Color(UIColor(hex: 0x1B4F9C)))
                Circle().stroke(.white, lineWidth: size * 0.045).padding(size * 0.055)
                Image(systemName: "checkmark").font(.system(size: size * 0.4, weight: .black)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Le nom de la voiture sur une plaque : bande bleue à gauche, année à droite.
struct Plate: View {
    let name: String
    let year: Int?
    var large = false

    var body: some View {
        HStack(spacing: 0) {
            Color(UIColor(hex: 0x1B4F9C)).frame(width: large ? 14 : 9)
            Text(name.uppercased())
                .font(.sign(large ? .title2 : .headline))
                .foregroundStyle(Color(UIColor(hex: 0x12181F)))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, large ? 12 : 9).padding(.vertical, large ? 8 : 5)
            if let year {
                Text(String(year)).font(.sign(large ? .headline : .subheadline)).foregroundStyle(.white)
                    .padding(.horizontal, large ? 9 : 7).frame(maxHeight: .infinity)
                    .background(Color(UIColor(hex: 0x1B4F9C)))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: large ? 8 : 6))
        .overlay(RoundedRectangle(cornerRadius: large ? 8 : 6).stroke(Color(UIColor(hex: 0x12181F)), lineWidth: large ? 2 : 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(year.map { "\(name), \($0)" } ?? name)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius))
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.sign(.title3)).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10).accessibilityAddTraits(.isHeader)
    }
}

struct MainButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 52).padding(.horizontal, 12)
            .background(Color(UIColor(hex: 0x1B4F9C)), in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.85 : 1).scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
            .frame(maxWidth: .infinity, minHeight: 46).padding(.horizontal, 10)
            .background(Theme.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1).scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// Les cartes arrivent l'une après l'autre, une seule fois.
struct Arrive: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var here = Launch.screen != nil

    func body(content: Content) -> some View {
        content.opacity(here || calm ? 1 : 0).offset(y: here || calm ? 0 : 22)
            .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.82).delay(0.05 + Double(min(order, 7)) * 0.07)) { here = true } }
    }
}

import SwiftUI
import UIKit

// L'allure de l'appli : une page de manga. Des cases d'encre, du texte couleur papier, une seule marque vermillon.
// La couleur vient des effets, pas de l'interface.

enum Ink {
    static let ink = Color(red: 10 / 255, green: 11 / 255, blue: 16 / 255)
    static let ink2 = Color(red: 23 / 255, green: 26 / 255, blue: 38 / 255)
    static let paper = Color(red: 243 / 255, green: 239 / 255, blue: 230 / 255)
    static let dim = Color(red: 169 / 255, green: 174 / 255, blue: 194 / 255)
    static let rule = Color(red: 52 / 255, green: 58 / 255, blue: 80 / 255)
    static let hot = Color(red: 255 / 255, green: 61 / 255, blue: 46 / 255)

    /// La police des titres. Sa taille suit le réglage de taille du texte de l'appareil, jusqu'à une limite.
    static func display(_ size: CGFloat) -> Font { .custom(KiaiFont.name, size: size, relativeTo: .headline) }
    static func body(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight) }

    static func color(_ c: RGB) -> Color { Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
}

/// Un bouton en parallélogramme, penché comme une case de manga.
struct Slant: Shape {
    var lean: CGFloat = 14
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + lean, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - lean, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct CallToAction: ButtonStyle {
    var ghost = false
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Ink.display(compact ? 16 : 17))
            .foregroundStyle(ghost ? Ink.paper : Ink.ink)
            .padding(.vertical, compact ? 16 : 17)
            .padding(.horizontal, compact ? 24 : 30)
            .background {
                if ghost {
                    Slant().fill(Ink.paper)
                    Slant(lean: 13).fill(Ink.ink).padding(2)
                } else {
                    Slant().fill(Ink.paper)
                }
            }
            .contentShape(Slant())
            .offset(x: configuration.isPressed ? 1 : 0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Une étiquette cliquable de la barre du haut. `on` : enfoncée (son actif, panneau ouvert).
struct Chip: ButtonStyle {
    var on = false
    var alert = false
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Ink.body(small ? 13 : 14, .bold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(alert ? Color.white : (on ? Ink.ink : Ink.paper))
            .padding(.vertical, 11)
            .padding(.horizontal, small ? 10 : 12)
            .background(alert ? Ink.hot : (on ? Ink.paper : (configuration.isPressed ? Ink.ink2 : Ink.ink.opacity(0.8))))
            .overlay(Rectangle().strokeBorder(alert ? Ink.hot : Ink.paper, lineWidth: 2))
            .contentShape(Rectangle().inset(by: -4))
    }
}

/// Des éléments à la suite, qui passent à la ligne quand la place manque. Dans une ligne, ils sont centrés en hauteur.
struct Flow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let made = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? made.width, height: made.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let made = arrange(bounds.width, subviews)
        for (i, at) in made.places.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y), anchor: .topLeading, proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (places: [CGPoint], width: CGFloat, height: CGFloat) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var places = [CGPoint](repeating: .zero, count: sizes.count)
        var x: CGFloat = 0, y: CGFloat = 0, widest: CGFloat = 0
        var row: [Int] = []
        func close() {
            let tall = row.map { sizes[$0].height }.max() ?? 0
            for i in row { places[i].y = y + (tall - sizes[i].height) / 2 }
            y += tall
            row.removeAll()
        }
        for (i, s) in sizes.enumerated() {
            if !row.isEmpty, x + s.width > width { close(); y += lineSpacing; x = 0 }
            places[i].x = x
            row.append(i)
            x += s.width + spacing
            widest = max(widest, x - spacing)
        }
        close()
        return (places, widest, y)
    }
}

/// La trame de points des pages de manga, sur le fond des feuilles.
struct Dots: View {
    var body: some View {
        Canvas { g, size in
            let step: CGFloat = 9
            var path = Path()
            var y: CGFloat = 4.5
            while y < size.height {
                var x: CGFloat = 4.5
                while x < size.width {
                    path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                    x += step
                }
                y += step
            }
            g.fill(path, with: .color(Ink.paper.opacity(0.055)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Le dessin d'une technique dans la liste. Les images sont tracées une fois puis gardées.
struct Picto: View {
    let id: String
    private static var made: [String: UIImage] = [:]

    var body: some View {
        Image(uiImage: Picto.image(id))
            .resizable()
            .frame(width: 52, height: 52)
            .accessibilityHidden(true)
    }

    private static func image(_ id: String) -> UIImage {
        if let hit = made[id] { return hit }
        let image = Pictos.image(for: id, points: 52, scale: 3)
        made[id] = image
        return image
    }
}

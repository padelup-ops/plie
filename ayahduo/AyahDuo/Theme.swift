import SwiftUI

// Les couleurs, les lettres et les pièces communes. L'appli est pensée pour des enfants de 5 à 10 ans : de gros
// boutons, des formes rondes, des images plutôt que des phrases. Aucun visage, aucun personnage : une lune, des
// étoiles, des lanternes.

enum Look {
    /// Le fond de tous les jours : un papier chaud.
    static let paper = Color(red: 1.0, green: 0.972, blue: 0.925)
    static let card = Color.white
    /// L'encre : un bleu nuit.
    static let ink = Color(red: 0.086, green: 0.129, blue: 0.243)
    static let grey = Color(red: 0.42, green: 0.45, blue: 0.53)
    static let faint = Color(red: 0.72, green: 0.74, blue: 0.79)
    static let hair = Color(red: 0.93, green: 0.90, blue: 0.85)
    /// L'or des lanternes et des étoiles.
    static let gold = Color(red: 0.965, green: 0.725, blue: 0.231)
    static let goldDeep = Color(red: 0.85, green: 0.55, blue: 0.10)
    static let ember = Color(red: 0.941, green: 0.541, blue: 0.294)
    static let teal = Color(red: 0.165, green: 0.616, blue: 0.561)
    static let tealDeep = Color(red: 0.10, green: 0.46, blue: 0.42)
    static let rose = Color(red: 0.906, green: 0.435, blue: 0.478)
    /// Le ciel de nuit du Ramadan.
    static let night = Color(red: 0.075, green: 0.102, blue: 0.227)
    static let nightDeep = Color(red: 0.039, green: 0.055, blue: 0.141)
    static let dusk = Color(red: 0.227, green: 0.196, blue: 0.439)

    /// Les couleurs proposées pour l'emblème d'un enfant.
    static let tints: [Color] = [teal, ember, rose, Color(red: 0.42, green: 0.45, blue: 0.86), Color(red: 0.36, green: 0.66, blue: 0.33), goldDeep]
    /// Les emblèmes proposés : jamais un visage.
    static let emblems = ["moon.stars.fill", "star.fill", "sun.max.fill", "leaf.fill", "cloud.fill", "bird.fill", "fish.fill", "tortoise.fill", "hare.fill", "ladybug.fill", "paperplane.fill", "mountain.2.fill"]

    static func tint(_ i: Int) -> Color { tints[((i % tints.count) + tints.count) % tints.count] }
    static func emblem(_ i: Int) -> String { emblems[((i % emblems.count) + emblems.count) % emblems.count] }

    /// Les lettres de l'interface : rondes.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded) }
    /// Le Coran : Amiri Quran (licence SIL Open Font), embarquée dans l'appli.
    static func arabic(_ size: CGFloat) -> Font { .custom("AmiriQuran-Regular", size: size) }
}

// MARK: - Les boutons

/// Un gros bouton plein, avec son épaisseur : il s'enfonce quand on appuie.
struct Chunky: ButtonStyle {
    var color: Color = Look.teal
    var deep: Color?
    var height: CGFloat = 64
    var radius: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, color: color, deep: deep ?? color.opacity(0.55), height: height, radius: radius)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        var color: Color
        var deep: Color
        var height: CGFloat
        var radius: CGFloat
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let down = configuration.isPressed
            configuration.label
                .font(Look.font(20, .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 22)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(enabled ? color : Look.faint))
                .offset(y: down ? 4 : 0)
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(enabled ? deep : Look.faint.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.black.opacity(0.18)))
                        .offset(y: 5)
                )
                .padding(.bottom, 5)
                .contentShape(Rectangle())
                .animation(.spring(duration: 0.18), value: down)
        }
    }
}

/// Un bouton rond avec une image : écouter, recommencer, fermer.
struct RoundIcon: View {
    var icon: String
    var label: String
    var size: CGFloat = 64
    var color: Color = Look.card
    var ink: Color = Look.ink
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: size, height: size)
                .background(Circle().fill(color).shadow(color: Look.ink.opacity(0.10), radius: 6, y: 3))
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
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.22), value: configuration.isPressed)
    }
}

/// Un bouton discret, en lettres.
struct Quiet: ButtonStyle {
    var color: Color = Look.grey
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Look.font(16, .semibold))
            .foregroundStyle(color)
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// MARK: - Les pièces

/// Une carte blanche aux coins ronds.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    var color: Color = Look.card
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(color).shadow(color: Look.ink.opacity(0.06), radius: 10, y: 4))
    }
}

/// L'emblème d'un enfant : une image dans un rond de sa couleur.
struct EmblemView: View {
    var emblem: Int
    var tint: Int
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: Look.emblem(emblem))
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Look.tint(tint)))
            .accessibilityHidden(true)
    }
}

/// Celui qui accompagne : un cœur dans un rond doré.
struct CompanionBadge: View {
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: size * 0.44, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Look.gold))
            .accessibilityHidden(true)
    }
}

/// Une pastille : une image et quelques mots.
struct Pill: View {
    var icon: String
    var text: String
    var color: Color = Look.gold
    var ink: Color = Look.ink

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(color)
            Text(text).font(Look.font(15, .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(color.opacity(0.16)))
    }
}

/// Les sept derniers jours : un point plein quand l'enfant a pratiqué. Un jour vide reste simplement vide.
struct WeekDots: View {
    var days: [Bool]
    var color: Color = Look.teal
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: size * 0.5) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, on in
                Circle()
                    .fill(on ? color : Look.hair)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Des étoiles : celles gagnées en or, les autres en creux.
struct StarRow: View {
    var earned: Int
    var total: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                Image(systemName: i < earned ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < earned ? Look.gold : Look.faint)
            }
        }
        .accessibilityLabel(tr("\(earned) of \(total) stars", "\(earned) étoiles sur \(total)"))
    }
}

/// Le titre d'une section.
struct SectionTitle: View {
    var text: String
    var body: some View {
        Text(text)
            .font(Look.font(20, .bold))
            .foregroundStyle(Look.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

/// Une mise en page qui range ses pièces en lignes, de droite à gauche pour l'arabe, et passe à la ligne quand il faut.
struct Flow: Layout {
    var spacing: CGFloat = 10
    var rightToLeft = true

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(index: Int, size: CGSize)]] {
        var rows: [[(index: Int, size: CGSize)]] = [[]]
        var used: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let needed = (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            if used + needed > width, !rows[rows.count - 1].isEmpty {
                rows.append([])
                used = 0
            }
            used += (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            rows[rows.count - 1].append((i, size))
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let lines = rows(subviews, width: width)
        let height = lines.reduce(CGFloat(0)) { $0 + ($1.map(\.size.height).max() ?? 0) } + spacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in rows(subviews, width: bounds.width) {
            let height = line.map(\.size.height).max() ?? 0
            let total = line.reduce(CGFloat(0)) { $0 + $1.size.width } + spacing * CGFloat(max(0, line.count - 1))
            // Chaque ligne est centrée ; l'arabe se range en partant de la droite.
            var x = rightToLeft ? bounds.midX + total / 2 : bounds.midX - total / 2
            for item in line {
                if rightToLeft { x -= item.size.width }
                subviews[item.index].place(at: CGPoint(x: x, y: y + (height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                if rightToLeft { x -= spacing } else { x += item.size.width + spacing }
            }
            y += height + spacing
        }
    }
}

extension View {
    /// Le fond de tous les jours.
    func paper() -> some View { background(Look.paper.ignoresSafeArea()) }
}

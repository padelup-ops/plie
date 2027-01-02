import SwiftUI

// Les couleurs, les lettres et les pièces communes.
//
// Un monde de jeu : du blanc, des couleurs franches, de gros boutons en relief qui s'enfoncent quand on appuie, un
// chemin de leçons à parcourir, et deux lanternes pour compagnes (Mascot.swift), une grande et une petite, comme le
// parent et l'enfant. L'or est la lumière des lanternes : c'est la couleur de ce qu'on touche pour avancer, et de ce
// qui est su. La nuit est réservée au Ramadan.
//
// L'appli est pensée pour des enfants de 5 à 10 ans : de gros boutons, des images plutôt que des phrases.

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Une couleur du monde : sa face, son chant (le bord du dessous, plus sombre), sa version pâle, et ce qui s'écrit
/// dessus.
struct Hue: Equatable {
    var face: Color
    var edge: Color
    var soft: Color
    var ink: Color = .white

    static let gold = Hue(face: Look.gold, edge: Look.goldDeep, soft: Look.goldSoft, ink: Look.ink)
    static let sky = Hue(face: Look.sky, edge: Look.skyDeep, soft: Look.skySoft)
    static let mint = Hue(face: Look.mint, edge: Look.mintDeep, soft: Look.mintSoft)
    static let violet = Hue(face: Look.violet, edge: Look.violetDeep, soft: Look.violetSoft)
    static let coral = Hue(face: Look.coral, edge: Look.coralDeep, soft: Look.coralSoft)
    static let orange = Hue(face: Look.orange, edge: Look.orangeDeep, soft: Color(hex: 0xFFE9D2))
    static let pink = Hue(face: Look.pink, edge: Look.pinkDeep, soft: Color(hex: 0xFFE3F0))
    static let green = Hue(face: Look.green, edge: Look.greenDeep, soft: Look.greenSoft)
    /// Ce qui n'est pas encore ouvert.
    static let grey = Hue(face: Look.line, edge: Look.edge, soft: Look.snow, ink: Look.mute)
}

enum Look {
    // Le jour.
    static let white = Color.white
    /// Le fond calme de l'espace parent.
    static let snow = Color(hex: 0xF6F8FC)
    static let line = Color(hex: 0xE3E7F1)
    /// Le chant d'une pièce blanche.
    static let edge = Color(hex: 0xCBD2E2)
    static let ink = Color(hex: 0x1B2250)
    static let ash = Color(hex: 0x6F789A)
    static let mute = Color(hex: 0xA9B1C9)
    // Les couleurs.
    static let gold = Color(hex: 0xFFC629)
    static let goldDeep = Color(hex: 0xE5A300)
    static let goldSoft = Color(hex: 0xFFF1C2)
    /// Le reflet sur le verre d'une lanterne.
    static let glow = Color(hex: 0xFFE589)
    static let sky = Color(hex: 0x2E9BFF)
    static let skyDeep = Color(hex: 0x1A7ADB)
    static let skySoft = Color(hex: 0xE1F1FF)
    static let mint = Color(hex: 0x17C3A6)
    static let mintDeep = Color(hex: 0x0E9C85)
    static let mintSoft = Color(hex: 0xD8F6F0)
    static let violet = Color(hex: 0x7C5CFF)
    static let violetDeep = Color(hex: 0x5C3FE0)
    static let violetSoft = Color(hex: 0xECE7FF)
    static let coral = Color(hex: 0xFF5E57)
    static let coralDeep = Color(hex: 0xD93F39)
    static let coralSoft = Color(hex: 0xFFE4E2)
    static let orange = Color(hex: 0xFF9330)
    static let orangeDeep = Color(hex: 0xDE7410)
    static let pink = Color(hex: 0xFF6FB1)
    static let pinkDeep = Color(hex: 0xDE4C91)
    static let green = Color(hex: 0x2FC45A)
    static let greenDeep = Color(hex: 0x1F9F45)
    static let greenSoft = Color(hex: 0xDDF7E4)
    // La nuit du Ramadan.
    static let night = Color(hex: 0x141A4A)
    static let nightLift = Color(hex: 0x1D2665)
    static let nightLine = Color(hex: 0x2F3B8A)
    static let nightEdge = Color(hex: 0x10153F)
    static let nightText = Color(hex: 0xB4BDF2)
    static let nightMute = Color(hex: 0x7682C9)

    /// Les deux lanternes ont des yeux et un sourire. Pour des lanternes sans visage, mettre `false` : rien d'autre
    /// ne change.
    static let faces = true

    /// Les couleurs proposées pour l'emblème d'un enfant.
    static let tints: [Hue] = [.mint, .gold, .coral, .violet, .sky, .pink]
    /// Les emblèmes proposés : jamais un visage.
    static let emblems = ["moon.stars.fill", "star.fill", "sun.max.fill", "leaf.fill", "cloud.fill", "bird.fill", "fish.fill", "tortoise.fill", "hare.fill", "ladybug.fill", "paperplane.fill", "mountain.2.fill"]
    /// Les couleurs des sourates, le long du chemin.
    static let units: [Hue] = [.sky, .mint, .violet, .coral, .orange, .pink]

    private static func wrap(_ i: Int, _ n: Int) -> Int { ((i % n) + n) % n }
    static func hue(_ i: Int) -> Hue { tints[wrap(i, tints.count)] }
    static func tint(_ i: Int) -> Color { hue(i).face }
    /// Ce qui s'écrit sur la couleur d'un enfant.
    static func tintInk(_ i: Int) -> Color { hue(i).ink }
    static func emblem(_ i: Int) -> String { emblems[wrap(i, emblems.count)] }
    /// La couleur de la sourate qui est à ce rang du chemin.
    static func unit(_ i: Int) -> Hue { units[wrap(i, units.count)] }
    /// Des couleurs à la suite, pour une liste de puces ou des confettis.
    static func bright(_ i: Int) -> Color {
        let all = [sky, gold, coral, mint, violet, pink]
        return all[wrap(i, all.count)]
    }

    /// Les lettres de l'interface : Nunito, et Fredoka pour les titres (licence SIL Open Font), embarquées dans
    /// l'appli. Tout est écrit gras : c'est un monde pour des enfants.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin, .light, .regular: name = "Nunito-SemiBold"
        case .medium: name = "Nunito-Bold"
        case .semibold, .bold: name = "Nunito-ExtraBold"
        default: name = size >= 22 ? "Fredoka-SemiBold" : "Nunito-Black"
        }
        return .custom(name, fixedSize: size)
    }
    /// Un titre.
    static func display(_ size: CGFloat) -> Font { .custom("Fredoka-SemiBold", fixedSize: size) }
    /// Une étiquette en capitales (à écrire avec `.tracking(0.9)`).
    static func caps(_ size: CGFloat = 13) -> Font { .custom("Nunito-Black", fixedSize: size) }
    /// Le Coran : Amiri Quran (licence SIL Open Font), embarquée dans l'appli.
    static func arabic(_ size: CGFloat) -> Font { .custom("AmiriQuran-Regular", fixedSize: size) }
}

extension View {
    /// Le fond d'un écran, jusque sous l'heure et la barre du bas.
    func backdrop(_ color: Color = Look.white) -> some View {
        background(color.ignoresSafeArea())
    }
}

// MARK: - Les boutons

/// Le bouton du monde : une face de couleur sur son chant. Il s'enfonce quand on appuie. Ce qu'il porte s'écrit en
/// capitales.
struct Tile: ButtonStyle {
    enum Glaze {
        case gold, sky, green, coral, violet
        /// Blanc, cerné : le second choix.
        case white
        /// Sans face ni chant : une image ou des lettres seules.
        case ghost

        var face: Color {
            switch self {
            case .gold: return Look.gold
            case .sky: return Look.sky
            case .green: return Look.green
            case .coral: return Look.coral
            case .violet: return Look.violet
            case .white: return Look.white
            case .ghost: return .clear
            }
        }

        var edge: Color {
            switch self {
            case .gold: return Look.goldDeep
            case .sky: return Look.skyDeep
            case .green: return Look.greenDeep
            case .coral: return Look.coralDeep
            case .violet: return Look.violetDeep
            case .white: return Look.line
            case .ghost: return .clear
            }
        }

        var ink: Color {
            switch self {
            case .gold: return Look.ink
            case .white: return Look.sky
            case .ghost: return Look.mute
            default: return .white
            }
        }
    }

    var glaze: Glaze = .gold
    var height: CGFloat = 56
    var radius: CGFloat = 16
    /// Prend toute la largeur (sinon, celle de ce qu'il porte).
    var wide = true

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, glaze: glaze, height: height, radius: radius, wide: wide)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        var glaze: Glaze
        var height: CGFloat
        var radius: CGFloat
        var wide: Bool
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let down = configuration.isPressed, depth: CGFloat = glaze == .ghost ? 0 : 5
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .font(Look.caps(height >= 56 ? 16 : 15))
                .textCase(.uppercase)
                .tracking(0.9)
                .foregroundStyle(enabled ? glaze.ink : Look.mute)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 18)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: height)
                .background(shape.fill(enabled ? glaze.face : Look.line))
                .overlay { if glaze == .white { shape.strokeBorder(Look.line, lineWidth: 2) } }
                .offset(y: down ? depth - 1 : 0)
                .background(shape.fill(enabled ? glaze.edge : Look.edge).offset(y: depth))
                .padding(.bottom, depth)
                .opacity(glaze == .ghost && down ? 0.5 : 1)
                .contentShape(Rectangle())
                .animation(.spring(duration: 0.16), value: down)
        }
    }
}

/// Un bouton carré avec une image : écouter, recommencer, fermer.
struct IconTile: View {
    var icon: String
    var label: String
    var size: CGFloat = 56
    var glaze: Tile.Glaze = .white
    var action: () -> Void

    var body: some View {
        let depth: CGFloat = glaze == .ghost ? 0 : 4
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * (glaze == .ghost ? 0.44 : 0.38), weight: .heavy))
                .foregroundStyle(glaze.ink)
                .frame(width: size, height: size - depth)
                .background(shape.fill(glaze.face))
                .overlay { if glaze == .white { shape.strokeBorder(Look.line, lineWidth: 2) } }
                .background(shape.fill(glaze.edge).offset(y: depth))
                .padding(.bottom, depth)
                .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

/// Un bouton qui s'enfonce légèrement.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Un bouton discret : des lettres en capitales, sans fond.
struct Quiet: ButtonStyle {
    var color: Color = Look.sky
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Look.caps(15))
            .textCase(.uppercase)
            .tracking(0.9)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// MARK: - Les pièces

/// Une carte : blanche, cernée, avec son chant en dessous. Teintée, elle se passe de filet.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var color: Color = Look.white
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(color))
            .overlay { if color == Look.white { shape.strokeBorder(Look.line, lineWidth: 2) } }
            .background { if color == Look.white { shape.fill(Look.line).offset(y: 3) } }
            .padding(.bottom, color == Look.white ? 3 : 0)
    }
}

/// Le tableau où s'écrit un verset : une carte, ce qu'elle porte au milieu.
struct Board<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity)
            .background(shape.fill(Look.white))
            .overlay(shape.strokeBorder(Look.line, lineWidth: 2))
            .background(shape.fill(Look.line).offset(y: 3))
            .padding(.bottom, 3)
    }
}

/// Ce que dit une lanterne : une bulle cernée, avec sa pointe vers elle.
struct Speech<Content: View>: View {
    enum Tail { case leading, bottom, none }
    var tail: Tail = .leading
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(shape.fill(Look.white))
            .overlay(shape.strokeBorder(Look.line, lineWidth: 2))
            .overlay(alignment: tail == .bottom ? .bottom : .bottomLeading) {
                if tail != .none {
                    // La pointe : un carré tourné, dont la bulle cache la moitié.
                    Rectangle()
                        .fill(Look.white)
                        .frame(width: 12, height: 12)
                        .overlay(alignment: .bottomLeading) {
                            ZStack(alignment: .bottomLeading) {
                                Rectangle().fill(Look.line).frame(width: 12, height: 2)
                                Rectangle().fill(Look.line).frame(width: 2, height: 12)
                            }
                        }
                        .rotationEffect(.degrees(tail == .bottom ? -45 : 45))
                        .offset(x: tail == .bottom ? 0 : -5, y: tail == .bottom ? 5 : -22)
                }
            }
    }
}

/// Un nœud du chemin : un gros bouton rond sur son chant.
struct NodeFace: View {
    var hue: Hue
    var icon: String
    var size: CGFloat = 72

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.38, weight: .heavy))
            .foregroundStyle(hue.ink)
            .frame(width: size, height: size * 0.88)
            .background(Ellipse().fill(hue.face))
            .background(Ellipse().fill(hue.edge).offset(y: size * 0.11))
            .padding(.bottom, size * 0.11)
    }
}

/// L'emblème d'un enfant : une image sur un rond de sa couleur.
struct EmblemView: View {
    var emblem: Int
    var tint: Int
    var size: CGFloat = 44

    var body: some View {
        let hue = Look.hue(tint)
        Image(systemName: Look.emblem(emblem))
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(hue.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(hue.face))
            .background(Circle().fill(hue.edge).offset(y: size * 0.07))
            .padding(.bottom, size * 0.07)
            .accessibilityHidden(true)
    }
}

/// Celui qui accompagne : un cœur sur un rond corail.
struct CompanionBadge: View {
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: size * 0.40, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Look.coral))
            .background(Circle().fill(Look.coralDeep).offset(y: size * 0.07))
            .padding(.bottom, size * 0.07)
            .accessibilityHidden(true)
    }
}

/// Une étiquette : une image et quelques mots.
struct Pill: View {
    var icon: String
    var text: String
    var color: Color = Look.gold
    var ink: Color = Look.ink

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .heavy))
            Text(text.uppercased()).font(Look.caps(12)).tracking(0.7).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color))
    }
}

/// Un chiffre dans sa case de couleur : « Étoiles 5 ».
struct StatTile: View {
    var title: String
    var value: String
    var icon: String?
    var hue: Hue

    var body: some View {
        VStack(spacing: 0) {
            Text(title.uppercased())
                .font(Look.caps(12)).tracking(0.8)
                .foregroundStyle(hue.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .frame(height: 26)
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 18, weight: .heavy)) }
                Text(value).font(Look.font(21, .black)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(hue == .gold ? Look.goldDeep : hue.edge)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Look.white))
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(hue.face))
        .accessibilityElement(children: .combine)
    }
}

/// Les sept derniers jours : un rond plein quand l'enfant a pratiqué. Un jour vide reste simplement vide.
struct WeekDots: View {
    var days: [Bool]
    var color: Color = Look.gold
    var size: CGFloat = 16
    /// Les jours vides.
    var off: Color = Look.line

    var body: some View {
        HStack(spacing: size * 0.4) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, on in
                Circle().fill(on ? color : off).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Des étoiles : celles gagnées en or, les autres en gris.
struct StarRow: View {
    var earned: Int
    var total: Int
    var size: CGFloat = 14
    var off: Color = Look.line

    var body: some View {
        HStack(spacing: size * 0.14) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                Image(systemName: "star.fill")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < earned ? Look.gold : off)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("\(earned) of \(total) stars", "\(earned) étoiles sur \(total)"))
    }
}

/// Où l'on en est : une barre épaisse qui se remplit d'or.
struct ProgressTrack: View {
    /// De 0 à 1.
    var value: Double
    var color: Color = Look.gold
    var back: Color = Look.line

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.height, geo.size.width * min(1, max(0, value)))
            ZStack(alignment: .leading) {
                Capsule().fill(back)
                Capsule().fill(color)
                    .frame(width: width)
                    .overlay(alignment: .top) {
                        // Le reflet.
                        Capsule().fill(Color.white.opacity(0.4)).frame(height: 4).padding(.horizontal, 8).padding(.top, 4)
                    }
            }
        }
        .frame(height: 16)
        .animation(.spring(duration: 0.45), value: value)
        .accessibilityHidden(true)
    }
}

/// Le titre d'une section.
struct SectionTitle: View {
    var text: String
    var color: Color = Look.ink
    var body: some View {
        Text(text)
            .font(Look.display(22))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

/// Une petite étiquette en capitales, au-dessus d'un groupe.
struct Eyebrow: View {
    var text: String
    var color: Color = Look.ash
    var body: some View {
        Text(text.uppercased())
            .font(Look.caps(13))
            .tracking(1.0)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un filet.
struct Hairline: View {
    var color: Color = Look.line
    var body: some View { Rectangle().fill(color).frame(height: 2) }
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

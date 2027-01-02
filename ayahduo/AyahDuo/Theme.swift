import SwiftUI

// Les couleurs, les lettres et les pièces communes.
//
// Deux mondes. Celui de l'enfant est un champ cobalt semé de zellige, où l'on apprend sur une planche de bois (la
// louha des écoles coraniques) ; celui du parent est un plâtre clair et calme, où l'on lit et où l'on règle. Le safran
// est la lumière des lanternes : c'est la couleur de ce qu'on touche pour avancer.
//
// Aucun visage, aucun personnage : des carreaux, une planche, des lanternes. L'appli est pensée pour des enfants de
// 5 à 10 ans : de gros carreaux à toucher, des images plutôt que des phrases.

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum Look {
    // Le champ de l'enfant.
    static let cobalt = Color(hex: 0x1F45B5)
    static let cobaltDeep = Color(hex: 0x152F85)
    /// Les étoiles et les croix du zellige, ton sur ton.
    static let cobaltLift = Color(hex: 0x2450C2)
    static let cobaltLow = Color(hex: 0x1B3FA8)
    // La nuit du Ramadan.
    static let night = Color(hex: 0x0B1846)
    static let nightLift = Color(hex: 0x0F1F58)
    static let nightLow = Color(hex: 0x0A1640)
    /// Le verre éteint d'une lanterne.
    static let nightGlass = Color(hex: 0x33438F)
    // Les émaux.
    static let saffron = Color(hex: 0xF5B530)
    static let saffronDeep = Color(hex: 0xC4840F)
    /// Le verre d'une lanterne allumée.
    static let glow = Color(hex: 0xFFD66E)
    static let emerald = Color(hex: 0x1D8A5B)
    static let brick = Color(hex: 0xC9472F)
    // Le plâtre du parent.
    static let plaster = Color(hex: 0xF3F1EB)
    static let white = Color.white
    static let ink = Color(hex: 0x14172B)
    static let ash = Color(hex: 0x6A6F80)
    static let faint = Color(hex: 0xB9B5AA)
    static let line = Color(hex: 0xDDD9CE)
    /// Un carreau pas encore émaillé.
    static let biscuit = Color(hex: 0xE3DFD4)
    // La planche : le bois, l'argile blanche qui la couvre, l'encre de suie.
    static let wood = Color(hex: 0xCB8D4B)
    static let woodDeep = Color(hex: 0x9C632E)
    static let clay = Color(hex: 0xF8F0DC)
    static let soot = Color(hex: 0x2B1B12)

    /// Les émaux proposés pour l'emblème d'un enfant.
    static let tints: [Color] = [emerald, saffron, brick, Color(hex: 0x8E5BD9), Color(hex: 0x2BB3C0), Color(hex: 0xE9739A)]
    /// Les emblèmes proposés : jamais un visage.
    static let emblems = ["moon.stars.fill", "star.fill", "sun.max.fill", "leaf.fill", "cloud.fill", "bird.fill", "fish.fill", "tortoise.fill", "hare.fill", "ladybug.fill", "paperplane.fill", "mountain.2.fill"]

    private static func wrap(_ i: Int, _ n: Int) -> Int { ((i % n) + n) % n }
    static func tint(_ i: Int) -> Color { tints[wrap(i, tints.count)] }
    /// Ce qui s'écrit sur l'émail d'un enfant : de l'encre sur le safran, du blanc ailleurs.
    static func tintInk(_ i: Int) -> Color { wrap(i, tints.count) == 1 ? ink : white }
    static func emblem(_ i: Int) -> String { emblems[wrap(i, emblems.count)] }
    /// Les émaux d'une mosaïque, dans l'ordre où ils se posent.
    static func glaze(_ i: Int, onField: Bool = false) -> Color {
        let all = onField ? [saffron, white, glow, Color(hex: 0x8FD3B4)] : [cobalt, saffron, emerald, brick]
        return all[wrap(i, all.count)]
    }

    /// Les lettres de l'interface : Bricolage Grotesque (licence SIL Open Font), embarquée dans l'appli. Les titres
    /// prennent son dessin de grande taille, plus serré.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        let name: String
        switch weight {
        case .ultraLight, .thin, .light, .regular: name = "BricolageGrotesque-TextRegular"
        case .medium: name = "BricolageGrotesque-TextMedium"
        case .semibold: name = "BricolageGrotesque-TextSemiBold"
        case .heavy, .black: name = size >= 19 ? "BricolageGrotesque-Display" : "BricolageGrotesque-TextBold"
        default: name = size >= 24 ? "BricolageGrotesque-Display" : "BricolageGrotesque-TextBold"
        }
        return .custom(name, fixedSize: size)
    }
    /// Un titre.
    static func display(_ size: CGFloat) -> Font { .custom("BricolageGrotesque-Display", fixedSize: size) }
    /// Le Coran : Amiri Quran (licence SIL Open Font), embarquée dans l'appli.
    static func arabic(_ size: CGFloat) -> Font { .custom("AmiriQuran-Regular", fixedSize: size) }
}

// MARK: - Le zellige

/// Le khatam : l'étoile à huit branches du zellige, deux carrés croisés.
struct Khatam: Shape {
    /// Le rapport entre le creux et la pointe.
    static let inner: CGFloat = 0.76537

    static func points(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat) -> [CGPoint] {
        (0..<16).map { i in
            let a = CGFloat(i) * .pi / 8, r = i % 2 == 0 ? radius : radius * inner
            return CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
        }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addLines(Self.points(rect.midX, rect.midY, min(rect.width, rect.height) / 2))
        p.closeSubpath()
        return p
    }
}

/// Un semis de zellige : des étoiles à huit branches et, entre elles, des croix.
struct Zellige: View {
    enum Glaze {
        /// Le champ cobalt de l'enfant, ton sur ton.
        case field
        /// La nuit du Ramadan, ton sur ton.
        case night
        /// Les émaux en pleines couleurs : safran, blanc, cobalt, émeraude.
        case bright
    }

    var glaze: Glaze = .field
    /// Le nombre d'étoiles dans la largeur.
    var columns: CGFloat = 6
    /// Une étoile tombe au milieu de la largeur (sinon, entre deux).
    var centered = false

    /// La croix qui remplit l'espace entre quatre étoiles voisines.
    private static func cross(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat, _ scale: CGFloat) -> Path {
        let corners: [(CGFloat, CGFloat, CGFloat)] = [(-1, -1, 0), (-1, 1, 270), (1, 1, 180), (1, -1, 90)]
        var points: [CGPoint] = []
        for (sx, sy, start) in corners {
            for j in 0..<4 {
                let a = (start + CGFloat(j) * 22.5) * .pi / 180, r = j % 2 == 0 ? radius : radius * Khatam.inner
                points.append(CGPoint(x: cx + (sx * radius + r * cos(a)) * scale, y: cy + (sy * radius + r * sin(a)) * scale))
            }
        }
        var p = Path()
        p.addLines(points)
        p.closeSubpath()
        return p
    }

    private static func star(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat) -> Path {
        var p = Path()
        p.addLines(Khatam.points(cx, cy, radius))
        p.closeSubpath()
        return p
    }

    var body: some View {
        Canvas { context, size in
            let palette: (stars: [Color], crosses: [Color], grout: Color)
            switch glaze {
            case .field: palette = ([Look.cobaltLift], [Look.cobaltLow], Look.cobalt)
            case .night: palette = ([Look.nightLift], [Look.nightLow], Look.night)
            case .bright: palette = ([Look.saffron, Look.white], [Look.cobalt, Look.emerald], Look.plaster)
            }
            let stars = palette.stars, crosses = palette.crosses, grout = palette.grout
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(grout))
            let cell = max(24, size.width / max(1, columns)), radius = cell / 2
            // Un joint sépare les carreaux : chacun est posé un peu plus petit que sa place.
            let scale: CGFloat = 0.9
            let start = centered ? size.width / 2 - cell * (size.width / 2 / cell).rounded(.up) : 0
            let across = Int(size.width / cell) + 2, down = Int(size.height / cell) + 2
            for j in -1...down {
                for i in -1...across {
                    let cx = start + CGFloat(i) * cell, cy = CGFloat(j) * cell
                    context.fill(Self.star(cx, cy, radius * scale), with: .color(stars[abs(i + j) % stars.count]))
                    context.fill(Self.cross(cx + radius, cy + radius, radius, scale), with: .color(crosses[abs(i - j) % crosses.count]))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Le fond du parent, et de tout ce qui se lit : un plâtre clair.
    func plaster() -> some View { background(Look.plaster.ignoresSafeArea()) }
    /// Le fond de l'enfant : le champ cobalt et son zellige discret.
    func field() -> some View { background(Zellige(glaze: .field).ignoresSafeArea()) }
}

// MARK: - La planche

/// La silhouette d'une planche : un corps aux coins ronds, une poignée percée d'un trou pour la suspendre.
struct LawhShape: Shape {
    static let handle: CGFloat = 42

    func path(in rect: CGRect) -> Path {
        let body = Path(roundedRect: CGRect(x: rect.minX, y: rect.minY + Self.handle, width: rect.width, height: rect.height - Self.handle), cornerRadius: 26, style: .continuous)
        let grip = Path(roundedRect: CGRect(x: rect.midX - 54, y: rect.minY, width: 108, height: Self.handle + 26), cornerRadius: 16, style: .continuous)
        let hole = Path(ellipseIn: CGRect(x: rect.midX - 8, y: rect.minY + 11, width: 16, height: 16))
        return body.union(grip).subtracting(hole)
    }
}

/// La planche de bois sur laquelle on apprend (la louha) : une face d'argile claire, où l'on écrit à l'encre.
struct Lawh<Content: View>: View {
    /// L'épaisseur de la planche, dans la couleur du fond assombri.
    var shade: Color = Look.cobaltDeep
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity)
            .padding(EdgeInsets(top: LawhShape.handle + 13, leading: 13, bottom: 13, trailing: 13))
            .background {
                ZStack {
                    LawhShape().fill(shade).offset(y: 8)
                    LawhShape().fill(Look.wood)
                    // Le fil du bois.
                    GeometryReader { geo in
                        Path { p in
                            let h = geo.size.height, w = geo.size.width
                            p.move(to: CGPoint(x: 6, y: h * 0.32))
                            p.addQuadCurve(to: CGPoint(x: 7, y: h * 0.88), control: CGPoint(x: 3, y: h * 0.6))
                            p.move(to: CGPoint(x: w - 6, y: h * 0.27))
                            p.addQuadCurve(to: CGPoint(x: w - 7, y: h * 0.9), control: CGPoint(x: w - 3, y: h * 0.56))
                        }
                        .stroke(Look.woodDeep.opacity(0.55), lineWidth: 1.5)
                    }
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Look.clay)
                        .padding(EdgeInsets(top: LawhShape.handle + 13, leading: 13, bottom: 13, trailing: 13))
                }
            }
            .padding(.bottom, 8)
    }
}

// MARK: - Les carreaux à toucher

/// Un carreau émaillé : plat, avec son épaisseur en dessous. Il s'enfonce quand on appuie.
struct Tile: ButtonStyle {
    enum Glaze {
        case saffron, cobalt, ink, brick, emerald, white
        /// Un carreau de verre, pour le champ cobalt et la nuit.
        case ghost

        var face: Color {
            switch self {
            case .saffron: return Look.saffron
            case .cobalt: return Look.cobalt
            case .ink: return Look.ink
            case .brick: return Look.brick
            case .emerald: return Look.emerald
            case .white: return Look.white
            case .ghost: return Color.white.opacity(0.14)
            }
        }

        var edge: Color {
            switch self {
            case .saffron: return Look.saffronDeep
            case .cobalt: return Look.cobaltDeep
            case .ink: return .black
            case .brick: return Color(hex: 0x8F2D1B)
            case .emerald: return Color(hex: 0x125C3C)
            case .white: return Color(hex: 0xCFCABD)
            case .ghost: return .clear
            }
        }

        var ink: Color {
            switch self {
            case .saffron, .white: return Look.ink
            default: return .white
            }
        }
    }

    var glaze: Glaze = .saffron
    var height: CGFloat = 62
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
            let down = configuration.isPressed, depth: CGFloat = glaze == .ghost ? 0 : 6
            configuration.label
                .font(Look.font(height >= 58 ? 20 : 17, .heavy))
                .foregroundStyle(enabled ? glaze.ink : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 20)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(enabled ? glaze.face : Look.faint))
                .offset(y: down ? depth - 2 : 0)
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(enabled ? glaze.edge : Look.faint.opacity(0.6)).offset(y: depth))
                .padding(.bottom, depth)
                .opacity(glaze == .ghost && down ? 0.6 : 1)
                .contentShape(Rectangle())
                .animation(.spring(duration: 0.18), value: down)
        }
    }
}

/// Un petit carreau avec une image : écouter, recommencer, fermer.
struct IconTile: View {
    var icon: String
    var label: String
    var size: CGFloat = 64
    var glaze: Tile.Glaze = .white
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(glaze.ink)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(glaze.face))
                .overlay {
                    if glaze == .white {
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5)
                    }
                }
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
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.22), value: configuration.isPressed)
    }
}

/// Un bouton discret, en lettres.
struct Quiet: ButtonStyle {
    var color: Color = Look.ash
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Look.font(16, .bold))
            .foregroundStyle(color)
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// MARK: - Les pièces

/// Un panneau sur le plâtre : blanc, cerné d'un filet. Teinté, il se passe de filet.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var color: Color = Look.white
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(color))
            .overlay {
                if color == Look.white {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5)
                }
            }
    }
}

/// L'emblème d'un enfant : une image sur une étoile de son émail.
struct EmblemView: View {
    var emblem: Int
    var tint: Int
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: Look.emblem(emblem))
            .font(.system(size: size * 0.40, weight: .bold))
            .foregroundStyle(Look.tintInk(tint))
            .frame(width: size, height: size)
            .background(Khatam().fill(Look.tint(tint)))
            .accessibilityHidden(true)
    }
}

/// Celui qui accompagne : un cœur sur une étoile safran.
struct CompanionBadge: View {
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(Look.ink)
            .frame(width: size, height: size)
            .background(Khatam().fill(Look.saffron))
            .accessibilityHidden(true)
    }
}

/// Une étiquette : une image et quelques mots.
struct Pill: View {
    var icon: String
    var text: String
    var color: Color = Look.saffron
    var ink: Color = Look.ink

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(color)
            Text(text).font(Look.font(14, .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color.opacity(0.18)))
    }
}

/// Les sept derniers jours : une étoile pleine quand l'enfant a pratiqué. Un jour vide reste simplement vide.
struct WeekDots: View {
    var days: [Bool]
    var color: Color = Look.cobalt
    var size: CGFloat = 16
    /// Le contour des jours vides.
    var off: Color = Look.faint

    var body: some View {
        HStack(spacing: size * 0.42) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, on in
                ZStack {
                    if on { Khatam().fill(color) } else { Khatam().stroke(off, lineWidth: 1.5).padding(1) }
                }
                .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Une frise de mosaïque : un petit carreau par verset, émaillé quand il est su.
struct MosaicStrip: View {
    var total: Int
    var got: Int
    /// Décale l'ordre des émaux, pour que deux frises voisines ne se ressemblent pas.
    var seed = 0
    var size: CGFloat = 12
    var onField = false

    var body: some View {
        HStack(spacing: size * 0.56) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(i < got ? Look.glaze(i + seed, onField: onField) : (onField ? Color.white.opacity(0.22) : Look.biscuit))
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(45))
            }
        }
        .padding(.horizontal, size * 0.21)
        .padding(.vertical, size * 0.21)
        .accessibilityLabel(tr("\(got) of \(total) verses", "\(got) versets sur \(total)"))
    }
}

/// Des étoiles : celles gagnées en safran, les autres en creux.
struct StarRow: View {
    var earned: Int
    var total: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<max(total, 0), id: \.self) { i in
                Image(systemName: i < earned ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < earned ? Look.saffron : Look.faint)
            }
        }
        .accessibilityLabel(tr("\(earned) of \(total) stars", "\(earned) étoiles sur \(total)"))
    }
}

/// Les temps d'une séance : une étoile par temps, celle où l'on est en safran.
struct StepStars: View {
    var at: Int
    var count = 4
    /// Sur le plâtre du parent, les mêmes étoiles s'écrivent à l'encre cobalt.
    var onPlaster = false

    var body: some View {
        let done = onPlaster ? Look.cobalt : Color.white
        let ahead = onPlaster ? Look.faint : Color.white.opacity(0.55)
        let thread = onPlaster ? Look.line : Color.white.opacity(0.3)
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                ZStack {
                    if i < at {
                        Khatam().fill(done)
                    } else if i == at {
                        Khatam().fill(Look.saffron)
                    } else {
                        Khatam().stroke(ahead, lineWidth: 1.5).padding(1)
                    }
                }
                .frame(width: i == at ? 34 : 22, height: i == at ? 34 : 22)
                if i < count - 1 {
                    Rectangle().fill(thread).frame(height: 2).frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 34)
        .animation(.smooth(duration: 0.3), value: at)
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
            .font(Look.font(12, .bold))
            .tracking(1.6)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un filet.
struct Hairline: View {
    var color: Color = Look.line
    var body: some View { Rectangle().fill(color).frame(height: 1.5) }
}

/// Une arche outrepassée, celle des portes : deux montants, un arc un peu plus large qu'eux.
struct Arch: Shape {
    func path(in rect: CGRect) -> Path {
        let half = rect.width / 2, radius = half * 1.024
        let rise = (radius * radius - half * half).squareRoot(), cy = rect.minY + radius
        let tilt = asin(rise / radius)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: cy + rise))
        p.addRelativeArc(center: CGPoint(x: rect.midX, y: cy), radius: radius, startAngle: .radians(.pi - tilt), delta: .radians(.pi + 2 * tilt))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Le cartouche d'un titre de sourate, comme en tête de page dans un mushaf : un bandeau aux deux bouts en pointe.
struct Cartouche: Shape {
    func path(in rect: CGRect) -> Path {
        let e = min(26, rect.width / 6), h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + e, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - e, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control: CGPoint(x: rect.maxX - e * 0.7, y: rect.minY + h * 0.24))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - e, y: rect.maxY), control: CGPoint(x: rect.maxX - e * 0.7, y: rect.maxY - h * 0.24))
        p.addLine(to: CGPoint(x: rect.minX + e, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY), control: CGPoint(x: rect.minX + e * 0.7, y: rect.maxY - h * 0.24))
        p.addQuadCurve(to: CGPoint(x: rect.minX + e, y: rect.minY), control: CGPoint(x: rect.minX + e * 0.7, y: rect.minY + h * 0.24))
        p.closeSubpath()
        return p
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

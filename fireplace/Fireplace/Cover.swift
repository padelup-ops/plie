import SwiftUI

// MARK: - L'écran extérieur
//
// Duo fermé, l'app est sur le petit écran du dehors. Le feu n'a rien à y faire coupé en deux : cet écran dit
// seulement, sans hâte, d'ouvrir le téléphone à moitié et de le poser. Une lueur de braise respire en bas,
// quelques étincelles montent, et un petit dessin montre le geste : le Duo vu de côté, qui s'ouvre.
//
// Sur un autre iPhone, c'est le même écran : il dit pour quel appareil l'app est faite et propose un aperçu.

struct CoverView: View {
    @Environment(Hearth.self) private var hearth
    @Environment(Shop.self) private var shop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let insets: EdgeInsets

    static let ember = Color(red: 1.0, green: 0.56, blue: 0.24)
    static let night = Color(red: 0.043, green: 0.027, blue: 0.024)

    private var title: String {
        hearth.foreign ? T("Fait pour l'iPhone Duo", "Made for iPhone Duo")
                       : T("Ouvrez votre iPhone Duo", "Open your iPhone Duo")
    }

    private var message: String {
        hearth.foreign
            ? T("Fireplace se regarde à moitié plié : le feu sur le volet debout, le chat sur le volet couché.",
                "Fireplace is meant to be watched half folded: the fire on the upright half, the cat on the flat one.")
            : T("À moitié plié, posé sur la table. Le mur s'allume, le chat s'installe, le calme revient.",
                "Half folded, resting on the table. The wall lights up, the cat settles in, the quiet comes back.")
    }

    private static var whispers: [String] {
        [T("Touchez les flammes pour les attiser.", "Tap the flames to stoke them."),
         T("Caressez le chat, il ronronne.", "Stroke the cat and it purrs."),
         T("Une veille laisse le feu mourir doucement.", "A sleep timer lets the fire die down gently.")]
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !hearth.shot.isEmpty)) { timeline in
            // Immobile pour les captures et pour qui a demandé moins d'animations : le Duo est dessiné ouvert.
            let still = reduceMotion || !hearth.shot.isEmpty
            let t = still ? 8.0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = 0.5 + 0.5 * sin(t * 2 * .pi / 7.0)
            let open = Self.opening(at: t)

            GeometryReader { proxy in
                let size = proxy.size
                let wide = size.width > size.height
                ZStack {
                    // La nuit, et la braise qui respire tout en bas.
                    LinearGradient(colors: [Self.night, Color(red: 0.086, green: 0.039, blue: 0.027)], startPoint: .top, endPoint: .bottom)
                    RadialGradient(colors: [Self.ember.opacity(0.30 + 0.10 * breath), Self.ember.opacity(0.07), .clear],
                                   center: UnitPoint(x: 0.5, y: 1.12), startRadius: 0, endRadius: max(size.width, size.height) * 0.72)
                    Sparks(time: t)
                        .allowsHitTesting(false)

                    VStack(spacing: 0) {
                        Spacer(minLength: 12)
                        FoldGlyph(open: open, breath: breath)
                            .frame(width: wide ? 150 : 176, height: wide ? 104 : 124)
                            .padding(.bottom, wide ? 14 : 30)
                            .accessibilityHidden(true)
                        Text("FIREPLACE")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(4.2)
                            .foregroundStyle(Self.ember.opacity(0.85))
                            .padding(.bottom, 12)
                        Text(title)
                            .font(.system(size: wide ? 25 : 30, weight: .regular, design: .serif))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(red: 0.98, green: 0.94, blue: 0.89))
                            .minimumScaleFactor(0.7)
                            .padding(.bottom, 12)
                        Text(message)
                            .font(.system(size: 16, weight: .regular, design: .serif))
                            .lineSpacing(4)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(red: 0.98, green: 0.94, blue: 0.89).opacity(0.62))
                            .frame(maxWidth: 320)
                            .fixedSize(horizontal: false, vertical: true)
                        if hearth.foreign {
                            Button { hearth.preview() } label: {
                                Text(T("Voir un aperçu", "See a preview"))
                                    .font(.system(size: 15, weight: .medium, design: .serif))
                                    .foregroundStyle(Self.ember)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 11)
                                    .overlay(Capsule().strokeBorder(Self.ember.opacity(0.45), lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 26)
                        }
                        Spacer(minLength: 12)
                        Whisper(lines: Self.whispers, time: t)
                            .padding(.bottom, 18)
                        support
                    }
                    .padding(.horizontal, 30)
                    .padding(.top, insets.top + 10)
                    .padding(.bottom, max(26, insets.bottom + 14))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
    }

    /// Un mot de la personne qui a fait l'app. Tant que Fireplace+ n'est pas acheté, il ouvre la carte de l'achat.
    @ViewBuilder
    private var support: some View {
        if shop.owned {
            Text(T("Merci de votre soutien.", "Thank you for your support."))
                .font(.system(size: 14, weight: .regular, design: .serif).italic())
                .foregroundStyle(Self.ember.opacity(0.85))
        } else {
            Button { hearth.setPlus(true) } label: {
                VStack(spacing: 7) {
                    Text(T("Merci de me soutenir en achetant l'application.", "Thank you for supporting me by buying the app."))
                        .font(.system(size: 14, weight: .regular, design: .serif).italic())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(red: 0.98, green: 0.94, blue: 0.89).opacity(0.80))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Fireplace+ · \(shop.price)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Self.ember)
                }
                .frame(maxWidth: 300)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// Le Duo du dessin s'ouvre, reste ouvert un moment devant son feu, puis se referme : dix secondes en tout.
    static func opening(at t: Double) -> Double {
        let u = t.truncatingRemainder(dividingBy: 10)
        return smooth(1.2, 3.8, u) * (1 - smooth(8.4, 9.8, u))
    }

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let k = min(1, max(0, (x - a) / (b - a)))
        return k * k * (3 - 2 * k)
    }
}

// MARK: - Le geste

/// L'iPhone Duo vu de côté : un volet posé sur la table, l'autre qui se lève. Entre les deux, le feu.
struct FoldGlyph: View {
    /// 0 fermé, 1 ouvert à moitié.
    let open: Double
    let breath: Double

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let length = w * 0.60
            let thick = 6.5
            let base = CGPoint(x: w * 0.20, y: h * 0.86)
            let top = CGPoint(x: base.x, y: base.y - thick - 1.5)
            let angle = (4 + 98 * open) * .pi / 180
            let bone = Color(red: 0.98, green: 0.94, blue: 0.89)

            // La lueur du feu, dans le creux de l'appareil ouvert.
            if open > 0.02 {
                let centre = CGPoint(x: base.x + length * 0.36, y: base.y - length * 0.34)
                let radius = length * (0.86 + 0.06 * breath)
                let glow = Gradient(stops: [.init(color: CoverView.ember.opacity(0.62 * open), location: 0),
                                            .init(color: CoverView.ember.opacity(0.16 * open), location: 0.45),
                                            .init(color: CoverView.ember.opacity(0), location: 1)])
                context.fill(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)),
                             with: .radialGradient(glow, center: centre, startRadius: 0, endRadius: radius))
            }

            // La table.
            var table = Path()
            table.move(to: CGPoint(x: w * 0.04, y: base.y + thick / 2 + 3.5))
            table.addLine(to: CGPoint(x: w * 0.96, y: base.y + thick / 2 + 3.5))
            context.stroke(table, with: .color(bone.opacity(0.14)), lineWidth: 1)

            // Le volet couché, puis le volet qui se lève.
            var flat = Path()
            flat.move(to: base)
            flat.addLine(to: CGPoint(x: base.x + length, y: base.y))
            context.stroke(flat, with: .color(bone.opacity(0.92)), style: StrokeStyle(lineWidth: thick, lineCap: .round))

            var raised = Path()
            raised.move(to: top)
            raised.addLine(to: CGPoint(x: top.x + cos(angle) * length, y: top.y - sin(angle) * length))
            context.stroke(raised, with: .color(bone.opacity(0.92)), style: StrokeStyle(lineWidth: thick, lineCap: .round))

            // Une flamme, toute petite, qui danse sur le volet couché.
            if open > 0.3 {
                let alpha = (open - 0.3) / 0.7
                let foot = CGPoint(x: base.x + length * 0.50, y: base.y - thick / 2 - 2)
                let tall = length * (0.30 + 0.035 * breath)
                let half = length * 0.105
                var flame = Path()
                flame.move(to: CGPoint(x: foot.x, y: foot.y - tall))
                flame.addCurve(to: CGPoint(x: foot.x, y: foot.y),
                               control1: CGPoint(x: foot.x + half * 0.5, y: foot.y - tall * 0.55),
                               control2: CGPoint(x: foot.x + half * 1.9, y: foot.y - tall * 0.10))
                flame.addCurve(to: CGPoint(x: foot.x, y: foot.y - tall),
                               control1: CGPoint(x: foot.x - half * 1.9, y: foot.y - tall * 0.10),
                               control2: CGPoint(x: foot.x - half * 0.9, y: foot.y - tall * 0.50))
                context.fill(flame, with: .linearGradient(Gradient(colors: [Color(red: 1.0, green: 0.84, blue: 0.55).opacity(alpha),
                                                                           CoverView.ember.opacity(alpha)]),
                                                          startPoint: CGPoint(x: foot.x, y: foot.y - tall), endPoint: foot))
            }
        }
    }
}

// MARK: - Les étincelles

/// Quelques étincelles qui montent de la braise et s'éteignent en route. Toujours les mêmes, jamais ensemble.
struct Sparks: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            for index in 0..<14 {
                let seed = Double(index)
                let period = 7.0 + (seed * 1.73).truncatingRemainder(dividingBy: 6.0)
                let life = (time / period + seed * 0.37).truncatingRemainder(dividingBy: 1.0)
                let lane = (seed * 0.618 + 0.11).truncatingRemainder(dividingBy: 1.0)
                let sway = sin(life * 6.0 + seed) * 14 + sin(life * 2.3 + seed * 2.0) * 22
                let x = size.width * (0.12 + 0.76 * lane) + sway
                let y = size.height * (1.02 - life * (0.42 + 0.22 * lane))
                let fade = min(1, life / 0.12) * pow(1 - life, 1.6)
                let radius = 0.9 + 1.1 * (seed * 0.41).truncatingRemainder(dividingBy: 1.0)
                let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dot.insetBy(dx: -radius * 2.2, dy: -radius * 2.2)),
                             with: .color(CoverView.ember.opacity(0.10 * fade)))
                context.fill(Path(ellipseIn: dot), with: .color(Color(red: 1.0, green: 0.74, blue: 0.42).opacity(0.85 * fade)))
            }
        }
    }
}

// MARK: - Ce qu'on fera une fois ouvert

/// Trois phrases, l'une après l'autre, qui se fondent : ce qui attend derrière l'écran.
struct Whisper: View {
    let lines: [String]
    let time: Double

    var body: some View {
        let span = 6.0
        let turn = Int(time / span) % max(1, lines.count)
        let u = time.truncatingRemainder(dividingBy: span)
        let alpha = CoverView.smooth(0, 1.2, u) * (1 - CoverView.smooth(span - 1.2, span, u))
        Text(lines.isEmpty ? "" : lines[turn])
            .font(.system(size: 13, weight: .regular, design: .serif).italic())
            .multilineTextAlignment(.center)
            .foregroundStyle(Color(red: 0.98, green: 0.94, blue: 0.89).opacity(0.46 * alpha))
            .frame(maxWidth: 300)
            .fixedSize(horizontal: false, vertical: true)
    }
}

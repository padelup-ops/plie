import SwiftUI

// MARK: - L'écran extérieur
//
// Duo fermé, l'app est sur le petit écran du dehors. Le feu n'a rien à y faire coupé en deux : la scène y montre
// un petit Duo posé sur une table, qui s'ouvre tout seul, à moitié plié, et dans lequel le feu prend (c'est le
// shader de Web/index.html qui le dessine, en relief : tourner le téléphone tourne la caméra, toucher l'écran
// fait jaillir des étincelles). Ici, il n'y a que les mots, posés sur la table sous le petit Duo : ils arrivent
// l'un après l'autre, et se réchauffent quand le feu prend. Parmi eux, les claquements de doigts : ce qu'ils font
// (deux éteignent le feu, un seul le rallume) et de quoi les mettre en route.
//
// Sur un autre iPhone, c'est le même écran : il dit pour quel appareil l'app est faite et propose un aperçu.

struct CoverView: View {
    @Environment(Hearth.self) private var hearth
    @Environment(Shop.self) private var shop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let insets: EdgeInsets
    /// Les lignes sont arrivées (elles montent l'une après l'autre à l'apparition de l'écran).
    @State private var arrived = false

    static let ember = Color(red: 1.0, green: 0.56, blue: 0.24)
    static let night = Color(red: 0.043, green: 0.027, blue: 0.024)
    static let bone = Color(red: 0.98, green: 0.94, blue: 0.89)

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
        [T("Touchez l'écran : le feu répond.", "Tap the screen: the fire answers."),
         T("Tournez le téléphone pour en faire le tour.", "Turn the phone to look around it."),
         T("Une fois ouvert, caressez le chat : il ronronne.", "Once it is open, stroke the cat: it purrs."),
         T("Une veille laisse le feu mourir doucement.", "A sleep timer lets the fire die down gently.")]
    }

    /// Immobile pour les captures et pour qui a demandé moins d'animations.
    private var still: Bool { reduceMotion || !hearth.shot.isEmpty }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let wide = size.width > size.height
            ZStack {
                // Sous les mots, la table s'assombrit : ils doivent se lire sans effort.
                LinearGradient(stops: [.init(color: .clear, location: wide ? 0.30 : 0.42),
                                       .init(color: Self.night.opacity(0.50), location: wide ? 0.56 : 0.64),
                                       .init(color: Self.night.opacity(0.82), location: 1)],
                               startPoint: wide ? .leading : .top, endPoint: wide ? .trailing : .bottom)
                    .allowsHitTesting(false)

                words(wide: wide, top: wide ? max(12, insets.top) : size.height * 0.545)
                    .padding(.horizontal, 28)
                    .padding(.bottom, max(24, insets.bottom + 12))
                    .frame(maxWidth: wide ? size.width * 0.48 : .infinity)
                    .frame(maxWidth: .infinity, alignment: wide ? .trailing : .center)
                    .padding(.trailing, wide ? max(12, insets.trailing) : 0)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .onAppear { arrived = true }
    }

    /// Les mots. Le petit Duo est au-dessus d'eux (à gauche, écran couché) : `top` lui laisse la place.
    /// Sur un petit écran tout ne tient pas toujours : la phrase qui tourne cède sa place en premier, puis le nom.
    private func words(wide: Bool, top: CGFloat) -> some View {
        ViewThatFits(in: .vertical) {
            column(wide: wide, top: top, whisper: true, name: true)
            column(wide: wide, top: top, whisper: false, name: true)
            column(wide: wide, top: top, whisper: false, name: false)
        }
    }

    /// Seuls les boutons prennent le doigt : partout ailleurs, il va au dessin, qui répond par des étincelles.
    private func column(wide: Bool, top: CGFloat, whisper: Bool, name: Bool) -> some View {
        let lit = hearth.coverLit
        return VStack(spacing: 0) {
            Color.clear
                .frame(height: top)
                .allowsHitTesting(false)
            if wide {
                Spacer(minLength: 0)
                    .allowsHitTesting(false)
            }
            if name {
                Text("FIREPLACE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(4.2)
                    .foregroundStyle(Self.ember.opacity(lit ? 0.95 : 0.62))
                    .padding(.bottom, 12)
                    .allowsHitTesting(false)
                    .arrives(arrived, after: 0.5, still: still)
            }
            Text(title)
                .font(.system(size: wide ? 25 : 30, weight: .regular, design: .serif))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Self.bone.opacity(lit ? 1 : 0.80))
                .shadow(color: Self.ember.opacity(lit ? 0.50 : 0), radius: 18)
                .padding(.bottom, 12)
                .allowsHitTesting(false)
                .arrives(arrived, after: 0.9, still: still)
            Text(message)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .foregroundStyle(Self.bone.opacity(lit ? 0.72 : 0.56))
                .frame(maxWidth: 320)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .arrives(arrived, after: 1.4, still: still)
            if hearth.foreign {
                Button { hearth.preview() } label: {
                    Text(T("Voir un aperçu", "See a preview"))
                        .font(.system(size: 15, weight: .medium, design: .serif))
                        .foregroundStyle(Self.ember)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Self.night.opacity(0.45), in: Capsule())
                        .overlay(Capsule().strokeBorder(Self.ember.opacity(0.45), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 20)
                .arrives(arrived, after: 1.9, still: still)
            } else {
                snap
                    .padding(.top, 16)
                    .arrives(arrived, after: 1.9, still: still)
            }
            Spacer(minLength: 10)
                .allowsHitTesting(false)
            if whisper {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: still)) { timeline in
                    Whisper(lines: Self.whispers, time: still ? 2.0 : timeline.date.timeIntervalSinceReferenceDate)
                }
                .allowsHitTesting(false)
                .padding(.bottom, 16)
                .arrives(arrived, after: 2.6, still: still)
            }
            support
                .arrives(arrived, after: 3.0, still: still)
        }
        .animation(still ? nil : .easeInOut(duration: 2.4), value: lit)
    }

    /// Les claquements de doigts : ce qu'ils font, et de quoi les mettre en route (le système demande alors le micro).
    private var snap: some View {
        Button { hearth.toggleSnap() } label: {
            VStack(spacing: 6) {
                Text(T("Deux claquements de doigts éteignent le feu, un seul le rallume.",
                       "Two finger snaps put the fire out, a single one lights it again."))
                    .font(.system(size: 14, weight: .regular, design: .serif))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Self.bone.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Image(systemName: hearth.snapOn ? "checkmark" : "ear")
                    Text(snapLabel)
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Self.ember)
            }
            .frame(maxWidth: 300)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var snapLabel: String {
        if hearth.snapOn { return T("Claquements de doigts activés", "Finger snaps are on") }
        if hearth.micRefused { return T("Micro refusé : Réglages › Fireplace", "Microphone off: Settings › Fireplace") }
        return T("Activer les claquements de doigts", "Turn on finger snaps")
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
                        .foregroundStyle(Self.bone.opacity(0.80))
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

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let k = min(1, max(0, (x - a) / (b - a)))
        return k * k * (3 - 2 * k)
    }
}

// MARK: - L'arrivée des mots

private extension View {
    /// La ligne monte de quelques points en apparaissant, après un délai : les lignes arrivent l'une après l'autre.
    func arrives(_ on: Bool, after delay: Double, still: Bool) -> some View {
        opacity(on ? 1 : 0)
            .offset(y: on || still ? 0 : 14)
            .animation(still ? nil : .easeOut(duration: 1.2).delay(delay), value: on)
    }
}

// MARK: - Ce qu'on fera une fois ouvert

/// Quelques phrases, l'une après l'autre, qui se fondent : ce qu'on peut faire ici, et ce qui attend derrière l'écran.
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
            .foregroundStyle(CoverView.bone.opacity(0.50 * alpha))
            .frame(maxWidth: 300)
            .fixedSize(horizontal: false, vertical: true)
    }
}

import SwiftUI

// MARK: - Le tutoriel des gestes
//
// Six écrans, chacun avec son geste montré en hologramme et animé : toucher l'anneau, tourner l'objet du doigt,
// changer d'hologramme d'un balayage de la main, l'attraper en pinçant, le tourner avec des ronds de l'index,
// ouvrir les commandes. Il s'ouvre de
// lui-même une fois, après l'accueil (ou à la première ouverture après la mise à jour), et se retrouve ensuite
// dans le menu « … » et dans les réglages.

struct TutorialView: View {
    let done: () -> Void
    @State private var page = TutorialView.firstPage

    enum Motion: CaseIterable {
        case tap, slide, swipe, grab, circle, menu
    }

    struct Step {
        let motion: Motion
        let title: String
        let text: String
        var note: String?
    }

    #if DEBUG
    /// Pour les captures d'écran : « -shot tutorial -page 2 » ouvre le tutoriel à cet écran.
    private static var firstPage: Int { max(0, min(steps.count - 1, UserDefaults.standard.integer(forKey: "page"))) }
    #else
    private static let firstPage = 0
    #endif

    static var steps: [Step] {
        [
            Step(motion: .tap, title: T("Touchez pour faire apparaître", "Tap to bring it up"),
                 text: T("Touchez l'anneau de lumière : l'hologramme se dessine de bas en haut. Touchez l'anneau de nouveau pour le ranger.",
                         "Tap the ring of light: the hologram draws itself from the bottom up. Tap the ring again to put it away.")),
            Step(motion: .slide, title: T("Tournez-le du doigt", "Turn it with a finger"),
                 text: T("Sur la moitié posée à plat, glissez le doigt de côté : l'objet tourne avec lui. Écartez deux doigts pour le grossir.",
                         "On the flat half, slide a finger sideways: the object turns with it. Spread two fingers to make it bigger.")),
            Step(motion: .swipe, title: T("Changez d'hologramme d'un geste", "Change the hologram with a wave"),
                 text: T("D'un geste franc et rapide, main ouverte, passez la main devant l'écran sans le toucher : vers la gauche, l'hologramme suivant ; vers la droite, le précédent.",
                         "With a quick, clear sweep of your open hand in front of the screen, without touching it: to the left for the next hologram, to the right for the previous one."),
                 note: T("La caméra avant voit votre main ; les images restent sur l'appareil.",
                         "The front camera sees your hand; the images stay on the device.")),
            Step(motion: .grab, title: T("Pincez pour l'attraper", "Pinch to grab it"),
                 text: T("Joignez le pouce et l'index devant l'écran : l'objet est tenu. Déplacez la main de côté pour le tourner, vers le haut ou le bas pour l'agrandir ou le réduire. Écartez les doigts pour le lâcher.",
                         "Bring your thumb and index finger together in front of the screen: the object is held. Move your hand sideways to turn it, up or down to make it bigger or smaller. Open your fingers to let go.")),
            Step(motion: .circle, title: T("Dessinez des ronds", "Draw circles"),
                 text: T("Tracez des ronds avec l'index devant l'écran : l'objet fait un tour par rond, dans le sens de votre doigt. Les gestes de la main se coupent dans les réglages.",
                         "Draw circles with your index finger in front of the screen: the object turns once per circle, in the direction of your finger. Hand gestures can be turned off in the settings.")),
            Step(motion: .menu, title: T("Les commandes", "The controls"),
                 text: T("Touchez l'écran à côté de l'objet : les commandes apparaissent en bas. Ce tutoriel se retrouve dans le menu « … ».",
                         "Tap the screen next to the object: the controls appear at the bottom. This tutorial is in the « … » menu.")),
        ]
    }

    var body: some View {
        let all = TutorialView.steps
        let index = max(0, min(all.count - 1, page))
        let step = all[index]
        let last = index == all.count - 1
        VStack(spacing: 10) {
            HStack {
                Spacer()
                Button(T("Passer", "Skip")) { done() }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(last ? 0 : 0.6))
                    .disabled(last)
            }
            Spacer(minLength: 0)
            HoloStage(side: 96) { TutorialPicture(motion: step.motion) }
                .id(index)
            Text(step.title)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Holo.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(step.text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            if let note = step.note {
                Label(note, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Holo.blue)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                ForEach(0..<all.count, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? Holo.blue : Color.white.opacity(0.25))
                        .frame(width: i == index ? 20 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                if index > 0 {
                    Button {
                        go(index - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 50)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(T("Précédent", "Previous"))
                }
                Button {
                    if last { done() } else { go(index + 1) }
                } label: {
                    Text(last ? T("C'est parti", "Let's go") : T("Suivant", "Next"))
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Holo.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        // Glisser d'un écran à l'autre, comme on tourne les pages.
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            let dx = value.translation.width
            guard abs(dx) > abs(value.translation.height), abs(dx) > 50 else { return }
            if dx < 0, !last { go(index + 1) }
            if dx > 0, index > 0 { go(index - 1) }
        })
    }

    private func go(_ next: Int) {
        withAnimation(.easeInOut(duration: 0.25)) { page = max(0, min(TutorialView.steps.count - 1, next)) }
    }
}

/// Le geste d'un écran du tutoriel, animé en boucle. Tout est fonction du temps écoulé depuis l'apparition.
private struct TutorialPicture: View {
    let motion: TutorialView.Motion
    @State private var start = Date()

    /// Les hologrammes que fait défiler la main, dans l'ordre de la galerie.
    private static let cards = ["globe.europe.africa.fill", "building.columns.fill", "square.stack.3d.down.right", "sparkles"]

    var body: some View {
        TimelineView(.animation) { context in
            drawn(at: context.date.timeIntervalSince(start))
        }
    }

    @ViewBuilder
    private func drawn(at t: Double) -> some View {
        switch motion {
        case .tap: tap(t)
        case .slide: slide(t)
        case .swipe: swipe(t)
        case .grab: grab(t)
        case .circle: circle(t)
        case .menu: menu(t)
        }
    }

    private func symbol(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(Holo.ink)
    }

    /// Le doigt appuie sur l'anneau, une onde en part.
    private func tap(_ t: Double) -> some View {
        let cycle = t.truncatingRemainder(dividingBy: 1.6) / 1.6
        let press: CGFloat = CGFloat(cycle < 0.2 ? cycle / 0.2 : max(0, 1 - (cycle - 0.2) / 0.2))
        let ripple: CGFloat = CGFloat(Holo.ramp(cycle, 0.2, 1))
        return ZStack {
            Ellipse()
                .stroke(Holo.blue, lineWidth: 3)
                .frame(width: 70, height: 22)
                .offset(y: 30)
            Ellipse()
                .stroke(Holo.blue, lineWidth: 2)
                .frame(width: 70 * (1 + 0.5 * ripple), height: 22 * (1 + 0.5 * ripple))
                .opacity(1 - ripple)
                .offset(y: 30)
            symbol("hand.point.up.left.fill", 44)
                .offset(x: 14, y: 24 + 10 * (1 - press) - 4)
                .scaleEffect(1 - 0.08 * press)
        }
    }

    /// L'objet tourne avec le doigt qui glisse sur la moitié à plat.
    private func slide(_ t: Double) -> some View {
        let sway = sin(t * 1.8)
        return VStack(spacing: 4) {
            symbol("globe.europe.africa.fill", 50)
                .rotation3DEffect(.degrees(sway * 50), axis: (x: 0, y: 1, z: 0))
            symbol("hand.point.up.left.fill", 30)
                .offset(x: CGFloat(sway) * 28)
        }
    }

    /// La main balaie vite vers la gauche : la carte s'en va, la suivante arrive.
    private func swipe(_ t: Double) -> some View {
        let period = 2.2
        let k = Int(t / period)
        let cycle = t.truncatingRemainder(dividingBy: period) / period
        // La main passe entre 30 % et 55 % du cycle ; la carte suit.
        let pass = Holo.ramp(cycle, 0.3, 0.55)
        let cards = TutorialPicture.cards
        let now = cards[k % cards.count]
        let next = cards[(k + 1) % cards.count]
        return ZStack {
            symbol(now, 52)
                .offset(x: CGFloat(-90 * pass))
                .opacity(1 - pass)
            symbol(next, 52)
                .offset(x: CGFloat(90 * (1 - pass)))
                .opacity(pass)
            symbol("hand.raised.fill", 34)
                .offset(x: CGFloat(60 - 120 * pass), y: 34)
                .opacity(cycle < 0.25 || cycle > 0.7 ? 0.35 : 1)
        }
    }

    /// La main pince l'objet : de côté elle le tourne, puis vers le haut elle l'agrandit et vers le bas le réduit.
    private func grab(_ t: Double) -> some View {
        let period = 6.0
        let cycle = t.truncatingRemainder(dividingBy: period) / period
        // La première moitié du cycle tourne, la seconde grossit puis réduit.
        let sway: Double = cycle < 0.5 ? sin(cycle * 2 * 2 * .pi) : 0
        let rise: Double = cycle < 0.5 ? 0 : sin((cycle - 0.5) * 2 * 2 * .pi)
        let scale: CGFloat = CGFloat(1 + 0.25 * rise)
        return ZStack {
            symbol("building.columns.fill", 46)
                .rotation3DEffect(.degrees(sway * 70), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(scale)
                .offset(y: -6)
            symbol("hand.pinch.fill", 30)
                .offset(x: CGFloat(sway * 34), y: CGFloat(36 - 14 * rise))
        }
    }

    /// L'index trace des ronds, l'objet tourne avec lui.
    private func circle(_ t: Double) -> some View {
        let angle = t * 2.6
        return ZStack {
            symbol("globe.europe.africa.fill", 46)
                .rotation3DEffect(.radians(angle), axis: (x: 0, y: 1, z: 0))
                .offset(y: -8)
            symbol("hand.point.up.left.fill", 26)
                .offset(x: CGFloat(cos(angle) * 22), y: CGFloat(34 - sin(angle) * 10))
        }
    }

    /// Les commandes s'allument une à une.
    private func menu(_ t: Double) -> some View {
        let names = ["pause.fill", "slider.horizontal.3", "ellipsis.circle.fill"]
        return HStack(spacing: 12) {
            ForEach(0..<names.count, id: \.self) { i in
                let lit = 0.5 + 0.5 * sin(t * 2.4 - Double(i) * 0.9)
                symbol(names[i], 24)
                    .opacity(0.35 + 0.65 * lit)
                    .scaleEffect(0.9 + 0.15 * lit)
            }
        }
    }
}

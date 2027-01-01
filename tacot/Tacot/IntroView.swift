import SwiftUI
import UIKit

// La présentation : une seule route, quatre arrêts, et la voiture qui roule de l'aube à la nuit sous le doigt.
// La carte de texte est en bas sur un écran étroit, à droite du pli sur l'iPhone Duo ouvert. C'est toujours la même carte :
// plier ou déplier pendant la présentation ne la fait pas recommencer.

struct IntroView: View {
    let done: () -> Void
    @Environment(PassStore.self) private var pass
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var page = Launch.intro?.page ?? 0
    @State private var ride = Ride(from: Double(Launch.intro?.page ?? 0), to: Double(Launch.intro?.page ?? 0))
    @State private var began = Date()
    @State private var arrivals: [Date?] = [Date(), nil, nil, nil]
    @State private var pulling = false
    @State private var leaving: Date?
    @State private var cardHeight: CGFloat = 320

    /// Un trajet d'un arrêt à l'autre.
    private struct Ride {
        var from: Double, to: Double
        var start = Date(), length = 0.0
        func at(_ date: Date) -> Double { length <= 0 ? to : from + (to - from) * Move.ease(date.timeIntervalSince(start) / length) }
    }

    private struct Stop { let title, text, scene: String }
    private var stops: [Stop] {
        let law = Law.of(Land.home)
        return [
            Stop(title: tr("Une annonce vous tente ?"), text: tr("Faites une capture d'écran, où qu'elle soit : {0}, Facebook, TikTok… Tacot l'emporte et s'occupe du reste.", Land.home.site),
                 scene: tr("Une capture d'écran d'annonce tombe dans la malle d'une vieille voiture jaune.")),
            Stop(title: tr("Tacot relève ce qui cloche"), text: tr("Essence ou diesel ? {0} ou {1} ? Un acompte avant la visite ? Chaque alerte cite l'annonce et dit d'où vient la règle.", Say.number(82_000), Say.distance(79_000, Land.home)),
                 scene: tr("Un trait de lumière lit l'annonce, les phrases contradictoires s'allument et un panneau stop tombe.")),
            Stop(title: tr("Demandez les preuves"), text: tr("Le message au vendeur est déjà écrit. {0}, factures, {1} : Tacot relit les documents que vous recevez.", law.inspectionName, law.registrationName.mid),
                 scene: tr("Au péage, trois documents sont tamponnés et la barrière se lève.")),
            Stop(title: tr("La bonne. Ou aucune."), text: tr("Vérifier une annonce est gratuit, sans limite.") + " " + (pass.price.map { tr("Tout comparer : un seul achat de {0}, sans abonnement.", $0) } ?? tr("Tout comparer : un seul achat, sans abonnement.")) + " " + tr("Vos images restent sur votre iPhone."),
                 scene: tr("La nuit, trois flèches indiquent trois voitures. Une seule s'allume.")),
        ]
    }

    var body: some View {
        GeometryReader { geo in
            let gap = geo.safeAreaInsets
            let width = geo.size.width + gap.leading + gap.trailing, height = geo.size.height + gap.top + gap.bottom
            let wide = width > height * 1.1 && width >= 600
            let half = (width / 2).rounded()
            ZStack {
                Painted(paused: calm || Launch.intro?.at != nil) { b, size, date in
                    road(size, date, wide: wide, half: half, top: gap.top).draw(&b)
                }
                .id(calm ? page : 0)
                .transition(.opacity)
                .contentShape(Rectangle())
                .gesture(pull(width))

                card(wide: wide, bottom: gap.bottom)
                    .frame(maxWidth: wide ? width - half - gap.trailing - 32 : .infinity)
                    .padding(.trailing, wide ? gap.trailing + 16 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .trailing : .bottom)
                    .offset(y: leaving == nil || calm ? 0 : (wide ? 0 : cardHeight + 40))
                    .opacity(leaving == nil ? 1 : 0)
            }
            .frame(width: width, height: height)
            .offset(x: -gap.leading, y: -gap.top)
        }
        .background(Theme.ground)
        .statusBarHidden()
        .onAppear(perform: start)
    }

    // MARK: Le décor

    private func road(_ size: CGSize, _ date: Date, wide: Bool, half: CGFloat, top: CGFloat) -> Road {
        var r = Road()
        r.width = size.width
        r.height = size.height
        r.focus = 0...Double(wide ? half : size.width)
        r.ground = wide ? size.height * 0.82 : max(180, size.height - cardHeight - max(44, size.height * 0.055))
        r.top = max(18, Double(top))
        if let shot = Launch.intro, let at = shot.at {
            r.camera = Double(shot.page)
            r.clock = shot.page == 0 ? at : 4 + at
            r.since = (0..<Road.places).map { $0 == shot.page ? at : $0 < shot.page ? 9 : -1 }
        } else if calm {
            r.camera = Double(page)
            r.clock = 4
            r.since = Array(repeating: 9, count: Road.places)
        } else {
            r.camera = ride.at(date)
            r.clock = date.timeIntervalSince(began)
            r.since = arrivals.map { $0.map { date.timeIntervalSince($0) } ?? -1 }
            r.leave = leaving.map { date.timeIntervalSince($0) / 0.9 } ?? 0
        }
        return r
    }

    // MARK: La carte

    private func card(wide: Bool, bottom: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            // Les quatre textes sont superposés : la carte a toujours la même hauteur, et la route ne bouge pas.
            ZStack(alignment: .topLeading) {
                ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(stop.title).font(.sign(.largeTitle)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                        Text(stop.text).font(.body).foregroundStyle(Theme.soft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(x: calm ? 0 : CGFloat(i - page) * 60)
                    .opacity(i == page ? 1 : 0)
                    .animation(i == page ? .easeOut(duration: 0.5).delay(calm ? 0 : 0.35) : .easeIn(duration: 0.18), value: page)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(stop.scene)
                    .accessibilityHidden(i != page)
                }
            }
            HStack(spacing: 7) {
                ForEach(0..<stops.count, id: \.self) { i in
                    Capsule().fill(i == page ? Theme.blue : Theme.line).frame(width: i == page ? 30 : 14, height: 6)
                }
                Spacer()
                Button(tr("Passer")) { finish() }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
                    .frame(minWidth: 60, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                    .opacity(page == stops.count - 1 ? 0 : 1).disabled(page == stops.count - 1)
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.75), value: page)
            .accessibilityElement(children: .contain)
            Button(page == stops.count - 1 ? tr("Vérifier une annonce") : tr("Continuer")) { page == stops.count - 1 ? finish() : go(page + 1) }
                .buttonStyle(MainButton())
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, wide ? 22 : max(14, bottom))
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: wide ? 32 : 0, bottomTrailingRadius: wide ? 32 : 0, topTrailingRadius: 32)
                .fill(Theme.card).shadow(color: .black.opacity(0.18), radius: 24, y: 4)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
    }

    // MARK: Avancer

    private func pull(_ width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard leaving == nil, !calm else { return }
                pulling = true
                let to = min(Double(stops.count - 1) + 0.12, max(-0.12, Double(page) - v.translation.width / width))
                ride = Ride(from: to, to: to)
            }
            .onEnded { v in
                pulling = false
                guard leaving == nil else { return }
                let far = v.predictedEndTranslation.width / width
                go(min(stops.count - 1, max(0, page + (far < -0.3 ? 1 : far > 0.3 ? -1 : 0))))
            }
    }

    private func go(_ to: Int) {
        let now = Date(), from = ride.at(now), length = calm ? 0 : min(1.8, max(0.5, abs(Double(to) - from) * 1.7))
        ride = Ride(from: from, to: Double(to), start: now, length: length)
        withAnimation(calm ? .easeInOut(duration: 0.3) : nil) { page = to }
        guard arrivals[to] == nil else { return }
        arrivals[to] = now.addingTimeInterval(length * 0.7)
        if !calm { cues(to, after: length * 0.7) }
    }

    /// Les coups que l'on sent dans la main, aux mêmes instants que l'image.
    private func cues(_ stop: Int, after wait: Double) {
        let beats: [(Double, UIImpactFeedbackGenerator.FeedbackStyle)]
        switch stop {
        case 0: beats = [(Road.shutter, .rigid), (Road.packed, .soft)]
        case 1: beats = [(Road.stopLands, .heavy)]
        case 2: beats = [(0.80, .light), (1.40, .light), (2.00, .light), (Road.gateOpens, .soft)]
        default: beats = [(Road.winnerRises, .medium)]
        }
        for (at, style) in beats {
            Task {
                try? await Task.sleep(for: .seconds(wait + at))
                if page == stop, leaving == nil { UIImpactFeedbackGenerator(style: style).impactOccurred() }
            }
        }
    }

    private func start() {
        began = Date()
        arrivals[0] = began
        if let shot = Launch.intro {
            // Film de la présentation : elle avance toute seule.
            guard shot.film else { return }
            for i in 1..<stops.count { Task { try? await Task.sleep(for: .seconds(Double(i) * 5.2)); go(i) } }
            Task { try? await Task.sleep(for: .seconds(21)); finish() }
        } else if !calm {
            cues(0, after: 0)
        }
    }

    private func finish() {
        guard leaving == nil else { return }
        guard !calm else { done(); return }
        withAnimation(.easeIn(duration: 0.35)) { leaving = Date() }
        Task { try? await Task.sleep(for: .seconds(0.85)); done() }
    }
}

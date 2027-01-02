import SwiftUI

// La présentation du premier lancement : quatre scènes sur un même décor.
//   0. les pastilles de la vie (rendez-vous, tâches, billets…) tournent autour du calendrier ;
//   1. elles s'envolent et se posent chacune sur leur jour ;
//   2. le calendrier devient un téléphone : la rosace s'ouvre sous un doigt, qui glisse et relâche ;
//   3. l'iPhone Duo se déplie, la liste à gauche et le détail à droite (ailleurs, le détail monte sur la liste).
// Chaque image ne dépend que du temps écoulé depuis l'entrée dans chaque scène : rien ne saute quand on passe vite
// d'une scène à l'autre, et les captures peuvent s'arrêter à un instant précis (`-shot intro-2-230`).

// MARK: - Le mouvement

/// Les instants où tombent les gestes, partagés entre le dessin et les petites vibrations.
enum IntroTiming {
    static let flight = 0.95
    static func takeoff(_ i: Int) -> Double { 0.12 + 0.1 * Double(i) }
    static func landing(_ i: Int) -> Double { takeoff(i) + flight }
    /// Le doigt touche une ligne de la liste, puis le détail arrive.
    static func tap(_ duo: Bool) -> Double { duo ? 1.75 : 0.95 }
    static func detail(_ duo: Bool) -> Double { tap(duo) + 0.12 }
    static func banner(_ duo: Bool) -> Double { detail(duo) + 1.7 }
    /// La rosace s'ouvre, puis le doigt relâche sur un secteur (premier tour).
    static let bloom = 1.3, release = 3.15
    /// Où reprend cette scène quand on change de main : le téléphone est déjà là.
    static let handed = 0.62
    /// L'iPhone Duo est à plat.
    static let flat = 1.25
    /// Le film : le temps passé dans chaque scène.
    static let film: [Double] = [4.0, 3.6, 5.6, 6.4]
}

// MARK: - La page

struct IntroView: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var scene = Launch.introPose?.scene ?? 0
    @State private var entered: [Date?] = [Date(), nil, nil, nil]
    @State private var leaving = false
    /// Combien de fois on a changé de main : la scène de la rosace recommence, et ses bruits avec elle.
    @State private var turns = 0

    static let count = 4
    /// La scène où la rosace s'ouvre.
    static let wheelScene = 2

    var body: some View {
        // Assez large : le décor à gauche, les mots à droite (de part et d'autre du pli). Sinon l'un au-dessus de l'autre.
        // C'est le même décor dans les deux cas : on peut plier ou déplier pendant la présentation.
        let side = screen.size.width >= 700 && screen.size.width > screen.size.height * 1.1
        let layout = side ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        ZStack(alignment: .topLeading) {
            Theme.bg.contentShape(Rectangle())
            layout {
                stage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, side ? 0 : screen.headerTop + (screen.cornerCamera == nil && screen.size.height < 720 ? 36 : 10))
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    if side { Spacer(minLength: 0) }
                    words
                    if side { Spacer(minLength: 0) }
                    foot(side)
                }
                .frame(maxWidth: side ? screen.size.width / 2 : .infinity)
            }
            skip
        }
        .frame(width: screen.size.width, height: screen.size.height)
        // À la fin, la page prend la couleur du bouton rond et se referme dedans : l'appli est dessous.
        .overlay(Theme.accent.opacity(leaving && !calm ? 1 : 0).animation(.easeIn(duration: 0.34).delay(0.14), value: leaving))
        .clipShape(FoldShape(closing: leaving && !calm ? 1 : 0, target: screen.fabCenter))
        .opacity(leaving && calm ? 0 : 1)
        .allowsHitTesting(!leaving)
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            if value.translation.width < -50, scene < IntroView.count - 1 { next() }
        })
        .accessibilityAddTraits(.isModal)
        .onAppear { entered[0] = Date() }
        .task(id: [scene, turns]) { await feel() }
        .task { await playFilm() }
    }

    // MARK: Le décor

    private var stage: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: calm || Launch.introPose != nil)) { line in
                IntroStage(times: times(line.date), size: geo.size, duo: screen.duo, lefty: screen.lefty, still: calm)
            }
            .id(calm ? scene : 0)
            .transition(.opacity)
        }
        .animation(calm ? .easeInOut(duration: 0.3) : nil, value: scene)
    }

    /// Le temps écoulé depuis l'entrée dans chaque scène (négatif : pas encore vue).
    private func times(_ now: Date) -> [Double] {
        if let pose = Launch.introPose {
            return (0..<IntroView.count).map { $0 < pose.scene ? 30 : ($0 == pose.scene ? pose.time : -1) }
        }
        if calm { return (0..<IntroView.count).map { $0 <= scene ? 30 : -1 } }
        return entered.map { date in date.map { max(0, now.timeIntervalSince($0)) } ?? -1 }
    }

    // MARK: Les mots

    private var titles: [(String, String)] {
        [
            (L("Toute votre vie,\nau même endroit"), L("Rendez-vous, tâches, notes, billets et trajets, dans un seul calendrier.")),
            (L("Chaque chose\ntrouve son jour"), L("Notez-la une fois : elle est à sa place, et un rappel arrive au bon moment.")),
            (L("Tout sous\nvotre pouce"), L("Un bouton, une rosace : glissez vers ce que vous voulez, relâchez, c’est fait.")),
            screen.duo
                ? (L("Ouvrez,\ntout est là"), L("La liste à gauche, le détail à droite. L’itinéraire, la réservation et le billet à un toucher."))
                : (L("Prêt avant\nde partir"), L("L’itinéraire, la réservation et le billet à un toucher.")),
        ]
    }

    /// Les quatre textes sont empilés : la place ne change pas d'une scène à l'autre.
    private var words: some View {
        ZStack(alignment: .top) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, text in
                VStack(spacing: 10) {
                    Text(text.0)
                        .font(Theme.font(29, .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(text.1)
                        .font(Theme.font(15.5))
                        .foregroundStyle(Theme.ink2)
                        .lineSpacing(2)
                    if index == IntroView.wheelScene { hands.padding(.top, 6) }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(index == scene ? 1 : 0)
                .offset(y: index == scene || calm ? 0 : (index < scene ? -10 : 12))
                // L'ancien titre s'efface d'abord, le nouveau monte ensuite : jamais deux textes l'un sur l'autre.
                .animation(index == scene ? .easeOut(duration: 0.34).delay(0.13) : .easeIn(duration: 0.13), value: scene)
                .accessibilityHidden(index != scene)
                .allowsHitTesting(index == scene)
            }
        }
        .frame(maxWidth: 360)
        .padding(.horizontal, 24)
    }

    /// De quelle main on tient le téléphone : le bouton rond passe aussitôt de ce côté, dans le décor comme dans l'appli.
    private var hands: some View {
        Segmented(options: [(true, L("Main gauche")), (false, L("Main droite"))], selected: store.settings.fabLeft) { left in
            store.settings.fabLeft = left
            store.touch()
            // Le bouton réapparaît de l'autre côté et le doigt recommence ; le téléphone, lui, reste en place.
            guard scene == IntroView.wheelScene else { return }
            entered[scene] = Date().addingTimeInterval(-IntroTiming.handed)
            turns += 1
        }
    }

    private func foot(_ side: Bool) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: 7) {
                ForEach(0..<IntroView.count, id: \.self) { index in
                    Capsule()
                        .fill(index == scene ? Theme.accent : Theme.ink3.opacity(0.35))
                        .frame(width: index == scene ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: scene)
            .accessibilityHidden(true)
            Tap({ next() }) {
                Text(scene == IntroView.count - 1 ? L("C’est parti") : L("Continuer"))
                    .font(Theme.font(17, .semibold))
                    .foregroundStyle(Theme.bg)
                    .frame(maxWidth: 420)
                    .frame(height: 54)
                    .background(Capsule().fill(Theme.ink))
            }
        }
        .padding(.top, 20)
        .padding(.horizontal, 24)
        .padding(.bottom, max(screen.bottom, 14) + (side ? 14 : 6))
    }

    private var skip: some View {
        // En haut à droite ; à gauche sur l'iPhone Duo fermé, où l'appareil photo occupe ce coin.
        let left = !screen.wide && screen.cornerCamera != nil
        let edge: CGFloat = screen.wide && screen.duo ? 100 : 20
        return Tap({ finish() }) {
            Text(L("Passer"))
                .font(Theme.font(15.5, .medium))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 6)
                .frame(height: 44)
        }
        .opacity(scene == IntroView.count - 1 ? 0 : 1)
        .allowsHitTesting(scene < IntroView.count - 1)
        .accessibilityHidden(scene == IntroView.count - 1)
        .animation(.easeOut(duration: 0.2), value: scene)
        .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        .padding(left ? .leading : .trailing, edge)
        .padding(.top, screen.headerTop)
    }

    // MARK: Avancer

    private func next() {
        guard !leaving else { return }
        guard scene < IntroView.count - 1 else { finish(); return }
        Haptic.tap()
        entered[scene + 1] = Date()
        scene += 1
    }

    private func finish() {
        guard !leaving else { return }
        Haptic.tap()
        store.settings.introSeen = true
        store.touch()
        withAnimation(calm ? .easeInOut(duration: 0.3) : .timingCurve(0.6, 0, 0.2, 1, duration: 0.62)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + (calm ? 0.32 : 0.64)) { ui.intro = false }
    }

    /// Une petite vibration et un bruit quand une pastille se pose, quand la rosace s'ouvre, et quand le rappel arrive.
    private func feel() async {
        guard !calm, Launch.introPose == nil else { return }
        var past = scene == IntroView.wheelScene && turns > 0 ? IntroTiming.handed : 0
        func wait(until time: Double) async -> Bool {
            try? await Task.sleep(for: .seconds(max(0, time - past)))
            past = time
            return !Task.isCancelled
        }
        if scene == 1 {
            for index in IntroStage.chips.indices {
                guard await wait(until: IntroTiming.landing(index)) else { return }
                Haptic.tick()
                Sound.sector(index).play()
            }
        } else if scene == IntroView.wheelScene {
            guard await wait(until: IntroTiming.bloom) else { return }
            Sound.wheelOpen.play()
            guard await wait(until: IntroTiming.release) else { return }
            Sound.chosen.play()
        } else if scene == 3 {
            guard await wait(until: screen.duo ? IntroTiming.flat : IntroTiming.detail(false)) else { return }
            (screen.duo ? Sound.flat : Sound.page).play()
            guard await wait(until: IntroTiming.banner(screen.duo) + 0.3) else { return }
            Haptic.tap()
            Sound.noted.play()
        }
    }

    /// `-shot intro-film` : la présentation se déroule seule, pour la filmer.
    private func playFilm() async {
        guard Launch.introFilm else { return }
        for time in IntroTiming.film {
            try? await Task.sleep(for: .seconds(time))
            if Task.isCancelled { return }
            next()
        }
    }
}

// MARK: - Le décor

struct IntroStage: View {
    let times: [Double]
    let size: CGSize
    let duo: Bool
    /// Mode gaucher : le bouton et la rosace du décor sont à gauche.
    let lefty: Bool
    /// Animations réduites : une image fixe par scène.
    let still: Bool

    struct Chip {
        let icon: String
        let color: Color
        let day: Int
    }

    static let chips: [Chip] = [
        Chip(icon: "calendar", color: Theme.accent, day: 11),
        Chip(icon: "ticket.fill", color: Theme.tagColors[7], day: 19),
        Chip(icon: "checklist", color: Theme.orange, day: 6),
        Chip(icon: "tram.fill", color: Theme.tagColors[3], day: 23),
        Chip(icon: "note.text", color: Theme.tagColors[0], day: 15),
        Chip(icon: "birthday.cake.fill", color: Theme.tagColors[1], day: 2),
        Chip(icon: "photo.fill", color: Theme.tagColors[4], day: 27),
    ]
    /// Ce que le doigt ajoute avec la rosace, dans l'ordre de l'anneau du centre.
    static let added: [Chip] = [
        Chip(icon: "calendar", color: Theme.accent, day: 13),
        Chip(icon: "checklist", color: Theme.orange, day: 21),
        Chip(icon: "note.text", color: Theme.tagColors[0], day: 9),
        Chip(icon: "doc.text.fill", color: Theme.tagColors[4], day: 25),
    ]

    // Les mesures, dans un décor de 380 sur 400.
    static let pageWidth: CGFloat = 258
    static let calendarHeight: CGFloat = 272
    static let phoneHeight: CGFloat = 375
    static let cell: CGFloat = 34
    static let orbitSide: CGFloat = 47
    static let landedSide: CGFloat = 25
    static let loop = 4.4

    private var u: CGFloat { max(0.3, min(size.width / 380, size.height / 400, 1.7)) }
    private var t0: Double { times[0] }
    private var t1: Double { times[1] }
    private var t2: Double { times[2] }
    private var t3: Double { times[3] }

    private var pageHeight: CGFloat {
        let p = CGFloat(Ease.inOut(Ease.part(t2, 0, 0.6)))
        return IntroStage.calendarHeight + (IntroStage.phoneHeight - IntroStage.calendarHeight) * p
    }

    /// L'ouverture de l'iPhone Duo, de 0 (fermé) à 1 (à plat).
    private var opening: Double { duo ? Ease.inOut(Ease.part(t3, 0.3, 1.1)) : 0 }

    private var zoom: CGFloat {
        let entrance = 0.85 + 0.15 * Ease.back(Ease.part(t0, 0, 0.6))
        let calendar = Ease.mix(0.8, 1, Ease.inOut(Ease.part(t1, 0, 0.7)))
        let phone = Ease.mix(1, 0.7, duo ? Ease.inOut(Ease.part(t3, 0.15, 0.9)) : 0)
        return CGFloat(entrance * calendar * phone)
    }

    var body: some View {
        ZStack {
            glow
            pages
            flying
            ripples
            finger
            banner
        }
        .frame(width: size.width, height: size.height)
    }

    private var glow: some View {
        let breath = 1 + 0.05 * sin(t0 * 0.9)
        return Circle()
            .fill(RadialGradient(colors: [Theme.accent.opacity(0.16), Theme.accent.opacity(0)], center: .center,
                                 startRadius: 20 * u, endRadius: 210 * u))
            .frame(width: 420 * u, height: 420 * u)
            .scaleEffect(CGFloat(breath * Ease.out(Ease.part(t0, 0, 0.8))))
    }

    // MARK: La page, qui devient un téléphone, qui se déplie

    private var pages: some View {
        let calm = still ? 0 : 1 - Ease.part(t1, 0, 0.6)          // le balancement s'arrête avant que tout se pose
        let shift = CGFloat(opening) * IntroStage.pageWidth * u * zoom / 2
        let turn = -180 * opening
        return ZStack {
            if duo && t3 > 0 {
                slab(left: 1 - opening, right: 1) {
                    IntroDetail(u: u, time: t3 - IntroTiming.detail(true), camera: true)
                }
                .overlay(slabShape(left: 1 - opening, right: 1).fill(Color.black.opacity(0.35 * (1 - opening))))
            }
            Group {
                if turn > -90 {
                    slab(left: 1 - opening, right: 1) { front }
                } else {
                    // Le dos du volet : dessiné à l'envers, il est à l'endroit une fois retourné.
                    slab(left: 1, right: 1 - opening) {
                        IntroList(u: u, picked: Ease.part(t3, IntroTiming.tap(true), 0.15))
                    }
                    .scaleEffect(x: -1)
                }
            }
            .overlay(slabShape(left: 1, right: 1).fill(Color.black.opacity(0.28 * sin(opening * .pi))))
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.35)
        }
        .rotation3DEffect(.degrees(4 * sin(t0 * 0.9) * calm), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(6 * cos(t0 * 0.7) * calm), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .scaleEffect(zoom)
        .offset(x: shift)
        .opacity(Ease.part(t0, 0, 0.3))
    }

    private func slabShape(left: Double, right: Double, grow: CGFloat = 0) -> UnevenRoundedRectangle {
        let phone = CGFloat(Ease.part(t2, 0, 0.6))
        let radius = (22 + 8 * phone + grow) * u
        return UnevenRoundedRectangle(topLeadingRadius: radius * CGFloat(left), bottomLeadingRadius: radius * CGFloat(left),
                                      bottomTrailingRadius: radius * CGFloat(right), topTrailingRadius: radius * CGFloat(right),
                                      style: .continuous)
    }

    /// Un écran et son bord. `left` et `right` : 1, un côté arrondi avec son bord ; 0, le côté du pli.
    private func slab<Content: View>(left: Double, right: Double, @ViewBuilder _ content: () -> Content) -> some View {
        let rim = 5 * u * CGFloat(Ease.inOut(Ease.part(t2, 0.05, 0.55)))
        let width = IntroStage.pageWidth * u, height = pageHeight * u
        return content()
            .frame(width: width, height: height, alignment: .top)
            .background(Theme.card)
            .clipShape(slabShape(left: left, right: right))
            .background {
                slabShape(left: left, right: right, grow: 5)
                    .fill(Color.dyn(0x1D1F25, 0x43454E))
                    .padding(.vertical, -rim)
                    .padding(.leading, -rim * CGFloat(left))
                    .padding(.trailing, -rim * CGFloat(right))
                    .opacity(rim > 0 ? 1 : 0)
            }
            .background {
                slabShape(left: left, right: right)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(0.16), radius: 22 * u, y: 12 * u)
            }
    }

    /// L'écran extérieur : le calendrier, puis la rosace.
    private var front: some View {
        let list = duo ? 0 : Ease.part(t3, 0.15, 0.35)
        let rise = duo ? 0 : Ease.out(Ease.part(t3, IntroTiming.detail(false), 0.45))
        return ZStack(alignment: .topLeading) {
            IntroMonth(u: u, month: Cal.key(Cal.startOfMonth(Cal.today)), today: Cal.key(Cal.today))
                .equatable()
            landed
            wheel
            if list > 0 {
                IntroList(u: u, picked: Ease.part(t3, IntroTiming.tap(false), 0.15))
                    .background(Theme.card)
                    .opacity(list)
            }
            if rise > 0 {
                IntroDetail(u: u, time: t3 - IntroTiming.detail(false), camera: false)
                    .background(Theme.card)
                    .offset(y: IntroStage.phoneHeight * u * CGFloat(1 - rise))
            }
            if duo {
                Circle().fill(Color.black).frame(width: 13 * u, height: 13 * u)
                    .position(x: (IntroStage.pageWidth - 21) * u, y: 21 * u)
                    .opacity(Ease.part(t2, 0.3, 0.3))
            }
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    // MARK: Les pastilles

    /// Le centre de la case d'un jour, dans la page.
    private func spot(_ day: Int) -> CGPoint {
        let first = Cal.startOfMonth(Cal.today)
        let lead = Cal.daysBetween(Cal.startOfWeek(first), first)
        let free = day == Cal.parts(Cal.today).d ? day + 1 : day      // la case d'aujourd'hui reste visible
        let index = lead + free - 1
        return IntroMonth.center(column: index % 7, row: index / 7)
    }

    /// Un point de la page, vu depuis le milieu du décor.
    private func onStage(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - IntroStage.pageWidth / 2) * zoom, y: (p.y - pageHeight / 2) * zoom)
    }

    /// La place d'une pastille qui tourne : un ovale un peu carré, qui épouse la page, penché et mouvant.
    private func orbit(_ i: Int) -> (point: CGPoint, depth: Double) {
        let turn = Double(i) / Double(IntroStage.chips.count) * 2 * .pi + t0 * 2 * .pi / 26 - 0.5
        let c = cos(turn), s = sin(turn)
        let x = 157 * (c < 0 ? -1 : 1) * pow(abs(c), 0.72)
        let y = 156 * (s < 0 ? -1 : 1) * pow(abs(s), 0.72)
        let tilt = (-7 + 3 * sin(t0 * 0.45)) * .pi / 180
        let bob = 4 * sin(t0 * 1.4 + Double(i) * 1.9)
        return (CGPoint(x: x * cos(tilt) - y * sin(tilt), y: x * sin(tilt) + y * cos(tilt) + bob), sin(t0 * 0.8 + Double(i) * 1.3))
    }

    private var flying: some View {
        ForEach(IntroStage.chips.indices, id: \.self) { i in
            let chip = IntroStage.chips[i]
            if t1 < IntroTiming.landing(i) {
                let arrival = Ease.part(t0, 0.25 + 0.07 * Double(i), 0.75)
                let away = orbit(i)
                let start = CGPoint(x: away.point.x * CGFloat(Ease.back(arrival)), y: away.point.y * CGFloat(Ease.back(arrival)))
                let p = Ease.inOut(Ease.part(t1, IntroTiming.takeoff(i), IntroTiming.flight))
                let flat = Ease.mix(start, onStage(spot(chip.day)), p)
                let lift = -52 * sin(p * .pi)
                let side = Ease.mix(Double(IntroStage.orbitSide) * (1 + 0.05 * away.depth), Double(IntroStage.landedSide), p)
                let swell = 1 + 0.22 * sin(p * .pi)
                IntroChip(icon: chip.icon, color: chip.color, side: CGFloat(side * swell) * u, lift: 1 - p)
                    .rotationEffect(.degrees(6 * sin(t0 * 1.1 + Double(i)) * (1 - p) - 14 * sin(p * .pi)))
                    .scaleEffect(CGFloat(0.3 + 0.7 * arrival))
                    .opacity(Ease.part(arrival, 0, 0.3) * (1 - Ease.part(t3, 0, 0.2)))
                    .offset(x: flat.x * u, y: (flat.y + CGFloat(lift)) * u)
            }
        }
    }

    /// Les pastilles posées : elles font partie de la page, et la suivent.
    private var landed: some View {
        ZStack(alignment: .topLeading) {
            ForEach(IntroStage.chips.indices, id: \.self) { i in
                if t1 >= IntroTiming.landing(i) {
                    let q = Ease.part(t1, IntroTiming.landing(i), 0.45)
                    settled(IntroStage.chips[i], scale: 1 + 0.3 * sin(q * .pi) * (1 - q))
                }
            }
            ForEach(IntroStage.added.indices, id: \.self) { i in
                let pop = addition(i)
                if pop > 0 { settled(IntroStage.added[i], scale: Ease.back(pop)) }
            }
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    private func settled(_ chip: Chip, scale: Double) -> some View {
        let p = spot(chip.day)
        return IntroChip(icon: chip.icon, color: chip.color, side: IntroStage.landedSide * u, lift: 0)
            .scaleEffect(CGFloat(scale))
            .position(x: p.x * u, y: p.y * u)
    }

    /// L'onde qui part d'une pastille au moment où elle se pose.
    private var ripples: some View {
        ZStack {
            ForEach(IntroStage.chips.indices, id: \.self) { i in
                ripple(IntroStage.chips[i], Ease.part(t1, IntroTiming.landing(i), 0.6))
            }
            ForEach(IntroStage.added.indices, id: \.self) { i in
                ripple(IntroStage.added[i], addition(i))
            }
        }
        .opacity(still ? 0 : 1 - Ease.part(t3, 0, 0.15))
    }

    @ViewBuilder private func ripple(_ chip: Chip, _ q: Double) -> some View {
        if q > 0 && q < 1 {
            let p = onStage(spot(chip.day))
            Circle()
                .strokeBorder(chip.color.opacity(0.7 * (1 - q)), lineWidth: 2.5 * u)
                .frame(width: 26 * u, height: 26 * u)
                .scaleEffect(CGFloat(0.7 + 1.5 * Ease.out(q)))
                .offset(x: p.x * u, y: p.y * u)
        }
    }

    // MARK: La rosace

    /// Où en est le doigt : combien de fois il a déjà ajouté quelque chose, et l'instant de ce tour-ci.
    private var beat: (round: Int, time: Double) {
        if t2 < 0 { return (0, -1) }
        if still { return (0, 1.9) }
        let time = t2 - 0.75
        if time < 0 { return (0, -1) }
        let round = Int(time / IntroStage.loop)
        return (round, time - Double(round) * IntroStage.loop)
    }

    /// L'arrivée, de 0 à 1, de la pastille ajoutée au tour `i`.
    private func addition(_ i: Int) -> Double {
        let now = beat
        if now.round > i { return 1 }
        return now.round == i ? Ease.part(now.time, 2.75, 0.5) : 0
    }

    private var wheelGeometry: WheelGeometry {
        let scale: CGFloat = 0.68
        let radius = 164 * scale
        let x = lefty ? radius + 16 : IntroStage.pageWidth - radius - 16
        return WheelGeometry(center: CGPoint(x: x, y: IntroStage.phoneHeight - radius - 12),
                             scale: scale, outerCount: 9, mirrored: lefty)
    }

    /// Le bouton rond, dans l'ouverture de la rosace, comme dans l'appli.
    private var button: CGPoint { wheelGeometry.point(radius: 128, degrees: -38) }

    private var fade: Double { 1 - Ease.part(t3, 0, 0.2) }

    /// Le doigt, dans la page.
    private var touch: CGPoint {
        let time = beat.time
        let target = wheelGeometry.innerLabel(beat.round % IntroStage.added.count)
        let side: CGFloat = lefty ? -1 : 1
        if time < 1.0 {
            let far = CGPoint(x: button.x + 26 * side, y: button.y + 74)
            return Ease.mix(far, button, Ease.out(Ease.part(time, 0, 0.42)))
        }
        let p = Ease.inOut(Ease.part(time, 1.0, 0.75))
        let flat = Ease.mix(button, target, p)
        return CGPoint(x: flat.x + side * CGFloat(16 * sin(p * .pi)), y: flat.y - CGFloat(20 * sin(p * .pi)))
    }

    private var hot: WheelHit {
        let time = beat.time
        return time > 1.05 && time < 2.7 ? wheelGeometry.hit(touch, loose: true) : .outside
    }

    private var wheel: some View {
        let geo = wheelGeometry
        let time = beat.time
        let bloom = time - 0.55
        let closing = 1 - Ease.out(Ease.part(time, 2.45, 0.24))
        let shown = bloom > 0 ? closing * fade : 0
        let press = 1 - 0.14 * Ease.part(time, 0.42, 0.1) + 0.14 * Ease.part(time, 0.62, 0.14)
        let inner = WheelMenu.inner
        let outer = WheelMenu.outer(screen: .calendar, mode: .month)
        let aim = hot
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.3 * Ease.part(bloom, 0, 0.25) * shown)
            if shown > 0 {
                ZStack(alignment: .topLeading) {
                    ForEach(inner.indices, id: \.self) { i in
                        petal(geo, inner: true, index: i, icon: inner[i].icon, on: aim == .inner(i), bloom: bloom - 0.022 * Double(i))
                    }
                    ForEach(outer.indices, id: \.self) { j in
                        petal(geo, inner: false, index: j, icon: outer[j].icon, on: aim == .outer(j), bloom: bloom - 0.07 - 0.024 * Double(j))
                    }
                    Image(systemName: "xmark")
                        .font(.system(size: 10 * u, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 24 * u, height: 24 * u)
                        .background(Circle().fill(Theme.wheel))
                        .opacity(Ease.part(bloom, 0.05, 0.2))
                        .position(x: geo.center.x * u, y: geo.center.y * u)
                    Text(hint(aim, inner, outer))
                        .font(.system(size: 12.5 * u, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 12 * u)
                        .padding(.vertical, 6 * u)
                        .background(Capsule().fill(Theme.wheel).shadow(color: .black.opacity(0.15), radius: 6 * u, y: 2 * u))
                        .opacity(Ease.part(bloom, 0.25, 0.2))
                        .position(x: geo.center.x * u, y: (geo.center.y - geo.r4 - 18) * u)
                }
                .scaleEffect(CGFloat(0.4 + 0.6 * closing),
                             anchor: UnitPoint(x: button.x / IntroStage.pageWidth, y: button.y / IntroStage.phoneHeight))
                .opacity(shown)
            }
            Circle()
                .fill(Theme.accent)
                .overlay(Image(systemName: "plus").font(.system(size: 17 * u, weight: .medium)).foregroundStyle(.white))
                .frame(width: 36 * u, height: 36 * u)
                .shadow(color: Theme.accent.opacity(0.4), radius: 6 * u, y: 3 * u)
                .scaleEffect(CGFloat(press * Ease.back(Ease.part(t2, 0.4, 0.45))))
                .opacity(Ease.part(t2, 0.4, 0.1) * fade)
                .position(x: button.x * u, y: button.y * u)
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    /// Un secteur qui s'ouvre : il grandit depuis le moyeu en tournant, comme un pétale.
    private func petal(_ geo: WheelGeometry, inner: Bool, index: Int, icon: String, on: Bool, bloom: Double) -> some View {
        let p = Ease.part(bloom, 0, 0.42)
        let grow = CGFloat(0.3 + 0.7 * Ease.back(p))
        let turn = 55 * (1 - Ease.out(p))
        let angles = inner ? geo.innerAngles(index) : geo.outerAngles(index)
        let near = (inner ? geo.r1 : geo.r3) * grow, far = (inner ? geo.r2 : geo.r4) * grow
        let points = geo.sector(inner: near, outer: far, from: angles.from - turn, to: angles.to - turn, gap: 1.2)
            .map { CGPoint(x: $0.x * u, y: $0.y * u) }
        let middle = geo.point(radius: (near + far) / 2 + 1, degrees: (angles.from + angles.to) / 2 - turn)
        return ZStack(alignment: .topLeading) {
            SectorShape(points: points).fill(on ? Theme.accent : Theme.wheel)
            Image(systemName: icon)
                .font(.system(size: (inner ? 16 : 13.5) * u, weight: .medium))
                .foregroundStyle(on ? Color.white : Theme.ink)
                .position(x: middle.x * u, y: middle.y * u)
        }
        .opacity(Ease.part(bloom, 0, 0.12))
    }

    private func hint(_ aim: WheelHit, _ inner: [WheelItem], _ outer: [WheelItem]) -> String {
        switch aim {
        case .inner(let i) where i < inner.count: return inner[i].label
        case .outer(let j) where j < outer.count: return outer[j].label
        default: return L("Relâchez sur un secteur")
        }
    }

    // MARK: Le doigt

    private var finger: some View {
        ZStack {
            onWheel
            onRow
        }
    }

    @ViewBuilder private var onWheel: some View {
        let time = beat.time
        let seen = Ease.part(time, 0, 0.22) * (1 - Ease.part(time, 2.35, 0.25)) * fade
        if seen > 0 {
            let place = onStage(touch)
            dot(seen, press: Ease.part(time, 0.42, 0.1) - Ease.part(time, 2.3, 0.12))
                .offset(x: place.x * u, y: place.y * u)
        }
    }

    /// Il touche la première ligne de la liste.
    @ViewBuilder private var onRow: some View {
        let tap = IntroTiming.tap(duo)
        let seen = Ease.part(t3, tap - 0.45, 0.2) * (1 - Ease.part(t3, tap + 0.2, 0.25))
        if seen > 0 && !still {
            let place = onStage(CGPoint(x: IntroStage.pageWidth * 0.62, y: IntroList.rowCenter(0)))
            let left: CGFloat = duo ? -IntroStage.pageWidth * zoom / 2 : 0
            let glide = CGFloat(1 - Ease.out(Ease.part(t3, tap - 0.45, 0.4)))
            dot(seen, press: Ease.part(t3, tap - 0.08, 0.1) - Ease.part(t3, tap + 0.1, 0.12))
                .offset(x: (place.x + left + 20 * glide) * u, y: (place.y + 46 * glide) * u)
        }
    }

    private func dot(_ seen: Double, press: Double) -> some View {
        Circle()
            .fill(Theme.ink.opacity(0.2 + 0.12 * press))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2 * u))
            .frame(width: 36 * u, height: 36 * u)
            .shadow(color: .black.opacity(0.2), radius: 5 * u, y: 2 * u)
            .scaleEffect(CGFloat(1.2 - 0.32 * press))
            .opacity(seen)
    }

    // MARK: Le rappel

    @ViewBuilder private var banner: some View {
        let p = Ease.part(t3, IntroTiming.banner(duo), 0.7)
        if p > 0 {
            let rest: Double = duo ? -160 : -150
            IntroBanner(u: u)
                .offset(y: CGFloat(Ease.mix(-250, rest, Ease.back(p))) * u)
                .opacity(Ease.part(p, 0, 0.25))
        }
    }
}

// MARK: - Les morceaux

private struct IntroChip: View {
    let icon: String
    let color: Color
    let side: CGFloat
    /// 1 : la pastille flotte, 0 : elle est posée.
    let lift: Double

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.29, style: .continuous)
            .fill(color.gradient)
            .frame(width: side, height: side)
            .overlay(Image(systemName: icon).font(.system(size: side * 0.46, weight: .semibold)).foregroundStyle(.white))
            .shadow(color: color.opacity(0.35 * lift), radius: side * 0.2, y: side * 0.12)
    }
}

/// Le mois en cours, en petit. Il ne change pas d'une image à l'autre : SwiftUI ne le redessine pas.
private struct IntroMonth: View, Equatable {
    let u: CGFloat
    let month: Int
    let today: Int

    static func center(column: Int, row: Int) -> CGPoint {
        CGPoint(x: 10 + IntroStage.cell * (CGFloat(column) + 0.5), y: 60 + IntroStage.cell * (CGFloat(row) + 0.5))
    }

    var body: some View {
        let days = Cal.monthGrid(Cal.date(key: month))
        ZStack(alignment: .topLeading) {
            Text(Fmt.month(Cal.date(key: month)))
                .font(.system(size: 16.5 * u, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.leading, 18 * u)
                .padding(.top, 13 * u)
            ForEach(0..<7, id: \.self) { column in
                Text(Fmt.weekdayLetter(Cal.weekdayOrder[column]))
                    .font(.system(size: 9.5 * u, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
                    .position(x: IntroMonth.center(column: column, row: 0).x * u, y: 49 * u)
            }
            ForEach(0..<42, id: \.self) { index in
                number(days[index], IntroMonth.center(column: index % 7, row: index / 7))
            }
            // Le bas de l'écran, visible quand le calendrier devient un téléphone.
            VStack(spacing: 0) {
                row("09:30", Samples.s("Aquarium en famille", "Family trip to the aquarium", "家族で水族館", "Familienausflug ins Aquarium"), Theme.tagColors[0])
                row("17:00", Samples.s("Léa – piano", "Lily – piano", "ゆい ピアノ", "Lena – Klavier"), Theme.tagColors[3])
            }
            .padding(.horizontal, 14 * u)
            .padding(.top, 278 * u)
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    private func number(_ day: Date, _ center: CGPoint) -> some View {
        let key = Cal.key(day)
        let inside = key / 100 == month / 100
        return Text(String(key % 100))
            .font(.system(size: 12 * u, weight: key == today ? .bold : .medium))
            .foregroundStyle(key == today ? Color.white : (inside ? Theme.ink : Theme.ink3.opacity(0.5)))
            .frame(width: 25 * u, height: 25 * u)
            .background(Circle().fill(key == today ? Theme.accent : Color.clear))
            .position(x: center.x * u, y: center.y * u)
    }

    private func row(_ time: String, _ title: String, _ color: Color) -> some View {
        HStack(spacing: 8 * u) {
            Capsule().fill(color).frame(width: 3 * u, height: 22 * u)
            Text(time).font(.system(size: 11 * u, weight: .semibold)).foregroundStyle(Theme.ink2).monospacedDigit()
            Text(title).font(.system(size: 12 * u, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(height: 38 * u)
    }
}

/// La liste du jour : l'écran de gauche une fois le téléphone ouvert.
private struct IntroList: View {
    let u: CGFloat
    /// La première ligne, touchée par le doigt.
    let picked: Double

    static let top: CGFloat = 62
    static let row: CGFloat = 58
    static func rowCenter(_ index: Int) -> CGFloat { top + row * (CGFloat(index) + 0.5) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Aujourd’hui"))
                .font(.system(size: 18 * u, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.leading, 18 * u)
                .frame(height: IntroList.top * u)
            line("09:30", Samples.s("Aquarium en famille", "Family trip to the aquarium", "家族で水族館", "Familienausflug ins Aquarium"),
                 Samples.s("Aquarium du Port", "Harbor Aquarium", "みなと水族館", "Hafen-Aquarium"), "calendar", Theme.accent)
                .background(RoundedRectangle(cornerRadius: 13 * u, style: .continuous).fill(Theme.accentSoft.opacity(picked)).padding(.horizontal, 8 * u))
            line("13:30", Samples.s("Hugo – vaccin", "Noah – vaccination", "そうた 予防接種", "Ben – Impfung"),
                 Samples.s("Cabinet des Tilleuls", "Greenleaf Pediatrics", "みどり小児科", "Praxis Lindenhof"), "calendar", Theme.tagColors[3])
            line("15:00", Samples.s("Poster le colis", "Mail the parcel", "荷物を発送", "Paket abschicken"), nil, "checklist", Theme.orange)
            line("17:00", Samples.s("Léa – piano", "Lily – piano", "ゆい ピアノ", "Lena – Klavier"), nil, "calendar", Theme.tagColors[1])
            line("", Samples.s("Idées de cadeaux", "Gift ideas", "プレゼントの候補", "Geschenkideen"), nil, "note.text", Theme.tagColors[0])
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    private func line(_ time: String, _ title: String, _ place: String?, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 11 * u) {
            IntroChip(icon: icon, color: color, side: 32 * u, lift: 0)
            VStack(alignment: .leading, spacing: 2 * u) {
                Text(title).font(.system(size: 13.5 * u, weight: .semibold)).foregroundStyle(Theme.ink)
                if let place { Text(place).font(.system(size: 11 * u)).foregroundStyle(Theme.ink2) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(time).font(.system(size: 11.5 * u, weight: .semibold)).foregroundStyle(Theme.ink2).monospacedDigit()
        }
        .padding(.horizontal, 18 * u)
        .frame(height: IntroList.row * u)
    }
}

/// Le détail d'un rendez-vous, dont les éléments arrivent l'un après l'autre.
private struct IntroDetail: View {
    let u: CGFloat
    /// Le temps écoulé depuis que la ligne a été touchée.
    let time: Double
    let camera: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                IntroChip(icon: "calendar", color: Theme.accent, side: 44 * u, lift: 0)
                    .modifier(IntroArrival(u: u, p: Ease.part(time, 0, 0.35)))
                Text(Samples.s("Aquarium en famille", "Family trip to the aquarium", "家族で水族館", "Familienausflug ins Aquarium"))
                    .font(.system(size: 19 * u, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12 * u)
                    .modifier(IntroArrival(u: u, p: Ease.part(time, 0.07, 0.35)))
                Text(verbatim: "09:30 – 12:30 · " + Samples.s("Aquarium du Port", "Harbor Aquarium", "みなと水族館", "Hafen-Aquarium"))
                    .font(.system(size: 12 * u, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 5 * u)
                    .modifier(IntroArrival(u: u, p: Ease.part(time, 0.14, 0.35)))
                HStack(spacing: 7 * u) {
                    Image(systemName: "tram.fill").font(.system(size: 12 * u, weight: .semibold))
                    Text(verbatim: "08:40 → 09:20").font(.system(size: 12.5 * u, weight: .semibold)).monospacedDigit()
                }
                .foregroundStyle(Theme.purple)
                .padding(.horizontal, 12 * u)
                .frame(height: 34 * u)
                .background(RoundedRectangle(cornerRadius: 11 * u, style: .continuous).fill(Theme.purple.opacity(0.13)))
                .padding(.top, 14 * u)
                .modifier(IntroArrival(u: u, p: Ease.part(time, 0.21, 0.35)))
                Spacer(minLength: 0)
                VStack(spacing: 8 * u) {
                    pill("map.fill", L("Itinéraire"), Theme.accent, 0)
                    pill("link", L("Réservation"), Theme.tagColors[3], 1)
                    pill("ticket.fill", L("Billet"), Theme.tagColors[7], 2)
                }
            }
            .padding(.horizontal, 20 * u)
            .padding(.top, 26 * u)
            .padding(.bottom, 24 * u)
            if camera {
                Circle().fill(Color.black).frame(width: 13 * u, height: 13 * u)
                    .position(x: (IntroStage.pageWidth - 21) * u, y: 21 * u)
            }
        }
        .frame(width: IntroStage.pageWidth * u, height: IntroStage.phoneHeight * u, alignment: .topLeading)
    }

    private func pill(_ icon: String, _ text: String, _ color: Color, _ rank: Int) -> some View {
        let p = Ease.part(time, 0.45 + 0.13 * Double(rank), 0.45)
        return HStack(spacing: 8 * u) {
            Image(systemName: icon).font(.system(size: 13 * u, weight: .semibold))
            Text(text).font(.system(size: 14 * u, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 40 * u)
        .background(Capsule().fill(color.gradient))
        .scaleEffect(CGFloat(0.6 + 0.4 * Ease.back(p)))
        .opacity(Ease.part(p, 0, 0.3))
    }
}

private struct IntroArrival: ViewModifier {
    let u: CGFloat
    let p: Double

    func body(content: Content) -> some View {
        content
            .opacity(p)
            .offset(y: 14 * u * CGFloat(1 - Ease.out(p)))
    }
}

/// Le rappel qui descend du haut, avec l'icône de l'appli.
private struct IntroBanner: View {
    let u: CGFloat

    var body: some View {
        HStack(spacing: 10 * u) {
            RoundedRectangle(cornerRadius: 9 * u, style: .continuous)
                .fill(Color(hex: 0x3661E3).gradient)
                .frame(width: 36 * u, height: 36 * u)
                .overlay { mark }
            VStack(alignment: .leading, spacing: 1.5 * u) {
                Text(Samples.s("Aquarium en famille", "Family trip to the aquarium", "家族で水族館", "Familienausflug ins Aquarium"))
                    .font(.system(size: 13 * u, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(verbatim: "09:30 · " + Samples.s("Aquarium du Port", "Harbor Aquarium", "みなと水族館", "Hafen-Aquarium"))
                    .font(.system(size: 12 * u))
                    .foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(verbatim: "08:30").font(.system(size: 11 * u)).foregroundStyle(Theme.ink3).monospacedDigit()
        }
        .padding(.horizontal, 12 * u)
        .frame(width: 296 * u, height: 56 * u)
        .background(
            RoundedRectangle(cornerRadius: 20 * u, style: .continuous)
                .fill(Theme.wheel)
                .shadow(color: .black.opacity(0.22), radius: 16 * u, y: 7 * u)
        )
        .overlay(RoundedRectangle(cornerRadius: 20 * u, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.7))
    }

    /// La rosace de l'icône, en tout petit.
    private var mark: some View {
        let geo = WheelGeometry(center: CGPoint(x: 18 * u, y: 18 * u), scale: 0.09 * u, outerCount: 9)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<9, id: \.self) { j in
                SectorShape(points: geo.sector(inner: geo.r3, outer: geo.r4, from: Double(j) * 40, to: Double(j) * 40 + 40, gap: 0.45 * u))
                    .fill(Color.white.opacity(0.75))
            }
            ForEach(0..<6, id: \.self) { i in
                let a = geo.innerAngles(i)
                SectorShape(points: geo.sector(inner: geo.r1, outer: geo.r2, from: a.from, to: a.to, gap: 0.45 * u))
                    .fill(Color.white)
            }
            Circle().fill(Color.white).frame(width: 4.6 * u, height: 4.6 * u).position(x: 18 * u, y: 18 * u)
        }
        .frame(width: 36 * u, height: 36 * u)
    }
}

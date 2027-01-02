import SwiftUI
import UIKit

// L'accueil de l'enfant : le chemin. En haut, ce qu'on fait aujourd'hui, dans la couleur de la sourate, avec un gros
// bouton pour commencer. En dessous, tout le parcours : un nœud par morceau, doré quand il a son étoile, et les deux
// lanternes qui attendent à l'endroit où l'on en est. Un jour sans pratique ne change rien ici : aucun compteur ne
// retombe, aucun reproche ne s'affiche.

struct HomeView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        Group {
            if let child = store.child {
                if screen.wide {
                    // Écran large : aujourd'hui et la semaine sur la page de gauche, le chemin sur celle de droite.
                    Pages {
                        VStack(spacing: 0) {
                            HomeHeader(child: child)
                                .padding(.horizontal, 12)
                                .padding(.top, 10)
                                .padding(.bottom, 12)
                            ScrollView {
                                VStack(spacing: 12) {
                                    CheerCards(child: child)
                                    TodayCards(child: child)
                                    WaitingChip(child: child)
                                    WeekCard(child: child)
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 16)
                            }
                        }
                    } right: {
                        JourneyPath(child: child)
                    }
                } else {
                    VStack(spacing: 0) {
                        HomeHeader(child: child)
                            .besideCamera(18)
                            .padding(.leading, 18)
                            .padding(.top, 6)
                            .padding(.bottom, 10)
                        VStack(spacing: 10) {
                            CheerCards(child: child)
                            TodayCards(child: child)
                            WaitingChip(child: child)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                        .column()
                        JourneyPath(child: child)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .backdrop()
    }
}

/// Sur un écran large, sous la carte du jour : la semaine de l'enfant et ce qu'il sait déjà. Les jours s'ajoutent,
/// ils ne se perdent pas ; un jour vide reste simplement vide.
private struct WeekCard: View {
    @Environment(FamilyStore.self) private var store
    var child: Child

    var body: some View {
        let track = store.state.track(child.id)
        // Les sourates sues : toutes leurs étoiles sont là.
        let known = Journey.path.filter { store.state.stage($0, child.id) == .starred }.count
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow(text: tr("This week", "Cette semaine"))
                WeekDots(days: store.week(child.id), color: Look.coral, size: 24)
                HStack(spacing: 10) {
                    StatTile(title: tr("Stars", "Étoiles"), value: String(track.stars), icon: "star.fill", hue: .gold)
                    StatTile(title: tr("Surahs", "Sourates"), value: String(known), icon: "checkmark", hue: .mint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// L'enfant à l'écran (on en change en appuyant, s'il y en a plusieurs), ses étoiles, ses jours de la semaine, et
/// l'entrée de l'espace parent.
struct HomeHeader: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.screen) private var screen
    var child: Child

    /// Une page de gauche étroite (iPad de 11 pouces tenu droit) : le bouton des parents ne garde que son cadenas,
    /// pour que le prénom reste entier.
    private var snug: Bool { screen.wide && screen.leftPage < 374 }

    private var label: some View {
        HStack(spacing: 10) {
            EmblemView(emblem: child.emblem, tint: child.tint, size: 42)
            Text(child.name).font(Look.display(22)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.6)
            if store.state.kids.count > 1 {
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy)).foregroundStyle(Look.mute)
            }
        }
    }

    private func stat(_ icon: String, _ value: Int, _ color: Color, _ ink: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(value > 0 ? color : Look.edge)
            Text(String(value)).font(Look.font(17, .black)).foregroundStyle(value > 0 ? ink : Look.mute)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    var body: some View {
        let stars = store.state.track(child.id).stars
        let days = store.week(child.id).filter { $0 }.count
        HStack(spacing: 12) {
            if store.state.kids.count > 1 {
                Menu {
                    ForEach(store.state.kids) { kid in
                        Button {
                            store.update { $0.current = kid.id }
                        } label: {
                            Label(kid.name, systemImage: Look.emblem(kid.emblem))
                        }
                    }
                } label: {
                    label
                }
                .accessibilityLabel(tr("Change child", "Changer d'enfant"))
            } else {
                label
            }
            Spacer(minLength: 4)
            stat("star.fill", stars, Look.gold, Look.goldDeep, count(stars, "star", "étoile", ens: "stars", frs: "étoiles"))
            // Les jours de pratique de la semaine : ils s'ajoutent, ils ne se perdent pas.
            stat("flame.fill", days, Look.coral, Look.coralDeep, count(days, "day this week", "jour cette semaine", ens: "days this week", frs: "jours cette semaine"))
            Button {
                Feel.press(0.5)
                nav.parent = .home
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.system(size: snug ? 13 : 11, weight: .heavy))
                    if !snug { Text(tr("Parents", "Parents").uppercased()).font(Look.caps(12)).tracking(0.6) }
                }
                .foregroundStyle(Look.ash)
                .padding(.horizontal, snug ? 0 : 10)
                .frame(width: snug ? 40 : nil, height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Look.line, lineWidth: 2))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.line).offset(y: 3))
                .padding(.bottom, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityLabel(tr("Parents", "Parents"))
        }
    }
}

/// Les encouragements arrivés pour cet enfant.
struct CheerCards: View {
    @Environment(FamilyStore.self) private var store
    var child: Child

    var body: some View {
        let fresh = store.state.freshCheers(to: child.id, Clock.now)
        if let cheer = fresh.last {
            HStack(spacing: 12) {
                Image(systemName: cheer.icon)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Look.ink)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Look.gold))
                VStack(alignment: .leading, spacing: 1) {
                    Text(cheer.text).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                    if !cheer.from.isEmpty {
                        Text(tr("From \(cheer.from)", "De la part de \(cheer.from)")).font(Look.font(14, .medium)).foregroundStyle(Look.ash)
                    }
                }
                Spacer(minLength: 0)
                IconTile(icon: "heart.fill", label: tr("Thank you", "Merci"), size: 44, glaze: .coral) {
                    Feel.success()
                    Fx.cheer.play()
                    withAnimation(.smooth) { store.update { $0.sawCheers(fresh.map(\.id)) } }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.goldSoft))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Look.gold, lineWidth: 2))
        }
    }
}

/// Ce que l'accueil propose aujourd'hui.
struct TodayCards: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    private func start(_ portion: Portion, review: Bool = false, lantern: Int? = nil) {
        Feel.press()
        Fx.tap.play()
        nav.lesson = LessonPlan(child: child.id, portion: portion, review: review, lantern: lantern)
    }

    var body: some View {
        let now = Clock.now
        let today = store.state.today(child.id, now)
        let left = store.state.timeLeft(child.id, now)
        if left == 0 {
            // Le temps de séance du jour est passé : c'est le parent qui décide d'en ajouter.
            PlainCard(eyes: .sleep, title: tr("That's all for today", "C'est tout pour aujourd'hui"),
                      text: tr("You practised well. See you tomorrow!", "Tu as bien travaillé. À demain !"),
                      button: tr("Ask a parent for more time", "Demander plus de temps à un parent")) {
                nav.parent = .time
            }
        } else {
            switch today.main {
            case .lantern(let day):
                let item = Ramadan.item(day)
                LanternCard(day: day, locked: false, text: store.label(item.portion)) {
                    start(item.portion, review: item.review, lantern: day)
                }
            case .lanternLocked(let day):
                LanternCard(day: day, locked: true, text: tr("Lanterns 8 to 30 come with \(Brand.family).", "Les lanternes 8 à 30 sont dans \(Brand.family).")) {
                    nav.parent = .paywall
                }
                // La lanterne est fermée, pas le parcours : ce qui peut se faire reste proposé.
                if let main = store.state.more(child.id, now) { step(main, today: today, child: child) }
            default:
                step(today.main, today: today, child: child)
            }
        }
    }

    @ViewBuilder
    private func step(_ main: Today.Main, today: Today, child: Child) -> some View {
        switch main {
        case .redo(let p):
            SurahCard(surah: p.surah, eyebrow: tr("Once more, together", "Encore une fois, ensemble"), detail: detail(p), button: tr("Start", "Commencer")) { start(p) }
        case .new(let p):
            let first = !store.state.track(child.id).verses.keys.contains { $0.hasPrefix("\(p.surah):") }
            SurahCard(surah: p.surah, eyebrow: first ? tr("New surah", "Nouvelle sourate") : tr("We continue", "On continue"),
                      detail: detail(p), button: tr("Start", "Commencer")) { start(p) }
        case .review(let s):
            SurahCard(surah: s, eyebrow: tr("Review", "Révision"), detail: tr("Recite the whole surah", "Réciter toute la sourate"),
                      button: tr("Recite", "Réciter")) { start(Journey.whole(s), review: true) }
        case .locked(let s):
            PlainCard(eyes: .open, title: tr("The path continues", "Le parcours continue"),
                      text: tr("\(store.name(s)) and the next surahs are guided with \(Brand.family). Their text stays free in Read.",
                               "\(store.name(s)) et les sourates suivantes sont guidées avec \(Brand.family). Leur texte reste gratuit dans Lire."),
                      button: tr("Ask a parent", "Demander à un parent")) { nav.parent = .paywall }
        case .rest:
            PlainCard(eyes: .happy, title: tr("Well done! Today is done", "Bravo ! C'est fait pour aujourd'hui"),
                      text: rest(today), button: more(child).map { _ in tr("A little more?", "Encore un peu ?") }) {
                if let next = more(child) { begin(next) }
            }
        case .finished:
            PlainCard(eyes: .happy, title: tr("You know the whole path!", "Tu connais tout le parcours !"),
                      text: tr("Keep them alive: read and recite them whenever you like.", "Garde-les vivantes : lis-les et récite-les quand tu veux."),
                      button: tr("Read", "Lire")) { nav.tab = .read }
        case .lantern, .lanternLocked:
            EmptyView()
        }
    }

    private func detail(_ p: Portion) -> String {
        if p == Journey.whole(p.surah) { return tr("The whole surah", "Toute la sourate") }
        let text = Say.verses(p)
        return text.prefix(1).uppercased() + String(text.dropFirst())
    }

    private func rest(_ today: Today) -> String {
        if let opens = today.opens {
            return tr("The next surah opens on \(Say.weekday(opens)). Until then, we keep this one alive.",
                      "La prochaine sourate s'ouvre \(Say.weekday(opens)). D'ici là, on garde celle-ci vivante.")
        }
        return tr("See you tomorrow!", "À demain !")
    }

    /// Ce qui peut encore se faire après la séance du jour (jamais pendant le Ramadan : une lanterne par jour suffit).
    private func more(_ child: Child) -> Today.Main? {
        switch store.state.more(child.id, Clock.now) {
        case .new(let p)?: return .new(p)
        case .review(let s)?: return .review(s)
        default: return nil
        }
    }

    private func begin(_ main: Today.Main) {
        switch main {
        case .new(let p): start(p)
        case .review(let s): start(Journey.whole(s), review: true)
        default: break
        }
    }
}

/// Le bouton blanc d'un bandeau de couleur : il s'enfonce comme les autres.
private struct BannerTile: ButtonStyle {
    var ink: Color

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .font(Look.caps(16))
            .textCase(.uppercase)
            .tracking(0.9)
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(shape.fill(Color.white))
            .offset(y: down ? 3 : 0)
            .background(shape.fill(Color.black.opacity(0.18)).offset(y: 4))
            .padding(.bottom, 4)
            .contentShape(Rectangle())
            .animation(.spring(duration: 0.16), value: down)
    }
}

/// Le bandeau du jour : la sourate à apprendre ou à réviser, dans sa couleur, et le bouton pour commencer.
struct SurahCard: View {
    @Environment(FamilyStore.self) private var store
    var surah: Int
    var eyebrow: String
    var detail: String
    var button: String
    var action: () -> Void

    var body: some View {
        let s = store.surah(surah)
        let hue = Look.unit(Journey.path.firstIndex(of: surah) ?? 0)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(eyebrow.uppercased()).font(Look.caps(13)).tracking(0.9).foregroundStyle(Color.white.opacity(0.85))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(s?.name ?? "").font(Look.display(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text(detail).font(Look.font(15, .bold)).foregroundStyle(Color.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Text(s?.ar ?? "").font(Look.arabic(32)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).accessibilityHidden(true)
            }
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                    Text(button)
                }
            }
            .buttonStyle(BannerTile(ink: hue.edge))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(shape.fill(hue.face))
        .background(shape.fill(hue.edge).offset(y: 5))
        .padding(.bottom, 5)
    }
}

/// Une carte sans verset : la grande lanterne, deux phrases, et de quoi demander la suite.
struct PlainCard: View {
    var eyes: Mascot.Eyes
    var title: String
    var text: String
    var button: String?
    var action: () -> Void

    var body: some View {
        Card(padding: 14) {
            HStack(alignment: .center, spacing: 12) {
                Mascot(hue: .sky, pose: eyes == .happy ? .cheer : .idle, eyes: eyes).frame(width: 62)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Look.font(18, .heavy)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                    Text(text).font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                    if let button {
                        Button(button, action: action)
                            .buttonStyle(Quiet())
                            .padding(.leading, -14)
                            .padding(.bottom, -8)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// La lanterne du jour, dans sa nuit.
struct LanternCard: View {
    var day: Int
    var locked: Bool
    var text: String
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("RAMADAN · DAY \(day)", "RAMADAN · JOUR \(day)")).font(Look.caps(13)).tracking(0.9).foregroundStyle(Look.gold)
                    Text(locked ? tr("Today's lantern", "La lanterne du jour") : tr("Light today's lantern", "Allume la lanterne du jour"))
                        .font(Look.display(23)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    Text(text).font(Look.font(15, .bold)).foregroundStyle(Look.nightText).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                LanternView(lit: false, number: day, today: !locked, locked: locked).frame(width: 66)
            }
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: locked ? "lock.fill" : "flame.fill").font(.system(size: 14, weight: .bold))
                    Text(locked ? tr("Ask a parent", "Demander à un parent") : tr("Start", "Commencer"))
                }
            }
            .buttonStyle(Tile(glaze: .gold, height: 50, radius: 14))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(shape.fill(Look.night))
        .background(shape.fill(Look.nightEdge).offset(y: 5))
        .padding(.bottom, 5)
    }
}

/// Un enregistrement attend qu'un parent l'écoute.
struct WaitingChip: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    var body: some View {
        let waiting = store.state.waiting(for: child.id).count
        if waiting > 0 {
            Button {
                Feel.press(0.5)
                nav.parent = .listen
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "ear.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Look.sky))
                    Text(count(waiting, "recitation is waiting for a parent", "récitation attend un parent", ens: "recitations are waiting for a parent", frs: "récitations attendent un parent"))
                        .font(Look.font(15, .bold)).foregroundStyle(Look.ink).multilineTextAlignment(.leading)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .heavy)).foregroundStyle(Look.mute)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.line, lineWidth: 2))
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
        }
    }
}

// MARK: - Le chemin

/// Le chemin : les sourates dans l'ordre où on les apprend, un nœud par morceau.
struct JourneyPath: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    /// Un nœud : un morceau d'une sourate, à son rang sur le chemin.
    struct Step: Identifiable {
        var id: String
        /// Le rang de la sourate sur le chemin : il donne sa couleur.
        var unit: Int
        var portion: Portion
        /// Le rang du nœud sur tout le chemin : il donne son écart à l'axe.
        var index: Int
    }

    /// Tous les nœuds, une fois pour toutes.
    static let steps: [[Step]] = {
        var index = 0
        return Journey.path.enumerated().map { unit, surah in
            Journey.portions(surah).map { portion in
                defer { index += 1 }
                return Step(id: "\(surah):\(portion.from)", unit: unit, portion: portion, index: index)
            }
        }
    }()

    /// Le chemin serpente : l'écart de chaque nœud à l'axe.
    static let wave: [CGFloat] = [0, 44, 70, 44, 0, -44, -70, -44]

    /// Ce que le nœud du moment lance, s'il y en a un aujourd'hui.
    private func current(_ today: Today, _ now: Date) -> (id: String, main: Today.Main)? {
        guard store.state.timeLeft(child.id, now) != 0 else { return nil }
        switch today.main {
        case .new(let p), .redo(let p):
            let steps = Self.steps.joined()
            return steps.first { $0.portion == p }.map { ($0.id, today.main) }
                ?? steps.first { $0.portion.surah == p.surah && $0.portion.from == p.from }.map { ($0.id, today.main) }
        case .review(let s):
            return Self.steps.joined().last { $0.portion.surah == s }.map { ($0.id, today.main) }
        default:
            return nil
        }
    }

    /// Là où les lanternes attendent : le nœud du moment, sinon le premier qui n'a pas encore été appris.
    private func anchor(_ now: String?) -> String? {
        if let now { return now }
        let steps = Self.steps.joined()
        return (steps.first { !store.state.isDone($0.portion, child.id) } ?? steps.last)?.id
    }

    private func begin(_ main: Today.Main) {
        Feel.press()
        switch main {
        case .new(let p), .redo(let p): nav.lesson = LessonPlan(child: child.id, portion: p)
        case .review(let s): nav.lesson = LessonPlan(child: child.id, portion: Journey.whole(s), review: true)
        default: break
        }
    }

    private func read(_ surah: Int) {
        Feel.press(0.4)
        nav.reading = surah
        nav.tab = .read
    }

    var body: some View {
        let now = Clock.now
        let today = store.state.today(child.id, now)
        let live = current(today, now)
        let spot = anchor(live?.id)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(Journey.path.enumerated()), id: \.element) { unit, surah in
                        UnitHeader(surah: surah, hue: Look.unit(unit), stage: store.state.stage(surah, child.id)) { read(surah) }
                        ForEach(Self.steps[unit]) { step in
                            PathStep(step: step, child: child, live: live?.id == step.id, companions: spot == step.id,
                                     asleep: live == nil, review: today.main == .review(surah)) {
                                if let live, live.id == step.id { begin(live.main) } else { read(surah) }
                            }
                            .id(step.id)
                            .zIndex(live?.id == step.id ? 2 : (spot == step.id ? 1 : 0))
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .onAppear {
                // Le chemin s'ouvre là où l'on en est.
                guard let spot else { return }
                DispatchQueue.main.async { proxy.scrollTo(spot, anchor: .center) }
            }
            .onChange(of: spot) { _, next in
                guard let next else { return }
                withAnimation(.smooth(duration: 0.5)) { proxy.scrollTo(next, anchor: .center) }
            }
        }
    }
}

/// L'entrée d'une sourate sur le chemin : son nom entre deux filets. On la touche pour la lire.
private struct UnitHeader: View {
    @Environment(FamilyStore.self) private var store
    var surah: Int
    var hue: Hue
    var stage: Stage
    var action: () -> Void

    var body: some View {
        let reached = stage == .started || stage == .done || stage == .starred
        Button(action: action) {
            HStack(spacing: 12) {
                Rectangle().fill(Look.line).frame(height: 2)
                HStack(spacing: 6) {
                    if stage == .locked { Image(systemName: "lock.fill").font(.system(size: 11, weight: .heavy)) }
                    Text(store.name(surah)).font(Look.font(15, .black))
                    Text(store.surah(surah)?.ar ?? "").font(Look.arabic(17)).accessibilityHidden(true)
                }
                .foregroundStyle(reached ? hue.edge : Look.mute)
                .fixedSize()
                Rectangle().fill(Look.line).frame(height: 2)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(tr("Read \(store.name(surah))", "Lire \(store.name(surah))"))
    }
}

/// Un nœud du chemin, à sa place.
private struct PathStep: View {
    @Environment(FamilyStore.self) private var store
    var step: JourneyPath.Step
    var child: Child
    /// C'est le nœud du moment : il lance la séance.
    var live: Bool
    /// Les lanternes attendent ici.
    var companions: Bool
    /// La séance du jour est faite : les lanternes dorment.
    var asleep: Bool
    /// Le nœud du moment est une révision de toute la sourate.
    var review: Bool
    var action: () -> Void

    @State private var hop = false

    /// L'or de ce qui est su : une étoile blanche sur un nœud doré.
    private static let won = Hue(face: Look.gold, edge: Look.goldDeep, soft: Look.goldSoft, ink: .white)

    private var look: (hue: Hue, icon: String, state: String) {
        let p = step.portion, state = store.state
        if live { return (Look.unit(step.unit), review ? "star.fill" : "play.fill", tr("today", "aujourd'hui")) }
        if state.isStarred(p, child.id) { return (Self.won, "star.fill", tr("star earned", "étoile gagnée")) }
        if state.needsRedo(p, child.id) { return (Look.unit(step.unit), "arrow.counterclockwise", tr("once more", "encore une fois")) }
        if state.isDone(p, child.id) { return (Look.unit(step.unit), "checkmark", tr("waiting for a star", "attend son étoile")) }
        if !state.canLearn(p.surah) { return (.grey, "lock.fill", tr("with the family plan", "avec la formule famille")) }
        return (.grey, "star.fill", tr("not yet", "pas encore"))
    }

    var body: some View {
        let face = look
        let dx = JourneyPath.wave[step.index % JourneyPath.wave.count]
        Button(action: action) {
            NodeFace(hue: face.hue, icon: face.icon)
                .background {
                    // L'anneau du nœud du moment.
                    if live { Ellipse().stroke(Look.line, lineWidth: 6).padding(.horizontal, -11).padding(.top, -11).padding(.bottom, -5) }
                }
        }
        .buttonStyle(Press())
        .accessibilityLabel(store.label(step.portion) + ", " + face.state)
        .overlay(alignment: .top) {
            if live {
                Speech(tail: .bottom) {
                    Text((review ? tr("Recite", "Réciter") : tr("Start", "Commencer")).uppercased())
                        .font(Look.caps(14)).tracking(0.9).foregroundStyle(face.hue.edge)
                }
                .fixedSize()
                .offset(y: hop ? -62 : -56)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .offset(x: dx)
        .frame(maxWidth: .infinity)
        .frame(height: 92)
        // La bulle du nœud du moment a sa place au-dessus de lui.
        .padding(.top, live ? 40 : 0)
        .overlay(alignment: dx > 0 ? .leading : .trailing) {
            if companions {
                Duo(pose: asleep ? .idle : .wave, eyes: asleep ? .sleep : .open, size: 76)
                    .padding(.horizontal, 30)
                    .offset(y: live ? 14 : -6)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            guard live, Launch.shot == nil, !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { hop = true }
        }
    }
}

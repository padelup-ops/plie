import SwiftUI

// L'accueil de l'enfant : ce qu'on fait aujourd'hui, en un gros bouton, puis le parcours.
// Un jour sans pratique ne change rien ici : aucun compteur ne retombe, aucun reproche ne s'affiche.

struct HomeView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let child = store.child {
                    HomeHeader(child: child)
                    CheerCards(child: child)
                    TodayCards(child: child)
                    WaitingChip(child: child)
                    Card {
                        HStack {
                            Text(tr("This week", "Cette semaine")).font(Look.font(16, .bold)).foregroundStyle(Look.grey)
                            Spacer()
                            WeekDots(days: store.week(child.id), color: Look.tint(child.tint), size: 18)
                        }
                    }
                    PathList(child: child)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .paper()
    }
}

/// L'enfant à l'écran (on en change en appuyant, s'il y en a plusieurs) et l'entrée de l'espace parent.
struct HomeHeader: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    private var label: some View {
        HStack(spacing: 12) {
            EmblemView(emblem: child.emblem, tint: child.tint, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(child.name).font(Look.font(26, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.6)
                    if store.state.kids.count > 1 {
                        Image(systemName: "chevron.down").font(.system(size: 14, weight: .heavy)).foregroundStyle(Look.grey)
                    }
                }
                HStack(spacing: 5) {
                    Image(systemName: "star.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Look.gold)
                    Text("\(store.state.track(child.id).stars)").font(Look.font(16, .bold)).foregroundStyle(Look.grey)
                }
            }
        }
    }

    var body: some View {
        HStack(spacing: 10) {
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
            Spacer(minLength: 8)
            Button {
                Feel.press(0.5)
                nav.parent = .home
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 14, weight: .bold))
                    Text(tr("Parents", "Parents")).font(Look.font(15, .bold))
                }
                .foregroundStyle(Look.grey)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Capsule().fill(Look.card).shadow(color: Look.ink.opacity(0.06), radius: 6, y: 2))
            }
            .buttonStyle(Press())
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
            Card(color: Look.gold.opacity(0.18)) {
                HStack(spacing: 12) {
                    Image(systemName: cheer.icon)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Look.gold))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cheer.text).font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                        if !cheer.from.isEmpty {
                            Text(tr("From \(cheer.from)", "De la part de \(cheer.from)")).font(Look.font(14, .semibold)).foregroundStyle(Look.grey)
                        }
                    }
                    Spacer(minLength: 0)
                    RoundIcon(icon: "heart.fill", label: tr("Thank you", "Merci"), size: 46, color: Look.card, ink: Look.rose) {
                        Feel.success()
                        withAnimation(.smooth) { store.update { $0.sawCheers(fresh.map(\.id)) } }
                    }
                }
            }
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
        nav.lesson = LessonPlan(child: child.id, portion: portion, review: review, lantern: lantern)
    }

    var body: some View {
        let now = Clock.now
        let today = store.state.today(child.id, now)
        let left = store.state.timeLeft(child.id, now)
        if left == 0 {
            // Le temps de séance du jour est passé : c'est le parent qui décide d'en ajouter.
            PlainCard(icon: "moon.zzz.fill", tint: Look.dusk, title: tr("That's all for today", "C'est tout pour aujourd'hui"),
                      text: tr("You practised well. See you tomorrow!", "Tu as bien travaillé. À demain !"),
                      button: tr("Ask a parent for more time", "Demander plus de temps à un parent"), quiet: true) {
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
            PlainCard(icon: "map.fill", tint: Look.teal, title: tr("The path continues", "Le parcours continue"),
                      text: tr("\(store.name(s)) and the next surahs are guided with \(Brand.family). Their text stays free in Read.",
                               "\(store.name(s)) et les sourates suivantes sont guidées avec \(Brand.family). Leur texte reste gratuit dans Lire."),
                      button: tr("Ask a parent", "Demander à un parent"), quiet: true) { nav.parent = .paywall }
        case .rest:
            PlainCard(icon: "checkmark.seal.fill", tint: Look.teal, title: tr("Well done! Today is done", "Bravo ! C'est fait pour aujourd'hui"),
                      text: rest(today), button: more(child).map { _ in tr("A little more?", "Encore un peu ?") }, quiet: true) {
                if let next = more(child) { begin(next) }
            }
        case .finished:
            PlainCard(icon: "moon.stars.fill", tint: Look.gold, title: tr("You know the whole path!", "Tu connais tout le parcours !"),
                      text: tr("Keep them alive: read and recite them whenever you like.", "Garde-les vivantes : lis-les et récite-les quand tu veux."),
                      button: tr("Read", "Lire"), quiet: true) { nav.tab = .read }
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

/// La carte d'une sourate à apprendre ou à réviser : son nom, en grand, et un gros bouton.
struct SurahCard: View {
    @Environment(FamilyStore.self) private var store
    var surah: Int
    var eyebrow: String
    var detail: String
    var button: String
    var action: () -> Void

    var body: some View {
        let s = store.surah(surah)
        Card(padding: 20) {
            VStack(spacing: 14) {
                Text(eyebrow.uppercased()).font(Look.font(13, .heavy)).kerning(1).foregroundStyle(Look.tealDeep)
                Text(s?.ar ?? "")
                    .font(Look.arabic(40))
                    .foregroundStyle(Look.ink)
                    .padding(.vertical, 6)
                    .accessibilityHidden(true)
                VStack(spacing: 3) {
                    Text(s?.name ?? "").font(Look.font(26, .heavy)).foregroundStyle(Look.ink)
                    Text(detail).font(Look.font(16, .semibold)).foregroundStyle(Look.grey)
                }
                Button(action: action) {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text(button)
                    }
                }
                .buttonStyle(Chunky(color: Look.teal, deep: Look.tealDeep))
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Une carte simple : une image, deux phrases, un bouton.
struct PlainCard: View {
    var icon: String
    var tint: Color
    var title: String
    var text: String
    var button: String?
    var quiet = false
    var action: () -> Void

    var body: some View {
        Card(padding: 20) {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(tint))
                Text(title).font(Look.font(22, .heavy)).foregroundStyle(Look.ink).multilineTextAlignment(.center)
                Text(text).font(Look.font(16, .medium)).foregroundStyle(Look.grey).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if let button {
                    if quiet {
                        Button(button, action: action).buttonStyle(Quiet(color: Look.tealDeep))
                    } else {
                        Button(button, action: action).buttonStyle(Chunky())
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// La lanterne du jour, sur son ciel de nuit.
struct LanternCard: View {
    var day: Int
    var locked: Bool
    var text: String
    var action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(tr("RAMADAN · DAY \(day)", "RAMADAN · JOUR \(day)")).font(Look.font(13, .heavy)).kerning(1).foregroundStyle(Look.gold)
            LanternView(lit: false, number: day, today: !locked, locked: locked)
                .frame(height: 130)
            Text(locked ? tr("Today's lantern", "La lanterne du jour") : tr("Light today's lantern", "Allume la lanterne du jour"))
                .font(Look.font(23, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
            Text(text).font(Look.font(16, .semibold)).foregroundStyle(Color.white.opacity(0.75)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: locked ? "lock.fill" : "flame.fill")
                    Text(locked ? tr("Ask a parent", "Demander à un parent") : tr("Start", "Commencer"))
                }
                .foregroundStyle(Look.nightDeep)
            }
            .buttonStyle(Chunky(color: Look.gold, deep: Look.goldDeep))
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(NightSky(moon: true).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)))
        .shadow(color: Look.ink.opacity(0.15), radius: 10, y: 4)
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
                HStack(spacing: 12) {
                    Image(systemName: "ear.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Look.ember))
                    Text(count(waiting, "recitation is waiting for a parent", "récitation attend un parent", ens: "recitations are waiting for a parent", frs: "récitations attendent un parent"))
                        .font(Look.font(16, .bold)).foregroundStyle(Look.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .heavy)).foregroundStyle(Look.faint)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.ember.opacity(0.14)))
            }
            .buttonStyle(Press())
        }
    }
}

/// Le parcours : les sourates, dans l'ordre où on les apprend.
struct PathList: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("My path", "Mon parcours"))
            ForEach(Journey.path, id: \.self) { id in
                if let surah = store.surah(id) {
                    Button {
                        Feel.press(0.4)
                        nav.reading = id
                        nav.tab = .read
                    } label: {
                        PathRow(surah: surah, stage: store.state.stage(id, child.id), progress: store.state.progress(id, child.id),
                                stars: store.state.stars(id, child.id), tint: Look.tint(child.tint))
                    }
                    .buttonStyle(Press())
                }
            }
        }
    }
}

struct PathRow: View {
    var surah: Surah
    var stage: Stage
    var progress: Double
    var stars: Int
    var tint: Color

    private var badge: some View {
        ZStack {
            switch stage {
            case .starred:
                Circle().fill(Look.gold)
                Image(systemName: "star.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
            case .done:
                Circle().fill(Look.teal)
                Image(systemName: "checkmark").font(.system(size: 19, weight: .heavy)).foregroundStyle(.white)
            case .started:
                Circle().stroke(Look.hair, lineWidth: 5)
                Circle().trim(from: 0, to: max(0.04, progress)).stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(tint)
            case .open:
                Circle().stroke(Look.faint, lineWidth: 3)
                Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Look.faint)
            case .locked:
                Circle().fill(Look.hair)
                Image(systemName: "lock.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.grey)
            }
        }
        .frame(width: 46, height: 46)
    }

    var body: some View {
        HStack(spacing: 14) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                Text(surah.name).font(Look.font(18, .bold)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 6) {
                    Text(surah.title(Lang.app)).font(Look.font(14, .medium)).foregroundStyle(Look.grey).lineLimit(1).minimumScaleFactor(0.7)
                    if stars > 0 {
                        Image(systemName: "star.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Look.gold)
                        Text("\(stars)/\(surah.verses.count)").font(Look.font(13, .bold)).foregroundStyle(Look.grey)
                    }
                }
            }
            Spacer(minLength: 6)
            Text(surah.ar).font(Look.arabic(22)).foregroundStyle(Look.ink.opacity(0.85)).lineLimit(1).accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card).shadow(color: Look.ink.opacity(0.04), radius: 6, y: 2))
        .accessibilityElement(children: .combine)
    }
}

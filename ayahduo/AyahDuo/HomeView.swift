import SwiftUI

// L'accueil de l'enfant. En haut, sur le champ cobalt, la planche du jour : ce qu'on apprend aujourd'hui, et un gros
// carreau pour commencer. En dessous, sur une feuille de plâtre, sa mosaïque : un petit carreau par verset, émaillé
// quand il est su. Un jour sans pratique ne change rien ici : aucun compteur ne retombe, aucun reproche ne s'affiche.

struct HomeView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        ScrollView {
            if let child = store.child {
                VStack(spacing: 0) {
                    VStack(spacing: 18) {
                        HomeHeader(child: child)
                        CheerCards(child: child)
                        TodayCards(child: child)
                        WaitingChip(child: child)
                        HStack {
                            Text(tr("This week", "Cette semaine")).font(Look.font(15, .semibold)).foregroundStyle(Color.white.opacity(0.8))
                            Spacer()
                            WeekDots(days: store.week(child.id), color: .white, size: 22, off: Color.white.opacity(0.45))
                        }
                        .padding(.horizontal, 2)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 26)
                    PathList(child: child)
                        .padding(.horizontal, 24)
                        .padding(.top, 22)
                        .padding(.bottom, 24)
                        .background(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous).fill(Look.plaster))
                }
            }
        }
        // Le champ derrière le haut de l'écran, le plâtre derrière le bas : la feuille ne laisse rien voir en fin de course.
        .background {
            VStack(spacing: 0) {
                Zellige(glaze: .field)
                Look.plaster.frame(height: 90)
            }
            .ignoresSafeArea()
        }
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
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(child.name).font(Look.display(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    if store.state.kids.count > 1 {
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.white.opacity(0.7))
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Look.saffron)
                    Text(String(store.state.track(child.id).stars)).font(Look.font(15, .bold)).foregroundStyle(Color.white.opacity(0.85))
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
                    Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold))
                    Text(tr("Parents", "Parents")).font(Look.font(14, .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 40)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.45), lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
        }
    }
}

/// Les encouragements arrivés pour cet enfant : un carreau safran, posé en haut.
struct CheerCards: View {
    @Environment(FamilyStore.self) private var store
    var child: Child

    var body: some View {
        let fresh = store.state.freshCheers(to: child.id, Clock.now)
        if let cheer = fresh.last {
            HStack(spacing: 12) {
                Image(systemName: cheer.icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Look.ink)
                    .frame(width: 46, height: 46)
                    .background(Khatam().fill(Color.white))
                VStack(alignment: .leading, spacing: 2) {
                    Text(cheer.text).font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                    if !cheer.from.isEmpty {
                        Text(tr("From \(cheer.from)", "De la part de \(cheer.from)")).font(Look.font(14, .semibold)).foregroundStyle(Look.ink.opacity(0.7))
                    }
                }
                Spacer(minLength: 0)
                IconTile(icon: "heart.fill", label: tr("Thank you", "Merci"), size: 44, glaze: .white) {
                    Feel.success()
                    withAnimation(.smooth) { store.update { $0.sawCheers(fresh.map(\.id)) } }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.saffron))
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.saffronDeep).offset(y: 5))
            .padding(.bottom, 5)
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
            PlainCard(icon: "moon.zzz.fill", glaze: Look.cobalt, title: tr("That's all for today", "C'est tout pour aujourd'hui"),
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
            PlainCard(icon: "map.fill", glaze: Look.cobalt, title: tr("The path continues", "Le parcours continue"),
                      text: tr("\(store.name(s)) and the next surahs are guided with \(Brand.family). Their text stays free in Read.",
                               "\(store.name(s)) et les sourates suivantes sont guidées avec \(Brand.family). Leur texte reste gratuit dans Lire."),
                      button: tr("Ask a parent", "Demander à un parent")) { nav.parent = .paywall }
        case .rest:
            PlainCard(icon: "checkmark", glaze: Look.emerald, title: tr("Well done! Today is done", "Bravo ! C'est fait pour aujourd'hui"),
                      text: rest(today), button: more(child).map { _ in tr("A little more?", "Encore un peu ?") }) {
                if let next = more(child) { begin(next) }
            }
        case .finished:
            PlainCard(icon: "star.fill", glaze: Look.saffron, title: tr("You know the whole path!", "Tu connais tout le parcours !"),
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

/// L'encre adoucie, pour les petites lignes écrites sur la planche.
private let softSoot = Color(hex: 0x7B6552)

/// La planche du jour : le nom de la sourate à apprendre ou à réviser, et le carreau pour commencer, à cheval sur
/// son bord.
struct SurahCard: View {
    @Environment(FamilyStore.self) private var store
    var surah: Int
    var eyebrow: String
    var detail: String
    var button: String
    var action: () -> Void

    var body: some View {
        let s = store.surah(surah)
        VStack(spacing: -40) {
            Lawh {
                VStack(spacing: 6) {
                    Text(eyebrow.uppercased()).font(Look.font(12, .bold)).tracking(1.6).foregroundStyle(Look.woodDeep)
                    Text(s?.ar ?? "")
                        .font(Look.arabic(60))
                        .foregroundStyle(Look.soot)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.vertical, 2)
                        .accessibilityHidden(true)
                    Text(s?.name ?? "").font(Look.display(32)).foregroundStyle(Look.soot).lineLimit(1).minimumScaleFactor(0.6)
                    Text(detail).font(Look.font(16, .medium)).foregroundStyle(softSoot)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                    Text(button)
                }
            }
            .buttonStyle(Tile(glaze: .saffron))
            .padding(.horizontal, 34)
        }
    }
}

/// Une planche sans verset : une image, deux phrases, et de quoi demander la suite.
struct PlainCard: View {
    var icon: String
    var glaze: Color
    var title: String
    var text: String
    var button: String?
    var action: () -> Void

    var body: some View {
        Lawh {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(glaze == Look.saffron ? Look.ink : Color.white)
                    .frame(width: 72, height: 72)
                    .background(Khatam().fill(glaze))
                Text(title).font(Look.display(24)).foregroundStyle(Look.soot).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text(text).font(Look.font(16, .medium)).foregroundStyle(softSoot).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if let button {
                    Button(button, action: action).buttonStyle(Quiet(color: Look.cobalt))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

/// La lanterne du jour, suspendue dans sa nuit.
struct LanternCard: View {
    var day: Int
    var locked: Bool
    var text: String
    var action: () -> Void

    var body: some View {
        VStack(spacing: -34) {
            VStack(spacing: 10) {
                // La ficelle qui la tient.
                Rectangle().fill(Color.white.opacity(0.28)).frame(width: 1.6, height: 26)
                LanternView(lit: false, number: day, today: !locked, locked: locked)
                    .frame(height: 124)
                    .padding(.top, -10)
                Text(tr("RAMADAN · DAY \(day)", "RAMADAN · JOUR \(day)")).font(Look.font(12, .bold)).tracking(1.6).foregroundStyle(Look.saffron)
                Text(locked ? tr("Today's lantern", "La lanterne du jour") : tr("Light today's lantern", "Allume la lanterne du jour"))
                    .font(Look.display(25)).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(text).font(Look.font(16, .medium)).foregroundStyle(Color.white.opacity(0.78)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 56)
            .frame(maxWidth: .infinity)
            .background(NightSky(moon: false))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Look.cobaltDeep).offset(y: 8))
            .padding(.bottom, 8)
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: locked ? "lock.fill" : "flame.fill").font(.system(size: 16, weight: .bold))
                    Text(locked ? tr("Ask a parent", "Demander à un parent") : tr("Start", "Commencer"))
                }
            }
            .buttonStyle(Tile(glaze: .saffron))
            .padding(.horizontal, 34)
        }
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
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Look.ink)
                        .frame(width: 40, height: 40)
                        .background(Khatam().fill(Look.saffron))
                    Text(count(waiting, "recitation is waiting for a parent", "récitation attend un parent", ens: "recitations are waiting for a parent", frs: "récitations attendent un parent"))
                        .font(Look.font(16, .bold)).foregroundStyle(.white).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.white.opacity(0.6))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(Press())
        }
    }
}

/// La mosaïque : les sourates, dans l'ordre où on les apprend.
struct PathList: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var child: Child

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: tr("My mosaic", "Ma mosaïque"))
                .padding(.bottom, 6)
            ForEach(Journey.path, id: \.self) { id in
                if let surah = store.surah(id) {
                    Button {
                        Feel.press(0.4)
                        nav.reading = id
                        nav.tab = .read
                    } label: {
                        PathRow(surah: surah, stage: store.state.stage(id, child.id), stars: store.state.stars(id, child.id))
                    }
                    .buttonStyle(Press())
                    Hairline()
                }
            }
        }
    }
}

struct PathRow: View {
    var surah: Surah
    var stage: Stage
    var stars: Int

    /// L'étoile de la sourate : safran quand elle est sue, cobalt quand on y est, en creux quand elle attend.
    private var badge: some View {
        ZStack {
            switch stage {
            case .starred:
                Khatam().fill(Look.saffron)
                Image(systemName: "star.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(Look.ink)
            case .done:
                Khatam().fill(Look.emerald)
                Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy)).foregroundStyle(.white)
            case .started:
                Khatam().fill(Look.cobalt)
                Image(systemName: "play.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            case .open:
                Khatam().stroke(Look.cobalt, lineWidth: 1.8).padding(1)
                Image(systemName: "play.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Look.cobalt)
            case .locked:
                Khatam().fill(Look.biscuit)
                Image(systemName: "lock.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Look.ash)
            }
        }
        .frame(width: 46, height: 46)
    }

    var body: some View {
        HStack(spacing: 14) {
            badge
            VStack(alignment: .leading, spacing: 4) {
                Text(surah.name).font(Look.font(19, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(surah.title(Lang.app)).font(Look.font(14, .medium)).foregroundStyle(Look.ash).lineLimit(1).minimumScaleFactor(0.7)
                MosaicStrip(total: surah.verses.count, got: stars, seed: surah.id, size: surah.verses.count > 12 ? 9 : 12)
                    .padding(.top, 3)
            }
            Spacer(minLength: 6)
            Text(surah.ar).font(Look.arabic(24)).foregroundStyle(Look.ink).lineLimit(1).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

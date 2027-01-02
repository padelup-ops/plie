import SwiftUI

// L'accueil : la date et un mot du jour, trois compteurs, ce qui attend une confirmation, puis la journée.

struct HomeScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let today = Cal.today
        let _ = ui.wakeToken                    // l'heure a passé depuis la dernière fois
        let occs = store.day(today, status: .all, tags: ui.tagFilter)
        let events = occs.filter { $0.item.kind == .event }
        let chores = occs.filter { $0.item.kind != .event }
        let late = store.todos(status: .open, tags: ui.tagFilter).filter { item in
            guard let day = store.dueDay(item) else { return false }
            return day < today
        }
        let awaiting = store.awaiting(tags: ui.tagFilter)
        let done = HomeScreen.doneCount(occs)

        VStack(spacing: 0) {
            header(events: events.count)
            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 12) {
                    if store.items.isEmpty && !store.settings.welcomed { WelcomeCard() }
                    stats(events: events.count, chores: chores.filter { !$0.done }.count + late.count, awaiting: awaiting.count)
                    progress(done: done, total: occs.count)
                    filterBox
                    if !awaiting.isEmpty { AwaitingCard(items: awaiting) }
                    SectionTitle(text: L("Aujourd’hui|programme")).padding(.top, 4)
                    TodayCard(events: events, chores: chores)
                    if !late.isEmpty {
                        SectionTitle(text: L("En retard"), icon: "exclamationmark.circle", color: Theme.red).padding(.top, 4)
                        VStack(spacing: 0) {
                            ForEach(late) { item in
                                TodoRow(item: item)
                                if item.id != late.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 44) }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                        .card()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
        }
    }

    /// Ce qui est fait aujourd'hui : les tâches cochées, et les rendez-vous déjà terminés.
    static func doneCount(_ occs: [Occ]) -> Int {
        let now = Cal.minutes(Clock.now)
        return occs.filter { occ in
            if occ.item.kind != .event { return occ.done }
            if occ.allDay { return false }
            guard let start = occ.startMinutes else { return false }
            guard let end = occ.endMinutes else { return start <= now }
            return end > start && end <= now          // finit après minuit : pas encore terminé
        }.count
    }

    // MARK: En-tête

    private func header(events: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Fmt.day(Cal.today))
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.ink3)
                        .lineLimit(1)
                    Text(greeting)
                        .font(Theme.font(20, .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 6)
                Tap({ toggleBigText() }) {
                    Text(L("Aa"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 34, height: 40)
                }
                .accessibilityLabel(L("Taille du texte"))
                Tap({ ui.go(.settings) }) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.accent))
                        .frame(width: 34, height: 40)
                }
                .accessibilityLabel(L("Réglages"))
            }
            .frame(minHeight: 44)
            .padding(.trailing, screen.headerTrailing)
            .padding(.top, screen.headerTop)
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.orange)
                Text(mood(events))
                    .font(Theme.font(12.5))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(2)
            }
            .padding(.trailing, 16)
        }
        .padding(.leading, 18)
        .padding(.bottom, 10)
    }

    private var greeting: String {
        let hour = Cal.minutes(Clock.now) / 60
        if hour < 5 || hour >= 18 { return L("Bonsoir") }
        if hour < 12 { return L("Bonjour") }
        return L("Bon après-midi")
    }

    private func mood(_ events: Int) -> String {
        if events >= 4 { return L("La journée est bien remplie. Ménagez-vous.") }
        if events >= 1 { return L("Une journée tranquille en vue.") }
        return L("Rien de prévu aujourd’hui. Profitez-en.")
    }

    private func toggleBigText() {
        store.settings.bigText.toggle()
        Theme.scale = store.settings.bigText ? 1.14 : 1
        store.touch()
        ui.lookToken += 1
    }

    // MARK: Compteurs

    private func stats(events: Int, chores: Int, awaiting: Int) -> some View {
        HStack(spacing: 8) {
            StatCard(count: events, label: L("RDV|compteur"), color: Theme.accent, soft: Theme.accentSoft) {
                ui.showCalendar(.list)
                ui.goToday()
            }
            StatCard(count: chores, label: L("À faire|compteur"), color: Theme.orange, soft: Theme.orangeSoft) {
                ui.notesTab = .todo
                ui.go(.notes)
            }
            StatCard(count: awaiting, label: L("À confirmer"), color: Theme.orange, soft: Theme.orangeSoft) {
                if let first = store.awaiting(tags: ui.tagFilter).first { ui.open(first) }
            }
        }
    }

    private func progress(done: Int, total: Int) -> some View {
        HStack(spacing: 8) {
            Text(LF("Fait %d/%d", done, total))
                .font(Theme.font(11.5, .semibold))
                .foregroundStyle(Theme.ink2)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.seg)
                    Capsule().fill(Theme.accent)
                        .frame(width: total > 0 ? geo.size.width * CGFloat(done) / CGFloat(total) : 0)
                }
            }
            .frame(height: 4)
        }
    }

    private var filterBox: some View {
        HStack {
            TagFilterButton()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .card(radius: 11)
    }
}

/// Un compteur de l'accueil : « 5 RDV ».
struct StatCard: View {
    let count: Int
    let label: String
    let color: Color
    let soft: Color
    let action: () -> Void

    var body: some View {
        Tap(action) {
            HStack(spacing: 6) {
                Text(String(count)).font(Theme.font(19, .bold))
                Text(label).font(Theme.font(11.5, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(soft))
        }
    }
}

/// Les éléments provisoires : un toucher sur « Confirmer » les rend fermes.
struct AwaitingCard: View {
    let items: [Item]
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: L("En attente de confirmation")).padding(.top, 4)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    HStack(spacing: 8) {
                        Tap({ ui.open(item) }, hold: { ui.popup = .actions(ItemRef(item)) }) {
                            HStack(alignment: .top, spacing: 9) {
                                Circle().fill(Theme.orange).frame(width: 6, height: 6).padding(.top, 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    // En japonais, un rendez-vous provisoire porte la marque 【仮】 devant son titre.
                                    Text(L("|provisoire") + ItemText.title(item))
                                        .font(Theme.font(15, .semibold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Text(when(item))
                                        .font(Theme.font(12))
                                        .foregroundStyle(weekend(item) ? Theme.blue : Theme.ink2)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                        Tap({
                            Haptic.done()
                            Sound.done.play()
                            store.confirm(item.id)
                            ui.say(L("Confirmé"))
                        }) {
                            Text(L("Confirmer"))
                                .font(Theme.font(12.5, .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(Capsule().fill(Theme.accent))
                        }
                    }
                    .padding(.vertical, 8)
                    .itemMenu(ItemRef(item))
                    if item.id != items.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 15) }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
            .card(radius: 14, border: Theme.orange.opacity(0.55))
        }
    }

    private func when(_ item: Item) -> String {
        guard let start = item.start else { return L("Sans date") }
        return item.allDay ? Fmt.day(start) : Fmt.day(start) + " " + Fmt.time(start)
    }

    private func weekend(_ item: Item) -> Bool {
        guard let start = item.start else { return false }
        return Cal.weekday(start) == 7
    }
}

/// La journée : les rendez-vous avec leur heure, puis les tâches du jour.
struct TodayCard: View {
    let events: [Occ]
    let chores: [Occ]
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let lines = ui.lines(events, day: Cal.today, store)
        VStack(spacing: 0) {
            if events.isEmpty && chores.isEmpty {
                EmptyNote(icon: "sun.max", title: L("Rien de prévu"),
                          text: L("Le bouton rond en bas ajoute un rendez-vous, une tâche ou une note."))
            }
            ForEach(lines) { line in
                switch line {
                case .one(let occ): TimelineRow(occ: occ)
                case .several(let list): WholeDayRow(day: Cal.today, occs: list, look: .home)
                }
                if line.id != lines.last?.id || !chores.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 72)
                }
            }
            ForEach(chores) { occ in
                ItemRow(occ: occ).padding(.horizontal, 6)
                if occ.id != chores.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 44) }
            }
        }
        .padding(.vertical, 3)
        .card()
    }
}

/// Après la présentation du premier lancement : par quoi commencer.
struct WelcomeCard: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    private let pass = Pass.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Par où commencer ?"))
                .font(Theme.font(17, .bold))
                .foregroundStyle(Theme.ink)
            Text(L("Rosace peut afficher les rendez-vous de votre iPhone, ou partir d’une page blanche. Tout se change ensuite dans les réglages."))
                .font(Theme.font(13.5))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
            // Sans Pass, la première chose proposée est gratuite ; le calendrier de l'iPhone vient ensuite.
            let owned = pass.owned
            Tap({ if owned { PhoneAsk.run(ui) } else { begin() } }) {
                Text(owned ? L("Afficher le calendrier de l’iPhone") : L("Commencer vide"))
                    .font(Theme.font(14, .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(Capsule().fill(Theme.accent))
            }
            Flow(spacing: 8) {
                small(L("Voir avec des exemples")) {
                    store.loadSamples()
                    ui.say(L("Exemples chargés"))
                }
                if owned {
                    small(L("Commencer vide")) { begin() }
                } else {
                    small(L("Afficher le calendrier de l’iPhone"), icon: "lock.fill") { PhoneAsk.run(ui) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 14, border: Theme.accent.opacity(0.4))
    }

    private func begin() {
        store.settings.welcomed = true
        store.touch()
    }

    private func small(_ text: String, icon: String? = nil, _ action: @escaping () -> Void) -> some View {
        Tap(action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
                Text(text).font(Theme.font(13.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(Capsule().fill(Theme.accentSoft))
        }
    }
}

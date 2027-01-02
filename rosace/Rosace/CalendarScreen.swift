import SwiftUI

// Le calendrier : l'en-tête (mois, aujourd'hui, filtres, choix de la vue), puis la vue du mois, de la semaine,
// la liste, ou le classement par tag.

struct CalendarScreen: View {
    @Environment(UI.self) private var ui

    var body: some View {
        VStack(spacing: 0) {
            CalendarHeader()
            switch ui.calMode {
            case .month: MonthView()
            case .week: WeekView()
            case .list: AgendaList()
            case .tags: TagsView()
            }
        }
    }
}

// MARK: - En-tête

struct CalendarHeader: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    /// La largeur de la page : sur écran large, on peut la réduire beaucoup avec la poignée des volets.
    @State private var width: CGFloat = 400
    private var narrow: Bool { width < 370 }

    var body: some View {
        VStack(spacing: 9) {
            // Le mois, aujourd'hui, avant, après, ajouter : à gauche de l'appareil photo quand il y en a un.
            // Pour un gaucher, ajouter vient en premier, tout à gauche.
            HStack(spacing: 6) {
                if screen.lefty { add }
                Tap({ ui.popup = .monthPicker }) {
                    HStack(spacing: 5) {
                        Text(title)
                            .font(Theme.font(narrow && ui.calMode == .week ? 14 : 18.5, .semibold))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(narrow && ui.calMode == .week ? 2 : 1)
                            .minimumScaleFactor(0.7)
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.25), value: title)
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink2)
                    }
                    .frame(height: 40)
                }
                .accessibilityLabel(L("Choisir le mois"))
                Tap({ ui.goToday() }) {
                    Text(L("Auj."))
                        .font(Theme.font(14, .semibold))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, narrow ? 9 : 12)
                        .frame(height: 30)
                        .background(Capsule().fill(Theme.accentSoft))
                }
                .accessibilityLabel(L("Aujourd’hui"))
                Spacer(minLength: 4)
                Tap({ ui.shift(-1) }) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: narrow ? 32 : 38, height: 40)
                }
                .accessibilityLabel(L("Période précédente"))
                Tap({ ui.shift(1) }) {
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: narrow ? 32 : 38, height: 40)
                }
                .accessibilityLabel(L("Période suivante"))
                if !screen.lefty { add }
            }
            .frame(height: 44)
            .padding(.leading, screen.lefty ? 11 : 18)
            .padding(.trailing, screen.headerTrailing)
            .padding(.top, screen.headerTop)

            // Filtre par tag, anniversaires, choix de la vue
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    TagFilterButton()
                    birthdays
                    Spacer(minLength: 6)
                    modes(stretch: false)
                }
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        TagFilterButton()
                        Spacer(minLength: 6)
                        birthdays
                    }
                    modes(stretch: true)
                }
            }
            .padding(.horizontal, 16)

            // À faire, tout, masqués ; puis ce qui dépend de la vue
            HStack(spacing: 8) {
                Segmented(options: [(Status.open, L("À faire")), (Status.all, L("Tout")), (Status.hidden, L("Masqués"))],
                          selected: ui.status) {
                    ui.status = $0
                    ui.selection = []          // ce qui était choisi n'est peut-être plus affiché
                }
                Spacer(minLength: 4)
                if ui.calMode == .month, narrow {
                    // Pas la place pour les deux noms : un seul bouton, allumé quand le mois montre les images.
                    Tap({ Haptic.tick(); ui.monthImages.toggle() }) {
                        Image(systemName: "photo")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(ui.monthImages ? Theme.accent : Theme.ink2)
                            .frame(width: 42, height: 33)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ui.monthImages ? Theme.accentSoft : Theme.seg))
                    }
                    .accessibilityLabel(L("Images"))
                    .accessibilityAddTraits(ui.monthImages ? .isSelected : [])
                } else if ui.calMode == .month {
                    Segmented(options: [(false, L("Titres")), (true, L("Images"))], selected: ui.monthImages) { ui.monthImages = $0 }
                } else if ui.calMode == .list || ui.calMode == .tags {
                    Tap({
                        ui.selecting.toggle()
                        ui.selection = []
                    }) {
                        Text(ui.selecting ? L("Terminé") : L("Sélection"))
                            .font(Theme.font(15, .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(height: 33)
                            .padding(.horizontal, 4)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var title: String {
        if ui.calMode == .week {
            let first = Cal.startOfWeek(ui.anchor)
            return Fmt.shortDate(first) + " – " + Fmt.shortDate(Cal.addDays(first, 6))
        }
        return narrow ? Fmt.monthShort(ui.anchor) : Fmt.month(ui.anchor)
    }

    private var add: some View {
        HeaderButton(icon: "plus", label: L("Nouveau rendez-vous"), filled: true) {
            // Le jour montré à droite, sinon la semaine ou le mois que l'on regarde.
            let here = ui.calMode == .week ? Cal.startOfWeek(ui.anchor) == Cal.startOfWeek(Cal.today) : Cal.sameMonth(ui.anchor, Cal.today)
            ui.create(.event, day: (screen.wide ? ui.paneDay : nil) ?? (here ? nil : ui.anchor))
        }
    }

    private var birthdays: some View {
        Tap({ ui.popup = .birthdays }) {
            Image(systemName: "gift").font(.system(size: 18, weight: .regular)).foregroundStyle(Theme.ink2)
                .frame(width: 32, height: 33)
        }
        .accessibilityLabel(L("Anniversaires"))
    }

    private func modes(stretch: Bool) -> some View {
        Segmented(options: [(CalMode.list, L("Liste")), (CalMode.week, L("Sem.")), (CalMode.month, L("Mois")),
                            (CalMode.tags, L("Par tag"))],
                  selected: ui.calMode, stretch: stretch) { mode in
            ui.calMode = mode
            ui.selecting = false
            ui.selection = []
        }
    }
}

/// « Filtrer par tag », ou les tags retenus.
struct TagFilterButton: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let names = store.tags.filter { ui.tagFilter.contains($0.id) }.map(\.name)
        Tap({ ui.popup = .tagFilter }) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 17, weight: .regular))
                Text(names.isEmpty ? L("Filtrer par tag") : names.joined(separator: ", "))
                    .font(Theme.font(15.5))
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(names.isEmpty ? Theme.ink2 : Theme.accent)
            .frame(height: 33)
        }
    }
}

// MARK: - Vue du mois

/// Le mois, qui suit le doigt : le mois voisin arrive par le côté, et l'on relâche pour y aller ou revenir.
struct MonthView: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen
    @Environment(\.accessibilityReduceMotion) private var calm

    /// Vrai pendant que le doigt fait glisser le mois : lever le doigt n'ouvre alors aucun jour.
    static var sliding = false

    // Les mois sont posés côte à côte sur une longue bande, chacun à sa place ; c'est la bande qui glisse.
    /// Le mois devant lequel se trouve la bande (2,5 : à mi-chemin entre deux mois).
    @State private var position: Double?
    /// L'autre mois visible pendant un glissement.
    @State private var beside: Int?
    /// Le mois vient de changer sous le doigt : le glissement est déjà en cours.
    @State private var turned = false
    @State private var held = false
    @State private var slide = 0
    @GestureState private var dragging = false

    /// Le rang d'un mois sur la bande, et le mois d'un rang.
    private static func rank(_ day: Date) -> Int {
        let parts = Cal.parts(day)
        return parts.y * 12 + parts.m - 1
    }
    private static func month(_ rank: Int) -> Date { Cal.date(rank / 12, rank % 12 + 1, 1) }
    private static let origin = 2026 * 12

    var body: some View {
        let here = MonthView.rank(ui.anchor)
        let place = position ?? Double(here)
        let visible = [here, beside].compactMap { $0 }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.sorted()
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(Cal.weekdayOrder, id: \.self) { weekday in
                    Text(Lang.current == .ja ? Fmt.weekdayShort(weekday) : Fmt.weekdayLetter(weekday))
                        .font(Theme.font(11.5, .medium))
                        .foregroundStyle(weekday == 1 ? Theme.red : (weekday == 7 ? Theme.blue : Theme.ink3))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 20)
            GeometryReader { geo in
                let size = CGSize(width: geo.size.width, height: max(58 * 6, geo.size.height))
                ZStack(alignment: .topLeading) {
                    ForEach(visible, id: \.self) { rank in
                        MonthGrid(month: MonthView.month(rank), size: size)
                            .offset(x: CGFloat(rank - MonthView.origin) * size.width)
                            .allowsHitTesting(rank == here)
                            .transition(.identity)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .offset(x: -CGFloat(place - Double(MonthView.origin)) * size.width)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Rectangle())
                // Avant les cases des jours : sinon la case touchée garde le doigt, et un petit glissement ouvre ce jour.
                .highPriorityGesture(drag(size.width))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, screen.rail ? max(screen.bottom, 14) : max(screen.bottom + 10, 12))
        .onAppear { if position == nil { position = Double(here) } }
        .onDisappear { MonthView.sliding = false }
        .onChange(of: here) { old, new in arrive(from: old, to: new) }
        .onChange(of: dragging) { _, now in
            // Le geste est fini, ou le système l'a interrompu : dans ce cas le mois revient en place.
            guard !now else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                MonthView.sliding = false
                if held { held = false; settle(on: MonthView.rank(ui.anchor)) }
            }
        }
    }

    private func drag(_ width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                let dx = value.translation.width, here = MonthView.rank(ui.anchor)
                if !held {
                    guard abs(dx) > abs(value.translation.height) * 1.2 else { return }
                    held = true
                    MonthView.sliding = true
                    slide += 1
                }
                if calm { return }
                let next = dx < 0 ? here + 1 : here - 1
                if beside != next { beside = next }
                position = Double(here) - Double(min(width, max(-width, dx)) / max(1, width))
            }
            .onEnded { value in
                guard held else { return }
                held = false
                let here = MonthView.rank(ui.anchor)
                let dx = value.translation.width, far = value.predictedEndTranslation.width
                let goes = abs(dx) > width * 0.3 || (abs(far) > width * 0.45 && abs(dx) > 30 && (far < 0) == (dx < 0))
                guard goes else { settle(on: here); return }
                let direction = dx < 0 ? 1 : -1
                Haptic.tick()
                turned = true
                beside = here
                ui.shift(direction)
                settle(on: here + direction)
            }
    }

    /// Le mois a changé autrement (flèches, pavé de dates, choix du mois) : le mois voisin glisse aussi.
    private func arrive(from old: Int, to new: Int) {
        if turned { turned = false; return }
        slide += 1
        beside = abs(new - old) == 1 && !calm ? old : nil
        if beside == nil { position = Double(new) } else { settle(on: new) }
    }

    private func settle(on rank: Int) {
        let mine = slide
        withAnimation(calm ? nil : .spring(response: 0.34, dampingFraction: 0.92)) { position = Double(rank) } completion: {
            if mine == slide { beside = nil }
        }
    }
}

/// Les six semaines d'un mois. Tant que ses données ne changent pas, il n'est pas redessiné pendant qu'il glisse.
struct MonthGrid: View {
    let month: Date
    let size: CGSize
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let days = Cal.monthGrid(month)
        let agenda = store.agenda(from: days[0], to: days[41], status: ui.status, tags: ui.tagFilter)
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = days[row * 7 + column]
                        DayCell(day: day, occs: agenda[Cal.key(day)] ?? [], inMonth: Cal.sameMonth(day, month),
                                width: size.width / 7, height: size.height / 6)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

struct DayCell: View {
    let day: Date
    let occs: [Occ]
    let inMonth: Bool
    let width: CGFloat
    let height: CGFloat

    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let isToday = Cal.sameDay(day, Clock.now)
        let weekday = Cal.weekday(day)
        let holiday = Holidays.name(day)
        // Anniversaires et échéances se signalent par une icône près de la date, pas par une étiquette.
        let chips = occs.filter { !$0.item.birthday && $0.item.kind != .deadline }
        let room = max(1, Int((height - 17 - 11) / 13.5))
        // Tout ne tient pas : les rendez-vous « toute la journée » se réunissent, pour laisser voir ceux qui ont une heure.
        let lines: [DayLine] = chips.count > room && store.settings.wholeDays == "group" && ui.status != .hidden
            ? Planner.lines(chips, least: 2) : chips.map { .one($0) }
        let shown = lines.count > room ? Array(lines.prefix(room)) : lines
        let picked = screen.wide && ui.paneDay.map { Cal.sameDay($0, day) } == true && ui.draft == nil

        Tap({
            if MonthView.sliding { return }          // le doigt tournait la page
            if screen.wide {
                ui.showDay(day)
            } else {
                ui.popup = .day(day)
            }
        }) {
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 2) {
                    Text(String(Cal.parts(day).d))
                        .font(Theme.font(12.5, isToday ? .bold : .regular))
                        .foregroundStyle(numberColor(weekday: weekday, holiday: holiday != nil, isToday: isToday))
                    Spacer(minLength: 0)
                    if let holiday {
                        Text(holiday)
                            .font(Theme.font(8.5, .medium))
                            .foregroundStyle(Theme.red.opacity(inMonth ? 1 : 0.55))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    if occs.contains(where: { $0.item.kind == .deadline }) {
                        Image(systemName: "hourglass").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(Theme.orange)
                    }
                    if occs.contains(where: { $0.item.birthday }) {
                        Image(systemName: "gift").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Theme.orange)
                    }
                }
                .frame(height: 15)
                .padding(.horizontal, 4)

                if ui.monthImages {
                    pictures
                } else {
                    ForEach(shown) { line in
                        switch line {
                        case .one(let occ): Chip(text: chipTitle(occ), color: color(of: occ.item), faded: occ.done || occ.item.tentative)
                        case .several(let list): WholeDayChip(count: list.count)
                        }
                    }
                    if lines.count > shown.count {
                        Text("+" + String(lines.count - shown.count))
                            .font(Theme.font(8.5, .semibold))
                            .foregroundStyle(Theme.ink3)
                            .padding(.leading, 5)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(isToday ? Theme.accentSoft : (inMonth ? Theme.card : Theme.bg))
            .overlay(Rectangle().strokeBorder(picked ? Theme.accent : Theme.line, lineWidth: picked ? 1.5 : 0.5))
        }
        .accessibilityLabel(Fmt.day(day) + ", " + LF("%d éléments", occs.count))
    }

    private func numberColor(weekday: Int, holiday: Bool, isToday: Bool) -> Color {
        let base: Color
        if weekday == 1 || holiday { base = Theme.red } else if weekday == 7 { base = Theme.blue } else { base = Theme.ink }
        if isToday && weekday != 1 && weekday != 7 && !holiday { return Theme.ink }
        return inMonth ? base : (weekday == 1 || weekday == 7 || holiday ? base.opacity(0.5) : Theme.ink3)
    }

    private func chipTitle(_ occ: Occ) -> String {
        let title = occ.item.title.isEmpty ? L("Sans titre") : occ.item.title
        return occ.item.emoji.isEmpty ? title : occ.item.emoji + " " + title
    }

    private func color(of item: Item) -> Color {
        if let tag = store.tags(of: item).first { return Theme.tagColor(tag.color) }
        return item.kind == .todo ? Theme.orange : Theme.accent
    }

    @ViewBuilder private var pictures: some View {
        let names = occs.flatMap { $0.item.images }
        if let first = names.first {
            Thumb(name: first, count: names.count, side: min(width - 6, height - 24))
                .padding(.leading, 3)
        } else if !occs.isEmpty {
            HStack(spacing: 2) {
                ForEach(Array(occs.prefix(4).enumerated()), id: \.offset) { _, occ in
                    Circle().fill(color(of: occ.item)).frame(width: 5, height: 5)
                }
            }
            .padding(.leading, 5)
            .padding(.top, 2)
        }
    }
}

/// L'étiquette d'un élément dans une case du mois.
struct Chip: View {
    let text: String
    let color: Color
    var faded = false

    var body: some View {
        Text(text)
            .font(Theme.font(9, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 12)
            .background(RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(color.opacity(faded ? 0.5 : 1)))
            .padding(.horizontal, 1.5)
    }
}

// MARK: - Vue de la semaine

struct WeekView: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let first = Cal.startOfWeek(ui.anchor)
        let agenda = store.agenda(from: first, to: Cal.addDays(first, 6), status: ui.status, tags: ui.tagFilter)
        Scroller(bottom: screen.listBottom) {
            VStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = Cal.addDays(first, offset)
                    WeekRow(day: day, occs: agenda[Cal.key(day)] ?? [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
        }
        .id(first)          // une autre semaine se lit depuis son premier jour
    }
}

struct WeekRow: View {
    let day: Date
    let occs: [Occ]
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let isToday = Cal.sameDay(day, Clock.now)
        let weekday = Cal.weekday(day)
        let holiday = Holidays.name(day)
        HStack(alignment: .top, spacing: 10) {
            Tap({
                if screen.wide {
                    ui.showDay(day)
                } else {
                    ui.popup = .day(day)
                }
            }) {
                VStack(spacing: 1) {
                    Text(Fmt.weekdayShort(weekday))
                        .font(Theme.font(11, .medium))
                        .foregroundStyle(weekday == 1 || holiday != nil ? Theme.red : (weekday == 7 ? Theme.blue : Theme.ink3))
                    Text(String(Cal.parts(day).d))
                        .font(Theme.font(19, isToday ? .bold : .medium))
                        .foregroundStyle(isToday ? Color.white : Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(isToday ? Theme.accent : Color.clear))
                }
                .frame(width: 46)
            }
            VStack(alignment: .leading, spacing: 5) {
                if let holiday {
                    Text(holiday).font(Theme.font(11, .medium)).foregroundStyle(Theme.red)
                }
                if occs.isEmpty {
                    Text("–").font(Theme.font(13)).foregroundStyle(Theme.ink3).frame(height: 30)
                }
                ForEach(ui.lines(occs, day: day, store)) { line in
                    switch line {
                    case .one(let occ): row(occ)
                    case .several(let list): WholeDayRow(day: day, occs: list, look: .week)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .card(radius: 12, border: isToday ? Theme.accent.opacity(0.5) : Theme.line)
    }

    private func row(_ occ: Occ) -> some View {
        Tap({ ui.open(occ.item, day: occ.day) }, hold: { ui.popup = .actions(ItemRef(occ)) }) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 2).fill(tint(occ.item)).frame(width: 4, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(occ.item.title.isEmpty ? L("Sans titre") : occ.item.title)
                        .font(Theme.font(14, .semibold))
                        .foregroundStyle(Theme.ink)
                        .strikethrough(occ.done)
                        .lineLimit(1)
                    Text(ItemText.time(occ))
                        .font(Theme.font(11.5))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 0)
                if occ.item.kind == .todo { CheckCircle(done: occ.done, size: 17) }
            }
            .opacity(occ.done ? 0.55 : 1)
        }
        .itemMenu(ItemRef(occ))
    }

    private func tint(_ item: Item) -> Color {
        if let tag = store.tags(of: item).first { return Theme.tagColor(tag.color) }
        return Theme.kindColor(item.kind)
    }
}

// MARK: - Liste

struct AgendaList: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    /// Faux le temps d'aller au bon jour, pour ne pas montrer d'abord le début du mois.
    @State private var placed = false

    var body: some View {
        let first = Cal.startOfMonth(ui.anchor)
        let last = Cal.addDays(Cal.addMonths(first, 1), -1)
        let agenda = store.agenda(from: first, to: last, status: ui.status, tags: ui.tagFilter)
        let keys = agenda.keys.sorted()
        // Dans le mois en cours, la liste s'ouvre sur aujourd'hui (ou le premier jour qui suit) ; ailleurs, sur le jour
        // demandé, sinon en haut du mois.
        let wanted = Cal.key(Cal.sameMonth(first, Clock.now) && ui.anchor == first ? Cal.today : ui.anchor)
        let focus = keys.first { $0 >= wanted } ?? keys.last

        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                Scroller(bottom: screen.listBottom + (ui.selecting ? 50 : 0)) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if keys.isEmpty {
                            EmptyNote(icon: "calendar", title: L("Rien ce mois-ci"),
                                      text: L("Le bouton rond en bas ajoute un rendez-vous, une tâche ou une note."))
                        }
                        ForEach(keys, id: \.self) { key in
                            DaySection(day: Cal.date(key: key), occs: agenda[key] ?? [])
                                .id(key)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .opacity(placed ? 1 : 0)
                .onAppear {
                    jump(proxy, focus)
                    DispatchQueue.main.async { placed = true }
                }
                .onChange(of: ui.todayToken) { _, _ in jump(proxy, focus) }
                .onChange(of: Cal.key(first)) { _, _ in jump(proxy, focus) }
            }
            if ui.selecting { SelectionBar() }
        }
    }

    private func jump(_ proxy: ScrollViewProxy, _ key: Int?) {
        guard let key else { return }
        DispatchQueue.main.async { proxy.scrollTo(key, anchor: .top) }
    }
}

/// Un jour de la liste : sa date, le compte des rendez-vous et des tâches, puis ses éléments.
struct DaySection: View {
    let day: Date
    let occs: [Occ]
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let isToday = Cal.sameDay(day, Clock.now)
        let events = occs.filter { $0.item.kind == .event }.count
        let todos = occs.filter { $0.item.kind == .todo }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(Fmt.day(day))
                    .font(Theme.font(13.5, .semibold))
                    .foregroundStyle(isToday ? Theme.accent : Theme.ink2)
                if isToday { Pill(text: L("Auj."), color: Theme.accent, size: 11) }
                if let holiday = Holidays.name(day) { Pill(text: holiday, color: Theme.red, size: 11) }
                Spacer(minLength: 4)
                if events > 0 { Pill(text: LF("RDV %d", events), color: Theme.accent, size: 11) }
                if todos > 0 { Pill(text: LF("Tâches %d", todos), color: Theme.orange, size: 11) }
            }
            .padding(.top, 12)
            .padding(.bottom, 4)
            ForEach(ui.lines(occs, day: day, store)) { line in
                switch line {
                case .one(let occ): ItemRow(occ: occ)
                case .several(let list): WholeDayRow(day: day, occs: list)
                }
                Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 14)
            }
        }
    }
}

/// La barre du bas pendant une sélection multiple.
struct SelectionBar: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var armed = false

    var body: some View {
        let count = ui.selection.count
        // Tout ce qui est choisi est déjà fait : le bouton remet à faire.
        let undo = count > 0 && ui.selection.allSatisfy { store.isDone($0) }
        HStack(spacing: 6) {
            Text(LF("%d sélectionné(s)", count))
                .font(Theme.font(13, .semibold))
                .foregroundStyle(Theme.ink2)
            Spacer(minLength: 4)
            action(undo ? "arrow.uturn.backward.circle" : "checkmark.circle", undo ? L("À faire") : L("Fait")) {
                store.setDone(ui.selection, !undo)
                finish(undo ? L("Remis à faire") : L("Marqué comme fait"))
            }
            action(ui.status == .hidden ? "eye" : "eye.slash", ui.status == .hidden ? L("Afficher") : L("Masquer")) {
                store.setHidden(ui.selection, ui.status != .hidden)
                finish(ui.status == .hidden ? L("De nouveau visible") : L("Masqué"))
            }
            // Deux touchers : une sélection peut être longue, et rien ne la ramène.
            action(armed ? "trash.fill" : "trash", armed ? L("Supprimer ?") : L("Supprimer"), color: Theme.red) {
                if armed {
                    store.delete(ui.selection)
                    finish(L("Supprimé"))
                } else {
                    armed = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + Launch.patience) { armed = false }
                }
            }
        }
        .onChange(of: ui.selection) { _, _ in armed = false }
        .opacity(count == 0 ? 0.45 : 1)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, max(screen.bottom, 10))
        .padding(screen.lefty ? .leading : .trailing, screen.rail ? 0 : 64)
        .background(Theme.card.shadow(color: .black.opacity(0.08), radius: 6, y: -2))
    }

    private func finish(_ message: String) {
        ui.selection = []
        ui.selecting = false
        ui.say(message)
    }

    private func action(_ icon: String, _ label: String, color: Color = Theme.accent, _ run: @escaping () -> Void) -> some View {
        Tap({ if !ui.selection.isEmpty { run() } }) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium))
                Text(label).font(Theme.font(10, .medium)).lineLimit(1)
            }
            .foregroundStyle(color)
            .frame(width: 62, height: 40)
        }
    }
}

// MARK: - Par tag

struct TagsView: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let first = Cal.startOfMonth(ui.anchor)
        let last = Cal.addDays(Cal.addMonths(first, 1), -1)
        let start = Cal.sameMonth(first, Clock.now) ? Cal.today : first
        let agenda = store.agenda(from: start, to: last, status: ui.status, tags: ui.tagFilter)
        let all = agenda.keys.sorted().flatMap { agenda[$0] ?? [] }
        let tags = store.tags.filter { ui.tagFilter.isEmpty || ui.tagFilter.contains($0.id) }
        let untagged = all.filter { $0.item.tagIDs.isEmpty }

        VStack(spacing: 0) {
            Scroller(bottom: screen.listBottom + (ui.selecting ? 50 : 0)) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if all.isEmpty {
                        EmptyNote(icon: "tag", title: L("Rien à venir ce mois-ci"))
                    }
                    ForEach(tags) { tag in
                        let mine = all.filter { $0.item.tagIDs.contains(tag.id) }
                        if !mine.isEmpty {
                            group(title: tag.name, color: Theme.tagColor(tag.color), occs: mine)
                        }
                    }
                    if !untagged.isEmpty && ui.tagFilter.isEmpty {
                        group(title: L("Sans tag"), color: Theme.accent, occs: untagged)
                    }
                }
                .padding(.horizontal, 16)
            }
            if ui.selecting { SelectionBar() }
        }
    }

    private func group(title: String, color: Color, occs: [Occ]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Pill(text: title, icon: "tag.fill", color: color, filled: true, size: 13)
                Text(LF("%d éléments", occs.count)).font(Theme.font(12)).foregroundStyle(Theme.ink3)
                Spacer()
            }
            .padding(.top, 14)
            .padding(.bottom, 4)
            ForEach(occs) { occ in
                ItemRow(occ: occ, showsDay: true)
                Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 14)
            }
        }
    }
}

import SwiftUI

// Les fenêtres qui montent du bas : filtre par tag, gestion des tags, choix du mois, pavé de dates,
// anniversaires, et la journée touchée dans le calendrier. Elles sont dessinées ici (pas de feuille du système)
// pour que le pointeur du pavé virtuel puisse y toucher.

struct PopupLayer: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    var body: some View {
        ZStack(alignment: .bottom) {
            if let popup = ui.popup {
                Color.black.opacity(0.28)
                    .contentShape(Rectangle())
                    .onTapGesture { ui.popup = nil }
                    .padTarget(tap: { ui.popup = nil })
                    .environment(\.padLayer, 20)
                    .transition(.opacity)
                card(popup)
                    .environment(\.padLayer, 21)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: screen.size.width, height: screen.size.height)
        .animation(.easeOut(duration: 0.2), value: ui.popup)
    }

    private func card(_ popup: Popup) -> some View {
        let width = min(screen.size.width - (screen.wide ? 80 : 0), 480)
        // Les choix demandés avec le pavé viennent au-dessus de lui : en bas, il en cacherait la moitié.
        var above: CGFloat = 0
        if case .actions = popup, ui.padHeight > 0 { above = ui.padHeight + max(screen.bottom - 12, 6) + 10 }
        let floating = screen.wide || above > 0
        return VStack(spacing: 0) {
            Capsule().fill(Theme.ink3.opacity(0.5)).frame(width: 36, height: 4).padding(.top, 8).padding(.bottom, 4)
            content(popup)
        }
        .frame(width: width)
        .padding(.bottom, floating ? 0 : screen.bottomPad)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: floating ? 22 : 0,
                                   bottomTrailingRadius: floating ? 22 : 0, topTrailingRadius: 22, style: .continuous)
                .fill(Theme.bg)
                .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
                .padTarget(tap: {})
        )
        .padding(.bottom, above > 0 ? above : screen.wide ? max(screen.bottom, 20) + 10 : 0)
    }

    @ViewBuilder private func content(_ popup: Popup) -> some View {
        switch popup {
        case .tagFilter: TagFilterPopup()
        case .tagManager: TagManagerPopup()
        case .monthPicker: MonthPickerPopup()
        case .datePad: DatePadPopup()
        case .birthdays: BirthdaysPopup()
        case .unsaved: UnsavedPopup()
        case .day(let day): DayPopup(day: day)
        case .actions(let ref): ActionsPopup(ref: ref)
        case .pass(let asked): PassPopup(asked: asked)
        }
    }
}

/// Une liste qui prend la hauteur de son contenu, et ne défile qu'au-delà d'une limite.
struct FitScroller<Content: View>: View {
    /// La place déjà prise en bas de l'écran.
    let taken: CGFloat
    let content: () -> Content
    @State private var height: CGFloat = 120
    @Environment(\.screen) private var screen

    init(taken: CGFloat = 0, @ViewBuilder content: @escaping () -> Content) {
        self.taken = taken
        self.content = content
    }

    var body: some View {
        let limit = max(160, min(screen.size.height * 0.78 - 110, screen.size.height - taken - 130))
        Scroller {
            VStack(spacing: 0) { content() }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .frame(height: min(max(height, 40), limit))
    }
}

/// Le titre d'une fenêtre, avec sa croix.
struct PopupTitle: View {
    let text: String
    @Environment(UI.self) private var ui

    var body: some View {
        HStack {
            Text(text).font(Theme.font(17, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            Tap({ ui.popup = nil }) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.seg))
            }
            .accessibilityLabel(L("Fermer"))
        }
        .padding(.horizontal, 18)
        .frame(height: 44)
    }
}

// MARK: - Filtre par tag

struct TagFilterPopup: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            PopupTitle(text: L("Filtrer par tag"))
            FitScroller {
                VStack(spacing: 0) {
                    line(L("Tous"), color: Theme.ink2, on: ui.tagFilter.isEmpty) { ui.tagFilter = [] }
                    ForEach(store.tags) { tag in
                        Rectangle().fill(Theme.line).frame(height: 1)
                        line(tag.name, color: Theme.tagColor(tag.color), on: ui.tagFilter.contains(tag.id)) {
                            if ui.tagFilter.contains(tag.id) { ui.tagFilter.remove(tag.id) } else { ui.tagFilter.insert(tag.id) }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .card()
                .padding(.horizontal, 16)
                Tap({ ui.popup = .tagManager }) {
                    Text(L("Gérer les tags"))
                        .font(Theme.font(14.5, .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .padding(.top, 4)
            }
        }
    }

    private func line(_ name: String, color: Color, on: Bool, _ action: @escaping () -> Void) -> some View {
        Tap({ Haptic.tick(); action() }) {
            HStack(spacing: 10) {
                Image(systemName: "tag.fill").font(.system(size: 13)).foregroundStyle(color)
                Text(name).font(Theme.font(15.5)).foregroundStyle(Theme.ink)
                Spacer(minLength: 4)
                if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.accent) }
            }
            .frame(height: 46)
        }
    }
}

// MARK: - Gestion des tags

struct TagManagerPopup: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var armed: UUID?

    var body: some View {
        VStack(spacing: 0) {
            PopupTitle(text: L("Tags"))
            FitScroller {
                VStack(spacing: 0) {
                    ForEach(store.tags) { tag in
                        HStack(spacing: 8) {
                            Tap({ recolor(tag) }) {
                                Circle().fill(Theme.tagColor(tag.color)).frame(width: 22, height: 22).frame(width: 34, height: 46)
                            }
                            .accessibilityLabel(L("Changer la couleur"))
                            Text(tag.name).font(Theme.font(15.5)).foregroundStyle(Theme.ink)
                            Spacer(minLength: 4)
                            Tap({
                                if armed == tag.id {
                                    store.removeTag(tag.id)
                                    ui.tagFilter.remove(tag.id)
                                    armed = nil
                                } else {
                                    armed = tag.id
                                    DispatchQueue.main.asyncAfter(deadline: .now() + Launch.patience) { if armed == tag.id { armed = nil } }
                                }
                            }) {
                                Text(armed == tag.id ? L("Supprimer ?") : L("Supprimer"))
                                    .font(Theme.font(12.5, .semibold))
                                    .foregroundStyle(armed == tag.id ? Color.white : Theme.red)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(Capsule().fill(armed == tag.id ? Theme.red : Theme.red.opacity(0.12)))
                            }
                        }
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink3).frame(width: 34)
                        TextField(L("Nouveau tag"), text: $name)
                            .font(Theme.font(15.5))
                            .submitLabel(.done)
                            .onSubmit { add() }
                        Tap({ add() }) {
                            Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
                        }
                        .accessibilityLabel(L("Ajouter le tag"))
                    }
                    .frame(height: 48)
                }
                .padding(.horizontal, 12)
                .card()
                .padding(.horizontal, 16)
                Text(L("Touchez la pastille pour changer la couleur."))
                    .font(Theme.font(12))
                    .foregroundStyle(Theme.ink3)
                    .padding(.vertical, 12)
            }
        }
    }

    private func recolor(_ tag: Tag) {
        guard let index = store.tags.firstIndex(where: { $0.id == tag.id }) else { return }
        store.tags[index].color = (tag.color + 1) % Theme.tagColors.count
        store.touch()
        Haptic.tick()
    }

    private func add() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        store.addTag(clean)
        name = ""
    }
}

// MARK: - Choix du mois

struct MonthPickerPopup: View {
    @Environment(UI.self) private var ui
    @State private var year = Cal.parts(Cal.today).y

    var body: some View {
        let current = Cal.parts(ui.anchor)
        let now = Cal.parts(Cal.today)
        VStack(spacing: 0) {
            PopupTitle(text: L("Aller à un mois"))
            HStack(spacing: 18) {
                Tap({ year -= 1 }) {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 40)
                }
                .accessibilityLabel(L("Année précédente"))
                Text(String(year)).font(Theme.font(19, .bold)).foregroundStyle(Theme.ink).monospacedDigit()
                Tap({ year += 1 }) {
                    Image(systemName: "chevron.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 40)
                }
                .accessibilityLabel(L("Année suivante"))
            }
            VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(1...4, id: \.self) { column in
                            let month = row * 4 + column
                            let chosen = current.y == year && current.m == month
                            let isNow = now.y == year && now.m == month
                            Tap({
                                ui.anchor = Cal.date(year, month, 1)
                                ui.popup = nil
                            }) {
                                Text(Fmt.monthName(month))
                                    .font(Theme.font(14.5, chosen ? .bold : .medium))
                                    .foregroundStyle(chosen ? Color.white : (isNow ? Theme.accent : Theme.ink))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(chosen ? Theme.accent : (isNow ? Theme.accentSoft : Theme.card))
                                    )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
        .onAppear { year = Cal.parts(ui.anchor).y }
    }
}

// MARK: - Pavé de dates

/// On tape le mois et le jour (« 0105 » : le 5 janvier) : le calendrier s'y rend, ou un rendez-vous s'y crée.
struct DatePadPopup: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var digits = ""

    var body: some View {
        let target = date
        VStack(spacing: 0) {
            PopupTitle(text: L("Pavé de dates"))
            VStack(spacing: 3) {
                Text(display)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text(target.map { Fmt.day($0) } ?? L("Tapez le mois puis le jour"))
                    .font(Theme.font(13))
                    .foregroundStyle(target == nil ? Theme.ink3 : Theme.accent)
            }
            .frame(height: 70)
            VStack(spacing: 7) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 7) {
                        ForEach(0..<3, id: \.self) { column in
                            key(row, column)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            HStack(spacing: 8) {
                action(L("Voir ce jour"), filled: false) {
                    guard let target else { return }
                    ui.popup = nil
                    ui.jump(to: target)
                    if screen.wide {
                        ui.showDay(target)
                    } else if ui.calMode == .month || (ui.calMode != .week && store.day(target, status: ui.status, tags: ui.tagFilter).isEmpty) {
                        // Un jour sans rien n'est pas dans la liste : on montre sa journée, sinon on ne saurait pas où l'on est arrivé.
                        ui.popup = .day(target)
                    }
                }
                action(L("Nouveau rendez-vous"), filled: true) {
                    guard let target else { return }
                    ui.popup = nil
                    ui.create(.event, day: target)
                }
            }
            .opacity(target == nil ? 0.4 : 1)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
    }

    private var display: String {
        let padded = digits.padding(toLength: 4, withPad: "–", startingAt: 0)
        return String(padded.prefix(2)) + " / " + String(padded.suffix(2))
    }

    /// Le jour tapé : le prochain à venir (cette année, sinon l'an prochain ; le 29 février, à la prochaine année bissextile).
    private var date: Date? {
        guard digits.count == 4, let month = Int(digits.prefix(2)), let day = Int(digits.suffix(2)),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        let year = Cal.parts(Cal.today).y
        for candidate in year...(year + 8) {
            let found = Cal.date(candidate, month, day)
            if Cal.parts(found).m == month, found >= Cal.today { return found }
        }
        return nil
    }

    @ViewBuilder private func key(_ row: Int, _ column: Int) -> some View {
        if row < 3 {
            pad(String(row * 3 + column + 1)) { type(String(row * 3 + column + 1)) }
        } else if column == 0 {
            pad(L("Auj."), small: true) {
                let parts = Cal.parts(Cal.today)
                digits = String(format: "%02d%02d", parts.m, parts.d)
            }
        } else if column == 1 {
            pad("0") { type("0") }
        } else {
            pad("⌫") { if !digits.isEmpty { digits.removeLast() } }
        }
    }

    private func type(_ digit: String) {
        if digits.count >= 4 { digits = "" }
        digits += digit
    }

    private func pad(_ label: String, small: Bool = false, _ action: @escaping () -> Void) -> some View {
        Tap({ Haptic.tick(); action() }) {
            Text(label)
                .font(.system(size: small ? 15 : 21, weight: .semibold, design: .rounded))
                .foregroundStyle(small ? Theme.accent : Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
    }

    private func action(_ label: String, filled: Bool, _ run: @escaping () -> Void) -> some View {
        Tap(run) {
            Text(label)
                .font(Theme.font(14, .bold))
                .foregroundStyle(filled ? Color.white : Theme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(filled ? Theme.accent : Theme.accentSoft))
        }
    }
}

// MARK: - Anniversaires

struct BirthdaysPopup: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let list = store.birthdays()
        VStack(spacing: 0) {
            PopupTitle(text: L("Anniversaires"))
            FitScroller {
                VStack(spacing: 0) {
                    if list.isEmpty {
                        EmptyNote(icon: "gift", title: L("Aucun anniversaire"),
                                  text: L("Un rendez-vous qui revient chaque année peut être marqué comme anniversaire."))
                    }
                    ForEach(list, id: \.item.id) { entry in
                        Tap({ ui.open(entry.item, day: entry.next) }, hold: { ui.popup = .actions(ItemRef(entry.item, day: entry.next)) }) {
                            HStack(spacing: 10) {
                                Text(entry.item.emoji.isEmpty ? "🎂" : entry.item.emoji).font(.system(size: 20)).frame(width: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.item.title.isEmpty ? L("Sans titre") : entry.item.title)
                                        .font(Theme.font(15.5, .semibold))
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(1)
                                    Text(Fmt.day(entry.next)).font(Theme.font(12.5)).foregroundStyle(Theme.ink2)
                                }
                                Spacer(minLength: 4)
                                Pill(text: ItemText.countdown(entry.next), color: Theme.orange, size: 12)
                            }
                            .frame(minHeight: 52)
                        }
                        .itemMenu(ItemRef(entry.item, day: entry.next))
                        if entry.item.id != list.last?.item.id { Rectangle().fill(Theme.line).frame(height: 1) }
                    }
                }
                .padding(.horizontal, 14)
                .card()
                .padding(.horizontal, 16)
                Tap({ addBirthday() }) {
                    Text(L("Ajouter un anniversaire"))
                        .font(Theme.font(14.5, .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .padding(.top, 4)
            }
        }
    }

    private func addBirthday() {
        var item = Item(kind: .event, title: "")
        item.start = Cal.today
        item.allDay = true
        item.repeatRule = .yearly
        item.birthday = true
        item.emoji = "🎂"
        item.reminder = 24 * 60
        ui.present(item, isNew: true)
    }
}

// MARK: - Quitter un détail modifié

struct UnsavedPopup: View {
    @Environment(UI.self) private var ui

    var body: some View {
        VStack(spacing: 0) {
            PopupTitle(text: L("Garder vos changements ?"))
            VStack(spacing: 8) {
                Text(L("Ce que vous venez d’écrire n’est pas encore enregistré."))
                    .font(Theme.font(13.5))
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
                button(L("Enregistrer"), Color.white, Theme.accent) { ui.saveAndLeave() }
                button(L("Ne pas garder"), Theme.red, Theme.red.opacity(0.12)) { ui.dropAndLeave() }
                button(L("Continuer à modifier"), Theme.accent, Theme.accentSoft) { ui.popup = nil }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
    }

    private func button(_ text: String, _ ink: Color, _ fill: Color, _ action: @escaping () -> Void) -> some View {
        Tap(action) {
            Text(text)
                .font(Theme.font(15, .bold))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
        }
    }
}

// MARK: - Une journée

/// Le contenu d'une journée : sa date, les boutons pour y ajouter, ses éléments.
struct DayContent: View {
    let day: Date
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let occs = store.day(day, status: ui.status, tags: ui.tagFilter, inside: true)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                add("calendar.badge.plus", L("Rendez-vous"), short: L("RDV")) { ui.create(.event, day: day) }
                add("checklist", L("Tâche")) { ui.create(.todo, day: day) }
                add("hourglass", L("Échéance")) { ui.create(.deadline, day: day) }
            }
            .padding(.bottom, 6)
            if let holiday = Holidays.name(day) {
                Pill(text: holiday, color: Theme.red, size: 12).padding(.vertical, 4)
            }
            if occs.isEmpty {
                EmptyNote(icon: "calendar", title: L("Rien ce jour-là"))
            }
            ForEach(ui.lines(occs, day: day, store, inside: true)) { line in
                switch line {
                case .one(let occ): ItemRow(occ: occ)
                case .several(let list): WholeDayRow(day: day, occs: list)
                }
                Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 14)
            }
        }
        .padding(.horizontal, 16)
    }

    /// Trois boutons de même taille : quand le nom entier ne tient pas, on écrit le court plutôt que de le couper.
    private func add(_ icon: String, _ label: String, short: String? = nil, _ action: @escaping () -> Void) -> some View {
        Tap(action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                ViewThatFits(in: .horizontal) {
                    Text(label).lineLimit(1)
                    Text(short ?? label).lineLimit(1).minimumScaleFactor(0.7)
                }
                .font(Theme.font(12.5, .semibold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.accentSoft))
        }
        .accessibilityLabel(label)
    }
}

struct DayPopup: View {
    let day: Date

    var body: some View {
        VStack(spacing: 0) {
            PopupTitle(text: Fmt.day(day))
            FitScroller {
                DayContent(day: day).padding(.bottom, 14)
            }
        }
    }
}

/// Écran large : la journée choisie, dans le volet de droite.
struct DayPane: View {
    let day: Date
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(Fmt.day(day)).font(Theme.font(18, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Tap({ ui.paneDay = nil }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.seg))
                }
                .accessibilityLabel(L("Fermer"))
            }
            .frame(height: 44)
            .padding(.horizontal, 18)
            .padding(.top, screen.headerTop)
            .padding(.bottom, 6)
            Scroller(bottom: screen.bottomPad + 16) {
                DayContent(day: day)
            }
        }
        .background(Theme.bg)
    }
}

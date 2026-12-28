import SwiftUI
import PhotosUI
import MapKit

// Le détail d'un élément : on y change tout (titre, tags, lieu, date, trajet, objets à emporter, lien, images).
// On travaille sur une copie : rien n'est gardé avant « Enregistrer ».

/// Des pastilles qui passent à la ligne quand la largeur manque.
struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let result = arrange(subviews, width: width)
        return CGSize(width: width.isFinite ? width : result.width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, width: bounds.width)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, widest, y + rowHeight)
    }
}

/// Une heure qu'on avance ou recule de cinq minutes.
struct MinuteStepper: View {
    let minutes: Int
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            button("minus", L("Plus tôt")) { change(max(0, minutes - 5)) }
            Text(Fmt.looseTime(minutes))
                .font(Theme.font(16, .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 56)
            button("plus", L("Plus tard")) { change(min(24 * 60 - 5, minutes + 5)) }
        }
    }

    private func button(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Tap({ Haptic.tick(); action() }) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink2)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.group))
        }
        .accessibilityLabel(label)
    }
}

struct FoundPlace: Identifiable {
    let id = UUID()
    var place: Place
    var hint: String
}

struct EditorView: View {
    let isNew: Bool
    @State private var item: Item
    @State private var panel: Panel?
    @State private var newTag = ""
    @State private var newLine = ""
    @State private var found: [FoundPlace] = []
    @State private var searching = false
    @State private var confirmDelete = false
    @State private var photos: [PhotosPickerItem] = []
    @FocusState private var focus: Field?

    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    enum Panel { case kind, tags, emoji, repeatRule, reminder }
    enum Field { case title, place, tag, line, link, amount, note }

    static let emojis = ["🎂", "🎉", "🎁", "🏥", "💉", "🦷", "🏫", "✏️", "📚", "⚽️", "🏊", "🎹", "🛒", "🍽", "☕️", "✈️",
                         "🚆", "🚗", "🏠", "💼", "💰", "📦", "📞", "🎬", "🐟", "⛺️", "💇", "🧹", "❤️", "⭐️"]

    init(draft: Item, isNew: Bool) {
        self.isNew = isNew
        _item = State(initialValue: draft)
    }

    var body: some View {
        VStack(spacing: 0) {
            bar
            Scroller(bottom: screen.bottomPad + 28) {
                VStack(alignment: .leading, spacing: 16) {
                    mainCard
                    if let link = item.phone { phoneNote(link) }
                    if item.kind != .memo { dateSection }
                    if item.kind == .event { travelSection }
                    if item.kind == .event || item.kind == .todo { belongingsSection }
                    if item.kind == .deadline { amountSection }
                    linkSection
                    imagesSection
                    noteSection
                    if !isNew { actionsSection }
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if isNew && Launch.shot == nil { focus = .title }
        }
        .onChange(of: photos) { _, picked in importPhotos(picked) }
    }

    // MARK: Barre du haut

    private var bar: some View {
        ZStack {
            Text(L("Détail"))
                .font(Theme.font(16, .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                Tap({ cancel() }) {
                    Text(L("Annuler"))
                        .font(Theme.font(16))
                        .foregroundStyle(Theme.accent)
                        .frame(height: 44)
                }
                Spacer()
                Tap({ save() }) {
                    Text(L("Enregistrer"))
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(height: 44)
                }
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, screen.wide ? 18 : max(18, screen.headerTrailing))
        .padding(.top, screen.headerTop)
        .padding(.bottom, 4)
        .background(Theme.bg)
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func toggle(_ target: Panel) {
        focus = nil
        withAnimation(.easeOut(duration: 0.15)) { panel = panel == target ? nil : target }
    }

    private func sectionLabel(_ text: String, icon: String? = nil, color: Color = Theme.ink2) -> some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(Theme.font(15, .semibold)) }
            Text(text).font(Theme.font(15, .semibold))
        }
        .foregroundStyle(color)
        .padding(.leading, 6)
    }

    private func row<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(Theme.font(15))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Spacer(minLength: 4)
            content()
        }
        .frame(minHeight: 50)
    }

    /// D'où vient un rendez-vous repris du calendrier de l'iPhone.
    private func phoneNote(_ link: PhoneLink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: link.gone ? "calendar.badge.exclamationmark" : "calendar").font(.system(size: 13, weight: .semibold))
            Text(link.gone ? L("Ce rendez-vous n’est plus dans le calendrier de l’iPhone.")
                 : L("Repris du calendrier de l’iPhone, que Rosace ne modifie jamais. Ce que vous ajoutez ici y reste."))
                .font(Theme.font(12.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(link.gone ? Theme.orange : Theme.ink2)
        .padding(.horizontal, 6)
    }

    // MARK: Type, titre, tags, lieu

    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            kindRow
            if panel == .kind { kindChooser }
            if panel == .tags { tagChooser }
            divider
            titleRow
            if panel == .emoji { emojiChooser }
            if !item.tagIDs.isEmpty {
                divider
                tagChips
            }
            if item.kind == .event || item.kind == .todo {
                divider
                placeRow
                if !found.isEmpty { placeResults }
                if item.place != nil {
                    divider
                    arrivalRow
                }
            }
        }
        .padding(.horizontal, 14)
        .card(radius: 18, border: Color.clear)
    }

    private var kindRow: some View {
        HStack(spacing: 8) {
            Tap({ toggle(.kind) }) {
                HStack(spacing: 5) {
                    Pill(text: Theme.kindName(item.kind), color: Theme.kindColor(item.kind), size: 12.5)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.ink3)
                }
                .frame(height: 46)
            }
            .accessibilityLabel(L("Changer de type"))
            Spacer(minLength: 4)
            Tap({ toggle(.tags) }) {
                Text(L("# Ajouter un tag"))
                    .font(Theme.font(13.5))
                    .foregroundStyle(Theme.ink3)
                    .frame(height: 46)
            }
        }
    }

    private var kindChooser: some View {
        Segmented(options: [(Kind.event, L("RDV")), (Kind.todo, L("Tâche")), (Kind.memo, L("Note")), (Kind.deadline, L("Échéance"))],
                  selected: item.kind, stretch: true) { setKind($0) }
            .padding(.bottom, 12)
    }

    private func setKind(_ kind: Kind) {
        item.kind = kind
        switch kind {
        case .event:
            if item.start == nil {
                item.start = Cal.addMinutes(Cal.today, 9 * 60)
                item.allDay = false
            }
            if item.end == nil, !item.allDay, let start = item.start { item.end = Cal.addMinutes(start, 60) }
        case .todo:
            item.end = nil
        case .memo:
            break
        case .deadline:
            if item.start == nil { item.start = Cal.addDays(Cal.today, 30) }
            item.allDay = true
            item.end = nil
        }
        panel = nil
    }

    private var tagChooser: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !store.tags.isEmpty {
                Flow(spacing: 6) {
                    ForEach(store.tags) { tag in
                        let on = item.tagIDs.contains(tag.id)
                        Tap({ toggleTag(tag.id) }) {
                            Pill(text: tag.name, icon: on ? "checkmark" : "tag.fill", color: Theme.tagColor(tag.color),
                                 filled: on, size: 13)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                TextField(L("Nouveau tag"), text: $newTag)
                    .font(Theme.font(14))
                    .focused($focus, equals: .tag)
                    .submitLabel(.done)
                    .onSubmit { addTag() }
                Tap({ addTag() }) {
                    Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
                }
                .accessibilityLabel(L("Ajouter le tag"))
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.group))
        }
        .padding(.bottom, 12)
    }

    private func toggleTag(_ id: UUID) {
        if item.tagIDs.contains(id) { item.tagIDs.removeAll { $0 == id } } else { item.tagIDs.append(id) }
    }

    private func addTag() {
        let name = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let tag = store.addTag(name)
        if !item.tagIDs.contains(tag.id) { item.tagIDs.append(tag.id) }
        newTag = ""
    }

    private var titleRow: some View {
        HStack(spacing: 12) {
            Tap({ toggle(.emoji) }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.group)
                    if item.emoji.isEmpty {
                        Image(systemName: "face.smiling").font(.system(size: 18)).foregroundStyle(Theme.ink3)
                    } else {
                        Text(item.emoji).font(.system(size: 20))
                    }
                }
                .frame(width: 36, height: 36)
            }
            .accessibilityLabel(L("Choisir un emoji"))
            TextField(L("Titre"), text: $item.title, axis: .vertical)
                .font(Theme.font(17, .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1...3)
                .focused($focus, equals: .title)
        }
        .padding(.vertical, 12)
    }

    private var emojiChooser: some View {
        Flow(spacing: 4) {
            Tap({
                item.emoji = ""
                panel = nil
            }) {
                Image(systemName: "nosign").font(.system(size: 16)).foregroundStyle(Theme.ink3).frame(width: 36, height: 36)
            }
            .accessibilityLabel(L("Sans emoji"))
            ForEach(EditorView.emojis, id: \.self) { emoji in
                Tap({
                    item.emoji = emoji
                    panel = nil
                }) {
                    Text(emoji).font(.system(size: 21)).frame(width: 36, height: 36)
                }
            }
        }
        .padding(.bottom, 12)
    }

    private var tagChips: some View {
        Flow(spacing: 6) {
            ForEach(store.tags(of: item)) { tag in
                Tap({ toggleTag(tag.id) }) {
                    HStack(spacing: 5) {
                        Text(tag.name).font(Theme.font(13.5, .semibold))
                        Image(systemName: "xmark.circle.fill").font(.system(size: 13))
                    }
                    .foregroundStyle(Theme.tagColor(tag.color))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(Theme.tagColor(tag.color).opacity(0.16)))
                }
                .accessibilityLabel(LF("Retirer le tag %@", tag.name))
            }
        }
        .padding(.vertical, 11)
    }

    private var placeName: Binding<String> {
        Binding(get: { item.place?.name ?? "" }, set: { text in
            if text.isEmpty {
                item.place = nil
                item.arrivalAlert = false
            } else if item.place?.name != text {
                // Un nom tapé à la main : les coordonnées de l'ancien lieu ne valent plus.
                item.place = Place(name: text, lat: nil, lon: nil)
                item.arrivalAlert = false
            }
        })
    }

    private var placeRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(item.place == nil ? Theme.ink3 : Theme.accent)
            TextField(L("Lieu"), text: placeName)
                .font(Theme.font(15.5))
                .foregroundStyle(Theme.ink)
                .focused($focus, equals: .place)
                .submitLabel(.search)
                .onSubmit { searchPlaces() }
            if item.place != nil {
                Tap({ External.route(item) }) {
                    Image(systemName: "map").font(.system(size: 14)).foregroundStyle(Theme.ink3).frame(width: 30, height: 44)
                }
                .accessibilityLabel(L("Itinéraire"))
            }
            Tap({ searchPlaces() }) {
                ZStack {
                    if searching {
                        ProgressView()
                    } else {
                        Image(systemName: "magnifyingglass").font(.system(size: 17)).foregroundStyle(Theme.ink2)
                    }
                }
                .frame(width: 32, height: 44)
            }
            .accessibilityLabel(L("Chercher le lieu"))
            if item.place != nil {
                Tap({
                    item.place = nil
                    item.arrivalAlert = false
                    found = []
                }) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(Theme.ink3)
                        .frame(width: 30, height: 44)
                }
                .accessibilityLabel(L("Effacer le lieu"))
            }
        }
        .padding(.vertical, 3)
    }

    private func searchPlaces() {
        let text = (item.place?.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !searching else { return }
        focus = nil
        searching = true
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        MKLocalSearch(request: request).start { response, _ in
            DispatchQueue.main.async {
                searching = false
                var results: [FoundPlace] = []
                for map in (response?.mapItems ?? []).prefix(5) {
                    let spot = map.placemark.coordinate
                    let place = Place(name: map.name ?? text, lat: spot.latitude, lon: spot.longitude)
                    results.append(FoundPlace(place: place, hint: map.placemark.title ?? ""))
                }
                found = results
                if results.isEmpty { ui.say(L("Lieu introuvable")) }
            }
        }
    }

    private var placeResults: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(found) { result in
                Tap({
                    item.place = result.place
                    found = []
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(result.place.name).font(Theme.font(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            if !result.hint.isEmpty {
                                Text(result.hint).font(Theme.font(11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 42)
                }
            }
        }
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.group))
        .padding(.bottom, 10)
    }

    private var arrivalRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "location.fill").font(.system(size: 14)).foregroundStyle(Theme.ink)
            Text(L("Prévenir à l’arrivée")).font(Theme.font(15)).foregroundStyle(Theme.ink)
            Spacer(minLength: 4)
            Switch(on: item.arrivalAlert) {
                if item.place?.lat == nil {
                    ui.say(L("Cherchez d’abord le lieu avec la loupe"))
                    return
                }
                item.arrivalAlert.toggle()
                if item.arrivalAlert {
                    Notify.ask()
                    Notify.askLocation()
                }
            }
        }
        .frame(minHeight: 50)
    }

    // MARK: Date et heure

    private var startBinding: Binding<Date> {
        Binding(get: { item.start ?? Cal.today }, set: { new in
            let old = item.start ?? new
            item.start = new
            // La fin suit le début : la durée ne change pas.
            if let end = item.end { item.end = end.addingTimeInterval(new.timeIntervalSince(old)) }
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { item.end ?? item.start ?? Cal.today }, set: { new in
            item.end = max(new, item.start ?? new)
        })
    }

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Date et heure"))
            VStack(spacing: 0) {
                if item.kind == .todo {
                    row(L("Avec une date")) { Switch(on: item.start != nil) { toggleDate() } }
                }
                if item.start != nil {
                    if item.kind == .todo { divider }
                    dateRows
                    divider
                    repeatRows
                }
            }
            .padding(.horizontal, 14)
            .card(radius: 18, border: Color.clear)
        }
    }

    @ViewBuilder private var dateRows: some View {
        let parts: DatePickerComponents = item.allDay ? [.date] : [.date, .hourAndMinute]
        row(item.kind == .event ? L("Début") : L("Date")) {
            DatePicker("", selection: startBinding, displayedComponents: parts)
                .labelsHidden()
                .environment(\.locale, Lang.current.locale)
                .environment(\.calendar, Cal.calendar)
        }
        if item.kind == .event {
            divider
            row(L("Fin")) {
                DatePicker("", selection: endBinding, in: (item.start ?? Cal.today)..., displayedComponents: parts)
                    .labelsHidden()
                    .environment(\.locale, Lang.current.locale)
                    .environment(\.calendar, Cal.calendar)
            }
        }
        if item.kind != .deadline {
            divider
            row(L("Toute la journée")) { Switch(on: item.allDay) { toggleAllDay() } }
        }
    }

    @ViewBuilder private var repeatRows: some View {
        choiceRow(L("Répéter"), ItemText.repeatName(item.repeatRule), .repeatRule)
        if panel == .repeatRule {
            options(Repeat.allCases, selected: item.repeatRule, name: { ItemText.repeatName($0) }) { rule in
                item.repeatRule = rule
                if rule != .yearly { item.birthday = false }
            }
        }
        if item.repeatRule == .yearly && item.kind == .event {
            divider
            row(L("C’est un anniversaire")) { Switch(on: item.birthday) { item.birthday.toggle() } }
        }
        divider
        choiceRow(L("Rappel"), ItemText.reminderName(item.reminder), .reminder)
        if panel == .reminder {
            options(ItemText.reminders, selected: item.reminder, name: { ItemText.reminderName($0) }) { minutes in
                item.reminder = minutes
                if minutes != nil { Notify.ask() }
            }
        }
        if item.kind == .event {
            divider
            row(L("Provisoire, à confirmer")) { Switch(on: item.tentative) { item.tentative.toggle() } }
        }
    }

    private func toggleDate() {
        if item.start == nil {
            item.start = Cal.today
            item.allDay = true
        } else {
            item.start = nil
            item.end = nil
            item.repeatRule = .none
            item.reminder = nil
        }
    }

    private func toggleAllDay() {
        item.allDay.toggle()
        guard let start = item.start else { return }
        if item.allDay {
            item.start = Cal.startOfDay(start)
            if let end = item.end { item.end = Cal.startOfDay(end) }
        } else {
            let base = Cal.addMinutes(Cal.startOfDay(start), 9 * 60)
            item.start = base
            if item.kind == .event {
                let days = item.end.map { Cal.daysBetween(start, $0) } ?? 0
                item.end = Cal.addMinutes(Cal.addDays(Cal.startOfDay(start), max(0, days)), 10 * 60)
            }
        }
    }

    private func choiceRow(_ label: String, _ value: String, _ target: Panel) -> some View {
        Tap({ toggle(target) }) {
            HStack(spacing: 6) {
                Text(label).font(Theme.font(15)).foregroundStyle(Theme.ink)
                Spacer(minLength: 4)
                Text(value).font(Theme.font(15)).foregroundStyle(Theme.ink2).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
            }
            .frame(minHeight: 50)
        }
    }

    private func options<T: Hashable>(_ values: [T], selected: T, name: @escaping (T) -> String,
                                      pick: @escaping (T) -> Void) -> some View {
        Flow(spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Tap({
                    pick(value)
                    panel = nil
                }) {
                    Pill(text: name(value), color: Theme.accent, filled: value == selected, size: 13)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 12)
    }

    // MARK: Trajet

    private var travelSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Trajet"), icon: "tram.fill", color: Theme.purple)
            VStack(spacing: 0) {
                row(L("Compter le trajet")) { Switch(on: item.travel != nil) { toggleTravel() } }
                if let travel = item.travel {
                    divider
                    row(L("Départ")) { MinuteStepper(minutes: travel.depart) { item.travel?.depart = $0 } }
                    divider
                    row(L("Arrivée")) { MinuteStepper(minutes: travel.arrive) { item.travel?.arrive = $0 } }
                    divider
                    Segmented(options: TravelMode.allCases.map { ($0, ItemText.travelName($0)) }, selected: travel.mode,
                              stretch: true) { item.travel?.mode = $0 }
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 14)
            .card(radius: 18, border: Color.clear)
        }
    }

    private func toggleTravel() {
        if item.travel != nil {
            item.travel = nil
            return
        }
        let start = item.start.map { Cal.minutes($0) } ?? 9 * 60
        item.travel = Travel(depart: max(0, start - 50), arrive: max(0, start - 10), mode: .transit)
    }

    // MARK: À emporter

    private var belongingsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("À emporter"), icon: "bag", color: Theme.orange)
            VStack(spacing: 0) {
                ForEach(item.belongings) { line in
                    HStack(spacing: 8) {
                        Tap({ toggleLine(line.id) }) {
                            CheckCircle(done: line.done, size: 20).frame(width: 30, height: 44)
                        }
                        Text(line.text)
                            .font(Theme.font(15))
                            .foregroundStyle(Theme.ink)
                            .strikethrough(line.done)
                        Spacer(minLength: 4)
                        Tap({ item.belongings.removeAll { $0.id == line.id } }) {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink3)
                                .frame(width: 30, height: 44)
                        }
                        .accessibilityLabel(L("Retirer"))
                    }
                    divider
                }
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink3)
                        .frame(width: 30)
                    TextField(L("Ajouter un objet"), text: $newLine)
                        .font(Theme.font(15))
                        .focused($focus, equals: .line)
                        .submitLabel(.done)
                        .onSubmit { addLine(keepFocus: true) }
                }
                .frame(height: 46)
            }
            .padding(.horizontal, 12)
            .card(radius: 18, border: Color.clear)
        }
    }

    private func toggleLine(_ id: UUID) {
        guard let index = item.belongings.firstIndex(where: { $0.id == id }) else { return }
        item.belongings[index].done.toggle()
    }

    private func addLine(keepFocus: Bool) {
        let text = newLine.trimmingCharacters(in: .whitespacesAndNewlines)
        newLine = ""
        guard !text.isEmpty else { return }
        item.belongings.append(CheckLine(text: text))
        if keepFocus { focus = .line }
    }

    // MARK: Montant, lien, images, notes

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Montant ou référence"), icon: "creditcard")
            TextField(L("29,99 € par mois, contrat n° 1234…"), text: $item.amount)
                .font(Theme.font(15))
                .focused($focus, equals: .amount)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .card(radius: 18, border: Color.clear)
        }
    }

    private var linkSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Lien"), icon: "link")
            HStack(spacing: 8) {
                TextField(L("Site de réservation, billet en ligne…"), text: $item.link)
                    .font(Theme.font(15))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .link)
                if !item.link.isEmpty {
                    Tap({ External.link(item.link) }) {
                        Image(systemName: "arrow.up.right.square").font(.system(size: 18)).foregroundStyle(Theme.accent)
                            .frame(width: 32, height: 44)
                    }
                    .accessibilityLabel(L("Ouvrir le lien"))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .card(radius: 18, border: Color.clear)
        }
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Images"), icon: "photo")
            Flow(spacing: 8) {
                ForEach(Array(item.images.enumerated()), id: \.offset) { index, name in
                    Tap({ ui.viewer = Viewer(images: item.images, index: index) }) {
                        Thumb(name: name, side: 64)
                    }
                    .overlay(alignment: .topLeading) {
                        Tap({ removeImage(name) }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(Color.white, Color.black.opacity(0.6))
                                .frame(width: 26, height: 26)
                        }
                        .accessibilityLabel(L("Retirer l’image"))
                    }
                }
                PhotosPicker(selection: $photos, maxSelectionCount: 6, matching: .images) {
                    VStack(spacing: 3) {
                        Image(systemName: "plus").font(.system(size: 17, weight: .semibold))
                        Text(L("Billet, plan…")).font(Theme.font(9.5, .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(Theme.accent)
                    .frame(width: 64, height: 64)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accentSoft))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 18, border: Color.clear)
        }
    }

    private func removeImage(_ name: String) {
        item.images.removeAll { $0 == name }
    }

    private func importPhotos(_ picked: [PhotosPickerItem]) {
        guard !picked.isEmpty else { return }
        photos = []
        for entry in picked {
            entry.loadTransferable(type: Data.self) { result in
                guard case .success(let data?) = result, let name = ImageStore.save(data) else { return }
                DispatchQueue.main.async { item.images.append(name) }
            }
        }
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(item.kind == .memo ? L("Texte") : L("Notes"), icon: "text.alignleft")
            TextField(L("Code d’accès, numéro de réservation, à ne pas oublier…"), text: $item.note, axis: .vertical)
                .font(Theme.font(15))
                .lineLimit(item.kind == .memo ? 6...30 : 3...14)
                .focused($focus, equals: .note)
                .padding(14)
                .card(radius: 18, border: Color.clear)
        }
    }

    // MARK: Fait, masquer, supprimer

    private var actionsSection: some View {
        VStack(spacing: 0) {
            if item.kind == .todo || item.kind == .deadline {
                actionRow(item.done ? "arrow.uturn.backward.circle" : "checkmark.circle",
                          item.done ? L("Remettre à faire") : L("Marquer comme fait"), Theme.accent) {
                    item.done.toggle()
                    save()
                }
                divider
            }
            actionRow(item.hidden ? "eye" : "eye.slash", item.hidden ? L("Afficher de nouveau") : L("Masquer"), Theme.ink2) {
                item.hidden.toggle()
                save()
            }
            divider
            actionRow("trash", confirmDelete ? L("Toucher encore pour supprimer") : L("Supprimer"), Theme.red) {
                if confirmDelete {
                    store.delete([item.id])
                    ui.closeEditor()
                    ui.say(item.phone == nil || item.phone?.gone == true ? L("Supprimé") : L("Retiré de Rosace, gardé dans le calendrier"))
                } else {
                    confirmDelete = true
                }
            }
        }
        .padding(.horizontal, 14)
        .card(radius: 18, border: Color.clear)
    }

    private func actionRow(_ icon: String, _ label: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Tap(action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 17)).frame(width: 24)
                Text(label).font(Theme.font(15, .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(color)
            .frame(minHeight: 50)
        }
    }

    // MARK: Enregistrer, annuler

    private func cancel() {
        // Les images ajoutées puis abandonnées ne restent pas sur le disque.
        let kept = Set(store.item(item.id)?.images ?? [])
        for name in item.images where !kept.contains(name) { ImageStore.remove(name) }
        focus = nil
        ui.closeEditor()
    }

    private func save() {
        addLine(keepFocus: false)
        var copy = item
        copy.title = copy.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.title.isEmpty && copy.note.isEmpty && copy.images.isEmpty {
            ui.say(L("Donnez un titre"))
            focus = .title
            return
        }
        if copy.title.isEmpty, let line = copy.note.split(separator: "\n").first { copy.title = String(line.prefix(60)) }
        if copy.kind == .event, let start = copy.start {
            if copy.allDay {
                if let end = copy.end, end < start { copy.end = nil }
            } else if (copy.end ?? start) <= start {
                copy.end = Cal.addMinutes(start, 60)
            }
        }
        if copy.kind == .memo {
            copy.start = nil
            copy.end = nil
            copy.repeatRule = .none
            copy.reminder = nil
            copy.travel = nil
        }
        if copy.kind != .event {
            copy.travel = nil
            copy.tentative = false
        }
        if copy.repeatRule != .yearly { copy.birthday = false }
        copy.inbox = false
        let before = store.item(copy.id)?.images ?? []
        for name in before where !copy.images.contains(name) { ImageStore.remove(name) }
        store.upsert(copy)
        Haptic.done()
        focus = nil
        if isNew, let start = copy.start, ui.screen == .calendar, !Cal.sameMonth(start, ui.anchor) {
            ui.anchor = Cal.startOfDay(start)
        }
        ui.closeEditor()
        ui.say(isNew ? L("Ajouté") : L("Enregistré"))
    }
}

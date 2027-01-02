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
    let open: Bool
    /// Toucher l'heure elle-même : la choisir d'un coup.
    let touch: () -> Void
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            button("minus", L("Plus tôt")) { change(max(0, minutes - 5)) }
            Tap(touch) {
                Text(Fmt.looseTime(minutes))
                    .font(Theme.font(16, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(open ? Theme.accent : Theme.ink)
                    .frame(minWidth: 56)
                    .frame(height: 40)
            }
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
    @State private var choosing = false
    @State private var photos: [PhotosPickerItem] = []
    @FocusState private var focus: Field?

    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    enum Panel { case kind, tags, emoji, color, startDay, startTime, endDay, endTime, repeatRule, until, reminder, depart, arrive }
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
            ScrollViewReader { proxy in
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
                // Un calendrier qui se déplie sous le bas de l'écran : on fait défiler juste ce qu'il faut pour le voir.
                .onChange(of: panel) { _, now in
                    guard now != nil else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(EditorView.panelEnd) }
                    }
                }
            }
        }
        .onAppear {
            if isNew && Launch.shot == nil && item.title.isEmpty { focus = .title }
        }
        // Coché dans la liste ou confirmé sur l'accueil pendant que le détail est ouvert : « Enregistrer » ne doit pas le défaire.
        .onChange(of: store.item(item.id)) { _, now in
            guard let now, let opened = ui.draft, opened.id == now.id else { return }
            let mine = item.following(now, since: opened)
            ui.draft = opened.following(now, since: opened)
            item = mine
        }
        .onChange(of: focus) { _, now in
            guard now != nil else { return }
            Keyboard.caretToEnd()
            Keyboard.showCaret(after: 0.5)      // d'un champ à l'autre, le clavier est déjà là
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            if focus != nil { Keyboard.showCaret() }
        }
        .onChange(of: [item.title, item.note]) { _, _ in if focus != nil { Keyboard.showCaret() } }
        .onChange(of: item.belongings.count) { _, _ in if focus == .line { Keyboard.showCaret(after: 0.15) } }
        .onChange(of: photos) { _, picked in importPhotos(picked) }
        .onChange(of: item) { _, new in if ui.draft?.id == new.id { ui.working = new } }
        .onChange(of: item.title) { _, new in
            // La touche « retour » ferme le clavier : un titre tient en un paragraphe.
            guard new.contains(where: \.isNewline) else { return }
            item.title = new.split(whereSeparator: \.isNewline).joined(separator: " ")
            focus = nil
        }
        .onChange(of: ui.saveToken) { _, _ in if save() { ui.left() } }
        .photosPicker(isPresented: $choosing, selection: $photos, maxSelectionCount: 6, matching: .images)
    }

    private static let panelEnd = "bas du volet"

    /// Ce qui se déplie sous une ligne. Son bas porte une marque, un peu plus bas que lui, que l'on amène à l'écran.
    private func fold<Content: View>(_ content: Content) -> some View {
        let margin = screen.bottomPad + 6
        return content
            .padding(.bottom, 12)
            .overlay(alignment: .bottom) {
                Color.clear.frame(width: 1, height: margin).id(EditorView.panelEnd).padding(.bottom, -margin)
            }
            .transition(.opacity)
    }

    /// Un champ : le doigt y met le curseur, le pointeur du pavé virtuel aussi.
    private func field<Content: View>(_ target: Field, _ label: String, _ content: Content) -> some View {
        content.focused($focus, equals: target).accessibilityLabel(label).padTarget(tap: { focus = target })
    }

    // MARK: Barre du haut

    private var bar: some View {
        ZStack {
            Text(L("Détail"))
                .font(Theme.font(16, .bold))
                .foregroundStyle(Theme.ink)
            HStack {
                Tap({ focus = nil; ui.leave() }) {
                    Text(L("Annuler"))
                        .font(Theme.font(16))
                        .foregroundStyle(Theme.accent)
                        .frame(height: 44)
                }
                Spacer()
                Tap({ _ = save() }) {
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
                 : L("Repris du calendrier de l’iPhone, où ce rendez-vous n’est jamais modifié. Ce que vous changez ici reste dans Rosace."))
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
            if panel == .tags { fold(tagChooser) }
            divider
            titleRow
            if panel == .emoji { fold(emojiChooser) }
            if !item.tagIDs.isEmpty {
                divider
                tagChips
            }
            divider
            colorRow
            if panel == .color { fold(colorChooser) }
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
                  selected: item.kind, stretch: true) { kind in
            // Une échéance déjà enregistrée peut toujours le redevenir.
            if kind == .deadline, ui.draft?.kind != .deadline { ui.need(.deadlines) { setKind(kind) } } else { setKind(kind) }
        }
            .padding(.bottom, 12)
    }

    private func setKind(_ kind: Kind) {
        item.kind = kind
        switch kind {
        case .event:
            if item.start == nil {
                item.start = Cal.nextHour()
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
                field(.tag, L("Nouveau tag"), TextField(L("Nouveau tag"), text: $newTag)
                    .font(Theme.font(14))
                    .submitLabel(.done)
                    .onSubmit { addTag() })
                Tap({ addTag() }) {
                    Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
                }
                .accessibilityLabel(L("Ajouter le tag"))
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.group))
        }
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
            field(.title, L("Titre"), TextField(L("Titre"), text: $item.title, axis: .vertical)
                .font(Theme.font(17, .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1...3)
                .submitLabel(.done))
        }
        .padding(.vertical, 12)
    }

    /// La couleur de ce seul élément. « Auto » : celle de son tag, ou de son type.
    private var colorRow: some View {
        Tap({ toggle(.color) }) {
            row(L("Couleur")) {
                if item.color == nil { Text(L("Auto")).font(Theme.font(14)).foregroundStyle(Theme.ink2) }
                Circle().fill(store.tint(item) ?? Theme.kindColor(item.kind)).frame(width: 20, height: 20)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
            }
        }
        .accessibilityLabel(L("Couleur") + ", " + (item.color.map { Theme.tagColorNames[$0 % Theme.tagColorNames.count] } ?? L("Auto")))
    }

    private var colorChooser: some View {
        Flow(spacing: 4) {
            let picked = item.color
            Tap({ pick(nil) }) {
                Text(L("Auto"))
                    .font(Theme.font(13, .semibold))
                    .foregroundStyle(picked == nil ? Theme.accent : Theme.ink2)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(picked == nil ? Theme.accentSoft : Theme.group))
                    .frame(height: 40)
            }
            .accessibilityAddTraits(picked == nil ? .isSelected : [])
            ForEach(Array(Theme.tagColorNames.enumerated()), id: \.offset) { rank, name in
                Tap({ pick(rank) }) {
                    Circle()
                        .fill(Theme.tagColor(rank))
                        .frame(width: 27, height: 27)
                        .padding(3.5)
                        .overlay { if picked == rank { Circle().strokeBorder(Theme.tagColor(rank), lineWidth: 2) } }
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel(name)
                .accessibilityAddTraits(picked == rank ? .isSelected : [])
            }
        }
    }

    private func pick(_ color: Int?) {
        Haptic.tick()
        item.color = color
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
            if text != item.place?.name { found = [] }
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
            field(.place, L("Lieu"), TextField(L("Lieu"), text: placeName)
                .font(Theme.font(15.5))
                .foregroundStyle(Theme.ink)
                .submitLabel(.search)
                .onSubmit { searchPlaces() })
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
            Switch(L("Prévenir à l’arrivée"), on: item.arrivalAlert) {
                if item.place?.lat == nil {
                    ui.say(L("Cherchez d’abord le lieu avec la loupe"))
                    return
                }
                item.arrivalAlert.toggle()
                if item.arrivalAlert {
                    askReminders()
                    if !Notify.askLocation() { ui.say(L("Position refusée : à autoriser dans l’app Réglages")) }
                }
            }
        }
        .frame(minHeight: 50)
    }

    // MARK: Date et heure

    /// Change le début. La fin suit, et le trajet aussi : les durées ne changent pas.
    private func setStart(_ new: Date) {
        let old = item.start ?? new
        item.start = new
        if let end = item.end {
            item.end = item.allDay ? Cal.addDays(Cal.startOfDay(end), Cal.daysBetween(old, new)) : end.addingTimeInterval(new.timeIntervalSince(old))
        }
        let shift = Cal.minutes(new) - Cal.minutes(old)
        if shift != 0, !item.allDay, var travel = item.travel {
            travel.depart = min(24 * 60 - 1, max(0, travel.depart + shift))
            travel.arrive = min(24 * 60 - 1, max(0, travel.arrive + shift))
            item.travel = travel
        }
        if let until = item.repeatUntil, until < Cal.startOfDay(new) { item.repeatUntil = nil }
    }

    private func setStartDay(_ day: Date) {
        setStart(item.allDay ? Cal.startOfDay(day) : Cal.at(day, Cal.minutes(item.start ?? day)))
        close()
    }

    private func setStartTime(_ minutes: Int) {
        setStart(Cal.at(item.start ?? Cal.today, minutes))
    }

    private var end: Date { item.end ?? item.start ?? Cal.today }

    private func setEndDay(_ day: Date) {
        let start = item.start ?? day
        if item.allDay {
            item.end = max(Cal.startOfDay(day), Cal.startOfDay(start))
        } else {
            let new = Cal.at(day, Cal.minutes(end))
            item.end = new > start ? new : Cal.addMinutes(start, 60)
        }
        close()
    }

    /// Une fin avant le début, c'est le lendemain : de 22 h à 1 h.
    private func setEndTime(_ minutes: Int) {
        guard let start = item.start else { return }
        var day = Cal.startOfDay(end)
        let first = Cal.startOfDay(start)
        if day == Cal.addDays(first, 1), Cal.minutes(end) <= Cal.minutes(start) { day = first }
        let new = Cal.at(day, minutes)
        item.end = new > start ? new : Cal.at(Cal.addDays(first, 1), minutes)
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.15)) { panel = nil }
    }

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Date et heure"))
            VStack(spacing: 0) {
                if item.kind == .todo {
                    row(L("Avec une date")) { Switch(L("Avec une date"), on: item.start != nil) { toggleDate() } }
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
        let start = item.start ?? Cal.today
        whenRow(item.kind == .event ? L("Début") : L("Date"), start, day: .startDay, time: .startTime)
        if panel == .startDay { fold(DayPicker(selected: start) { setStartDay($0) }) }
        if panel == .startTime { fold(TimePicker(minutes: Cal.minutes(start), pick: { setStartTime($0) }, done: close)) }
        if item.kind == .event {
            divider
            whenRow(L("Fin"), end, day: .endDay, time: .endTime)
            if panel == .endDay { fold(DayPicker(selected: end, from: start) { setEndDay($0) }) }
            if panel == .endTime { fold(TimePicker(minutes: Cal.minutes(end), pick: { setEndTime($0) }, done: close)) }
        }
        if item.kind != .deadline {
            divider
            row(L("Toute la journée")) { Switch(L("Toute la journée"), on: item.allDay) { toggleAllDay() } }
        }
    }

    /// « Début    lun. 4 janv. 2027  15:00 » : le jour et l'heure se touchent chacun.
    private func whenRow(_ label: String, _ date: Date, day: Panel, time: Panel) -> some View {
        row(label) {
            HStack(spacing: 6) {
                WhenPill(text: Fmt.dayShort(date), label: label, open: panel == day) { toggle(day) }
                if !item.allDay {
                    WhenPill(text: Fmt.time(date), label: label, open: panel == time) { toggle(time) }.layoutPriority(1)
                }
            }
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
        if item.repeatRule != .none {
            divider
            row(L("Jusqu’au")) {
                WhenPill(text: item.repeatUntil.map { Fmt.dayShort($0) } ?? L("Sans fin"), label: L("Jusqu’au"), open: panel == .until) {
                    toggle(.until)
                }
            }
            if panel == .until {
                fold(VStack(spacing: 6) {
                    DayPicker(selected: item.repeatUntil, from: item.start) {
                        item.repeatUntil = Cal.startOfDay($0)
                        close()
                    }
                    if item.repeatUntil != nil {
                        Tap({
                            item.repeatUntil = nil
                            close()
                        }) {
                            Text(L("Sans fin")).font(Theme.font(14, .semibold)).foregroundStyle(Theme.accent)
                                .frame(maxWidth: .infinity).frame(height: 38)
                        }
                    }
                })
            }
        }
        if item.repeatRule == .yearly && item.kind == .event {
            divider
            row(L("C’est un anniversaire")) { Switch(L("C’est un anniversaire"), on: item.birthday) { item.birthday.toggle() } }
        }
        divider
        choiceRow(L("Rappel"), ItemText.reminderName(item.reminder), .reminder)
        if panel == .reminder {
            options(ItemText.reminders, selected: item.reminder, name: { ItemText.reminderName($0) }) { minutes in
                item.reminder = minutes
                if minutes != nil { askReminders() }
            }
        }
        if item.kind == .event {
            divider
            row(L("Provisoire, à confirmer")) { Switch(L("Provisoire, à confirmer"), on: item.tentative) { item.tentative.toggle() } }
        }
    }

    /// Demande à iOS le droit d'envoyer des rappels, et dit quand il manque.
    private func askReminders() {
        Notify.ask { granted, _ in
            if !granted { ui.say(L("Rappels refusés : à autoriser dans l’app Réglages")) }
        }
    }

    private func toggleDate() {
        panel = nil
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
        panel = nil
        item.allDay.toggle()
        guard let start = item.start else { return }
        if item.allDay {
            item.start = Cal.startOfDay(start)
            if let end = item.end { item.end = Cal.startOfDay(end) }
        } else {
            item.start = Cal.at(start, 9 * 60)
            if item.kind == .event {
                let days = item.end.map { Cal.daysBetween(start, $0) } ?? 0
                item.end = Cal.at(Cal.addDays(start, max(0, days)), 10 * 60)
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
        fold(Flow(spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Tap({
                    pick(value)
                    panel = nil
                }) {
                    Pill(text: name(value), color: Theme.accent, filled: value == selected, size: 13)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: Trajet

    private var travelSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Trajet"), icon: "tram.fill", color: Theme.purple)
            VStack(spacing: 0) {
                row(L("Compter le trajet")) { Switch(L("Compter le trajet"), on: item.travel != nil) { toggleTravel() } }
                if let travel = item.travel {
                    divider
                    row(L("Départ")) {
                        MinuteStepper(minutes: travel.depart, open: panel == .depart, touch: { toggle(.depart) }) { item.travel?.depart = $0 }
                    }
                    if panel == .depart {
                        fold(TimePicker(minutes: travel.depart, pick: { item.travel?.depart = $0 }, done: close))
                    }
                    divider
                    row(L("Arrivée")) {
                        MinuteStepper(minutes: travel.arrive, open: panel == .arrive, touch: { toggle(.arrive) }) { item.travel?.arrive = $0 }
                    }
                    if panel == .arrive {
                        fold(TimePicker(minutes: travel.arrive, pick: { item.travel?.arrive = $0 }, done: close))
                    }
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
        if panel == .depart || panel == .arrive { panel = nil }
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
                    field(.line, L("Ajouter un objet"), TextField(L("Ajouter un objet"), text: $newLine)
                        .font(Theme.font(15))
                        .submitLabel(.done)
                        .onSubmit { addLine(keepFocus: true) })
                    if !newLine.isEmpty {
                        Tap({ addLine(keepFocus: true) }) {
                            Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
                        }
                        .accessibilityLabel(L("Ajouter"))
                    }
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
            field(.amount, L("Montant ou référence"), TextField(L("29,99 € par mois, contrat n° 1234…"), text: $item.amount)
                .font(Theme.font(15))
                .submitLabel(.done))
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
                .onTapGesture { focus = .amount }
                .card(radius: 18, border: Color.clear)
        }
    }

    private var linkSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel(L("Lien"), icon: "link")
            HStack(spacing: 8) {
                field(.link, L("Lien"), TextField(L("Site de réservation, billet en ligne…"), text: $item.link)
                    .font(Theme.font(15))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done))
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
                Tap({ focus = nil; ui.need(.images) { choosing = true } }) {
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
            field(.note, item.kind == .memo ? L("Texte") : L("Notes"), TextField(L("Code d’accès, numéro de réservation, à ne pas oublier…"), text: $item.note, axis: .vertical)
                .font(Theme.font(15))
                .lineLimit(item.kind == .memo ? 6...30 : 3...14))
                .padding(14)
                .contentShape(Rectangle())
                .onTapGesture { focus = .note }
                .card(radius: 18, border: Color.clear)
        }
    }

    // MARK: Fait, masquer, supprimer

    /// Le jour dont on parle, quand l'élément se répète : celui que l'on a touché, sinon le prochain à faire.
    private var turn: Date? {
        guard item.repeatRule != .none, let known = store.item(item.id), known.repeatRule != .none else { return nil }
        return ui.draftDay ?? store.dueDay(known) ?? Planner.next(of: known, from: Cal.today)
    }

    private var isDone: Bool {
        guard item.repeatRule != .none else { return item.done }
        return turn.map { item.doneDays.contains(Cal.key($0)) } ?? false
    }

    private func toggleDone() {
        if item.repeatRule == .none {
            item.done.toggle()
        } else if let turn {
            let key = Cal.key(turn)
            if isDone { item.doneDays.removeAll { $0 == key } } else { item.doneDays.append(key) }
        }
        _ = save()
    }

    private var actionsSection: some View {
        let turn = self.turn
        let which = turn.map { " · " + Fmt.shortDate($0) } ?? ""
        return VStack(spacing: 0) {
            if item.kind == .todo || item.kind == .deadline || isDone, item.repeatRule == .none || turn != nil {
                actionRow(isDone ? "arrow.uturn.backward.circle" : "checkmark.circle",
                          (isDone ? L("Remettre à faire") : L("Marquer comme fait")) + which, Theme.accent) { toggleDone() }
                divider
            }
            actionRow(item.hidden ? "eye" : "eye.slash", item.hidden ? L("Afficher de nouveau") : L("Masquer"), Theme.ink2) {
                item.hidden.toggle()
                _ = save()
            }
            divider
            if let turn {
                // Un rendez-vous qui passe minuit se retire en entier : on nomme le jour où il commence.
                let first = store.item(item.id).map { Planner.begin(of: $0, at: turn) } ?? turn
                actionRow("calendar.badge.minus", L("Retirer seulement ce jour") + " · " + Fmt.shortDate(first), Theme.ink2) {
                    guard save() else { return }
                    store.skip(item.id, turn)
                    ui.say(L("Retiré ce jour-là"))
                }
                divider
            }
            actionRow("trash", confirmDelete ? L("Toucher encore pour supprimer") : (turn == nil ? L("Supprimer") : L("Supprimer toute la série")), Theme.red) {
                if confirmDelete {
                    store.delete(Set([item.id]))
                    ui.closeEditor()
                    ui.say(item.phone == nil || item.phone?.gone == true ? L("Supprimé") : L("Retiré de Rosace, gardé dans le calendrier"))
                } else {
                    confirmDelete = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + Launch.patience) { confirmDelete = false }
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

    // MARK: Enregistrer (annuler : UI.leave)

    /// Vrai si l'élément est enregistré et le détail refermé.
    private func save() -> Bool {
        addLine(keepFocus: false)
        var copy = item
        copy.title = copy.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.title.isEmpty && copy.note.isEmpty && copy.images.isEmpty {
            ui.say(L("Donnez un titre"))
            focus = .title
            return false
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
        if copy.repeatRule != .yearly || copy.kind != .event { copy.birthday = false }
        if copy.place?.lat == nil { copy.arrivalAlert = false }
        // Passer d'un élément simple à une répétition, ou l'inverse : ce qui était fait le reste.
        let known = store.item(copy.id)
        if copy.repeatRule == .none {
            if let known, known.repeatRule != .none, let start = copy.start { copy.done = known.doneDays.contains(Cal.key(start)) }
            copy.repeatUntil = nil
            copy.doneDays = []
            copy.skipDays = []
        } else if copy.done {
            copy.done = false
            if let start = copy.start { copy.doneDays.append(Cal.key(start)) }
        }
        copy.inbox = false
        let before = store.item(copy.id)?.images ?? []
        for name in before where !copy.images.contains(name) { ImageStore.remove(name) }
        store.upsert(copy)
        Haptic.done()
        Sound.noted.play()
        focus = nil
        if isNew, let start = copy.start, ui.screen == .calendar, !Cal.sameMonth(start, ui.anchor) {
            ui.anchor = Cal.startOfDay(start)
        }
        ui.closeEditor()
        ui.say(isNew ? L("Ajouté") : L("Enregistré"))
        return true
    }
}

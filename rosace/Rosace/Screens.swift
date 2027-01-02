import SwiftUI

// La boîte de réception, les tâches et les notes, les échéances et contrats.

// MARK: - Boîte de réception

struct InboxScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let list = store.inbox
        VStack(spacing: 0) {
            ScreenHeader(L("Boîte de réception")) {
                HeaderButton(icon: "plus", label: L("Saisie rapide"), filled: true) { ui.go(.input) }
            }
            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Ce que vous notez à la volée arrive ici. Classez-le quand vous avez un moment."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil").font(.system(size: 15)).foregroundStyle(Theme.ink3)
                        TextField(L("Noter quelque chose…"), text: $text)
                            .font(Theme.font(15))
                            .submitLabel(.done)
                            .focused($focused)
                            .padTarget(tap: { focused = true })
                            .onSubmit { add() }
                        if !text.isEmpty {
                            Tap({ add() }) {
                                Image(systemName: "arrow.up.circle.fill").font(.system(size: 24)).foregroundStyle(Theme.accent)
                            }
                            .accessibilityLabel(L("Ajouter"))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .card(radius: 12)
                    if list.isEmpty {
                        EmptyNote(icon: "tray", title: L("La boîte est vide"))
                    }
                    ForEach(list) { item in
                        InboxRow(item: item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
        }
    }

    private func add() {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var item = Item(kind: .memo, title: clean)
        item.inbox = true
        store.upsert(item)
        text = ""
    }
}

struct InboxRow: View {
    let item: Item
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        // « Demain » se comprend depuis le jour où on l'a noté.
        let parsed = Parser.parse(item.title, now: item.created)
        let when = Draft.when(parsed, now: item.created)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ItemText.title(item))
                        .font(Theme.font(15.5, .semibold))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if !when.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles").font(.system(size: 10, weight: .semibold))
                            Text(when).font(Theme.font(12, .medium))
                        }
                        .foregroundStyle(Theme.accent)
                    }
                    if !item.note.isEmpty {
                        Text(item.note).font(Theme.font(12.5)).foregroundStyle(Theme.ink2).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
                if let first = item.images.first {
                    Tap({ ui.viewer = Viewer(images: item.images, index: 0) }) {
                        Thumb(name: first, count: item.images.count, side: 48)
                    }
                }
            }
            HStack(spacing: 6) {
                file("calendar", L("RDV"), .event, parsed)
                file("checklist", L("Tâche"), .todo, parsed)
                file("note.text", L("Note"), .memo, parsed)
                Spacer(minLength: 0)
                Tap({
                    store.delete([item.id])
                    ui.say(L("Supprimé"))
                }) {
                    Image(systemName: "trash").font(.system(size: 14)).foregroundStyle(Theme.red).frame(width: 36, height: 32)
                }
                .accessibilityLabel(L("Supprimer"))
            }
        }
        .padding(12)
        .card(radius: 12)
    }

    private func file(_ icon: String, _ label: String, _ kind: Kind, _ parsed: Parsed) -> some View {
        Tap({
            var copy = item
            Draft.apply(parsed, kind: kind, to: &copy, now: item.created)
            ui.open(copy)
        }) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(label).font(Theme.font(12.5, .semibold)).lineLimit(1)
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(Theme.accentSoft))
        }
    }
}

// MARK: - Tâches et notes

struct NotesScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let todo = ui.notesTab == .todo
        VStack(spacing: 0) {
            ScreenHeader(todo ? L("Tâches") : L("Notes")) {
                HeaderButton(icon: "plus", label: todo ? L("Nouvelle tâche") : L("Nouvelle note"), filled: true) {
                    ui.create(todo ? .todo : .memo)
                }
            }
            HStack(spacing: 8) {
                Segmented(options: [(Kind.todo, L("Tâches")), (Kind.memo, L("Notes"))], selected: ui.notesTab) { ui.notesTab = $0 }
                Spacer(minLength: 4)
                TagFilterButton()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            HStack {
                if todo {
                    Segmented(options: [(Status.open, L("À faire")), (Status.all, L("Tout")), (Status.hidden, L("Masqués"))],
                              selected: ui.status) { ui.status = $0 }
                } else {
                    // Une note n'est ni faite ni à faire ; une note masquée doit pouvoir se retrouver.
                    Segmented(options: [(false, L("Tout")), (true, L("Masqués"))], selected: ui.status == .hidden) {
                        ui.status = $0 ? .hidden : .open
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            Scroller(bottom: screen.listBottom) {
                if todo { TodoList() } else { MemoList() }
            }
        }
    }
}

struct TodoList: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let all = store.todos(status: ui.status, tags: ui.tagFilter)
        let today = Cal.today
        let open = all.filter { !store.finished($0) }
        let late = open.filter { item in store.dueDay(item).map { $0 < today } ?? false }
        let now = open.filter { item in store.dueDay(item) == today }
        let later = open.filter { item in store.dueDay(item).map { $0 > today } ?? false }
        let free = open.filter { $0.start == nil }
        let done = all.filter { store.finished($0) }
        VStack(alignment: .leading, spacing: 4) {
            if all.isEmpty {
                EmptyNote(icon: "checklist", title: L("Rien à faire"),
                          text: L("Le bouton rond en bas ajoute un rendez-vous, une tâche ou une note."))
            }
            group(L("En retard"), late, Theme.red)
            group(L("Aujourd’hui"), now, Theme.accent)
            group(L("À venir"), later, Theme.ink3)
            group(L("Sans date"), free, Theme.ink3)
            group(L("Fait"), done, Theme.ink3)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private func group(_ title: String, _ items: [Item], _ color: Color) -> some View {
        if !items.isEmpty {
            SectionTitle(text: title + " · " + String(items.count), color: color).padding(.top, 10).padding(.bottom, 2)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    TodoRow(item: item)
                    if item.id != items.last?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 46) }
                }
            }
            .padding(.vertical, 3)
            .card(radius: 12)
        }
    }
}

struct MemoList: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let memos = store.memos(tags: ui.tagFilter, hidden: ui.status == .hidden)
        VStack(alignment: .leading, spacing: 8) {
            if memos.isEmpty {
                EmptyNote(icon: "note.text", title: L("Aucune note"),
                          text: L("Codes, tailles, idées de cadeaux : ce qu’on veut retrouver vite."))
            }
            ForEach(memos) { item in
                let tags = store.tags(of: item)
                let active = ui.draft?.id == item.id
                HStack(alignment: .top, spacing: 8) {
                    Tap({ ui.open(item) }, hold: { ui.popup = .actions(ItemRef(item)) }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ItemText.title(item))
                                .font(Theme.font(15.5, .bold))
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            if !item.note.isEmpty {
                                Text(item.note)
                                    .font(Theme.font(13))
                                    .foregroundStyle(Theme.ink2)
                                    .lineLimit(4)
                                    .multilineTextAlignment(.leading)
                            }
                            HStack(spacing: 5) {
                                ForEach(tags) { TagPill(tag: $0) }
                                Text(Fmt.shortDate(item.modified)).font(Theme.font(11)).foregroundStyle(Theme.ink3)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    RowActions(item: item)
                }
                .padding(12)
                .card(radius: 12, border: active ? Theme.accent : Theme.line)
                .itemMenu(ItemRef(item))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
    }
}

// MARK: - Échéances et contrats

struct DeadlinesScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    var body: some View {
        let list = store.deadlines()
        VStack(spacing: 0) {
            ScreenHeader(L("Échéances et contrats")) {
                HeaderButton(icon: "plus", label: L("Nouvelle échéance"), filled: true) { ui.create(.deadline) }
            }
            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Abonnements à résilier, papiers à renouveler, garanties : la date qui compte, et un rappel la veille."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                    PassHint(extra: .deadlines)
                    if list.isEmpty {
                        EmptyNote(icon: "hourglass", title: L("Aucune échéance"))
                    }
                    ForEach(list, id: \.item.id) { entry in
                        DeadlineRow(item: entry.item, next: entry.next)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
        }
    }
}

struct DeadlineRow: View {
    let item: Item
    let next: Date
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let gap = Cal.daysBetween(Cal.today, next)
        let color = gap <= 7 ? Theme.red : (gap <= 30 ? Theme.orange : Theme.ink2)
        let active = ui.draft?.id == item.id
        HStack(spacing: 8) {
            Tap({ ui.open(item, day: next) }, hold: { ui.popup = .actions(ItemRef(item, day: next)) }) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "hourglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(color)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(color.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ItemText.title(item))
                            .font(Theme.font(15.5, .bold))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                        Text(Fmt.day(next)).font(Theme.font(12.5)).foregroundStyle(Theme.ink2)
                        HStack(spacing: 5) {
                            Pill(text: ItemText.countdown(next), color: color, size: 11.5)
                            if item.repeatRule != .none {
                                Pill(text: ItemText.repeatName(item.repeatRule), icon: "repeat", color: Theme.ink2, size: 11.5)
                            }
                        }
                        if !item.amount.isEmpty {
                            Text(item.amount).font(Theme.font(12.5, .medium)).foregroundStyle(Theme.ink2).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            RowActions(item: item)
            // Si elle se répète, c'est cette fois-ci qui est faite ; la suivante prend sa place.
            Tap({
                ui.toggleDone(item.id.uuidString, done: false) {
                    store.setDone(item.id, true)
                    ui.say(L("Marqué comme fait"))
                }
            }) {
                CheckCircle(done: ui.finishing[item.id.uuidString] != nil, color: color).frame(width: 36, height: 44)
            }
            .accessibilityLabel(L("Marquer comme fait"))
        }
        .padding(12)
        .card(radius: 12, border: active ? Theme.accent : Theme.line)
        .itemMenu(ItemRef(item, day: next))
    }
}

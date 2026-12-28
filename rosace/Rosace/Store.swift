import Foundation
import Observation

// Le carnet : les éléments, les tags et les réglages, gardés dans un fichier JSON du dossier Documents.
// Rien ne quitte l'appareil.

@Observable
final class Store {
    var items: [Item] = []
    var tags: [Tag] = []
    var settings = Settings()

    /// Faux pendant les captures et les essais : rien n'est écrit sur le disque.
    @ObservationIgnored var persists = true
    /// Appelé après chaque changement (pour reprogrammer les rappels).
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var pending: DispatchWorkItem?

    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
    }
    static var fileURL: URL { documents.appendingPathComponent("rosace.json") }
    static var imagesDir: URL { documents.appendingPathComponent("images", isDirectory: true) }

    // MARK: Lecture et écriture

    func load() {
        if let data = try? Data(contentsOf: Store.fileURL), let archive = try? JSONDecoder().decode(Archive.self, from: data) {
            items = archive.items
            tags = archive.tags
            settings = archive.settings
        }
        applySettings()
    }

    func applySettings() {
        Cal.firstWeekdaySetting = settings.firstWeekday
        Holidays.setting = settings.holidays
        Lang.apply(settings.language)
    }

    func archiveData() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(Archive(version: 1, items: items, tags: tags, settings: settings))
    }

    /// À appeler après tout changement : enregistre un peu plus tard, en une fois.
    func touch() {
        onChange?()
        guard persists else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        guard persists, let data = archiveData() else { return }
        try? data.write(to: Store.fileURL, options: [.atomic])
    }

    /// Remplace tout par une sauvegarde exportée. Faux si le fichier n'est pas lisible.
    func restore(from data: Data) -> Bool {
        guard let archive = try? JSONDecoder().decode(Archive.self, from: data) else { return false }
        items = archive.items
        tags = archive.tags
        settings = archive.settings
        applySettings()
        touch()
        return true
    }

    // MARK: Éléments

    func item(_ id: UUID) -> Item? { items.first { $0.id == id } }

    func upsert(_ item: Item) {
        var copy = item
        copy.modified = Date()
        if let index = items.firstIndex(where: { $0.id == copy.id }) {
            items[index] = copy
        } else {
            items.append(copy)
        }
        touch()
    }

    func delete(_ ids: Set<UUID>) {
        for item in items where ids.contains(item.id) {
            for name in item.images where !name.hasPrefix("sample-") {
                try? FileManager.default.removeItem(at: Store.imagesDir.appendingPathComponent(name))
            }
        }
        // Un rendez-vous du calendrier de l'iPhone retiré d'ici y reste ; il ne doit pas revenir à la prochaine lecture.
        settings.phoneIgnored += items.filter { ids.contains($0.id) }.compactMap { $0.phone?.key }
        items.removeAll { ids.contains($0.id) }
        touch()
    }

    func setDone(_ occ: Occ, _ done: Bool) {
        guard let index = items.firstIndex(where: { $0.id == occ.item.id }) else { return }
        if items[index].repeatRule == .none {
            items[index].done = done
        } else {
            let key = Cal.key(occ.day)
            items[index].doneDays.removeAll { $0 == key }
            if done { items[index].doneDays.append(key) }
        }
        items[index].modified = Date()
        touch()
    }

    /// Pour un élément sans date (tâche ou note de la liste).
    func setDone(_ id: UUID, _ done: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].done = done
        items[index].modified = Date()
        touch()
    }

    func setHidden(_ ids: Set<UUID>, _ hidden: Bool) {
        for index in items.indices where ids.contains(items[index].id) { items[index].hidden = hidden }
        touch()
    }

    func setDone(_ ids: Set<UUID>, _ done: Bool) {
        for index in items.indices where ids.contains(items[index].id) { items[index].done = done }
        touch()
    }

    /// Un élément provisoire devient ferme.
    func confirm(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].tentative = false
        touch()
    }

    // MARK: Tags

    func tag(_ id: UUID) -> Tag? { tags.first { $0.id == id } }

    func tags(of item: Item) -> [Tag] { item.tagIDs.compactMap { tag($0) } }

    @discardableResult
    func addTag(_ name: String, color: Int? = nil) -> Tag {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = tags.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) { return existing }
        let tag = Tag(name: clean, color: color ?? tags.count % 8)
        tags.append(tag)
        touch()
        return tag
    }

    func removeTag(_ id: UUID) {
        tags.removeAll { $0.id == id }
        for index in items.indices { items[index].tagIDs.removeAll { $0 == id } }
        touch()
    }

    // MARK: Vues sur les données

    func agenda(from: Date, to: Date, status: Status = .open, tags: Set<UUID> = []) -> [Int: [Occ]] {
        Planner.agenda(items, from: from, to: to, status: status, tags: tags)
    }

    func day(_ day: Date, status: Status = .open, tags: Set<UUID> = []) -> [Occ] {
        agenda(from: day, to: day, status: status, tags: tags)[Cal.key(day)] ?? []
    }

    /// Les éléments provisoires à venir, du plus proche au plus lointain.
    func awaiting(tags: Set<UUID> = []) -> [Item] {
        let today = Cal.today
        return items
            .filter { $0.tentative && !$0.hidden && !$0.inbox && !$0.done && ($0.start ?? today) >= today }
            .filter { tags.isEmpty || !tags.isDisjoint(with: $0.tagIDs) }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
    }

    var inbox: [Item] {
        items.filter { $0.inbox && !$0.hidden }.sorted { $0.created > $1.created }
    }

    /// Les tâches à faire : en retard, du jour, puis sans date.
    func todos(status: Status, tags: Set<UUID> = []) -> [Item] {
        items
            .filter { $0.kind == .todo && !$0.inbox }
            .filter { tags.isEmpty || !tags.isDisjoint(with: $0.tagIDs) }
            .filter { item in
                switch status {
                case .open: return !item.hidden && !item.done
                case .all: return !item.hidden
                case .hidden: return item.hidden
                }
            }
            .sorted { a, b in
                if a.done != b.done { return !a.done }
                switch (a.start, b.start) {
                case let (x?, y?): return x < y
                case (nil, nil): return a.created < b.created
                case (nil, _): return false
                case (_, nil): return true
                }
            }
    }

    func memos(tags: Set<UUID> = []) -> [Item] {
        items
            .filter { $0.kind == .memo && !$0.inbox && !$0.hidden }
            .filter { tags.isEmpty || !tags.isDisjoint(with: $0.tagIDs) }
            .sorted { $0.modified > $1.modified }
    }

    /// Les échéances et contrats, avec leur prochaine date, les plus proches d'abord.
    func deadlines() -> [(item: Item, next: Date)] {
        let today = Cal.today
        return items
            .filter { $0.kind == .deadline && !$0.inbox && !$0.hidden && !$0.done }
            .compactMap { item -> (item: Item, next: Date)? in
                if let next = Planner.next(of: item, from: today) { return (item, next) }
                if let start = item.start { return (item, Cal.startOfDay(start)) }
                return nil
            }
            .sorted { $0.next < $1.next }
    }

    func birthdays() -> [(item: Item, next: Date)] {
        let today = Cal.today
        return items
            .filter { $0.birthday && !$0.hidden }
            .compactMap { item -> (item: Item, next: Date)? in
                guard let next = Planner.next(of: item, from: today) else { return nil }
                return (item, next)
            }
            .sorted { $0.next < $1.next }
    }

    func search(_ query: String) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return items.filter { item in
            item.title.localizedCaseInsensitiveContains(q) || item.note.localizedCaseInsensitiveContains(q)
                || (item.place?.name.localizedCaseInsensitiveContains(q) ?? false)
        }
        .sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
    }

    // MARK: Exemples

    func loadSamples() {
        let sample = Samples.make(now: Clock.now)
        forgetPhone()
        tags = sample.tags
        items = sample.items
        settings.welcomed = true
        touch()
    }

    func clearAll() {
        delete(Set(items.map(\.id)))
        tags = []
        forgetPhone()
        touch()
    }
}

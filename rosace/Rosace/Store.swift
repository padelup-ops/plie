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
        if let data = try? Data(contentsOf: Store.fileURL) {
            if let archive = try? JSONDecoder().decode(Archive.self, from: data) {
                items = archive.items
                tags = archive.tags
                settings = archive.settings
                sweepImages()
            } else {
                // Illisible : mis de côté, pour que le carnet vide ne l'écrase pas à la première écriture.
                let aside = Store.documents.appendingPathComponent("rosace-illisible-\(Int(Date().timeIntervalSince1970)).json")
                try? data.write(to: aside, options: [.atomic])
                // Ce qui avait été copié dans le calendrier de l'iPhone y reste : c'est peut-être tout ce qu'il en reste.
                try? FileManager.default.removeItem(at: PhoneCopies.fileURL)
            }
        }
        applySettings()
    }

    /// Efface les images qui ne servent plus à aucun élément (ajoutées puis abandonnées, exemples remplacés…).
    func sweepImages() {
        guard persists, let names = try? FileManager.default.contentsOfDirectory(atPath: Store.imagesDir.path) else { return }
        let used = Set(items.flatMap(\.images))
        for name in names where !used.contains(name) {
            try? FileManager.default.removeItem(at: Store.imagesDir.appendingPathComponent(name))
        }
    }

    /// L'appareil a changé de fuseau : « toute la journée » reste le même jour, les heures suivent l'endroit où l'on est.
    func changeZone() {
        let data = archiveData()
        applySettings()
        guard let data, let archive = try? JSONDecoder().decode(Archive.self, from: data) else { return }
        items = archive.items
        touch()
    }

    func applySettings() {
        Cal.firstWeekdaySetting = settings.firstWeekday
        Holidays.setting = settings.holidays
        Lang.apply(settings.language)
        Sound.on = settings.sounds
    }

    /// Le carnet en JSON. `images` : avec les images jointes, pour une sauvegarde que l'on emporte ailleurs.
    func archiveData(images: Bool = false) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var archive = Archive(version: 1, items: items, tags: tags, settings: settings)
        if images {
            var files: [String: Data] = [:]
            for name in Set(items.flatMap(\.images)) {
                files[name] = try? Data(contentsOf: Store.imagesDir.appendingPathComponent(name))
            }
            archive.files = files
        }
        return try? encoder.encode(archive)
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
        pending?.cancel()
        pending = nil
        guard persists, let data = archiveData() else { return }
        try? data.write(to: Store.fileURL, options: [.atomic])
    }

    /// L'appli s'en va : ce qui attendait d'être écrit l'est tout de suite.
    func flush() {
        if pending != nil { saveNow() }
    }

    /// Remplace tout par une sauvegarde exportée. Faux si le fichier n'est pas lisible.
    func restore(from data: Data) -> Bool {
        guard let archive = try? JSONDecoder().decode(Archive.self, from: data) else { return false }
        if persists, let files = archive.files, !files.isEmpty {
            try? FileManager.default.createDirectory(at: Store.imagesDir, withIntermediateDirectories: true)
            for (name, image) in files where !name.contains("/") {
                try? image.write(to: Store.imagesDir.appendingPathComponent(name), options: [.atomic])
            }
        }
        items = archive.items
        tags = archive.tags
        settings = archive.settings
        settings.introSeen = true
        applySettings()
        sweepImages()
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

    /// Depuis une liste sans calendrier (tâches, échéances). S'il se répète : la prochaine fois qui reste à faire, ou la
    /// dernière cochée.
    func setDone(_ id: UUID, _ done: Bool) {
        guard let item = item(id) else { return }
        guard item.repeatRule != .none else { return setDone(Occ(item: item, day: Cal.today, first: true), done) }
        if done {
            if let day = dueDay(item) { setDone(Occ(item: item, day: day, first: true), true) }
        } else if let last = item.doneDays.max() {
            setDone(Occ(item: item, day: Cal.date(key: last), first: true), false)
        }
    }

    /// Le jour où il faut s'en occuper : sa date, ou s'il se répète la prochaine fois qui n'est pas cochée.
    func dueDay(_ item: Item) -> Date? {
        guard let start = item.start else { return nil }
        return item.repeatRule == .none ? Cal.startOfDay(start) : Planner.nextOpen(of: item, from: Cal.today)
    }

    /// Fini pour de bon : coché, ou une répétition dont il ne reste rien à venir.
    func finished(_ item: Item) -> Bool {
        item.repeatRule == .none || item.start == nil ? item.done : dueDay(item) == nil
    }

    // MARK: Sélection multiple (voir Occ.pick)

    func setHidden(_ picks: Set<String>, _ hidden: Bool) {
        let ids = Set(picks.compactMap { Occ.split($0)?.id })
        for index in items.indices where ids.contains(items[index].id) { items[index].hidden = hidden }
        touch()
    }

    func setDone(_ picks: Set<String>, _ done: Bool) {
        for case let (id, day)? in picks.map({ Occ.split($0) }) {
            guard let item = item(id) else { continue }
            setDone(Occ(item: item, day: day.map { Cal.date(key: $0) } ?? Cal.today, first: true), done)
        }
    }

    func isDone(_ pick: String) -> Bool {
        guard let (id, day) = Occ.split(pick), let item = item(id) else { return false }
        return day.map { item.doneDays.contains($0) } ?? item.done
    }

    /// Un élément qui se répète ne perd que les jours choisis ; les autres s'en vont.
    func delete(_ picks: Set<String>) {
        var whole = Set<UUID>()
        for case let (id, day)? in picks.map({ Occ.split($0) }) {
            if let day { skip(id, Cal.date(key: day)) } else { whole.insert(id) }
        }
        if !whole.isEmpty { delete(whole) }
    }

    /// Un élément qui se répète n'a pas lieu ce jour-là.
    func skip(_ id: UUID, _ day: Date) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].skipDays.append(Cal.key(Planner.begin(of: items[index], at: day)))
        items[index].modified = Date()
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
        let all = Planner.agenda(items, from: from, to: to, status: status, tags: tags)
        guard settings.wholeDays == "hide", status != .hidden else { return all }
        return all.compactMapValues { occs in
            let kept = occs.filter { !Planner.whole($0) }
            return kept.isEmpty ? nil : kept
        }
    }

    /// `inside` : la journée que l'on ouvre montre aussi les rendez-vous « toute la journée » masqués ailleurs.
    func day(_ day: Date, status: Status = .open, tags: Set<UUID> = [], inside: Bool = false) -> [Occ] {
        let agenda = inside ? Planner.agenda(items, from: day, to: day, status: status, tags: tags)
            : agenda(from: day, to: day, status: status, tags: tags)
        return agenda[Cal.key(day)] ?? []
    }

    /// Les éléments provisoires à venir, du plus proche au plus lointain.
    func awaiting(tags: Set<UUID> = []) -> [Item] {
        let today = Cal.today
        return items
            .filter { $0.tentative && !$0.hidden && !$0.inbox && !finished($0) }
            .filter { ($0.start ?? today) >= today || ($0.repeatRule != .none && Planner.next(of: $0, from: today) != nil) }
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
            .map { item in (item: item, done: finished(item), due: due(item)) }
            .filter { entry in
                switch status {
                case .open: return !entry.item.hidden && !entry.done
                case .all: return !entry.item.hidden
                case .hidden: return entry.item.hidden
                }
            }
            .sorted { a, b in
                if a.done != b.done { return !a.done }
                switch (a.due, b.due) {
                case let (x?, y?): return x < y
                case (nil, nil): return a.item.created < b.item.created
                case (nil, _): return false
                case (_, nil): return true
                }
            }
            .map(\.item)
    }

    /// L'instant où il faut s'en occuper : comme `dueDay`, avec l'heure.
    func due(_ item: Item) -> Date? {
        guard item.repeatRule != .none, let start = item.start else { return item.start }
        return dueDay(item).map { item.allDay ? $0 : Cal.at($0, Cal.minutes(start)) }
    }

    func memos(tags: Set<UUID> = [], hidden: Bool = false) -> [Item] {
        items
            .filter { $0.kind == .memo && !$0.inbox && $0.hidden == hidden }
            .filter { tags.isEmpty || !tags.isDisjoint(with: $0.tagIDs) }
            .sorted { $0.modified > $1.modified }
    }

    /// Les échéances et contrats, avec leur prochaine date, les plus proches d'abord.
    func deadlines() -> [(item: Item, next: Date)] {
        items
            .filter { $0.kind == .deadline && !$0.inbox && !$0.hidden && !finished($0) }
            .compactMap { item -> (item: Item, next: Date)? in dueDay(item).map { (item, $0) } }
            .sorted { $0.next < $1.next }
    }

    func birthdays() -> [(item: Item, next: Date)] {
        let today = Cal.today
        return items
            .filter { $0.birthday && $0.kind == .event && !$0.hidden && !$0.inbox }
            .compactMap { item -> (item: Item, next: Date)? in
                guard let next = Planner.next(of: item, from: today) else { return nil }
                return (item, next)
            }
            .sorted { $0.next < $1.next }
    }

    func search(_ query: String) -> [Item] {
        // Chaque mot, sans s'occuper des majuscules ni des accents : « reunion lea » trouve « Réunion de Léa ».
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return [] }
        return items.filter { item in
            var texts = [item.title, item.note, item.place?.name ?? "", item.amount, item.link]
            texts += item.belongings.map(\.text) + self.tags(of: item).map(\.name)
            return words.allSatisfy { word in
                texts.contains { $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) != nil }
            }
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
        sweepImages()
        touch()
    }

    func clearAll() {
        delete(Set(items.map(\.id)))
        tags = []
        forgetPhone()
        sweepImages()
        touch()
    }
}

import Foundation
import Observation

// Tout est dans un seul fichier, sur l'appareil. Rien n'est envoyé.

@Observable
final class Store {
    private(set) var book = Book()
    @ObservationIgnored var persists = true
    @ObservationIgnored var changed: () -> Void = {}
    /// La dernière action, tant qu'on peut l'annuler.
    private(set) var undoable: Undo?

    struct Undo: Equatable {
        var dose: Dose
        var before: Mark?
        var units: Int
    }

    static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("helium.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    func load() {
        guard let data = try? Data(contentsOf: Store.file) else { return }
        if let b = try? Store.decoder.decode(Book.self, from: data) {
            book = b
        } else {
            // Un fichier illisible n'est jamais écrasé : il est mis de côté.
            let aside = Store.file.deletingPathExtension().appendingPathExtension("illisible-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: Store.file, to: aside)
        }
    }

    static func encode(_ book: Book) -> Data? { try? encoder.encode(book) }
    static func decode(_ data: Data) -> Book? { try? decoder.decode(Book.self, from: data) }

    private func save() {
        if persists, let data = Store.encode(book) {
            #if os(iOS)
            // Lisible dès le premier déverrouillage : le bouton « Prise » d'un rappel marche écran verrouillé.
            try? data.write(to: Store.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try? data.write(to: Store.file, options: .atomic)
            #endif
        }
        changed()
    }

    // MARK: Lecture

    var settings: Settings { book.settings }
    var treatments: [Treatment] { book.treatments.filter { !$0.removed } }
    func doses(_ day: Int) -> [Dose] { Planner.doses(book, day) }
    func dose(_ id: String) -> Dose? {
        guard let day = id.split(separator: "|").first.flatMap({ Int($0) }) else { return nil }
        return doses(day).first { $0.id == id }
    }

    // MARK: Prises

    func take(_ dose: Dose, at date: Date? = nil) {
        guard dose.status != .taken else { return }
        // Un jour passé : on note l'heure prévue, pas l'heure où l'on coche.
        let when = date ?? (dose.day == Day.today ? Clock.now : Day.date(dose.day, dose.minutes))
        undoable = Undo(dose: dose, before: dose.mark, units: dose.time.count)
        var m = dose.mark ?? Mark()
        m.takenAt = when
        m.skipped = false
        book.marks[dose.id] = m
        book.settings.tookOnce = true
        use(dose.treatment.id, dose.time.count)
        save()
    }

    func untake(_ dose: Dose) {
        guard dose.status == .taken else { return }
        var m = dose.mark ?? Mark()
        m.takenAt = nil
        book.marks[dose.id] = m.isEmpty ? nil : m
        use(dose.treatment.id, -dose.time.count)
        if undoable?.dose.id == dose.id { undoable = nil }
        save()
    }

    func skip(_ dose: Dose) {
        guard dose.status == .pending else { return }
        undoable = Undo(dose: dose, before: dose.mark, units: 0)
        var m = dose.mark ?? Mark()
        m.skipped = true
        book.marks[dose.id] = m
        save()
    }

    func unskip(_ dose: Dose) {
        guard dose.status == .skipped else { return }
        var m = dose.mark ?? Mark()
        m.skipped = false
        book.marks[dose.id] = m.isEmpty ? nil : m
        if undoable?.dose.id == dose.id { undoable = nil }
        save()
    }

    func move(_ dose: Dose, to minutes: Int) {
        guard dose.status == .pending else { return }
        var m = dose.mark ?? Mark()
        m.movedTo = minutes == dose.planned ? nil : minutes
        book.marks[dose.id] = m.isEmpty ? nil : m
        save()
    }

    /// Annule la dernière prise (ou le dernier « pas aujourd'hui »). Rend la prise remise dans le sachet.
    @discardableResult
    func undo() -> Dose? {
        guard let u = undoable else { return nil }
        book.marks[u.dose.id] = u.before
        use(u.dose.treatment.id, -u.units)
        undoable = nil
        save()
        return u.dose
    }

    func forgetUndo() { undoable = nil }

    private func use(_ id: UUID, _ units: Int) {
        guard units != 0, let i = book.treatments.firstIndex(where: { $0.id == id }), let stock = book.treatments[i].stock else { return }
        book.treatments[i].stock = max(0, stock - units)
    }

    // MARK: Traitements

    /// Enregistre un traitement. Les heures ajoutées ou retirées ne valent que pour les jours à venir.
    func save(_ edited: Treatment) {
        var t = edited
        t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
        t.note = t.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = Day.today
        if let i = book.treatments.firstIndex(where: { $0.id == t.id }) {
            let old = book.treatments[i]
            let kept = Set(t.times.map(\.id))
            for k in t.times.indices where !old.times.contains(where: { $0.id == t.times[k].id }) { t.times[k].from = today }
            for time in old.times where !kept.contains(time.id) {
                var gone = time
                if gone.until == nil { gone.until = Day.add(today, -1) }
                if (gone.from ?? t.start) <= (gone.until ?? today) { t.times.append(gone) }
            }
            if (t.stock ?? 0) > t.stockAlert { t.stockWarned = false }
            book.treatments[i] = t
        } else {
            if t.start == 0 { t.start = today }
            book.treatments.append(t)
        }
        save()
    }

    func remove(_ id: UUID) {
        guard let i = book.treatments.firstIndex(where: { $0.id == id }) else { return }
        let yesterday = Day.add(Day.today, -1)
        if book.treatments[i].start > yesterday {
            book.treatments.remove(at: i)
            book.marks = book.marks.filter { !$0.key.contains(id.uuidString) }
        } else {
            book.treatments[i].removed = true
            book.treatments[i].end = min(book.treatments[i].end ?? yesterday, yesterday)
        }
        if undoable?.dose.treatment.id == id { undoable = nil }
        save()
    }

    func warned(_ id: UUID) {
        guard let i = book.treatments.firstIndex(where: { $0.id == id }) else { return }
        book.treatments[i].stockWarned = true
        save()
    }

    func update(_ change: (inout Settings) -> Void) {
        change(&book.settings)
        save()
    }

    func replace(_ new: Book) {
        undoable = nil
        book = new
        save()
    }
}

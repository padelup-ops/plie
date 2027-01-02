import SwiftUI

// La famille en mémoire : l'écran la lit ici, et chaque changement est enregistré sur l'appareil.
// Rien ne part ailleurs, sauf si le parent relie un deuxième appareil (DuoEngine.swift).

/// L'heure de l'appli. Les captures d'écran peuvent la décaler (par exemple au douzième jour du Ramadan).
enum Clock {
    static var shift: TimeInterval = 0
    static var now: Date { Date().addingTimeInterval(shift) }
}

@Observable
final class FamilyStore {
    private(set) var state = FamilyState()
    /// Faux pour les captures d'écran : rien n'est enregistré.
    @ObservationIgnored var persists = true
    /// Le contenu : les sourates, lues une fois au lancement.
    let library: Library

    init() {
        if let url = Bundle.main.url(forResource: "quran", withExtension: "json", subdirectory: "Content"),
           let data = try? Data(contentsOf: url), let found = Library.decode(data) {
            library = found
        } else {
            library = Library(frenchEdition: "", surahs: [])
        }
    }

    func load() {
        if let s = Vault.load() { state = s }
        if state.device.isEmpty { state.device = UUID().uuidString }
        if state.lang == nil { state.lang = Lang.from(Locale.preferredLanguages.first) }
        Lang.app = state.lang ?? .en
        state.expireSharedPlus(Clock.now)
        save()
    }

    func update(_ change: (inout FamilyState) -> Void) {
        var s = state
        change(&s)
        guard s != state else { return }
        state = s
        Lang.app = s.lang ?? Lang.app
        save()
    }

    func replace(_ new: FamilyState) {
        state = new
        Lang.app = new.lang ?? Lang.app
        save()
    }

    private func save() {
        guard persists else { return }
        Vault.save(state)
    }

    /// Tout effacer : l'appli repart de l'accueil. Les enregistrements sont effacés aussi.
    func startOver() {
        // L'abonnement appartient au compte Apple, pas à la famille : il survit à l'effacement.
        let plus = state.plus, lang = state.lang
        state = FamilyState()
        state.device = UUID().uuidString
        state.plus = plus
        state.lang = lang
        guard persists else { return }
        Vault.erase()
        Tapes.eraseAll()
        Recitations.erase()
        save()
    }

    // MARK: Des raccourcis pour l'écran

    var child: Child? { state.child }

    func surah(_ id: Int) -> Surah? { library.surah(id) }

    /// Le nom d'une sourate, en lettres latines : « Al-Ikhlas ».
    func name(_ surah: Int) -> String { library.surah(surah)?.name ?? "\(surah)" }

    /// « Al-Fatiha · 1–4 ».
    func label(_ p: Portion) -> String {
        let whole = Journey.whole(p.surah)
        return p == whole ? name(p.surah) : "\(name(p.surah)) · \(p.from)–\(p.to)"
    }

    /// Les sept derniers jours de l'enfant, du plus ancien à aujourd'hui.
    func week(_ child: String) -> [Bool] {
        let t = state.track(child), today = Day.key(Clock.now)
        return (0..<7).reversed().map { t.days[Day.shift(today, by: -$0)] != nil }
    }
}

/// Où la famille est gardée : un fichier de l'appli, avec une copie de secours. Rien ne quitte l'appareil.
enum Vault {
    private static let spare = "ayahduo.family"

    private static var url: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("family.json")
    }

    static func load() -> FamilyState? {
        if let url, let data = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(FamilyState.self, from: data) { return s }
        if let data = UserDefaults.standard.data(forKey: spare) { return try? JSONDecoder().decode(FamilyState.self, from: data) }
        return nil
    }

    static func save(_ state: FamilyState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: spare)
        if let url { try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }

    static func erase() {
        UserDefaults.standard.removeObject(forKey: spare)
        if let url { try? FileManager.default.removeItem(at: url) }
    }
}

/// Les enregistrements de l'enfant : ceux qui attendent un parent, et le dernier gardé pour chaque morceau étoilé.
enum Tapes {
    private static func folder(_ name: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// L'enregistrement qui attend.
    static func url(_ clip: Clip) -> URL { folder("Recordings").appendingPathComponent(clip.file) }
    static func has(_ clip: Clip) -> Bool { FileManager.default.fileExists(atPath: url(clip).path) }

    /// Le dernier enregistrement étoilé d'un morceau, gardé en souvenir.
    static func kept(_ portion: Portion, child: String) -> URL {
        folder("Kept").appendingPathComponent("\(child)_\(portion.surah)_\(portion.from)_\(portion.to).m4a")
    }

    static func hasKept(_ portion: Portion, child: String) -> Bool { FileManager.default.fileExists(atPath: kept(portion, child: child).path) }

    /// L'étoile est donnée : l'enregistrement devient le souvenir de ce morceau.
    static func keep(_ clip: Clip) {
        let from = url(clip), to = kept(clip.portion, child: clip.child)
        guard FileManager.default.fileExists(atPath: from.path) else { return }
        try? FileManager.default.removeItem(at: to)
        try? FileManager.default.moveItem(at: from, to: to)
    }

    static func drop(_ clip: Clip) { try? FileManager.default.removeItem(at: url(clip)) }

    static func dropKept(child: String) {
        let dir = folder("Kept")
        for file in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where file.hasPrefix(child + "_") {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(file))
        }
    }

    static func eraseAll() {
        for name in ["Recordings", "Kept"] { try? FileManager.default.removeItem(at: folder(name)) }
    }

    /// Les fichiers qui ne correspondent plus à rien (un enregistrement remplacé, un enfant retiré) sont effacés.
    static func sweep(keeping clips: [Clip]) {
        let dir = folder("Recordings"), wanted = Set(clips.map(\.file))
        for file in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !wanted.contains(file) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(file))
        }
    }
}

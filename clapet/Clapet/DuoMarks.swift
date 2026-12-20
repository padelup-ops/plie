import Foundation
import Security

// MARK: - Le carnet du Duo
//
// Une idée de la boîte à idées (« Mark a point in time », décembre 2026) : une bosse est apparue dans le pli de
// l'écran, et rien ne permettait de noter quand. Le carnet garde des repères datés (bosse dans le pli, fissure,
// nouveau film, réparation, chute…) avec le nombre de plis comptés à ce moment-là : on sait ensuite combien de plis
// et de jours séparent deux événements.
//
// Ici, les données seules (vérifiées par l'essai autonome lancé avant chaque build) ; l'écran est dans
// DuoMarksView.swift.

struct DuoMark: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case crease, crack, protector, repair, drop, other

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .crease: return "rectangle.split.2x1"
            case .crack: return "bolt.fill"
            case .protector: return "shield.fill"
            case .repair: return "wrench.and.screwdriver.fill"
            case .drop: return "arrow.down.to.line"
            case .other: return "pencil"
            }
        }
    }

    var id = UUID()
    var date: Date
    var kind: Kind
    var note = ""
    /// Le total des plis comptés par Foldly ce jour-là (à la fin du jour, pour un jour passé).
    var folds: Int
}

enum DuoLog {
    static let storeKey = "duoMarks"
    static let noteLimit = 140
    /// Bien plus qu'il n'en faut ; les plus récents restent.
    static let keep = 200

    /// Le plus récent en premier.
    static func sorted(_ list: [DuoMark]) -> [DuoMark] {
        list.sorted { $0.date > $1.date }
    }

    /// Le total des plis à la fin de ce jour-là : le total d'aujourd'hui, moins les plis des jours d'après.
    /// Aujourd'hui (ou une date à venir) : le total en cours.
    static func folds(at date: Date, stats: ClapetStats, now: Date = Date()) -> Int {
        let key = ClapetStats.key(date)
        guard key < ClapetStats.key(now) else { return stats.totalCloses }
        let after = stats.days.reduce(0) { $0 + ($1.key > key ? $1.value.closes : 0) }
        return max(0, stats.totalCloses - after)
    }

    /// La note sur une seule ligne, sans blancs autour, et pas plus longue que la limite.
    static func clean(_ note: String) -> String {
        let one = note.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
        return String(one.trimmingCharacters(in: .whitespaces).prefix(noteLimit))
    }

    /// Un repère prêt à être gardé : jamais dans le futur. Un repère qu'on corrige garde son nombre de plis tant
    /// que son jour ne change pas (il a été noté ce jour-là, à ce compte-là).
    static func make(_ existing: DuoMark? = nil, kind: DuoMark.Kind, date: Date, note: String, stats: ClapetStats, now: Date = Date()) -> DuoMark {
        let when = min(date, now)
        var folds = Self.folds(at: when, stats: stats, now: now)
        if let e = existing, ClapetStats.key(e.date) == ClapetStats.key(when) { folds = e.folds }
        var m = existing ?? DuoMark(date: when, kind: kind, folds: folds)
        m.date = when
        m.kind = kind
        m.note = clean(note)
        m.folds = folds
        return m
    }

    /// Ajoute ce repère, ou remplace celui qui porte le même identifiant.
    static func put(_ mark: DuoMark, in list: [DuoMark]) -> [DuoMark] {
        var all = list.filter { $0.id != mark.id }
        all.append(mark)
        return Array(sorted(all).prefix(keep))
    }

    // MARK: Sauvegarde

    /// Les préférences de l'app, et une copie dans le trousseau : un repère (« la fissure date du 12 ») ne doit
    /// pas disparaître avec une réinstallation, pas plus que le compteur.
    static func load(_ d: UserDefaults = .standard) -> [DuoMark] {
        var data = d.data(forKey: storeKey)
        if data == nil, d === UserDefaults.standard { data = DuoLogVault.read() }
        guard let data else { return [] }
        return sorted((try? JSONDecoder().decode([DuoMark].self, from: data)) ?? [])
    }

    static func save(_ list: [DuoMark], _ d: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(Array(sorted(list).prefix(keep))) else { return }
        d.set(data, forKey: storeKey)
        if d === UserDefaults.standard { DuoLogVault.write(data) }
    }
}

/// La copie du carnet dans le trousseau de l'app.
private enum DuoLogVault {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.padelup.clapet",
         kSecAttrAccount as String: "marks"]
    }

    static func read() -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func write(_ data: Data) {
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        _ = SecItemAdd(add as CFDictionary, nil)
    }
}

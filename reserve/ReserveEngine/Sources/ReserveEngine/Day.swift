import Foundation

/// Un jour du calendrier, sans heure ni fuseau : un encaissement du 31 décembre reste au 31 décembre, partout.
public struct Day: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil si ce jour n'existe pas (30 février, mois 13…).
    public init?(_ year: Int, _ month: Int, _ day: Int) {
        guard (1...12).contains(month), day >= 1, day <= Day.length(ofMonth: month, year: year) else { return nil }
        self.init(unchecked: year, month, day)
    }

    private init(unchecked year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Lit « 2026-07-01 ».
    public init?(iso text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        self.init(y, m, d)
    }

    /// Un entier qui se trie comme la date, pour l'enregistrement : 20260701.
    public var key: Int { year * 10_000 + month * 100 + day }

    public init?(key: Int) { self.init(key / 10_000, key / 100 % 100, key % 100) }

    public var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Le jour d'une date sur l'appareil. Toujours en calendrier grégorien, même si l'iPhone est réglé sur un autre.
    public init(_ date: Date, timeZone: TimeZone = .current) {
        let parts = Day.gregorian(timeZone).dateComponents([.year, .month, .day], from: date)
        self.init(unchecked: parts.year!, parts.month!, parts.day!)
    }

    /// Midi ce jour-là : loin de minuit, donc à l'abri des changements d'heure.
    public func date(timeZone: TimeZone = .current) -> Date {
        Day.gregorian(timeZone).date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    // MARK: Mois et trimestres

    /// Le trimestre civil, de 1 à 4.
    public var quarter: Int { (month - 1) / 3 + 1 }

    public static func firstDay(ofMonth month: Int, year: Int) -> Day {
        let index = year * 12 + month - 1   // accepte un mois hors de 1...12 : 13 est janvier de l'année suivante
        return Day(unchecked: index / 12, index % 12 + 1, 1)
    }

    public static func lastDay(ofMonth month: Int, year: Int) -> Day {
        let first = firstDay(ofMonth: month, year: year)
        return Day(unchecked: first.year, first.month, length(ofMonth: first.month, year: first.year))
    }

    static func length(ofMonth month: Int, year: Int) -> Int {
        switch month {
        case 2: return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Le jour situé `days` jours plus tard, ou plus tôt si le nombre est négatif.
    public func adding(days: Int) -> Day {
        let utc = TimeZone(identifier: "UTC")!
        return Day(date(timeZone: utc).addingTimeInterval(Double(days) * 86_400), timeZone: utc)
    }

    /// Le nombre de jours d'ici à un autre jour : 0 pour le même, négatif s'il est passé.
    public func days(until other: Day) -> Int { other.ordinal - ordinal }

    /// Le rang du jour dans le calendrier grégorien, compté à partir de mars pour que le 29 février soit le dernier jour de l'année.
    private var ordinal: Int {
        let y = month > 2 ? year : year - 1
        let m = month > 2 ? month - 3 : month + 9
        return 365 * y + y / 4 - y / 100 + y / 400 + (153 * m + 2) / 5 + day - 1
    }

    public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(iso: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "« \(text) » n'est pas une date AAAA-MM-JJ")
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }
}

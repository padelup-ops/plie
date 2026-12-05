import Foundation
import Observation

/// Les statistiques du mode concentration : les séances terminées, jour par jour.
///
/// Tout tient dans un petit fichier JSON d'`Application Support` (`focus-stats.json`), une entrée par jour. Rien ne
/// quitte l'appareil. Vit sur le fil principal.
@Observable
final class FocusStats {
    /// Ce qui est gardé pour un jour.
    struct Entry: Codable, Equatable {
        /// Le jour, « yyyy-MM-dd », à l'heure locale.
        var date: String
        /// Les minutes de concentration du jour.
        var minutes: Int
        /// Les séances allées au bout.
        var sessions: Int
    }

    /// Un jour, pour les graphiques (les jours sans séance y sont aussi, à zéro).
    struct Day: Identifiable, Equatable {
        /// Le début du jour.
        let date: Date
        /// « yyyy-MM-dd ».
        let key: String
        let minutes: Int
        let sessions: Int

        var id: String { key }
        /// Le jour de la semaine en abrégé : « lun. », « Mon ».
        var label: String { FocusStats.weekdayFormatter.string(from: date) }
    }

    /// Une semaine, pour les graphiques.
    struct Week: Identifiable, Equatable {
        /// Le premier jour de la semaine (lundi ou dimanche, selon les réglages de l'appareil).
        let start: Date
        let minutes: Int
        let sessions: Int

        var id: Date { start }
        /// Le premier jour de la semaine en chiffres : « 30/11 », « 11/30 ».
        var label: String { FocusStats.shortDateFormatter.string(from: start) }
    }

    /// Les jours où il s'est passé quelque chose, rangés par leur date « yyyy-MM-dd ».
    private var entries: [String: Entry] = [:]
    @ObservationIgnored private let url: URL?
    /// Des données d'exemple sont affichées (captures) : on n'écrit plus rien dans le fichier.
    @ObservationIgnored private var sample = false

    init() {
        let folder: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        url = folder?.appendingPathComponent("focus-stats.json")
        load()
    }

    // MARK: Compter

    /// Ajoute du temps de concentration au jour de `date`. `completed` : la séance est allée au bout (elle compte alors
    /// pour une séance) ; sinon, seules ses minutes sont ajoutées.
    func record(minutes: Int, at date: Date, completed: Bool = true) {
        guard minutes > 0 else { return }
        let key: String = FocusStats.key(date)
        var entry: Entry = entries[key] ?? Entry(date: key, minutes: 0, sessions: 0)
        entry.minutes += minutes
        if completed { entry.sessions += 1 }
        entries[key] = entry
        save()
    }

    // MARK: Lire

    var todayMinutes: Int { entries[FocusStats.key(Date())]?.minutes ?? 0 }
    var todaySessions: Int { entries[FocusStats.key(Date())]?.sessions ?? 0 }

    /// Les `count` derniers jours, du plus ancien à aujourd'hui, zéros compris.
    func days(_ count: Int) -> [Day] {
        var out: [Day] = []
        guard count > 0 else { return out }
        out.reserveCapacity(count)
        let calendar: Calendar = FocusStats.calendar
        let today: Date = calendar.startOfDay(for: Date())
        for back in stride(from: count - 1, through: 0, by: -1) {
            guard let date = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let key: String = FocusStats.key(date)
            let entry: Entry? = entries[key]
            out.append(Day(date: date, key: key, minutes: entry?.minutes ?? 0, sessions: entry?.sessions ?? 0))
        }
        return out
    }

    /// Les `count` dernières semaines, de la plus ancienne à celle en cours, zéros compris.
    func weeks(_ count: Int) -> [Week] {
        var out: [Week] = []
        guard count > 0 else { return out }
        out.reserveCapacity(count)
        let calendar: Calendar = FocusStats.calendar
        let today: Date = calendar.startOfDay(for: Date())
        let thisWeek: Date = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        for back in stride(from: count - 1, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .day, value: -7 * back, to: thisWeek) else { continue }
            var minutes: Int = 0
            var sessions: Int = 0
            for offset in 0..<7 {
                guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
                if let entry = entries[FocusStats.key(date)] {
                    minutes += entry.minutes
                    sessions += entry.sessions
                }
            }
            out.append(Week(start: start, minutes: minutes, sessions: sessions))
        }
        return out
    }

    /// La série en cours : le nombre de jours d'affilée avec de la concentration, en partant d'aujourd'hui (ou d'hier,
    /// tant que la journée d'aujourd'hui n'a pas commencé : la série n'est pas perdue avant ce soir).
    var streak: Int {
        let calendar: Calendar = FocusStats.calendar
        var day: Date = calendar.startOfDay(for: Date())
        if !isActive(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), isActive(yesterday) else { return 0 }
            day = yesterday
        }
        var count: Int = 0
        while isActive(day) {
            count += 1
            guard let before = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = before
        }
        return count
    }

    /// La plus longue série jamais faite.
    var bestStreak: Int {
        let calendar: Calendar = FocusStats.calendar
        let active: [Entry] = entries.values.filter { $0.minutes > 0 }
        let dates: [Date] = active.compactMap { FocusStats.date($0.date) }.sorted()
        var best: Int = 0
        var run: Int = 0
        var previous: Date?
        for day in dates {
            var follows = false
            if let last = previous, let next = calendar.date(byAdding: .day, value: 1, to: last) {
                follows = calendar.isDate(next, inSameDayAs: day)
            }
            run = follows ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// Y a-t-il eu de la concentration ce jour-là ? (Une séance écourtée mais comptée suffit.)
    private func isActive(_ day: Date) -> Bool {
        (entries[FocusStats.key(day)]?.minutes ?? 0) > 0
    }

    // MARK: Le fichier

    private func load() {
        guard let url, let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode([Entry].self, from: data) else { return }
        var byDay: [String: Entry] = [:]
        for entry in saved { byDay[entry.date] = entry }
        entries = byDay
    }

    private func save() {
        guard !sample, let url else { return }
        let list: [Entry] = entries.values.sorted { $0.date < $1.date }
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Les dates

    /// Le calendrier des statistiques : grégorien (les clés « yyyy-MM-dd » ne dépendent pas des réglages), mais avec
    /// le fuseau et le premier jour de la semaine de l'appareil.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.autoupdatingCurrent
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }()

    private static let keyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = FocusStats.calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = FocusStats.calendar
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.timeZone = TimeZone.autoupdatingCurrent
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = FocusStats.calendar
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.timeZone = TimeZone.autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("dM")
        return formatter
    }()

    /// La clé « yyyy-MM-dd » du jour de cette date.
    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }

    /// Le début du jour d'une clé « yyyy-MM-dd ».
    static func date(_ key: String) -> Date? { keyFormatter.date(from: key) }

    // MARK: Les captures

    #if DEBUG
    /// Remplit trois semaines plausibles, toujours les mêmes, sans toucher au fichier : pour les captures d'écran.
    func fillSample() {
        sample = true
        let calendar: Calendar = FocusStats.calendar
        let today: Date = calendar.startOfDay(for: Date())
        var seed: UInt64 = 42
        func random(_ below: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(max(1, below)))
        }
        var filled: [String: Entry] = [:]
        for back in 0..<21 {
            guard let date = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let weekday: Int = calendar.component(.weekday, from: date)
            let weekend: Bool = weekday == 1 || weekday == 7
            // En semaine, de trois à sept séances ; le week-end, une ou deux.
            var sessions: Int = weekend ? 1 + random(2) : 3 + random(5)
            let extra: Int = random(3) * 5
            // Aujourd'hui, la journée est en cours ; et un jour sans rien, pour que la série ait une histoire.
            if back == 0 { sessions = 3 }
            if back == 9 { sessions = 0 }
            guard sessions > 0 else { continue }
            let key: String = FocusStats.key(date)
            filled[key] = Entry(date: key, minutes: sessions * 25 + extra, sessions: sessions)
        }
        entries = filled
    }
    #endif
}

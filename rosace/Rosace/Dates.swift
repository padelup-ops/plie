import Foundation

// Le temps dans Rosace : l'heure courante (figée pour les captures), le calendrier, la mise en forme des dates
// et les jours fériés. Rien d'autre que Foundation : ce fichier se teste aussi sur Linux.

enum Clock {
    /// Une date figée (captures d'écran, essais). Nil : l'heure réelle.
    static var fixed: Date?
    static var now: Date { fixed ?? Date() }
}

enum Lang: String, CaseIterable {
    case fr, en, ja, de

    /// Là où la semaine commence le lundi et où l'on écrit le jour avant le mois.
    var european: Bool { self == .fr || self == .de }

    /// La langue de l'appli. Réglée au lancement, puis par les réglages.
    static var current: Lang = fromSystem()

    static func fromSystem() -> Lang {
        for code in Locale.preferredLanguages {
            let two = String(code.prefix(2)).lowercased()
            if let lang = Lang(rawValue: two) { return lang }
        }
        return .en
    }

    static func apply(_ setting: String) {
        current = Lang(rawValue: setting) ?? fromSystem()
        Cal.reset()
        Fmt.reset()
    }

    var locale: Locale {
        switch self {
        case .fr: return Locale(identifier: "fr_FR")
        case .en: return Locale(identifier: "en_US")
        case .ja: return Locale(identifier: "ja_JP")
        case .de: return Locale(identifier: "de_DE")
        }
    }
}

enum Cal {
    /// 0 : selon la langue ; 1 : dimanche ; 2 : lundi.
    static var firstWeekdaySetting = 0

    /// Un fuseau imposé (essais). Nil : celui de l'appareil.
    static var zone: TimeZone?

    private(set) static var calendar: Calendar = make()

    private static func make() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Lang.current.locale
        c.timeZone = zone ?? TimeZone.current
        switch firstWeekdaySetting {
        case 1: c.firstWeekday = 1
        case 2: c.firstWeekday = 2
        default: c.firstWeekday = Lang.current.european ? 2 : 1
        }
        return c
    }

    static func reset() { calendar = make() }

    static func startOfDay(_ d: Date) -> Date { calendar.startOfDay(for: d) }

    static func addDays(_ d: Date, _ n: Int) -> Date {
        calendar.date(byAdding: .day, value: n, to: d) ?? d.addingTimeInterval(Double(n) * 86400)
    }

    static func addMonths(_ d: Date, _ n: Int) -> Date {
        calendar.date(byAdding: .month, value: n, to: d) ?? d
    }

    static func addMinutes(_ d: Date, _ n: Int) -> Date {
        calendar.date(byAdding: .minute, value: n, to: d) ?? d.addingTimeInterval(Double(n) * 60)
    }

    /// Un jour, à telle heure de l'horloge, en minutes depuis minuit (1440 : minuit, le lendemain). Ajouter des minutes
    /// à minuit se tromperait d'une heure les jours où l'on change d'heure.
    static func at(_ day: Date, _ minutes: Int) -> Date {
        let p = parts(addDays(startOfDay(day), minutes / 1440))
        return date(p.y, p.m, p.d, minutes % 1440 / 60, minutes % 60)
    }

    /// Le jour sous forme d'entier aaaammjj.
    static func key(_ d: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = min
        return calendar.date(from: c) ?? Date(timeIntervalSince1970: 0)
    }

    static func date(key: Int) -> Date { date(key / 10000, (key / 100) % 100, key % 100) }

    static func parts(_ d: Date) -> (y: Int, m: Int, d: Int) {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 0, c.month ?? 1, c.day ?? 1)
    }

    static func minutes(_ d: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// 1 : dimanche … 7 : samedi.
    static func weekday(_ d: Date) -> Int { calendar.component(.weekday, from: d) }

    static func startOfMonth(_ d: Date) -> Date {
        let p = parts(d)
        return date(p.y, p.m, 1)
    }

    static func startOfWeek(_ d: Date) -> Date {
        let day = startOfDay(d)
        let shift = (weekday(day) - calendar.firstWeekday + 7) % 7
        return addDays(day, -shift)
    }

    static func sameDay(_ a: Date, _ b: Date) -> Bool { key(a) == key(b) }

    static func sameMonth(_ a: Date, _ b: Date) -> Bool { key(a) / 100 == key(b) / 100 }

    static func daysBetween(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(a), to: startOfDay(b)).day ?? 0
    }

    /// Les 42 jours (6 semaines) de la grille d'un mois.
    static func monthGrid(_ month: Date) -> [Date] {
        let first = startOfWeek(startOfMonth(month))
        return (0..<42).map { addDays(first, $0) }
    }

    /// Les sept jours de la semaine, dans l'ordre d'affichage (1 : dimanche … 7 : samedi).
    static var weekdayOrder: [Int] { (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 } }

    static var today: Date { startOfDay(Clock.now) }

    /// L'heure ronde qui vient, pour un nouveau rendez-vous. Après 23 h : demain, 9 h.
    static func nextHour(_ now: Date = Clock.now) -> Date {
        let hour = minutes(now) / 60 + 1
        return hour < 24 ? at(now, hour * 60) : at(addDays(startOfDay(now), 1), 9 * 60)
    }
}

enum Fmt {
    private static var cache: [String: DateFormatter] = [:]

    static func reset() { cache = [:] }

    private static func formatter(_ template: String) -> DateFormatter {
        if let f = cache[template] { return f }
        let f = DateFormatter()
        f.calendar = Cal.calendar
        f.locale = Lang.current.locale
        f.timeZone = Cal.calendar.timeZone
        f.setLocalizedDateFormatFromTemplate(template)
        cache[template] = f
        return f
    }

    /// « décembre 2026 », « 2026年12月 ».
    static func month(_ d: Date) -> String {
        formatter("yMMMM").string(from: d)
    }

    /// « déc. 2026 », « 2026年12月 » : là où la place manque.
    static func monthShort(_ d: Date) -> String { formatter("yMMM").string(from: d) }

    /// « lun. 28 décembre 2026 », « 2026年12月28日 月 ».
    static func day(_ d: Date) -> String {
        if Lang.current == .ja {
            return formatter("yMMMMd").string(from: d) + " " + weekdayShort(Cal.weekday(d))
        }
        return formatter("yMMMMdEEE").string(from: d)
    }

    /// Le nom court d'un mois (1 : janvier) : « janv. », « Jan », « 1月 ».
    static func monthName(_ month: Int) -> String {
        if Lang.current == .ja { return String(month) + "月" }
        let symbols: [String] = formatter("MMM").shortStandaloneMonthSymbols
        return month >= 1 && month <= symbols.count ? symbols[month - 1] : String(month)
    }

    /// « lun. 28 déc. 2026 », « 2026年12月28日(月) ».
    static func dayShort(_ d: Date) -> String { formatter("yMMMdEEE").string(from: d) }

    /// « 28 décembre 2026 », « 2026年12月28日 ».
    static func date(_ d: Date) -> String { formatter("yMMMMd").string(from: d) }

    /// « 28 déc. », « 12月28日 ».
    static func shortDate(_ d: Date) -> String { formatter("MMMd").string(from: d) }

    /// L'heure sur 24 heures : « 09:30 ».
    static func time(_ minutes: Int) -> String {
        let m = max(0, min(24 * 60, minutes))
        let h = m / 60, mm = m % 60
        return (h < 10 ? "0" : "") + String(h) + ":" + (mm < 10 ? "0" : "") + String(mm)
    }

    /// L'heure sans zéro devant : « 8:40 ».
    static func looseTime(_ minutes: Int) -> String {
        let m = max(0, min(24 * 60, minutes))
        let mm = m % 60
        return String(m / 60) + ":" + (mm < 10 ? "0" : "") + String(mm)
    }

    static func time(_ d: Date) -> String { time(Cal.minutes(d)) }

    /// Le nom court d'un jour de la semaine (1 : dimanche).
    static func weekdayShort(_ weekday: Int) -> String {
        let index = max(0, min(6, weekday - 1))
        switch Lang.current {
        case .ja: return ["日", "月", "火", "水", "木", "金", "土"][index]
        case .fr: return ["dim.", "lun.", "mar.", "mer.", "jeu.", "ven.", "sam."][index]
        case .en: return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][index]
        case .de: return ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"][index]
        }
    }

    /// L'initiale d'un jour, pour les colonnes étroites.
    static func weekdayLetter(_ weekday: Int) -> String {
        let index = max(0, min(6, weekday - 1))
        switch Lang.current {
        case .ja: return ["日", "月", "火", "水", "木", "金", "土"][index]
        case .fr: return ["D", "L", "M", "M", "J", "V", "S"][index]
        case .en: return ["S", "M", "T", "W", "T", "F", "S"][index]
        case .de: return ["S", "M", "D", "M", "D", "F", "S"][index]
        }
    }
}

// MARK: - Jours fériés

enum Holidays {
    /// auto, none, FR, DE, JP ou US.
    static var setting = "auto"
    private static var cache: [String: [Int: String]] = [:]

    static var country: String {
        if setting != "auto" { return setting }
        switch Lang.current {
        case .fr: return "FR"
        case .ja: return "JP"
        case .en: return "US"
        case .de: return "DE"
        }
    }

    /// Le nom du jour férié, ou nil.
    static func name(_ d: Date) -> String? {
        let c = country
        if c == "none" { return nil }
        let p = Cal.parts(d)
        let cacheKey = c + String(p.y) + Lang.current.rawValue
        if cache[cacheKey] == nil { cache[cacheKey] = build(c, p.y) }
        return cache[cacheKey]?[p.m * 100 + p.d]
    }

    private static func pick(_ fr: String, _ en: String, _ ja: String, _ de: String) -> String {
        switch Lang.current {
        case .fr: return fr
        case .en: return en
        case .ja: return ja
        case .de: return de
        }
    }

    /// Le n-ième jour de la semaine d'un mois (weekday 1 : dimanche). n = -1 : le dernier.
    static func nth(_ n: Int, _ weekday: Int, _ month: Int, _ year: Int) -> Int {
        if n > 0 {
            let first = Cal.weekday(Cal.date(year, month, 1))
            return 1 + (weekday - first + 7) % 7 + (n - 1) * 7
        }
        let next = month == 12 ? Cal.date(year + 1, 1, 1) : Cal.date(year, month + 1, 1)
        let last = Cal.addDays(next, -1)
        let lastDay = Cal.parts(last).d
        return lastDay - (Cal.weekday(last) - weekday + 7) % 7
    }

    /// Le dimanche de Pâques (mois, jour), calcul de Meeus.
    static func easter(_ year: Int) -> (m: Int, d: Int) {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = (h + l - 7 * m + 114) % 31 + 1
        return (month, day)
    }

    private static func build(_ country: String, _ y: Int) -> [Int: String] {
        var out: [Int: String] = [:]
        func add(_ m: Int, _ d: Int, _ name: String) { out[m * 100 + d] = name }
        func addDate(_ date: Date, _ name: String) { let p = Cal.parts(date); if p.y == y { add(p.m, p.d, name) } }
        switch country {
        case "FR":
            let e = easter(y)
            let easterDay = Cal.date(y, e.m, e.d)
            add(1, 1, pick("Jour de l’an", "New Year", "元日", "Neujahr"))
            addDate(Cal.addDays(easterDay, 1), pick("Lundi de Pâques", "Easter Monday", "復活祭の月曜", "Ostermontag"))
            add(5, 1, pick("Fête du Travail", "Labour Day", "メーデー", "Tag der Arbeit"))
            add(5, 8, pick("Victoire 1945", "Victory Day", "戦勝記念日", "Tag des Sieges"))
            addDate(Cal.addDays(easterDay, 39), pick("Ascension", "Ascension", "昇天祭", "Christi Himmelfahrt"))
            addDate(Cal.addDays(easterDay, 50), pick("Lundi de Pentecôte", "Whit Monday", "聖霊降臨祭", "Pfingstmontag"))
            add(7, 14, pick("Fête nationale", "Bastille Day", "革命記念日", "Nationalfeiertag"))
            add(8, 15, pick("Assomption", "Assumption", "聖母被昇天祭", "Mariä Himmelfahrt"))
            add(11, 1, pick("Toussaint", "All Saints", "諸聖人の日", "Allerheiligen"))
            add(11, 11, pick("Armistice", "Armistice Day", "休戦記念日", "Waffenstillstand 1918"))
            add(12, 25, pick("Noël", "Christmas", "クリスマス", "Weihnachten"))
        case "DE":
            // Ceux de toute l'Allemagne ; les fêtes propres à un Land n'y sont pas.
            let e = easter(y)
            let easterDay = Cal.date(y, e.m, e.d)
            add(1, 1, pick("Jour de l’an", "New Year’s Day", "元日", "Neujahr"))
            addDate(Cal.addDays(easterDay, -2), pick("Vendredi saint", "Good Friday", "聖金曜日", "Karfreitag"))
            addDate(Cal.addDays(easterDay, 1), pick("Lundi de Pâques", "Easter Monday", "復活祭の月曜", "Ostermontag"))
            add(5, 1, pick("Fête du Travail", "Labour Day", "メーデー", "Tag der Arbeit"))
            addDate(Cal.addDays(easterDay, 39), pick("Ascension", "Ascension", "昇天祭", "Christi Himmelfahrt"))
            addDate(Cal.addDays(easterDay, 50), pick("Lundi de Pentecôte", "Whit Monday", "聖霊降臨祭", "Pfingstmontag"))
            add(10, 3, pick("Unité allemande", "German Unity Day", "ドイツ統一の日", "Tag der Deutschen Einheit"))
            add(12, 25, pick("Noël", "Christmas Day", "クリスマス", "1. Weihnachtstag"))
            add(12, 26, pick("Lendemain de Noël", "Second Day of Christmas", "クリスマス翌日", "2. Weihnachtstag"))
        case "US":
            add(1, 1, pick("Jour de l’an", "New Year’s Day", "元日", "Neujahr"))
            add(1, nth(3, 2, 1, y), pick("Martin Luther King", "MLK Day", "キング牧師の日", "Martin-Luther-King-Tag"))
            add(2, nth(3, 2, 2, y), pick("Presidents’ Day", "Presidents’ Day", "大統領の日", "Presidents’ Day"))
            add(5, nth(-1, 2, 5, y), pick("Memorial Day", "Memorial Day", "戦没将兵追悼記念日", "Memorial Day"))
            add(6, 19, pick("Juneteenth", "Juneteenth", "ジューンティーンス", "Juneteenth"))
            add(7, 4, pick("Fête de l’Indépendance", "Independence Day", "独立記念日", "Unabhängigkeitstag"))
            add(9, nth(1, 2, 9, y), pick("Labor Day", "Labor Day", "労働者の日", "Labor Day"))
            add(10, nth(2, 2, 10, y), pick("Columbus Day", "Columbus Day", "コロンブス・デー", "Columbus Day"))
            add(11, 11, pick("Veterans Day", "Veterans Day", "復員軍人の日", "Veterans Day"))
            add(11, nth(4, 5, 11, y), pick("Thanksgiving", "Thanksgiving", "感謝祭", "Thanksgiving"))
            add(12, 25, pick("Noël", "Christmas", "クリスマス", "Weihnachten"))
        case "JP":
            let n = y - 1980
            let spring = Int(20.8431 + 0.242194 * Double(n)) - n / 4
            let autumn = Int(23.2488 + 0.242194 * Double(n)) - n / 4
            var fixed: [(Int, Int, String)] = [
                (1, 1, pick("Jour de l’an", "New Year’s Day", "元日", "Neujahr")),
                (1, nth(2, 2, 1, y), pick("Jour des adultes", "Coming of Age Day", "成人の日", "Tag der Volljährigkeit")),
                (2, 11, pick("Fondation de l’État", "Foundation Day", "建国記念の日", "Staatsgründungstag")),
                (2, 23, pick("Anniversaire de l’Empereur", "Emperor’s Birthday", "天皇誕生日", "Geburtstag des Kaisers")),
                (3, spring, pick("Équinoxe de printemps", "Vernal Equinox", "春分の日", "Frühlingsanfang")),
                (4, 29, pick("Jour de Shōwa", "Shōwa Day", "昭和の日", "Shōwa-Tag")),
                (5, 3, pick("Jour de la Constitution", "Constitution Day", "憲法記念日", "Tag der Verfassung")),
                (5, 4, pick("Jour de la nature", "Greenery Day", "みどりの日", "Tag des Grüns")),
                (5, 5, pick("Jour des enfants", "Children’s Day", "こどもの日", "Kindertag")),
                (7, nth(3, 2, 7, y), pick("Jour de la mer", "Marine Day", "海の日", "Tag des Meeres")),
                (8, 11, pick("Jour de la montagne", "Mountain Day", "山の日", "Tag des Berges")),
                (9, nth(3, 2, 9, y), pick("Jour des aînés", "Respect for the Aged Day", "敬老の日", "Tag der Senioren")),
                (9, autumn, pick("Équinoxe d’automne", "Autumnal Equinox", "秋分の日", "Herbstanfang")),
                (10, nth(2, 2, 10, y), pick("Jour du sport", "Sports Day", "スポーツの日", "Tag des Sports")),
                (11, 3, pick("Jour de la culture", "Culture Day", "文化の日", "Tag der Kultur")),
                (11, 23, pick("Fête du travail", "Labour Thanksgiving", "勤労感謝の日", "Dank für die Arbeit")),
            ]
            fixed.sort { $0.0 * 100 + $0.1 < $1.0 * 100 + $1.1 }
            for h in fixed { add(h.0, h.1, h.2) }
            // Un férié qui tombe un dimanche est reporté au premier jour suivant qui n'est pas férié.
            for h in fixed where Cal.weekday(Cal.date(y, h.0, h.1)) == 1 {
                var next = Cal.addDays(Cal.date(y, h.0, h.1), 1)
                while out[Cal.parts(next).m * 100 + Cal.parts(next).d] != nil { next = Cal.addDays(next, 1) }
                addDate(next, pick("Jour de report", "Substitute holiday", "振替休日", "Ersatzfeiertag"))
            }
            // Un jour pris entre deux fériés est chômé lui aussi.
            for h in fixed {
                let between = Cal.addDays(Cal.date(y, h.0, h.1), 1)
                let after = Cal.parts(Cal.addDays(between, 1))
                let p = Cal.parts(between)
                if p.y == y, out[p.m * 100 + p.d] == nil, fixed.contains(where: { $0.0 == after.m && $0.1 == after.d }),
                   Cal.weekday(between) != 1 {
                    add(p.m, p.d, pick("Jour chômé", "Citizens’ holiday", "国民の休日", "Ruhetag"))
                }
            }
        default:
            break
        }
        return out
    }
}

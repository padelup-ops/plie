import Foundation

// La saisie rapide : « demain 15h dentiste », « 12月28日 9:30-12:30 水族館 », « Friday 3pm call ».
// On retire de la phrase ce qui dit quand, le reste devient le titre.
// Rien d'autre que Foundation : ce fichier se teste aussi sur Linux.

struct Parsed: Equatable {
    var title = ""
    /// Le jour trouvé, à minuit.
    var day: Date?
    /// Heures de début et de fin, en minutes depuis minuit.
    var start: Int?
    var end: Int?
}

enum Parser {

    private static let monthsFR = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre",
                                   "octobre", "novembre", "décembre"]
    private static let monthsFRShort = ["janv", "févr", "mars", "avr", "mai", "juin", "juil", "août", "sept", "oct", "nov", "déc"]
    private static let monthsEN = ["january", "february", "march", "april", "may", "june", "july", "august", "september",
                                   "october", "november", "december"]
    private static let monthsENShort = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    // 1 : dimanche … 7 : samedi
    private static let weekdaysFR = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
    private static let weekdaysEN = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let weekdaysJA = ["日曜", "月曜", "火曜", "水曜", "木曜", "金曜", "土曜"]

    /// Première occurrence du motif : les groupes capturés (nil si absent) et l'étendue à retirer.
    private static func find(_ pattern: String, in text: String) -> (groups: [String?], range: Range<String.Index>)? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String?] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            groups.append(r.location == NSNotFound ? nil : ns.substring(with: r))
        }
        guard let range = Range(m.range, in: text) else { return nil }
        return (groups, range)
    }

    private static func clock(_ h: String?, _ m: String?, _ half: String? = nil) -> Int? {
        guard let h, var hour = Int(h) else { return nil }
        let minute = Int(m ?? "") ?? 0
        if let half = half?.lowercased() {
            if half.hasPrefix("p"), hour < 12 { hour += 12 }
            if half.hasPrefix("a"), hour == 12 { hour = 0 }
        }
        guard hour >= 0, hour <= 24, minute >= 0, minute < 60 else { return nil }
        return hour * 60 + minute
    }

    static func parse(_ input: String, now: Date = Clock.now) -> Parsed {
        var text = input.replacingOccurrences(of: "：", with: ":").replacingOccurrences(of: "　", with: " ")
        var out = Parsed()
        let today = Cal.startOfDay(now)
        let thisYear = Cal.parts(today).y

        func cut(_ range: Range<String.Index>) { text.replaceSubrange(range, with: " ") }

        /// Une date sans année : la prochaine fois qu'elle tombe.
        func coming(_ m: Int, _ d: Int, _ year: Int?) -> Date? {
            guard m >= 1, m <= 12, d >= 1, d <= 31 else { return nil }
            var y = year ?? thisYear
            if y < 100 { y += 2000 }
            var date = Cal.date(y, m, d)
            if Cal.parts(date).m != m { return nil }
            if year == nil, date < today { date = Cal.date(y + 1, m, d) }
            return date
        }

        // --- Les heures ---
        let sep = "\\s*(?:-|–|—|〜|~|à|a|to|から)\\s*"
        let hm = "(\\d{1,2})\\s*(?::(?=\\d)|h(?![a-zà-ÿ])|時)\\s*(\\d{2})?\\s*分?"
        if let m = find("(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?" + sep + "(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)", in: text),
           let e = clock(m.groups[4], m.groups[5], m.groups[6]),
           let s = clock(m.groups[1], m.groups[2], m.groups[3] ?? (m.groups[6] ?? "")) {
            // « 3-5pm », « 9am-1pm »
            out.start = s > e ? s - 12 * 60 : s
            out.end = e
            cut(m.range)
        } else if let m = find(hm + sep + hm, in: text), let s = clock(m.groups[1], m.groups[2]),
                  let e = clock(m.groups[3], m.groups[4]) {
            out.start = s
            out.end = e
            cut(m.range)
        } else if let m = find("(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)(?![a-z])", in: text),
                  let s = clock(m.groups[1], m.groups[2], m.groups[3]) {
            out.start = s
            cut(m.range)
        } else if let m = find("(?:午前|午後)?\\s*" + hm, in: text), var s = clock(m.groups[1], m.groups[2]) {
            if text[m.range].contains("午後"), s < 12 * 60 { s += 12 * 60 }
            out.start = s
            cut(m.range)
        }
        if let s = out.start, let e = out.end, e <= s { out.end = nil }

        // --- Les dates écrites ---
        if let m = find("(?:(\\d{4})年)?\\s*(\\d{1,2})月\\s*(\\d{1,2})日", in: text),
           let d = coming(Int(m.groups[2] ?? "") ?? 0, Int(m.groups[3] ?? "") ?? 0, Int(m.groups[1] ?? "")) {
            out.day = d
            cut(m.range)
        } else if let m = find("(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})", in: text),
                  let d = coming(Int(m.groups[2] ?? "") ?? 0, Int(m.groups[3] ?? "") ?? 0, Int(m.groups[1] ?? "")) {
            out.day = d
            cut(m.range)
        } else if let m = find("(?<![\\d:])(\\d{1,2})[/.](\\d{1,2})(?:[/.](\\d{2,4}))?(?![\\d:])", in: text) {
            let a = Int(m.groups[1] ?? "") ?? 0, b = Int(m.groups[2] ?? "") ?? 0
            let year = Int(m.groups[3] ?? "")
            // En français : jour/mois. Ailleurs : mois/jour.
            let d = Lang.current == .fr ? coming(b, a, year) : coming(a, b, year)
            if let d {
                out.day = d
                cut(m.range)
            }
        }
        if out.day == nil {
            let fr = (monthsFR + monthsFRShort).joined(separator: "|")
            let en = (monthsEN + monthsENShort).joined(separator: "|")
            func monthIndex(_ name: String?) -> Int {
                let n = (name ?? "").lowercased()
                if let i = monthsFR.firstIndex(of: n) ?? monthsFRShort.firstIndex(of: n) { return i + 1 }
                if let i = monthsEN.firstIndex(of: n) ?? monthsENShort.firstIndex(of: n) { return i + 1 }
                return 0
            }
            if let m = find("(?:le\\s+)?(\\d{1,2})(?:er)?\\s+(" + fr + ")\\.?(?:\\s+(\\d{4}))?", in: text),
               let d = coming(monthIndex(m.groups[2]), Int(m.groups[1] ?? "") ?? 0, Int(m.groups[3] ?? "")) {
                out.day = d
                cut(m.range)
            } else if let m = find("\\b(" + en + ")\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?", in: text),
                      let d = coming(monthIndex(m.groups[1]), Int(m.groups[2] ?? "") ?? 0, Int(m.groups[3] ?? "")) {
                out.day = d
                cut(m.range)
            } else if let m = find("\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?(" + en + ")\\b\\.?(?:,?\\s+(\\d{4}))?", in: text),
                      let d = coming(monthIndex(m.groups[2]), Int(m.groups[1] ?? "") ?? 0, Int(m.groups[3] ?? "")) {
                out.day = d
                cut(m.range)
            }
        }

        // --- Les jours dits en mots ---
        if out.day == nil {
            let relative: [(String, Int)] = [
                ("après[- ]demain", 2), ("apres[- ]demain", 2), ("aujourd['’]?hui", 0), ("demain", 1),
                ("day after tomorrow", 2), ("\\btoday\\b", 0), ("\\btomorrow\\b", 1), ("\\btonight\\b", 0), ("ce soir", 0),
                ("明後日", 2), ("あさって", 2), ("今日", 0), ("きょう", 0), ("本日", 0), ("明日", 1), ("あした", 1),
            ]
            for (pattern, shift) in relative {
                if let m = find(pattern, in: text) {
                    out.day = Cal.addDays(today, shift)
                    cut(m.range)
                    break
                }
            }
        }
        if out.day == nil {
            for (index, names) in [weekdaysFR, weekdaysEN, weekdaysJA].enumerated() {
                var found = false
                for (w, name) in names.enumerated() {
                    let pattern = index == 2 ? "(?:来週の?)?" + name + "日?(?:に|は)?" : "\\b(?:next\\s+|on\\s+)?" + name + "\\b(?:\\s+prochain)?"
                    if let m = find(pattern, in: text) {
                        // Le prochain jour de ce nom, demain au plus tôt.
                        var shift = (w + 1 - Cal.weekday(today) + 7) % 7
                        if shift == 0 { shift = 7 }
                        out.day = Cal.addDays(today, shift)
                        cut(m.range)
                        found = true
                        break
                    }
                }
                if found { break }
            }
        }

        // --- Le reste est le titre ---
        var title = text
        if out.day != nil || out.start != nil {
            for junk in ["^\\s*(?:le|à|at|on|に|は|の)\\s+", "\\s+(?:le|à|a|at|on|de|du)\\s*$"] {
                if let m = find(junk, in: title) { title.replaceSubrange(m.range, with: " ") }
            }
        }
        title = title.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " ,;-–—、。"))
        out.title = title
        return out
    }
}

import Foundation

// Les dates et les durées, dites dans la langue de l'appli.

enum Say {
    private static func formatter(_ template: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.app == .fr ? "fr_FR" : "en_US")
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    /// « lundi ».
    static func weekday(_ key: DayKey) -> String {
        guard let date = Day.date(key) else { return key }
        return formatter("EEEE").string(from: date)
    }

    /// « 8 février ».
    static func date(_ key: DayKey) -> String {
        guard let date = Day.date(key) else { return key }
        return formatter("d MMMM").string(from: date)
    }

    /// « lundi 8 février 2027 ».
    static func long(_ key: DayKey) -> String {
        guard let date = Day.date(key) else { return key }
        return formatter("EEEE d MMMM yyyy").string(from: date)
    }

    /// « hier », « il y a 3 jours », ou la date.
    static func ago(_ date: Date, _ now: Date) -> String {
        let gap = Day.gap(Day.key(date), Day.key(now)) ?? 0
        if gap <= 0 { return tr("today", "aujourd'hui") }
        if gap == 1 { return tr("yesterday", "hier") }
        if gap < 7 { return tr("\(gap) days ago", "il y a \(gap) jours") }
        return Say.date(Day.key(date))
    }

    /// « 12 min ».
    static func minutes(_ seconds: Int) -> String {
        let m = Int((Double(seconds) / 60).rounded())
        return "\(max(m, seconds > 0 ? 1 : 0)) min"
    }

    /// « 0:21 ».
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }

    /// « versets 1 à 4 », ou « verset 5 ».
    static func verses(_ p: Portion) -> String {
        p.from == p.to ? tr("verse \(p.from)", "verset \(p.from)") : tr("verses \(p.from) to \(p.to)", "versets \(p.from) à \(p.to)")
    }
}

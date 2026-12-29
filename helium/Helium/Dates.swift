import Foundation

/// L'horloge de l'app ; figée pour les captures d'écran.
enum Clock {
    static var fixed: Date?
    static var now: Date { fixed ?? Date() }
}

/// Les jours sont des nombres AAAAMMJJ. Une journée va de 3 h à 3 h : une prise du soir notée à minuit et demi
/// compte pour la veille.
enum Day {
    static let turn = 3 * 60
    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    static var today: Int { key(of: Clock.now) }

    static func key(of date: Date) -> Int { raw(date.addingTimeInterval(Double(-turn) * 60)) }

    private static func raw(_ date: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 2000) * 10_000 + (c.month ?? 1) * 100 + (c.day ?? 1)
    }

    /// Midi de ce jour : à l'abri des changements d'heure.
    static func noon(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: day / 10_000, month: day / 100 % 100, day: day % 100, hour: 12)) ?? Date()
    }

    static func add(_ day: Int, _ n: Int) -> Int { raw(calendar.date(byAdding: .day, value: n, to: noon(day)) ?? noon(day)) }

    static func between(_ a: Int, _ b: Int) -> Int {
        calendar.dateComponents([.day], from: noon(a), to: noon(b)).day ?? 0
    }

    static func weekday(_ day: Int) -> Int { calendar.component(.weekday, from: noon(day)) }

    /// Une heure tôt dans la nuit appartient à la fin de la journée.
    static func order(_ minutes: Int) -> Int { minutes < turn ? minutes + 1_440 : minutes }

    /// L'instant d'une prise.
    static func date(_ day: Int, _ minutes: Int) -> Date {
        let extra = minutes / 1_440
        let d = extra > 0 ? add(day, extra) : day
        let m = minutes % 1_440
        return calendar.date(from: DateComponents(year: d / 10_000, month: d / 100 % 100, day: d % 100, hour: m / 60, minute: m % 60)) ?? noon(day)
    }

    /// L'heure actuelle, en minutes depuis minuit du jour `day`.
    static func minutes(of date: Date, in day: Int) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return key(of: date) == day ? order(m) : m
    }
}

enum Show {
    private static func formatter(_ setup: (DateFormatter) -> Void) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.calendar = Day.calendar
        setup(f)
        return f
    }
    static func time(_ minutes: Int) -> String {
        formatter { $0.timeStyle = .short; $0.dateStyle = .none }.string(from: Day.date(20_260_105, minutes % 1_440))
    }
    static func time(_ date: Date) -> String {
        formatter { $0.timeStyle = .short; $0.dateStyle = .none }.string(from: date)
    }
    static func weekday(_ day: Int) -> String {
        let s = formatter { $0.dateFormat = "EEEE" }.string(from: Day.noon(day))
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    static func letter(_ day: Int) -> String {
        formatter { $0.dateFormat = "EEEEE" }.string(from: Day.noon(day)).uppercased()
    }
    static func date(_ day: Int) -> String {
        formatter { $0.setLocalizedDateFormatFromTemplate("d MMMM") }.string(from: Day.noon(day))
    }
    static func number(_ value: Double) -> String {
        let f = NumberFormatter()
        f.locale = Lang.locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = value < 10 ? 2 : 1
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }
    static func amount(_ c: Component) -> String { number(c.amount) + " " + c.unit.label }
    static func percent(_ value: Double) -> String {
        Lang.current == .fr ? "\(Int(value.rounded())) %" : "\(Int(value.rounded()))%"
    }
}

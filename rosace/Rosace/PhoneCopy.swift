import Foundation

// Les rendez-vous de Rosace copiés dans le calendrier de l'iPhone : ce qui doit s'y trouver, et ce qui a changé depuis
// la dernière fois. Rien d'autre que Foundation ici, ce fichier se teste aussi sur Linux ; l'écriture est dans PhoneWriter.swift.
//
// Les règles :
// - C'est une option, éteinte au départ. La copie va dans un calendrier à part, « Rosace » : les autres ne sont pas touchés.
// - Dans un seul sens : on modifie dans Rosace, l'app Calendrier suit.
// - Seuls les rendez-vous créés dans Rosace sont copiés ; ceux qui viennent du calendrier y sont déjà.
// - On ne change et on n'efface que ce que l'on a soi-même déposé (PhoneCopies).

/// Un rendez-vous de Rosace tel qu'il doit être dans le calendrier de l'iPhone.
struct PhoneCopy: Codable, Equatable {
    /// Une répétition, dans les mots du calendrier de l'iPhone.
    struct Beat: Codable, Equatable {
        /// daily, weekly, monthly ou yearly.
        var every: Repeat
        var interval = 1
        /// Les jours du mois, quand le premier rendez-vous ne suffit pas à les dire (-1 : le dernier jour).
        var days: [Int] = []
        /// Parmi ces jours, lequel garder (-1 : le dernier qui existe ce mois-là).
        var positions: [Int] = []
        /// Le nombre de fois. Nil : sans fin.
        var count: Int?
    }

    var title: String
    var start: Date
    /// La fin ; pour une journée entière, le dernier jour à 23 h 59 min 59 s.
    var end: Date
    var allDay = false
    var place: Place?
    var note = ""
    var link = ""
    var beat: Beat?
    /// Les jours où la répétition n'a pas lieu (à minuit).
    var skips: [Date] = []

    /// Nil : cet élément n'a pas à être copié.
    init?(_ item: Item) {
        guard item.kind == .event, item.phone == nil, !item.inbox, !item.hidden, let from = item.start else { return nil }
        let name = item.title.isEmpty ? L("Sans titre") : item.title
        let full = item.emoji.isEmpty ? name : item.emoji + " " + name
        title = item.tentative ? LF("%@ (à confirmer)", full) : full
        place = item.place.flatMap { $0.name.isEmpty ? nil : $0 }
        note = item.note
        link = item.link
        allDay = item.allDay

        var day = Cal.startOfDay(from)
        let first = day
        if item.repeatRule != .none {
            guard let (rhythm, begin) = PhoneCopy.rhythm(item, first) else { return nil }
            beat = rhythm
            day = begin
            skips = Set(item.skipDays).map { Cal.date(key: $0) }.filter { $0 > begin && PhoneCopy.falls(item, $0) }.sorted()
        }
        if item.allDay {
            let extra = item.repeatRule == .none ? max(0, Cal.daysBetween(from, item.end ?? from)) : Planner.span(of: item)
            start = day
            end = Cal.addDays(day, extra + 1).addingTimeInterval(-1)
        } else {
            start = day == first ? from : Cal.at(day, Cal.minutes(from))
            var long = max(0, (item.end ?? from).timeIntervalSince(from))
            // Une fois ne peut pas durer plus que l'écart jusqu'à la suivante.
            if item.repeatRule != .none { long = min(long, Double(PhoneCopy.gap(item.repeatRule)) * 86_400) }
            end = start.addingTimeInterval(long)
        }
    }

    private static func gap(_ rule: Repeat) -> Int {
        switch rule {
        case .none, .daily: return 1
        case .weekly: return 7
        case .biweekly: return 14
        case .monthly: return 28
        case .yearly: return 365
        }
    }

    /// La répétition passe-t-elle par ce jour, jours sautés compris ?
    private static func falls(_ item: Item, _ day: Date) -> Bool {
        var whole = item
        whole.skipDays = []
        return !Planner.starts(of: whole, from: day, to: day).isEmpty
    }

    /// La répétition, et le jour de la première fois qui a lieu. Nil si aucune n'a lieu.
    private static func rhythm(_ item: Item, _ first: Date) -> (Beat, Date)? {
        var whole = item
        whole.skipDays = []
        let skipped = Set(item.skipDays)
        // Sans fin : au pire, toutes les premières fois sont sautées.
        let horizon = item.repeatUntil ?? Cal.addDays(first, (skipped.count + 2) * (gap(item.repeatRule) + 3))
        let days = Planner.starts(of: whole, from: first, to: horizon)
        guard let index = days.firstIndex(where: { !skipped.contains(Cal.key($0)) }) else { return nil }
        let p = Cal.parts(first)
        var beat = Beat(every: item.repeatRule)
        switch item.repeatRule {
        case .biweekly: beat = Beat(every: .weekly, interval: 2)
        case .monthly where p.d == 31: beat.days = [-1]
        // Le 30 de chaque mois, mais le 28 ou le 29 en février : le dernier de ces jours qui existe.
        case .monthly where p.d > 28: beat.days = Array(28...p.d); beat.positions = [-1]
        // Né un 29 février : le dernier jour de février, tous les douze mois.
        case .yearly where p.m == 2 && p.d == 29: beat = Beat(every: .monthly, interval: 12, days: [-1])
        default: break
        }
        if item.repeatUntil != nil { beat.count = days.count - index }
        return (beat, days[index])
    }

    /// Ce que le calendrier doit contenir, par identifiant d'élément.
    static func all(_ items: [Item]) -> [String: PhoneCopy] {
        var out: [String: PhoneCopy] = [:]
        for item in items { if let copy = PhoneCopy(item) { out[item.id.uuidString] = copy } }
        return out
    }
}

/// Ce que Rosace a déposé dans le calendrier de l'iPhone, gardé dans un fichier à part : il ne vaut que pour cet appareil,
/// une sauvegarde ne l'emporte pas.
struct PhoneCopies: Codable, Equatable {
    struct Mark: Codable, Equatable {
        /// L'identifiant du rendez-vous dans le calendrier de l'iPhone.
        var event: String
        var copy: PhoneCopy
    }

    /// Le calendrier « Rosace ». Vide : rien n'a été copié.
    var calendar = ""
    /// Il a été créé ici : on peut le retirer une fois vide.
    var made = false
    var marks: [String: Mark] = [:]

    struct Plan: Equatable {
        var remove: [String] = []
        var change: [String] = []
        var add: [String] = []
        var isEmpty: Bool { remove.isEmpty && change.isEmpty && add.isEmpty }
    }

    /// Ce qu'il reste à faire pour que le calendrier contienne `wanted`, et rien de plus.
    func plan(_ wanted: [String: PhoneCopy]) -> Plan {
        Plan(remove: marks.keys.filter { wanted[$0] == nil }.sorted(),
             change: marks.filter { mark in wanted[mark.key].map { $0 != mark.value.copy } ?? false }.map(\.key).sorted(),
             add: wanted.keys.filter { marks[$0] == nil }.sorted())
    }

    /// Un rendez-vous lu dans le calendrier est-il l'une de nos copies ? Son identifiant peut avoir changé (iCloud) : on le
    /// reconnaît alors à son titre et à son heure.
    func owns(event: String, title: String, start: Date, clock: Calendar = Cal.calendar) -> Bool {
        func hour(_ date: Date) -> DateComponents { clock.dateComponents([.hour, .minute], from: date) }
        return marks.values.contains { mark in
            // Une séance déplacée à la main dans l'app Calendrier porte le même identifiant, suivi de sa date.
            if !mark.event.isEmpty, event == mark.event || event.hasPrefix(mark.event + "/") { return true }
            guard mark.copy.title == title else { return false }
            return mark.copy.start == start || (mark.copy.beat != nil && hour(mark.copy.start) == hour(start))
        }
    }

    static var fileURL: URL { Store.documents.appendingPathComponent("copies.json") }

    static func load() -> PhoneCopies {
        (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(PhoneCopies.self, from: $0) } ?? PhoneCopies()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { try? data.write(to: PhoneCopies.fileURL, options: [.atomic]) }
    }
}

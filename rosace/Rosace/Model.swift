import Foundation

// Les données de Rosace : tout est un « élément » (rendez-vous, tâche, note, échéance) avec ses tags,
// son lieu, son trajet, son lien et ses images. Rien d'autre que Foundation ici : ce fichier se teste aussi sur Linux.

enum Kind: String, Codable, CaseIterable, Identifiable {
    case event, todo, memo, deadline
    var id: String { rawValue }
}

enum Repeat: String, Codable, CaseIterable, Identifiable {
    case none, daily, weekly, biweekly, monthly, yearly
    var id: String { rawValue }
}

enum TravelMode: String, Codable, CaseIterable, Identifiable {
    case transit, car, walk, bike
    var id: String { rawValue }
}

struct Tag: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// Rang dans la palette des tags (Theme.tagColors).
    var color: Int
}

/// Le trajet pour se rendre à un rendez-vous : heures de départ et d'arrivée, en minutes depuis minuit.
struct Travel: Codable, Hashable {
    var depart: Int
    var arrive: Int
    var mode: TravelMode
}

struct Place: Codable, Hashable {
    var name: String
    var lat: Double?
    var lon: Double?
}

/// Une ligne de la liste « À emporter ».
struct CheckLine: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var done = false
}

/// Le lien d'un élément avec le calendrier de l'iPhone : d'où il vient, et ce qu'on y a lu la dernière fois
/// (pour savoir ce qui a changé depuis, là-bas ou ici). Voir PhoneImport.swift.
struct PhoneLink: Codable, Hashable {
    var key: String
    var calendar: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var place: Place?
    var note: String
    var link: String
    /// Supprimé du calendrier, mais gardé ici parce qu'on l'avait complété.
    var gone: Bool

    static func base(_ key: String) -> String { String(key.prefix { $0 != "|" }) }
}

struct Item: Identifiable, Codable, Hashable {
    var id = UUID()
    var kind: Kind = .event
    var title = ""
    var emoji = ""
    var tagIDs: [UUID] = []
    /// Début d'un rendez-vous, date d'une tâche ou d'une échéance. Nil : sans date.
    var start: Date?
    var end: Date?
    var allDay = false
    var place: Place?
    var arrivalAlert = false
    var travel: Travel?
    var link = ""
    /// Noms des fichiers d'images, dans Documents/images.
    var images: [String] = []
    var note = ""
    var belongings: [CheckLine] = []
    /// Provisoire : en attente de confirmation.
    var tentative = false
    var done = false
    /// Pour un élément qui se répète : les jours faits (aaaammjj).
    var doneDays: [Int] = []
    /// Pour un élément qui se répète : les jours où il n'a pas lieu (aaaammjj).
    var skipDays: [Int] = []
    var hidden = false
    /// Capté à la volée (saisie, scan), pas encore classé.
    var inbox = false
    var repeatRule: Repeat = .none
    var repeatUntil: Date?
    /// Rappel, en minutes avant le début. Nil : pas de rappel.
    var reminder: Int?
    /// Échéance ou contrat : le montant, en texte libre.
    var amount = ""
    var birthday = false
    /// La couleur choisie, un rang dans la palette des tags. Nil : celle de son tag, ou de son type.
    var color: Int?
    /// Nil : créé dans Rosace. Sinon, repris du calendrier de l'iPhone.
    var phone: PhoneLink?
    var created = Clock.now
    var modified = Clock.now

    init() {}

    init(kind: Kind, title: String, start: Date? = nil, end: Date? = nil, allDay: Bool = false, tags: [UUID] = []) {
        self.kind = kind
        self.title = title
        self.start = start
        self.end = end
        self.allDay = allDay
        self.tagIDs = tags
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, title, emoji, tagIDs, start, end, allDay, place, arrivalAlert, travel, link, images, note
        case belongings, tentative, done, doneDays, skipDays, hidden, inbox, repeatRule, repeatUntil, reminder, amount
        case birthday, color, phone, created, modified
        case startDay, endDay, untilDay
    }

    // « Toute la journée » veut dire le même jour partout : ces jours sont aussi écrits en aaaammjj. Sinon, noté à minuit
    // à Paris, un anniversaire tomberait la veille une fois à New York.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(title, forKey: .title)
        try c.encode(emoji, forKey: .emoji)
        try c.encode(tagIDs, forKey: .tagIDs)
        try c.encodeIfPresent(start, forKey: .start)
        try c.encodeIfPresent(end, forKey: .end)
        try c.encode(allDay, forKey: .allDay)
        try c.encodeIfPresent(place, forKey: .place)
        try c.encode(arrivalAlert, forKey: .arrivalAlert)
        try c.encodeIfPresent(travel, forKey: .travel)
        try c.encode(link, forKey: .link)
        try c.encode(images, forKey: .images)
        try c.encode(note, forKey: .note)
        try c.encode(belongings, forKey: .belongings)
        try c.encode(tentative, forKey: .tentative)
        try c.encode(done, forKey: .done)
        try c.encode(doneDays, forKey: .doneDays)
        try c.encode(skipDays, forKey: .skipDays)
        try c.encode(hidden, forKey: .hidden)
        try c.encode(inbox, forKey: .inbox)
        try c.encode(repeatRule, forKey: .repeatRule)
        try c.encodeIfPresent(repeatUntil, forKey: .repeatUntil)
        try c.encodeIfPresent(reminder, forKey: .reminder)
        try c.encode(amount, forKey: .amount)
        try c.encode(birthday, forKey: .birthday)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(phone, forKey: .phone)
        try c.encode(created, forKey: .created)
        try c.encode(modified, forKey: .modified)
        if allDay {
            try c.encodeIfPresent(start.map { Cal.key($0) }, forKey: .startDay)
            try c.encodeIfPresent(end.map { Cal.key($0) }, forKey: .endDay)
        }
        try c.encodeIfPresent(repeatUntil.map { Cal.key($0) }, forKey: .untilDay)
    }

    // Lecture tolérante : un champ absent (sauvegarde plus ancienne) prend sa valeur par défaut.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        func o<T: Decodable>(_ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil
        }
        id = v(.id, UUID())
        kind = v(.kind, Kind.event)
        title = v(.title, "")
        emoji = v(.emoji, "")
        tagIDs = v(.tagIDs, [UUID]())
        start = o(.start)
        end = o(.end)
        allDay = v(.allDay, false)
        place = o(.place)
        arrivalAlert = v(.arrivalAlert, false)
        travel = o(.travel)
        link = v(.link, "")
        images = v(.images, [String]())
        note = v(.note, "")
        belongings = v(.belongings, [CheckLine]())
        tentative = v(.tentative, false)
        done = v(.done, false)
        doneDays = v(.doneDays, [Int]())
        skipDays = v(.skipDays, [Int]())
        hidden = v(.hidden, false)
        inbox = v(.inbox, false)
        repeatRule = v(.repeatRule, Repeat.none)
        repeatUntil = o(.repeatUntil)
        reminder = o(.reminder)
        amount = v(.amount, "")
        birthday = v(.birthday, false)
        color = o(.color)
        phone = o(.phone)
        created = v(.created, Clock.now)
        modified = v(.modified, Clock.now)
        if allDay {
            if start != nil, let day: Int = o(.startDay) { start = Cal.date(key: day) }
            if end != nil, let day: Int = o(.endDay) { end = Cal.date(key: day) }
        }
        if repeatUntil != nil, let day: Int = o(.untilDay) { repeatUntil = Cal.date(key: day) }
    }
}

extension Item {
    /// Pendant que le détail est ouvert, l'élément peut changer ailleurs : coché dans la liste, confirmé sur l'accueil.
    /// Ce que le détail n'a pas touché depuis `opened` prend la version du carnet, `now`.
    func following(_ now: Item, since opened: Item) -> Item {
        var copy = self
        if done == opened.done { copy.done = now.done }
        if doneDays == opened.doneDays { copy.doneDays = now.doneDays }
        if skipDays == opened.skipDays { copy.skipDays = now.skipDays }
        if tentative == opened.tentative { copy.tentative = now.tentative }
        if hidden == opened.hidden { copy.hidden = now.hidden }
        return copy
    }
}

/// Un élément tel qu'il tombe un jour donné (un élément qui se répète en donne plusieurs).
struct Occ: Identifiable, Hashable {
    let item: Item
    /// Le jour, à minuit.
    let day: Date
    /// Vrai si ce jour est le premier de l'élément (un rendez-vous de plusieurs jours n'a qu'un premier jour).
    let first: Bool
    /// Pour un rendez-vous de plusieurs jours qui se répète : le rang de ce jour (0 : le premier).
    var step = 0

    var id: String { item.id.uuidString + "-" + String(Cal.key(day)) }

    /// Ce que l'on coche dans une sélection : l'élément entier, ou ce seul jour s'il se répète.
    var pick: String { item.repeatRule == .none ? item.id.uuidString : id }

    /// Les deux moitiés d'un `pick` : l'élément, et le jour (nil : tous).
    static func split(_ pick: String) -> (id: UUID, day: Int?)? {
        guard let id = UUID(uuidString: String(pick.prefix(36))) else { return nil }
        return (id, Int(pick.dropFirst(37)))
    }

    var done: Bool {
        item.repeatRule == .none ? item.done : item.doneDays.contains(Cal.key(day))
    }

    /// Toute la journée ce jour-là : marqué ainsi, sans heure, ou jour intermédiaire d'un long rendez-vous.
    var allDay: Bool {
        if item.allDay || item.start == nil { return true }
        if item.repeatRule != .none { return step > 0 && step < Planner.span(of: item) }
        guard let s = item.start else { return true }
        let e = item.end ?? s
        return Cal.startOfDay(s) < day && Cal.startOfDay(e) > day
    }

    /// Minutes depuis minuit du début ce jour-là (nil : toute la journée).
    var startMinutes: Int? {
        guard !allDay, let s = item.start else { return nil }
        if item.repeatRule == .none ? Cal.startOfDay(s) < day : step > 0 { return 0 }
        return Cal.minutes(s)
    }

    var endMinutes: Int? {
        guard !allDay, let s = item.start, let e = item.end, e > s else { return nil }
        if item.repeatRule == .none ? Cal.startOfDay(e) > day : step < Planner.span(of: item) { return 24 * 60 }
        return Cal.minutes(e)
    }

    /// L'instant du début ce jour-là.
    var startDate: Date { Cal.at(day, startMinutes ?? 0) }

    /// L'ordre dans une journée : toute la journée d'abord, puis par heure ; à heure égale les rendez-vous avant les tâches.
    var sortKey: Int {
        let minutes = startMinutes ?? -1
        let rank: Int
        switch item.kind {
        case .event: rank = 0
        case .deadline: rank = 1
        case .todo: rank = 2
        case .memo: rank = 3
        }
        return (minutes + 1) * 10 + rank
    }
}

/// Une ligne d'une journée : un élément, ou plusieurs rendez-vous « toute la journée » réunis.
enum DayLine: Identifiable, Hashable {
    case one(Occ)
    case several([Occ])

    var id: String {
        switch self {
        case .one(let occ): return occ.id
        case .several: return "journee"
        }
    }
}

enum Status: String, CaseIterable, Identifiable {
    case open, all, hidden
    var id: String { rawValue }
}

struct Settings: Codable, Equatable {
    /// auto, fr, en, de ou ja.
    var language = "auto"
    /// 0 : selon la langue ; 1 : dimanche ; 2 : lundi.
    var firstWeekday = 0
    /// auto, none, FR, DE, JP ou US.
    var holidays = "auto"
    var fabLeft = false
    var bigText = false
    /// Les bruitages (rosace, pavé, tâche cochée…).
    var sounds = true
    var welcomed = false
    /// Écran large : la part de la liste, choisie en glissant la poignée (0 : celle d'origine).
    var paneShare = 0.0
    /// Les rendez-vous « toute la journée » : group (réunis dès qu'il y en a plusieurs), all (un par un) ou hide (masqués).
    var wholeDays = "group"
    /// La page sur laquelle Rosace s'ouvre : home (l'accueil), month, week ou list.
    var opening = "home"
    /// La présentation du premier lancement a été vue.
    var introSeen = false
    /// Le calendrier de l'iPhone est affiché dans Rosace.
    var phoneOn = false
    /// Les calendriers choisis ou écartés à la main (les autres suivent PhoneCalendarInfo.standard).
    var phoneChoices: [String: Bool] = [:]
    /// Le tag de chaque calendrier.
    var phoneTags: [String: UUID] = [:]
    /// Les rendez-vous du calendrier retirés de Rosace : ils n'y reviennent pas.
    var phoneIgnored: [String] = []
    /// Les rendez-vous de Rosace sont copiés dans le calendrier de l'iPhone (PhoneCopy.swift).
    var phoneCopy = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case language, firstWeekday, holidays, fabLeft, bigText, sounds, paneShare, wholeDays, opening, welcomed, introSeen
        case phoneOn, phoneChoices, phoneTags, phoneIgnored, phoneCopy
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = ((try? c.decodeIfPresent(String.self, forKey: .language)) ?? nil) ?? "auto"
        firstWeekday = ((try? c.decodeIfPresent(Int.self, forKey: .firstWeekday)) ?? nil) ?? 0
        holidays = ((try? c.decodeIfPresent(String.self, forKey: .holidays)) ?? nil) ?? "auto"
        fabLeft = ((try? c.decodeIfPresent(Bool.self, forKey: .fabLeft)) ?? nil) ?? false
        bigText = ((try? c.decodeIfPresent(Bool.self, forKey: .bigText)) ?? nil) ?? false
        sounds = ((try? c.decodeIfPresent(Bool.self, forKey: .sounds)) ?? nil) ?? true
        paneShare = ((try? c.decodeIfPresent(Double.self, forKey: .paneShare)) ?? nil) ?? 0
        wholeDays = ((try? c.decodeIfPresent(String.self, forKey: .wholeDays)) ?? nil) ?? "group"
        opening = ((try? c.decodeIfPresent(String.self, forKey: .opening)) ?? nil) ?? "home"
        welcomed = ((try? c.decodeIfPresent(Bool.self, forKey: .welcomed)) ?? nil) ?? false
        introSeen = ((try? c.decodeIfPresent(Bool.self, forKey: .introSeen)) ?? nil) ?? false
        phoneOn = ((try? c.decodeIfPresent(Bool.self, forKey: .phoneOn)) ?? nil) ?? false
        phoneChoices = ((try? c.decodeIfPresent([String: Bool].self, forKey: .phoneChoices)) ?? nil) ?? [:]
        phoneTags = ((try? c.decodeIfPresent([String: UUID].self, forKey: .phoneTags)) ?? nil) ?? [:]
        phoneIgnored = ((try? c.decodeIfPresent([String].self, forKey: .phoneIgnored)) ?? nil) ?? []
        phoneCopy = ((try? c.decodeIfPresent(Bool.self, forKey: .phoneCopy)) ?? nil) ?? false
    }
}

/// Ce qui est écrit dans le fichier de sauvegarde.
struct Archive: Codable {
    var version = 1
    var items: [Item] = []
    var tags: [Tag] = []
    var settings = Settings()
    /// Les images jointes, par nom de fichier : seulement dans une sauvegarde exportée.
    var files: [String: Data]?
}

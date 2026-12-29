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
    /// Nil : créé dans Rosace. Sinon, repris du calendrier de l'iPhone.
    var phone: PhoneLink?
    var created = Date()
    var modified = Date()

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
        case belongings, tentative, done, doneDays, hidden, inbox, repeatRule, repeatUntil, reminder, amount
        case birthday, phone, created, modified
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
        hidden = v(.hidden, false)
        inbox = v(.inbox, false)
        repeatRule = v(.repeatRule, Repeat.none)
        repeatUntil = o(.repeatUntil)
        reminder = o(.reminder)
        amount = v(.amount, "")
        birthday = v(.birthday, false)
        phone = o(.phone)
        created = v(.created, Date())
        modified = v(.modified, Date())
    }
}

/// Un élément tel qu'il tombe un jour donné (un élément qui se répète en donne plusieurs).
struct Occ: Identifiable, Hashable {
    let item: Item
    /// Le jour, à minuit.
    let day: Date
    /// Vrai si ce jour est le premier de l'élément (un rendez-vous de plusieurs jours n'a qu'un premier jour).
    let first: Bool

    var id: String { item.id.uuidString + "-" + String(Cal.key(day)) }

    var done: Bool {
        item.repeatRule == .none ? item.done : item.doneDays.contains(Cal.key(day))
    }

    /// Toute la journée ce jour-là : marqué ainsi, sans heure, ou jour intermédiaire d'un long rendez-vous.
    var allDay: Bool {
        if item.allDay || item.start == nil { return true }
        if item.repeatRule != .none { return false }
        guard let s = item.start else { return true }
        let e = item.end ?? s
        return Cal.startOfDay(s) < day && Cal.startOfDay(e) > day
    }

    /// Minutes depuis minuit du début ce jour-là (nil : toute la journée).
    var startMinutes: Int? {
        guard !allDay, let s = item.start else { return nil }
        if item.repeatRule == .none && Cal.startOfDay(s) < day { return 0 }
        return Cal.minutes(s)
    }

    var endMinutes: Int? {
        guard !allDay, let s = item.start, let e = item.end, e > s else { return nil }
        if item.repeatRule == .none && Cal.startOfDay(e) > day { return 24 * 60 }
        return Cal.minutes(e)
    }

    /// L'instant du début ce jour-là.
    var startDate: Date {
        Cal.calendar.date(byAdding: .minute, value: startMinutes ?? 0, to: day) ?? day
    }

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

enum Status: String, CaseIterable, Identifiable {
    case open, all, hidden
    var id: String { rawValue }
}

struct Settings: Codable, Equatable {
    /// auto, fr, en ou ja.
    var language = "auto"
    /// 0 : selon la langue ; 1 : dimanche ; 2 : lundi.
    var firstWeekday = 0
    /// auto, none, FR, JP ou US.
    var holidays = "auto"
    var fabLeft = false
    var bigText = false
    var welcomed = false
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

    init() {}

    enum CodingKeys: String, CodingKey {
        case language, firstWeekday, holidays, fabLeft, bigText, welcomed, introSeen, phoneOn, phoneChoices, phoneTags, phoneIgnored
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = ((try? c.decodeIfPresent(String.self, forKey: .language)) ?? nil) ?? "auto"
        firstWeekday = ((try? c.decodeIfPresent(Int.self, forKey: .firstWeekday)) ?? nil) ?? 0
        holidays = ((try? c.decodeIfPresent(String.self, forKey: .holidays)) ?? nil) ?? "auto"
        fabLeft = ((try? c.decodeIfPresent(Bool.self, forKey: .fabLeft)) ?? nil) ?? false
        bigText = ((try? c.decodeIfPresent(Bool.self, forKey: .bigText)) ?? nil) ?? false
        welcomed = ((try? c.decodeIfPresent(Bool.self, forKey: .welcomed)) ?? nil) ?? false
        introSeen = ((try? c.decodeIfPresent(Bool.self, forKey: .introSeen)) ?? nil) ?? false
        phoneOn = ((try? c.decodeIfPresent(Bool.self, forKey: .phoneOn)) ?? nil) ?? false
        phoneChoices = ((try? c.decodeIfPresent([String: Bool].self, forKey: .phoneChoices)) ?? nil) ?? [:]
        phoneTags = ((try? c.decodeIfPresent([String: UUID].self, forKey: .phoneTags)) ?? nil) ?? [:]
        phoneIgnored = ((try? c.decodeIfPresent([String].self, forKey: .phoneIgnored)) ?? nil) ?? []
    }
}

/// Ce qui est écrit dans le fichier de sauvegarde.
struct Archive: Codable {
    var version = 1
    var items: [Item] = []
    var tags: [Tag] = []
    var settings = Settings()
}

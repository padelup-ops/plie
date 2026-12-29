import Foundation

// HÉLIUM : ce que l'app sait. Un traitement a une forme, une couleur, des heures de prise et, si on l'a recopiée de
// l'étiquette, une composition. Une journée se calcule à partir de là ; seules les prises notées sont enregistrées.

enum PillShape: String, Codable, CaseIterable, Identifiable {
    case round, long, capsule, softgel, square, drop
    var id: String { rawValue }

    /// Numéro de la forme dans le shader.
    var kind: Double { Double(PillShape.allCases.firstIndex(of: self) ?? 0) }
    /// Rayon dans le sachet, en points (sachet de 360 points de large).
    var radius: Double {
        switch self {
        case .round: return 43
        case .long: return 29
        case .capsule: return 28.5
        case .softgel: return 33.5
        case .square: return 41
        case .drop: return 29
        }
    }
    /// Demi-longueur du corps, sans les bouts ronds.
    var half: Double {
        switch self {
        case .long: return 31
        case .capsule: return 31
        case .softgel: return 22
        default: return 0
        }
    }
    /// Agrandissement dans la poche.
    var pocketScale: Double {
        switch self {
        case .round: return 1.58
        case .square: return 1.56
        case .drop: return 1.55
        case .long, .capsule: return 1.12
        case .softgel: return 1.22
        }
    }
    /// L'angle de repos dans la poche, en degrés.
    var pocketAngle: Double {
        switch self {
        case .round, .square: return 27
        case .drop: return 0
        default: return -22
        }
    }
    var label: String {
        switch self {
        case .round: return L("Comprimé")
        case .long: return L("Comprimé long")
        case .capsule: return L("Gélule")
        case .softgel: return L("Capsule molle")
        case .square: return L("Carré")
        case .drop: return L("Gouttes")
        }
    }
}

enum PillTint: String, Codable, CaseIterable, Identifiable {
    case yellow, amber, red, pink, purple, blue, teal, green, brown, white, slate
    var id: String { rawValue }
    var rgb: (Double, Double, Double) {
        switch self {
        case .yellow: return (1.0, 0.875, 0.29)
        case .amber: return (1.0, 0.655, 0.17)
        case .red: return (0.937, 0.20, 0.25)
        case .pink: return (0.98, 0.56, 0.66)
        case .purple: return (0.58, 0.42, 0.90)
        case .blue: return (0.235, 0.51, 0.96)
        case .teal: return (0.20, 0.74, 0.76)
        case .green: return (0.36, 0.77, 0.45)
        case .brown: return (0.62, 0.40, 0.27)
        case .white: return (0.985, 0.985, 0.99)
        case .slate: return (0.36, 0.39, 0.45)
        }
    }
    var label: String {
        switch self {
        case .yellow: return L("Jaune")
        case .amber: return L("Ambre")
        case .red: return L("Rouge")
        case .pink: return L("Rose")
        case .purple: return L("Violet")
        case .blue: return L("Bleu")
        case .teal: return L("Turquoise")
        case .green: return L("Vert")
        case .brown: return L("Brun")
        case .white: return L("Blanc")
        case .slate: return L("Gris")
        }
    }
}

enum Moment: String, Codable, CaseIterable, Identifiable {
    case none, wake, beforeBreakfast, withBreakfast, beforeLunch, withLunch, betweenMeals, beforeDinner, withDinner, bed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return L("Sans précision")
        case .wake: return L("au réveil")
        case .beforeBreakfast: return L("avant le petit-déjeuner")
        case .withBreakfast: return L("avec le petit-déjeuner")
        case .beforeLunch: return L("avant le déjeuner")
        case .withLunch: return L("avec le déjeuner")
        case .betweenMeals: return L("entre les repas")
        case .beforeDinner: return L("avant le dîner")
        case .withDinner: return L("avec le dîner")
        case .bed: return L("au coucher")
        }
    }
}

enum Unit: String, Codable, CaseIterable, Identifiable {
    case mg, ug, g, iu, billion, ml, drop
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mg: return "mg"
        case .ug: return "µg"
        case .g: return "g"
        case .iu: return L("UI")
        case .billion: return L("milliards")
        case .ml: return "ml"
        case .drop: return L("gouttes")
        }
    }
    /// En microgrammes, pour ce qui se pèse.
    var micrograms: Double? {
        switch self {
        case .ug: return 1
        case .mg: return 1_000
        case .g: return 1_000_000
        default: return nil
        }
    }
}

struct Component: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var amount: Double = 0
    var unit: Unit = .mg
}

struct DoseTime: Codable, Identifiable, Equatable {
    var id = UUID()
    /// Minutes depuis minuit.
    var minutes = 8 * 60
    var moment: Moment = .none
    /// Nombre d'unités par prise.
    var count = 1
    /// Jours (AAAAMMJJ) où cette heure existe : une heure ajoutée ou retirée ne change pas les jours passés.
    var from: Int?
    var until: Int?
}

struct Rhythm: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case daily, weekdays, interval }
    var kind: Kind = .daily
    /// 1 : dimanche … 7 : samedi, comme dans Calendar.
    var weekdays: [Int] = [2, 4, 6]
    var interval = 2
}

struct Treatment: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    /// À quoi il sert, avec les mots de la personne.
    var note = ""
    var shape: PillShape = .round
    var tint: PillTint = .yellow
    var tint2: PillTint = .white
    var times: [DoseTime] = [DoseTime()]
    var rhythm = Rhythm()
    var start = 0
    var end: Int?
    var components: [Component] = []
    var stock: Int?
    var stockAlert = 7
    var stockWarned = false
    var reminders = true
    /// Retiré de la liste ; ses jours passés restent dans l'historique.
    var removed = false
}

/// Ce qui a été fait d'une prise.
struct Mark: Codable, Equatable {
    var takenAt: Date?
    var skipped = false
    /// Nouvelle heure, en minutes depuis minuit (peut dépasser 24 h).
    var movedTo: Int?
    var isEmpty: Bool { takenAt == nil && !skipped && movedTo == nil }
}

struct Settings: Codable, Equatable {
    var reminders = true
    var hideNames = false
    var sounds = true
    /// Apports de référence : « eu » (règlement 1169/2011) ou « us » (FDA).
    var reference = Reference.preferred
    var tookOnce = false
}

struct Book: Codable, Equatable {
    var treatments: [Treatment] = []
    var marks: [String: Mark] = [:]
    var settings = Settings()
}

/// Une prise d'un jour donné.
struct Dose: Identifiable, Equatable {
    enum Status { case pending, taken, skipped }
    var id: String
    var treatment: Treatment
    var time: DoseTime
    var day: Int
    /// Rang dans la journée, qui va de 3 h à 3 h le lendemain (en minutes depuis minuit).
    var minutes: Int
    var planned: Int
    var mark: Mark?

    var status: Status {
        if mark?.takenAt != nil { return .taken }
        if mark?.skipped == true { return .skipped }
        return .pending
    }
    var moved: Bool { minutes != planned }
}

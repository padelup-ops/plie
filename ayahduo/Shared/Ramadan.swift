import Foundation

// Le Ramadan : une lanterne par jour pendant 30 jours. Chaque jour, une sourate courte ou quelques versets, et une
// bonne action simple. Les dates viennent du calendrier Umm al-Qura ; le parent les règle d'après l'observation de la
// lune (premier jour, et 29 ou 30 jours). Une lanterne manquée se rattrape : rien ne s'éteint, rien ne punit.
// Ce fichier ne dépend que de Foundation.

/// Un Ramadan précis.
struct Season: Equatable {
    /// L'année de l'hégire (1448 pour le Ramadan de février 2027).
    var year: Int
    /// Le premier jour de jeûne.
    var start: DayKey
    /// 29 ou 30.
    var days: Int

    /// Le nom d'une lanterne dans la progression de l'enfant.
    func key(_ day: Int) -> String { "\(year):\(day)" }

    func date(of day: Int, _ cal: Calendar = .current) -> DayKey { Day.shift(start, by: day - 1, cal) }
    /// Le jour de l'Aïd.
    func eid(_ cal: Calendar = .current) -> DayKey { Day.shift(start, by: days, cal) }
}

/// Où l'on en est par rapport au Ramadan.
enum Phase: Equatable {
    /// Il commence dans tant de jours.
    case before(Int)
    /// Le jour de jeûne en cours, à partir de 1.
    case day(Int)
    /// Les jours de l'Aïd, à partir de 1.
    case eid(Int)
    case after
}

/// Ce qu'une lanterne propose.
struct LanternDay: Equatable {
    var portion: Portion
    /// Une révision : la sourate entière, déjà apprise.
    var review: Bool
    /// La bonne action du jour (dans `Ramadan.deeds`).
    var deed: Int
}

enum Badge: Int, CaseIterable {
    case ten, twenty, whole, eid

    var icon: String {
        switch self {
        case .ten: return "10.circle.fill"
        case .twenty: return "20.circle.fill"
        case .whole: return "moon.stars.fill"
        case .eid: return "gift.fill"
        }
    }

    var title: String {
        switch self {
        case .ten: return tr("10 lanterns", "10 lanternes")
        case .twenty: return tr("20 lanterns", "20 lanternes")
        case .whole: return tr("The whole month", "Tout le mois")
        case .eid: return tr("Eid", "L'Aïd")
        }
    }
}

enum Ramadan {
    static let eidDays = 3
    /// Les lanternes ouvertes sans abonnement.
    static let freeLanterns = 7
    /// Le calendrier se montre à l'accueil à partir de tant de jours avant le premier jour.
    static let teaser = 30

    private static func hijri(_ cal: Calendar) -> Calendar {
        var h = Calendar(identifier: .islamicUmmAlQura)
        h.timeZone = cal.timeZone
        return h
    }

    /// Le premier jour du Ramadan d'une année de l'hégire, d'après le calendrier Umm al-Qura.
    static func computedStart(year: Int, _ cal: Calendar = .current) -> DayKey? {
        guard let d = hijri(cal).date(from: DateComponents(year: year, month: 9, day: 1, hour: 12)) else { return nil }
        return Day.key(d, cal)
    }

    /// L'année de l'hégire du Ramadan en cours ou à venir.
    static func season(_ settings: Settings, _ now: Date, _ cal: Calendar = .current) -> Season {
        let today = Day.key(now, cal)
        func build(_ year: Int) -> Season {
            let mine = settings.ramadanYear == year
            let start = (mine ? settings.ramadanStart : nil) ?? computedStart(year: year, cal) ?? today
            return Season(year: year, start: start, days: mine && settings.ramadanDays == 29 ? 29 : 30)
        }
        let year = hijri(cal).component(.year, from: now)
        let this = build(year)
        // Un mois après la fin, le calendrier regarde le Ramadan suivant.
        if let gap = Day.gap(this.start, today, cal), gap >= this.days + 30 { return build(year + 1) }
        return this
    }

    static func phase(_ season: Season, _ now: Date, _ cal: Calendar = .current) -> Phase {
        guard let gap = Day.gap(season.start, Day.key(now, cal), cal) else { return .after }
        if gap < 0 { return .before(-gap) }
        if gap < season.days { return .day(gap + 1) }
        if gap < season.days + eidDays { return .eid(gap - season.days + 1) }
        return .after
    }

    /// Le programme des 30 jours : il suit le parcours (Journey.path), avec une révision au dixième et au dernier jour.
    /// Les sept premiers jours ne prennent que les sourates gratuites.
    static let plan: [LanternDay] = {
        func new(_ s: Int, _ a: Int, _ b: Int) -> (Portion, Bool) { (Portion(surah: s, from: a, to: b), false) }
        func review(_ s: Int) -> (Portion, Bool) { (Journey.whole(s), true) }
        let days: [(Portion, Bool)] = [
            new(1, 1, 4), new(1, 5, 7), new(112, 1, 4), new(113, 1, 3), new(113, 4, 5),
            new(114, 1, 3), new(114, 4, 6), new(108, 1, 3), new(103, 1, 3), review(112),
            new(110, 1, 3), new(106, 1, 4), new(105, 1, 3), new(105, 4, 5), new(111, 1, 3),
            new(111, 4, 5), new(109, 1, 3), new(109, 4, 6), new(107, 1, 4), new(107, 5, 7),
            new(97, 1, 3), new(97, 4, 5), new(102, 1, 4), new(102, 5, 8), new(94, 1, 4),
            new(94, 5, 8), new(93, 1, 4), new(93, 5, 8), new(93, 9, 11), review(1),
        ]
        return days.enumerated().map { LanternDay(portion: $1.0, review: $1.1, deed: $0) }
    }()

    static func item(_ day: Int) -> LanternDay { plan[min(max(day, 1), plan.count) - 1] }

    /// Une bonne action simple par jour, à la portée d'un enfant de 5 à 10 ans.
    static let deeds: [(en: String, fr: String)] = [
        ("Greet everyone at home with a big smile.", "Dis bonjour à toute la maison avec un grand sourire."),
        ("Help set the table tonight.", "Aide à mettre la table ce soir."),
        ("Tidy your toys without being asked.", "Range tes jouets sans qu'on te le demande."),
        ("Share a treat with someone.", "Partage une gourmandise avec quelqu'un."),
        ("Call or hug a grandparent.", "Appelle un de tes grands-parents, ou fais-lui un câlin."),
        ("Say thank you to the person who cooked.", "Dis merci à la personne qui a préparé le repas."),
        ("Water a plant.", "Arrose une plante."),
        ("Give someone a kind compliment.", "Fais un gentil compliment à quelqu'un."),
        ("Help clear the table after the meal.", "Aide à débarrasser la table après le repas."),
        ("Draw a picture for someone you love.", "Fais un dessin pour quelqu'un que tu aimes."),
        ("Let someone else go first today.", "Laisse passer quelqu'un avant toi aujourd'hui."),
        ("Look at a book with someone younger.", "Regarde un livre avec un plus petit que toi."),
        ("Put a coin aside to give to someone in need.", "Mets une pièce de côté pour quelqu'un qui en a besoin."),
        ("Help prepare the evening meal.", "Aide à préparer le repas du soir."),
        ("Make your bed all by yourself.", "Fais ton lit tout seul."),
        ("Say something kind to a brother, a sister or a friend.", "Dis un mot gentil à ton frère, ta sœur ou un ami."),
        ("Pick up a piece of litter and put it in the bin.", "Ramasse un papier qui traîne et mets-le à la poubelle."),
        ("Offer a date or a glass of water to someone.", "Offre une datte ou un verre d'eau à quelqu'un."),
        ("Choose a toy or a book to give away.", "Choisis un jouet ou un livre à donner."),
        ("Greet a neighbour kindly.", "Dis bonjour gentiment à un voisin."),
        ("Say sorry if you hurt someone today.", "Demande pardon si tu as fait de la peine à quelqu'un."),
        ("Give some water or crumbs to the birds.", "Donne un peu d'eau ou des miettes aux oiseaux."),
        ("Turn off a light or a tap that nobody needs.", "Éteins une lumière ou ferme un robinet qui ne sert pas."),
        ("Help fold the laundry.", "Aide à plier le linge."),
        ("Make a thank-you card for your teacher.", "Fabrique une carte pour dire merci à ta maîtresse ou ton maître."),
        ("Share your favourite game with someone.", "Partage ton jeu préféré avec quelqu'un."),
        ("Speak softly and stay calm all evening.", "Parle doucement et reste calme toute la soirée."),
        ("Help prepare a plate to share.", "Aide à préparer une assiette à partager."),
        ("Tell your parents three things you are thankful for.", "Dis à tes parents trois choses pour lesquelles tu dis merci."),
        ("Prepare a small surprise for Eid.", "Prépare une petite surprise pour l'Aïd."),
    ]

    static func deed(_ day: Int) -> String {
        let d = deeds[min(max(item(day).deed, 0), deeds.count - 1)]
        return tr(d.en, d.fr)
    }
}

extension FamilyState {
    func lit(_ day: Int, _ season: Season, _ child: String) -> Bool { track(child).lanterns[season.key(day)] != nil }

    /// Le nombre de lanternes allumées ce Ramadan.
    func litCount(_ season: Season, _ child: String) -> Int {
        let t = track(child)
        return (1...season.days).filter { t.lanterns[season.key($0)] != nil }.count
    }

    /// Les sept premières lanternes sont ouvertes à tous ; les suivantes avec l'abonnement Famille.
    func lanternOpen(_ day: Int) -> Bool { day <= Ramadan.freeLanterns || has(.ramadan) }

    /// Cette lanterne peut-elle s'allumer aujourd'hui ? Celle du jour et celles d'avant (rattrapage), jusqu'à la fin de l'Aïd.
    func canLight(_ day: Int, _ season: Season, _ now: Date, _ cal: Calendar = .current) -> Bool {
        guard day >= 1, day <= season.days, !settings.ramadanOff else { return false }
        switch Ramadan.phase(season, now, cal) {
        case .day(let today): return day <= today
        case .eid: return true
        case .before, .after: return false
        }
    }

    /// Les badges gagnés : 10 et 20 lanternes, le mois entier, et l'Aïd pour tous ceux qui ont allumé au moins une lanterne.
    func badges(_ season: Season, _ child: String, _ now: Date, _ cal: Calendar = .current) -> [Badge] {
        let n = litCount(season, child)
        var out: [Badge] = []
        if n >= 10 { out.append(.ten) }
        if n >= 20 { out.append(.twenty) }
        if n >= season.days { out.append(.whole) }
        switch Ramadan.phase(season, now, cal) {
        case .eid, .after: if n >= 1 { out.append(.eid) }
        case .before, .day: break
        }
        return out
    }

    /// Le parent règle le Ramadan d'après la lune : le premier jour et la durée valent pour cette année-là.
    mutating func setRamadan(start: DayKey?, days: Int?, year: Int, _ now: Date) {
        set({
            $0.ramadanStart = start
            $0.ramadanDays = days
            $0.ramadanYear = year
        }, now)
    }
}

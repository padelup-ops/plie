import Foundation

// La famille telle que l'appareil s'en souvient : les enfants, ce que chacun a écouté, répété, enregistré, les étoiles
// données par un parent, les lanternes allumées, les réglages. Tout est gardé sur l'appareil. Si un deuxième appareil
// est relié (Duo.swift), chacun publie sa copie et fusionne celle de l'autre : la fusion ne fait qu'ajouter (la date la
// plus récente gagne), donc deux appareils qui ont tout lu disent la même chose, quel que soit l'ordre.
// Ce fichier ne dépend que de Foundation : tout s'essaie sans iPhone (Tests/main.swift).

// MARK: - Les jours

/// Un jour du calendrier : « 2027-02-08 ».
typealias DayKey = String

enum Day {
    static func key(_ date: Date, _ cal: Calendar = .current) -> DayKey {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        let y = c.year ?? 0, m = c.month ?? 0, d = c.day ?? 0
        return "\(y)-\(m < 10 ? "0" : "")\(m)-\(d < 10 ? "0" : "")\(d)"
    }

    /// Midi de ce jour-là.
    static func date(_ key: DayKey, _ cal: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    /// Le nombre de jours de `a` à `b` (négatif si `b` est avant).
    static func gap(_ a: DayKey, _ b: DayKey, _ cal: Calendar = .current) -> Int? {
        guard let x = date(a, cal), let y = date(b, cal) else { return nil }
        return cal.dateComponents([.day], from: cal.startOfDay(for: x), to: cal.startOfDay(for: y)).day
    }

    static func shift(_ key: DayKey, by n: Int, _ cal: Calendar = .current) -> DayKey {
        guard let d = date(key, cal), let moved = cal.date(byAdding: .day, value: n, to: d) else { return key }
        return Self.key(moved, cal)
    }
}

/// La plus récente de deux dates, quand il y en a.
func later(_ a: Date?, _ b: Date?) -> Date? {
    guard let a else { return b }
    guard let b else { return a }
    return max(a, b)
}

/// La plus ancienne de deux dates, quand il y en a.
func earlier(_ a: Date?, _ b: Date?) -> Date? {
    guard let a else { return b }
    guard let b else { return a }
    return min(a, b)
}

extension KeyedDecodingContainer {
    /// Lecture tolérante : une valeur absente ou illisible prend sa valeur par défaut, pour que les données d'une
    /// version plus ancienne ou plus récente de l'appli se lisent toujours.
    func get<T: Decodable>(_ key: Key, _ fallback: T) -> T { (try? decodeIfPresent(T.self, forKey: key)) ?? fallback }
    func maybe<T: Decodable>(_ key: Key) -> T? { try? decodeIfPresent(T.self, forKey: key) }
}

/// L'écriture commune : dates en secondes, clés triées.
enum Wire {
    static func text<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func read<T: Decodable>(_ type: T.Type, _ text: String) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: Data(text.utf8))
    }
}

// MARK: - Les enfants

struct Child: Codable, Equatable, Identifiable {
    /// Un identifiant tiré au hasard : jamais un nom de compte.
    var id = ""
    /// Le prénom choisi par le parent.
    var name = ""
    var age = 7
    /// L'emblème et la couleur choisis (voir Theme.swift) : une lune, une étoile, une lanterne… jamais un visage.
    var emblem = 0
    var tint = 0
    var made = Date(timeIntervalSince1970: 0)
    var edited = Date(timeIntervalSince1970: 0)
    /// Retiré par le parent : la fiche reste pour que l'autre appareil l'apprenne.
    var removed: Date?

    static let nameLimit = 16
    static let ages = 4...12

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.get(.id, "")
        name = c.get(.name, "")
        age = c.get(.age, 7)
        emblem = c.get(.emblem, 0)
        tint = c.get(.tint, 0)
        made = c.get(.made, Date(timeIntervalSince1970: 0))
        edited = c.get(.edited, made)
        removed = c.maybe(.removed)
    }
}

// MARK: - La progression

/// Ce qui est arrivé à un verset, pour un enfant. Chaque date est la dernière fois.
struct VerseMark: Codable, Equatable {
    /// Écouté.
    var heard: Date?
    /// Répété mot à mot.
    var said: Date?
    /// Enregistré par l'enfant.
    var taped: Date?
    /// L'étoile du parent.
    var star: Date?
    /// « Encore une fois » : le parent demande de le refaire. Rien n'est perdu, le verset revient simplement.
    var again: Date?

    /// À refaire : demandé après le dernier enregistrement.
    var redo: Bool {
        guard let again else { return false }
        return again > (taped ?? .distantPast)
    }

    var done: Bool { taped != nil && !redo }

    var starred: Bool {
        guard let star else { return false }
        return star >= (again ?? .distantPast)
    }

    mutating func merge(_ o: VerseMark) {
        heard = later(heard, o.heard)
        said = later(said, o.said)
        taped = later(taped, o.taped)
        star = later(star, o.star)
        again = later(again, o.again)
    }
}

/// Le chemin d'un enfant.
struct Track: Codable, Equatable {
    /// Par verset (« 112:1 »).
    var verses: [String: VerseMark] = [:]
    /// Les secondes de pratique par jour.
    var days: [DayKey: Int] = [:]
    /// Les séances finies par jour.
    var feats: [DayKey: Int] = [:]
    /// Les lanternes allumées (« 1448:3 », « 1448:eid ») et quand.
    var lanterns: [String: Date] = [:]
    /// Quand chaque sourate a été commencée, puis finie, pour la première fois.
    var begun: [String: Date] = [:]
    var ended: [String: Date] = [:]
    /// Les révisions faites, par sourate.
    var reviews: [String: [Date]] = [:]
    /// Les jours où un parent a donné une étoile : les jours « ensemble ».
    var together: [DayKey: Date] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        verses = c.get(.verses, [:])
        days = c.get(.days, [:])
        feats = c.get(.feats, [:])
        lanterns = c.get(.lanterns, [:])
        begun = c.get(.begun, [:])
        ended = c.get(.ended, [:])
        reviews = c.get(.reviews, [:])
        together = c.get(.together, [:])
    }

    mutating func merge(_ o: Track) {
        for (key, mark) in o.verses { verses[key, default: VerseMark()].merge(mark) }
        for (day, seconds) in o.days { days[day] = max(days[day] ?? 0, seconds) }
        for (day, n) in o.feats { feats[day] = max(feats[day] ?? 0, n) }
        for (key, date) in o.lanterns { lanterns[key] = earlier(lanterns[key], date) }
        for (key, date) in o.begun { begun[key] = earlier(begun[key], date) }
        for (key, date) in o.ended { ended[key] = earlier(ended[key], date) }
        for (key, dates) in o.reviews {
            // La même révision vue des deux côtés ne compte qu'une fois : à la seconde près.
            var seen = Set((reviews[key] ?? []).map { Int($0.timeIntervalSince1970) })
            var all = reviews[key] ?? []
            for d in dates where seen.insert(Int(d.timeIntervalSince1970)).inserted { all.append(d) }
            reviews[key] = all.sorted()
        }
        for (day, date) in o.together { together[day] = earlier(together[day], date) }
    }

    /// Le nombre de versets qui ont leur étoile.
    var stars: Int { verses.values.filter { $0.starred }.count }
    /// Le nombre de jours où l'enfant a pratiqué.
    var practiceDays: Int { days.count }
}

/// Un morceau de sourate, celui d'une séance : les versets `from` à `to`.
struct Portion: Codable, Hashable {
    var surah: Int
    var from: Int
    var to: Int

    var keys: [String] { from > to ? [] : (from...to).map { "\(surah):\($0)" } }
    var count: Int { max(0, to - from + 1) }
}

/// Un enregistrement de l'enfant qui attend l'oreille d'un parent.
struct Clip: Codable, Equatable, Identifiable {
    var id = ""
    var child = ""
    var surah = 0
    var from = 0
    var to = 0
    var at = Date(timeIntervalSince1970: 0)
    var seconds = 0.0
    /// L'appareil qui a enregistré.
    var device = ""
    /// Une révision de sourate entière.
    var review = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.get(.id, "")
        child = c.get(.child, "")
        surah = c.get(.surah, 0)
        from = c.get(.from, 0)
        to = c.get(.to, 0)
        at = c.get(.at, Date(timeIntervalSince1970: 0))
        seconds = c.get(.seconds, 0)
        device = c.get(.device, "")
        review = c.get(.review, false)
    }

    var portion: Portion { Portion(surah: surah, from: from, to: to) }
    /// Le fichier audio, dans le dossier des enregistrements de l'appareil.
    var file: String { id + ".m4a" }
}

/// Un encouragement en un toucher : une image et une phrase choisies dans une liste, jamais de texte libre.
struct Cheer: Codable, Equatable, Identifiable {
    var id = ""
    /// Qui l'envoie (« Maman », « Papa », ou le prénom d'un enfant).
    var from = ""
    var device = ""
    /// L'enfant à qui il s'adresse ; vide : pour un parent.
    var to = ""
    var kind = 0
    var at = Date(timeIntervalSince1970: 0)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.get(.id, "")
        from = c.get(.from, "")
        device = c.get(.device, "")
        to = c.get(.to, "")
        kind = c.get(.kind, 0)
        at = c.get(.at, Date(timeIntervalSince1970: 0))
    }

    /// Les encouragements proposés : une image (SF Symbols) et une phrase.
    static let kinds: [(icon: String, en: String, fr: String)] = [
        ("star.fill", "Well done!", "Bravo !"),
        ("heart.fill", "I'm proud of you", "Je suis fier de toi"),
        ("sparkles", "Keep going!", "Continue comme ça !"),
        ("moon.stars.fill", "Beautiful recitation", "Belle récitation"),
    ]

    var icon: String { Self.kinds[min(max(kind, 0), Self.kinds.count - 1)].icon }
    var text: String {
        let k = Self.kinds[min(max(kind, 0), Self.kinds.count - 1)]
        return tr(k.en, k.fr)
    }
}

// MARK: - Les réglages du parent

/// Les réglages que les appareils de la famille partagent : le dernier modifié gagne.
struct Settings: Codable, Equatable {
    /// Le premier jour du Ramadan réglé par le parent d'après l'observation de la lune ; nil : le calendrier calculé.
    var ramadanStart: DayKey?
    /// 29 ou 30 jours ; nil : 30.
    var ramadanDays: Int?
    /// L'année de l'hégire pour laquelle ces deux réglages valent : l'année suivante repart du calendrier calculé.
    var ramadanYear: Int?
    /// Le calendrier du Ramadan masqué.
    var ramadanOff = false
    /// La durée d'une séance par jour, en minutes ; 0 : sans limite.
    var sessionMinutes = 10
    /// Une sourate par semaine (conseillé) ; sinon l'enfant avance à son rythme.
    var weekly = true
    /// L'étoile demande la question réservée aux parents (sinon un appui long suffit).
    var gateStar = false
    var at = Date(timeIntervalSince1970: 0)

    static let sessionChoices = [5, 10, 15, 20, 0]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ramadanStart = c.maybe(.ramadanStart)
        ramadanDays = c.maybe(.ramadanDays)
        ramadanYear = c.maybe(.ramadanYear)
        ramadanOff = c.get(.ramadanOff, false)
        sessionMinutes = c.get(.sessionMinutes, 10)
        weekly = c.get(.weekly, true)
        gateStar = c.get(.gateStar, false)
        at = c.get(.at, Date(timeIntervalSince1970: 0))
    }
}

// MARK: - Ce que chaque appareil publie

/// La copie de la famille qu'un appareil publie pour les autres (dans l'iCloud de la famille).
struct Snapshot: Codable, Equatable {
    var device = ""
    /// Qui accompagne sur cet appareil : « Maman », « Papa »…
    var companion = ""
    var children: [Child] = []
    var tracks: [String: Track] = [:]
    var settings = Settings()
    /// Les enregistrements déjà écoutés (étoile ou « encore une fois ») : les autres appareils les retirent.
    var settled: [String: Date] = [:]
    var cheers: [Cheer] = []
    /// L'abonnement Famille est actif sur cet appareil : il vaut pour toute la famille reliée.
    var plus = false
    var at = Date(timeIntervalSince1970: 0)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        device = c.get(.device, "")
        companion = c.get(.companion, "")
        children = c.get(.children, [])
        tracks = c.get(.tracks, [:])
        settings = c.get(.settings, Settings())
        settled = c.get(.settled, [:])
        cheers = c.get(.cheers, [])
        plus = c.get(.plus, false)
        at = c.get(.at, Date(timeIntervalSince1970: 0))
    }

    var text: String? { Wire.text(self) }

    init?(text: String) {
        guard let s = Wire.read(Snapshot.self, text), !s.device.isEmpty else { return nil }
        self = s
    }

    /// Ce qui change quand il se passe quelque chose : l'heure d'envoi seule n'oblige pas à republier.
    var signature: Snapshot {
        var s = self
        s.at = Date(timeIntervalSince1970: 0)
        return s
    }
}

/// Ce qui vient d'arriver d'un autre appareil de la famille.
enum FamilyNews: Equatable {
    /// Un encouragement.
    case cheer(Cheer)
    /// Un parent a donné une étoile à distance.
    case star(child: String, surah: Int)
    /// Un enregistrement attend d'être écouté.
    case clip(child: String)
    /// Un appareil vient de rejoindre la famille.
    case joined(String)
}

// MARK: - La famille sur cet appareil

struct FamilyState: Codable, Equatable {
    var onboarded = false
    /// L'identifiant de cet appareil, tiré au hasard.
    var device = ""
    /// Qui accompagne l'enfant sur cet appareil.
    var companion = ""
    var lang: Lang?
    /// Tous les enfants, y compris ceux retirés (pour que l'autre appareil l'apprenne).
    var children: [Child] = []
    /// L'enfant à l'écran.
    var current: String?
    var tracks: [String: Track] = [:]
    var settings = Settings()
    /// Les enregistrements qui attendent un parent.
    var pending: [Clip] = []
    var settled: [String: Date] = [:]
    var cheers: [Cheer] = []
    /// Les encouragements déjà montrés sur cet appareil.
    var cheersSeen: [String] = []
    /// L'abonnement Famille, d'après l'App Store, sur cet appareil.
    var plus = false
    /// Un autre appareil de la famille reliée est abonné : vu à cette date.
    var plusShared: Date?
    /// Le lien familial par iCloud, s'il y en a un.
    var duo: DuoLink?
    /// Les consignes dites à voix haute.
    var sounds = true
    /// Les bruitages (un appui, l'étoile, la lanterne).
    var effects = true
    /// Le rappel du jour, en minutes depuis minuit ; nil : pas de rappel.
    var reminder: Int?
    /// Les minutes en plus accordées par un parent (« enfant|jour » → secondes).
    var extra: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = c.get(.onboarded, false)
        device = c.get(.device, "")
        companion = c.get(.companion, "")
        lang = c.maybe(.lang)
        children = c.get(.children, [])
        current = c.maybe(.current)
        tracks = c.get(.tracks, [:])
        settings = c.get(.settings, Settings())
        pending = c.get(.pending, [])
        settled = c.get(.settled, [:])
        cheers = c.get(.cheers, [])
        cheersSeen = c.get(.cheersSeen, [])
        plus = c.get(.plus, false)
        plusShared = c.maybe(.plusShared)
        duo = c.maybe(.duo)
        sounds = c.get(.sounds, true)
        effects = c.get(.effects, true)
        reminder = c.maybe(.reminder)
        extra = c.get(.extra, [:])
    }
}

extension FamilyState {
    /// Jusqu'à quatre enfants avec l'abonnement Famille, un seul sinon.
    static let childLimit = 4
    /// Un abonnement vu chez un autre appareil vaut tant qu'il a été confirmé récemment.
    static let sharedPlusLife: TimeInterval = 3 * 86_400

    // MARK: Les enfants

    /// Les enfants, du premier ajouté au dernier.
    var kids: [Child] {
        children.filter { $0.removed == nil }.sorted { ($0.made, $0.id) < ($1.made, $1.id) }
    }

    /// L'enfant à l'écran.
    var child: Child? { kids.first { $0.id == current } ?? kids.first }

    func kid(_ id: String) -> Child? { kids.first { $0.id == id } }

    func track(_ child: String) -> Track { tracks[child] ?? Track() }

    var maxKids: Int { has(.children) ? Self.childLimit : 1 }
    var canAddChild: Bool { kids.count < maxKids }

    static func clean(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Child.nameLimit))
    }

    @discardableResult
    mutating func addChild(name: String, age: Int, emblem: Int, tint: Int, id: String = UUID().uuidString, _ now: Date) -> Child? {
        let clean = Self.clean(name)
        guard !clean.isEmpty, canAddChild else { return nil }
        var c = Child()
        c.id = id
        c.name = clean
        c.age = min(max(age, Child.ages.lowerBound), Child.ages.upperBound)
        c.emblem = emblem
        c.tint = tint
        c.made = now
        c.edited = now
        children.append(c)
        if current == nil || kid(current ?? "") == nil { current = c.id }
        return c
    }

    mutating func editChild(_ id: String, name: String, age: Int, emblem: Int, tint: Int, _ now: Date) {
        guard let i = children.firstIndex(where: { $0.id == id && $0.removed == nil }) else { return }
        let clean = Self.clean(name)
        if !clean.isEmpty { children[i].name = clean }
        children[i].age = min(max(age, Child.ages.lowerBound), Child.ages.upperBound)
        children[i].emblem = emblem
        children[i].tint = tint
        children[i].edited = now
    }

    /// Retire un enfant : ses enregistrements en attente partent avec lui. Rend leurs fichiers, à effacer.
    @discardableResult
    mutating func removeChild(_ id: String, _ now: Date) -> [Clip] {
        guard let i = children.firstIndex(where: { $0.id == id && $0.removed == nil }) else { return [] }
        children[i].removed = now
        children[i].edited = now
        tracks[id] = nil
        let gone = pending.filter { $0.child == id }
        for clip in gone { settled[clip.id] = now }
        pending.removeAll { $0.child == id }
        if current == id { current = kids.first?.id }
        return gone
    }

    // MARK: La séance

    private mutating func edit(_ child: String, _ change: (inout Track) -> Void) {
        guard kid(child) != nil else { return }
        var t = tracks[child] ?? Track()
        change(&t)
        tracks[child] = t
    }

    private static func surah(of verse: String) -> String { String(verse.prefix { $0 != ":" }) }

    /// Le verset vient d'être écouté.
    mutating func heard(_ verse: String, child: String, _ now: Date) {
        edit(child) {
            $0.verses[verse, default: VerseMark()].heard = now
            let s = Self.surah(of: verse)
            $0.begun[s] = earlier($0.begun[s], now)
        }
    }

    /// Le verset vient d'être répété mot à mot.
    mutating func said(_ verse: String, child: String, _ now: Date) {
        edit(child) { $0.verses[verse, default: VerseMark()].said = now }
    }

    /// Du temps de pratique en plus aujourd'hui.
    mutating func practiced(_ seconds: Int, child: String, _ now: Date, _ cal: Calendar = .current) {
        guard seconds > 0 else { return }
        let day = Day.key(now, cal)
        edit(child) { $0.days[day] = ($0.days[day] ?? 0) + seconds }
    }

    /// L'enfant vient de s'enregistrer : les versets sont faits, la séance compte, et l'enregistrement attend un parent.
    /// `verses` est le nombre de versets de la sourate : quand tous sont faits, la sourate est finie.
    /// Rend les enregistrements plus anciens du même morceau, que celui-ci remplace (leurs fichiers sont à effacer).
    @discardableResult
    mutating func tape(_ clip: Clip, verses: Int, lantern: String? = nil, _ now: Date, _ cal: Calendar = .current) -> [Clip] {
        guard kid(clip.child) != nil else { return [] }
        let day = Day.key(now, cal), s = String(clip.surah)
        edit(clip.child) { t in
            for key in clip.portion.keys { t.verses[key, default: VerseMark()].taped = now }
            t.begun[s] = earlier(t.begun[s], now)
            t.days[day] = t.days[day] ?? 0
            t.feats[day] = (t.feats[day] ?? 0) + 1
            if let lantern { t.lanterns[lantern] = earlier(t.lanterns[lantern], now) }
            if clip.review {
                t.reviews[s] = ((t.reviews[s] ?? []) + [now]).sorted()
            }
            if verses > 0, (1...verses).allSatisfy({ t.verses["\(clip.surah):\($0)"]?.done ?? false }) {
                t.ended[s] = earlier(t.ended[s], now)
            }
        }
        let replaced = pending.filter { $0.child == clip.child && $0.portion == clip.portion }
        for old in replaced { settled[old.id] = now }
        pending.removeAll { $0.child == clip.child && $0.portion == clip.portion }
        pending.append(clip)
        return replaced
    }

    /// Une révision récitée sans enregistrement.
    mutating func reviewed(_ surah: Int, child: String, lantern: String? = nil, _ now: Date, _ cal: Calendar = .current) {
        let day = Day.key(now, cal), s = String(surah)
        edit(child) { t in
            t.reviews[s] = ((t.reviews[s] ?? []) + [now]).sorted()
            t.days[day] = t.days[day] ?? 0
            t.feats[day] = (t.feats[day] ?? 0) + 1
            if let lantern { t.lanterns[lantern] = earlier(t.lanterns[lantern], now) }
        }
    }

    /// Le parent donne l'étoile : les versets sont validés et le jour compte « ensemble ». Rend l'enregistrement réglé.
    @discardableResult
    mutating func star(_ clipID: String, _ now: Date, _ cal: Calendar = .current) -> Clip? {
        guard let clip = pending.first(where: { $0.id == clipID }) else { return nil }
        star(clip.portion, child: clip.child, now, cal)
        settle(clip, now)
        return clip
    }

    /// L'étoile donnée sans enregistrement sous la main (le parent a écouté en direct).
    mutating func star(_ portion: Portion, child: String, _ now: Date, _ cal: Calendar = .current) {
        let day = Day.key(now, cal)
        edit(child) { t in
            for key in portion.keys { t.verses[key, default: VerseMark()].star = now }
            t.together[day] = earlier(t.together[day], now)
        }
    }

    /// « Encore une fois » : le morceau revient, sans reproche. Rend l'enregistrement réglé.
    @discardableResult
    mutating func again(_ clipID: String, _ now: Date) -> Clip? {
        guard let clip = pending.first(where: { $0.id == clipID }) else { return nil }
        edit(clip.child) { t in
            for key in clip.portion.keys { t.verses[key, default: VerseMark()].again = now }
        }
        settle(clip, now)
        return clip
    }

    private mutating func settle(_ clip: Clip, _ now: Date) {
        pending.removeAll { $0.id == clip.id }
        settled[clip.id] = now
    }

    /// Un enregistrement arrive d'un autre appareil de la famille. Faux s'il est déjà là ou déjà réglé.
    mutating func receive(_ clip: Clip) -> Bool {
        guard !clip.id.isEmpty, settled[clip.id] == nil, kid(clip.child) != nil, !pending.contains(where: { $0.id == clip.id }) else { return false }
        pending.append(clip)
        pending.sort { $0.at < $1.at }
        return true
    }

    /// Les enregistrements qui attendent, du plus ancien au plus récent.
    func waiting(for child: String? = nil) -> [Clip] {
        pending.filter { child == nil || $0.child == child }.sorted { $0.at < $1.at }
    }

    // MARK: Le temps d'écran

    func secondsToday(_ child: String, _ now: Date, _ cal: Calendar = .current) -> Int {
        track(child).days[Day.key(now, cal)] ?? 0
    }

    /// Les secondes de séance qui restent aujourd'hui ; nil : pas de limite.
    func timeLeft(_ child: String, _ now: Date, _ cal: Calendar = .current) -> Int? {
        guard settings.sessionMinutes > 0 else { return nil }
        let granted = extra[child + "|" + Day.key(now, cal)] ?? 0
        return max(0, settings.sessionMinutes * 60 + granted - secondsToday(child, now, cal))
    }

    /// Un parent accorde quelques minutes de plus aujourd'hui.
    mutating func grant(minutes: Int, child: String, _ now: Date, _ cal: Calendar = .current) {
        let today = Day.key(now, cal), key = child + "|" + today
        // Les jours passés ne servent plus.
        extra = extra.filter { $0.key.hasSuffix("|" + today) }
        extra[key] = (extra[key] ?? 0) + minutes * 60
    }

    mutating func set(_ change: (inout Settings) -> Void, _ now: Date) {
        var s = settings
        change(&s)
        guard s != settings else { return }
        s.at = now
        settings = s
    }

    // MARK: Les encouragements

    static let cheerPause: TimeInterval = 20
    private static let cheersKept = 30

    /// Un encouragement : de `from` (« Maman », ou un prénom) vers un enfant, ou vers les parents si `to` est vide.
    @discardableResult
    mutating func cheer(kind: Int, from: String, to: String, _ now: Date) -> Cheer? {
        guard canCheer(to: to, now) else { return nil }
        var c = Cheer()
        c.id = UUID().uuidString
        c.from = from
        c.device = device
        c.to = to
        c.kind = kind
        c.at = now
        cheers.append(c)
        trimCheers()
        return c
    }

    /// Pas deux encouragements coup sur coup vers la même personne.
    func canCheer(to: String, _ now: Date) -> Bool {
        guard let last = cheers.filter({ $0.device == device && $0.to == to }).map(\.at).max() else { return true }
        return now.timeIntervalSince(last) >= Self.cheerPause
    }

    private mutating func trimCheers() {
        cheers.sort { ($0.at, $0.id) < ($1.at, $1.id) }
        if cheers.count > Self.cheersKept { cheers.removeFirst(cheers.count - Self.cheersKept) }
        let kept = Set(cheers.map(\.id))
        cheersSeen.removeAll { !kept.contains($0) }
    }

    /// Les encouragements pas encore montrés à cet enfant (ou aux parents, si `to` est vide), venus d'ailleurs
    /// ou laissés par un parent sur ce même appareil.
    func freshCheers(to: String, _ now: Date) -> [Cheer] {
        cheers.filter { $0.to == to && !cheersSeen.contains($0.id) && now.timeIntervalSince($0.at) < 7 * 86_400 }
    }

    mutating func sawCheers(_ ids: [String]) {
        for id in ids where !cheersSeen.contains(id) { cheersSeen.append(id) }
    }

    // MARK: Entre les appareils de la famille

    /// Ma copie pour les autres appareils.
    func snapshot(_ now: Date) -> Snapshot {
        var s = Snapshot()
        s.device = device
        s.companion = companion
        s.children = children
        s.tracks = tracks
        s.settings = settings
        s.settled = settled
        s.cheers = cheers
        s.plus = plus
        s.at = now
        return s
    }

    /// Fusionne la copie d'un autre appareil et dit ce qui est nouveau. Fusionner deux fois la même copie ne change rien.
    @discardableResult
    mutating func absorb(_ s: Snapshot, _ now: Date) -> [FamilyNews] {
        guard !s.device.isEmpty, s.device != device else { return [] }
        var news: [FamilyNews] = []

        // Les enfants : la fiche modifiée le plus récemment gagne ; un enfant retiré le reste.
        for theirs in s.children where !theirs.id.isEmpty {
            if let i = children.firstIndex(where: { $0.id == theirs.id }) {
                if theirs.edited > children[i].edited { children[i] = theirs }
            } else {
                children.append(theirs)
            }
        }
        let alive = Set(kids.map(\.id))

        // La progression : chaque date la plus récente gagne. Une étoile qui arrive s'annonce.
        for (id, theirs) in s.tracks where alive.contains(id) {
            let before = tracks[id] ?? Track()
            var merged = before
            merged.merge(theirs)
            if merged != before {
                tracks[id] = merged
                var surahs: [Int] = []
                for (key, mark) in merged.verses where mark.starred && !(before.verses[key]?.starred ?? false) {
                    // Seule une étoile récente s'annonce : ce qui remonte d'une longue absence se lit sur le parcours.
                    guard let star = mark.star, now.timeIntervalSince(star) < 86_400 else { continue }
                    if let n = Int(Self.surah(of: key)), !surahs.contains(n) { surahs.append(n) }
                }
                for n in surahs.sorted() { news.append(.star(child: id, surah: n)) }
            }
        }
        for id in tracks.keys where !alive.contains(id) { tracks[id] = nil }

        if s.settings.at > settings.at { settings = s.settings }

        // Les enregistrements déjà écoutés ailleurs n'attendent plus ici.
        for (id, date) in s.settled { settled[id] = later(settled[id], date) }
        pending.removeAll { settled[$0.id] != nil || !alive.contains($0.child) }
        settled = settled.filter { now.timeIntervalSince($0.value) < 60 * 86_400 }

        // Les encouragements.
        let known = Set(cheers.map(\.id))
        for var c in s.cheers where !c.id.isEmpty && !known.contains(c.id) {
            c.from = Self.clean(c.from)
            cheers.append(c)
            if c.device != device, now.timeIntervalSince(c.at) < 86_400, c.to.isEmpty || alive.contains(c.to) { news.append(.cheer(c)) }
        }
        trimCheers()

        if s.plus { plusShared = later(plusShared, s.at) }
        if let id = current, !alive.contains(id) { current = kids.first?.id }
        if current == nil { current = kids.first?.id }
        return news
    }

    /// Un abonnement vu chez un autre appareil ne vaut que s'il a été confirmé récemment, et tant que le lien existe.
    mutating func expireSharedPlus(_ now: Date) {
        guard let seen = plusShared else { return }
        if duo == nil || now.timeIntervalSince(seen) >= Self.sharedPlusLife { plusShared = nil }
    }
}

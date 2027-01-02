import Foundation

// MARK: - Le duo
//
// Deux personnes liées par un lien d'invitation. Chacune publie une petite fiche (sa série, son argent, son dernier
// écart, ses encouragements) et lit celle de l'autre. Les fiches vivent dans iCloud, dans une zone privée que l'hôte
// partage avec son partenaire : personne d'autre ne les lit, pas même l'éditeur de l'appli.
// Ce fichier ne dépend que de Foundation : ce qu'on publie, ce qu'on comprend de la fiche reçue et ce qui mérite
// d'être annoncé s'essaient sans iPhone (Tests/main.swift). La liaison iCloud est dans PouchPact/DuoCloud.swift.

enum DuoRole: String, Codable, CaseIterable {
    /// Celui qui a créé l'invitation : la zone iCloud est chez lui.
    case host
    /// Celui qui l'a acceptée.
    case guest
    var other: DuoRole { self == .host ? .guest : .host }
}

/// Où vit le duo dans iCloud : une zone de l'hôte. Chez l'invité, `owner` est l'identifiant iCloud de l'hôte.
struct DuoSeat: Codable, Equatable {
    var zone: String
    var owner: String
}

/// La fiche qu'un partenaire publie : juste de quoi montrer sa série et son argent chez l'autre.
struct DuoCard: Codable, Equatable {
    /// Qui écrit : un identifiant tiré au hasard pour ce duo, jamais un nom de compte.
    var id = ""
    /// Le prénom choisi, vide s'il n'en a pas donné.
    var name = ""
    var mode = QuitMode.coldTurkey
    var start = Date(timeIntervalSince1970: 0)
    /// Depuis quand sans sachet.
    var freeSince = Date(timeIntervalSince1970: 0)
    /// L'argent mis de côté à l'heure de l'envoi, et ce qui s'y ajoute par jour : l'autre le voit monter en direct.
    var saved = 0.0
    var perDay = 0.0
    var goalName = ""
    var goalAmount = 0.0
    var goalBase = 0.0
    /// Les sachets déclarés depuis le départ.
    var used = 0
    /// Aujourd'hui (le jour de `at`) : les sachets pris et la limite du plan, 0 en arrêt net.
    var usedToday = 0
    var limitToday = 0
    var cravings = 0
    var lastCraving: Date?
    var lastSlip: Date?
    /// Les encouragements envoyés à l'autre : combien, et le dernier.
    var nudges = 0
    var lastNudge: Date?
    /// L'heure de l'envoi.
    var at = Date(timeIntervalSince1970: 0)

    init() {}

    /// Lecture tolérante : la fiche d'une version plus ancienne ou plus récente de l'appli se lit toujours.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        mode = (try? c.decodeIfPresent(QuitMode.self, forKey: .mode)) ?? .coldTurkey
        start = try c.decodeIfPresent(Date.self, forKey: .start) ?? Date(timeIntervalSince1970: 0)
        freeSince = try c.decodeIfPresent(Date.self, forKey: .freeSince) ?? start
        saved = try c.decodeIfPresent(Double.self, forKey: .saved) ?? 0
        perDay = try c.decodeIfPresent(Double.self, forKey: .perDay) ?? 0
        goalName = try c.decodeIfPresent(String.self, forKey: .goalName) ?? ""
        goalAmount = try c.decodeIfPresent(Double.self, forKey: .goalAmount) ?? 0
        goalBase = try c.decodeIfPresent(Double.self, forKey: .goalBase) ?? 0
        used = try c.decodeIfPresent(Int.self, forKey: .used) ?? 0
        usedToday = try c.decodeIfPresent(Int.self, forKey: .usedToday) ?? 0
        limitToday = try c.decodeIfPresent(Int.self, forKey: .limitToday) ?? 0
        cravings = try c.decodeIfPresent(Int.self, forKey: .cravings) ?? 0
        lastCraving = try c.decodeIfPresent(Date.self, forKey: .lastCraving)
        lastSlip = try c.decodeIfPresent(Date.self, forKey: .lastSlip)
        nudges = try c.decodeIfPresent(Int.self, forKey: .nudges) ?? 0
        lastNudge = try c.decodeIfPresent(Date.self, forKey: .lastNudge)
        at = try c.decodeIfPresent(Date.self, forKey: .at) ?? start
    }
}

extension DuoCard {
    /// La fiche telle qu'elle est écrite dans iCloud : un petit texte JSON.
    var text: String? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    init?(text: String) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let card = try? decoder.decode(DuoCard.self, from: Data(text.utf8)), !card.id.isEmpty else { return nil }
        self = card
    }

    /// Le nom à afficher.
    var displayName: String { name.isEmpty ? "Your partner" : name }

    /// L'argent mis de côté maintenant : celui de la fiche, plus ce qui s'est ajouté depuis l'envoi.
    func savedNow(_ now: Date) -> Double {
        max(0, saved + perDay * max(0, now.timeIntervalSince(at)) / 86_400)
    }

    func goalSaved(_ now: Date) -> Double { max(0, savedNow(now) - goalBase) }

    func goalProgress(_ now: Date) -> Double {
        goalAmount > 0 ? min(1, goalSaved(now) / goalAmount) : 0
    }

    func pouchFreeSeconds(_ now: Date) -> TimeInterval { max(0, now.timeIntervalSince(freeSince)) }

    /// Dans le plan aujourd'hui. Une fiche d'hier ne dit rien d'aujourd'hui : pas de sachet connu, donc dans le plan.
    func onPlanToday(_ now: Date, _ cal: Calendar = .current) -> Bool {
        !cal.isDate(at, inSameDayAs: now) || usedToday <= limitToday
    }

    /// La dernière nouvelle en une ligne : un écart ou une envie surmontée dans les 24 heures, sinon le jour en cours.
    func headline(_ now: Date, _ cal: Calendar = .current) -> String {
        let slip = lastSlip.map { now.timeIntervalSince($0) } ?? .infinity
        let craving = lastCraving.map { now.timeIntervalSince($0) } ?? .infinity
        if slip >= 0, slip < 86_400, slip <= craving { return "Slipped \(PactFormat.ago(slip))" }
        if craving >= 0, craving < 86_400 { return "Beat a craving \(PactFormat.ago(craving))" }
        let today = cal.isDate(at, inSameDayAs: now)
        if mode == .taper, today, limitToday > 0 { return "\(usedToday) of \(limitToday) today" }
        return onPlanToday(now, cal) ? "On plan today" : "Over plan today"
    }

    /// Ce qui change quand il se passe quelque chose. Deux fiches égales là-dessus disent la même chose :
    /// l'heure d'envoi et l'argent, qui monte tout seul, n'obligent pas à renvoyer la fiche.
    var signature: DuoCard {
        var c = self
        c.at = Date(timeIntervalSince1970: 0)
        c.saved = 0
        return c
    }
}

/// Le duo tel que l'appareil s'en souvient.
struct DuoLink: Codable, Equatable {
    var role: DuoRole
    var seat: DuoSeat
    /// Le lien d'invitation : chez l'hôte celui à envoyer, chez l'invité celui qu'il a ouvert.
    var invite: String
    var since: Date
    /// Mon identifiant dans ce duo, tiré au hasard.
    var me: String
    /// La dernière fiche reçue du partenaire, gardée pour l'afficher sans réseau.
    var partner: DuoCard?
    /// Le partenaire est parti : l'hôte attend de nouveau quelqu'un.
    var partnerLeft = false
    /// Mes encouragements.
    var nudgesSent = 0
    var lastNudgeSent: Date?
    /// Combien d'encouragements du partenaire j'ai déjà vus.
    var nudgesSeen = 0
}

/// Ce que les deux fiches lues dans iCloud disent de ma place dans le duo.
enum DuoVerdict: Equatable {
    case fine
    /// Quelqu'un d'autre a rejoint avec le même lien : il a pris la place de l'invité.
    case replaced
    /// L'hôte a fermé le duo.
    case ended
}

extension DuoLink {
    func verdict(mine: DuoCard?, theirs: DuoCard?) -> DuoVerdict {
        guard role == .guest else { return .fine }
        if let mine, mine.id != me { return .replaced }
        return theirs == nil ? .ended : .fine
    }
}

/// Ce qui vient d'arriver du partenaire.
enum DuoNews: Equatable {
    case joined(String)
    case nudged(String)
    case slipped(String)
    case beatCraving(String)
    case left(String)

    var title: String {
        switch self {
        case .joined(let name): return "\(name) joined your pact"
        case .nudged(let name): return "\(name) sent you a nudge"
        case .slipped(let name): return "\(name) logged a slip"
        case .beatCraving(let name): return "\(name) beat a craving"
        case .left(let name): return "\(name) left the pact"
        }
    }

    var detail: String {
        switch self {
        case .joined: return "You now see each other's streak and savings."
        case .nudged: return "Keep going. Your pouch is filling up."
        case .slipped: return "A nudge might help right now."
        case .beatCraving: return "One more craving down."
        case .left: return "Your invite link still works for a new partner."
        }
    }

    /// Mérite une notification quand l'appli n'est pas à l'écran.
    var rings: Bool {
        switch self {
        case .joined, .nudged, .slipped: return true
        case .beatCraving, .left: return false
        }
    }
}

extension PactState {
    /// Le dernier écart : en arrêt net tout sachet déclaré ; en réduction, le sachet qui fait dépasser la limite du jour.
    func lastSlip(_ cal: Calendar = .current) -> Date? {
        var perDay: [String: Int] = [:]
        var last: Date?
        for e in events.sorted(by: { $0.t < $1.t }) {
            let key = Self.dayKey(e.t, cal)
            let total = (perDay[key] ?? 0) + e.n
            perDay[key] = total
            if total > limit(on: e.t, cal) { last = e.t }
        }
        return last
    }

    /// Ma fiche pour mon partenaire. nil sans duo ou avant le départ.
    func card(_ now: Date, _ cal: Calendar = .current) -> DuoCard? {
        guard let duo, let start else { return nil }
        var c = DuoCard()
        c.id = duo.me
        c.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.nameLimit))
        c.mode = mode
        c.start = start
        c.freeSince = pouchFreeSince ?? start
        c.saved = saved(now)
        c.perDay = dailySpend
        c.goalName = goalName
        c.goalAmount = goalAmount
        c.goalBase = goalBase
        c.used = totalUsed
        c.usedToday = used(on: now, cal)
        c.limitToday = limit(on: now, cal)
        c.cravings = cravings.count
        c.lastCraving = cravings.last
        c.lastSlip = lastSlip(cal)
        c.nudges = duo.nudgesSent
        c.lastNudge = duo.lastNudgeSent
        c.at = now
        return c
    }

    /// Range la fiche du partenaire qui vient d'être lue (nil : il n'y en a pas) et dit ce qui est nouveau.
    /// Une fiche identique à la précédente ne change rien.
    @discardableResult
    mutating func receive(partner card: DuoCard?, _ now: Date) -> [DuoNews] {
        guard var d = duo else { return [] }
        var news: [DuoNews] = []
        if let card {
            guard card.id != d.me else { return [] }
            let name = card.displayName
            if let old = d.partner, old.id == card.id {
                // Seul le récent s'annonce : ce qui remonte d'une longue absence se lit sur la fiche, sans bandeau.
                func fresh(_ t: Date?) -> Bool { t.map { now.timeIntervalSince($0) < 86_400 } ?? false }
                if card.nudges > d.nudgesSeen, fresh(card.lastNudge) { news.append(.nudged(name)) }
                if let slip = card.lastSlip, slip > (old.lastSlip ?? .distantPast), fresh(slip) { news.append(.slipped(name)) }
                if card.cravings > old.cravings, fresh(card.lastCraving) { news.append(.beatCraving(name)) }
            } else if d.role == .host {
                // Un partenaire tout neuf : rien de ce qu'il a fait avant n'est une nouvelle.
                news.append(.joined(name))
            }
            d.nudgesSeen = card.nudges
            d.partner = card
            d.partnerLeft = false
        } else if let old = d.partner {
            news.append(.left(old.displayName))
            d.partner = nil
            d.partnerLeft = true
        }
        duo = d
        return news
    }

    /// Un encouragement : il part avec ma prochaine fiche.
    mutating func nudge(_ now: Date) {
        guard duo?.partner != nil else { return }
        duo?.nudgesSent += 1
        duo?.lastNudgeSent = now
    }

    /// Pas deux encouragements coup sur coup.
    func canNudge(_ now: Date) -> Bool {
        guard let duo, duo.partner != nil else { return false }
        return duo.lastNudgeSent.map { now.timeIntervalSince($0) >= Self.nudgePause } ?? true
    }

    static let nudgePause: TimeInterval = 30
    static let nameLimit = 24
}

// MARK: - Le lien d'invitation

enum DuoInvite {
    /// Les liens de partage d'iCloud commencent tous ainsi.
    static let prefix = "https://www.icloud.com/share/"
    private static let marker = "icloud.com/share/"
    private static let tokenCharacters = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")

    /// Le lien d'invitation trouvé dans un texte collé : le message entier, le lien seul, ou seulement son code.
    static func url(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: marker, options: .caseInsensitive) {
            let rest = trimmed[range.upperBound...]
            let token = String(rest.prefix { tokenCharacters.contains($0) })
            guard token.count >= 10 else { return nil }
            // Après le code, iCloud ajoute « #titre » : on le garde s'il est là.
            var link = prefix + token
            let after = rest.dropFirst(token.count)
            if after.first == "#" {
                let title = after.dropFirst().prefix { tokenCharacters.contains($0) || $0 == "%" }
                if !title.isEmpty { link += "#" + title }
            }
            return URL(string: link)
        }
        guard trimmed.count >= 16, trimmed.allSatisfy({ tokenCharacters.contains($0) }) else { return nil }
        return URL(string: prefix + trimmed)
    }

    /// Le lien en court, pour l'écran : « icloud.com/share/0d3f…9QkA ».
    static func short(_ link: String) -> String {
        guard let range = link.range(of: marker, options: .caseInsensitive) else { return link }
        let token = String(link[range.upperBound...].prefix { tokenCharacters.contains($0) })
        guard token.count > 12 else { return marker + token }
        return marker + token.prefix(5) + "…" + token.suffix(4)
    }
}

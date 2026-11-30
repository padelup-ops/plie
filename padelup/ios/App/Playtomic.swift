import CoreLocation
import Foundation
import Security

// Trousseau iOS (jeton PadelUp). Aucun mot de passe de plateforme n'est jamais demandé ni enregistré : la connexion
// Playtomic se fait sur leur propre site, dans l'app, et seule leur session (cookies) reste sur l'iPhone.
enum Keychain {
    static func set(_ data: Data?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.padelup.neo",
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let data else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.padelup.neo",
                                    kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func setCodable<T: Encodable>(_ value: T?, for key: String) {
        set(value.flatMap { try? JSONEncoder().encode($0) }, for: key)
    }

    static func getCodable<T: Decodable>(_ type: T.Type, for key: String) -> T? {
        get(key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}

enum PlaytomicError: LocalizedError {
    case unavailable(String), blockedByPlaytomic, blockedByAnybuddy

    var errorDescription: String? {
        switch self {
        case .unavailable(let m): return m
        case .blockedByPlaytomic:
            return "Playtomic limite les requêtes depuis ce réseau. Je m'arrête et je réessaierai plus tard."
        case .blockedByAnybuddy:
            return "Anybuddy refuse la lecture des créneaux pour l'instant. Je m'arrête et je réessaierai plus tard."
        }
    }
}

enum PlaytomicPrice {
    /// « 36 EUR », « 36,00 € » ou un nombre.
    static func parse(_ value: Any?) -> (Double?, String) {
        if let n = value as? NSNumber { return (n.doubleValue, "EUR") }
        guard let s = value as? String else { return (nil, "EUR") }
        var amount: Double? = nil
        var currency = "EUR"
        for part in s.replacingOccurrences(of: "€", with: " EUR").replacingOccurrences(of: ",", with: ".").split(separator: " ") {
            if let d = Double(part) { amount = d } else if part.count == 3, part.allSatisfy(\.isLetter) { currency = part.uppercased() }
        }
        return (amount, currency)
    }
}

// Anybuddy : la session du joueur vit dans la vue web de l'app (connexion sur leur site, voir ProviderWeb.swift).
// Créneaux : l'appel public que fait la page du club elle-même (/api/v1/availabilities), lu depuis l'iPhone du joueur,
// sur une semaine d'un coup. Refus (403, 429) ou vérification anti-robot : on s'arrête, jamais de contournement.
enum AnybuddyAPI {
    static func slug(from text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = t.range(of: "/club/") {
            let rest = t[r.upperBound...]
            let slug = rest.split(whereSeparator: { $0 == "/" || $0 == "?" || $0 == "#" }).first.map(String.init) ?? ""
            return slug.isEmpty ? nil : slug
        }
        return t.range(of: "^[a-z0-9-]{2,120}$", options: .regularExpression) != nil ? t : nil
    }

    /// Page du club (format vérifié : /fr/club/<slug>, 8 000 clubs au plan du site), ouverte sur la réservation.
    static func clubURL(_ slug: String) -> URL? { URL(string: "https://www.anybuddyapp.com/fr/club/\(slug)#booking-section") }

    /// La réservation automatique d'Anybuddy (leur propre fonction, sur le compte du joueur).
    static let autoBookingURL = URL(string: "https://www.anybuddyapp.com/fr/reservation-automatique")!

    static let protectedMessage = "Anybuddy protège ses créneaux (vérification anti-robot) : ouvre la page du club, déjà connecté, pour les voir."

    /// Page du club sur un créneau précis : le site garde dans l'adresse le terrain, l'heure et la durée choisis
    /// (?date=&serviceId=&time=&duration=) ; s'il les reprend à l'ouverture, il ne reste qu'à « Valider ».
    /// Sinon la page s'ouvre au bon jour et l'assistant fait le parcours.
    static func bookingURL(slot: BookingSlot) -> URL? {
        guard let service = slot.extra["serviceId"], slot.duration > 0 else { return clubURL(slot.clubID, day: slot.start) }
        let tz = TimeZone(identifier: slot.timezone) ?? TimeZone(identifier: "Europe/Paris") ?? .current
        var c = URLComponents(string: "https://www.anybuddyapp.com/fr/club/\(slot.clubID)")
        c?.queryItems = [URLQueryItem(name: "date", value: FR.string(slot.start, "yyyy-MM-dd", tz: tz)),
                         URLQueryItem(name: "serviceId", value: service),
                         URLQueryItem(name: "time", value: FR.string(slot.start, "HH:mm", tz: tz)),
                         URLQueryItem(name: "duration", value: String(slot.duration)),
                         URLQueryItem(name: "activity", value: "padel")]
        return c?.url ?? clubURL(slot.clubID, day: slot.start)
    }

    /// Page du club à une date (le site lit « ?date= »).
    static func clubURL(_ slug: String, day: Date) -> URL? {
        let key = FR.string(day, "yyyy-MM-dd", tz: TimeZone(identifier: "Europe/Paris") ?? .current)
        return URL(string: "https://www.anybuddyapp.com/fr/club/\(slug)?date=\(key)&activity=padel")
    }

    /// Créneaux d'un jour : lus dans la semaine que renvoie l'appel de disponibilités (gardée 2 minutes en mémoire).
    static func slots(slug: String, day: Date) async throws -> [BookingSlot] {
        let tz = TimeZone(identifier: "Europe/Paris") ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let base = cal.startOfDay(for: day)
        do {
            let week = try await AnybuddyWeek.shared.slots(slug: slug, containing: base)
            let end = cal.date(byAdding: .day, value: 1, to: base) ?? base
            return week.filter { $0.start >= base && $0.start < end }
        } catch AnybuddyAvailability.Failure.unreadable {
            // Réponse d'une forme inconnue : on se rabat sur la lecture de la page (les boutons d'heures).
            return try await pageSlots(slug: slug, day: base)
        } catch AnybuddyAvailability.Failure.refused {
            throw PlaytomicError.blockedByAnybuddy
        }
    }

    /// Lecture de secours : les créneaux affichés par la page du club, dans le navigateur invisible.
    static func pageSlots(slug: String, day: Date) async throws -> [BookingSlot] {
        let tz = TimeZone(identifier: "Europe/Paris") ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let base = cal.startOfDay(for: day)
        let dayKey = FR.string(base, "yyyy-MM-dd", tz: tz)
        switch await HiddenBrowser.shared.anybuddySlots(slug: slug, day: base) {
        case .slots(let rows):
            return rows.compactMap { r in
                let parts = r.time.split(separator: ":").compactMap { Int($0) }
                guard parts.count == 2 else { return nil }
                let start = base.addingTimeInterval(Double(parts[0] * 3600 + parts[1] * 60))
                return BookingSlot(provider: .anybuddy, clubID: slug, resourceID: "", courtName: r.count > 1 ? "\(r.count) choix" : "Padel",
                                   start: start, duration: 0, price: r.price, currency: "EUR", indoor: nil, timezone: tz.identifier,
                                   rawStart: "\(dayKey)T\(r.time)")
            }
        case .none:
            return []
        case .captcha:
            throw PlaytomicError.unavailable("Anybuddy demande une vérification : ouvre la page du club pour voir ses créneaux.")
        case .refused:
            throw PlaytomicError.blockedByAnybuddy
        case .failed(let why):
            throw PlaytomicError.unavailable("Créneaux Anybuddy illisibles (\(why)).")
        }
    }
}

/// L'appel de disponibilités d'Anybuddy, celui que fait la page du club :
/// GET /api/v1/availabilities?clubSlug=…&dateFrom=AAAA-MM-JJ&dateTo=AAAA-MM-JJT23:59&activity=padel
/// Réponse : {"data": [{"startDateTime": "2026-12-01T19:30", "services": [{"duration": 90, "price": 3600, "slotId": "…"}]}]}
/// (prix en centimes, heure du club). D'abord directement depuis l'iPhone, sinon depuis la page du club elle-même.
enum AnybuddyAvailability {
    enum Failure: Error { case refused, unreadable }

    static let site = URL(string: "https://www.anybuddyapp.com")!

    static func path(slug: String, from: String, to: String) -> String {
        var c = URLComponents()
        c.path = "/api/v1/availabilities"
        c.queryItems = [URLQueryItem(name: "clubSlug", value: slug), URLQueryItem(name: "dateFrom", value: from),
                        URLQueryItem(name: "dateTo", value: to + "T23:59"), URLQueryItem(name: "activity", value: "padel")]
        return c.string ?? ""
    }

    /// Statut HTTP de la dernière lecture (pour le diagnostic).
    @MainActor static var lastReport = ""

    @MainActor
    static func fetch(slug: String, from: String, to: String) async throws -> [BookingSlot] {
        let p = path(slug: slug, from: from, to: to)
        var direct = 0
        if let url = URL(string: site.absoluteString + p) {
            var req = URLRequest(url: url, timeoutInterval: 20)
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let cookie = await WebAccount.cookieHeader(domain: "anybuddy") { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            if let (data, resp) = try? await URLSession.shared.data(for: req) {
                direct = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if direct == 200 {
                    lastReport = "appel direct 200"
                    return try parse(data, slug: slug)
                }
            }
        }
        // Depuis la page du club (même site, même session) : la requête que la page ferait elle-même.
        let page = await HiddenBrowser.shared.pageFetch(origin: URL(string: "https://www.anybuddyapp.com/fr/club/\(slug)")!, path: p)
        let status = page?.status ?? 0
        lastReport = "appel direct \(direct), depuis la page \(status)"
        if status == 200, let body = page?.body { return try parse(Data(body.utf8), slug: slug) }
        if [401, 403, 429].contains(status) || [403, 429].contains(direct) { throw Failure.refused }
        throw Failure.unreadable
    }

    static func parse(_ data: Data, slug: String) throws -> [BookingSlot] {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw Failure.unreadable }
        let items: [[String: Any]]
        if let d = json as? [String: Any], let arr = d["data"] as? [[String: Any]] { items = arr }
        else if let arr = json as? [[String: Any]] { items = arr }
        else { throw Failure.unreadable }
        let tz = TimeZone(identifier: "Europe/Paris") ?? .current
        var out: [BookingSlot] = []
        for item in items {
            guard let raw = (item["startDateTime"] ?? item["start"] ?? item["dateTime"]) as? String, let start = date(raw, tz: tz) else { continue }
            let services = item["services"] as? [[String: Any]] ?? []
            // Une ligne par durée : le meilleur prix, et le nombre de choix (terrains) à cette durée.
            var byDuration: [Int: (price: Double?, count: Int, slotID: String, serviceID: String)] = [:]
            for s in services {
                let duration = (s["duration"] as? NSNumber)?.intValue ?? 0
                let cents = (s["discountPrice"] as? NSNumber ?? s["price"] as? NSNumber)?.doubleValue
                let price = cents.map { $0 / 100 }
                let slotID = s["slotId"] as? String ?? ""
                let serviceID = (s["id"] as? String) ?? (s["id"] as? NSNumber)?.stringValue ?? ""
                if var cur = byDuration[duration] {
                    cur.count += 1
                    if let p = price, cur.price == nil || p < cur.price! { cur.price = p; cur.serviceID = serviceID }
                    byDuration[duration] = cur
                } else {
                    byDuration[duration] = (price, 1, slotID, serviceID)
                }
            }
            if byDuration.isEmpty { byDuration[0] = (nil, 1, "", "") }
            let key = String(raw.prefix(16))
            for (duration, v) in byDuration {
                var slot = BookingSlot(provider: .anybuddy, clubID: slug, resourceID: v.slotID,
                                       courtName: v.count > 1 ? "\(v.count) terrains" : "1 terrain",
                                       start: start, duration: duration, price: v.price, currency: "EUR", indoor: nil,
                                       timezone: tz.identifier, rawStart: key)
                if !v.slotID.isEmpty { slot.extra["slotId"] = v.slotID }
                if !v.serviceID.isEmpty { slot.extra["serviceId"] = v.serviceID }
                out.append(slot)
            }
        }
        return out.sorted { ($0.start, $0.duration) < ($1.start, $1.duration) }
    }

    /// « 2026-12-01T19:30 », « …:00 », ou avec fuseau (« +01:00 », « Z »).
    static func date(_ raw: String, tz: TimeZone) -> Date? {
        // Avec fuseau (« +01:00 », « Z », avec ou sans millisecondes) : l'instant exact.
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        // Sans fuseau : heure du club.
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        for (format, length) in [("yyyy-MM-dd'T'HH:mm:ss", 19), ("yyyy-MM-dd'T'HH:mm", 16), ("yyyy-MM-dd HH:mm:ss", 19), ("yyyy-MM-dd HH:mm", 16)] {
            f.dateFormat = format
            if raw.count >= length, let d = f.date(from: String(raw.prefix(length))) { return d }
        }
        return nil
    }
}

/// Une semaine de créneaux par club, gardée 2 minutes : la réservation auto et « Libre près de toi » lisent jour par jour
/// sans refaire l'appel à chaque fois.
actor AnybuddyWeek {
    static let shared = AnybuddyWeek()
    private var cache: [String: (at: Date, from: Date, to: Date, slots: [BookingSlot])] = [:]

    func slots(slug: String, containing day: Date) async throws -> [BookingSlot] {
        if let c = cache[slug], Date().timeIntervalSince(c.at) < 120, day >= c.from, day < c.to { return c.slots }
        let tz = TimeZone(identifier: "Europe/Paris") ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let from = cal.startOfDay(for: day)
        let last = cal.date(byAdding: .day, value: 6, to: from) ?? from
        let slots = try await AnybuddyAvailability.fetch(slug: slug, from: FR.string(from, "yyyy-MM-dd", tz: tz), to: FR.string(last, "yyyy-MM-dd", tz: tz))
        cache[slug] = (Date(), from, cal.date(byAdding: .day, value: 7, to: from) ?? last, slots)
        return slots
    }
}

/// Les clubs Anybuddy (plan du site public, embarqué à la compilation) : le club de la carte est reconnu par son nom.
enum AnybuddyDirectory {
    static let slugs: [String] = {
        guard let url = Bundle.main.url(forResource: "anybuddy-clubs", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }
    }()

    private static let stop: Set<String> = ["padel", "club", "clubs", "de", "du", "des", "la", "le", "les", "the", "center", "centre",
                                           "sport", "sports", "and", "et", "terrain", "terrains", "complexe", "espace", "salle"]

    static func tokens(_ s: String) -> Set<String> {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).lowercased()
        return Set(folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 2 })
    }

    /// Le slug Anybuddy d'un club : tous les mots du nom (hors mots génériques) doivent s'y retrouver, la ville aide.
    static func match(_ club: Club) -> String? {
        let name = tokens(club.name).subtracting(stop)
        guard !name.isEmpty, !slugs.isEmpty else { return nil }
        let city = tokens(club.city).subtracting(stop)
        var best: (String, Int)? = nil
        for slug in slugs {
            let parts = Set(slug.split(separator: "-").map(String.init))
            let common = name.intersection(parts)
            guard common.count == name.count || common.count >= 2 else { continue }
            var score = common.count * 3 + city.intersection(parts).count * 2
            if parts.contains("padel") { score += 1 }
            if common.count == name.count { score += 2 }
            if score > (best?.1 ?? 0) { best = (slug, score) }
        }
        guard let best, best.1 >= 5 else { return nil }
        return best.0
    }
}

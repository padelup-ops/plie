import Foundation

// Le lien familial : deux appareils ou plus (le téléphone d'un parent, la tablette de l'enfant) reliés par un lien
// d'invitation. Chaque appareil publie sa copie de la famille (Snapshot, dans Family.swift) et fusionne celle des
// autres ; les enregistrements de l'enfant qui attendent un parent voyagent avec. Tout vit dans l'iCloud de la
// famille, dans une zone privée que l'hôte partage : personne d'autre ne la lit, pas même l'éditeur de l'appli.
// Aucun message libre, aucun contact extérieur : seulement des encouragements choisis dans une liste.
// Ce fichier ne dépend que de Foundation. La liaison iCloud est dans AyahDuo/DuoCloud.swift.

/// Où vit la famille dans iCloud : une zone de l'hôte. Chez un invité, `owner` est l'identifiant iCloud de l'hôte.
struct DuoSeat: Codable, Equatable {
    var zone: String
    var owner: String
}

/// Le lien tel que l'appareil s'en souvient.
struct DuoLink: Codable, Equatable {
    /// Cet appareil a créé l'invitation : la zone iCloud est chez lui.
    var host: Bool
    var seat: DuoSeat
    /// Le lien d'invitation : chez l'hôte celui à envoyer, chez l'invité celui qu'il a ouvert.
    var invite: String
    var since: Date
    /// Les autres appareils vus dans la famille : identifiant → qui accompagne (« Papa »).
    var members: [String: String] = [:]
    /// Les enregistrements déjà déposés dans iCloud par cet appareil.
    var sent: [String] = []

    init(host: Bool, seat: DuoSeat, invite: String, since: Date) {
        self.host = host
        self.seat = seat
        self.invite = invite
        self.since = since
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        host = c.get(.host, false)
        seat = try c.decode(DuoSeat.self, forKey: .seat)
        invite = c.get(.invite, "")
        since = c.get(.since, Date(timeIntervalSince1970: 0))
        members = c.get(.members, [:])
        sent = c.get(.sent, [])
    }
}

extension FamilyState {
    /// Un autre appareil de la famille vient d'être lu : on retient qui il est. Vrai s'il est nouveau.
    mutating func met(_ snapshot: Snapshot) -> Bool {
        guard var link = duo, !snapshot.device.isEmpty, snapshot.device != device else { return false }
        // Le nom vient d'un autre appareil : il est raccourci comme ceux tapés ici.
        let name = Self.clean(snapshot.companion)
        let known = link.members[snapshot.device] != nil
        guard link.members[snapshot.device] != name else { return false }
        link.members[snapshot.device] = name
        duo = link
        return !known
    }

    /// Les enregistrements qui attendent et que cet appareil n'a pas encore déposés dans iCloud.
    var unsent: [Clip] {
        guard let link = duo else { return [] }
        return pending.filter { $0.device == device && !link.sent.contains($0.id) }
    }

    mutating func sent(_ clip: String) {
        guard var link = duo, !link.sent.contains(clip) else { return }
        link.sent.append(clip)
        if link.sent.count > 200 { link.sent.removeFirst(link.sent.count - 200) }
        duo = link
    }

    /// Le lien est rompu (quitté, ou fermé par l'hôte) : la famille et sa progression restent sur l'appareil.
    mutating func unlink() {
        duo = nil
        plusShared = nil
    }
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

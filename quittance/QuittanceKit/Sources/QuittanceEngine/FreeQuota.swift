import Foundation

/// La version gratuite : trois quittances. Refaire celle d'un mois déjà compté, après une faute de frappe par exemple, ne coûte
/// rien. Un reçu de paiement partiel ne compte jamais.
public struct FreeQuota: Hashable, Codable, Sendable {
    public static let limit = 3

    /// Un nom par mois de location déjà quittancé. Il reste compté si le versement est annulé ou le logement supprimé.
    public private(set) var used: Set<String>

    public init(used: Set<String> = []) { self.used = used }

    public var left: Int { max(FreeQuota.limit - used.count, 0) }

    public func allows(_ month: String) -> Bool { left > 0 || used.contains(month) }

    public mutating func use(_ month: String) { used.insert(month) }
}

#if canImport(SwiftData)
import QuittanceEngine

/// Un rappel : le jour où un loyer est attendu, et ce qu'il faut dire.
public struct RentReminder: Hashable, Sendable, Identifiable {
    /// Nomme le bail et le mois : l'app sait où s'ouvrir quand on touche le rappel (`Lease.month(ofReminder:)`).
    public let id: String
    public let day: Day
    public let title: String
    public let text: String

    public init(id: String, day: Day, title: String, text: String) {
        (self.id, self.day, self.title, self.text) = (id, day, title, text)
    }
}

extension Lease {
    /// Les rappels à venir, un par mois. Un mois soldé n'en a pas, et rien n'est rappelé après le départ du locataire.
    public func reminders(from today: Day, months count: Int = 12) -> [RentReminder] {
        let place = home?.address.lines.first ?? ""
        var month = RentPeriod(containing: max(today, start)), found: [RentReminder] = []
        for _ in 0..<count {
            defer { month = month.next }
            guard let due = due(for: month) else { continue }
            let day = dueDate(for: month)
            guard day >= today else { continue }
            let text: String
            switch settlement(for: month) {
            case .paid: continue
            case .partial(_, let remaining): text = "\(place) : il reste \(remaining.text) à recevoir."
            case .unpaid:
                // L'aide au logement couvre tout : rien n'est attendu du locataire.
                guard due.tenantShare > .zero else { continue }
                text = "\(place) : \(due.tenantShare.text) attendus aujourd’hui."
            }
            found.append(RentReminder(id: quotaKey(for: month), day: day, title: "Loyer \(month.complement)", text: text))
        }
        return found
    }

    /// Le mois que nomme un rappel. Nil s'il parle d'un autre bail.
    public func month(ofReminder id: String) -> RentPeriod? {
        guard id.hasPrefix(key + "/"), let day = Day(iso: String(id.dropFirst(key.count + 1))) else { return nil }
        return RentPeriod(containing: day)
    }
}
#endif

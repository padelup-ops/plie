/// Une ligne du livre des recettes.
public struct BookEntry: Hashable, Sendable {
    public let day: Day
    public let label: String
    public let amount: Money
    public let payment: String

    public init(day: Day, label: String, amount: Money, payment: String) {
        self.day = day
        self.label = label
        self.amount = amount
        self.payment = payment
    }
}

/// Le livre des recettes en CSV, tel qu'Excel et Numbers l'attendent en français : points-virgules, virgule décimale, accents lisibles.
public enum ReceiptsBook {
    public static func csv(_ entries: [BookEntry]) -> String {
        let header = ["Date", "Libellé", "Montant encaissé (EUR)", "Mode de paiement"]
        let rows = entries.sorted { $0.day < $1.day }.map { [date($0.day), text($0.label), amount($0.amount), text($0.payment)] }
        return "\u{FEFF}" + ([header] + rows).map { $0.joined(separator: ";") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func date(_ day: Day) -> String {
        "\(padded(day.day))/\(padded(day.month))/\(day.year)"
    }

    private static func amount(_ amount: Money) -> String { "\(amount.cents / 100),\(padded(amount.cents % 100))" }

    private static func padded(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }

    /// Entre guillemets si besoin. Un texte qui commence comme une formule (« -10 % ») est précédé d'une apostrophe,
    /// sinon le tableur essaie de le calculer.
    private static func text(_ text: String) -> String {
        let isFormula = text.first.map { "=+-@\t\r".contains($0) } ?? false
        let safe = isFormula ? "'" + text : text
        guard safe.contains(where: { ";\"\n\r".contains($0) || $0.isNewline }) else { return safe }
        return "\"" + safe.split(separator: "\"", omittingEmptySubsequences: false).joined(separator: "\"\"") + "\""
    }
}

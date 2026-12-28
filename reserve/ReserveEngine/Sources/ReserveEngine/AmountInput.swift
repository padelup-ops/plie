import Foundation

/// Ce que l'on tape sur le pavé du montant. Une touche qui n'a pas de sens est refusée, jamais mal comprise.
public struct AmountInput: Hashable, Sendable {
    /// Les chiffres tapés, avec une virgule : « 1234,5 ». Vide au départ.
    public private(set) var text = ""
    /// Un montant déjà enregistré est remplacé par la première touche, comme un texte sélectionné.
    public private(set) var replacesOnNextKey = false

    public init() {}

    public init(amount: Money) {
        let euros = "\(amount.cents / 100)"
        let cents = amount.cents % 100
        text = cents == 0 ? euros : euros + "," + (cents < 10 ? "0\(cents)" : "\(cents)")
        replacesOnNextKey = true
    }

    public var amount: Money { Money(typed: text) ?? .zero }

    /// Ajoute un chiffre. Faux s'il est refusé : troisième décimale, ou dix millions d'euros.
    public mutating func type(digit: Int) -> Bool {
        let start = replacesOnNextKey || text == "0" ? "" : text
        return accept(start + "\(digit)")
    }

    /// Ajoute la virgule. Faux s'il y en a déjà une.
    public mutating func typeComma() -> Bool {
        let start = replacesOnNextKey || text.isEmpty ? "0" : text
        return accept(start + ",")
    }

    /// Efface la dernière touche. Faux s'il n'y a plus rien à effacer.
    public mutating func erase() -> Bool {
        replacesOnNextKey = false
        guard !text.isEmpty else { return false }
        text.removeLast()
        return true
    }

    private mutating func accept(_ candidate: String) -> Bool {
        guard Money(typed: candidate) != nil else { return false }
        text = candidate
        replacesOnNextKey = false
        return true
    }

    /// Le montant affiché pendant la saisie, milliers séparés : « 1 234,5 ». « 0 » quand rien n'est tapé.
    public var display: String {
        guard !text.isEmpty else { return "0" }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let digits = Array(parts[0])
        var grouped = ""
        for (index, digit) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { grouped += "\u{202F}" }
            grouped.append(digit)
        }
        return parts.count == 2 ? grouped + "," + parts[1] : grouped
    }
}

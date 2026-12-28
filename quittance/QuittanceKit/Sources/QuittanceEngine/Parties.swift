import Foundation

public struct Address: Hashable, Codable, Sendable {
    /// Une ou plusieurs lignes : numéro et voie, puis bâtiment, étage…
    public var street: String
    public var postalCode: String
    public var city: String

    public init(street: String, postalCode: String, city: String) {
        self.street = street
        self.postalCode = postalCode
        self.city = city
    }

    /// Les lignes à imprimer, sans ligne vide.
    public var lines: [String] {
        (street.components(separatedBy: .newlines) + ["\(postalCode.trimmed) \(city.trimmed)"])
            .map(\.trimmed).filter { !$0.isEmpty }
    }

    /// Le numéro dans la rue, pour la plaque du logement : « 12 », « 12 bis ». Nil si l'adresse n'en a pas.
    public var streetNumber: String? {
        let words = (street.components(separatedBy: .newlines).first ?? "").split(whereSeparator: { $0 == " " || $0 == "," })
        guard let first = words.first, let digit = first.first, digit.isNumber, first.count <= 5 else { return nil }
        if words.count > 1, ["bis", "ter", "quater"].contains(words[1].lowercased()) { return "\(first) \(words[1].lowercased())" }
        return String(first)
    }

    public var oneLine: String { lines.joined(separator: ", ") }

    public var isComplete: Bool { ![street, postalCode, city].contains { $0.trimmed.isEmpty } }
}

/// La signature dessinée au doigt, gardée en traits : elle reste nette à l'impression, à toutes les tailles.
public struct Signature: Hashable, Codable, Sendable {
    public struct Point: Hashable, Codable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// Un trait par passage du doigt, dans le repère de l'écran (y vers le bas). L'échelle n'a pas d'importance.
    public var strokes: [[Point]]

    public init(strokes: [[Point]]) { self.strokes = strokes }

    public var isEmpty: Bool { strokes.allSatisfy(\.isEmpty) }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

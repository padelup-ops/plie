import Foundation

// Comparer deux à quatre voitures. Tacot a le droit de répondre « aucune ».

struct Ranking {
    let reports: [Report]
    /// Vide si aucune ne se détache, ou si aucune n'est à retenir.
    let best: UUID?
    let title: String
    let detail: String
}

enum Compare {
    static func rank(_ reports: [Report]) -> Ranking {
        let sorted = reports.sorted { score($0).lexicographicallyPrecedes(score($1)) }
        guard sorted.count > 1, let first = sorted.first else {
            return Ranking(reports: sorted, best: nil, title: "Ajoutez une deuxième voiture", detail: "Il en faut au moins deux pour comparer.")
        }
        if first.verdict == .stop {
            let n = sorted.count
            return Ranking(reports: sorted, best: nil, title: n == 2 ? "Aucune des deux" : "Aucune des \(words(n))",
                           detail: "Chaque annonce a au moins deux alertes. Demandez les preuves, ou cherchez d'autres voitures.")
        }
        if score(sorted[1]) == score(first) {
            return Ranking(reports: sorted, best: nil, title: "Pas d'écart net", detail: "Les preuves reçues feront la différence.")
        }
        return Ranking(reports: sorted, best: first.listing.id, title: "\(first.listing.carName), sur le papier", detail: reason(first, sorted[1]))
    }

    /// Du moins risqué au plus risqué : verdict, alertes, preuves refusées, points à vérifier moins les preuves reçues, puis fiabilité du modèle.
    private static func score(_ r: Report) -> [Int] {
        [-r.verdict.rawValue, r.alerts, r.refused, r.cautions - r.received, (r.reliability.first?.index ?? 100) / 5]
    }

    private static func reason(_ a: Report, _ b: Report) -> String {
        var parts: [String] = []
        if a.alerts < b.alerts { parts.append(a.alerts == 0 ? "aucune alerte" : "moins d'alertes") }
        if a.received > b.received { parts.append("plus de preuves reçues") }
        if a.cautions < b.cautions { parts.append("moins de points à vérifier") }
        if let x = a.reliability.first?.index, let y = b.reliability.first?.index, x + 5 <= y { parts.append("un modèle avec moins d'échecs au contrôle technique") }
        let why = parts.isEmpty ? "Elle passe légèrement devant." : Say.list(parts).capitalizedFirst + "."
        return why + (a.received < a.proofs.count / 2 ? " Il manque encore la plupart des preuves." : "")
    }

    private static func words(_ n: Int) -> String { [3: "trois", 4: "quatre", 5: "cinq"][n] ?? String(n) }
}

// MARK: - Les prix relevés sur une page de résultats

enum PriceReader {
    /// Les prix de voitures lus sur une capture : ni mensualités, ni frais, ni kilométrages.
    static func read(_ lines: [String]) -> [Int] {
        var out: [Int] = []
        for line in lines {
            let f = Reader.fold(Reader.tidy(line))
            if Reader.has("/ ?mois|par mois|mensualite|acompte|livraison|frais|garantie|economisez|baisse|dont", f) { continue }
            for m in Reader.matches("(?<![\\d,.])" + Reader.amount + " ?(?:€|euros?\\b)", f) {
                if let n = Reader.number(m[1]), (800...250_000).contains(n) { out.append(n) }
            }
        }
        return out
    }
}

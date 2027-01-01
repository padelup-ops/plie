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
            return Ranking(reports: sorted, best: nil, title: tr("Ajoutez une deuxième voiture"), detail: tr("Il en faut au moins deux pour comparer."))
        }
        if first.verdict == .stop {
            let n = sorted.count
            return Ranking(reports: sorted, best: nil, title: n == 2 ? tr("Aucune des deux") : tr("Aucune des {0}", words(n)),
                           detail: tr("Chaque annonce a au moins deux alertes. Demandez les preuves, ou cherchez d'autres voitures."))
        }
        if score(sorted[1]) == score(first) {
            return Ranking(reports: sorted, best: nil, title: tr("Pas d'écart net"), detail: tr("Les preuves reçues feront la différence."))
        }
        return Ranking(reports: sorted, best: first.listing.id, title: tr("{0}, sur le papier", first.listing.carName), detail: reason(first, sorted[1]))
    }

    /// Du moins risqué au plus risqué : verdict, alertes, preuves refusées, points à vérifier moins les preuves reçues, puis fiabilité du modèle.
    private static func score(_ r: Report) -> [Int] {
        [-r.verdict.rawValue, r.alerts, r.refused, r.cautions - r.received, (r.reliability.first?.index ?? 100) / 5]
    }

    private static func reason(_ a: Report, _ b: Report) -> String {
        var parts: [String] = []
        if a.alerts < b.alerts { parts.append(a.alerts == 0 ? tr("aucune alerte") : tr("moins d'alertes")) }
        if a.received > b.received { parts.append(tr("plus de preuves reçues")) }
        if a.cautions < b.cautions { parts.append(tr("moins de points à vérifier")) }
        if let x = a.reliability.first?.index, let y = b.reliability.first?.index, x + 5 <= y { parts.append(tr("un modèle avec moins d'échecs au contrôle technique")) }
        let why = parts.isEmpty ? tr("Elle passe légèrement devant.") : Say.list(parts).capitalizedFirst + "."
        return why + (a.received < a.proofs.count / 2 ? " " + tr("Il manque encore la plupart des preuves.") : "")
    }

    private static func words(_ n: Int) -> String { [3: tr("trois"), 4: tr("quatre"), 5: tr("cinq")][n] ?? String(n) }
}

// MARK: - Les prix relevés sur une page de résultats

enum PriceReader {
    private static let aside = "/ ?mois|par mois|mensualite|acompte|livraison|frais|garantie|economisez|baisse|dont|per month|/ ?month|a month|pcm|deposit|delivery|warranty|save|reduced|was £|/ ?monat|monatlich|mtl|(?<![a-z])rate|anzahlung|lieferung|gebuhr|garantie|sparen|ersparnis|reduziert|/ ?maand|per maand|voorschot|aanbetaling|levering|kosten|waarborg|bespaar|verlaagd"

    /// Les prix de voitures lus sur une capture : ni mensualités, ni frais, ni kilométrages.
    static func read(_ lines: [String], _ land: Land = .fr) -> [Int] {
        var out: [Int] = []
        for line in lines {
            let f = Reader.fold(Reader.tidy(line))
            if Reader.has(aside, f) { continue }
            out += Reader.sums(f, land).filter { (800...250_000).contains($0) }
        }
        return out
    }
}

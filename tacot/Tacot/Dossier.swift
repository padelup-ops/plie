import Foundation

// Le dossier d'une voiture : ce que Tacot a relevé, à donner à un proche ou à un garagiste. Le PDF est dessiné par DossierPDF.swift.
// Ni le nom du vendeur, ni la plaque, ni le compte bancaire n'y figurent : ce document circule.

enum Dossier {
    enum Kind: Sendable { case title, verdict, heading, strong, body, quote, note }
    struct Block: Equatable, Sendable {
        var kind: Kind
        var text: String
    }

    /// Les remarques qui citent un nom, une plaque ou un compte.
    private static let personal: Set<String> = ["doc-plaque", "paie-nom", "paie-change"]

    /// `full` : l'analyse complète est ouverte pour cette voiture.
    static func blocks(_ r: Report, full: Bool, today: Date = Date()) -> [Block] {
        let ad = r.listing
        var out = [Block(kind: .title, text: ad.carName + (ad.year.map { " · \($0)" } ?? ""))]
        out.append(Block(kind: .verdict, text: r.verdict.title))
        out.append(Block(kind: .body, text: r.summary + ". " + r.verdict.advice))
        let facts: [(String, String?)] = [(tr("Prix"), ad.price.map { Say.money($0, ad.land) }), (tr("Kilométrage"), ad.km.map { Say.distance($0, ad.land) }), (tr("Carburant"), ad.fuel?.name ?? (ad.fuels.isEmpty ? nil : tr("contradictoire"))), (tr("Boîte"), ad.gearbox?.name ?? (ad.gearboxes.isEmpty ? nil : tr("contradictoire"))), (tr("Version"), ad.trim)]
        out.append(Block(kind: .heading, text: tr("Ce que dit l'annonce")))
        out.append(Block(kind: .body, text: facts.map { tr("{0} : {1}", $0.0, $0.1 ?? tr("non trouvé")) }.joined(separator: "\n")))
        for (title, levels) in [(tr("Les alertes"), [Level.alert]), (tr("À vérifier"), [.caution]), (tr("À savoir"), [.info, .good])] {
            let some = r.findings.filter { levels.contains($0.level) }
            guard !some.isEmpty else { continue }
            out.append(Block(kind: .heading, text: title))
            for f in some {
                out.append(Block(kind: .strong, text: f.title))
                out.append(Block(kind: .body, text: (personal.contains(f.id) ? tr("Le détail est dans l'appli.") : f.detail) + (f.action.map { "\n→ " + $0 } ?? "")))
                if !personal.contains(f.id), !f.quotes.isEmpty { out.append(Block(kind: .quote, text: f.quotes.map(Say.quote).joined(separator: "\n"))) }
            }
        }
        if full {
            if !r.reliability.isEmpty || !r.faults.isEmpty { out.append(Block(kind: .heading, text: tr("Fiabilité du modèle"))) }
            for row in r.reliability {
                out.append(Block(kind: .strong, text: tr("Au contrôle technique, version {0}", row.fuel.name.mid)))
                let weak = row.weak.isEmpty ? "" : "\n" + tr("Points faibles : {0}.", Say.list(row.weak.map(\.name.mid)))
                out.append(Block(kind: .body, text: row.sentence.capitalizedFirst + "." + weak))
            }
            for m in r.faults {
                out.append(Block(kind: .strong, text: m.named ? tr("Panne connue : {0}", m.fault.nom) : tr("Panne connue : {0} (selon la version)", m.fault.nom)))
                out.append(Block(kind: .body, text: m.fault.probleme))
            }
        }
        out.append(Block(kind: .heading, text: tr("Preuves reçues : {0} sur {1}", r.received, r.proofs.count)))
        out.append(Block(kind: .body, text: r.proofs.map { p in
            let state: String
            switch ad.proofs[p.id]?.state {
            case .received: state = tr("reçue")
            case .refused: state = tr("refusée")
            case .asked: state = tr("demandée")
            case nil: state = tr("à demander")
            }
            return tr("{0} : {1}", p.title, state)
        }.joined(separator: "\n")))
        out.append(Block(kind: .heading, text: tr("Ce que Tacot ne peut pas voir")))
        out.append(Block(kind: .body, text: blind))
        out.append(Block(kind: .note, text: tr("Fait avec Tacot le {0}, d'après une capture de l'annonce. Ce n'est ni une expertise, ni un contrôle technique, ni un avis sur le vendeur. Document à usage privé.", Day(today).text)))
        return out
    }

    /// Un rapport propre ne prouve pas qu'une voiture l'est : c'est dit, noir sur blanc.
    static var blind: String { tr("Un accident réparé sans passer par une assurance, un entretien jamais fait, un défaut que l'annonce ne montre pas. Une annonce sans alerte ne veut pas dire une voiture sans défaut : voyez-la, essayez-la, et faites-la contrôler avant de payer.") }
}

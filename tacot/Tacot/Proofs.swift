import Foundation

// Les preuves à demander, et le message prêt à envoyer. Une annonce n'est qu'une promesse : c'est ici qu'elle se vérifie.

struct ProofItem: Identifiable, Equatable {
    let id: String
    let title: String
    /// La ligne telle qu'elle figure dans le message au vendeur.
    let ask: String
    let why: String
    /// Ce qu'il faut regarder quand la preuve arrive.
    let look: String
    /// Vrai si la preuve est un document que Tacot sait lire en photo.
    var readable = true
}

enum Proofs {
    static func needed(_ ad: Listing, faults: [FaultMatch], today: Date = Date()) -> [ProofItem] {
        var out: [ProofItem] = []
        let old = ad.year.map { Day(today).y - $0 >= 4 } ?? true
        if ad.sellerKind == .pro {
            out.append(ProofItem(id: "siret", title: "Le numéro SIRET du garage", ask: "le numéro SIRET et l'adresse exacte du garage",
                                 why: "Il dit quelle entreprise vend vraiment la voiture.",
                                 look: "Entrez-le dans « Vérifier le garage ». Le nom, l'adresse et l'activité doivent correspondre.", readable: false))
        }
        out.append(ProofItem(id: "histovec", title: "Le rapport HistoVec", ask: "le lien du rapport HistoVec (gratuit, sur histovec.interieur.gouv.fr)",
                             why: "Ce rapport de l'État vient des fichiers d'immatriculation. Seul le propriétaire peut le créer.", look: Law.histovec))
        if ad.hasClue(.imported) {
            out.append(ProofItem(id: "import", title: "Les papiers d'importation", ask: "la carte grise française ou, à défaut, le quitus fiscal, et les contrôles techniques du pays d'origine",
                                 why: "Une voiture importée a une première vie que les fichiers français ne racontent pas toujours.",
                                 look: "Le kilométrage du dernier contrôle étranger doit être inférieur à celui de l'annonce."))
        }
        if old {
            out.append(ProofItem(id: "ct", title: "Le contrôle technique complet", ask: "la photo de toutes les pages du dernier contrôle technique",
                                 why: "Il donne le kilométrage à une date sûre et la liste des défauts.",
                                 look: "Vérifiez la date, le kilométrage, l'immatriculation et les défaillances."))
        }
        out.append(ProofItem(id: "carte-grise", title: "La carte grise", ask: "la photo de la carte grise, nom et adresse cachés",
                             why: "Elle donne la version exacte, le carburant et la date de première mise en circulation.",
                             look: "Ligne B : première mise en circulation. Ligne D.2 : version. Ligne P.3 : carburant."))
        for m in faults.filter(\.named).prefix(3) {
            guard let first = m.fault.a_demander.first else { continue }
            out.append(ProofItem(id: "panne-" + m.id, title: "Entretien : \(m.fault.nom)", ask: ask(first),
                                 why: m.fault.resume, look: "La date et le kilométrage de la facture doivent être cohérents avec l'annonce."))
        }
        out.append(ProofItem(id: "factures", title: "Les factures d'entretien", ask: "les photos des dernières factures d'entretien",
                             why: "Un carnet tamponné ne suffit pas. Une facture dit ce qui a été fait, quand, et à quel kilométrage.",
                             look: "Le kilométrage doit monter d'une facture à l'autre."))
        out.append(ProofItem(id: "compteur", title: "Le compteur, aujourd'hui", ask: "une photo du compteur, contact mis",
                             why: "Les kilomètres de l'annonce doivent être ceux de la voiture.", look: "Aucun voyant rouge ou orange ne doit rester allumé moteur en marche.", readable: false))
        out.append(ProofItem(id: "video", title: "Un démarrage à froid en vidéo", ask: "une courte vidéo du démarrage moteur froid, avec la plaque visible au début",
                             why: "Elle montre que la voiture existe et que le vendeur l'a sous la main.",
                             look: "Écoutez les claquements des premières secondes et regardez la fumée.", readable: false))
        if !ad.warranties.isEmpty, ad.sellerKind != .particulier {
            out.append(ProofItem(id: "contrat-garantie", title: "Le contrat de garantie", ask: "le contrat de garantie (durée, pièces couvertes, nom de l'assureur)",
                                 why: "« Garantie » seul ne veut rien dire.", look: "Cherchez les exclusions, le plafond par réparation et la part à votre charge."))
        }
        if ad.hasClue(.installments) {
            out.append(ProofItem(id: "credit", title: "L'offre de paiement en plusieurs fois", ask: "l'offre écrite pour le paiement en plusieurs fois, avec le nom de l'organisme",
                                 why: "Un crédit a un prêteur, un coût et un contrat.", look: "Le nom du prêteur et le coût total doivent être écrits."))
        }
        return out
    }

    /// « La facture de X : elle est exigée… » → « la facture de X ».
    private static func ask(_ s: String) -> String {
        (s.components(separatedBy: " : ").first ?? s).lowercasedFirst.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    /// Le message à envoyer au vendeur : poli, court, et qui ne laisse pas de place à l'acompte.
    static func message(_ ad: Listing, _ items: [ProofItem]) -> String {
        let open = items.filter { ad.proofs[$0.id]?.state != .received }
        let car = [ad.make, ad.model, ad.year.map(String.init)].compactMap { $0 }.joined(separator: " ")
        var text = "Bonjour,\n\nVotre " + (car.isEmpty ? "voiture" : car) + " m'intéresse. Avant de me déplacer, pouvez-vous m'envoyer :\n"
        text += open.map { "- " + $0.ask }.joined(separator: "\n")
        var questions: [String] = []
        if ad.trim == nil { questions.append("Quelle est la version exacte (moteur et puissance) ?") }
        if ad.fixedFuel == nil, Set(ad.fuels.map(\.value)).count > 1 { questions.append("Est-elle " + Say.list(ad.fuels.map { $0.value.name.lowercased() }, "ou") + " ? L'annonce dit les deux.") }
        if ad.fixedKm == nil, Set(ad.kms.map(\.value)).count > 1 { questions.append("A-t-elle " + Say.list(ad.kms.map { Say.km($0.value) }, "ou") + " ?") }
        if Set(ad.warranties.map(\.value)).count > 1 { questions.append("La garantie est-elle de " + Say.list(ad.warranties.map { "\($0.value)" }, "ou") + " mois ?") }
        if !questions.isEmpty { text += "\n\n" + questions.joined(separator: "\n") }
        text += "\n\n" + (ad.deposits.isEmpty ? "Je paierai après avoir vu et essayé la voiture." : "Je ne verse pas d'acompte avant d'avoir vu et essayé la voiture.")
        return text + "\n\nMerci d'avance."
    }
}

// MARK: - La visite

struct VisitItem: Identifiable, Equatable {
    let id: String
    let title: String
    let how: String
}

struct VisitStep: Identifiable {
    let id: String
    let title: String
    let items: [VisitItem]
}

enum Visit {
    static func steps(_ ad: Listing, reliability: [ReliabilityRow], faults: [FaultMatch]) -> [VisitStep] {
        var own: [VisitItem] = []
        for m in faults.filter({ $0.named || $0.serious }).prefix(3) {
            for (i, x) in m.fault.a_verifier_sur_place.prefix(2).enumerated() {
                own.append(VisitItem(id: "p-\(m.id)-\(i)", title: m.fault.nom, how: x))
            }
        }
        for w in reliability.first?.weak ?? [] where !w.look.isEmpty { own.append(VisitItem(id: "f-" + w.id, title: w.name, how: w.look)) }
        var out = [
            VisitStep(id: "papiers", title: "Avant de regarder la voiture", items: [
                VisitItem(id: "vin", title: "Numéro de série", how: "Le numéro gravé sur la voiture (bas du pare-brise ou montant de porte) doit être celui de la carte grise, ligne E."),
                VisitItem(id: "nom", title: "Nom du vendeur", how: "Le nom sur la carte grise doit être celui du vendeur, ou le garage doit prouver qu'il l'a achetée."),
                VisitItem(id: "lieu", title: "Lieu de vente", how: "L'adresse doit exister et porter le nom du garage. Évitez les parkings."),
            ]),
            VisitStep(id: "froid", title: "Moteur froid", items: [
                VisitItem(id: "capot", title: "Capot froid", how: "Posez la main dessus à l'arrivée. S'il est chaud, un démarrage difficile a pu être caché."),
                VisitItem(id: "demarrage", title: "Démarrage", how: "Démarrez vous-même. Écoutez les cinq premières secondes : pas de claquement."),
                VisitItem(id: "voyants", title: "Voyants", how: "Contact mis, ils s'allument tous. Moteur en marche, ils s'éteignent tous."),
                VisitItem(id: "fumee", title: "Fumée", how: "Bleue : huile. Blanche et épaisse qui dure : liquide de refroidissement."),
                VisitItem(id: "huile", title: "Bouchon d'huile", how: "Moteur arrêté, dévissez-le : pas de mousse couleur café au lait."),
            ]),
            VisitStep(id: "tour", title: "Le tour de la voiture", items: [
                VisitItem(id: "peinture", title: "Teintes et espaces", how: "À la lumière du jour, la couleur et les espaces entre les éléments doivent être réguliers."),
                VisitItem(id: "vitres", title: "Vitres", how: "Chaque vitre porte une date. Une vitre plus récente que les autres se justifie."),
                VisitItem(id: "pneus", title: "Pneus", how: "Usure égale sur la largeur. Les 4 derniers chiffres après DOT donnent la semaine et l'année."),
                VisitItem(id: "sol", title: "Dessous", how: "Pas de goutte d'huile ou de liquide sous la voiture après l'essai."),
                VisitItem(id: "usure", title: "Usure et kilométrage", how: "Volant lisse, pédales usées et siège affaissé collent mal avec peu de kilomètres."),
            ]),
            VisitStep(id: "route", title: "Sur la route", items: [
                VisitItem(id: "droit", title: "Ligne droite", how: "Sur une route plate, volant tenu légèrement : la voiture ne tire pas."),
                VisitItem(id: "boite", title: "Boîte de vitesses", how: ad.gearbox == .automatique ? "Passages doux, sans à-coup ni patinage, à froid puis à chaud. Essayez aussi la marche arrière." : "Toutes les vitesses passent sans craquer. L'embrayage ne prend pas tout en haut de la pédale."),
                VisitItem(id: "freins", title: "Freins", how: "Un freinage franc, sans vibration ni sifflement."),
                VisitItem(id: "clim", title: "Climatisation et électronique", how: "Froid en deux minutes. Essayez vitres, écran, caméra, prise de recharge."),
            ]),
        ]
        out.append(VisitStep(id: "payer", title: "Avant de payer", items: [
            VisitItem(id: "gage", title: "Certificat de situation administrative", how: "Daté de moins de 15 jours. Il dit si la voiture est gagée ou si une opposition bloque la vente."),
            VisitItem(id: "remis", title: "Papiers remis", how: "Carte grise barrée, datée et signée, certificat de cession, et contrôle technique de moins de 6 mois si la voiture a plus de 4 ans."),
            VisitItem(id: "somme", title: "Paiement", how: "Payez quand vous avez les papiers et les clés en main, au nom écrit sur la carte grise ou à l'entreprise vérifiée."),
        ]))
        if !own.isEmpty { out.insert(VisitStep(id: "modele", title: "Propre à ce modèle", items: own), at: 1) }
        return out
    }
}

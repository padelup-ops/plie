import Foundation

// Ce que Tacot remarque dans une annonce. Chaque remarque dit ce qui a été lu, pourquoi ça compte et quoi faire.
// Règle de rédaction : des faits et des vérifications, jamais d'accusation. Tacot ne dit pas qu'un vendeur est malhonnête.

enum Level: Int, Codable, Comparable {
    case alert, caution, info, good
    static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

struct Finding: Identifiable, Equatable {
    let id: String
    let level: Level
    let title: String
    let detail: String
    var action: String? = nil
    var quotes: [String] = []
    var link: String? = nil
    var linkName: String? = nil
}

enum Verdict: Int, Comparable {
    case stop, careful, fine
    static func < (a: Verdict, b: Verdict) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .stop: return "Ne payez rien"
        case .careful: return "Des points à éclaircir"
        case .fine: return "Rien d'alarmant dans l'annonce"
        }
    }
    var advice: String {
        switch self {
        case .stop: return "Plusieurs points sérieux. Ne versez pas un euro et ne vous déplacez pas avant d'avoir des réponses et des preuves."
        case .careful: return "La voiture peut être bonne. Demandez les preuves avant de vous déplacer."
        case .fine: return "L'annonce est cohérente. Il reste à vérifier la voiture et ses papiers."
        }
    }
}

struct Report {
    let listing: Listing
    let verdict: Verdict
    let findings: [Finding]
    let reliability: [ReliabilityRow]
    let faults: [FaultMatch]
    let proofs: [ProofItem]

    var alerts: Int { findings.filter { $0.level == .alert }.count }
    var cautions: Int { findings.filter { $0.level == .caution }.count }
    var received: Int { proofs.filter { listing.proofs[$0.id]?.state == .received }.count }
    var refused: Int { proofs.filter { listing.proofs[$0.id]?.state == .refused }.count }
    var summary: String {
        var parts: [String] = []
        if alerts > 0 { parts.append(Say.plural(alerts, "alerte", "alertes")) }
        if cautions > 0 { parts.append(Say.plural(cautions, "point à vérifier", "points à vérifier")) }
        return parts.isEmpty ? "Aucune alerte" : parts.joined(separator: ", ")
    }
}

enum Rules {
    static func report(_ ad: Listing, others: [Listing] = [], knowledge: Knowledge, today: Date = Date()) -> Report {
        let faults = knowledge.faults(ad), rows = knowledge.reliability(ad)
        let proofs = Proofs.needed(ad, faults: faults, today: today)
        var found = contradictions(ad) + money(ad) + seller(ad, others) + car(ad, faults) + papers(ad, today) + documents(ad, today) + payment(ad)
            + Follow.findings(ad, today: Day(today)) + Follow.twins(ad, others)
        let missing = proofs.filter { ad.proofs[$0.id]?.state == .refused }
        if !missing.isEmpty {
            found.append(Finding(id: "refus", level: missing.count > 1 ? .alert : .caution,
                                 title: missing.count > 1 ? "\(missing.count) preuves refusées" : "Une preuve refusée",
                                 detail: "Le vendeur n'a pas voulu fournir : " + Say.list(missing.map { $0.title.lowercasedFirst }) + ".",
                                 action: "Demandez pourquoi. Sans réponse claire, passez à une autre voiture."))
        }
        let problems = ad.visit.filter { $0.value == .problem }.count
        if problems > 0 {
            found.append(Finding(id: "visite", level: problems > 2 ? .alert : .caution, title: Say.plural(problems, "souci noté pendant la visite", "soucis notés pendant la visite"),
                                 detail: "Retrouvez-les dans l'onglet Visite.", action: "Faites chiffrer la réparation avant de négocier."))
        }
        found.sort { $0.level < $1.level }
        let alerts = found.filter { $0.level == .alert }.count, cautions = found.filter { $0.level == .caution }.count
        let verdict: Verdict = alerts >= 2 ? .stop : (alerts == 1 || cautions >= 2) ? .careful : .fine
        return Report(listing: ad, verdict: verdict, findings: found, reliability: rows, faults: faults, proofs: proofs)
    }

    // MARK: L'annonce se contredit

    static func contradictions(_ ad: Listing) -> [Finding] {
        var out: [Finding] = []
        let ask = "Demandez au vendeur ce qui est exact, et la photo du document qui le prouve."
        if ad.fixedFuel == nil, Set(ad.fuels.map(\.value)).count > 1 {
            out.append(Finding(id: "carburant", level: .alert, title: "Deux carburants pour la même voiture",
                               detail: "L'annonce dit à la fois " + Say.list(ad.fuels.map { $0.value.name.lowercased() }) + ". Une voiture n'en a qu'un.",
                               action: ask, quotes: ad.fuels.map(\.quote)))
        }
        if ad.fixedGearbox == nil, Set(ad.gearboxes.map(\.value)).count > 1 {
            out.append(Finding(id: "boite", level: .alert, title: "Deux boîtes de vitesses", detail: "L'annonce parle d'une boîte automatique et d'une boîte manuelle.",
                               action: ask, quotes: ad.gearboxes.map(\.quote)))
        }
        if ad.fixedYear == nil, Set(ad.years.map(\.value)).count > 1 {
            out.append(Finding(id: "annee", level: .alert, title: "Plusieurs années", detail: "L'annonce donne " + Say.list(ad.years.map { String($0.value) }) + ".",
                               action: ask, quotes: ad.years.map(\.quote)))
        }
        let kms = ad.kms.map(\.value)
        if ad.fixedKm == nil, let low = kms.min(), let high = kms.max(), high - low >= 500 {
            out.append(Finding(id: "km", level: Double(high - low) > 0.05 * Double(high) ? .alert : .caution, title: "Plusieurs kilométrages",
                               detail: "L'annonce donne " + Say.list(kms.map(Say.km)) + ".",
                               action: "Demandez une photo du compteur, moteur allumé, avec la date du jour.", quotes: ad.kms.map(\.quote)))
        }
        let prices = ad.prices.map(\.value)
        if ad.fixedPrice == nil, Set(prices).count > 1 {
            out.append(Finding(id: "prix-double", level: .caution, title: "Plusieurs prix", detail: "L'annonce donne " + Say.list(prices.map(Say.euros)) + ".",
                               action: "Faites confirmer le prix par écrit, tous frais compris.", quotes: ad.prices.map(\.quote)))
        }
        if Set(ad.warranties.map(\.value)).count > 1 {
            out.append(Finding(id: "garantie-double", level: .caution, title: "Plusieurs durées de garantie",
                               detail: "L'annonce promet " + Say.list(ad.warranties.map { "\($0.value) mois" }) + ".",
                               action: "Demandez le contrat de garantie : durée, pièces couvertes, nom de l'assureur.", quotes: ad.warranties.map(\.quote)))
        }
        return out
    }

    // MARK: L'argent

    static func median(_ list: [Int]) -> Int {
        let s = list.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    static func money(_ ad: Listing) -> [Finding] {
        var out: [Finding] = []
        if let deposit = ad.deposits.first {
            out.append(Finding(id: "acompte", level: .alert, title: "Un acompte de \(Say.euros(deposit.value)) est demandé",
                               detail: "Dans les fausses ventes, c'est souvent l'acompte qui est perdu. " + (ad.sellerKind == .pro ? Law.deposit : Law.depositPrivate),
                               action: "Ne versez rien avant d'avoir vu et essayé la voiture, et vérifié ses papiers.", quotes: ad.deposits.map(\.quote),
                               link: Law.depositLink, linkName: Law.official))
        }
        if let price = ad.price {
            if ad.comparables.count >= 3 {
                let mid = median(ad.comparables), ratio = Double(price) / Double(max(mid, 1)), gap = Int((abs(1 - ratio) * 100).rounded())
                let base = "Médiane de vos \(ad.comparables.count) annonces comparables : \(Say.euros(mid))."
                if ratio < 0.65 {
                    out.append(Finding(id: "prix", level: .alert, title: "\(gap) % moins cher que les autres", detail: base + " Un tel écart doit s'expliquer : état, kilométrage, papiers.",
                                       action: "Demandez la raison du prix par écrit, puis les preuves."))
                } else if ratio < 0.85 {
                    out.append(Finding(id: "prix", level: .caution, title: "\(gap) % moins cher que les autres", detail: base, action: "Demandez ce qui explique le prix : état, entretien, frais à prévoir."))
                } else if ratio > 1.12 {
                    out.append(Finding(id: "prix", level: .info, title: "\(gap) % plus cher que les autres", detail: base, action: "Négociez, ou faites justifier l'écart par des factures."))
                } else {
                    out.append(Finding(id: "prix", level: .good, title: "Prix dans le marché", detail: base))
                }
            } else if let lowest = ad.comparables.min(), Double(price) < 0.65 * Double(lowest) {
                // Un ou deux prix ne font pas un marché, mais être très en dessous du moins cher se remarque déjà.
                out.append(Finding(id: "prix", level: .alert, title: "Bien moins cher que les autres",
                                   detail: "\(Say.euros(price)), contre \(Say.euros(lowest)) pour \(ad.comparables.count == 1 ? "l'annonce relevée" : "la moins chère des deux annonces relevées"). Un tel écart doit s'expliquer : état, kilométrage, papiers.",
                                   action: "Demandez la raison du prix par écrit, et relevez un troisième prix pour confirmer."))
            } else {
                out.append(Finding(id: "prix", level: .info, title: "Prix à situer", detail: "Relevez au moins 3 annonces comparables : même modèle, même année, kilométrage proche.",
                                   action: "Sur votre site d'annonces, faites une capture des résultats et ajoutez-la dans l'onglet Annonce."))
            }
        }
        if let quote = ad.quote(.installments) {
            out.append(Finding(id: "plusieurs-fois", level: .caution, title: "Paiement en plusieurs fois par le vendeur",
                               detail: Law.installments + (ad.sellerKind == .pro && !ad.deposits.isEmpty ? " " + Law.noMoneyBeforeCredit : ""),
                               action: "Demandez le nom de l'organisme de crédit et l'offre écrite.", quotes: [quote], link: Law.installmentsLink, linkName: Law.official))
        }
        return out
    }

    // MARK: Le vendeur

    static func seller(_ ad: Listing, _ others: [Listing]) -> [Finding] {
        var out: [Finding] = []
        if ad.sellerKind == .pro, ad.siren == nil {
            out.append(Finding(id: "siret", level: .caution, title: "Pas de numéro SIRET dans l'annonce",
                               detail: "Un garage a un numéro SIRET. Plusieurs garages peuvent porter le même nom : seul ce numéro dit lequel vend la voiture.",
                               action: "Demandez-le, puis vérifiez-le dans l'onglet Preuves."))
        }
        if let quote = ad.quote(.onlyMessages) {
            out.append(Finding(id: "messages", level: .caution, title: "Contact par messagerie seulement", detail: "Un compte de réseau social se crée et s'efface en une minute.",
                               action: "Demandez un numéro fixe et une adresse, et appelez le numéro que vous trouvez vous-même.", quotes: [quote]))
        }
        if let quote = ad.quote(.urgency) {
            out.append(Finding(id: "urgence", level: .info, title: "L'annonce vous presse", detail: "L'urgence sert à vous faire sauter des vérifications.", action: "Prenez le temps qu'il vous faut.", quotes: [quote]))
        }
        if let name = ad.seller.map(Reader.fold), name.count > 3 {
            let same = others.filter { $0.id != ad.id && $0.seller.map(Reader.fold) == name && !$0.deposits.isEmpty }
            if !same.isEmpty, !ad.deposits.isEmpty {
                out.append(Finding(id: "meme-vendeur", level: .caution, title: "Même vendeur, même demande d'acompte",
                                   detail: "\(same.count + 1) de vos annonces viennent de ce vendeur, et chacune demande un acompte.",
                                   action: "Vérifiez d'abord le vendeur. Les voitures viendront après."))
            }
        }
        return out
    }

    // MARK: La voiture

    static func car(_ ad: Listing, _ faults: [FaultMatch]) -> [Finding] {
        var out: [Finding] = []
        if let quote = ad.quote(.asIs) {
            out.append(Finding(id: "etat", level: .alert, title: "Voiture vendue en l'état, ou en panne", detail: Law.asIs, action: "Faites chiffrer les réparations par un garage avant toute offre.", quotes: [quote]))
        }
        for m in faults where m.named && m.serious {
            out.append(Finding(id: "panne-" + m.id, level: .caution, title: "Moteur ou boîte à surveiller : \(m.fault.nom)", detail: m.fault.resume, action: "Voyez les preuves à demander dans l'onglet Fiabilité."))
        }
        let doubts = faults.filter { !$0.named }
        if !doubts.isEmpty {
            out.append(Finding(id: "motorisation", level: doubts.contains(where: \.serious) ? .caution : .info, title: "La version exacte manque",
                               detail: "Selon la version, une panne connue peut la concerner : " + Say.list(doubts.map(\.fault.nom), "ou") + ".",
                               action: "Demandez la ligne D.2 de la carte grise ou le nom complet de la version."))
        }
        let blanks = [ad.year == nil ? "l'année" : nil, ad.km == nil ? "le kilométrage" : nil, ad.price == nil ? "le prix" : nil,
                      ad.fuel == nil && ad.fuels.isEmpty ? "le carburant" : nil].compactMap { $0 }
        if !blanks.isEmpty {
            out.append(Finding(id: "manque", level: .caution, title: "Il manque des informations", detail: "Tacot n'a pas trouvé " + Say.list(blanks, "ni") + ".",
                               action: "Complétez avec « Corriger » si l'information figure ailleurs."))
        }
        return out
    }

    // MARK: Les papiers

    static func papers(_ ad: Listing, _ today: Date) -> [Finding] {
        var out: [Finding] = []
        let old = ad.year.map { Day(today).y - $0 >= 4 } ?? true
        if let quote = ad.quote(.noInspection) {
            out.append(Finding(id: "ct", level: .alert, title: "Pas de contrôle technique valable", detail: Law.inspection, action: "Exigez-le avant de payer.", quotes: [quote], link: Law.inspectionLink, linkName: Law.official))
        } else if old, !ad.hasClue(.inspection), ad.proofs["ct"]?.state != .received {
            out.append(Finding(id: "ct", level: .caution, title: "Le contrôle technique n'est pas mentionné", detail: Law.inspection, action: "Demandez une photo du procès-verbal complet, pas seulement la vignette.",
                               link: Law.inspectionLink, linkName: Law.official))
        }
        if let quote = ad.quote(.paperwork) {
            out.append(Finding(id: "papiers", level: .alert, title: "Papiers inhabituels", detail: "Sans carte grise en règle, vous risquez de ne pas pouvoir immatriculer la voiture à votre nom.",
                               action: "N'achetez pas avant d'avoir vu l'original de la carte grise.", quotes: [quote]))
        }
        if ad.sellerKind == .pro, let w = ad.warranties.map(\.value).min() {
            out.append(Finding(id: "garantie", level: .info, title: "Garantie du garage : \(w) mois", detail: Law.warranty, link: Law.warrantyLink, linkName: Law.official))
        }
        if let quote = ad.quote(.imported) {
            out.append(Finding(id: "import", level: .caution, title: "Voiture importée", detail: Law.imported, action: "Demandez les contrôles techniques et les factures du pays d'origine.", quotes: [quote], link: Law.importedLink, linkName: Law.official))
        }
        if let quote = ad.quote(.invoices) {
            out.append(Finding(id: "factures", level: .good, title: "Un entretien suivi est annoncé", detail: "C'est un bon point, s'il est prouvé.", action: "Demandez les photos des factures.", quotes: [quote]))
        }
        return out
    }

    // MARK: Avant de payer

    static func payment(_ ad: Listing) -> [Finding] {
        guard let p = ad.payment else { return [] }
        var out: [Finding] = []
        if p.accounts.count > 1 {
            out.append(Finding(id: "paie-change", level: .alert, title: "Le compte à payer a changé", detail: "Vous avez reçu " + Say.list(p.accounts.map(\.text)) + ".",
                               action: "Ne payez pas. Appelez le vendeur au numéro que vous avez trouvé vous-même, pas à celui du message."))
        }
        if p.broken {
            out.append(Finding(id: "paie-cle", level: .caution, title: "Cet IBAN ne passe pas le contrôle", detail: "Sa clé de contrôle ne correspond pas. Il est mal recopié, ou la photo a été mal lue.",
                               action: "Reprenez une photo nette du RIB. Si le résultat est le même, demandez un nouveau document."))
        }
        if let away = p.accounts.first(where: { $0.country != "FR" && $0.country != "MC" }) {
            out.append(Finding(id: "paie-pays", level: .caution, title: "Le compte n'est pas en France", detail: "Pays du compte : \(PaymentReader.countries[away.country] ?? away.country). C'est permis, et parfois normal. Mais un virement parti à l'étranger est plus difficile à récupérer.",
                               action: "Demandez pourquoi, et payez seulement avec les papiers et les clés en main."))
        }
        if let holder = p.holder, let seller = ad.seller, PaymentReader.sameName(holder, seller) == false {
            out.append(Finding(id: "paie-nom", level: .caution, title: "Le compte porte un autre nom que le vendeur", detail: "Annonce : \(seller). Compte : \(holder). Le nom d'un compte de réseau social peut différer, mais il faut une explication.",
                               action: "Le nom du compte doit être celui de la carte grise, ou celui de l'entreprise vérifiée."))
        }
        // Un acompte déjà écrit dans l'annonce a déjà son alerte.
        for hit in p.asks where hit.ask != .deposit || ad.deposits.isEmpty {
            let (level, title, detail, action) = words(hit.ask)
            out.append(Finding(id: "paie-" + hit.ask.rawValue, level: level, title: title, detail: detail, action: action, quotes: [hit.quote]))
        }
        if !p.accounts.isEmpty, out.isEmpty {
            out.append(Finding(id: "paie-ok", level: .info, title: "L'IBAN est bien formé", detail: "Cela ne dit pas à qui il appartient. " + Law.payee,
                               action: "Tapez le nom exact du vendeur. Si votre banque signale une différence, ne validez pas.", link: Law.payeeLink, linkName: "Lire l'explication de l'Institut national de la consommation"))
        }
        return out
    }

    private static func words(_ ask: MoneyAsk) -> (Level, String, String, String) {
        switch ask {
        case .coupon: return (.alert, "Paiement par coupon ou carte prépayée", "Le code d'un coupon s'utilise tout de suite, sans nom et sans retour possible.", "Refusez. Une voiture ne se paie pas ainsi.")
        case .cash: return (.alert, "Paiement par mandat ou transfert d'espèces", "L'argent se retire en quelques minutes, et ne se rappelle presque jamais.", "Refusez ce moyen de paiement.")
        case .crypto: return (.alert, "Paiement en cryptomonnaie", "Un envoi ne s'annule pas, et aucune banque ne peut le rappeler.", "Refusez ce moyen de paiement.")
        case .friends: return (.caution, "Paiement « entre proches »", "Ce type d'envoi est fait pour la famille et les amis : l'achat n'est pas protégé.", "Refusez, et payez au moment de prendre la voiture.")
        case .newAccount: return (.alert, "On vous annonce un autre compte", "Un changement de compte en cours de route est un piège courant.", "Ne payez pas avant d'avoir appelé le vendeur à un numéro trouvé par vous-même.")
        case .deposit: return (.alert, "Un acompte est demandé par message", "Dans les fausses ventes, c'est souvent l'acompte qui est perdu.", "Ne versez rien avant d'avoir vu et essayé la voiture, et vérifié ses papiers.")
        case .fees: return (.caution, "Des frais sont demandés", "Dans les fausses ventes, des frais de livraison ou de dossier arrivent avant la voiture.", "Ne payez aucun frais avant d'avoir vu la voiture et ses papiers.")
        case .link: return (.caution, "On vous envoie un lien pour payer", "Un faux lien de paiement copie une vraie page pour prendre vos codes.", "N'ouvrez pas ce lien. Passez par l'appli ou le site que vous connaissez.")
        }
    }

    // MARK: Les documents reçus

    static func documents(_ ad: Listing, _ today: Date) -> [Finding] {
        var out: [Finding] = []
        let docs = ad.proofs.values.compactMap(\.facts)
        guard !docs.isEmpty else { return out }
        let readings = docs.flatMap(\.readings)
        if let km = ad.km, let top = readings.max(by: { $0.km < $1.km }), top.km > km + 500 {
            out.append(Finding(id: "doc-km", level: .alert, title: "Un document affiche plus de kilomètres que l'annonce",
                               detail: "Annonce : \(Say.km(km)). Document" + (top.day.map { " du \($0.text)" } ?? "") + " : \(Say.km(top.km)).",
                               action: "Demandez une explication écrite. Les deux ne peuvent pas être justes."))
        }
        let dated = readings.compactMap { r in r.day.map { ($0, r.km) } }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
        for (a, b) in zip(dated, dated.dropFirst()) where b.0 > a.0 && b.1 + 500 < a.1 {
            out.append(Finding(id: "doc-baisse", level: .alert, title: "Le kilométrage baisse avec le temps",
                               detail: "\(Say.km(a.1)) le \(a.0.text), puis \(Say.km(b.1)) le \(b.0.text).", action: "N'achetez pas sans explication prouvée."))
            break
        }
        let plates = Set(docs.compactMap(\.plate) + [ad.plate].compactMap { $0 })
        if plates.count > 1 {
            out.append(Finding(id: "doc-plaque", level: .alert, title: "Plusieurs immatriculations", detail: "Les documents et l'annonce montrent " + Say.list(plates.sorted()) + ".",
                               action: "Vérifiez que chaque document concerne bien cette voiture."))
        }
        if Set(docs.compactMap(\.vin)).count > 1 {
            out.append(Finding(id: "doc-vin", level: .alert, title: "Plusieurs numéros de série", detail: "Les documents ne portent pas le même numéro de série (VIN).", action: "Comparez avec le numéro gravé sur la voiture."))
        }
        for doc in docs where doc.kind == .inspection {
            if doc.critical {
                out.append(Finding(id: "doc-critique", level: .alert, title: "Défaillance critique au contrôle technique", detail: "Le document mentionne une défaillance critique.", action: "Lisez laquelle, et demandez la facture de réparation."))
            } else if doc.major {
                out.append(Finding(id: "doc-majeure", level: .caution, title: "Défaillance majeure au contrôle technique", detail: "Une contre-visite est nécessaire.", action: "Demandez le procès-verbal de la contre-visite."))
            }
            if let day = doc.latest, day.adding(months: 6) < Day(today) {
                out.append(Finding(id: "doc-ct-date", level: .caution, title: "Contrôle technique de plus de 6 mois", detail: "Dernière date lue : \(day.text). " + Law.inspection, action: "Demandez un contrôle récent."))
            }
        }
        return out
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

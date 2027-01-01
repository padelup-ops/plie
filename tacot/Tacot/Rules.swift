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
        case .stop: return tr("Ne payez rien")
        case .careful: return tr("Des points à éclaircir")
        case .fine: return tr("Rien d'alarmant dans l'annonce")
        }
    }
    var advice: String {
        switch self {
        case .stop: return tr("Plusieurs points sérieux. Ne versez pas un euro et ne vous déplacez pas avant d'avoir des réponses et des preuves.")
        case .careful: return tr("La voiture peut être bonne. Demandez les preuves avant de vous déplacer.")
        case .fine: return tr("L'annonce est cohérente. Il reste à vérifier la voiture et ses papiers.")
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
        if alerts > 0 { parts.append(Say.plural(alerts, tr("alerte"), tr("alertes"))) }
        if cautions > 0 { parts.append(Say.plural(cautions, tr("point à vérifier"), tr("points à vérifier"))) }
        return parts.isEmpty ? tr("Aucune alerte") : parts.joined(separator: ", ")
    }
}

enum Rules {
    static func report(_ ad: Listing, others: [Listing] = [], knowledge: Knowledge, today: Date = Date()) -> Report {
        let faults = knowledge.faults(ad), rows = knowledge.reliability(ad)
        let proofs = Proofs.needed(ad, faults: faults, today: today)
        var found = contradictions(ad) + money(ad) + seller(ad, others) + car(ad, faults) + papers(ad, today) + abroad(ad) + documents(ad, today) + payment(ad)
            + Follow.findings(ad, today: Day(today)) + Follow.twins(ad, others)
        let missing = proofs.filter { ad.proofs[$0.id]?.state == .refused }
        if !missing.isEmpty {
            found.append(Finding(id: "refus", level: missing.count > 1 ? .alert : .caution,
                                 title: missing.count > 1 ? tr("{0} preuves refusées", missing.count) : tr("Une preuve refusée"),
                                 detail: tr("Le vendeur n'a pas voulu fournir : {0}.", Say.list(missing.map(\.title.mid))),
                                 action: tr("Demandez pourquoi. Sans réponse claire, passez à une autre voiture.")))
        }
        let problems = ad.visit.filter { $0.value == .problem }.count
        if problems > 0 {
            found.append(Finding(id: "visite", level: problems > 2 ? .alert : .caution, title: Say.plural(problems, tr("souci noté pendant la visite"), tr("soucis notés pendant la visite")),
                                 detail: tr("Retrouvez-les dans l'onglet Visite."), action: tr("Faites chiffrer la réparation avant de négocier.")))
        }
        found.sort { $0.level < $1.level }
        let alerts = found.filter { $0.level == .alert }.count, cautions = found.filter { $0.level == .caution }.count
        let verdict: Verdict = alerts >= 2 ? .stop : (alerts == 1 || cautions >= 2) ? .careful : .fine
        return Report(listing: ad, verdict: verdict, findings: found, reliability: rows, faults: faults, proofs: proofs)
    }

    // MARK: L'annonce se contredit

    static func contradictions(_ ad: Listing) -> [Finding] {
        var out: [Finding] = []
        let ask = tr("Demandez au vendeur ce qui est exact, et la photo du document qui le prouve.")
        if ad.fixedFuel == nil, Set(ad.fuels.map(\.value)).count > 1 {
            out.append(Finding(id: "carburant", level: .alert, title: tr("Deux carburants pour la même voiture"),
                               detail: tr("L'annonce dit à la fois {0}. Une voiture n'en a qu'un.", Say.list(ad.fuels.map(\.value.name.mid))),
                               action: ask, quotes: ad.fuels.map(\.quote)))
        }
        if ad.fixedGearbox == nil, Set(ad.gearboxes.map(\.value)).count > 1 {
            out.append(Finding(id: "boite", level: .alert, title: tr("Deux boîtes de vitesses"), detail: tr("L'annonce parle d'une boîte automatique et d'une boîte manuelle."),
                               action: ask, quotes: ad.gearboxes.map(\.quote)))
        }
        if ad.fixedYear == nil, Set(ad.years.map(\.value)).count > 1 {
            out.append(Finding(id: "annee", level: .alert, title: tr("Plusieurs années"), detail: tr("L'annonce donne {0}.", Say.list(ad.years.map { String($0.value) })),
                               action: ask, quotes: ad.years.map(\.quote)))
        }
        let kms = ad.kms.map(\.value)
        if ad.fixedKm == nil, let low = kms.min(), let high = kms.max(), high - low >= ad.land.slack {
            out.append(Finding(id: "km", level: Double(high - low) > 0.05 * Double(high) ? .alert : .caution, title: tr("Plusieurs kilométrages"),
                               detail: tr("L'annonce donne {0}.", Say.list(kms.map { Say.distance($0, ad.land) })),
                               action: tr("Demandez une photo du compteur, moteur allumé, avec la date du jour."), quotes: ad.kms.map(\.quote)))
        }
        let prices = ad.prices.map(\.value)
        if ad.fixedPrice == nil, Set(prices).count > 1 {
            out.append(Finding(id: "prix-double", level: .caution, title: tr("Plusieurs prix"), detail: tr("L'annonce donne {0}.", Say.list(prices.map { Say.money($0, ad.land) })),
                               action: tr("Faites confirmer le prix par écrit, tous frais compris."), quotes: ad.prices.map(\.quote)))
        }
        if Set(ad.warranties.map(\.value)).count > 1 {
            out.append(Finding(id: "garantie-double", level: .caution, title: tr("Plusieurs durées de garantie"),
                               detail: tr("L'annonce promet {0}.", Say.list(ad.warranties.map { Say.months($0.value) })),
                               action: tr("Demandez le contrat de garantie : durée, pièces couvertes, nom de l'assureur."), quotes: ad.warranties.map(\.quote)))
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
        let law = Law.of(ad.land)
        func money(_ n: Int) -> String { Say.money(n, ad.land) }
        if let deposit = ad.deposits.first {
            out.append(Finding(id: "acompte", level: .alert, title: tr("Un acompte de {0} est demandé", money(deposit.value)),
                               detail: tr("Dans les fausses ventes, c'est souvent l'acompte qui est perdu.") + " " + (ad.sellerKind == .pro ? law.deposit : law.depositPrivate),
                               action: tr("Ne versez rien avant d'avoir vu et essayé la voiture, et vérifié ses papiers."), quotes: ad.deposits.map(\.quote),
                               link: law.depositLink, linkName: law.official))
        } else if let quote = ad.quote(.deposit) {
            out.append(Finding(id: "acompte", level: .alert, title: tr("Un acompte est demandé"),
                               detail: tr("Dans les fausses ventes, c'est souvent l'acompte qui est perdu.") + " " + (ad.sellerKind == .pro ? law.deposit : law.depositPrivate),
                               action: tr("Ne versez rien avant d'avoir vu et essayé la voiture, et vérifié ses papiers."), quotes: [quote],
                               link: law.depositLink, linkName: law.official))
        }
        if let price = ad.price {
            if ad.comparables.count >= 3 {
                let mid = median(ad.comparables), ratio = Double(price) / Double(max(mid, 1)), gap = Int((abs(1 - ratio) * 100).rounded())
                let base = tr("Médiane de vos {0} annonces comparables : {1}.", ad.comparables.count, money(mid))
                if ratio < 0.65 {
                    out.append(Finding(id: "prix", level: .alert, title: tr("{0} % moins cher que les autres", gap), detail: base + " " + tr("Un tel écart doit s'expliquer : état, kilométrage, papiers."),
                                       action: tr("Demandez la raison du prix par écrit, puis les preuves.")))
                } else if ratio < 0.85 {
                    out.append(Finding(id: "prix", level: .caution, title: tr("{0} % moins cher que les autres", gap), detail: base, action: tr("Demandez ce qui explique le prix : état, entretien, frais à prévoir.")))
                } else if ratio > 1.12 {
                    out.append(Finding(id: "prix", level: .info, title: tr("{0} % plus cher que les autres", gap), detail: base, action: tr("Négociez, ou faites justifier l'écart par des factures.")))
                } else {
                    out.append(Finding(id: "prix", level: .good, title: tr("Prix dans le marché"), detail: base))
                }
            } else if let lowest = ad.comparables.min(), Double(price) < 0.65 * Double(lowest) {
                // Un ou deux prix ne font pas un marché, mais être très en dessous du moins cher se remarque déjà.
                out.append(Finding(id: "prix", level: .alert, title: tr("Bien moins cher que les autres"),
                                   detail: (ad.comparables.count == 1 ? tr("{0}, contre {1} pour l'annonce relevée.", money(price), money(lowest)) : tr("{0}, contre {1} pour la moins chère des deux annonces relevées.", money(price), money(lowest)))
                                       + " " + tr("Un tel écart doit s'expliquer : état, kilométrage, papiers."),
                                   action: tr("Demandez la raison du prix par écrit, et relevez un troisième prix pour confirmer.")))
            } else {
                out.append(Finding(id: "prix", level: .info, title: tr("Prix à situer"), detail: tr("Relevez au moins 3 annonces comparables : même modèle, même année, kilométrage proche."),
                                   action: tr("Sur votre site d'annonces, faites une capture des résultats et ajoutez-la dans l'onglet Annonce.")))
            }
        }
        if let quote = ad.quote(.installments) {
            out.append(Finding(id: "plusieurs-fois", level: .caution, title: tr("Paiement en plusieurs fois par le vendeur"),
                               detail: law.installments + (ad.sellerKind == .pro && !ad.deposits.isEmpty ? law.noMoneyBeforeCredit.map { " " + $0 } ?? "" : ""),
                               action: tr("Demandez le nom de l'organisme de crédit et l'offre écrite."), quotes: [quote], link: law.installmentsLink, linkName: law.official))
        }
        return out
    }

    // MARK: Le vendeur

    static func seller(_ ad: Listing, _ others: [Listing]) -> [Finding] {
        var out: [Finding] = []
        if ad.sellerKind == .pro, ad.siren == nil {
            out.append(Finding(id: "siret", level: .caution, title: Law.of(ad.land).companyMissing,
                               detail: Law.of(ad.land).company,
                               action: tr("Demandez-le, puis vérifiez-le dans l'onglet Preuves.")))
        }
        if let quote = ad.quote(.onlyMessages) {
            out.append(Finding(id: "messages", level: .caution, title: tr("Contact par messagerie seulement"), detail: tr("Un compte de réseau social se crée et s'efface en une minute."),
                               action: tr("Demandez un numéro fixe et une adresse, et appelez le numéro que vous trouvez vous-même."), quotes: [quote]))
        }
        if let quote = ad.quote(.urgency) {
            out.append(Finding(id: "urgence", level: .info, title: tr("L'annonce vous presse"), detail: tr("L'urgence sert à vous faire sauter des vérifications."), action: tr("Prenez le temps qu'il vous faut."), quotes: [quote]))
        }
        if let name = ad.seller.map(Reader.fold), name.count > 3 {
            let same = others.filter { $0.id != ad.id && $0.seller.map(Reader.fold) == name && !$0.deposits.isEmpty }
            if !same.isEmpty, !ad.deposits.isEmpty {
                out.append(Finding(id: "meme-vendeur", level: .caution, title: tr("Même vendeur, même demande d'acompte"),
                                   detail: tr("{0} de vos annonces viennent de ce vendeur, et chacune demande un acompte.", same.count + 1),
                                   action: tr("Vérifiez d'abord le vendeur. Les voitures viendront après.")))
            }
        }
        return out
    }

    // MARK: La voiture

    static func car(_ ad: Listing, _ faults: [FaultMatch]) -> [Finding] {
        var out: [Finding] = []
        let law = Law.of(ad.land)
        if let quote = ad.quote(.asIs) {
            out.append(Finding(id: "etat", level: .alert, title: tr("Voiture vendue en l'état, ou en panne"), detail: law.asIs, action: tr("Faites chiffrer les réparations par un garage avant toute offre."), quotes: [quote]))
        }
        if let quote = ad.quote(.damaged) {
            out.append(Finding(id: "accident", level: .caution, title: tr("Un accident ou un gros dommage est annoncé"), detail: law.damaged,
                               action: tr("Demandez les photos d'avant réparation et la facture, et faites contrôler la voiture sur un pont."), quotes: [quote], link: law.damagedLink, linkName: law.official))
        }
        if let quote = ad.quote(.finance) {
            out.append(Finding(id: "credit-en-cours", level: .alert, title: tr("Un crédit est encore en cours sur la voiture"), detail: law.finance,
                               action: tr("Ne payez pas avant d'avoir la preuve écrite que ce crédit est soldé."), quotes: [quote], link: law.financeLink, linkName: law.official))
        }
        for m in faults where m.named && m.serious {
            out.append(Finding(id: "panne-" + m.id, level: .caution, title: tr("Moteur ou boîte à surveiller : {0}", m.fault.nom), detail: m.fault.resume, action: tr("Voyez les preuves à demander dans l'onglet Fiabilité.")))
        }
        let doubts = faults.filter { !$0.named }
        if !doubts.isEmpty {
            out.append(Finding(id: "motorisation", level: doubts.contains(where: \.serious) ? .caution : .info, title: tr("La version exacte manque"),
                               detail: tr("Selon la version, une panne connue peut la concerner : {0}.", Say.list(doubts.map(\.fault.nom), tr("ou"))),
                               action: law.version))
        }
        let blanks = [ad.year == nil ? tr("l'année") : nil, ad.km == nil ? tr("le kilométrage") : nil, ad.price == nil ? tr("le prix") : nil,
                      ad.fuel == nil && ad.fuels.isEmpty ? tr("le carburant") : nil].compactMap { $0 }
        if !blanks.isEmpty {
            out.append(Finding(id: "manque", level: .caution, title: tr("Il manque des informations"), detail: tr("Tacot n'a pas trouvé {0}.", Say.list(blanks, tr("ni"))),
                               action: tr("Complétez avec « Corriger » si l'information figure ailleurs.")))
        }
        return out
    }

    // MARK: Les papiers

    static func papers(_ ad: Listing, _ today: Date) -> [Finding] {
        var out: [Finding] = []
        let law = Law.of(ad.land)
        let old = ad.year.map { Day(today).y - $0 >= law.inspectionFrom } ?? true
        if let quote = ad.quote(.noInspection) {
            out.append(Finding(id: "ct", level: .alert, title: tr("{0} : absent ou plus valable", law.inspectionName), detail: law.inspection, action: tr("Exigez-le avant de payer."), quotes: [quote], link: law.inspectionLink, linkName: law.official))
        } else if old, !ad.hasClue(.inspection), ad.proofs[ad.land == .gb ? "histovec" : "ct"]?.state != .received {
            out.append(Finding(id: "ct", level: .caution, title: tr("{0} : rien dans l'annonce", law.inspectionName), detail: law.inspection, action: law.inspectionAsk,
                               link: law.inspectionLink, linkName: law.official))
        }
        if let quote = ad.quote(.paperwork) {
            out.append(Finding(id: "papiers", level: .alert, title: tr("Papiers inhabituels"), detail: law.papers, action: law.papersAsk, quotes: [quote]))
        }
        if ad.sellerKind == .pro, let w = ad.warranties.map(\.value).min() {
            out.append(Finding(id: "garantie", level: .info, title: tr("Garantie du garage : {0}", Say.months(w)), detail: law.warranty, link: law.warrantyLink, linkName: law.official))
        }
        if let quote = ad.quote(.noWarranty) {
            out.append(Finding(id: "sans-garantie", level: ad.sellerKind == .pro ? .caution : .info, title: tr("« Sans garantie », ou « vendu comme vu »"),
                               detail: ad.sellerKind == .pro ? law.noWarranty : law.noWarrantyPrivate, action: tr("Ne signez pas cette phrase sans l'avoir comprise, et faites contrôler la voiture avant."), quotes: [quote], link: law.warrantyLink, linkName: law.official))
        }
        if let quote = ad.quote(.onBehalf) {
            out.append(Finding(id: "pour-un-client", level: .caution, title: tr("Vente pour le compte d'une autre personne"),
                               detail: tr("Si le garage vend la voiture d'un particulier, c'est avec ce particulier que vous signez. Vos garanties sont alors plus faibles."),
                               action: tr("Demandez par écrit qui est le vendeur sur le contrat, et qui répond en cas de panne."), quotes: [quote]))
        }
        if let quote = ad.quote(.export) {
            out.append(Finding(id: "export", level: .caution, title: tr("Vente pour l'export ou pour les professionnels"), detail: tr("Cette annonce vise un acheteur professionnel, qui n'aura pas les garanties d'un particulier. L'état de la voiture peut l'expliquer."),
                               action: tr("Demandez la liste écrite des défauts connus."), quotes: [quote]))
        }
        if let quote = ad.quote(.imported) {
            out.append(Finding(id: "import", level: .caution, title: tr("Voiture importée"), detail: law.imported, action: tr("Demandez les contrôles techniques et les factures du pays d'origine."), quotes: [quote], link: law.importedLink, linkName: law.official))
        }
        if let quote = ad.quote(.invoices) {
            out.append(Finding(id: "factures", level: .good, title: tr("Un entretien suivi est annoncé"), detail: tr("C'est un bon point, s'il est prouvé."), action: tr("Demandez les photos des factures."), quotes: [quote]))
        }
        return out
    }

    /// L'annonce vient d'un autre pays que celui où l'on cherche.
    static func abroad(_ ad: Listing) -> [Finding] {
        guard ad.land != Land.home else { return [] }
        return [Finding(id: "etranger", level: .info, title: tr("Cette voiture est à vendre {0}", ad.land.place),
                        detail: tr("Tacot applique les règles de ce pays. Pour la ramener {0}, il faudra des plaques de transit, une nouvelle immatriculation et parfois une taxe.", Land.home.place)
                            + (ad.land == .gb || Land.home == .gb ? " " + tr("Entre le Royaume-Uni et l'Union européenne, il y a aussi une douane.") : ""),
                        action: tr("Demandez le certificat de conformité européen, et chiffrez ces frais avant de négocier."))]
    }

    // MARK: Avant de payer

    static func payment(_ ad: Listing) -> [Finding] {
        guard let p = ad.payment else { return [] }
        var out: [Finding] = []
        let law = Law.of(ad.land)
        if p.accounts.count > 1 {
            out.append(Finding(id: "paie-change", level: .alert, title: tr("Le compte à payer a changé"), detail: tr("Vous avez reçu {0}.", Say.list(p.accounts.map(\.text))),
                               action: tr("Ne payez pas. Appelez le vendeur au numéro que vous avez trouvé vous-même, pas à celui du message.")))
        }
        if p.broken {
            out.append(Finding(id: "paie-cle", level: .caution, title: tr("Cet IBAN ne passe pas le contrôle"), detail: tr("Sa clé de contrôle ne correspond pas. Il est mal recopié, ou la photo a été mal lue."),
                               action: tr("Reprenez une photo nette du RIB. Si le résultat est le même, demandez un nouveau document.")))
        }
        if let away = p.accounts.first(where: { $0.country != ad.land.bank && !(ad.land == .fr && $0.country == "MC") }) {
            out.append(Finding(id: "paie-pays", level: .caution, title: tr("Le compte n'est pas {0}", ad.land.place), detail: tr("Pays du compte : {0}. C'est permis, et parfois normal. Mais un virement parti à l'étranger est plus difficile à récupérer.", PaymentReader.country(away.country)),
                               action: tr("Demandez pourquoi, et payez seulement avec les papiers et les clés en main.")))
        }
        if let holder = p.holder, let seller = ad.seller, PaymentReader.sameName(holder, seller) == false {
            out.append(Finding(id: "paie-nom", level: .caution, title: tr("Le compte porte un autre nom que le vendeur"), detail: tr("Annonce : {0}. Compte : {1}. Le nom d'un compte de réseau social peut différer, mais il faut une explication.", seller, holder),
                               action: tr("Comparez ce nom avec celui du vendeur sur ce papier : {0}. Un garage reçoit l'argent au nom de l'entreprise vérifiée.", law.registrationName)))
        }
        // Un acompte déjà écrit dans l'annonce a déjà son alerte.
        for hit in p.asks where hit.ask != .deposit || ad.deposits.isEmpty {
            let (level, title, detail, action) = words(hit.ask)
            out.append(Finding(id: "paie-" + hit.ask.rawValue, level: level, title: title, detail: detail, action: action, quotes: [hit.quote]))
        }
        if !p.accounts.isEmpty, out.isEmpty {
            out.append(Finding(id: "paie-ok", level: .info, title: p.accounts.contains { $0.start.count > 2 } ? tr("L'IBAN est bien formé") : tr("Un compte bancaire a été lu"), detail: tr("Cela ne dit pas à qui il appartient.") + " " + law.payee,
                               action: tr("Tapez le nom exact du vendeur. Si votre banque signale une différence, ne validez pas."), link: law.payeeLink, linkName: law.payeeName))
        }
        return out
    }

    private static func words(_ ask: MoneyAsk) -> (Level, String, String, String) {
        switch ask {
        case .coupon: return (.alert, tr("Paiement par coupon ou carte prépayée"), tr("Le code d'un coupon s'utilise tout de suite, sans nom et sans retour possible."), tr("Refusez. Une voiture ne se paie pas ainsi."))
        case .cash: return (.alert, tr("Paiement par mandat ou transfert d'espèces"), tr("L'argent se retire en quelques minutes, et ne se rappelle presque jamais."), tr("Refusez ce moyen de paiement."))
        case .crypto: return (.alert, tr("Paiement en cryptomonnaie"), tr("Un envoi ne s'annule pas, et aucune banque ne peut le rappeler."), tr("Refusez ce moyen de paiement."))
        case .friends: return (.caution, tr("Paiement « entre proches »"), tr("Ce type d'envoi est fait pour la famille et les amis : l'achat n'est pas protégé."), tr("Refusez, et payez au moment de prendre la voiture."))
        case .newAccount: return (.alert, tr("On vous annonce un autre compte"), tr("Un changement de compte en cours de route est un piège courant."), tr("Ne payez pas avant d'avoir appelé le vendeur à un numéro trouvé par vous-même."))
        case .deposit: return (.alert, tr("Un acompte est demandé par message"), tr("Dans les fausses ventes, c'est souvent l'acompte qui est perdu."), tr("Ne versez rien avant d'avoir vu et essayé la voiture, et vérifié ses papiers."))
        case .fees: return (.caution, tr("Des frais sont demandés"), tr("Dans les fausses ventes, des frais de livraison ou de dossier arrivent avant la voiture."), tr("Ne payez aucun frais avant d'avoir vu la voiture et ses papiers."))
        case .link: return (.caution, tr("On vous envoie un lien pour payer"), tr("Un faux lien de paiement copie une vraie page pour prendre vos codes."), tr("N'ouvrez pas ce lien. Passez par l'appli ou le site que vous connaissez."))
        }
    }

    // MARK: Les documents reçus

    static func documents(_ ad: Listing, _ today: Date) -> [Finding] {
        var out: [Finding] = []
        let docs = ad.proofs.values.compactMap(\.facts), law = Law.of(ad.land)
        func distance(_ n: Int) -> String { Say.distance(n, ad.land) }
        guard !docs.isEmpty else { return out }
        let readings = docs.flatMap(\.readings)
        if let km = ad.km, let top = readings.max(by: { $0.km < $1.km }), top.km > km + ad.land.slack {
            out.append(Finding(id: "doc-km", level: .alert, title: tr("Un document affiche plus de kilomètres que l'annonce"),
                               detail: top.day.map { tr("Annonce : {0}. Document du {1} : {2}.", distance(km), $0.text, distance(top.km)) } ?? tr("Annonce : {0}. Document : {1}.", distance(km), distance(top.km)),
                               action: tr("Demandez une explication écrite. Les deux ne peuvent pas être justes.")))
        }
        let dated = readings.compactMap { r in r.day.map { ($0, r.km) } }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
        for (a, b) in zip(dated, dated.dropFirst()) where b.0 > a.0 && b.1 + ad.land.slack < a.1 {
            out.append(Finding(id: "doc-baisse", level: .alert, title: tr("Le kilométrage baisse avec le temps"),
                               detail: tr("{0} le {1}, puis {2} le {3}.", distance(a.1), a.0.text, distance(b.1), b.0.text), action: tr("N'achetez pas sans explication prouvée.")))
            break
        }
        let plates = Set(docs.compactMap(\.plate) + [ad.plate].compactMap { $0 })
        if plates.count > 1 {
            out.append(Finding(id: "doc-plaque", level: .alert, title: tr("Plusieurs immatriculations"), detail: tr("Les documents et l'annonce montrent {0}.", Say.list(plates.sorted())),
                               action: tr("Vérifiez que chaque document concerne bien cette voiture.")))
        }
        if Set(docs.compactMap(\.vin)).count > 1 {
            out.append(Finding(id: "doc-vin", level: .alert, title: tr("Plusieurs numéros de série"), detail: tr("Les documents ne portent pas le même numéro de série (VIN)."), action: tr("Comparez avec le numéro gravé sur la voiture.")))
        }
        for doc in docs where doc.kind == .histovec && ad.land == .be {
            if let end = doc.until, end < Day(today) {
                out.append(Finding(id: "doc-carpass", level: .caution, title: tr("Ce Car-Pass n'est plus valable"), detail: tr("Il était valable jusqu'au {0}.", end.text) + " " + tr("Un Car-Pass ne vaut que deux mois."), action: tr("Demandez-en un nouveau avant de conclure.")))
            }
            if doc.accidentCheck == true {
                out.append(Finding(id: "doc-accident", level: .alert, title: tr("Un contrôle après accident reste à faire"), detail: tr("Le Car-Pass le dit. Il ne raconte pas l'accident."), action: tr("Demandez le rapport d'expertise et le certificat de ce contrôle avant de payer.")))
            }
            if doc.imported == true, !ad.hasClue(.imported) {
                out.append(Finding(id: "doc-import", level: .caution, title: tr("Importée, mais l'annonce ne le dit pas"), detail: tr("Le Car-Pass indique une voiture importée d'occasion. Des relevés étrangers peuvent y manquer."), action: tr("Demandez les contrôles techniques et les factures du pays d'origine.")))
            }
        }
        for doc in docs where doc.kind == .inspection || (ad.land == .gb && doc.kind == .histovec) {
            if doc.counterDoubt == true {
                out.append(Finding(id: "doc-compteur", level: .alert, title: tr("Le rapport doute du compteur"), detail: tr("« Nicht plausibel » : le kilométrage relevé ne colle pas avec le contrôle d'avant."), action: tr("Demandez les rapports précédents et une explication écrite.")))
            }
            if doc.critical {
                out.append(Finding(id: "doc-critique", level: .alert, title: tr("{0} : défaillance critique", law.inspectionName), detail: tr("Le document mentionne une défaillance critique."), action: tr("Lisez laquelle, et demandez la facture de réparation.")))
            } else if doc.major {
                out.append(Finding(id: "doc-majeure", level: .caution, title: tr("{0} : défaillance majeure", law.inspectionName), detail: tr("Une contre-visite est nécessaire."), action: tr("Demandez le procès-verbal de la contre-visite.")))
            }
            if let end = doc.until, end < Day(today) {
                out.append(Finding(id: "doc-ct-date", level: .caution, title: tr("{0} : date dépassée", law.inspectionName), detail: tr("Il était valable jusqu'au {0}.", end.text) + " " + law.inspection, action: tr("Demandez un contrôle récent.")))
            } else if let day = doc.latest, day.adding(months: law.inspectionMonths) < Day(today) {
                out.append(Finding(id: "doc-ct-date", level: .caution, title: tr("{0} : plus de {1} mois", law.inspectionName, law.inspectionMonths), detail: tr("Dernière date lue : {0}.", day.text) + " " + law.inspection, action: tr("Demandez un contrôle récent.")))
            }
        }
        return out
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

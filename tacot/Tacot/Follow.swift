import Foundation

// Suivre une annonce dans le temps : la même annonce, capturée plus tard, ne dit pas toujours la même chose.

/// Ce que l'annonce affichait un jour donné.
struct Snapshot: Codable, Equatable {
    var day: Day
    var price: Int?
    var km: Int?
}

enum Follow {
    enum Failure: Error { case otherCar(String) }

    /// Une valeur n'est retenue que si l'annonce n'en donnait qu'une : une contradiction n'est pas un changement.
    static func snapshot(_ ad: Listing, _ day: Day) -> Snapshot {
        func only(_ list: [Mention<Int>]) -> Int? { Set(list.map(\.value)).count == 1 ? list[0].value : nil }
        return Snapshot(day: day, price: only(ad.prices), km: only(ad.kms))
    }

    /// Remplace l'annonce par sa version du jour, sans rien perdre du travail déjà fait.
    static func refresh(_ old: Listing, with new: Listing, today: Date = Date()) throws -> Listing {
        if let a = old.make, let b = new.make, a != b { throw Failure.otherCar(new.carName) }
        if let a = old.model, let b = new.model, a != b { throw Failure.otherCar(new.carName) }
        var out = new
        out.keep(from: old)
        out.images = old.images + new.images
        let before = old.history.isEmpty ? [snapshot(old, Day(old.added))] : old.history
        out.history = before + [snapshot(new, Day(today))]
        // Une correction faite à la main ne vaut plus si l'annonce affiche un nouveau chiffre.
        if let p = new.prices.first?.value, p != old.prices.first?.value { out.fixedPrice = nil }
        if let k = new.kms.first?.value, k != old.kms.first?.value { out.fixedKm = nil }
        // La nouvelle capture ne montre peut-être qu'un morceau de l'annonce : le reste vient de l'ancienne.
        if out.years.isEmpty { out.years = old.years }
        if out.kms.isEmpty { out.kms = old.kms }
        if out.prices.isEmpty { out.prices = old.prices }
        if out.fuels.isEmpty { out.fuels = old.fuels }
        if out.gearboxes.isEmpty { out.gearboxes = old.gearboxes }
        if out.warranties.isEmpty { out.warranties = old.warranties }
        // Un acompte demandé une fois compte encore, même si la phrase a disparu.
        if out.deposits.isEmpty { out.deposits = old.deposits }
        for hit in old.clues where !out.hasClue(hit.clue) { out.clues.append(hit) }
        out.trim = out.trim ?? old.trim
        out.seller = out.seller ?? old.seller
        out.platform = out.platform ?? old.platform
        out.plate = out.plate ?? old.plate
        if new.text.count * 2 < old.text.count { out.text = new.text + "\n\n" + old.text }
        return out
    }

    static func findings(_ ad: Listing, today: Day) -> [Finding] {
        var out: [Finding] = []
        let kms = ad.history.compactMap { s in s.km.map { (s.day, $0) } }
        for (a, b) in zip(kms, kms.dropFirst()) where b.1 + ad.land.slack < a.1 {
            out.append(Finding(id: "suivi-km", level: .alert, title: tr("Le kilométrage de l'annonce a baissé"),
                               detail: tr("{0} le {1}, puis {2} le {3}.", Say.distance(a.1, ad.land), a.0.text, Say.distance(b.1, ad.land), b.0.text),
                               action: tr("Demandez une photo du compteur et ce document : {0}. Gardez vos deux captures.", Law.of(ad.land).inspectionName)))
            break
        }
        let prices = ad.history.compactMap { s in s.price.map { (s.day, $0) } }
        if let first = prices.first, let last = prices.last, first.1 != last.1 {
            let gap = Say.money(abs(last.1 - first.1), ad.land), line = tr("{0} le {1}, puis {2} le {3}.", Say.money(first.1, ad.land), first.0.text, Say.money(last.1, ad.land), last.0.text)
            out.append(last.1 < first.1
                ? Finding(id: "suivi-prix", level: .info, title: tr("Le prix a baissé de {0}", gap), detail: line, action: tr("Le vendeur veut vendre : c'est le moment de négocier, preuves en main."))
                : Finding(id: "suivi-prix", level: .caution, title: tr("Le prix a monté de {0}", gap), detail: line, action: tr("Demandez pourquoi, et rappelez le premier prix : vous en avez la capture.")))
        }
        if let first = ad.history.first?.day, let last = ad.history.last?.day, first.adding(months: 1) <= last {
            out.append(Finding(id: "suivi-duree", level: .info, title: tr("En ligne depuis plus d'un mois"), detail: tr("Vous l'avez capturée le {0}, et elle y était encore le {1}.", first.text, last.text),
                               action: tr("Demandez pourquoi elle n'est pas vendue. C'est aussi un argument pour négocier.")))
        }
        return out
    }

    /// La même voiture sous une autre annonce : même modèle, même année, même kilométrage.
    static func twins(_ ad: Listing, _ others: [Listing]) -> [Finding] {
        guard let model = ad.model, let year = ad.year, let km = ad.km else { return [] }
        guard let twin = others.first(where: { $0.id != ad.id && $0.land == ad.land && $0.make == ad.make && $0.model == model && $0.year == year && abs(($0.km ?? -9999) - km) < 200 }) else { return [] }
        let prices = [ad.price, twin.price].compactMap { $0 }
        let gap = Set(prices).count == 2 ? " " + tr("L'une est à {0}, l'autre à {1}.", Say.money(prices.min()!, ad.land), Say.money(prices.max()!, ad.land)) : ""
        return [Finding(id: "jumelle", level: .caution, title: tr("Une autre de vos annonces lui ressemble beaucoup"),
                        detail: tr("Même modèle, même année, même kilométrage.") + gap,
                        action: tr("Comparez les photos. Si c'est la même voiture, demandez à chaque vendeur ce papier : {0}.", Law.of(ad.land).registrationName))]
    }
}

extension Listing {
    /// Reprend d'une version précédente tout ce que l'utilisateur a fait lui-même.
    mutating func keep(from old: Listing) {
        id = old.id
        added = old.added
        land = old.land
        tongue = old.tongue
        fixedYear = old.fixedYear
        fixedKm = old.fixedKm
        fixedPrice = old.fixedPrice
        fixedFuel = old.fixedFuel
        fixedGearbox = old.fixedGearbox
        comparables = old.comparables
        proofs = old.proofs
        payment = old.payment
        history = old.history
        visit = old.visit
        sample = old.sample
        make = make ?? old.make
        model = model ?? old.model
        if sellerKind == .inconnu { sellerKind = old.sellerKind }
        siren = siren ?? old.siren
    }
}

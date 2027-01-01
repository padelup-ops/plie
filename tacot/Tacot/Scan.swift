import Foundation

// Ce que montre l'animation d'analyse : les informations réellement lues, dans l'ordre, et ce qui cloche.
// Et le tri des captures : lesquelles montrent la même voiture. L'écran est dans ScanView.swift.

struct Mark: Identifiable, Equatable {
    let id: String
    let icon: String
    let label: String
    let value: String
    /// Vrai si l'annonce se contredit sur ce point, ou demande de l'argent d'avance.
    let doubt: Bool
    /// Les lignes de l'annonce où c'est écrit.
    let quotes: [String]
}

enum Scan {
    /// Six au plus : de quoi comprendre, sans faire attendre.
    static func marks(_ ad: Listing) -> [Mark] {
        var out: [Mark] = []
        func add<V: Hashable>(_ id: String, _ icon: String, _ label: String, _ list: [Mention<V>], _ text: (V) -> String) {
            guard let first = list.first else { return }
            let doubt = Set(list.map(\.value)).count > 1
            out.append(Mark(id: id, icon: icon, label: label, value: doubt ? Say.list(oneUnit(list.map { text($0.value) }), tr("ou")) : text(first.value), doubt: doubt, quotes: list.map(\.quote)))
        }
        add("prix", "tag.fill", tr("Prix"), ad.prices) { Say.money($0, ad.land) }
        add("km", "gauge.with.needle.fill", tr("Kilométrage"), ad.kms) { Say.distance($0, ad.land) }
        add("annee", "calendar", tr("Année"), ad.years) { String($0) }
        add("carburant", "fuelpump.fill", tr("Carburant"), ad.fuels) { $0.name }
        if let d = ad.deposits.first { out.append(Mark(id: "acompte", icon: "hand.raised.fill", label: tr("Acompte demandé"), value: Say.money(d.value, ad.land), doubt: true, quotes: ad.deposits.map(\.quote))) }
        if let q = ad.quote(.noInspection) { out.append(Mark(id: "ct", icon: "checklist", label: Law.of(ad.land).inspectionName, value: tr("à faire"), doubt: true, quotes: [q])) }
        else if let q = ad.quote(.inspection) { out.append(Mark(id: "ct", icon: "checklist", label: Law.of(ad.land).inspectionName, value: tr("annoncé"), doubt: false, quotes: [q])) }
        add("boite", "gearshape.fill", tr("Boîte"), ad.gearboxes) { $0.name }
        add("garantie", "shield.lefthalf.filled", tr("Garantie"), ad.warranties) { Say.months($0) }
        // Ce qui cloche ne doit jamais manquer.
        while out.count > 6 { out.remove(at: out.lastIndex { !$0.doubt } ?? out.count - 1) }
        return out
    }

    /// « 82 000 ou 79 000 km » : l'unité n'est écrite qu'une fois, pour rester lisible dans une petite case.
    static func oneUnit(_ texts: [String]) -> [String] {
        let cut = texts.map { t in t.lastIndex(where: \.isWhitespace).map { (t[..<$0], t[t.index(after: $0)...]) } }
        guard let unit = cut.last??.1, cut.allSatisfy({ $0?.1 == unit && $0?.0.last?.isNumber == true }), !unit.contains(where: \.isNumber) else { return texts }
        return cut.dropLast().map { String($0!.0) } + texts.suffix(1)
    }

    /// Range les captures par voiture : une page qui continue l'annonce précédente la rejoint, une autre voiture en ouvre une nouvelle.
    static func groups(_ pages: [Listing]) -> [[Int]] {
        struct Known { var model: String?, price: Int?, km: Int? }
        func known(_ ad: Listing) -> Known { Known(model: ad.model.map { (ad.make ?? "") + $0 }, price: ad.prices.first?.value, km: ad.kms.first?.value) }
        var out: [[Int]] = [], last = Known()
        for (i, page) in pages.enumerated() {
            let new = known(page)
            func differs<V: Equatable>(_ a: V?, _ b: V?) -> Bool { a != nil && b != nil && a != b }
            let price = differs(new.price, last.price), km = differs(new.km, last.km)
            // Une page sans nom de modèle est la suite de la précédente, sauf si son prix et son compteur sont ceux d'une autre.
            let other = differs(new.model, last.model) || (price && km) || (new.model != nil && price && new.km == nil)
            if i == 0 || other {
                out.append([i])
                last = new
            } else {
                out[out.count - 1].append(i)
                last = Known(model: last.model ?? new.model, price: last.price ?? new.price, km: last.km ?? new.km)
            }
        }
        return out
    }
}

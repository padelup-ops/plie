import Foundation

// Trois annonces inventées par pays, pour essayer l'appli sans rien importer et pour les captures. Aucun vendeur réel.

enum Samples {
    /// Ce que montrent les exemples d'un pays.
    private struct Show {
        let ads: [[String]]
        let comparables: [[Int]]
        /// Deux messages avec deux comptes différents. Les numéros sont des exemples publics, sans compte derrière.
        let payment: [[String]]
        /// La deuxième annonce, reprise moins cher.
        let cheaper: [String]
        /// Un contrôle technique qui affiche plus de kilomètres que la première annonce.
        let inspection: [String]
    }

    private static func show(_ land: Land) -> Show {
        switch land {
        case .fr: return france
        case .gb: return britain
        case .de: return germany
        case .be: return Lang.app == .nl ? flanders : wallonia
        }
    }

    static func ads(_ land: Land = .home) -> [[String]] { show(land).ads }
    static func inspection(_ land: Land = .home) -> [String] { show(land).inspection }

    static func listings(_ land: Land = .home, today: Date = Date()) -> [Listing] {
        let show = show(land)
        return zip(show.ads, show.comparables).enumerated().map { i, pair in
            var ad = Reader.read(pair.0, land: land, today: today)
            ad.comparables = pair.1
            ad.sample = true
            ad.added = today.addingTimeInterval(Double(-i) * 3600)
            return ad
        }
    }

    static func payment(_ land: Land = .home) -> PaymentFacts {
        let messages = show(land).payment
        var p = PaymentReader.read(messages[0])
        for m in messages.dropFirst() { p.add(PaymentReader.read(m)) }
        return p
    }

    /// La même annonce, reprise 34 jours plus tard et moins cher.
    static func watched(_ ad: Listing, today: Date = Date()) -> Listing {
        var old = ad
        old.added = today.addingTimeInterval(-34 * 86_400)
        return (try? Follow.refresh(old, with: Reader.read(show(ad.land).cheaper, land: ad.land, today: today), today: today)) ?? ad
    }

    // MARK: France

    private static let france = Show(
        ads: [
            ["À SAISIR ! RENAULT CAPTUR AUTOMATIQUE", "AUTO EXEMPLE 75 · Il y a 2 j", "Année : 2018", "Motorisation : Essence", "Kilométrage : 82 000 km",
             "Garantie : 12 mois", "Prix : 5 200 €", "Acompte : 600 € pour réserver", "Paiement en 3 fois possible", "Contactez-nous en message privé",
             "MOTEUR DIESEL", "79.000 KM", "GARANTIE 6 MOIS", "Ajouter un commentaire..."],
            ["leboncoin", "Peugeot 208 1.2 PureTech 82 ch", "9 490 €", "Mise en circulation 03/2018", "71 300 km", "Essence", "Manuelle",
             "Je vends ma voiture, première main. Contrôle technique OK.", "Vendeur particulier"],
            ["leboncoin", "Toyota Yaris Hybride", "10 900 €", "Année 2016", "94 000 km", "Hybride", "Automatique",
             "Contrôle technique de moins de 6 mois, factures et carnet à jour. Je vends ma voiture pour une plus grande.", "Vendeur particulier"],
        ],
        comparables: [[11_900, 12_490, 11_500, 12_990], [9_200, 9_990, 9_700], [10_500, 11_200, 10_990, 11_400]],
        payment: [["Titulaire du compte : M. PAUL MODELE", "IBAN FR76 3000 6000 0112 3456 7890 189"], ["Mon compte est bloqué, prenez cet autre RIB", "IBAN LT12 1000 0111 0100 1000"]],
        cheaper: ["Peugeot 208 1.2 PureTech 82 ch", "8 790 €", "71 300 km"],
        inspection: ["PROCÈS-VERBAL DE CONTRÔLE TECHNIQUE", "Date du contrôle : 14/02/2026", "Immatriculation : AB-123-CD", "Kilométrage relevé : 131 450 km",
                     "Défaillances majeures : néant", "Défaillances critiques : néant"])

    // MARK: Royaume-Uni

    private static let britain = Show(
        ads: [
            ["BARGAIN! RENAULT CAPTUR AUTOMATIC", "EXAMPLE MOTORS LONDON · 2 d", "Year: 2018", "Fuel type: Petrol", "Mileage: 51,000 miles",
             "12 months warranty", "Price: £4,300", "Deposit £500 to reserve", "Pay in 3 instalments", "DM us for details",
             "DIESEL ENGINE", "47,000 MILES", "6 MONTHS WARRANTY", "Add a comment..."],
            ["Peugeot 208 1.2 PureTech 82", "£7,490", "Year 2018", "44,300 miles", "Petrol", "Manual",
             "I'm selling my car, one owner from new. MOT until November 2027.", "Private seller"],
            ["Toyota Yaris Hybrid", "£8,900", "Year 2016", "58,000 miles", "Hybrid", "Automatic",
             "12 months MOT, full service history and invoices. I'm selling my car for a bigger one.", "Private seller"],
        ],
        comparables: [[9_900, 10_490, 9_500, 10_990], [7_200, 7_990, 7_700], [8_500, 9_200, 8_990, 9_400]],
        payment: [["Account name: PAUL MODEL", "Sort code 20-00-00", "Account number 55779911"], ["My account is blocked, please use this other account", "IBAN LT12 1000 0111 0100 1000"]],
        cheaper: ["Peugeot 208 1.2 PureTech 82", "£6,790", "44,300 miles"],
        inspection: ["MOT test certificate", "Date of the test 14.02.2026", "Registration number AB12 CDE", "Mileage 81,450 miles", "Pass"])

    // MARK: Allemagne

    private static let germany = Show(
        ads: [
            ["SCHNÄPPCHEN! RENAULT CAPTUR AUTOMATIK", "AUTO BEISPIEL BERLIN · vor 2 Tagen", "Baujahr: 2018", "Kraftstoff: Benzin", "Kilometerstand: 82.000 km",
             "Garantie: 12 Monate", "Preis: 5.200 €", "Anzahlung: 600 € zur Reservierung", "Ratenzahlung möglich", "Infos per Privatnachricht",
             "DIESELMOTOR", "79.000 KM", "6 MONATE GARANTIE", "Kommentieren..."],
            ["Peugeot 208 1.2 PureTech 82", "9.490 €", "Erstzulassung 03/2018", "71.300 km", "Benzin", "Schaltgetriebe",
             "Ich verkaufe mein Auto, 1. Hand. TÜV neu.", "Privatanbieter"],
            ["Toyota Yaris Hybrid", "10.900 €", "Erstzulassung 05/2016", "94.000 km", "Hybrid", "Automatik",
             "HU/AU neu, scheckheftgepflegt, alle Rechnungen vorhanden. Ich verkaufe mein Auto, weil wir ein größeres brauchen.", "Privatanbieter"],
        ],
        comparables: [[11_900, 12_490, 11_500, 12_990], [9_200, 9_990, 9_700], [10_500, 11_200, 10_990, 11_400]],
        payment: [["Kontoinhaber: PAUL MUSTER", "IBAN DE89 3704 0044 0532 0130 00"], ["Mein Konto ist gesperrt, bitte nehmen Sie dieses andere Konto", "IBAN LT12 1000 0111 0100 1000"]],
        cheaper: ["Peugeot 208 1.2 PureTech 82", "8.790 €", "71.300 km"],
        inspection: ["Prüfbericht Hauptuntersuchung", "Datum der Untersuchung 14.02.2026", "Amtliches Kennzeichen B-XY 123", "Kilometerstand 131.450 km", "ohne festgestellte Mängel"])

    // MARK: Belgique

    private static let wallonia = Show(
        ads: [
            ["À SAISIR ! RENAULT CAPTUR AUTOMATIQUE", "AUTO EXEMPLE BRUXELLES · Il y a 2 j", "Année : 2018", "Carburant : Essence", "Kilométrage : 82.000 km",
             "Garantie : 12 mois", "Prix : 5.200 €", "Acompte : 600 € pour réserver", "Paiement en 3 fois possible", "Contactez-nous en message privé",
             "MOTEUR DIESEL", "79.000 KM", "GARANTIE 6 MOIS", "Ajouter un commentaire..."],
            ["2ememain", "Peugeot 208 1.2 PureTech 82 ch", "9.490 €", "Première immatriculation 03/2018", "71.300 km", "Essence", "Manuelle",
             "Je vends ma voiture, premier propriétaire. Contrôle technique OK.", "Vendeur particulier"],
            ["2ememain", "Toyota Yaris Hybride", "10.900 €", "Année 2016", "94.000 km", "Hybride", "Automatique",
             "Car-Pass et contrôle technique pour la vente, factures et carnet à jour. Je vends ma voiture pour une plus grande.", "Vendeur particulier"],
        ],
        comparables: [[11_900, 12_490, 11_500, 12_990], [9_200, 9_990, 9_700], [10_500, 11_200, 10_990, 11_400]],
        payment: [["Titulaire du compte : M. PAUL MODELE", "IBAN BE68 5390 0754 7034"], ["Mon compte est bloqué, prenez cet autre compte", "IBAN LT12 1000 0111 0100 1000"]],
        cheaper: ["Peugeot 208 1.2 PureTech 82 ch", "8.790 €", "71.300 km"],
        inspection: ["CERTIFICAT DE CONTRÔLE TECHNIQUE", "Date du contrôle : 14/02/2026", "Plaque : 1-ABC-123", "Kilométrage : 131.450 km"])

    private static let flanders = Show(
        ads: [
            ["KOOPJE! RENAULT CAPTUR AUTOMAAT", "AUTO VOORBEELD GENT · 2 d", "Bouwjaar: 2018", "Brandstof: Benzine", "Kilometerstand: 82.000 km",
             "Garantie: 12 maanden", "Prijs: 5.200 €", "Voorschot: 600 € om te reserveren", "Betaling in 3 keer mogelijk", "Stuur ons een privébericht",
             "DIESELMOTOR", "79.000 KM", "6 MAANDEN GARANTIE", "Reageren..."],
            ["2dehands", "Peugeot 208 1.2 PureTech 82 pk", "9.490 €", "Eerste inschrijving 03/2018", "71.300 km", "Benzine", "Manueel",
             "Ik verkoop mijn auto, eerste eigenaar. Gekeurd voor verkoop.", "Particuliere verkoper"],
            ["2dehands", "Toyota Yaris Hybride", "10.900 €", "Bouwjaar 2016", "94.000 km", "Hybride", "Automaat",
             "Car-Pass en keuring voor verkoop, facturen en onderhoudsboekje aanwezig. Ik verkoop mijn auto voor een grotere.", "Particuliere verkoper"],
        ],
        comparables: [[11_900, 12_490, 11_500, 12_990], [9_200, 9_990, 9_700], [10_500, 11_200, 10_990, 11_400]],
        payment: [["Rekeninghouder: PAUL MODEL", "IBAN BE68 5390 0754 7034"], ["Mijn rekening is geblokkeerd, gebruik deze andere rekening", "IBAN LT12 1000 0111 0100 1000"]],
        cheaper: ["Peugeot 208 1.2 PureTech 82 pk", "8.790 €", "71.300 km"],
        inspection: ["KEURINGSBEWIJS", "Datum van de keuring: 14/02/2026", "Nummerplaat: 1-ABC-123", "Kilometerstand: 131.450 km"])
}

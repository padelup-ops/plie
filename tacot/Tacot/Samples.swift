import Foundation

// Trois annonces inventées, pour essayer l'appli sans rien importer et pour les captures. Aucun vendeur réel.

enum Samples {
    static let ads: [[String]] = [
        ["À SAISIR ! RENAULT CAPTUR AUTOMATIQUE", "AUTO EXEMPLE 75 · Il y a 2 j", "Année : 2018", "Motorisation : Essence", "Kilométrage : 82 000 km",
         "Garantie : 12 mois", "Prix : 5 200 €", "Acompte : 600 € pour réserver", "Paiement en 3 fois possible", "Contactez-nous en message privé",
         "MOTEUR DIESEL", "79.000 KM", "GARANTIE 6 MOIS", "Ajouter un commentaire..."],
        ["leboncoin", "Peugeot 208 1.2 PureTech 82 ch", "9 490 €", "Mise en circulation 03/2018", "71 300 km", "Essence", "Manuelle",
         "Je vends ma voiture, première main. Contrôle technique OK.", "Vendeur particulier"],
        ["leboncoin", "Toyota Yaris Hybride", "10 900 €", "Année 2016", "94 000 km", "Hybride", "Automatique",
         "Contrôle technique de moins de 6 mois, factures et carnet à jour. Je vends ma voiture pour une plus grande.", "Vendeur particulier"],
    ]
    static let comparables: [[Int]] = [[11_900, 12_490, 11_500, 12_990], [9_200, 9_990, 9_700], [10_500, 11_200, 10_990, 11_400]]

    static func listings(today: Date = Date()) -> [Listing] {
        zip(ads, comparables).enumerated().map { i, pair in
            var ad = Reader.read(pair.0, today: today)
            ad.comparables = pair.1
            ad.sample = true
            ad.added = today.addingTimeInterval(Double(-i) * 3600)
            return ad
        }
    }

    /// Des messages inventés, avec deux RIB différents. Les IBAN sont des exemples publics, sans compte derrière.
    static let payment: PaymentFacts = {
        var p = PaymentReader.read(["Titulaire du compte : M. PAUL MODELE", "IBAN FR76 3000 6000 0112 3456 7890 189"])
        p.add(PaymentReader.read(["Mon compte est bloqué, prenez cet autre RIB", "IBAN LT12 1000 0111 0100 1000"]))
        return p
    }()

    /// La même annonce, reprise 34 jours plus tard et 700 € moins cher.
    static func watched(_ ad: Listing, today: Date = Date()) -> Listing {
        var old = ad
        old.added = today.addingTimeInterval(-34 * 86_400)
        return (try? Follow.refresh(old, with: Reader.read(["Peugeot 208 1.2 PureTech 82 ch", "8 790 €", "71 300 km"], today: today), today: today)) ?? ad
    }

    /// Un contrôle technique inventé, qui affiche plus de kilomètres que l'annonce du Captur.
    static let inspection = ["PROCÈS-VERBAL DE CONTRÔLE TECHNIQUE", "Date du contrôle : 14/02/2026", "Immatriculation : AB-123-CD", "Kilométrage relevé : 131 450 km",
                             "Défaillances majeures : néant", "Défaillances critiques : néant"]
}

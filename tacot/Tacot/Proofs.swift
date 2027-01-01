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
    /// Un service officiel où l'acheteur vérifie lui-même.
    var link: String? = nil
    var linkName: String? = nil
}

/// Les papiers d'une voiture, qui changent d'un pays à l'autre.
struct Papers {
    let company: ProofItem
    /// L'historique officiel. Aucun en Allemagne.
    var history: ProofItem? = nil
    let imported: ProofItem
    /// Rien au Royaume-Uni : l'historique des MOT dit déjà tout.
    var inspection: ProofItem? = nil
    let registration: ProofItem
    /// À vérifier sur place, avant de regarder la voiture.
    let arrival: [VisitItem]
    /// À vérifier avant de payer.
    let handover: [VisitItem]
    /// Les questions propres au pays, ajoutées au message.
    var questions: [String] = []

    static func of(_ land: Land) -> Papers {
        switch land {
        case .fr: return france
        case .gb: return britain
        case .de: return germany
        case .be: return belgium
        }
    }

    private static var france: Papers {
        Papers(
            company: ProofItem(id: "siret", title: tr("Le numéro SIRET du garage"), ask: tr("le numéro SIRET et l'adresse exacte du garage"),
                               why: tr("Il dit quelle entreprise vend vraiment la voiture."),
                               look: tr("Entrez-le dans « Vérifier le garage ». Le nom, l'adresse et l'activité doivent correspondre."), readable: false),
            history: ProofItem(id: "histovec", title: tr("Le rapport HistoVec"), ask: tr("le lien du rapport HistoVec (gratuit, sur histovec.interieur.gouv.fr)"),
                               why: tr("Ce rapport de l'État vient des fichiers d'immatriculation. Seul le propriétaire peut le créer."),
                               look: tr("Il montre les propriétaires, un gage, une opposition ou un vol, et les kilométrages des contrôles techniques. « Aucun sinistre » ne veut pas dire « jamais accidentée ».")),
            imported: ProofItem(id: "import", title: tr("Les papiers d'importation"), ask: tr("la carte grise française ou, à défaut, le quitus fiscal, et les contrôles techniques du pays d'origine"),
                                why: tr("Une voiture importée a une première vie que les fichiers français ne racontent pas toujours."),
                                look: tr("Le kilométrage du dernier contrôle étranger doit être inférieur à celui de l'annonce.")),
            inspection: ProofItem(id: "ct", title: tr("Le contrôle technique complet"), ask: tr("la photo de toutes les pages du dernier contrôle technique"),
                                  why: tr("Il donne le kilométrage à une date sûre et la liste des défauts."),
                                  look: tr("Vérifiez la date, le kilométrage, l'immatriculation et les défaillances.")),
            registration: ProofItem(id: "carte-grise", title: tr("La carte grise"), ask: tr("la photo de la carte grise, nom et adresse cachés"),
                                    why: tr("Elle donne la version exacte, le carburant et la date de première mise en circulation."),
                                    look: tr("Ligne B : première mise en circulation. Ligne D.2 : version. Ligne P.3 : carburant.")),
            arrival: [
                VisitItem(id: "vin", title: tr("Numéro de série"), how: tr("Le numéro gravé sur la voiture (bas du pare-brise ou montant de porte) doit être celui de la carte grise, ligne E.")),
                VisitItem(id: "nom", title: tr("Nom du vendeur"), how: tr("Le nom sur la carte grise doit être celui du vendeur, ou le garage doit prouver qu'il l'a achetée.")),
            ],
            handover: [
                VisitItem(id: "gage", title: tr("Certificat de situation administrative"), how: tr("Daté de moins de 15 jours. Il dit si la voiture est gagée ou si une opposition bloque la vente.")),
                VisitItem(id: "remis", title: tr("Papiers remis"), how: tr("Carte grise barrée, datée et signée, certificat de cession, et contrôle technique de moins de 6 mois si la voiture a plus de 4 ans.")),
                VisitItem(id: "somme", title: tr("Paiement"), how: tr("Payez quand vous avez les papiers et les clés en main, au nom écrit sur la carte grise ou à l'entreprise vérifiée.")),
            ])
    }

    private static var britain: Papers {
        Papers(
            company: ProofItem(id: "siret", title: tr("Le numéro de société du garage"), ask: tr("le nom, l'adresse et le numéro Companies House du garage, s'il en a un"),
                               why: tr("Il dit quelle entreprise vend vraiment la voiture."),
                               look: tr("Entrez-le dans « Vérifier le garage ». Un indépendant n'a pas de numéro : comparez alors son nom et son adresse."), readable: false),
            history: ProofItem(id: "histovec", title: tr("L'historique des MOT"), ask: tr("le numéro de plaque, pour consulter l'historique des MOT"),
                               why: tr("Il est gratuit et vous n'avez besoin que de la plaque. Il donne chaque contrôle, ses défauts et le kilométrage du jour."),
                               look: tr("Le kilométrage doit monter d'un MOT à l'autre. Ajoutez une capture : Tacot la compare à l'annonce."),
                               link: "https://www.gov.uk/check-mot-history", linkName: tr("Consulter l'historique des MOT")),
            imported: ProofItem(id: "import", title: tr("Les papiers d'importation"), ask: tr("la preuve de déclaration aux impôts (NOVA), le certificat de conformité ou d'approbation, et les contrôles du pays d'origine"),
                                why: tr("Une voiture importée a une première vie que les MOT ne racontent pas."),
                                look: tr("Vérifiez si le compteur est en miles ou en kilomètres. Un mile fait 1,6 km.")),
            registration: ProofItem(id: "carte-grise", title: tr("Le V5C (« log book »)"), ask: tr("la date du V5C et le nombre d'anciens propriétaires déclarés (je verrai l'original sur place)"),
                                    why: tr("Le gouvernement conseille aux vendeurs de ne pas envoyer de photo du V5C : voyez-le sur place."),
                                    look: tr("La date doit être celle de la fiche gratuite de la DVLA. L'original porte le filigrane « DVL »."), readable: false,
                                    link: "https://www.gov.uk/get-vehicle-information-from-dvla", linkName: tr("Ouvrir la fiche de la DVLA")),
            arrival: [
                VisitItem(id: "vin", title: tr("Numéro de série"), how: tr("Le numéro gravé sur la voiture (bas du pare-brise ou montant de porte) doit être celui du V5C.")),
                VisitItem(id: "nom", title: tr("Nom et adresse du vendeur"), how: tr("Voyez un particulier chez lui : l'adresse doit être celle du V5C. Un garage doit prouver qu'il a acheté la voiture.")),
            ],
            handover: [
                VisitItem(id: "gage", title: tr("Crédit, vol, épave"), how: tr("Aucun fichier gratuit ne le dit. Un contrôle privé payant (jusqu'à 20 £ environ) montre un crédit en cours, un vol ou un classement en épave.")),
                VisitItem(id: "remis", title: tr("Papiers remis"), how: tr("Vous repartez avec le volet vert « new keeper » du V5C, le MOT, un reçu signé et les clés. Le vendeur prévient la DVLA.")),
                VisitItem(id: "taxe", title: tr("Taxe et assurance"), how: tr("La taxe ne suit pas la voiture. Payez la vôtre et assurez-vous avant de rouler.")),
                VisitItem(id: "somme", title: tr("Paiement"), how: tr("Payez la personne nommée sur le V5C, ou l'entreprise vérifiée, quand vous avez les papiers et les clés en main.")),
            ],
            questions: [tr("Y a-t-il un crédit en cours sur la voiture ? A-t-elle déjà été classée en épave par une assurance ?")])
    }

    private static var germany: Papers {
        Papers(
            company: ProofItem(id: "siret", title: tr("Les mentions légales du garage"), ask: tr("le nom exact et l'adresse du garage, avec son numéro de registre ou de TVA s'il en a un"),
                               why: tr("Elles disent quelle entreprise vend vraiment la voiture."),
                               look: tr("Cherchez-la dans « Vérifier le garage ». Un petit commerce peut ne pas être au registre : comparez alors son nom et son adresse."), readable: false),
            history: nil,
            imported: ProofItem(id: "import", title: tr("Les papiers d'importation"), ask: tr("le certificat de conformité (COC), la Teil II allemande et les contrôles techniques du pays d'origine"),
                                why: tr("Une voiture importée a une première vie que les papiers allemands ne racontent pas."),
                                look: tr("Le kilométrage du dernier contrôle étranger doit être inférieur à celui de l'annonce.")),
            inspection: ProofItem(id: "ct", title: tr("Le dernier rapport HU (TÜV)"), ask: tr("la photo de toutes les pages du dernier rapport HU (TÜV)"),
                                  why: tr("Il donne le kilométrage à une date sûre et la liste des défauts."),
                                  look: tr("« Nicht plausibel » veut dire que le compteur ne colle pas avec le contrôle d'avant. Une HU faite depuis le 25 novembre 2025 se vérifie en ligne, avec les codes du rapport."),
                                  link: "https://www.kba-online.de/dub/", linkName: tr("Vérifier le rapport au KBA")),
            registration: ProofItem(id: "carte-grise", title: tr("La Zulassungsbescheinigung"), ask: tr("la photo de la Zulassungsbescheinigung Teil I, nom et adresse cachés, et la confirmation que vous avez l'original de la Teil II"),
                                    why: tr("La Teil I décrit la voiture. La Teil II dit combien de personnes l'ont eue avant."),
                                    look: tr("Case B : première immatriculation. Case D.3 : modèle. Case P.3 : carburant. Cases 2.1 et 2.2 : codes de la version.")),
            arrival: [
                VisitItem(id: "vin", title: tr("Numéro de série"), how: tr("Le numéro gravé sur la voiture doit être celui des deux papiers, case E.")),
                VisitItem(id: "nom", title: tr("Nom du vendeur"), how: tr("Le nom sur la Teil II doit être celui de sa carte d'identité. Sinon, demandez une procuration écrite. Un garage doit prouver qu'il a acheté la voiture.")),
                VisitItem(id: "franchise", title: tr("Avant l'essai"), how: tr("Demandez si la voiture est assurée, et écrivez qui paie la franchise en cas d'accident.")),
            ],
            handover: [
                VisitItem(id: "gage", title: tr("Crédit, vol, compteur"), how: tr("Un particulier peut obtenir gratuitement le relevé de sa voiture au KBA et vous le montrer. Ne payez jamais un rapport par un lien reçu.")),
                VisitItem(id: "remis", title: tr("Papiers remis"), how: tr("Contrat signé, Teil I et Teil II originales, rapport HU avec ses codes, toutes les clés, carnet et factures.")),
                VisitItem(id: "taxe", title: tr("Immatriculation et assurance"), how: tr("Demandez un numéro eVB à votre assureur et immatriculez la voiture à votre nom dans la semaine. Si elle est déjà désimmatriculée, il faut une plaque provisoire pour rouler.")),
                VisitItem(id: "somme", title: tr("Paiement"), how: tr("Payez sur place, contre les clés et les papiers. Un virement instantané ne s'annule pas : vérifiez votre plafond la veille.")),
            ],
            questions: [tr("Y a-t-il un crédit en cours sur la voiture ? A-t-elle déjà eu un accident ?")])
    }

    private static var belgium: Papers {
        Papers(
            company: ProofItem(id: "siret", title: tr("Le numéro d'entreprise du garage"), ask: tr("le numéro d'entreprise (BCE) et l'adresse exacte du garage"),
                               why: tr("Il dit quelle entreprise vend vraiment la voiture."),
                               look: tr("Entrez-le dans « Vérifier le garage ». Le nom, l'adresse et le statut doivent correspondre."), readable: false),
            history: ProofItem(id: "histovec", title: tr("Le Car-Pass"), ask: tr("le Car-Pass (de 2 mois au maximum)"),
                               why: tr("Tout vendeur doit vous le remettre, au plus tard quand vous concluez la vente. Sans lui, vous pouvez demander l'annulation de la vente et votre argent."),
                               look: tr("Les kilométrages doivent monter d'une date à l'autre. Le document n'est valable que deux mois : son numéro se vérifie en ligne."),
                               link: Lang.current == .nl ? "https://www.car-pass.be/nl/particulieren/ik-wil-een-occasie-kopen/test-de-echtheid-van-je-car-pass" : "https://www.car-pass.be/fr/particuliers/je-veux-acheter-une-occasion/verifiez-lauthenticite-de-votre-car-pass",
                               linkName: tr("Vérifier un Car-Pass")),
            imported: ProofItem(id: "import", title: tr("Les papiers d'importation"), ask: tr("la preuve du signal E705 de la douane, et les contrôles techniques du pays d'origine"),
                                why: tr("Une voiture importée a une première vie que le Car-Pass ne raconte pas toujours."),
                                look: tr("Le kilométrage du dernier contrôle étranger doit être inférieur à celui de l'annonce.")),
            inspection: ProofItem(id: "ct", title: tr("Le contrôle technique « occasion »"), ask: tr("la photo du certificat de contrôle technique et du rapport « occasion », s'il existe"),
                                  why: tr("Il donne l'état de la voiture. Selon votre région, il est nécessaire pour l'immatriculer."),
                                  look: tr("Un certificat rouge demande des réparations et un nouveau passage. « Interdit à la circulation » : la voiture ne peut pas rouler.")),
            registration: ProofItem(id: "carte-grise", title: tr("Le certificat d'immatriculation"), ask: tr("la photo des deux parties du certificat d'immatriculation, nom et adresse cachés"),
                                    why: tr("Il donne la version exacte, le carburant et la date de première immatriculation."),
                                    look: tr("Ligne B : première immatriculation. Ligne D.2 : version. Ligne P.3 : carburant. Ligne I : depuis quand le vendeur a la voiture.")),
            arrival: [
                VisitItem(id: "vin", title: tr("Numéro de châssis"), how: tr("Le numéro gravé sur la voiture doit être celui du certificat d'immatriculation (ligne E) et du Car-Pass.")),
                VisitItem(id: "nom", title: tr("Nom du vendeur"), how: tr("Le même nom doit figurer sur le certificat d'immatriculation et la carte d'identité. Un garage doit prouver qu'il a acheté la voiture.")),
            ],
            handover: [
                VisitItem(id: "gage", title: tr("Crédit ou leasing"), how: tr("Demandez la facture d'achat. Si la voiture était à crédit ou en leasing, demandez la preuve que tout est payé.")),
                VisitItem(id: "remis", title: tr("Papiers remis"), how: tr("Les deux parties du certificat d'immatriculation, le Car-Pass, le certificat de contrôle technique, la demande d'immatriculation (formulaire rose) et le contrat signé en deux exemplaires.")),
                VisitItem(id: "taxe", title: tr("Plaque et assurance"), how: tr("Le vendeur garde sa plaque. Assurez la voiture et faites-la immatriculer avant de rouler. La taxe de votre région est à votre charge.")),
                VisitItem(id: "somme", title: tr("Paiement"), how: tr("Payez quand vous avez les papiers et les clés en main, au nom vérifié. Avec un professionnel, pas plus de 3 000 € en espèces.")),
            ],
            questions: [tr("Y a-t-il un crédit ou un leasing en cours sur la voiture ?")])
    }
}

enum Proofs {
    static func needed(_ ad: Listing, faults: [FaultMatch], today: Date = Date()) -> [ProofItem] {
        let papers = Papers.of(ad.land)
        var out: [ProofItem] = []
        let old = ad.year.map { Day(today).y - $0 >= Law.of(ad.land).inspectionFrom } ?? true
        if ad.sellerKind == .pro { out.append(papers.company) }
        if let history = papers.history { out.append(history) }
        if ad.hasClue(.imported) { out.append(papers.imported) }
        if old, let inspection = papers.inspection { out.append(inspection) }
        out.append(papers.registration)
        for m in faults.filter(\.named).prefix(3) {
            guard let first = m.fault.a_demander.first else { continue }
            out.append(ProofItem(id: "panne-" + m.id, title: tr("Entretien : {0}", m.fault.nom), ask: ask(first),
                                 why: m.fault.resume, look: tr("La date et le kilométrage de la facture doivent être cohérents avec l'annonce.")))
        }
        out.append(ProofItem(id: "factures", title: tr("Les factures d'entretien"), ask: tr("les photos des dernières factures d'entretien"),
                             why: tr("Un carnet tamponné ne suffit pas. Une facture dit ce qui a été fait, quand, et à quel kilométrage."),
                             look: tr("Le kilométrage doit monter d'une facture à l'autre.")))
        out.append(ProofItem(id: "compteur", title: tr("Le compteur, aujourd'hui"), ask: tr("une photo du compteur, contact mis"),
                             why: tr("Les kilomètres de l'annonce doivent être ceux de la voiture."), look: tr("Aucun voyant rouge ou orange ne doit rester allumé moteur en marche."), readable: false))
        out.append(ProofItem(id: "video", title: tr("Un démarrage à froid en vidéo"), ask: tr("une courte vidéo du démarrage moteur froid, avec la plaque visible au début"),
                             why: tr("Elle montre que la voiture existe et que le vendeur l'a sous la main."),
                             look: tr("Écoutez les claquements des premières secondes et regardez la fumée."), readable: false))
        if !ad.warranties.isEmpty, ad.sellerKind != .particulier {
            out.append(ProofItem(id: "contrat-garantie", title: tr("Le contrat de garantie"), ask: tr("le contrat de garantie (durée, pièces couvertes, nom de l'assureur)"),
                                 why: tr("« Garantie » seul ne veut rien dire."), look: tr("Cherchez les exclusions, le plafond par réparation et la part à votre charge.")))
        }
        if ad.hasClue(.installments) {
            out.append(ProofItem(id: "credit", title: tr("L'offre de paiement en plusieurs fois"), ask: tr("l'offre écrite pour le paiement en plusieurs fois, avec le nom de l'organisme"),
                                 why: tr("Un crédit a un prêteur, un coût et un contrat."), look: tr("Le nom du prêteur et le coût total doivent être écrits.")))
        }
        return out
    }

    /// « La facture de X : elle est exigée… » → « la facture de X ».
    private static func ask(_ s: String) -> String {
        (s.replacingOccurrences(of: " : ", with: ": ").components(separatedBy: ": ").first ?? s).mid.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    /// Le message à envoyer au vendeur, dans la langue de l'annonce : poli, court, et qui ne laisse pas de place à l'acompte.
    static func message(_ ad: Listing, _ faults: [FaultMatch], in tongue: Lang? = nil, today: Date = Date()) -> String {
        Lang.$scoped.withValue(tongue ?? ad.tongue) { letter(ad, needed(ad, faults: faults, today: today)) }
    }

    private static func letter(_ ad: Listing, _ items: [ProofItem]) -> String {
        let open = items.filter { ad.proofs[$0.id]?.state != .received }
        let name = ad.make == nil && ad.model == nil ? nil : ad.carName
        let car = [name, ad.year.map(String.init)].compactMap { $0 }.joined(separator: " ")
        var text = tr("Bonjour,") + "\n\n" + (car.isEmpty ? tr("Votre voiture m'intéresse.") : tr("Votre {0} m'intéresse.", car)) + " " + tr("Avant de me déplacer, pouvez-vous m'envoyer :") + "\n"
        text += open.map { "- " + $0.ask }.joined(separator: "\n")
        var questions = Papers.of(ad.land).questions
        if ad.trim == nil { questions.append(tr("Quelle est la version exacte (moteur et puissance) ?")) }
        if ad.fixedFuel == nil, Set(ad.fuels.map(\.value)).count > 1 { questions.append(tr("Est-elle {0} ? L'annonce dit les deux.", Say.list(ad.fuels.map(\.value.name.mid), tr("ou")))) }
        if ad.fixedKm == nil, Set(ad.kms.map(\.value)).count > 1 { questions.append(tr("A-t-elle {0} ?", Say.list(ad.kms.map { Say.distance($0.value, ad.land) }, tr("ou")))) }
        if Set(ad.warranties.map(\.value)).count > 1 { questions.append(tr("La garantie est-elle de {0} mois ?", Say.list(ad.warranties.map { "\($0.value)" }, tr("ou")))) }
        if !questions.isEmpty { text += "\n\n" + questions.joined(separator: "\n") }
        text += "\n\n" + (ad.deposits.isEmpty ? tr("Je paierai après avoir vu et essayé la voiture.") : tr("Je ne verse pas d'acompte avant d'avoir vu et essayé la voiture."))
        return text + "\n\n" + tr("Merci d'avance.")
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
        let papers = Papers.of(ad.land)
        var own: [VisitItem] = []
        for m in faults.filter({ $0.named || $0.serious }).prefix(3) {
            for (i, x) in m.fault.a_verifier_sur_place.prefix(2).enumerated() {
                own.append(VisitItem(id: "p-\(m.id)-\(i)", title: m.fault.nom, how: x))
            }
        }
        for w in reliability.first?.weak ?? [] where !w.look.isEmpty { own.append(VisitItem(id: "f-" + w.id, title: w.name, how: w.look)) }
        var out = [
            VisitStep(id: "papiers", title: tr("Avant de regarder la voiture"), items: papers.arrival + [
                VisitItem(id: "lieu", title: tr("Lieu de vente"), how: tr("L'adresse doit exister et porter le nom du garage. Évitez les parkings.")),
            ]),
            VisitStep(id: "froid", title: tr("Moteur froid"), items: [
                VisitItem(id: "capot", title: tr("Capot froid"), how: tr("Posez la main dessus à l'arrivée. S'il est chaud, un démarrage difficile a pu être caché.")),
                VisitItem(id: "demarrage", title: tr("Démarrage"), how: tr("Démarrez vous-même. Écoutez les cinq premières secondes : pas de claquement.")),
                VisitItem(id: "voyants", title: tr("Voyants"), how: tr("Contact mis, ils s'allument tous. Moteur en marche, ils s'éteignent tous.")),
                VisitItem(id: "fumee", title: tr("Fumée"), how: tr("Bleue : huile. Blanche et épaisse qui dure : liquide de refroidissement.")),
                VisitItem(id: "huile", title: tr("Bouchon d'huile"), how: tr("Moteur arrêté, dévissez-le : pas de mousse couleur café au lait.")),
            ]),
            VisitStep(id: "tour", title: tr("Le tour de la voiture"), items: [
                VisitItem(id: "peinture", title: tr("Teintes et espaces"), how: tr("À la lumière du jour, la couleur et les espaces entre les éléments doivent être réguliers.")),
                VisitItem(id: "vitres", title: tr("Vitres"), how: tr("Chaque vitre porte une date. Une vitre plus récente que les autres se justifie.")),
                VisitItem(id: "pneus", title: tr("Pneus"), how: tr("Usure égale sur la largeur. Les 4 derniers chiffres après DOT donnent la semaine et l'année.")),
                VisitItem(id: "sol", title: tr("Dessous"), how: tr("Pas de goutte d'huile ou de liquide sous la voiture après l'essai.")),
                VisitItem(id: "usure", title: tr("Usure et kilométrage"), how: tr("Volant lisse, pédales usées et siège affaissé collent mal avec peu de kilomètres.")),
            ]),
            VisitStep(id: "route", title: tr("Sur la route"), items: [
                VisitItem(id: "droit", title: tr("Ligne droite"), how: tr("Sur une route plate, volant tenu légèrement : la voiture ne tire pas.")),
                VisitItem(id: "boite", title: tr("Boîte de vitesses"), how: ad.gearbox == .automatique ? tr("Passages doux, sans à-coup ni patinage, à froid puis à chaud. Essayez aussi la marche arrière.") : tr("Toutes les vitesses passent sans craquer. L'embrayage ne prend pas tout en haut de la pédale.")),
                VisitItem(id: "freins", title: tr("Freins"), how: tr("Un freinage franc, sans vibration ni sifflement.")),
                VisitItem(id: "clim", title: tr("Climatisation et électronique"), how: tr("Froid en deux minutes. Essayez vitres, écran, caméra, prise de recharge.")),
            ]),
        ]
        out.append(VisitStep(id: "payer", title: tr("Avant de payer"), items: papers.handover))
        if !own.isEmpty { out.insert(VisitStep(id: "modele", title: tr("Propre à ce modèle"), items: own), at: 1) }
        return out
    }
}

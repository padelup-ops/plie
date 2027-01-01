import Foundation

// Pages d'information : aide en cas de doute, confidentialité, conditions, mentions légales, sources.
// Le site reprend ces textes tels quels (tools/site/main.swift).

/// L'identité de l'éditeur, exigée par la loi (LCEN, articles 1-1 et 19) et par l'App Store dans l'Union européenne.
/// À remplir avant la mise en vente : tools/site/main.swift dit ce qui manque.
enum Publisher {
    static let name = ""
    static let status = ""
    static let address = ""
    static let phone = ""
    static let registration = ""
    static let mediator = ""
    static let email = "hfreecsapple@gmail.com"

    static var lines: String {
        [name, status, address, phone, registration].filter { !$0.isEmpty }.joined(separator: "\n") + (name.isEmpty ? "" : "\n") + email
    }
}

struct LegalBlock {
    var title: String? = nil
    var text: String? = nil
    var link: String? = nil
    var linkName: String? = nil
}

enum LegalPage: String, CaseIterable, Identifiable {
    case help, privacy, terms, notice, sources
    var id: String { rawValue }

    static var updated: String { tr("1er janvier 2027") }

    var title: String {
        switch self {
        case .help: return tr("Doute ou argent versé")
        case .privacy: return tr("Confidentialité")
        case .terms: return tr("Conditions")
        case .notice: return tr("Mentions légales")
        case .sources: return tr("Sources et licences")
        }
    }

    func blocks(_ land: Land) -> [LegalBlock] {
        switch self {
        case .help:
            return [
                LegalBlock(title: tr("Vous avez déjà versé de l'argent"), text: tr("Appelez votre banque tout de suite et demandez si le paiement peut être bloqué ou rappelé. Gardez tout : l'annonce, les messages, le nom du compte, la preuve du paiement. Ne versez rien de plus, même si l'on vous promet un remboursement.")),
                LegalBlock(title: tr("Avant un virement"), text: Law.of(land).payee + " " + tr("Tapez le nom exact du vendeur. Si votre banque signale une différence, ne validez pas, même si le vendeur insiste."), link: Law.of(land).payeeLink, linkName: Law.of(land).payeeName),
            ] + Self.contacts(land)
        case .privacy:
            return [
                LegalBlock(text: tr("Mise à jour : {0}.", Self.updated)),
                LegalBlock(title: tr("En bref"), text: tr("Pas de compte, pas de publicité, pas de mesure d'audience, pas de serveur à nous. Vos captures et vos annonces restent sur votre iPhone.")),
                LegalBlock(title: tr("Vos captures et vos documents"), text: tr("Vous choisissez les images avec le sélecteur de photos d'Apple : Tacot ne voit pas le reste de votre photothèque. Le texte est lu sur l'iPhone, avec l'outil d'Apple. Les images et le texte sont gardés dans le dossier de l'appli, protégé par le code de votre iPhone. Ils peuvent faire partie de votre sauvegarde iCloud, si vous l'avez activée.")),
                LegalBlock(title: tr("Un compte bancaire ou un message du vendeur"), text: tr("Il est lu sur l'iPhone. Tacot garde le nom du titulaire, et seulement les quatre premiers et les quatre derniers caractères du compte. L'image n'est pas gardée.")),
                LegalBlock(title: tr("Le dossier et la sauvegarde"), text: tr("Ces fichiers sont créés quand vous le demandez, et vont où vous le décidez. Le dossier PDF ne reprend ni le nom du vendeur, ni la plaque, ni le compte bancaire. La sauvegarde contient tout : gardez-la pour vous.")),
                LegalBlock(title: tr("La seule chose qui sort"), text: tr("Quand vous appuyez sur « Chercher » pour vérifier un garage français, le nom ou le numéro tapé est envoyé à l'Annuaire des Entreprises de l'État (recherche-entreprises.api.gouv.fr). Comme pour tout site, votre adresse IP lui est visible. Dans les autres pays, Tacot ouvre le registre officiel dans votre navigateur, avec ce que vous avez tapé (pour l'Allemagne, le nom est seulement copié, à vous de le coller). Rien d'autre n'est envoyé : ni l'annonce, ni l'image."), link: "https://annuaire-entreprises.data.gouv.fr/vie-privee", linkName: tr("Confidentialité de l'Annuaire des Entreprises")),
                LegalBlock(title: tr("L'achat"), text: tr("Apple gère le paiement. Nous ne recevons ni votre nom, ni votre carte.")),
                LegalBlock(title: tr("Effacer"), text: tr("Supprimez une annonce depuis sa page, ou toutes dans Réglages. Supprimer l'appli efface aussi tout ce qu'elle contient.")),
                LegalBlock(title: tr("Vos droits"), text: tr("Nous ne détenons aucune donnée sur vous. Pour toute question : {0}. Vous pouvez aussi saisir l'autorité de votre pays : {1}.", Publisher.email, Self.authority(land).name), link: Self.authority(land).link, linkName: tr("Site de l'autorité")),
            ]
        case .terms:
            return [
                LegalBlock(text: tr("Mise à jour : {0}.", Self.updated)),
                LegalBlock(title: tr("Ce que fait Tacot"), text: tr("Tacot lit une annonce, relève ce qui se contredit ou ce qui manque, et rappelle des règles et des pannes connues. C'est une aide à la décision. Ce n'est ni une expertise, ni un contrôle technique, ni un conseil juridique.")),
                LegalBlock(title: tr("Ce que Tacot ne peut pas faire"), text: tr("Il ne voit pas la voiture. Il peut mal lire une image. Il ne dit pas si un document est authentique, ni si un vendeur est honnête. Un IBAN bien formé peut appartenir à n'importe qui. Une annonce sans alerte peut cacher un problème, et une annonce avec alertes peut être sincère. Voyez la voiture, essayez-la et vérifiez les originaux avant de payer.")),
                LegalBlock(title: tr("Votre usage"), text: tr("Tacot sert à vos propres achats. Ne vous en servez pas pour accuser quelqu'un en public. Le message au vendeur est une proposition : relisez-le, c'est vous qui l'envoyez.")),
                LegalBlock(title: tr("Le Pass"), text: tr("Le Pass est un achat unique. Il n'y a pas d'abonnement. Il ouvre la comparaison et l'analyse complète de toutes vos voitures, sur tous les appareils liés à votre compte Apple. Le prix, taxes comprises, est affiché par l'App Store avant l'achat.")),
                LegalBlock(title: tr("Remboursement et rétractation"), text: tr("Apple traite l'achat et les demandes de remboursement ou d'annulation."), link: "https://reportaproblem.apple.com", linkName: tr("Demander un remboursement à Apple")),
                LegalBlock(title: tr("Garantie légale"), text: tr("La garantie légale de conformité des contenus numériques s'applique. Si une fonction ne marche pas, écrivez à {0}.", Publisher.email)),
                LegalBlock(title: tr("Litige"), text: tr("Écrivez-nous d'abord.") + (Publisher.mediator.isEmpty ? "" : " " + tr("Sans solution, vous pouvez saisir gratuitement le médiateur de la consommation : {0}.", Publisher.mediator)) + " " + tr("Le droit français s'applique, sans vous priver des protections de votre pays de résidence.")),
            ]
        case .notice:
            return [
                LegalBlock(title: tr("Éditeur"), text: Publisher.lines),
                LegalBlock(title: tr("Directeur de la publication"), text: Publisher.name.isEmpty ? tr("L'éditeur") : Publisher.name),
                LegalBlock(title: tr("Distribution"), text: tr("App Store, Apple Distribution International Ltd., Hollyhill Industrial Estate, Hollyhill, Cork, Irlande.")),
                LegalBlock(title: tr("Marques"), text: tr("Les noms de marques et de modèles servent seulement à désigner les voitures. Ils appartiennent à leurs propriétaires. Tacot n'est lié à aucun constructeur, à aucun site d'annonces et à aucune administration.")),
            ]
        case .sources:
            return [
                LegalBlock(title: tr("Contrôles techniques"), text: tr("DVSA, Anonymised MOT tests and results, année 2024, Grande-Bretagne. Calculs de Tacot. Un contrôle ne vaut que pour le jour où il est fait. La DVSA n'a pas validé ces calculs.\n\nContains public sector information licensed under the Open Government Licence v3.0."), link: "https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/", linkName: tr("Open Government Licence v3.0")),
                LegalBlock(text: tr("Pour chaque modèle, Tacot compare les échecs au premier passage à ceux de toutes les voitures du même âge et du même kilométrage. Il n'affiche rien sous 600 voitures contrôlées."), link: "https://open.data.dvsa.gov.uk/mot-anonymised/index.html", linkName: tr("Données de la DVSA")),
                LegalBlock(title: tr("Pannes connues"), text: tr("Chaque fiche donne ses sources, à ouvrir dans l'onglet Fiabilité. Une panne connue ne touche pas toutes les voitures du modèle.")),
                LegalBlock(title: tr("Entreprises"), text: tr("Annuaire des Entreprises et base Sirene (Insee), consultés en direct. Licence Ouverte 2.0."), link: "https://annuaire-entreprises.data.gouv.fr", linkName: tr("Annuaire des Entreprises")),
                LegalBlock(title: tr("Règles de droit"), text: tr("{0}. Consultés le {1}. La page officielle est liée sous les règles principales.", Self.rules(land), Self.updated)),
            ]
        }
    }

    // MARK: Ce qui change d'un pays à l'autre

    /// À qui s'adresser en cas de problème.
    private static func contacts(_ land: Land) -> [LegalBlock] {
        switch land {
        case .fr:
            return [
                LegalBlock(title: tr("Vous ne savez pas par où commencer"), text: tr("17Cyber vous oriente, gratuitement, à toute heure."), link: "https://17cyber.gouv.fr", linkName: tr("Ouvrir 17Cyber")),
                LegalBlock(title: tr("Le vendeur en ligne ne répond plus"), text: tr("THESEE permet de signaler, ou de porter plainte en ligne, pour une fraude liée à un achat sur internet."), link: "https://www.service-public.gouv.fr/particuliers/vosdroits/F34000", linkName: tr("THESEE : comment faire")),
                LegalBlock(title: tr("Un paiement par carte que vous n'avez pas fait"), text: tr("Faites opposition, puis signalez-le sur Perceval. Ce service ne sert pas pour un virement que vous avez envoyé vous-même."), link: "https://www.masecurite.interieur.gouv.fr/fr/demarches-en-ligne/signaler-fraude-carte-bancaire-perceval", linkName: tr("Ouvrir Perceval")),
                LegalBlock(title: tr("Un problème avec un garage"), text: tr("SignalConso transmet votre signalement à la répression des fraudes. Il ne sert pas contre un vendeur particulier."), link: "https://signal.conso.gouv.fr/fr", linkName: tr("Ouvrir SignalConso")),
                LegalBlock(title: tr("Une annonce illicite"), text: tr("PHAROS reçoit les signalements de contenus illicites. Un signalement n'est pas une plainte."), link: "https://www.internet-signalement.gouv.fr", linkName: tr("Ouvrir PHAROS")),
                LegalBlock(title: tr("Danger immédiat"), text: tr("Appelez le 17 ou le 112. Par SMS : 114.")),
            ]
        case .de:
            return [
                LegalBlock(title: tr("Appeler votre banque"), text: tr("Faites-le tout de suite et demandez si le virement peut encore être arrêté. Gardez les messages et les captures."), link: "https://www.polizei-beratung.de/themen-und-tipps/sicherer-autokauf/hilfe-und-kontaktadressen/geld-ueberwiesen/", linkName: tr("Lire les conseils de la police")),
                LegalBlock(title: tr("Bloquer une carte ou un accès bancaire"), text: tr("Appelez le 116 116, jour et nuit. Depuis l'étranger : +49 116 116."), link: "https://www.sperr-notruf.de/", linkName: tr("Ouvrir le Sperr-Notruf")),
                LegalBlock(title: tr("Porter plainte"), text: tr("Au poste de police, ou en ligne auprès de la police de votre Land."), link: "https://www.polizei.de/Polizei/DE/Einrichtungen/Onlinewache/onlinewache_node.html", linkName: tr("Ouvrir la police en ligne")),
                LegalBlock(title: tr("Un litige avec un garage"), text: tr("La Verbraucherzentrale de votre Land conseille les consommateurs. Si le garage est dans un autre pays de l'Union européenne, voyez le Centre européen des consommateurs."), link: "https://www.verbraucherzentrale.de/", linkName: tr("Ouvrir la Verbraucherzentrale")),
                LegalBlock(title: tr("Danger immédiat"), text: tr("Appelez le 110 pour la police, le 112 pour une ambulance ou les pompiers.")),
            ]
        case .be:
            let nl = Lang.current == .nl
            return [
                LegalBlock(title: tr("Bloquer une carte ou un paiement"), text: tr("Appelez Fraudstop (Card Stop) au 078 170 170, jour et nuit. Quelques banques en ligne n'y sont pas : appelez alors la vôtre."), link: nl ? "https://fraudstop.be/" : "https://fraudstop.be/fr/", linkName: tr("Ouvrir Fraudstop")),
                LegalBlock(title: tr("Porter plainte"), text: tr("Allez au bureau de police avec l'annonce, les messages, le numéro de compte et la preuve du paiement.")),
                LegalBlock(title: tr("Signaler la fraude ou un problème avec un garage"), text: tr("ConsumerConnect, le service du SPF Économie, reçoit les signalements. Un signalement n'est pas une plainte."), link: nl ? "https://consumerconnect.be/nl" : "https://consumerconnect.be/fr", linkName: tr("Ouvrir ConsumerConnect")),
                LegalBlock(title: tr("Un message suspect"), text: tr("Transférez-le à {0}, puis effacez-le.", nl ? "verdacht@safeonweb.be" : "suspect@safeonweb.be")),
                LegalBlock(title: tr("Un litige avec un garage"), text: tr("Le Service de Médiation pour le Consommateur peut vous aider si le garage ne répond pas : 02 702 52 20."), link: nl ? "https://consumentenombudsdienst.be/" : "https://mediationconsommateur.be/", linkName: tr("Ouvrir le Service de Médiation")),
                LegalBlock(title: tr("Danger immédiat"), text: tr("Appelez le 101 pour la police, le 112 pour une ambulance ou les pompiers.")),
            ]
        case .gb:
            return [
                LegalBlock(title: tr("Joindre votre vraie banque"), text: tr("Composez le 159. Ce numéro vous met en relation avec votre banque, sans passer par un numéro reçu dans un message."), link: "https://stopscamsuk.org.uk/our-programmes/159-phone-number/", linkName: tr("En savoir plus sur le 159")),
                LegalBlock(title: tr("Se faire rembourser un virement"), text: tr("Si l'on vous a trompé, votre banque doit souvent vous rembourser, jusqu'à 85 000 £. Signalez-le au plus tard 13 mois après le virement. Cela ne couvre pas un désaccord avec un vrai vendeur, ni un virement à l'étranger."), link: "https://www.psr.org.uk/information-for-consumers/app-fraud-reimbursement-protections/", linkName: tr("Lire la règle")),
                LegalBlock(title: tr("Signaler la fraude"), text: tr("Angleterre, pays de Galles et Irlande du Nord : Report Fraud, 0300 123 2040. Écosse : la police, au 101."), link: "https://www.reportfraud.police.uk/", linkName: tr("Ouvrir Report Fraud")),
                LegalBlock(title: tr("Un problème avec un garage"), text: tr("Angleterre et pays de Galles : Citizens Advice, 0808 223 1133. Écosse : Advice Direct Scotland, 0808 164 6000. Irlande du Nord : Consumerline, 0300 123 6262."), link: "https://www.gov.uk/consumer-protection-rights", linkName: tr("Vos droits sur GOV.UK")),
                LegalBlock(title: tr("Danger immédiat"), text: tr("Appelez le 999. Pour joindre la police sans urgence : 101.")),
            ]
        }
    }

    /// L'autorité de protection des données.
    private static func authority(_ land: Land) -> (name: String, link: String) {
        switch land {
        case .be: return Lang.current == .nl ? ("Gegevensbeschermingsautoriteit (GBA)", "https://www.gegevensbeschermingsautoriteit.be/burger") : ("Autorité de protection des données (APD)", "https://www.autoriteprotectiondonnees.be/citoyen")
        case .de: return (tr("celle de votre Land"), "https://www.bfdi.bund.de/DE/Service/Anschriften/Laender/Laender-node.html")
        case .fr: return ("CNIL", "https://www.cnil.fr")
        case .gb: return ("Information Commission (ICO)", "https://ico.org.uk")
        }
    }

    /// Où les règles ont été lues.
    private static func rules(_ land: Land) -> String {
        switch land {
        case .be: return tr("SPF Économie, SPF Mobilité, Car-Pass, GOCA Vlaanderen, Autosécurité et Bruxelles")
        case .de: return tr("KBA, ADAC, Deutsche Bundesbank, conseils de la police (polizei-beratung.de), Verbraucherzentrale et lois fédérales (BGB, StVZO, FZV)")
        case .fr: return tr("service-public.gouv.fr et Code de la consommation")
        case .gb: return tr("GOV.UK, Citizens Advice, FCA, PSR et Trading Standards")
        }
    }
}

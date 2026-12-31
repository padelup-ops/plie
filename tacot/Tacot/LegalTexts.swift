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

    static let updated = "31 décembre 2026"

    var title: String {
        switch self {
        case .help: return "Doute ou argent versé"
        case .privacy: return "Confidentialité"
        case .terms: return "Conditions"
        case .notice: return "Mentions légales"
        case .sources: return "Sources et licences"
        }
    }

    var blocks: [LegalBlock] {
        switch self {
        case .help:
            return [
                LegalBlock(title: "Vous avez déjà versé de l'argent", text: "Appelez votre banque tout de suite et demandez si le paiement peut être bloqué ou rappelé. Gardez tout : l'annonce, les messages, le nom du compte, la preuve du paiement. Ne versez rien de plus, même si l'on vous promet un remboursement."),
                LegalBlock(title: "Avant un virement", text: Law.payee + " Tapez le nom exact du vendeur. Si votre banque signale une différence, ne validez pas, même si le vendeur insiste.", link: Law.payeeLink, linkName: "L'explication de l'Institut national de la consommation"),
                LegalBlock(title: "Vous ne savez pas par où commencer", text: "17Cyber vous oriente, gratuitement, à toute heure.", link: "https://17cyber.gouv.fr", linkName: "Ouvrir 17Cyber"),
                LegalBlock(title: "Le vendeur en ligne ne répond plus", text: "THESEE permet de signaler, ou de porter plainte en ligne, pour une fraude liée à un achat sur internet.", link: "https://www.service-public.gouv.fr/particuliers/vosdroits/F34000", linkName: "THESEE : comment faire"),
                LegalBlock(title: "Un paiement par carte que vous n'avez pas fait", text: "Faites opposition, puis signalez-le sur Perceval. Ce service ne sert pas pour un virement que vous avez envoyé vous-même.", link: "https://www.masecurite.interieur.gouv.fr/fr/demarches-en-ligne/signaler-fraude-carte-bancaire-perceval", linkName: "Ouvrir Perceval"),
                LegalBlock(title: "Un problème avec un garage", text: "SignalConso transmet votre signalement à la répression des fraudes. Il ne sert pas contre un vendeur particulier.", link: "https://signal.conso.gouv.fr/fr", linkName: "Ouvrir SignalConso"),
                LegalBlock(title: "Une annonce illicite", text: "PHAROS reçoit les signalements de contenus illicites. Un signalement n'est pas une plainte.", link: "https://www.internet-signalement.gouv.fr", linkName: "Ouvrir PHAROS"),
                LegalBlock(title: "Danger immédiat", text: "Appelez le 17 ou le 112. Par SMS : 114."),
            ]
        case .privacy:
            return [
                LegalBlock(text: "Mise à jour : \(Self.updated)."),
                LegalBlock(title: "En bref", text: "Pas de compte, pas de publicité, pas de mesure d'audience, pas de serveur à nous. Vos captures et vos annonces restent sur votre iPhone."),
                LegalBlock(title: "Vos captures et vos documents", text: "Vous choisissez les images avec le sélecteur de photos d'Apple : Tacot ne voit pas le reste de votre photothèque. Le texte est lu sur l'iPhone, avec l'outil d'Apple. Les images et le texte sont gardés dans le dossier de l'appli, protégé par le code de votre iPhone. Ils peuvent faire partie de votre sauvegarde iCloud, si vous l'avez activée."),
                LegalBlock(title: "Un RIB ou un message du vendeur", text: "Il est lu sur l'iPhone. Tacot garde le nom du titulaire, et seulement les quatre premiers et les quatre derniers caractères de l'IBAN. L'image n'est pas gardée."),
                LegalBlock(title: "Le dossier et la sauvegarde", text: "Ces fichiers sont créés quand vous le demandez, et vont où vous le décidez. Le dossier PDF ne reprend ni le nom du vendeur, ni la plaque, ni le compte bancaire. La sauvegarde contient tout : gardez-la pour vous."),
                LegalBlock(title: "La seule chose qui sort", text: "Quand vous appuyez sur « Chercher » pour vérifier un garage, le nom ou le numéro tapé est envoyé à l'Annuaire des Entreprises de l'État (recherche-entreprises.api.gouv.fr). Comme pour tout site, votre adresse IP lui est visible. Rien d'autre n'est envoyé : ni l'annonce, ni l'image.", link: "https://annuaire-entreprises.data.gouv.fr/vie-privee", linkName: "Confidentialité de l'Annuaire des Entreprises"),
                LegalBlock(title: "L'achat", text: "Apple gère le paiement. Nous ne recevons ni votre nom, ni votre carte."),
                LegalBlock(title: "Effacer", text: "Supprimez une annonce, ou tout, dans Réglages. Supprimer l'appli efface aussi tout ce qu'elle contient."),
                LegalBlock(title: "Vos droits", text: "Nous ne détenons aucune donnée sur vous. Pour toute question : \(Publisher.email). Vous pouvez aussi saisir la CNIL.", link: "https://www.cnil.fr", linkName: "Site de la CNIL"),
            ]
        case .terms:
            return [
                LegalBlock(text: "Mise à jour : \(Self.updated)."),
                LegalBlock(title: "Ce que fait Tacot", text: "Tacot lit une annonce, relève ce qui se contredit ou ce qui manque, et rappelle des règles et des pannes connues. C'est une aide à la décision. Ce n'est ni une expertise, ni un contrôle technique, ni un conseil juridique."),
                LegalBlock(title: "Ce que Tacot ne peut pas faire", text: "Il ne voit pas la voiture. Il peut mal lire une image. Il ne dit pas si un document est authentique, ni si un vendeur est honnête. Un IBAN bien formé peut appartenir à n'importe qui. Une annonce sans alerte peut cacher un problème, et une annonce avec alertes peut être sincère. Voyez la voiture, essayez-la et vérifiez les originaux avant de payer."),
                LegalBlock(title: "Votre usage", text: "Tacot sert à vos propres achats. Ne vous en servez pas pour accuser quelqu'un en public. Le message au vendeur est une proposition : relisez-le, c'est vous qui l'envoyez."),
                LegalBlock(title: "Le Pass", text: "Le Pass est un achat unique. Il n'y a pas d'abonnement. Il ouvre la comparaison et l'analyse complète de toutes vos voitures, sur tous les appareils liés à votre compte Apple. Le prix, taxes comprises, est affiché par l'App Store avant l'achat."),
                LegalBlock(title: "Remboursement et rétractation", text: "Apple traite l'achat et les demandes de remboursement ou d'annulation.", link: "https://reportaproblem.apple.com", linkName: "Demander un remboursement à Apple"),
                LegalBlock(title: "Garantie légale", text: "La garantie légale de conformité des contenus numériques s'applique. Si une fonction ne marche pas, écrivez à \(Publisher.email)."),
                LegalBlock(title: "Litige", text: "Écrivez-nous d'abord." + (Publisher.mediator.isEmpty ? "" : " Sans solution, vous pouvez saisir gratuitement le médiateur de la consommation : \(Publisher.mediator).") + " Le droit français s'applique, sans vous priver des protections de votre pays de résidence."),
            ]
        case .notice:
            return [
                LegalBlock(title: "Éditeur", text: Publisher.lines),
                LegalBlock(title: "Directeur de la publication", text: Publisher.name.isEmpty ? "L'éditeur" : Publisher.name),
                LegalBlock(title: "Distribution", text: "App Store, Apple Distribution International Ltd., Hollyhill Industrial Estate, Hollyhill, Cork, Irlande."),
                LegalBlock(title: "Marques", text: "Les noms de marques et de modèles servent seulement à désigner les voitures. Ils appartiennent à leurs propriétaires. Tacot n'est lié à aucun constructeur, à aucun site d'annonces et à aucune administration."),
            ]
        case .sources:
            return [
                LegalBlock(title: "Contrôles techniques", text: "DVSA, Anonymised MOT tests and results, année 2024, Royaume-Uni. Calculs de Tacot. Un contrôle ne vaut que pour le jour où il est fait. La DVSA n'a pas validé ces calculs.\n\nContains public sector information licensed under the Open Government Licence v3.0.", link: "https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/", linkName: "Open Government Licence v3.0"),
                LegalBlock(text: "Pour chaque modèle, Tacot compare les échecs au premier passage à ceux de toutes les voitures du même âge et du même kilométrage. Il n'affiche rien sous 600 voitures contrôlées.", link: "https://open.data.dvsa.gov.uk/mot-anonymised/index.html", linkName: "Données de la DVSA"),
                LegalBlock(title: "Pannes connues", text: "Chaque fiche donne ses sources, à ouvrir dans l'onglet Fiabilité. Une panne connue ne touche pas toutes les voitures du modèle."),
                LegalBlock(title: "Entreprises", text: "Annuaire des Entreprises et base Sirene (Insee), consultés en direct. Licence Ouverte 2.0.", link: "https://annuaire-entreprises.data.gouv.fr", linkName: "Annuaire des Entreprises"),
                LegalBlock(title: "Règles de droit", text: "service-public.gouv.fr et Code de la consommation, consultés le \(Self.updated). La fiche officielle est liée sous les règles principales."),
            ]
        }
    }
}

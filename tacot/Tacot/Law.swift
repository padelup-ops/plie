import Foundation

// Les phrases de droit et les noms de papiers montrés dans l'appli, pays par pays.
// France : au 31 décembre 2026, sources et dates dans docs/juridique.md. Autres pays : docs/pays/.
// À relire à chaque changement de loi. Tacot informe ; il ne donne pas de conseil juridique personnel.

struct Law {
    /// Le texte du lien vers la règle officielle.
    let official: String

    // Le contrôle technique
    let inspectionName: String
    let inspection: String
    let inspectionLink: String
    let inspectionAsk: String
    /// L'âge de la voiture, en années, à partir duquel il est obligatoire.
    let inspectionFrom: Int
    /// Au-delà, un contrôle est trop ancien pour la vente, ou n'est plus valable.
    let inspectionMonths: Int

    // Le vendeur
    let companyNumber: String
    let companyMissing: String
    let company: String
    let warranty: String
    let warrantyLink: String
    /// « Vendu sans garantie » : ce que cela vaut chez un professionnel, puis entre particuliers.
    let noWarranty: String
    let noWarrantyPrivate: String

    // L'argent
    let deposit: String
    let depositPrivate: String
    let depositLink: String
    let installments: String
    var noMoneyBeforeCredit: String? = nil
    let installmentsLink: String
    let finance: String
    var financeLink: String? = nil
    let payee: String
    let payeeLink: String
    let payeeName: String

    // La voiture et ses papiers
    let asIs: String
    let damaged: String
    var damagedLink: String? = nil
    let registrationName: String
    let papers: String
    let papersAsk: String
    /// Où lire la version exacte du modèle.
    let version: String
    /// L'historique officiel, quand le pays en a un.
    var historyName: String? = nil
    let imported: String
    let importedLink: String

    static func of(_ land: Land) -> Law {
        switch land {
        case .fr: return france
        case .gb: return britain
        case .de: return germany
        case .be: return belgium
        }
    }

    // MARK: France

    private static var france: Law {
        let site = "https://www.service-public.gouv.fr/particuliers/"
        return Law(
            official: tr("Lire la règle sur service-public.gouv.fr"),
            inspectionName: tr("Contrôle technique"),
            inspection: tr("Pour une voiture de plus de 4 ans, le vendeur doit vous remettre un contrôle technique de moins de 6 mois. Ce délai court jusqu'à votre demande de carte grise."),
            inspectionLink: site + "vosdroits/F16540",
            inspectionAsk: tr("Demandez une photo du procès-verbal complet, pas seulement la vignette."),
            inspectionFrom: 4, inspectionMonths: 6,
            companyNumber: tr("numéro SIRET"),
            companyMissing: tr("Pas de numéro SIRET dans l'annonce"),
            company: tr("Un garage a un numéro SIRET. Plusieurs garages peuvent porter le même nom : seul ce numéro dit lequel vend la voiture."),
            warranty: tr("Elle s'ajoute à la garantie légale de conformité : 2 ans chez un professionnel, même pour une voiture d'occasion. Pendant les 12 premiers mois, le défaut est présumé exister dès l'achat."),
            warrantyLink: site + "vosdroits/F11094",
            noWarranty: tr("Chez un professionnel, cette phrase ne supprime pas la garantie légale de conformité de 2 ans."),
            noWarrantyPrivate: tr("Entre particuliers, le vendeur reste responsable des défauts cachés qu'il connaissait."),
            deposit: tr("Si rien n'est précisé, la somme versée à un professionnel compte comme des arrhes : vous la perdez si vous renoncez."),
            depositPrivate: tr("Entre particuliers, rien ne vous protège si « arrhes » ou « acompte » n'est pas écrit noir sur blanc."),
            depositLink: site + "vosdroits/F31187",
            installments: tr("Chez un professionnel, payer en plusieurs mois est un crédit, même gratuit. Vous devez recevoir une fiche d'information et un contrat, et vous avez 14 jours pour changer d'avis."),
            noMoneyBeforeCredit: tr("Tant que vous n'avez pas accepté ce contrat de crédit, le vendeur ne peut recevoir aucun paiement ni aucun dépôt (Code de la consommation, article L312-46)."),
            installmentsLink: site + "actualites/A18451",
            finance: tr("Une voiture gagée peut être bloquée à la vente."),
            payee: tr("Depuis le 9 octobre 2025, votre banque compare le nom que vous tapez à celui du compte, à chaque virement en euros."),
            payeeLink: "https://www.inc-conso.fr/content/virements-bancaires-du-nouveau-le-9-octobre",
            payeeName: tr("Lire l'explication de l'Institut national de la consommation"),
            asIs: tr("Une voiture qui ne roule pas ne peut pas être vendue à un particulier. Et chez un professionnel, « en l'état » ne supprime pas la garantie légale."),
            damaged: tr("HistoVec dit si la voiture a été déclarée dangereuse après un accident. Un accident réparé sans expert n'y figure pas."),
            registrationName: tr("Carte grise"),
            papers: tr("Sans carte grise en règle, vous risquez de ne pas pouvoir immatriculer la voiture à votre nom."),
            papersAsk: tr("N'achetez pas avant d'avoir vu l'original de la carte grise."),
            version: tr("Demandez la ligne D.2 de la carte grise ou le nom complet de la version."),
            historyName: tr("Rapport HistoVec"),
            imported: tr("HistoVec vient des fichiers français : ce qui s'est passé à l'étranger peut y manquer. Pour une voiture venue d'un pays de l'Union européenne et pas encore immatriculée en France, la carte grise demande un quitus fiscal."),
            importedLink: site + "vosdroits/F1050")
    }

    // MARK: Royaume-Uni (docs/pays/gb.md)

    private static var britain: Law {
        Law(
            official: tr("Lire la source"),
            inspectionName: tr("MOT"),
            inspection: tr("Une voiture de plus de 3 ans passe un MOT chaque année (4 ans en Irlande du Nord). Sans MOT valable, elle ne peut pas rouler sur la route."),
            inspectionLink: "https://www.gov.uk/check-mot-history",
            inspectionAsk: tr("Demandez la plaque et regardez vous-même l'historique des MOT : c'est gratuit."),
            inspectionFrom: 3, inspectionMonths: 12,
            companyNumber: tr("numéro Companies House"),
            companyMissing: tr("Pas de numéro d'entreprise dans l'annonce"),
            company: tr("Une société a un numéro à Companies House. Un indépendant (« sole trader ») n'en a pas : demandez alors son nom et son adresse."),
            warranty: tr("Elle s'ajoute à vos droits. Chez un professionnel, vous pouvez rendre une voiture défectueuse dans les 30 jours. Ensuite, il a droit à une réparation. Si elle échoue, vous pouvez rendre la voiture ou demander une baisse de prix."),
            warrantyLink: "https://www.citizensadvice.org.uk/consumer/buying-or-repairing-a-car/buying-a-used-car/",
            noWarranty: tr("Chez un professionnel, « sold as seen » n'enlève aucun de vos droits."),
            noWarrantyPrivate: tr("Entre particuliers, la voiture doit être conforme à l'annonce, et le vendeur doit avoir le droit de la vendre. Rien d'autre n'est garanti : gardez l'annonce et les messages."),
            deposit: tr("Chez un professionnel, un acompte n'est pas remboursé d'office si vous changez d'avis. Payer une partie par carte de crédit protège mieux l'achat (« Section 75 », pour une voiture de 100 à 30 000 £)."),
            depositPrivate: tr("Entre particuliers, faites écrire le montant et les cas où il vous est rendu."),
            depositLink: "https://www.themotorombudsman.org/knowledge/when-can-i-get-a-deposit-refund/",
            installments: tr("Un vendeur qui propose un crédit doit être autorisé par la FCA. Un paiement en plusieurs fois avancé par le garage lui-même n'a pas forcément cette protection."),
            installmentsLink: "https://www.fca.org.uk/consumers/fca-firm-checker",
            finance: tr("Une voiture en « hire purchase » appartient à la société de crédit jusqu'au dernier paiement."),
            financeLink: "https://www.citizensadvice.org.uk/consumer/buying-or-repairing-a-car/the-car-you-bought-is-still-on-hire-purchase/",
            payee: tr("Votre banque compare le nom que vous tapez à celui du compte (« Confirmation of Payee »)."),
            payeeLink: "https://www.citizensadvice.org.uk/consumer/scams/check-if-something-might-be-a-scam/",
            payeeName: tr("Lire les conseils de Citizens Advice"),
            asIs: tr("Il est interdit de vendre une voiture dangereuse, même entre particuliers, sauf si elle est clairement vendue pour pièces ou à réparer. Elle ne peut alors pas repartir par la route."),
            damaged: tr("Une épave de catégorie S a eu sa structure touchée, une épave de catégorie N non. Les deux peuvent rouler une fois bien réparées. Celles des catégories A et B ne doivent jamais reprendre la route."),
            damagedLink: "https://www.gov.uk/scrapped-and-written-off-vehicles/insurance-writeoffs",
            registrationName: tr("V5C"),
            papers: tr("La DVLA conseille de ne pas acheter une voiture sans V5C (« log book »). Ce papier dit qui déclare la voiture, pas à qui elle appartient."),
            papersAsk: tr("Demandez à voir l'original sur place, avant de payer."),
            version: tr("Demandez le nom complet de la version : moteur, puissance et boîte."),
            historyName: tr("Historique des MOT"),
            imported: tr("Demandez si le V5C britannique est déjà émis. Sinon, il faut prévenir les impôts (HMRC) sous 14 jours, payer les taxes et faire approuver la voiture. Les MOT ne racontent que sa vie au Royaume-Uni."),
            importedLink: "https://www.gov.uk/importing-vehicles-into-the-uk")
    }

    private static var germany: Law { france }
    private static var belgium: Law { france }
}

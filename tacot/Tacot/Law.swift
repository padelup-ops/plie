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
            asIs: tr("Même « en l'état », une voiture de plus de 4 ans se vend à un particulier avec un contrôle technique de moins de 6 mois. Et chez un professionnel, ces mots ne suppriment pas la garantie légale."),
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

    // MARK: Allemagne (docs/pays/de.md)

    private static var germany: Law {
        let adac = "https://www.adac.de/rund-ums-fahrzeug/"
        return Law(
            official: tr("Lire la source"),
            inspectionName: tr("HU (TÜV)"),
            inspection: tr("Une voiture passe la HU, que tout le monde appelle « TÜV », 3 ans après sa première immatriculation, puis tous les 2 ans. Nous n'avons trouvé aucune règle qui oblige le vendeur à la refaire avant la vente : c'est un point à négocier."),
            inspectionLink: adac + "reparatur-pflege-wartung/hu-und-au/hu-und-au/",
            inspectionAsk: tr("Demandez le rapport complet. Depuis le 25 novembre 2025, il se vérifie en ligne au KBA, avec les codes du rapport."),
            inspectionFrom: 3, inspectionMonths: 24,
            companyNumber: tr("numéro de registre"),
            companyMissing: tr("Pas de numéro de registre dans l'annonce"),
            company: tr("Un professionnel doit afficher ses mentions légales (Impressum) : nom, adresse et, s'il en a un, numéro au registre du commerce ou de TVA. Un petit commerce peut ne pas être au registre."),
            warranty: tr("Elle s'ajoute à la garantie légale (Gewährleistung) : 2 ans chez un professionnel, que le contrat peut réduire à 1 an si vous en êtes informé à part. Un défaut apparu dans l'année est présumé exister dès l'achat."),
            warrantyLink: adac + "auto-kaufen-verkaufen/gebrauchtwagenkauf/fahrzeugmaengel/",
            noWarranty: tr("Un professionnel ne peut pas supprimer la garantie légale, même avec les mots « gekauft wie gesehen »."),
            noWarrantyPrivate: tr("Entre particuliers, cette phrase est permise et courante. Elle ne protège pas un vendeur qui a caché un défaut ou promis une qualité."),
            deposit: tr("En Allemagne, un acompte ne donne pas le droit de changer d'avis. Si vous renoncez, le garage peut vous demander une indemnité."),
            depositPrivate: tr("En Allemagne, même un accord par message peut vous engager. L'ADAC conseille de ne verser aucun acompte : l'argent contre la voiture."),
            depositLink: adac + "auto-kaufen-verkaufen/kauftipps/auto-sicher-bezahlen/",
            installments: tr("Avec un garage, payer en plusieurs fois est un crédit, même à 0 % : vous avez 14 jours pour changer d'avis. Seule exception : un délai gratuit de 50 jours au plus, accordé par le garage lui-même."),
            installmentsLink: "https://www.bundesregierung.de/breg-de/aktuelles/schutz-kreditvertraege-2382528",
            finance: tr("Pendant un crédit, la banque garde souvent la Teil II, le papier qu'il vous faut pour acheter."),
            payee: tr("Depuis le 9 octobre 2025, votre banque compare le nom que vous tapez à celui du compte, à chaque virement. Si elle signale un écart et que vous validez, le risque est pour vous."),
            payeeLink: "https://www.bundesbank.de/de/aufgaben/unbarer-zahlungsverkehr/veroeffentlichungen/fragen-und-antworten-zu-echtzeitueberweisungen-und-empfaengerueberpruefung-963980",
            payeeName: tr("Lire l'explication de la Bundesbank"),
            asIs: tr("« Bastlerfahrzeug » désigne une voiture à réparer ou pour pièces. Chez un professionnel, ce mot ne suffit pas à écarter la garantie légale, selon la cour d'appel de Celle (février 2026)."),
            damaged: tr("Faites écrire l'accident et sa réparation dans le contrat. Un vendeur qui connaît un dommage important doit vous le dire, même sans question."),
            damagedLink: adac + "auto-kaufen-verkaufen/gebrauchtwagenkauf/gebrauchtwagen-kauf/",
            registrationName: tr("Zulassungsbescheinigung"),
            papers: tr("Il faut voir les deux originaux : Teil I (Fahrzeugschein) et Teil II (Fahrzeugbrief). Sans la Teil II, vous risquez de ne pas devenir propriétaire."),
            papersAsk: tr("N'achetez pas avant d'avoir vu l'original de la Teil II."),
            version: tr("Demandez les codes HSN et TSN (cases 2.1 et 2.2) ou le nom complet de la version."),
            imported: tr("Une importation n'est pas un défaut. Demandez si la voiture a déjà une Teil II allemande, son certificat de conformité (COC), et quand la garantie du constructeur a commencé."),
            importedLink: adac + "auto-kaufen-verkaufen/import-export/reimport/")
    }

    // MARK: Belgique (docs/pays/be.md)

    /// La page belge dans la langue du lecteur : le français, sinon le néerlandais.
    private static func page(_ french: String, _ dutch: String) -> String { Lang.current == .nl ? dutch : french }

    private static var belgium: Law {
        let economy = "https://economie.fgov.be/"
        return Law(
            official: tr("Lire la source"),
            inspectionName: tr("Contrôle technique"),
            inspection: tr("La règle dépend de la région où vous habitez. À Bruxelles et en Wallonie, la voiture doit passer un contrôle « occasion » avant d'être immatriculée à votre nom. En Flandre, ce n'est plus obligatoire depuis le 1er janvier 2027, sauf pour une voiture importée."),
            inspectionLink: page("https://www.autosecurite.be/fr/controle-technique/vehicules/voitures/", "https://www.vlaanderen.be/keuring-van-tweedehandsvoertuigen-bij-verkoop-tweedehandskeuring"),
            inspectionAsk: tr("Demandez le certificat et le rapport « occasion », plus détaillé."),
            inspectionFrom: 4, inspectionMonths: 2,
            companyNumber: tr("numéro d'entreprise"),
            companyMissing: tr("Pas de numéro d'entreprise dans l'annonce"),
            company: tr("Un professionnel est inscrit à la Banque-Carrefour des Entreprises (BCE), sous un numéro à dix chiffres. Son annonce doit aussi donner son identité, son adresse, le prix total et les données du Car-Pass."),
            warranty: tr("Ne la confondez pas avec la garantie légale : 2 ans chez un professionnel, que le contrat peut réduire à 1 an pour une occasion, jamais moins. Signalez un défaut au plus tard 2 mois après l'avoir constaté."),
            warrantyLink: page(economy + "fr/themes/protection-des-consommateurs/garantie-vos-droits-en-tant", economy + "nl/themas/consumentenbescherming/garantie-uw-rechten-als"),
            noWarranty: tr("Chez un professionnel, « sans garantie » n'a pas d'effet : la garantie légale s'applique quand même."),
            noWarrantyPrivate: tr("Entre particuliers, le vendeur peut exclure par écrit les défauts cachés, sauf ceux qu'il connaissait. C'est à vous de prouver le défaut."),
            deposit: tr("Chez un professionnel, l'acompte ne peut pas dépasser 15 % du prix total. Une fois le contrat signé au garage, la loi ne prévoit pas de délai pour changer d'avis."),
            depositPrivate: tr("Entre particuliers, faites écrire à quoi sert la somme et quand elle vous est rendue."),
            depositLink: page(economy + "sites/default/files/Files/Entreprises/Guidelines-Vente-de-vehicules-automoteurs.pdf", economy + "sites/default/files/Files/Entreprises/Guidelines-verkoop-van-autovoertuigen.pdf"),
            installments: tr("Un crédit proposé par un garage doit venir d'un prêteur autorisé par la FSMA, et vous avez 14 jours pour y renoncer. Un paiement étalé par le garage lui-même n'échappe à ces règles que s'il est gratuit et soldé en 50 jours."),
            installmentsLink: page("https://www.fsma.be/fr/verifiez-votre-fournisseur/search", "https://www.fsma.be/nl/check-je-aanbieder/search"),
            finance: tr("Une voiture en leasing ou encore à crédit peut ne pas appartenir au vendeur."),
            payee: tr("Depuis le 9 octobre 2025, votre banque compare le nom que vous tapez à celui du compte. Ce contrôle n'existe pas pour un paiement par code QR ou par numéro de téléphone."),
            payeeLink: economy + "fr/themes/services-financiers/services-de-paiement/verification-du-nom-du",
            payeeName: tr("Lire l'explication du SPF Économie"),
            asIs: tr("Un particulier peut vendre « en l'état », sauf s'il cache un défaut qu'il connaît. Chez un professionnel, la garantie légale s'applique quand même. Un certificat « interdit à la circulation » veut dire que la voiture ne peut pas rouler."),
            damaged: tr("Le Car-Pass ne raconte pas les accidents. Il dit seulement si un contrôle après accident est encore à faire."),
            damagedLink: page("https://www.car-pass.be/fr/particuliers/je-veux-acheter-une-occasion/que-figure-t-il-sur-le-car-pass-et-a-quoi-faut-il-faire-attention/controle-apres-accident", "https://www.car-pass.be/nl/particulieren/ik-wil-een-occasie-kopen/wat-staat-er-op-de-car-pass-en-waar-moet-je-op-letten"),
            registrationName: tr("Certificat d'immatriculation"),
            papers: tr("Vous devez recevoir les deux parties du certificat d'immatriculation. Ce papier ne prouve pas que la voiture appartient au vendeur : demandez aussi sa facture d'achat."),
            papersAsk: tr("N'achetez pas avant d'avoir vu les deux parties du certificat."),
            version: tr("Demandez la ligne D.2 du certificat d'immatriculation ou le nom complet de la version."),
            historyName: "Car-Pass",
            imported: tr("Pour une voiture importée d'occasion, le contrôle technique avant immatriculation est obligatoire dans toute la Belgique. Demandez aussi si la douane l'a déjà enregistrée (signal E705). Des relevés étrangers peuvent manquer au Car-Pass."),
            importedLink: page("https://mobilit.belgium.be/fr/route/immatriculer/importer-un-vehicule/vehicule-importe-de-lue", "https://mobilit.belgium.be/nl/weg/inschrijven/een-voertuig-importeren/voertuig-ingevoerd-uit-de-eu"))
    }
}

import Foundation

// Les phrases de droit montrées dans l'appli, au 31 décembre 2026. Sources et dates de chaque règle : docs/juridique.md.
// À relire à chaque changement de loi. Tacot informe ; il ne donne pas de conseil juridique personnel.

enum Law {
    static let official = "Lire la règle sur service-public.gouv.fr"
    private static let site = "https://www.service-public.gouv.fr/particuliers/"

    static let inspection = "Pour une voiture de plus de 4 ans, le vendeur doit vous remettre un contrôle technique de moins de 6 mois. Ce délai court jusqu'à votre demande de carte grise."
    static let inspectionLink = site + "vosdroits/F16540"
    static let warranty = "Elle s'ajoute à la garantie légale de conformité : 2 ans chez un professionnel, même pour une voiture d'occasion. Pendant les 12 premiers mois, le défaut est présumé exister dès l'achat."
    static let warrantyLink = site + "vosdroits/F11094"
    static let installments = "Chez un professionnel, payer en plusieurs mois est un crédit, même gratuit. Vous devez recevoir une fiche d'information et un contrat, et vous avez 14 jours pour changer d'avis."
    static let noMoneyBeforeCredit = "Tant que vous n'avez pas accepté ce contrat de crédit, le vendeur ne peut recevoir aucun paiement ni aucun dépôt (Code de la consommation, article L312-46)."
    static let installmentsLink = site + "actualites/A18451"
    static let deposit = "Si rien n'est précisé, la somme versée à un professionnel compte comme des arrhes : vous la perdez si vous renoncez."
    static let depositPrivate = "Entre particuliers, rien ne vous protège si « arrhes » ou « acompte » n'est pas écrit noir sur blanc."
    static let depositLink = site + "vosdroits/F31187"
    static let asIs = "Une voiture qui ne roule pas ne peut pas être vendue à un particulier. Et chez un professionnel, « en l'état » ne supprime pas la garantie légale."
    static let payee = "Depuis le 9 octobre 2025, votre banque compare le nom que vous tapez à celui du compte, à chaque virement en euros."
    static let payeeLink = "https://www.inc-conso.fr/content/virements-bancaires-du-nouveau-le-9-octobre"
    static let imported = "HistoVec vient des fichiers français : ce qui s'est passé à l'étranger peut y manquer. Pour une voiture venue d'un pays de l'Union européenne et pas encore immatriculée en France, la carte grise demande un quitus fiscal."
    static let importedLink = site + "vosdroits/F1050"
    static let histovec = "Il montre les propriétaires, un gage, une opposition ou un vol, et les kilométrages des contrôles techniques. « Aucun sinistre » ne veut pas dire « jamais accidentée »."
}

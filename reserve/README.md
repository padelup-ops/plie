# Réserve : Auto-Entrepreneur

À chaque encaissement, l'app dit combien mettre de côté pour l'URSSAF et l'impôt, et combien reste vraiment à
l'utilisateur. iOS 17 et plus, SwiftUI, 100 % sur l'appareil.

**État : les quatre étapes sont écrites** (moteur, écrans, abonnement, puis rappels, alertes et export).

## Lancer l'app

Sur un Mac, avec [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

```sh
cd reserve && xcodegen generate && open Reserve.xcodeproj
```

Sans Mac, le flux GitHub **Réserve - vérification** se lance à chaque envoi sur une branche `claude/**` : tests du moteur,
compilation, essais des gestes dans le simulateur et captures d'écran, à télécharger en bas de sa page.

`Reserve/Demo.swift` liste les écrans que `-shot <écran>` ouvre avec des données d'exemple.

## Le design

Les gestes viennent de la bibliothèque d'exemples [Open UI](https://github.com/21ar/open-ui), réécrits en SwiftUI. Aucun
fichier n'en est repris : elle n'affiche pas de licence.

| Dans Réserve | Exemples étudiés |
| --- | --- |
| Pavé du montant, touche refusée | Family (1098358670), Wise (1806648599) |
| Anneau du mois, passage d'un mois à l'autre | Five Cents (1106693964) |
| Confirmation après un ajout | Plasma (1788546003) |
| Exemple qui change à chaque réponse de l'accueil | Liquid Cats (1291113551) |
| Écran d'abonnement | AllTrails (1301484419), Amie (1541978559), Spielwerk (1919537183) |
| Seuils qui se remplissent | Finma (1270242084) |
| Écran vide en pointillés | Family (1119899933) |

Les couleurs et les composants communs sont dans `Reserve/Theme.swift`. « Réduire les animations » est respecté.

## L'abonnement

`Reserve/Store.swift` parle à l'App Store (StoreKit 2), `Reserve/PaywallView.swift` est l'écran. Les deux abonnements,
`com.padelup.reserve.pro.monthly` et `com.padelup.reserve.pro.yearly`, viennent d'App Store Connect avec leur prix et
leur essai : rien n'est écrit en dur dans l'app. `Reserve.storekit` les simule dans Xcode et dans les tests.

| | Gratuit | Pro |
| --- | --- | --- |
| Calcul et seuils | complets | complets |
| Encaissements | 5 par mois | illimités |
| Historique affiché | trimestre en cours et précédent | tout |
| Mode mixte, rappels, alertes, export | | oui |

Les limites gratuites sont dans `ReserveEngine/Sources/ReserveEngine/FreePlan.swift`.

`site/` contient les pages d'assistance et de confidentialité demandées par Apple, en ligne sur
[reserve-autoentrepreneur.netlify.app](https://reserve-autoentrepreneur.netlify.app).

## Les rappels, les alertes et l'export

- **Rappels** (`Reserve/Reminders.swift`) : des notifications locales à 9 h, 7 jours avant la date limite et la veille,
  programmées pour les douze prochaines déclarations. Elles n'affichent aucun montant.
- **Alertes** (`Reserve/ThresholdAlertView.swift`) : montrées dans l'app juste après l'encaissement qui passe 80 % ou
  100 % d'un seuil, ou le seuil majoré de TVA.
- **Export** (`Reserve/ExportView.swift`) : le livre des recettes d'une année, ou complet, en PDF
  (`Reserve/ReceiptsBookPDF.swift`) et en CSV (`ReserveEngine`, `ReceiptsBook.swift`), depuis l'historique.

## Envoyer sur TestFlight

Ajouter une ligne à `envois-testflight.md` et l'envoyer sur une branche `claude/**` : le flux **Réserve - TestFlight**
relit la fiche, compile, signe et envoie. Un simple changement de code n'envoie rien, et rien n'est soumis à la
validation d'Apple.

Le groupe de test interne et son testeur sont créés par `tools/testeurs.py` (flux **Réserve - groupe de test**).

Les affiches de la fiche App Store sont dans `store/fr`. `node store/affiches.js` les refait à partir de
`store/affiches.html` et des écrans de `store/ecrans` ; quand une affiche change, le flux **Réserve - captures de la
fiche** la dépose.

La liste des réglages à faire chez Apple est dans [`APP_STORE_CONNECT.md`](APP_STORE_CONNECT.md).

## Le moteur

`ReserveEngine/` est un paquet Swift sans interface ni stockage. Il se teste seul, sur Mac comme sur Linux :

```sh
cd reserve/ReserveEngine && swift test
```

## Les barèmes

Tous les chiffres officiels sont dans un seul fichier :
[`baremes.json`](ReserveEngine/Sources/ReserveEngine/Resources/baremes.json).

Pour une nouvelle année :

1. copier le dernier bloc de `baremes`, à la suite ;
2. changer `valableDu` (premier jour d'application), `verifieLe` (jour de la vérification) et les chiffres qui bougent ;
3. garder les anciens blocs : un encaissement utilise toujours le barème en vigueur à sa date ;
4. lancer `swift test` : un taux oublié ou mal écrit est signalé. Un chiffre faux mais bien écrit ne l'est pas : le
   relire sur [autoentrepreneur.urssaf.fr](https://www.autoentrepreneur.urssaf.fr).

Sans mise à jour, le dernier barème connu continue de servir.

## Ce que le calcul ne compte pas

- L'impôt sur le revenu, quand le versement libératoire n'est pas choisi.
- La CFE et la TVA.
- Les taux particuliers (outre-mer, meublés de tourisme classés).

# Réserve : Auto-Entrepreneur

À chaque encaissement, l'app dit combien mettre de côté pour l'URSSAF et l'impôt, et combien reste vraiment à
l'utilisateur. iOS 17 et plus, SwiftUI, 100 % sur l'appareil.

**État : étape 2 sur 4 (le moteur et les écrans).** Suivront l'abonnement, puis les rappels et l'export.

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
| Seuils qui se remplissent | Finma (1270242084) |
| Écran vide en pointillés | Family (1119899933) |

Les couleurs et les composants communs sont dans `Reserve/Theme.swift`. « Réduire les animations » est respecté.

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

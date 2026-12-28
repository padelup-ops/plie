# Réserve : Auto-Entrepreneur

À chaque encaissement, l'app dit combien mettre de côté pour l'URSSAF et l'impôt, et combien reste vraiment à
l'utilisateur. iOS 17 et plus, SwiftUI, 100 % sur l'appareil.

**État : étape 1 sur 4 (le moteur de calcul).** Suivront les écrans, l'abonnement, puis les rappels et l'export.

## Le moteur

`ReserveEngine/` est un paquet Swift sans interface ni stockage. Il se teste seul, sur Mac comme sur Linux :

```sh
cd reserve/ReserveEngine && swift test
```

Sur GitHub, le flux **Réserve - moteur** fait la même chose sur un Mac à chaque envoi sur une branche `claude/**`.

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
- La taxe pour frais de chambre consulaire (commerçants et artisans), la CFE et la TVA.
- Le prorata des seuils l'année de création, et les taux particuliers (outre-mer, meublés de tourisme classés).

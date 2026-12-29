# Quittance

Quittances de loyer pour le bailleur particulier : hors ligne, sans compte. iOS 17 et plus, SwiftUI, 100 % sur l'appareil.
Identifiant : `com.padelup.quittance`.

**État : version 1.0, mise en vente en préparation.** L'envoi à la vérification d'Apple se fait à la main, sur décision.

## L'app

```sh
cd quittance && xcodegen generate && open Quittance.xcodeproj
```

Xcode 27.1 ou plus récent : Apple exige le SDK iOS 27 à partir d'avril 2027. Sur GitHub, `tools/xcode.sh` le choisit.

| Fichier de `Quittance/` | Contenu |
|---|---|
| `HomeScreen` | Le mois, le geste « loyer reçu », le document qui sort de la fente, le carnet des mois. |
| `SetupFlow` | Les questions du premier lancement, d'un nouveau logement ou d'un nouveau locataire. |
| `PaymentSheet` | Un versement partiel ou d'un autre jour, et l'aide au logement du mois. |
| `DocumentScreen` | Le PDF en grand, et l'envoi par la feuille de partage d'iOS. |
| `RevisionScreen`, `SettingsScreen` | La révision IRL, et les réglages. |
| `ProStore`, `PaywallScreen` | L'abonnement (StoreKit 2), le compteur gratuit et l'écran d'achat. |
| `Reminders` | Les rappels du loyer : des notifications programmées sur l'iPhone. |
| `Legal` | La mention juridique, les conditions et la politique de confidentialité. |
| `Theme`, `Plaque`, `Paper`, `SlideToConfirm`, `SignaturePad`, `Fields` | Le décor et les éléments partagés. |
| `Shot` | Le bail inventé des captures (`-shot accueil`), absent de la version publiée. |

Le flux **Quittance - écrans** compile l'app, capture chaque écran (clair, sombre, très gros texte, petit
iPhone, iPhone Duo) et filme le geste (`tools/captures.sh`). Il essaie aussi les achats (`QuittanceTests`), et l'app au doigt, du premier
lancement à la quittance (`QuittanceUITests`).
L'icône se redessine avec `tools/icon.mjs`.

## Mise en vente

- **TestFlight** : ajouter une ligne à `store/envoi.txt` et pousser. Le flux **Quittance - TestFlight** compile, signe et envoie.
- **Fiche App Store** : le flux **Quittance - fiche** remplit ce qui est vide (`tools/links.py`, `tools/completer.py`), puis dit ce
  qui manque (`tools/etat.py`). Un champ déjà rempli n'est jamais remplacé, et rien n'est soumis à Apple.
- **Captures de la fiche** : `node quittance/store/make.mjs <images « fiche-*.png » du flux des écrans>`. Les remplacer sur la
  fiche se fait à la main : l'outil garde celles qui y sont.
- **Aide** : https://quittance-app.netlify.app/fr/assistance.html, dans `site/`.

## Confidentialité

La politique est à https://quittance-app.netlify.app/fr/privacy.html (projet Netlify `quittance-app`, fichiers dans `site/`).
Le même texte est dans l'app (`Legal.swift`) : changer les deux ensemble.

## Gratuit et Pro

| | Gratuit | Pro |
|---|---|---|
| Quittances | 3 | sans limite |
| Reçus de paiement partiel | sans limite | sans limite |
| Logements | 1 | sans limite |
| Révision IRL | dit si elle est possible | calcul et lettre |
| Carnet | les 3 derniers mois, et tout mois déjà quittancé | tous les mois |
| Rappel le jour du loyer | non | oui |

- `com.padelup.quittance.pro.yearly` : 24,99 € par an, 7 jours d'essai. `com.padelup.quittance.pro.monthly` : 2,99 € par mois.
- Le compteur retient un mois de bail : refaire la quittance d'un mois déjà compté ne coûte rien. Annuler ne rend rien.
- Au-delà de trois, le loyer reçu est noté quand même ; la quittance sort dès que l'abonnement est pris.
- L'offre s'ouvre une fois après la toute première quittance, quand la feuille de partage est refermée.
- Les rappels sont éteints au départ. Un par mois et par bail, sur douze mois, à l'heure choisie (9 h par défaut) ; un mois soldé se
  tait. Ils sont programmés de nouveau à chaque changement : ouvrir l'app une fois par an suffit à les garder.
- `Quittance.storekit` est la boutique de test : elle marche depuis Xcode, sans App Store. `QuittanceTests` s'en sert.

## Le cœur

`QuittanceKit/` est un paquet Swift sans écran, en trois modules :

| Module | Contenu |
|---|---|
| `QuittanceEngine` | Montants en lettres, prorata, choix entre quittance et reçu, textes des documents, révision IRL. |
| `QuittancePDF` | La mise en page A4, avec Core Text. |
| `QuittanceData` | Ce qui est enregistré sur l'appareil, avec SwiftData. |

```sh
cd quittance/QuittanceKit && swift test
QUITTANCE_EXEMPLES=~/Desktop/exemples swift test --filter testWriteSamples    # écrit les PDF d'exemple (Mac)
```

Sous Linux, seuls les tests du moteur tournent. Sur GitHub, le flux **Quittance - cœur** fait tout sur un Mac à chaque
envoi sur une branche `claude/**`, et garde les PDF d'exemple.

## L'indice des loyers (IRL)

L'Insee publie un nouvel indice vers le 15 janvier, avril, juillet et octobre. Pour mettre l'app à jour :

```sh
python3 quittance/tools/irl.py && git diff quittance    # un ancien indice ne doit jamais changer
```

Il y a trois séries : métropole, Corse et outre-mer. L'app choisit d'après le code postal du logement.

## Les règles suivies

- **Quittance ou reçu** : la quittance n'existe que si tout le mois est payé. Sinon, chaque versement donne un reçu.
- **Aide au logement** : si elle est versée au bailleur, le mois est soldé quand l'aide et le locataire couvrent ensemble le
  total dû. La ligne n'apparaît que si le montant est supérieur à zéro. Elle est proposée à zéro pour un mois incomplet.
- **Annuler** : effacer le seul versement d'un mois le rend comme neuf, avec le loyer actuel du bail.
- **Textes** : modèles de quittance et de reçu partiel de l'ANIL.
- **Prorata** : au nombre de jours réels du mois ; le loyer et les charges sont arrondis séparément.
- **Révision** : l'indice du trimestre de référence contre celui d'un an avant. Une année sautée est perdue. Refusée sans
  clause au bail, avant la date prévue, deux fois la même année, ou pour un logement classé F ou G dont le bail a été signé,
  renouvelé ou reconduit depuis le 24 août 2022 (1er juillet 2024 en outre-mer).
- **Date d'effet** : l'app applique une révision à partir d'un mois entier, après la date prévue au bail.
- **Documents figés** : modifier le bail ne change pas les documents déjà établis.

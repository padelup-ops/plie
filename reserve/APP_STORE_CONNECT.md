# Réserve : ce qu'il reste à régler dans App Store Connect

Rien de cette liste n'est fait par l'app ni par le dépôt. Les cases cochées sont celles déjà annoncées comme faites.

## 1. L'app

- [x] App créée, Apple ID `6853281349`, nom « Réserve : Auto-Entrepreneur ».
- [ ] Identifiant (bundle ID) : `com.padelup.reserve`. Il ne se change plus après le premier envoi.
- [ ] Langue principale : français. Catégorie : Finance. Prix de l'app : gratuit.
- [ ] Pays : la France suffit, les barèmes sont français (métropole ; l'outre-mer a ses propres taux).
- [ ] Classification par âge : répondre « non » partout.
- [ ] Droits sur le contenu : aucun contenu de tiers.

## 2. Contrats

- [ ] « Contrat pour apps payantes » accepté, avec les coordonnées bancaires et fiscales. Sans lui, les abonnements ne
      s'affichent pas dans l'app.
- [ ] Statut de professionnel (règlement européen DSA) renseigné. Sans lui, l'app n'est pas distribuée dans l'Union européenne.

## 3. Les abonnements

Un seul groupe, « Réserve Pro », avec les deux abonnements au même niveau.

| | Mensuel | Annuel |
| --- | --- | --- |
| Identifiant | `com.padelup.reserve.pro.monthly` | `com.padelup.reserve.pro.yearly` |
| Durée | 1 mois | 1 an |
| Prix en France | 3,99 € | 24,99 € |
| Offre de lancement | aucune | essai gratuit de 7 jours, nouveaux abonnés |
| Description | Encaissements illimités, alertes, rappels et exports. | la même |

- [x] Mensuel créé à 3,99 €.
- [ ] Annuel créé à 24,99 €, avec son essai de 7 jours.
- [ ] Nom affiché et description en français, pour chaque abonnement **et** pour le groupe.
- [ ] Une capture de l'écran d'abonnement pour la vérification, sur chacun des deux.
- [ ] Les deux abonnements ajoutés à la version 1.0 avant l'envoi : les premiers partent avec l'app.

Les identifiants doivent être exactement ceux-ci : l'app lit les prix et l'essai chez Apple à partir d'eux.

## 4. Confidentialité et liens

- [ ] URL de politique de confidentialité : `https://reserve-autoentrepreneur.netlify.app/confidentialite.html`
- [ ] URL d'assistance : `https://reserve-autoentrepreneur.netlify.app`
- [ ] Confidentialité de l'app : « Données non collectées ».
- [ ] Contrat de licence : garder celui d'Apple, et mettre son lien dans la description :
      `https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`

## 5. La fiche

- [ ] Sous-titre, description, mots-clés, captures iPhone.
- [ ] Dans la description : le prix des deux abonnements, le renouvellement automatique, les deux liens légaux, et
      « Estimation indicative. Réserve n'est pas lié à l'URSSAF et ne remplace pas un comptable. »
- [ ] Note pour la vérification : « Aucun compte n'est nécessaire. L'écran d'abonnement s'ouvre après le premier
      encaissement, ou depuis Réglages. »

Le chiffrement est déjà déclaré dans l'app (`ITSAppUsesNonExemptEncryption` à `false`) : Apple ne posera pas la question.

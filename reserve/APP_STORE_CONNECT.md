# Réserve : ce qu'il reste à régler dans App Store Connect

Rien de cette liste n'est fait par l'app ni par le dépôt. Les cases cochées ont été relues chez Apple le
29 décembre 2026 ; les autres sont annoncées comme faites, mais ne se vérifient qu'à la main.

## 1. L'app

- [x] App créée, Apple ID `6853281349`, nom « Réserve : Auto-Entrepreneur ».
- [x] Identifiant (bundle ID) : `com.padelup.reserve`. Il ne se change plus après le premier envoi.
- [x] Langue principale : français. Prix de l'app : gratuit.
- [ ] Catégorie : Finance.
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

- [x] Mensuel créé.
- [ ] Prix du mensuel en France : 3,99 €.
- [x] Annuel créé, avec son essai de 7 jours.
- [ ] Prix de l'annuel en France : 24,99 €.
- [x] Nom, description et capture pour la vérification : Apple affiche les deux abonnements « Prêt à être soumis ».
- [ ] Les deux abonnements ajoutés à la version 1.0 avant l'envoi : les premiers partent avec l'app.

Les identifiants doivent être exactement ceux-ci : l'app lit les prix et l'essai chez Apple à partir d'eux.

## 4. Confidentialité et liens

- [x] URL de politique de confidentialité : `https://reserve-autoentrepreneur.netlify.app/confidentialite.html`
- [x] URL d'assistance : `https://reserve-autoentrepreneur.netlify.app`
- [ ] Confidentialité de l'app : « Données non collectées ».
- [x] Contrat de licence : garder celui d'Apple, et mettre son lien dans la description :
      `https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`

## 5. La fiche

- [x] Description, et cinq captures iPhone (déposées par le dépôt, dossier `store/fr`).
- [ ] Sous-titre et mots-clés.
- [ ] Dans la description : le prix des deux abonnements, le renouvellement automatique, les deux liens légaux, et
      « Estimation indicative. Réserve n'est pas lié à l'URSSAF et ne remplace pas un comptable. »
- [ ] Note pour la vérification : « Aucun compte n'est nécessaire. L'écran d'abonnement s'ouvre après le premier
      encaissement, ou depuis Réglages. »

Le chiffrement est déjà déclaré dans l'app (`ITSAppUsesNonExemptEncryption` à `false`) : Apple ne posera pas la question.

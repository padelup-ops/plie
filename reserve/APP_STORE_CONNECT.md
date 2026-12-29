# Réserve : ce qu'il reste à régler dans App Store Connect

Rien de cette liste n'est fait par l'app ni par le dépôt. Les cases cochées ont été relues chez Apple le
29 décembre 2026, sauf celles marquées « à la main », qui ne se lisent que dans App Store Connect.

## 1. L'app

- [x] App créée, Apple ID `6853281349`, nom « Réserve : Auto-Entrepreneur ».
- [x] Identifiant (bundle ID) : `com.padelup.reserve`. Il ne se change plus après le premier envoi.
- [x] Langue principale : français. Prix de l'app : gratuit.
- [x] Catégorie : Finance.
- [x] Pays : la France suffit, les barèmes sont français (métropole ; l'outre-mer a ses propres taux).
- [x] Classification par âge : répondre « non » partout (résultat : 4+).
- [x] Droits sur le contenu : aucun contenu de tiers.

## 2. Contrats

- [ ] « Contrat pour apps payantes » accepté, avec les coordonnées bancaires et fiscales. Sans lui, les abonnements ne
      s'affichent pas dans l'app.
- [x] À la main : statut de professionnel (règlement européen DSA) renseigné. Sans lui, l'app n'est pas distribuée dans l'Union européenne.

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
- [x] Prix du mensuel en France : 3,99 €.
- [x] Annuel créé, avec son essai de 7 jours.
- [x] Prix de l'annuel en France : 24,99 €.
- [x] Nom, description et capture pour la vérification : Apple affiche les deux abonnements « Prêt à être soumis ».
- [x] Les deux abonnements ajoutés à la version 1.0 avant l'envoi : les premiers partent avec l'app.

Les identifiants doivent être exactement ceux-ci : l'app lit les prix et l'essai chez Apple à partir d'eux.

## 4. Confidentialité et liens

- [x] URL de politique de confidentialité : `https://reserve-autoentrepreneur.netlify.app/confidentialite.html`
- [x] URL d'assistance : `https://reserve-autoentrepreneur.netlify.app`
- [x] À la main : confidentialité de l'app, « Données non collectées ».
- [x] Contrat de licence : garder celui d'Apple, et mettre son lien dans la description :
      `https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`

## 5. La fiche

- [x] Description, et cinq captures iPhone (déposées par le dépôt, dossier `store/fr`).
- [x] Sous-titre et mots-clés.
- [x] Dans la description : le prix des deux abonnements, le renouvellement automatique, les deux liens légaux, et
      « Estimation indicative. Réserve n'est pas lié à l'URSSAF et ne remplace pas un comptable. »
- [x] Note pour la vérification : « Aucun compte n'est nécessaire. L'écran d'abonnement s'ouvre après le premier
      encaissement, ou depuis Réglages. »

Le chiffrement est déjà déclaré dans l'app (`ITSAppUsesNonExemptEncryption` à `false`) : Apple ne posera pas la question.

## Envoi à Apple

- 2026-12-29 : version 1.0 (build 2) et ses deux abonnements envoyés à la validation. Sortie automatique dès l'accord d'Apple.
- Pour un prochain envoi : mettre le bon build et `"envoyer": true` dans `store/validation.json`, puis revenir à `false`.
- 2026-12-29 : Apple demande des informations (règle 2.1), aucun défaut signalé. Réponse : `store/reponse-apple.txt`, avec une
  vidéo filmée sur un vrai iPhone, dans la conversation avec Apple. Ne pas renvoyer l'app : cela relancerait un examen complet.

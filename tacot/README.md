# Tacot

« Cette annonce de voiture est-elle fiable ? » On fait une capture d'écran de l'annonce, où qu'elle soit. Tacot la lit sur l'iPhone,
relève ce qui cloche, dit quoi demander au vendeur, vérifie les documents reçus et compare les voitures. Il a le droit de répondre « aucune ».

SwiftUI, iOS 17, iPhone et iPhone Duo (fermé, ouvert, plié en route), français. Aucun serveur, aucun compte, aucune analyse payante : c'est ce qui permet un prix unique et bas.

## Ce qui est où

| Dossier | Contenu |
| --- | --- |
| `Tacot/Reader.swift`, `Catalog.swift`, `Documents.swift` | Lecture d'une annonce et d'un document (texte vers valeurs, avec la phrase d'origine) |
| `Tacot/Rules.swift` | Les remarques et le verdict. Des faits et des vérifications, jamais d'accusation |
| `Tacot/Reliability.swift`, `Donnees/` | Contrôles techniques (`fiabilite.json`) et pannes connues (`pannes.json`) |
| `Tacot/Proofs.swift`, `Compare.swift`, `Company.swift` | Preuves, message au vendeur, visite, classement, Annuaire des Entreprises |
| `Tacot/Law.swift`, `LegalTexts.swift` | Règles de droit affichées et pages légales. Sources et dates : `docs/juridique.md` |
| `Tacot/Road.swift`, `Brush.swift`, `IntroView.swift` | Le décor : une route dessinée par du code, pour la présentation, l'accueil et l'attente. `tools/apercu` l'écrit en SVG, sans iPhone |
| `Tacot/HomeView.swift`, `Desk.swift` | La liste et la fiche : une page à la fois, ou de chaque côté du pli sur l'iPhone Duo ouvert |
| `Tacot/Payment.swift`, `PaymentCard.swift` | Avant de payer : IBAN, titulaire, compte qui change, moyens de paiement risqués. Gratuit |
| `Tacot/Follow.swift` | La même annonce dans le temps, et la même voiture sous deux annonces |
| `Tacot/Archive.swift`, `Dossier.swift`, `DossierPDF.swift` | Sauvegarde relisible par toutes les versions, dossier PDF sans nom ni plaque |
| `Tests/` | Essais du cœur (aussi sous Linux) et lecture de vraies images (Mac) |
| `tools/` | Données, icône, images d'essai, site, App Store Connect |
| `site/` | Assistance et pages légales, écrites par `tools/site/main.swift`. En ligne : https://tacot-app.netlify.app |

## Ce que les avis reprochent aux autres applis

Lus sur l'App Store français et sur Trustpilot en décembre 2026.

| Reproche | Réponse de Tacot |
| --- | --- |
| Limite de recherches par jour, compte obligatoire | Ni limite, ni compte |
| Historique effacé par une mise à jour | Relecture de toutes les anciennes versions, fichier abîmé mis de côté, sauvegarde en un fichier |
| Anciennes plaques et voitures étrangères non gérées | Ancien format lu sur les documents, papiers d'importation demandés |
| Rapport payé mais vide, crédits qui expirent | Achat unique, et une voiture entière gratuite pour juger avant |
| Rapport « propre », accident découvert après | « Ce que Tacot ne peut pas voir » est écrit dans chaque dossier |
| Note d'IA à 0/100 sans explication | Pas de note : une phrase de l'annonce citée pour chaque remarque |

## Idées de mouvement

Le panneau qui tombe et se plante et les ressorts s'inspirent de projets libres très suivis : Pow (EmergeTools, MIT) et
open-swiftui-animations (Amos Gyamfi). Aucun code ni image n'en est repris, il n'y a donc rien à créditer dans l'appli.

## Prix

Gratuit : vérifier autant d'annonces qu'on veut, contrôler un RIB, suivre un prix, le message au vendeur, la recherche du garage, le dossier PDF, et une voiture analysée en entier.
La protection contre les arnaques n'est jamais payante. Le Pass, 2,99 € une seule fois, ouvre l'analyse complète de toutes les voitures et la comparaison.

## Avant la mise en vente

1. Créer la fiche sur App Store Connect : nom Tacot, identifiant `com.padelup.tacot`. L'API d'Apple ne sait pas le faire.
2. Vérifier que le nom est libre : App Store, puis data.inpi.fr, classes 9, 12 et 42.
3. Remplir `Publisher` dans `LegalTexts.swift` (nom, statut, adresse, téléphone, immatriculation, médiateur), relancer `tools/site`, republier `site/` : les mentions légales en ligne sont incomplètes.
4. Déclarer le statut de professionnel (DSA) dans App Store Connect. L'adresse, le téléphone et l'e-mail y sont publics.
5. Faire relire les pages légales par un avocat.
6. Lancer « Tacot - achat » pour créer le Pass, puis essayer un vrai achat dans TestFlight.

## Entretien

- Le 6 janvier 2027, l'Annuaire des Entreprises passe aux codes d'activité 2025 : `Company.isCarTrade` connaît déjà les deux.
- Relire `Law.swift` à chaque changement de loi, et `pannes.json` quand un constructeur change une prise en charge.
- Chaque année, la DVSA publie de nouveaux contrôles : `tools/fiabilite.py`.

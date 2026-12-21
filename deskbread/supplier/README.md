# Dossier fournisseur Deskbread

| Fichier | Rôle |
|---|---|
| `files/deskbread-spec-rfq.pdf` | Fiche technique et demande de prix, anglais et chinois, 7 pages |
| `files/*.step`, `files/*.stl` | Modèles 3D en millimètres ; le STEP fait foi pour la forme |
| `files/deskbread-face-artwork.svg` | Visage à plat, 1 unité = 1 mm |
| `files/deskbread-face-artwork.dxf` | Le même visage en DXF (mm), un calque par encre ; refait par `cad/build_artwork_dxf.py` |
| `rfq-message.md` | Message à envoyer, anglais et chinois |
| `suppliers.md` | Fabricants à contacter, avec coordonnées |

## Refaire les fichiers

    python cad/build_cad.py files          # cadquery 2.x
    python3 build_spec.py                  # CJK_FONTS=<dossier @fontsource> pour le chinois
    node spec_pdf.js                       # Playwright

Les cotes sont déclarées en tête de `cad/build_cad.py` et de `build_spec.py` : changer les deux ensemble.

## D'où viennent les cotes

Plan officiel Apple « iPhone Duo Dimensional Drawings » (9 septembre 2026) : la vitre des caméras dépasse le dos de 5,72 mm.
Téléphone ouvert, à plat, il repose sur le bord extérieur des objectifs et sur le bord opposé. À l'emplacement du patin,
le vide à combler vaut entre 5,4 et 5,7 mm selon le point d'appui réel des objectifs : d'où les trois hauteurs d'essai
(5,4 / 5,6 / 5,8). La bonne hauteur se choisit sur un vrai téléphone avant de lancer l'outillage de série.

## Version aimantée : à valider avant de produire

Le même plan Apple interdit aux accessoires tout aimant ou métal magnétique à cet endroit du dos (zone hachurée
MagSafe, note 7). Téléphone fermé, le capteur qui détecte un étui rabat se trouve à une dizaine de millimètres du patin et
l'aimant de fermeture du téléphone est juste à côté. Un aimant ici peut donc éteindre l'écran à tort ou gêner la
fermeture. La fiche demande deux variantes détachables : B1 à gel réutilisable (sans aimant) et B2 aimantée,
cette dernière en échantillons d'essai seulement.

## Liens envoyés aux fabricants

Le PDF, l'archive 3D et le DXF du visage sont servis par le site, dans un dossier `/rfq/<code>/` non répertorié et exclu des moteurs de
recherche. Le code n'est pas dans le dépôt : `site/build.py` le lit dans `site/.rfq-token` (ou la variable `RFQ_TOKEN`).
Sans ce fichier, un nouveau déploiement retire le dossier et les liens déjà envoyés cessent de marcher ; le code se
retrouve dans les e-mails envoyés (dossier « Envoyés » de la messagerie du site).

## Suivi

Demande de prix envoyée le 4 décembre 2026 à Qiguang, Better Silicone, HordRT et JWT.
HordRT a répondu le jour même : il décline (« beyond our capacity and we do not have a price advantage »).
Même demande envoyée ensuite à RY Silicone (support@rysilicone.com) et à Hangzhou Bright (sales@brightrubberplastic.com).
Dongguan Qeehin (contacté par le propriétaire via Alibaba) étudie la version aimantée : il a ouvert le modèle 3D et
demandé les exigences de l'aimant et la matière de la pastille ; réponse fournie (NdFeB Ø6 × 1,5 axial, SUS430 Ø9 × 0,30).
Better Silicone (Emma Chen) a répondu le 4 décembre et demandé le visage en DWG/DXF : DXF envoyé par lien le jour même.
Le 18 décembre, Qeehin (Anna Wen) indique que le patin est trop petit pour surmouler l'aimant et propose de mouler le
silicone seul puis d'y enfoncer l'aimant, retenu par une lèvre plus étroite que lui. Elle demande le fichier 3D : fait par
`cad/build_pressfit_magnet.py` (lèvre 0,25 mm, ouverture Ø5,0, logement Ø6,0) avec la coupe cotée
`files/deskbread-B2-magnet-press-fit-section.png` (`cad/draw_pressfit_section.py`).

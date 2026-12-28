# Ce que Subflip reprend d'autres projets

## Logos des services

Les dessins des tuiles (`assets/catalog.json`) viennent de [simple-icons](https://github.com/simple-icons/simple-icons),
version 16.41.0, publié sous licence **CC0 1.0** (domaine public). 105 des 143 services du catalogue ont un dessin ;
les 38 autres, absents de simple-icons, sont représentés par une ou deux lettres sur un fond de couleur.

La licence CC0 porte sur les fichiers de dessin, pas sur les marques : **les noms et les logos restent la propriété
de leurs détenteurs**. Subflip ne s'en sert que pour permettre à chacun de reconnaître ses propres abonnements,
n'est affilié à aucun de ces services et n'est soutenu par aucun d'eux. La même mention figure dans les réglages
de l'app.

Si un détenteur de marque, Apple ou Google demande le retrait d'un logo, il suffit de passer son entrée en lettres
dans `tools/catalog.py` (slug à `None`) et de relancer l'outil : la tuile garde sa couleur et affiche l'initiale.

## Icônes de l'app

Les pictogrammes (boutons, icônes proposées pour une pièce) sont ceux de [Material Symbols](https://github.com/google/material-design-icons),
de Google, livrés avec Flutter sous licence **Apache 2.0**.

## Police

[Inter](https://rsms.me/inter/), de Rasmus Andersson et des contributeurs du projet Inter, sous licence
**SIL Open Font License 1.1** (`assets/fonts/OFL.txt`). Fichiers : Regular, Medium, SemiBold, Bold.

## Icône de l'app

Dessinée par `tools/icon.py`, sans image ni logo d'un tiers.

## Bibliothèques

Flutter et les paquets `material_ui`, `intl`, `path_parsing`, `shared_preferences`, `in_app_purchase` et
`flutter_local_notifications` (licences BSD à trois clauses), `timezone` (BSD à deux clauses). Leurs textes de
licence sont embarqués dans l'app par Flutter.

Les widgets de l'écran d'accueil n'utilisent aucune bibliothèque tierce. Leurs images des services
(`widget_assets/tiles/`) sont les mêmes dessins que ceux de l'app, rendus en PNG.

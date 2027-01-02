# Rosace

Rosace réunit au même endroit les rendez-vous, les tâches, les notes, les temps de trajet et les billets, pour
iPhone et iPhone Duo. Tout se pilote d'une main : un bouton rond ouvre une **rosace** (un menu en deux anneaux,
pour créer ou changer d'écran), un second appui ouvre un **pavé virtuel** dont le pointeur atteint le haut de
l'écran.

- Identifiant : `com.padelup.rosace` · gratuite, avec un achat unique (Pass Rosace, 1,99 €), sans compte, sans serveur : tout reste sur l'appareil.
- Langues : français, anglais, allemand, japonais.
- Site : https://rosace-app.netlify.app. L'accueil fait essayer l'app sur un iPhone Duo en 3D (`site/demo/README.md`) ;
  `/fr/`, `/en/` et `/ja/` sont l'assistance et la confidentialité, dont les adresses figurent sur la fiche App Store.

L'app est écrite en SwiftUI, sans dépendance. Elle a été refaite de zéro à partir de quatre captures de
présentation d'une app perdue : le code, le nom et l'icône sont nouveaux ; les données de l'ancienne app ne
sont pas récupérables.

## Ce que fait l'app

| | |
|---|---|
| **Fermé, plein écran** (`Layout.swift`, `Theme.swift`) | Sur l'écran extérieur de l'iPhone Duo, le calendrier va jusqu'aux bords ; l'en-tête contourne l'appareil photo. |
| **La rosace** (`Wheel.swift`, `WheelGeometry.swift`) | Anneau du centre : rendez-vous, tâche, note, scan, saisie, aujourd'hui. Anneau extérieur : les écrans. Un appui, ou un glissé depuis le bouton. |
| **Le pavé virtuel** (`Pad.swift`) | Un pavé tactile en bas de l'écran : on glisse pour déplacer un pointeur, on touche pour appuyer là où il se trouve. Déplaçable, redimensionnable. |
| **Ouvert, deux volets** (`Layout.swift`) | La liste ou l'accueil à gauche, le détail à droite, une barre d'écrans sur le bord. |
| **Depuis la liste** (`Rows.swift`) | « Itinéraire » ouvre Plans, « Lien » ouvre l'adresse notée, la vignette ouvre l'image jointe (billet, plan). |
| **Calendrier** (`CalendarScreen.swift`, `Planner.swift`) | Liste, semaine, mois, par tag ; filtre par tag ; mode images ; répétitions. |
| **Calendrier de l'iPhone** (`PhoneCalendar.swift`, `PhoneImport.swift`) | Si on l'allume, les rendez-vous de l'iPhone s'affichent dans Rosace et suivent leurs changements ; un tag par calendrier. Lecture seule : ce que l'on ajoute ici (images, trajet, liste) reste ici. |
| **Accueil** (`HomeScreen.swift`) | La journée : compteurs, rendez-vous à confirmer, fil des heures. |
| **Création rapide** (`Input.swift`, `Parser.swift`) | « dentiste demain 15h » devient un rendez-vous ; scan d'un document avec lecture de la date. |
| **Trajets** (`Editor.swift`, `Notify.swift`) | Les heures de départ et d'arrivée du trajet se notent avec le rendez-vous et s'affichent dans la liste ; rappel avant, notification à l'arrivée sur place (déclenchée par iOS). |
| **Tâches, notes, échéances, boîte de réception, anniversaires** (`Screens.swift`) | |
| **Pass Rosace** (`Pass.swift`) | Un seul achat débloque le scan, le calendrier de l'iPhone, les images jointes et les échéances. Le verrou est à l'entrée : ce qui est déjà noté reste là. Ceux qui ont payé la 1.0 ont tout. Essais : `Achat/` (boutique d'essai `Rosace.storekit`) et `testSansPass` ; `-shot <écran>+gratuit` montre l'app sans le Pass. |
| **Sauvegarde** (`Settings.swift`, `Store.swift`) | Export et import d'un fichier ; rien n'est envoyé ailleurs. |

Limite connue : les éléments du système (clavier, sélecteur de date, sélecteur de photos, appareil photo) ne
répondent qu'au doigt, pas au pointeur du pavé.

## Construire

```sh
cd rosace && xcodegen generate && open Rosace.xcodeproj      # sur un Mac, avec XcodeGen
```

Le cœur (dates, répétitions, lecture d'une phrase, géométrie de la rosace) se teste sans interface, sur Mac
comme sur Linux :

```sh
cd rosace/Rosace && swiftc -O -o /tmp/essais Model.swift Dates.swift Planner.swift Parser.swift Store.swift \
  PhoneImport.swift Samples.swift Strings.swift WheelGeometry.swift ../Tests/main.swift && /tmp/essais
python3 rosace/tools/textes.py        # chaque texte du code a sa traduction anglaise et japonaise
```

Lancée avec `-shot <écran>`, l'app s'ouvre sur un écran donné avec les données d'exemple (une famille
inventée) : `mois`, `liste`, `roue`, `pave`, `accueil`, `detail`, `jour`, `image`…

## Les flux GitHub

| Flux | Quand | Ce qu'il fait |
|---|---|---|
| **Rosace - captures** (`rosace-shots.yml`) | envoi sur `claude/**` | essais du cœur, compilation simulateur, captures iPhone Duo fermé et ouvert et iPhone (liste dans `ci.txt`), compilation pour un vrai appareil ; résultats sur la branche `ci-rosace-tour`, un dossier par écran |
| **Rosace - fiche** (`rosace-fiche.yml`) | envoi sur `claude/**` des outils ou des affiches | enregistre l'identifiant, puis complète la fiche App Store quand elle existe ; compte rendu sur `ci-rosace-fiche` |
| **Rosace - TestFlight** (`rosace-testflight.yml`) | envoi sur `main` | compile, signe et envoie sur TestFlight, une fois la fiche créée |

## La fiche App Store

Tout est dans [`store/fiche.md`](store/fiche.md) : ce qu'il faut saisir à la main (créer la fiche, la
confidentialité), et ce que les outils remplissent (`tools/listing.py` pour les textes, `tools/captures.py`
pour les affiches de `store/<langue>/`, `tools/links.py` pour les adresses, `tools/release.py` pour le reste).
Rien n'est soumis à Apple tant que `store/release.json` dit `"submit": false`.

## Le film

[`film/`](film/README.md) : 24 secondes, fait avec Cinetic Studio à partir des captures de l'app.

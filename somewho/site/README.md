# Somewho : la page d'accueil

Une page, en 14 langues, publiée sur https://somewho.netlify.app. Elle reprend les textes et les captures de la fiche App Store (`../store`), donc rien n'est écrit deux fois.

| Fichier | Rôle |
| --- | --- |
| `page.html` | Le gabarit de la page (mise en forme et script) |
| `build.py` | Fabrique `dist/` : textes de `../store/listing.json`, titres de `../store/shots.json`, textes des lettres repris de l'app (`../app/src/locales`), captures iPhone allégées |
| `get.html` | La page `/get` : un seul lien pour tous les téléphones (voir plus bas) |
| `make-og.js` | Refait `og.jpg`, l'image affichée quand on partage le lien |

## Le lien vers l'App Store

Tant qu'Apple n'a pas publié l'app, la page affiche « Bientôt sur l'App Store ». À chaque visite elle demande à Apple si l'app existe (recherche publique `itunes.apple.com/lookup`) : le jour où c'est le cas, le bouton devient le lien de téléchargement, sans rien toucher. Si cette recherche tarde, passer `FORCE_LIVE` à `true` dans `page.html` et republier.

Sur iPhone, Safari affiche en plus, en haut de la page, la carte d'Apple qui ouvre l'app sur l'App Store (balise `apple-itunes-app`), dès que l'app est publiée.

## Un seul lien pour tous les téléphones

https://somewho.netlify.app/get envoie un iPhone ou un iPad sur l'App Store et un téléphone Android sur Google Play ; sur un ordinateur, la page reste affichée avec les deux boutons. C'est le lien à mettre dans une publicité, une bio ou un message quand on ne sait pas quel téléphone a la personne. `build.py` la fabrique depuis `get.html`.

## Refaire et publier

    python3 site/build.py        # demande ffmpeg
    cd site/dist && zip -r ../landing.zip .

puis déposer l'archive sur le site Netlify `somewho` (onglet Deploys). À refaire quand les textes de la fiche ou les captures changent.

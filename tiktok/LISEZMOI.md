# Usine à vidéos TikTok

Un fichier JSON par vidéo. La voix (ElevenLabs), les sous-titres, le montage et le MP4 se font tout seuls sur GitHub.

## Faire une vidéo

1. Ajoute un fichier dans `tiktok/videos`, par exemple `02-sans-macbook.json` (pars de `01-la-preuve.json`).
2. Si la vidéo montre une capture, range-la d'abord dans `tiktok/public/captures`.
3. Pousse. Onglet **Actions** > **TikTok - vidéo** : en quelques minutes, le MP4 et sa description sont dans l'artefact, en bas de la page du run.
4. Dans TikTok, à la publication : coche **Contenu généré par IA**.

Une seule fois : ajoute ta clé ElevenLabs dans Settings > Secrets and variables > Actions, sous le nom `ELEVENLABS_API_KEY`. Jamais dans un fichier.

## Le JSON

```json
{
  "titre": "La preuve",
  "description": "La description TikTok",
  "hashtags": ["#appios", "#ia", "#claude"],
  "scenes": [
    {
      "dit": "Cette app m'a rapporté {2 700|deux mille sept cents} euros. C'est tout.",
      "plans": [
        { "texte": "*2 700 €* avec une app", "mascotte": "etonnee", "vedette": true },
        { "des": "C'est tout", "texte": "C'est *tout.*", "visuel": { "type": "capture", "fichier": "foldly-accueil.png" }, "mascotte": "salut" }
      ]
    }
  ]
}
```

- `dit` : ce que la voix lit. `{2 700|deux mille sept cents}` affiche le nombre et prononce les mots.
- `plans` : les images de la scène. Vise un changement toutes les 2 à 3 secondes. `des` donne les premiers mots prononcés du plan : c'est la voix qui cale le montage.
- `texte` : le gros texte. `*Entre étoiles*`, il est en rouge.
- `mascotte` : `salut`, `etonnee`, `clin`, `fiere`, `reflexion`, `celebration`. En coin, ou au centre avec `"vedette": true`.
- `accent` : le mot qui fait rebondir le texte rouge sous une pluie de pièces.
- `"format": "studio"` (à côté du titre) : fond sombre, étapes numérotées, grandes maquettes, l'avion sur sa piste. C'est le format des vidéos depuis la 4. Avec ce format :
  - `surtitre` : la petite ligne au-dessus du titre. `etape` : le numéro de l'étape, avec la barre de progression.
  - `suite: true` : garde le visuel du plan d'avant, qui continue de s'animer pendant que le titre change.
  - Trois visuels en plus : `examen` (une app contrôlée, puis tamponnée), `trio` (trois tuiles), `achat` (un achat intégré).
  - `teinte` : l'éclairage à partir de ce plan : `bleu`, `vert`, `or`, `rouge`, `violet`.
- `"duree": [70, 90]` (à côté du titre) : hors de ces bornes, la vidéo n'est pas rendue. TikTok ne paie rien sous 60 secondes.
- `"avantDePublier": ["…"]` (à côté du titre) : ce qu'il faut vérifier avant de publier. C'est écrit dans le fichier de description.
- Un `[CROCHET EN MAJUSCULES]` oublié dans le texte bloque la voix et le rendu : il attend un vrai chiffre.
- `"format": "vol"` (à côté du titre) : un seul plan-séquence en 3D, la caméra suit l'avion d'un panneau à l'autre. Sans ce réglage, les plans restent séparés, comme dans les vidéos 1 à 3. Avec ce format :
  - `ciel` sur un plan : `jour`, `orage`, `eclaircie`, `couchant`, `nuit`, `aube`. Il reste jusqu'au plan qui en demande un autre.
  - `eclair` sur un plan : le mot prononcé où la foudre tombe.

| `visuel.type` | Ce que ça montre | Réglages |
|---|---|---|
| `capture` | une image ou une vidéo de `public/captures` | `fichier`, `cadre` (`carte` ou `decoupe`), `fond`, `zoom` (`x`, `y` en %, `echelle`), `debut`, `vitesse` |
| `chiffre` | un chiffre qui monte | `valeur`, `prefixe`, `suffixe`, `libelle` |
| `etapes` | des étapes qui se cochent | `titre`, `sousTitre`, `etapes` (`nom`, `duree`, `des`) |
| `code` | du code qui s'écrit | `fichier`, `lignes`, `flou` (floute à partir de cette ligne) |
| `liste` | des cartes qui arrivent quand on les dit | `items` (`texte`, `signe` : `plus`, `moins`, `point`, `des`) |
| `mac`, `sansmac` | un MacBook, ou le même barré | `prix` (une étiquette) |
| `trajet` | quatre étapes reliées, qui s'allument quand on les dit | `etapes` (`nom`, `icone` : `code`, `branche`, `mac`, `nuage`, `telephone`, `des`, `plusTard`) |
| `tarifs` | un tableau de prix | `items` (`nom`, `note`, `prix`, `des`) |
| `bulle` | un message qui s'écrit | `auteur`, `texte`, `ecrit` (le mot où il commence) |
| `ecrans` | jusqu'à trois écrans détourés | `fichiers` |
| `brief` | une liste numérotée | `lignes` (quatre au plus) |
| `refus` | une app tamponnée | `nom`, `tampon` |
| `decalage` | ce qui est annoncé, puis la réalité | `dit` et `vrai` (`titre`, `texte`, `des`) |
| `formulaire` | des champs, dont un qui manque | `titre`, `champs` (`nom`, `manque`, `des`) |
| `profil` | ta bio TikTok | `compte`, `adresse`, `ecrit` et `clic` (les mots où l'adresse s'écrit, puis devient un lien) |
| `compteur` (studio) | un compteur à rouleaux qui s'arrête sur un mot | `valeur`, `prefixe`, `suffixe`, `libelle`, `note`, `des`, `mystere` (illisible jusqu'au mot) |
| `bilan` (studio) | les vrais chiffres d'une app, un grand et deux petits | `icone`, `nom`, `detail`, `items` (`valeur`, `prefixe`, `suffixe`, `libelle`, `des`) |
| `interrupteur` (studio) | un réglage qui s'allume | `titre`, `sousTitre`, `lignes` (`nom`, `des`), `des` |
| `regles` (studio) | des lignes barrées, puis la bonne | `items` (`texte`, `vrai`, `des`) |
| `chaine` (studio) | trois maillons reliés | `maillons` (`nom`, `role`, `picto`, `des`) |
| `calendrier` (studio) | les jours du défi, puis leurs formats | `jours`, `formats` (quatre), `couleurs` (le mot où ils se colorent) |
| `grille` (studio) | quatre tuiles, une par format | `items` (`nom`, `picto`, `des`), `choix` (le mot où la lumière tourne) |
| `abonnement` | le bouton (les sous-titres s'effacent pendant ce plan) | `bouton` |

## La voix

`voix.config.json` : toujours la même voix pour toutes les vidéos. La voix d'une vidéo n'est refaite que si son texte ou ce fichier change ; sinon, aucun crédit n'est dépensé.

Sans clé sur GitHub : fais la même voix ailleurs (Will, Eleven v4), puis `npm run importer-voix -- <video> mots.json <adresse du son>`. GitHub prend le son à cette adresse au rendu suivant.

Sur GitHub, une voix neuve est rangée toute seule dans `public/voix`, sur la branche : elle est gratuite pour les rendus suivants.

## Sur un ordinateur (facultatif)

```
npm ci
npm run verifier                                   relit tous les JSON
npm run voix -- 01-la-preuve                       la voix (--refaire : une autre prise)
npm run rendre -- 01-la-preuve                     sortie/01-la-preuve.mp4
npm run rendre -- 01-la-preuve --images 0,60 --zones   des images seules, avec les zones cachées par TikTok
CHROME=/usr/bin/google-chrome npm run rendre -- …      si Remotion ne peut pas télécharger son navigateur
```

Inspiré de [script-reels](https://github.com/jackynote/script-reels) (MIT). Le compteur à rouleaux et les tuiles s'inspirent de [Remocn](https://github.com/Remocn/remocn) (MIT), le rythme de [tiktok-video-skills](https://github.com/iart-ai/tiktok-video-skills) (MIT) ; rien n'en est copié. Polices : Paytone One et B612 Mono (OFL).

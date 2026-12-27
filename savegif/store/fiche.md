# SaveGIF : la fiche App Store

Tout ce qu'il faut saisir sur App Store Connect. Les longueurs ont été vérifiées contre les limites d'Apple.

## 1. Avant : les identifiants dans le portail développeur

developer.apple.com → Certificates, Identifiers & Profiles → **Identifiers** → **+**

1. **App Groups** : description `SaveGIF`, identifiant `group.com.padelup.savegif`.
   À faire à la main : la signature automatique ne sait pas le créer (comme pour Foldboard).
   C'est ce groupe qui laisse le clavier, le partage et les stickers lire la bibliothèque de l'app.
2. **App IDs → App** : description `SaveGIF`, Bundle ID « Explicit » `com.padelup.savegif`,
   cases **App Groups** et **iCloud** cochées. Sans lui, la fiche ne propose pas l'identifiant dans sa liste.

3. **Les trois extensions** : `com.padelup.savegif.keyboard`, `.share` et `.messages` sont créés par
   `savegif/tools/setup.py`, avec la case **App Groups** cochée. Il reste à leur rattacher le groupe, à la main,
   une fois pour chacun : Identifiers → l'identifiant → **App Groups** → **Configure** → cocher
   `group.com.padelup.savegif` → **Continue** → **Save**.
   Ni l'outil ni la signature automatique ne peuvent le faire : la clé API n'a pas accès aux groupes d'app.
   Tant que ce n'est pas fait, l'envoi TestFlight s'arrête à la signature (« Authentication failed », puis
   « No profiles for 'com.padelup.savegif.…' were found »).

## 2. Créer la fiche

appstoreconnect.apple.com → **Apps** → **+** → **Nouvelle app**

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Nom | `SaveGIF – Clavier GIF` (ou `SaveGIF` tout court s'il est libre) |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.savegif` |
| SKU | `savegif-001` |
| Accès utilisateur | Accès complet |

## 3. Informations sur l'app

| Champ | Valeur |
| --- | --- |
| Catégorie principale | Photo et vidéo |
| Catégorie secondaire | Utilitaires |
| Droits sur le contenu | L'app accède à du contenu de tiers (les posts X). Voir « Le risque à connaître ». |
| Classification par âge | Tout à « Non », sauf **Accès web sans restriction : Oui** (l'app affiche n'importe quel GIF public de X). La classification sera élevée ; c'est la réponse honnête. |
| Chiffrement | Rien à déclarer : `ITSAppUsesNonExemptEncryption` est déjà à « non » dans l'app. |
| Copyright | Le même que tes autres apps. |

## 4. Prix : app gratuite, un achat intégré

**Tarifs et disponibilité** : gratuit (0 €), tous les pays.

**Achats intégrés → +** (l'accord « Apps payantes » doit être actif dans Accords, informations fiscales et bancaires) :

| Champ | Valeur |
| --- | --- |
| Type | Non consommable |
| Nom de référence | `SaveGIF Pro` |
| Identifiant du produit | `com.padelup.savegif.pro` (exactement : c'est celui que l'app demande) |
| Prix | 0,99 € (France, pays de référence) : déjà réglé. |
| Nom affiché, français et anglais | `SaveGIF Pro` |
| Description, français (38/45) | `Clavier, stickers, éditeur, Live Photo` |
| Description, anglais (38/45) | `Keyboard, stickers, editor, Live Photo` |
| Capture pour la vérification | L'écran d'achat de l'app : `savegif/store/iap-review.png` (1242 × 2688, prise sur le simulateur, prix lu sur l'App Store). Déposée par `savegif/tools/iap.py` (workflow « SaveGIF - fiche »). |

Le premier achat intégré s'envoie avec la première version de l'app : sur la page de la version, section
« Achats intégrés », ajoute `SaveGIF Pro` avant de soumettre.

Ce que l'app fait :

- **Gratuit** : enregistrer les GIFs de X en GIF ou MP4, la bibliothèque (recherche, favoris, collections, iCloud),
  le partage depuis X, le raccourci « Enregistrer le GIF copié ».
- **SaveGIF Pro** : le clavier GIF, les stickers, l'export de l'éditeur, la taille cible, la Live Photo, et les deux
  raccourcis qui rendent le fichier GIF (« Enregistrer un GIF de X », « Obtenir mon dernier GIF »).
- **Trois essais gratuits** des créations Pro (montage, sticker, Live Photo, taille cible) avant l'écran d'achat.
  Le clavier et les deux raccourcis demandent Pro tout de suite.

## 5. Textes : français

| Champ | Texte |
| --- | --- |
| Nom (21/30) | `SaveGIF – Clavier GIF` |
| Sous-titre (29/30) | `Stickers, éditeur, Live Photo` |
| Texte promotionnel (147/170) | Tes GIFs dans toutes tes apps : un clavier qui les garde à portée de pouce, des stickers détourés, un éditeur, et l'export à la taille que tu veux. |
| Mots-clés (100/100) | `mème,meme,animé,animation,boucle,réaction,mp4,vidéo,autocollant,drôle,créer,messages,recadrer,couper` |

Description (1643/4000) :

```
SaveGIF garde tes GIFs préférés et les met là où tu en as besoin.

Colle le lien d'un post X : le GIF s'ouvre. Enregistre-le en GIF ou en MP4, puis fais-en ce que tu veux.

UN CLAVIER GIF À TOI
Ta bibliothèque dans toutes tes apps. Passe au clavier SaveGIF, touche un GIF, colle. Le clavier n'a pas de touches de lettres et n'envoie rien sur Internet.

DES STICKERS DÉTOURÉS
L'iPhone repère le sujet et retire le fond. Tes stickers animés arrivent dans Messages et peuvent partir en paquet vers WhatsApp.

LA BONNE TAILLE DU PREMIER COUP
Discord, X, WhatsApp ou « léger » : l'app ajuste la taille et la fluidité pour passer sous la limite.

UN PETIT ÉDITEUR
Couper, recadrer (1:1, 4:5, 16:9, 9:16), ralentir ou accélérer, jouer à l'envers ou en boomerang, écrire un texte.

UNE BIBLIOTHÈQUE QUI SE CHERCHE
Tape « chat » ou un mot écrit dans le GIF : l'iPhone reconnaît le contenu sur l'appareil. Favoris, collections, et ta liste te suit sur tes appareils avec iCloud.

SANS COPIER-COLLER
Depuis X : Partager, puis SaveGIF. Trois raccourcis sont prêts dès l'installation, pour Siri, l'app Raccourcis et le bouton Action.

LIVE PHOTO
Transforme un GIF en Live Photo dans ta photothèque.

GRATUIT, ET PRO SI TU VEUX
Enregistrer les GIFs, la bibliothèque et le partage depuis X sont gratuits. SaveGIF Pro, un achat unique sans abonnement, débloque le clavier, les stickers, l'éditeur, la taille cible, la Live Photo et les raccourcis d'automatisation. Trois essais des outils Pro sont offerts.

Pas de compte, pas de publicité, rien n'est collecté. N'enregistre que des contenus que tu as le droit d'utiliser. SaveGIF n'est pas affiliée à X Corp.
```

## 6. Textes : anglais (États-Unis)

À ajouter comme deuxième langue de la fiche.

| Champ | Texte |
| --- | --- |
| Nom (22/30) | `SaveGIF – GIF Keyboard` |
| Sous-titre (29/30) | `Stickers, editor, Live Photos` |
| Texte promotionnel (127/170) | Your GIFs in every app: a keyboard that keeps them one tap away, cut-out stickers, an editor, and exports at the size you need. |
| Mots-clés (96/100) | `meme,memes,animated,loop,reaction,mp4,video,maker,funny,cutout,trim,crop,messages,save,boomerang` |

Description (1533/4000) :

```
SaveGIF keeps your favorite GIFs and puts them where you need them.

Paste the link of an X post and the GIF opens. Save it as a GIF or an MP4, then make it yours.

YOUR OWN GIF KEYBOARD
Your library in every app. Switch to the SaveGIF keyboard, tap a GIF, paste. The keyboard has no letter keys and sends nothing over the Internet.

CUT-OUT STICKERS
Your iPhone finds the subject and removes the background. Your animated stickers show up in Messages and can be sent as a pack to WhatsApp.

THE RIGHT SIZE, FIRST TIME
Discord, X, WhatsApp or "light": the app adjusts size and smoothness to fit under the limit.

A SMALL EDITOR
Trim, crop (1:1, 4:5, 16:9, 9:16), slow down or speed up, play in reverse or as a boomerang, add a caption.

A LIBRARY YOU CAN SEARCH
Type "cat" or a word written in the GIF: your iPhone recognizes the content on device. Favorites, collections, and your list follows you across devices with iCloud.

NO COPY AND PASTE
From X: Share, then SaveGIF. Three shortcuts are ready at install, for Siri, the Shortcuts app and the Action button.

LIVE PHOTO
Turn a GIF into a Live Photo in your photo library.

FREE, AND PRO IF YOU WANT
Saving GIFs, your library and sharing from X are free. SaveGIF Pro, a one-time purchase with no subscription, unlocks the keyboard, stickers, the editor, target size, Live Photo and automation shortcuts. Three free tries of the Pro tools are included.

No account, no ads, nothing is collected. Only save content you have the right to use. SaveGIF is not affiliated with X Corp.
```

## 7. Confidentialité de l'app

Réponse cohérente avec l'app : **« Données non collectées »**. Pas de compte, pas de publicité, pas d'outil de
mesure, pas de serveur à nous. Pour trouver la vidéo d'un post, l'app interroge X puis, si X ne répond pas, les
services publics fxtwitter et vxtwitter : ils reçoivent le numéro du post, rien sur l'utilisateur. La politique
de confidentialité doit le dire. C'est toi qui engages ta responsabilité sur cette déclaration : relis la
définition d'Apple au moment de répondre.

## 8. Notes pour la vérification (champ « Notes », en anglais)

```
SaveGIF needs no account and has no server of its own.

How to test: in X, copy the link of a public post that contains a GIF, open SaveGIF and tap Paste. The GIF opens; "Save to Photos" exports it as a GIF or an MP4. The app only reads public posts, one at a time, from a link the user provides.

Keyboard: Settings > General > Keyboard > Keyboards > Add New Keyboard > SaveGIF, then turn on Allow Full Access. Full access is only used to copy the tapped GIF to the clipboard. The keyboard has no letter keys and makes no network request.

Share extension: in X, share a post and pick SaveGIF.
Stickers: open a GIF > Sticker > Add to my stickers. They appear in the SaveGIF iMessage app.
App Shortcuts: "Save the copied GIF", "Save a GIF from X" and "Get my latest GIF" are available in the Shortcuts app without setup.

In-app purchase: "SaveGIF Pro" (non-consumable, com.padelup.savegif.pro), bought once, no subscription.
Free: saving GIFs from X as GIF or MP4, the library, the share extension, the "Save the copied GIF" shortcut.
Pro: the keyboard, stickers, exporting from the editor, target size, Live Photo, and the two shortcuts that return the GIF file. Three free uses of the Pro tools are offered before the purchase screen appears.
To see the purchase screen: tab "Keyboard & more" > "Unlock SaveGIF Pro". "Restore my purchase" is on the same screen.

No ads, no analytics, no data collected.
```

Coordonnées de contact : les mêmes que pour tes autres apps. Pas de compte de démonstration à fournir.

## 9. Ce qu'il manque encore avant l'envoi en vérification

- **Pages de confidentialité et d'assistance** : faites. Les pages sont en ligne (`savegif/site`, projet
  Netlify `savegif-app`) et `savegif/tools/links.py` les inscrit dans la fiche là où le champ est vide.
  Confidentialité : `https://savegif-app.netlify.app/fr/privacy.html` et `/en/privacy.html`.
  Assistance : `https://savegif-app.netlify.app/fr/` et `/en/`. Relis la page de confidentialité : elle t'engage.
- **Captures d'écran** : faites. Cinq affiches par langue (`savegif/store/fr` et `en`, 1290 × 2796), composées
  par `savegif/store/make.mjs` à partir de captures du simulateur prises avec les seuls GIFs de démonstration
  (flux « SaveGIF - captures » lancé avec `store=1`). `savegif/tools/captures.py` les dépose sur la fiche.
  Une sixième affiche par langue (`fr/imessage`, `en/imessage`) va dans le jeu de l'extension iMessage : Apple
  refuse l'envoi d'une app qui embarque un tiroir de stickers sans capture de ce type.
- **Build** : fait. Le build 7 est sur TestFlight, essayé sur iPhone, et rattaché à la version 1.0.
- **Achat SaveGIF Pro** : prêt à partir en vérification avec la version (175 pays, capture, note).
- **Trois réponses à donner sur le site App Store Connect** : Apple refuse l'envoi tant qu'elles manquent, et la
  clé d'API n'y a pas accès.
  1. *Confidentialité de l'app* (menu de gauche de la fiche) : répondre comme au point 7, puis **Publier**.
  2. *Conformité de l'app* (page « App Compliance »), déclaration **Security Assessment** pour la Chine
     continentale : l'app a-t-elle des fonctions soumises à une évaluation de sécurité (par exemple diffuser du
     contenu généré par IA ou synthétique) ?
  3. Même page, déclaration **AI-Generated Content** pour la Chine continentale : l'app propose-t-elle un
     service d'IA générative (assistant conversationnel, génération d'images ou de vidéos) ?
  Ce que fait SaveGIF, pour répondre juste : aucune IA générative, aucun contenu créé par l'app. Le détourage
  des stickers isole un sujet déjà présent dans l'image, sur l'appareil. Ces déclarations t'engagent : c'est à
  toi de les valider.
- **Envoi** : flux « SaveGIF - fiche » lancé avec `submit=1` (ou `"submit": true` dans `store/release.json`).
  Il joint la version et l'achat à la même demande, et la version sort dès l'accord d'Apple (`"release": "auto"`).

## Le risque à connaître

La règle 5.2.3 de l'App Store interdit d'enregistrer des contenus venant de services tiers sans leur autorisation.
D'autres apps du même genre sont en ligne, mais Apple peut refuser celle-ci pour cette raison, et la fiche demande
de confirmer que tu as les droits sur le contenu de tiers auquel l'app accède. Le nom, le sous-titre et les mots-clés
ne citent ni X ni Twitter (marques déposées) ; la description et les notes le disent franchement.

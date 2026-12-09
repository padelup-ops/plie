# Foldpad — pavé tactile virtuel pour iPhone pliable

Quand l'iPhone est plié à moitié comme un mini-ordinateur portable, la moitié **haute** affiche la page web avec un curseur, et la moitié **basse** devient un pavé tactile :
- **Fond** : verre dépoli qui laisse voir la page floutée.
- **Grille** : points qui s'illuminent, grossissent et scintillent autour du doigt, avec un effet loupe, une onde et une traînée.
- **Barre d'outils** : pastilles de verre façon Safari (‹ ›, adresse, ↻, clavier, vitesse, ✕).

Le même moteur (`src/foldpad.js`, sans dépendance) est livré sous trois formes pour couvrir tous les navigateurs de l'iPhone.

## Installation

Sur iOS, **seuls Safari et Orion acceptent des extensions**. Chrome, Firefox, Edge et Brave pour iPhone n'en chargent aucune, d'où le bookmarklet.

| Navigateur iPhone | Méthode |
|---|---|
| Safari | Extension Safari (recommandé), ou bookmarklet |
| Chrome, Firefox, Edge, Brave, Opera… | **Bookmarklet** (`dist/bookmarklet.txt` ou `dist/install.html`) |
| Orion | Extension ou userscript |
| Safari + app « Userscripts » | `dist/foldpad.user.js` |

### Bookmarklet (tous les navigateurs)
1. Ouvrez `dist/install.html` et appuyez sur **Copy bookmarklet code**.
2. Ajoutez n'importe quelle page en favori, puis modifiez ce favori : remplacez son adresse par le code copié et nommez-le « Foldpad ».
3. Sur une page web, ouvrez le favori « Foldpad ». Dans Chrome iOS, vous pouvez aussi taper « Foldpad » dans la barre d'adresse et choisir le favori. Un second appui masque le pavé.

Le code est autonome (~89 Ko) : il ne télécharge rien et fonctionne hors ligne.

### Extension Safari (Mac + Xcode requis)
```bash
node build.mjs
xcrun safari-web-extension-converter dist/safari-extension \
  --app-name Foldpad --bundle-identifier com.example.foldpad --ios-only
```
1. Ouvrez le projet Xcode généré, choisissez votre iPhone comme cible, puis lancez l'app (⌘R).
2. Sur l'iPhone : **Réglages › Apps › Safari › Extensions › Foldpad**. Activez-la, puis choisissez « Autoriser » sur tous les sites.
3. Dans Safari, le bouton « puzzle » ouvre le popup Foldpad (activer/masquer, vitesse).

## Activation

- **Automatique** : quand le téléphone est plié, si le navigateur expose la *Device Posture API* (`navigator.devicePosture`, `@media (device-posture: folded)`) ou la *Viewport Segments API* (`window.viewport.segments`, 2 segments empilés). Le pavé couvre alors exactement le segment du bas, et il se masque au dépliage.
- **Manuelle** : le bouton rond en bas à droite. Sans API de pliage, le pavé occupe les 45 % du bas de l'écran ; cela fonctionne donc aussi sur un iPhone classique.

## Gestes

| Doigts | Geste | Action |
|---|---|---|
| 1 | glisser | déplacer le curseur (avec accélération) |
| 1 | tap | clic |
| 1 | double tap | double-clic (`dblclick`) et sélection du mot |
| 1 | triple tap | triple-clic et sélection du paragraphe |
| 1 | tap puis tap maintenu et glisser | glisser-déposer : curseurs `range`, sélection de texte, `draggable` HTML5, défilement automatique aux bords |
| 1 | appui long puis glisser | glisser-déposer (« cliquer-maintenir ») |
| 1 | appui long relâché | clic droit |
| 2 | tap | clic droit (`contextmenu`) |
| 2 | double tap | zoom intelligent 1× ↔ 1,6× |
| 2 | glisser | défilement naturel avec inertie. Envoie d'abord un événement `wheel` : cartes, carrousels et apps canvas le reçoivent comme d'un vrai trackpad |
| 2 | pincer | zoom (`wheel` + `ctrlKey` pour Google Maps, Figma ou les PDF, sinon zoom de la page de 0,5× à 3×) |
| 2 | rotation | événement `foldpad:rotate` (`event.detail.rotation`) |
| 2 | balayer depuis le bord gauche / droit | page précédente / suivante (flèche style Safari) |
| 3 | tap | clic milieu (`auxclick`, ouvre le lien dans un nouvel onglet) |
| 3 | balayer ← / → | page précédente / suivante |
| 3 | balayer ↑ / ↓ | haut / bas de la page |
| 3 | maintenir puis glisser | glisser à trois doigts |
| 4 | tap | afficher / masquer le clavier |
| 4 | balayer ↓ | masquer le pavé |

Une étiquette indique le geste reconnu (« Clic », « Défilement », « Zoom 1.6× »…). Pour la désactiver : `localStorage['foldpad:hints'] = '0'`. Les seuils sont réglables via `window.__foldpad.gestures`.

## API

```js
__foldpad.enable(); __foldpad.disable(); __foldpad.toggle(); __foldpad.isEnabled();
__foldpad.gestures            // seuils des gestes (modifiables)
```
Pour les auteurs de pages :
- Le survol CSS `:hover` ne peut pas être déclenché par des événements synthétiques. Foldpad ajoute donc l'attribut `data-foldpad-hover` sur l'élément survolé et ses ancêtres (exemple : `.menu[data-foldpad-hover] .sub { display:block }`). Les écouteurs `mouseenter` et `mouseover` fonctionnent normalement.
- La rotation à deux doigts émet l'événement `foldpad:rotate`.

## Limites

- **Détection du pliage** : Safari 27.1 sur iPhone Duo propose la Device Posture API et la Viewport Segments API, mais désactivées par défaut. Pour l'activation automatique : **Réglages › Apps › Safari › Avancé › Feature Flags**, puis activer « Device Posture API » et « Viewport Segments API ». Sinon, utilisez le bouton manuel.
- **Iframes d'autres domaines** : inaccessibles. Les iframes du même domaine sont gérées.
- **Pages à CSP stricte** : elles peuvent bloquer les bookmarklets. L'extension Safari n'est pas concernée.
- **Clics synthétiques** : ils ne permettent pas d'ouvrir les menus natifs `<select>` partout (`showPicker()` est tenté), ni de lancer certaines actions réservées aux gestes « de confiance » (plein écran, lecture audio avec son).

## Développement

```bash
node build.mjs            # génère dist/ (extension, userscript, bookmarklet, install.html) et demo/
open demo/index.html      # page de test : chaque geste met à jour un indicateur
```
Le projet est en JavaScript pur, sans dépendance. `build.mjs` n'utilise que les modules intégrés de Node.

Le code a été généré avec **opencode** et le modèle **NVIDIA Nemotron 3 Ultra** (`nvidia/nemotron-3-ultra-550b-a55b`, voir `opencode.json`), puis relu, corrigé et testé. Les 37 tests Playwright simulent de vrais événements tactiles multi-doigts sur iPhone émulé.

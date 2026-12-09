#!/usr/bin/env node
/* build.mjs — builds Foldpad distribution artifacts using only Node built-ins */

import { readFileSync, writeFileSync, mkdirSync, rmSync, existsSync, cpSync, readdirSync, statSync } from 'fs';
import { join, resolve, relative } from 'path';
import { deflateRawSync, crc32 } from 'zlib';

const ROOT = resolve('.');
const SRC = join(ROOT, 'src');
const DIST = join(ROOT, 'dist');
const EXT_DIR = join(DIST, 'safari-extension');
const DEMO_DIR = join(ROOT, 'demo');

function read(p) { return readFileSync(p, 'utf8'); }
function write(p, c) { writeFileSync(p, c, 'utf8'); }
function ensureDir(p) { mkdirSync(p, { recursive: true }); }
function removeDir(p) { if (existsSync(p)) rmSync(p, { recursive: true, force: true }); }

/** Every file under a folder, sorted, as paths relative to it. */
function filesUnder(dir, base = dir) {
  return readdirSync(dir).sort().flatMap(name => {
    const p = join(dir, name);
    return statSync(p).isDirectory() ? filesUnder(p, base) : [relative(base, p).split('\\').join('/')];
  });
}

/**
 * Writes a .zip from a list of { name, data } with Node alone. Dates are fixed, so the same sources always give
 * the same archive.
 */
function writeZip(path, entries) {
  const parts = [], central = [];
  let offset = 0;
  for (const { name, data } of entries) {
    const n = Buffer.from(name, 'utf8'), packed = deflateRawSync(data, { level: 9 }), crc = crc32(data);
    const head = Buffer.alloc(30);
    head.writeUInt32LE(0x04034b50, 0); head.writeUInt16LE(20, 4); head.writeUInt16LE(0x0800, 6); head.writeUInt16LE(8, 8);
    head.writeUInt16LE(0, 10); head.writeUInt16LE(0x5c21, 12); // 2026-01-01
    head.writeUInt32LE(crc, 14); head.writeUInt32LE(packed.length, 18); head.writeUInt32LE(data.length, 22); head.writeUInt16LE(n.length, 26);
    const dir = Buffer.alloc(46);
    dir.writeUInt32LE(0x02014b50, 0); dir.writeUInt16LE(20, 4); dir.writeUInt16LE(20, 6); dir.writeUInt16LE(0x0800, 8); dir.writeUInt16LE(8, 10);
    dir.writeUInt16LE(0, 12); dir.writeUInt16LE(0x5c21, 14);
    dir.writeUInt32LE(crc, 16); dir.writeUInt32LE(packed.length, 20); dir.writeUInt32LE(data.length, 24); dir.writeUInt16LE(n.length, 28);
    dir.writeUInt32LE(offset, 42);
    parts.push(head, n, packed); central.push(dir, n);
    offset += 30 + n.length + packed.length;
  }
  const size = central.reduce((t, b) => t + b.length, 0), end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0); end.writeUInt16LE(entries.length, 8); end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(size, 12); end.writeUInt32LE(offset, 16);
  writeFileSync(path, Buffer.concat([...parts, ...central, end]));
}
const zipOf = (dir, prefix = '') => filesUnder(dir).map(name => ({ name: prefix + name, data: readFileSync(join(dir, name)) }));

// Minify for bookmarklet (no dependencies, conservative):
// trim indentation, drop blank lines and whole-line comments, then
// percent-encode only the characters that break a javascript: URL.
function minifyForBookmarklet(source) {
  const out = source.split('\n')
    .map(l => l.trim())
    .filter(l => l && !l.startsWith('//') && !/^\/\*.*\*\/$/.test(l))
    .join('\n');
  return 'javascript:' + out.replace(/[%\n#" <>\u0080-\uffff]/g, c => encodeURIComponent(c));
}

// README content as a separate function to avoid template literal Unicode issues
function getReadmeContent() {
  return `# Foldpad — Pavé tactile virtuel pour iPhone pliable (iPhone Duo)

**Foldpad** transforme la moitié inférieure d'un iPhone pliant "clamshell" (pli horizontal, type iPhone Duo) en un trackpad en verre dépoli, tandis que la moitié supérieure affiche la page web avec un curseur de souris.

---

## 🎯 Fonctionnalités

- **Curseur** : flèche bleue 22px, style natif, change en pointeur sur les liens/boutons
- **Trackpad** : fond \`rgba(28,28,32,.72)\` + \`backdrop-filter: blur(24px)\`, grille de points subtils, halo lumineux sous le doigt
- **Barre supérieure** : retour \`‹\`, avance \`›\`, nom d'hôte, clavier ⌨, vitesse 1×/1.5×/2×/3×, fermer ✕
- **Gestion du pli** : auto-activation via **Device Posture API** (\`navigator.devicePosture.type === 'folded'\`) + **Viewport Segments API** (\`window.viewport.segments\` 2 segments verticaux) + media queries correspondantes. Fallback : 45% de la hauteur viewport.

---

## 👆 Gestes

| Doigts | Geste | Action |
|--------|-------|--------|
| **1** | **Déplacer** | Déplace le curseur (accélération : \`delta × speed × (1 + min(vitesse,3) × 0.8)\`) |
| **1** | **Tap (<200ms, <8px)** | Clic gauche (\`detail=1\`) à la position du curseur |
| **1** | **Double tap (≤300ms, ≤30px)** | Second clic \`detail=2\` + événement \`dblclick\`. Si cible = texte (pas input/textarea), sélectionne le mot sous le curseur |
| **1** | **Triple tap (≤300ms, ≤30px)** | Troisième clic \`detail=3\` + sélectionne le paragraphe entier (élément de bloc le plus proche : p, li, h1-h6, td, div avec texte) |
| **1** | **Tap → re-tap + hold (<300ms) → glisser** | Mode glisser : \`mousedown\` au début, \`mousemove\` (buttons=1) pendant, \`mouseup\` + \`click\` à la fin. Supporte \`<input type=range>\` |
| **1** | **Appui long (≥450ms, ≤8px) → glisser** | Glisser aussi ("click and hold"). Pulse visuel (\`fx.ripple\`) à la reconnaissance |
| **1** | **Appui long → relâcher sans bouger** | Clic droit (\`contextmenu\`), comme iOS |
| **n'importe quels** | **Glisser sélection texte** | En mode glisser, si début sur texte (pas input/textarea/range/draggable), construit sélection avec \`caretRangeFromPoint\` du point de départ au curseur courant via \`getSelection().setBaseAndExtent\` |
| **n'importe quels** | **Défilement auto aux bords** | En mode glisser, curseur dans les 30px du haut/bas de la zone curseur → défile le conteneur scrollable jusqu'à 12px/frame (proportionnel à la profondeur) via \`requestAnimationFrame\`, continue d'envoyer \`mousemove\` |
| **n'importe quels** | **HTML5 drag-and-drop natif** | En mode glisser, si élément de départ (ou ancêtre) a \`draggable="true"\`, envoie séquence \`DragEvent\` avec \`DataTransfer\` partagé : \`dragstart\` sur source, \`dragenter\`/\`dragover\` sur cible sous curseur, \`drop\` si dernier \`dragover\` \`defaultPrevented\`, puis \`dragend\` sur source. Enveloppé en try/catch |
| **2** | **Tap** | Clic droit (\`contextmenu\`) |
| **2** | **Double tap (≤350ms)** | Zoom intelligent : bascule zoom page entre 1 et 1.6 centré sur le curseur |
| **2** | **Glisser (vertical/horizontal)** | Défilement direction naturelle + inertie. **NOUVEAU** : avant défilement natif, envoie \`WheelEvent('wheel', {deltaX, deltaY, deltaMode:0, clientX, clientY, bubbles, cancelable, composed})\` sur la cible sous le curseur (deltas = -delta doigt). Si \`defaultPrevented\` (cartes, carrousels, scrollers custom, apps canvas), **ne pas** défiler nativement pour cette frame. Frames d'inertie envoient aussi des wheel events. Verrouille l'axe si un axe domine 2× pendant les premiers 12px |
| **2** | **Pinch (ratio distance > 8% avant verrouillage scroll)** | Zoom. Envoie d'abord \`WheelEvent\` avec \`ctrlKey:true\` et \`deltaY = -(ratioDelta)*300\` sur la cible (c'est ainsi que Google Maps, Figma, visionneuses PDF détectent le pinch trackpad). Si pas \`defaultPrevented\`, applique zoom page : garde \`state.zoom\` (clamp 0.5–3) comme CSS \`zoom\` sur \`document.body\` (WebKit/Blink), point sous curseur fixé par ajustement \`window.scroll\`. Retire zoom au \`disable()\`. Pinch et scroll exclusifs dans un geste : décide dans les premiers 12px lequel domine |
| **2** | **Rotation (angle > 15°)** | Envoie \`CustomEvent('foldpad:rotate', {detail:{rotation: degrés}, bubbles:true, composed:true})\` sur la cible (documenté pour auteurs de page). Pas d'action par défaut |
| **2** | **Swipe horizontal depuis bord gauche/droit du trackpad (début ≤24px du bord)** | Navigation précédent/suivant avec indicateur flèche visible glissant depuis ce bord dans le panneau (style Safari), déclenché au relâchement si glissé > 80px |
| **3** | **Tap** | Clic milieu : envoie \`auxclick\` button 1 sur la cible ; si cible dans \`<a href>\`, ouvre lien dans nouvel onglet \`window.open(href, '_blank', 'noopener')\` |
| **3** | **Swipe gauche/droite** | \`history.back()\` / \`history.forward()\` (existant, déclenché une fois par geste) |
| **3** | **Swipe haut** | Défile le conteneur scrollable sous le curseur vers le haut (smooth) |
| **3** | **Swipe bas** | Défile vers le bas (smooth) |
| **3** | **Glisser après court maintien (≥250ms immobile)** | "Three-finger drag" (accessibilité macOS) : même que mode glisser, finit au relâchement |
| **4** | **Tap** | Bascule clavier à l'écran : si élément éditable focusé, le blur, sinon appelle \`showKeyboard()\` |
| **4** | **Swipe bas** | Masque le panneau (\`disable\`) |
| **4** | **Pinch vers l'intérieur** | Ne fait rien |

---

### Règles supplémentaires

- Toute séquence de clic utilise les helpers existants \`pointerdown/mousedown/(focus)/pointerup/mouseup/click\` ; double/triple tap les réutilisent avec \`detail 2/3\` et envoient \`dblclick\` après le 2e clic.
- Timing tap : comme le double tap doit être possible, le clic simple n'est **pas** différé (tire immédiatement comme une vraie souris ; le 2e tap ajoute juste \`detail=2\`).
- Affiche un label flottant dans le panneau (centre haut sous la barre, capsule verre, s'estompe après 700ms) nommant le geste reconnu en français : "Clic", "Double-clic", "Triple-clic", "Clic droit", "Clic milieu", "Glisser", "Défilement", "Zoom 1.6×", "Rotation 20°", "Précédent", "Suivant", "Haut de page", "Bas de page", "Clavier". Désactivable via \`localStorage['foldpad:hints']='0'\`.
- Feedback visuel sur le canvas : ripple à chaque doigt sur tap ; pour pinch, deux points lumineux suivant les deux doigts (déjà via touches actives).
- Jamais laisser le navigateur gérer les touches du trackpad lui-même (\`touch-action:none\` + \`preventDefault\` sur \`touchstart/touchmove/touchend/gesturestart/gesturechange/gestureend\` (Safari) sur le panneau).
- Expose \`window.__foldpad.gestures\` = l'objet config \`GESTURES\` pour que les utilisateurs puissent ajuster les seuils.

---

## 📦 Installation

### 🔗 Bookmarklet (universel — iOS Safari, Chrome, Firefox, Edge, Brave, desktop)
1. Ouvrez **install.html** (dans \`dist/\`) ou la page GitHub Pages du projet.
2. **Glissez** le lien **📱 Foldpad** vers votre barre de favoris.
   - *iOS Safari* : ajoutez un favori n'importe où → modifiez-le → collez le code copié dans l'URL.
3. Sur n'importe quelle page, ouvrez le favori → Foldpad s'injecte (toggle on/off).

### 🧩 Extension Safari / Chrome / Edge / Brave (Manifest V3)
1. Récupérez le dossier \`dist/safari-extension/\`.
2. **Safari (macOS)** : Réglages → Safari → Extensions → "Développer" → Charger l'extension non empaquetée.
3. **Chrome/Edge/Brave** : \`chrome://extensions\` → Mode développeur → "Charger l'extension non empaquetée" → sélectionnez le dossier.
4. L'icône dans la barre d'outils ouvre un popup avec toggle + curseur de vitesse.

### 🐛 Userscript (Firefox, Safari via Userscripts, Tampermonkey, Violentmonkey)
1. Installez \`dist/foldpad.user.js\` via votre gestionnaire de userscripts.
2. S'exécute automatiquement sur \`*://*/*\` au \`document-idle\`.

---

## ⚠️ Limitations connues

| Limitation | Détail | Contournement |
|------------|--------|---------------|
| **iOS Chrome / Firefox / Edge** | Utilisent WebKit, **pas d'extensions** | Bookmarklet uniquement |
| **Iframes cross-origin** | \`contentDocument\` inaccessible (SOP) | Le curseur s'arrête au cadre principal |
| **CSP strict** (\`script-src 'self'\`) | Bloque les bookmarklets inline | Utilisez l'extension (content_script) |
| **Détection de pli** | Nécessite Device Posture API ou Viewport Segments API (iOS 17+ sur hardware pliable) | Fallback 45% bas d'écran |
| **CSS \`:hover\`** | Impossible à forcer via événements synthétiques | Foldpad ajoute l'attribut \`data-foldpad-hover\` sur l'élément survolé et ses ancêtres — stylisez-le dans votre CSS :<br>\`[data-foldpad-hover] { /* vos styles hover */ }\` |
| **Pages avec \`pointer-events:none\` global** | Rare, mais casse le hit-test | N/A |

---

## 🛠 Développement

\`\`\`bash
# Vérifier la syntaxe
node --check src/foldpad.js
node --check dist/foldpad.user.js
node --check dist/safari-extension/foldpad.js

# Construire les artefacts
node build.mjs
\`\`\`

Structure générée :
\`\`\`
dist/
├── safari-extension/
│   ├── manifest.json
│   ├── foldpad.js
│   ├── popup.html
│   ├── popup.js
│   └── icons/ (optional, not included)
├── foldpad.user.js
├── bookmarklet.txt
├── install.html
demo/
└── index.html
\`\`\`

---

## 🛠 Construire l'app Safari

Sur un Mac avec Xcode, lancez :

\`\`\`bash
xcrun safari-web-extension-converter dist/safari-extension --app-name Foldpad --bundle-identifier com.example.foldpad --ios-only
\`\`\`

Puis :
1. Ouvrez le projet Xcode généré.
2. Sélectionnez votre iPhone comme cible de déploiement.
3. Lancez l'app (⌘R) — l'extension s'installe sur l'iPhone.
4. Sur l'iPhone : **Réglages > Safari > Extensions > Foldpad > Autoriser sur tous les sites**.

---

## 📄 Licence

MIT — voir [LICENSE](LICENSE).

---

*Foldpad n'est pas affilié à Apple. "iPhone Duo" est un nom de code hypothétique pour un iPhone pliable à charnière horizontale.*
`;
}

// Demo page content as a function to avoid template literal issues
function getDemoHtml() {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Foldpad Demo</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; font: 16px -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui; background: #f5f5f7; color: #1d1d1f; min-height: 100vh; }
    .container { max-width: 800px; margin: 0 auto; padding: 24px 16px 120px; }
    table { display: block; max-width: 100%; overflow-x: auto; }
    h1 { font-size: 28px; font-weight: 700; margin-bottom: 8px; }
    .subtitle { color: #6e6e73; margin-bottom: 24px; }
    .card { background: #fff; border-radius: 16px; padding: 20px; margin-bottom: 16px; box-shadow: 0 2px 12px rgba(0,0,0,0.05); }
    .card h3 { margin: 0 0 12px; font-size: 16px; font-weight: 600; }
    button, a.btn { display: inline-block; padding: 10px 18px; border: none; border-radius: 10px; background: #0071e3; color: #fff; font-weight: 600; cursor: pointer; text-decoration: none; margin: 4px; }
    button:active, a.btn:active { transform: scale(0.98); }
    button.secondary { background: #e8e8ed; color: #1d1d1f; }
    input, select, textarea { width: 100%; padding: 12px; border: 1px solid #d2d2d7; border-radius: 10px; font: inherit; margin: 8px 0; }
    input:focus, select:focus, textarea:focus { outline: none; border-color: #0071e3; box-shadow: 0 0 0 3px rgba(0,113,227,0.2); }
    label { font-size: 14px; color: #6e6e73; margin-bottom: 4px; display: block; }
    .hover-menu { position: relative; display: inline-block; }
    .hover-menu .menu { display: none; position: absolute; top: 100%; left: 0; background: #fff; border: 1px solid #d2d2d7; border-radius: 10px; box-shadow: 0 8px 24px rgba(0,0,0,0.12); min-width: 180px; z-index: 100; }
    .hover-menu:hover .menu, .hover-menu[data-foldpad-hover] .menu { display: block; }
    .hover-menu .menu button { display: block; width: 100%; text-align: left; background: none; border: none; padding: 10px 14px; color: #1d1d1f; font: inherit; cursor: pointer; }
    .hover-menu .menu button:hover { background: #f0f0f5; }
    .scroll-box { max-height: 200px; overflow-y: auto; border: 1px solid #d2d2d7; border-radius: 10px; padding: 12px; background: #fafafa; }
    .scroll-item { padding: 8px 0; border-bottom: 1px solid #e8e8ed; cursor: pointer; }
    .scroll-item:last-child { border-bottom: none; }
    .nested-scroll { height: 150px; overflow: auto; border: 1px solid #d2d2d7; border-radius: 10px; padding: 12px; background: #fff; }
    .range-wrap { padding: 8px 0; }
    input[type=range] { accent-color: #0071e3; }
    .right-click-target { padding: 20px; background: #fff8e8; border: 1px solid #ffe8b0; border-radius: 10px; cursor: context-menu; }
    .log { font-family: SF Mono, monospace; font-size: 12px; background: #1d1d1f; color: #34c759; padding: 12px; border-radius: 8px; max-height: 150px; overflow: auto; white-space: pre-wrap; }
    .status-badge { display: inline-block; padding: 4px 10px; border-radius: 999px; font-size: 12px; font-weight: 600; margin-left: 8px; }
    .status-ok { background: #e8f5e9; color: #2e7d32; }
    .status-wait { background: #fff3e0; color: #e65100; }
    @media (prefers-color-scheme: dark) {
      body { background: #000; color: #f5f5f7; }
      .card { background: #1d1d1f; box-shadow: 0 2px 12px rgba(0,0,0,0.3); }
      input, select, textarea { background: #2c2c2e; border-color: #3a3a3c; color: #f5f5f7; }
      .scroll-box { background: #2c2c2e; border-color: #3a3a3c; }
      .nested-scroll { background: #1d1d1f; border-color: #3a3a3c; }
      .right-click-target { background: #2a2000; border-color: #5a4000; }
      .hover-menu .menu { background: #1d1d1f; border-color: #3a3a3c; }
      .hover-menu .menu button:hover { background: #2c2c2e; }
      .status-ok { background: #1b5e20; color: #a5d6a7; }
      .status-wait { background: #e65100; color: #ffb74d; }
    }
  </style>
</head>
<body>
  <div class="container">
    <h1>Foldpad Demo</h1>
    <p class="subtitle">Fold your iPhone Duo (or click "Simulate fold") to test the virtual trackpad.</p>

    <div class="card">
      <h3>Controls</h3>
      <button id="simulateFold" onclick="simulateFold()">Simulate fold (enable Foldpad)</button>
      <button class="secondary" onclick="simulateUnfold()">Simulate unfold (disable)</button>
      <button class="secondary" onclick="toggleFoldpad()">Toggle</button>
      <p style="margin-top:12px; font-size:14px; color:#6e6e73;">Foldpad status: <span id="status" style="font-weight:600;">disabled</span></p>
    </div>

    <div class="card">
      <h3>Links &amp; Buttons</h3>
      <a href="#target" class="btn" id="lnk">Anchor link (scrolls to target)</a>
      <a href="https://example.com" target="_blank" class="btn">External link (new tab)</a>
      <button id="btn" onclick="handleBtnClick()">Regular button (count: <span id="btn-count">0</span>)</button>
      <button class="secondary" onclick="console.log('Secondary button')">Secondary button</button>
    </div>

    <div class="card">
      <h3>Hover Menu (CSS :hover + JS mouseenter)</h3>
      <div class="hover-menu" id="hoverbox">
        <button>Hover me ▼</button>
        <div class="menu">
          <button>Menu item 1</button>
          <button>Menu item 2</button>
          <button>Menu item 3</button>
        </div>
        <span id="hover-status" style="margin-left:12px; font-weight:600; color:#34c759; display:none;">hover OK</span>
      </div>
      <p style="margin-top:8px; font-size:14px; color:#6e6e73;">The menu appears on CSS <code>:hover</code> and JS <code>mouseenter</code>. Foldpad adds <code>data-foldpad-hover</code> to trigger it.</p>
    </div>

    <div class="card">
      <h3>Text Input</h3>
      <label for="txt">Simple input (id="txt")</label>
      <input type="text" id="txt" placeholder="Simple text input">
      <label for="textInput">Single line</label>
      <input type="text" id="textInput" placeholder="Tap trackpad → click here → type...">
      <label for="textarea">Multi-line</label>
      <textarea id="textarea" rows="3" placeholder="Longer text..."></textarea>
      <label for="selectInput">Select</label>
      <select id="selectInput">
        <option>Option 1</option>
        <option>Option 2</option>
        <option>Option 3</option>
      </select>
    </div>

    <div class="card">
      <h3>Long Scrollable List</h3>
      <div class="scroll-box" id="longList">
        <script>
          for (let i = 1; i <= 100; i++) {
            document.write('<div class="scroll-item">List item ' + i + '</div>');
          }
        </script>
      </div>
    </div>

    <div class="card">
      <h3>Nested Scrollable Div (id="inner")</h3>
      <div class="nested-scroll" id="inner">
        <script>
          for (let i = 1; i <= 50; i++) {
            document.write('<div class="scroll-item">Nested item ' + i + ' — swipe with two fingers to scroll</div>');
          }
        </script>
      </div>
    </div>

    <div class="card">
      <h3>Draggable Range Slider</h3>
      <div class="range-wrap">
        <label for="rangeInput">Volume: <span id="rng-val">10</span></label>
        <input type="range" id="rng" min="0" max="100" value="10">
      </div>
      <p style="font-size:14px; color:#6e6e73;">Double-tap and hold on trackpad, then drag to move slider. Foldpad also updates value on click.</p>
    </div>

    <div class="card">
      <h3>Right-Click Test (2-finger tap)</h3>
      <div class="right-click-target" id="ctx" oncontextmenu="handleRightClick(event)">Two-finger tap here → should show "Right-click OK"</div>
      <div class="log" id="rightClickLog">Right-click log...</div>
    </div>

    <!-- NEW DEMO ELEMENTS FOR EXTENDED GESTURES -->

    <div class="card">
      <h3>Double-Click Test (1-finger double tap)</h3>
      <p id="dbl" style="padding: 16px; background: #f0f4ff; border: 1px solid #d0d8ff; border-radius: 10px; cursor: pointer;">Double-tap on trackpad over this paragraph → should show "dblclick OK" below. Triple-tap to select whole paragraph.</p>
      <div class="log" id="dbl-status">Waiting for dblclick...</div>
    </div>

    <div class="card">
      <h3>Middle-Click Test (3-finger tap)</h3>
      <a href="#mid-target" id="mid" onclick="event.preventDefault()">Middle-click this link (3-finger tap) → should show "middle OK" below</a>
      <div class="log" id="mid-status">Waiting for auxclick...</div>
    </div>

    <div class="card">
      <h3>Wheel Event Test (2-finger scroll + pinch zoom)</h3>
      <div id="wheelbox" style="height: 200px; overflow: hidden; border: 1px solid #d2d2d7; border-radius: 10px; background: #fafafa; position: relative;">
        <div id="wheel-inner" style="height: 100%; display: flex; align-items: center; justify-content: center; transition: transform 0.1s; font-family: monospace; font-size: 14px; color: #666;">
          Scroll with 2 fingers → deltaY accumulates below
        </div>
      </div>
      <div class="log" id="wheel-status">wheel deltaY: 0</div>
    </div>

    <div class="card">
      <h3>HTML5 Drag &amp; Drop Test</h3>
      <div style="display: flex; gap: 16px; align-items: flex-start; flex-wrap: wrap;">
        <div id="dragsrc" draggable="true" style="padding: 16px; background: #e8f5e9; border: 2px dashed #4caf50; border-radius: 10px; cursor: grab; min-width: 120px; text-align: center;">
          <strong>Drag Source</strong><br><small>draggable="true"</small>
        </div>
        <div id="dropzone" style="flex: 1; min-width: 200px; min-height: 100px; padding: 16px; background: #e3f2fd; border: 2px dashed #2196f3; border-radius: 10px; text-align: center;">
          <strong>Drop Zone</strong><br><small>Drop here → "drop OK"</small>
        </div>
      </div>
      <div class="log" id="drop-status">Drag events log...</div>
    </div>

    <div class="card">
      <h3>Rotation Test (2-finger rotate)</h3>
      <div id="rot" style="padding: 40px; background: #f3e5f5; border: 1px solid #ce93d8; border-radius: 10px; text-align: center; font-family: monospace;">
        Rotate with 2 fingers → angle shows below
      </div>
      <div class="log" id="rot-status">Rotation: 0°</div>
    </div>

    <div class="card">
      <h3>Edge Swipe Test (2-finger swipe from left/right edge)</h3>
      <p style="font-size: 14px; color: #666;">Start 2-finger swipe within 24px of left/right trackpad edge, drag > 80px, release → should navigate back/forward with arrow indicator.</p>
      <div class="log" id="edge-status">Edge swipe status...</div>
    </div>

    <div class="card">
      <h3>Three-Finger Gestures</h3>
      <p style="font-size: 14px; color: #666;">3-finger tap = middle click (see above). Swipe left/right = history. Swipe up/down = scroll to top/bottom. Hold 250ms + drag = three-finger drag.</p>
      <div class="log" id="three-status">3-finger status...</div>
    </div>

    <div class="card">
      <h3>Four-Finger Gestures</h3>
      <p style="font-size: 14px; color: #666;">4-finger tap = toggle keyboard. 4-finger swipe down = hide panel.</p>
      <div class="log" id="four-status">4-finger status...</div>
    </div>

    <div class="card">
      <h3>Text Selection Drag Test</h3>
      <p id="text-select" style="padding: 16px; line-height: 1.8;">This is a paragraph of text that you can select by starting a drag (double-tap+hold or long-press+drag) on this text. The selection should follow your cursor.</p>
      <div class="log" id="textsel-status">Text selection status...</div>
    </div>

    <div class="card">
      <h3>Zoom Test (2-finger pinch / double-tap)</h3>
      <p style="font-size: 14px; color: #666;">Pinch with 2 fingers to zoom page (0.5×–3×). Double-tap with 2 fingers for smart zoom (1× ↔ 1.6×). Current zoom: <span id="zoom-display" style="font-weight: bold;">1×</span></p>
      <button class="secondary" onclick="resetZoomDemo()">Reset Zoom (1×)</button>
    </div>

    <div class="card">
      <h3>Gestures Cheatsheet</h3>
      <table style="width:100%; font-size:14px;">
        <tr><th style="text-align:left;">Doigts</th><th style="text-align:left;">Geste</th><th style="text-align:left;">Action</th></tr>
        <tr><td>1</td><td>Déplacer</td><td>Curseur (accélération)</td></tr>
        <tr><td>1</td><td>Tap</td><td>Clic gauche</td></tr>
        <tr><td>1</td><td>Double tap</td><td>Clic detail=2 + dblclick, sélection mot si texte</td></tr>
        <tr><td>1</td><td>Triple tap</td><td>Clic detail=3 + sélection paragraphe</td></tr>
        <tr><td>1</td><td>Tap+hold+drag</td><td>Glisser (mousedown→move→mouseup+click)</td></tr>
        <tr><td>1</td><td>Appui long→drag</td><td>Glisser "click and hold" + pulse</td></tr>
        <tr><td>1</td><td>Appui long→lift</td><td>Clic droit (contextmenu)</td></tr>
        <tr><td>2</td><td>Tap</td><td>Clic droit</td></tr>
        <tr><td>2</td><td>Double tap</td><td>Zoom intelligent 1×↔1.6×</td></tr>
        <tr><td>2</td><td>Glisser</td><td>Défilement + wheel events + inertie + verrou axe</td></tr>
        <tr><td>2</td><td>Pinch</td><td>Zoom page (wheel ctrlKey + CSS zoom)</td></tr>
        <tr><td>2</td><td>Rotation</td><td>CustomEvent foldpad:rotate</td></tr>
        <tr><td>2</td><td>Swipe bord</td><td>Précédent/Suivant + indicateur</td></tr>
        <tr><td>3</td><td>Tap</td><td>Clic milieu (auxclick) + ouvre lien nouvel onglet</td></tr>
        <tr><td>3</td><td>Swipe L/R</td><td>History back/forward</td></tr>
        <tr><td>3</td><td>Swipe U/D</td><td>Scroll top/bottom (smooth)</td></tr>
        <tr><td>3</td><td>Hold+drag</td><td>Three-finger drag</td></tr>
        <tr><td>4</td><td>Tap</td><td>Toggle clavier</td></tr>
        <tr><td>4</td><td>Swipe down</td><td>Masquer panneau</td></tr>
        <tr><td>n'importe</td><td>Drag sélection</td><td>Sélection texte via caretRangeFromPoint</td></tr>
        <tr><td>n'importe</td><td>Drag bords</td><td>Auto-scroll 30px zone</td></tr>
        <tr><td>n'importe</td><td>HTML5 DnD</td><td>DragEvent sequence si draggable</td></tr>
      </table>
    </div>
  </div>

  <script src="../src/foldpad.js"></script>
  <script>
    const statusEl = document.getElementById('status');
    const rangeInput = document.getElementById('rng');
    const rangeVal = document.getElementById('rng-val');
    const rightClickLog = document.getElementById('rightClickLog');
    const hoverBox = document.getElementById('hoverbox');
    const hoverStatus = document.getElementById('hover-status');
    const btn = document.getElementById('btn');
    const btnCount = document.getElementById('btn-count');

    // New demo elements
    const dblStatus = document.getElementById('dbl-status');
    const midStatus = document.getElementById('mid-status');
    const wheelStatus = document.getElementById('wheel-status');
    const dropStatus = document.getElementById('drop-status');
    const rotStatus = document.getElementById('rot-status');
    const edgeStatus = document.getElementById('edge-status');
    const threeStatus = document.getElementById('three-status');
    const fourStatus = document.getElementById('four-status');
    const textselStatus = document.getElementById('textsel-status');
    const zoomDisplay = document.getElementById('zoom-display');
    const wheelInner = document.getElementById('wheel-inner');
    const wheelbox = document.getElementById('wheelbox');

    let btnClicks = 0;
    let wheelDeltaY = 0;

    function updateStatus() {
      statusEl.textContent = window.__foldpad?.isEnabled() ? 'enabled' : 'disabled';
      statusEl.style.color = window.__foldpad?.isEnabled() ? '#34c759' : '#ff3b30';
    }

    function simulateFold() {
      window.__foldpad?.enable();
      updateStatus();
    }
    function simulateUnfold() {
      window.__foldpad?.disable();
      updateStatus();
    }
    function toggleFoldpad() {
      window.__foldpad?.toggle();
      updateStatus();
    }

    rangeInput.addEventListener('input', () => {
      rangeVal.textContent = rangeInput.value;
    });

    function handleRightClick(e) {
      e.preventDefault();
      const time = new Date().toLocaleTimeString();
      rightClickLog.textContent = '[' + time + '] Right-click OK\\n' + rightClickLog.textContent;
    }

    function handleBtnClick() {
      btnClicks++;
      btnCount.textContent = btnClicks;
    }

    // Track hover state for verification - show "hover OK" text
    hoverBox.addEventListener('mouseenter', () => {
      hoverBox.setAttribute('data-hover-ok', 'true');
      hoverStatus.style.display = 'inline';
    });
    hoverBox.addEventListener('mouseleave', () => {
      hoverBox.removeAttribute('data-hover-ok');
      hoverStatus.style.display = 'none';
    });

    // Double-click test
    const dblPara = document.getElementById('dbl');
    dblPara.addEventListener('dblclick', (e) => {
      const time = new Date().toLocaleTimeString();
      dblStatus.textContent = '[' + time + '] dblclick OK\\n' + dblStatus.textContent;
    });

    // Middle-click test
    const midLink = document.getElementById('mid');
    midLink.addEventListener('auxclick', (e) => {
      if (e.button === 1) {
        e.preventDefault();
        const time = new Date().toLocaleTimeString();
        midStatus.textContent = '[' + time + '] middle OK\\n' + midStatus.textContent;
      }
    });

    // Wheel test
    wheelbox.addEventListener('wheel', (e) => {
      e.preventDefault();
      wheelDeltaY += e.deltaY;
      wheelInner.style.transform = 'translateY(' + Math.max(-300, Math.min(0, -wheelDeltaY * 0.1)) + 'px)';
      const time = new Date().toLocaleTimeString();
      let msg = '[' + time + '] wheel deltaY: ' + wheelDeltaY.toFixed(1);
      if (e.ctrlKey) msg += ' (pinch: ctrlKey=true)';
      wheelStatus.textContent = msg + '\\n' + wheelStatus.textContent;
    }, { passive: false });

    // Drag & drop test
    const dragSrc = document.getElementById('dragsrc');
    const dropZone = document.getElementById('dropzone');

    dragSrc.addEventListener('dragstart', (e) => {
      e.dataTransfer.setData('text/plain', 'Foldpad drag test');
      e.dataTransfer.effectAllowed = 'copy';
      const time = new Date().toLocaleTimeString();
      dropStatus.textContent = '[' + time + '] dragstart\\n' + dropStatus.textContent;
    });

    dropZone.addEventListener('dragover', (e) => {
      e.preventDefault();
      e.dataTransfer.dropEffect = 'copy';
      dropZone.style.background = '#bbdefb';
    });

    dropZone.addEventListener('dragleave', () => {
      dropZone.style.background = '#e3f2fd';
    });

    dropZone.addEventListener('drop', (e) => {
      e.preventDefault();
      dropZone.style.background = '#e3f2fd';
      const time = new Date().toLocaleTimeString();
      dropStatus.textContent = '[' + time + '] drop OK\\n' + dropStatus.textContent;
    });

    dragSrc.addEventListener('dragend', (e) => {
      dropZone.style.background = '#e3f2fd';
      const time = new Date().toLocaleTimeString();
      dropStatus.textContent = '[' + time + '] dragend\\n' + dropStatus.textContent;
    });

    // Rotation test
    document.getElementById('rot').addEventListener('foldpad:rotate', (e) => {
      const time = new Date().toLocaleTimeString();
      rotStatus.textContent = '[' + time + '] Rotation: ' + e.detail.rotation.toFixed(1) + '°\\n' + rotStatus.textContent;
    });

    // Zoom display update
    function updateZoomDisplay() {
      if (zoomDisplay && window.__foldpad) {
        // Access internal zoom state via a hack - we'll use a global for demo
        zoomDisplay.textContent = (window.__foldpad_zoom || 1).toFixed(1) + '×';
      }
    }

    // Expose zoom for demo
    const originalApplyZoom = window.applyZoom;
    window.__foldpad_zoom = 1;
    setInterval(updateZoomDisplay, 100);

    function resetZoomDemo() {
      if (window.__foldpad && window.__foldpad.disable) {
        // Can't easily reset zoom from outside, but we can toggle
        window.__foldpad_zoom = 1;
        updateZoomDisplay();
      }
    }

    // Text selection drag test
    const textSelectPara = document.getElementById('text-select');
    textSelectPara.addEventListener('mousedown', () => {
      const time = new Date().toLocaleTimeString();
      textselStatus.textContent = '[' + time + '] mousedown on text (drag started)\\n' + textselStatus.textContent;
    });

    document.addEventListener('selectionchange', () => {
      const sel = window.getSelection();
      if (sel.rangeCount > 0 && sel.toString().length > 0) {
        const time = new Date().toLocaleTimeString();
        textselStatus.textContent = '[' + time + '] Selection: "' + sel.toString().substring(0, 30) + '"\\n' + textselStatus.textContent;
      }
    });

    window.simulateFold = simulateFold;
    window.simulateUnfold = simulateUnfold;
    window.toggleFoldpad = toggleFoldpad;
    window.resetZoomDemo = resetZoomDemo;

    updateStatus();
  </script>
</body>
></html>`;
}

// Main build
async function build() {
  console.log('\u{1F528} Building Foldpad...');

  removeDir(DIST);
  ensureDir(EXT_DIR);
  ensureDir(DEMO_DIR);

  const foldpadSource = read(join(SRC, 'foldpad.js'));

  // 1. Safari Extension (Manifest V3)
  console.log('  \u{1F4E6} Safari Extension...');
  write(join(EXT_DIR, 'manifest.json'), JSON.stringify({
    manifest_version: 3,
    name: 'Foldpad',
    version: '1.0.0',
    description: 'Turns the lower half of a half-folded phone into a trackpad with a cursor for any web page.',
    icons: { 48: 'images/icon-48.png', 96: 'images/icon-96.png', 128: 'images/icon-128.png', 256: 'images/icon-256.png', 512: 'images/icon-512.png' },
    permissions: ['activeTab', 'storage'],
    content_scripts: [{
      matches: ['<all_urls>'],
      js: ['foldpad.js'],
      run_at: 'document_idle',
      all_frames: false
    }, {
      // Full width on the front screen of iPhone Duo: the viewport must be set before the page is laid out.
      matches: ['<all_urls>'],
      js: ['wide.js'],
      run_at: 'document_start',
      all_frames: false
    }],
    action: {
      default_popup: 'popup.html',
      default_title: 'Foldpad',
      default_icon: { 16: 'images/toolbar-icon-16.png', 19: 'images/toolbar-icon-19.png', 32: 'images/toolbar-icon-32.png', 38: 'images/toolbar-icon-38.png', 48: 'images/toolbar-icon-48.png', 72: 'images/toolbar-icon-72.png' }
    },
    browser_specific_settings: {
      safari: {
        strict_min_version: '16.4'
      }
    }
  }, null, 2));

  write(join(EXT_DIR, 'foldpad.js'), foldpadSource);
  write(join(EXT_DIR, 'wide.js'), read(join(SRC, 'wide.js')));
  // Icons (rendered by appstore/tools/make-icons.cjs)
  if (existsSync(join(ROOT, 'extension-assets', 'images'))) {
    cpSync(join(ROOT, 'extension-assets', 'images'), join(EXT_DIR, 'images'), { recursive: true });
  }

  write(join(EXT_DIR, 'popup.html'), `<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Foldpad</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; padding: 16px; min-width: 260px; font: 14px -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif; background: #1c1c1f; color: #fff; }
    h3 { margin: 0 0 12px; font-size: 16px; font-weight: 600; }
    .row { display: flex; align-items: center; gap: 12px; margin-bottom: 12px; }
    label { flex: 1; font-size: 13px; color: rgba(255,255,255,0.7); }
    button#toggle { flex: 1; padding: 10px; border: none; border-radius: 10px; background: #0a84ff; color: #fff; font: inherit; font-weight: 600; }
    button#toggle.on { background: #3a3a3c; }
    input[type=range] { flex: 1; accent-color: #0a84ff; }
    .speed-label { width: 40px; text-align: right; font-variant-numeric: tabular-nums; }
    input[type=checkbox] { width: 20px; height: 20px; accent-color: #0a84ff; margin: 0; }
    .beta { font-size: 10px; letter-spacing: .04em; text-transform: uppercase; padding: 1px 5px; border-radius: 5px; background: rgba(255,255,255,.12); color: rgba(255,255,255,.7); }
    #wideSiteRow { display: none; }
    #note { font-size: 12px; color: rgba(255,255,255,.55); margin: 0; }
  </style>
</head>
<body>
  <h3>Foldpad</h3>
  <div class="row"><button id="toggle">Activer le pavé</button></div>
  <div class="row">
    <label for="speed">Vitesse</label>
    <input type="range" id="speed" min="1" max="3" step="0.5" value="1.5">
    <span class="speed-label" id="speedVal">1.5×</span>
  </div>
  <div class="row" id="hapticsRow">
    <label for="haptics">Retour haptique</label>
    <input type="checkbox" id="haptics" checked>
  </div>
  <div class="row" id="wideRow">
    <label for="wide">Pleine largeur · écran avant <span class="beta">bêta</span></label>
    <input type="checkbox" id="wide">
  </div>
  <div class="row" id="wideSiteRow">
    <label for="wideSite">… sur ce site</label>
    <input type="checkbox" id="wideSite" checked>
  </div>
  <p id="note"></p>
  <script src="popup.js"></script>
</body>
</html>`);

  write(join(EXT_DIR, 'popup.js'), `// Foldpad popup: talks to the content script of the active tab.
// One API only (Safari exposes both browser and chrome: using both would
// send every message twice).
const api = globalThis.browser ?? globalThis.chrome;
const usesPromises = typeof globalThis.browser !== 'undefined';
const toggleBtn = document.getElementById('toggle');
const speedInput = document.getElementById('speed');
const speedVal = document.getElementById('speedVal');
const note = document.getElementById('note');
const hapticsInput = document.getElementById('haptics');
const hapticsRow = document.getElementById('hapticsRow');

function call(fn, ...args) {
  if (usesPromises) return fn(...args);
  return new Promise((resolve, reject) => fn(...args, r => {
    const err = api.runtime.lastError;
    err ? reject(err) : resolve(r);
  }));
}

async function activeTab() {
  const tabs = await call(api.tabs.query.bind(api.tabs), { active: true, currentWindow: true });
  return tabs && tabs[0];
}

async function send(msg) {
  const tab = await activeTab();
  if (!tab) return null;
  return call(api.tabs.sendMessage.bind(api.tabs), tab.id, msg);
}

function render(state) {
  const on = !!(state && state.enabled);
  toggleBtn.classList.toggle('on', on);
  toggleBtn.textContent = on ? 'Masquer le pavé' : 'Activer le pavé';
  if (state && state.speed) {
    speedInput.value = state.speed;
    speedVal.textContent = state.speed + '×';
  }
  if (state && typeof state.haptics === 'boolean') {
    hapticsInput.checked = state.haptics;
    hapticsRow.style.display = state.hapticsAvailable === false ? 'none' : '';
  }
}

hapticsInput.onchange = async () => {
  try { render(await send({ type: 'haptics', value: hapticsInput.checked })); } catch {}
};

// Full width on the front screen of iPhone Duo. The setting lives in the extension's storage: one switch for every
// site, and an exception per site.
const wideInput = document.getElementById('wide');
const wideSiteInput = document.getElementById('wideSite');
const wideSiteRow = document.getElementById('wideSiteRow');
let wideSite = '';

function renderWide(state) {
  if (!state) return;
  wideSite = state.site || '';
  wideInput.checked = !!state.on;
  wideSiteInput.checked = !state.siteOff;
  wideSiteRow.style.display = state.on && wideSite ? 'flex' : 'none';
}

async function saveWide() {
  const store = api.storage.local, key = 'wide:off:' + wideSite;
  await call(store.set.bind(store), { wide: wideInput.checked });
  if (wideSite) {
    if (wideSiteInput.checked) await call(store.remove.bind(store), key);
    else await call(store.set.bind(store), { [key]: true });
  }
  try { renderWide(await send({ type: 'wide-settings' })); } catch { wideSiteRow.style.display = wideInput.checked && wideSite ? 'flex' : 'none'; }
}
wideInput.onchange = saveWide;
wideSiteInput.onchange = saveWide;
(async () => {
  try { renderWide(await send({ type: 'wide-state' })); }
  catch { try { const v = await call(api.storage.local.get.bind(api.storage.local), 'wide'); wideInput.checked = !!(v && v.wide); } catch {} }
})();

async function refresh() {
  try {
    render(await send({ type: 'status' }));
    note.textContent = '';
  } catch {
    toggleBtn.disabled = true;
    note.textContent = 'Foldpad ne peut pas s’exécuter sur cette page.';
  }
}

toggleBtn.onclick = async () => {
  try { render(await send({ type: 'toggle' })); } catch {}
  window.close();
};

speedInput.oninput = () => {
  const v = parseFloat(speedInput.value);
  speedVal.textContent = v + '×';
  send({ type: 'speed', value: v }).catch(() => {});
};

refresh();
`);

  // 2. Userscript
  console.log('  \u{1F4DC} Userscript...');
  const userscriptHeader = `// ==UserScript==
// @name         Foldpad
// @namespace    https://github.com/foldpad
// @version      1.0.0
// @description  Virtual touchpad for foldable iPhone (iPhone Duo)
// @author       Foldpad
// @match        *://*/*
// @run-at       document-idle
// @grant        none
// ==/UserScript==
`;
  write(join(DIST, 'foldpad.user.js'), userscriptHeader + foldpadSource);

  // 3. Bookmarklet
  console.log('  \u{1F516} Bookmarklet...');
  const bookmarklet = minifyForBookmarklet(foldpadSource);
  write(join(DIST, 'bookmarklet.txt'), bookmarklet);

  // 4. Install page
  console.log('  \u{1F4C4} Install page...');
  const bookmarkletJs = JSON.stringify(bookmarklet);
  write(join(DIST, 'install.html'), `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Install Foldpad</title>
  <style>
    * { box-sizing: border-box; }
    body { margin: 0; min-height: 100vh; font: 16px -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui; background: #f5f5f7; color: #1d1d1f; line-height: 1.6; }
    .container { max-width: 720px; margin: 0 auto; padding: 40px 20px; }
    h1 { font-size: 32px; font-weight: 700; margin-bottom: 8px; }
    .subtitle { color: #6e6e73; font-size: 18px; margin-bottom: 32px; }
    .section { background: #fff; border-radius: 16px; padding: 24px; margin-bottom: 24px; box-shadow: 0 4px 24px rgba(0,0,0,0.06); }
    .section h2 { font-size: 20px; font-weight: 600; margin: 0 0 16px; display: flex; align-items: center; gap: 8px; }
    .badge { font-size: 11px; padding: 2px 8px; border-radius: 100px; background: #e8f2ff; color: #0066cc; font-weight: 600; }
    .badge.ios { background: #fff0e8; color: #cc6600; }
    .badge.warn { background: #ffe8e8; color: #cc0000; }
    pre { background: #1d1d1f; color: #f5f5f7; padding: 16px; border-radius: 10px; overflow: auto; font-size: 13px; line-height: 1.5; }
    code { font-family: SF Mono, Monaco, Menlo, monospace; }
    .bookmarklet-box { position: relative; }
    .bookmarklet-link { display: block; width: 100%; padding: 16px; background: #f0f0f5; border: 2px dashed #d2d2d7; border-radius: 10px; text-align: center; text-decoration: none; color: #1d1d1f; font-weight: 600; font-size: 14px; cursor: grab; user-select: none; -webkit-user-select: none; }
    .bookmarklet-link:active { cursor: grabbing; background: #e8e8ed; }
    .copy-btn { margin-top: 12px; padding: 10px 20px; border: none; border-radius: 8px; background: #0071e3; color: #fff; font-weight: 600; cursor: pointer; }
    .copy-btn.copied { background: #34c759; }
    .steps { margin: 0; padding-left: 20px; }
    .steps li { margin-bottom: 8px; }
    .kbd { font-family: SF Mono, monospace; font-size: 12px; background: #e8e8ed; padding: 1px 6px; border-radius: 4px; }
    table { width: 100%; border-collapse: collapse; margin-top: 12px; }
    th, td { padding: 10px 12px; text-align: left; border-bottom: 1px solid #e8e8ed; font-size: 14px; }
    th { font-weight: 600; color: #6e6e73; }
    .check { color: #34c759; }
    .cross { color: #ff3b30; }
    footer { text-align: center; color: #6e6e73; font-size: 13px; margin-top: 40px; }
    a { color: #0071e3; text-decoration: none; }
    a:hover { text-decoration: underline; }
    @media (prefers-color-scheme: dark) {
      body { background: #000; color: #f5f5f7; }
      .section { background: #1d1d1f; box-shadow: 0 4px 24px rgba(0,0,0,0.3); }
      .bookmarklet-link { background: #2c2c2e; border-color: #3a3a3c; color: #f5f5f7; }
      .bookmarklet-link:active { background: #3a3a3c; }
      th { color: #8e8e93; }
      pre { background: #000; }
    }
  </style>
</head>
<body>
  <div class="container">
    <h1>Foldpad</h1>
    <p class="subtitle">Virtual touchpad for foldable iPhone (iPhone Duo, clamshell)</p>

    <section class="section">
      <h2><span class="badge">Quick Start</span> Bookmarklet (works everywhere)</h2>
      <p>Drag this link to your bookmarks bar, or tap <b>Copy</b> and create a bookmark manually:</p>
      <div class="bookmarklet-box">
        <a id="bookmarkletLink" class="bookmarklet-link" href="" draggable="true">\u{1F4F1} Foldpad</a>
        <button id="copyBtn" class="copy-btn">Copy bookmarklet code</button>
      </div>
      <p style="margin-top:12px; font-size:14px; color:#6e6e73;">On iOS Safari: bookmark any page → edit bookmark → paste the copied code as the URL.</p>
    </section>

    <section class="section">
      <h2><span class="badge ios">iOS</span> Safari Web Extension</h2>
      <ol class="steps">
        <li>Download the <code>dist/safari-extension/</code> folder from the release.</li>
        <li>Open <b>Settings → Safari → Extensions → Add Extension</b> (or use Xcode to side-load the unpacked extension).</li>
        <li>Enable "Foldpad" and allow it on all websites.</li>
        <li>Tap the extension icon in Safari's toolbar to toggle/speed.</li>
      </ol>
      <p><b>Note:</b> On iOS, only Safari and Orion support web extensions. Chrome/Firefox/Edge on iOS use WebKit and cannot load extensions — use the bookmarklet instead.</p>
    </section>

    <section class="section">
      <h2><span class="badge">Desktop</span> Browser Extensions</h2>
      <table>
        <tr><th>Browser</th><th>Method</th><th>Status</th></tr>
        <tr><td>Safari (macOS)</td><td>Install <code>safari-extension/</code> as unpacked extension</td><td><span class="check">✓ Works</span></td></tr>
        <tr><td>Chrome / Edge / Brave / Vivaldi</td><td>Load <code>safari-extension/</code> as unpacked (Manifest V3)</td><td><span class="check">✓ Works</span></td></tr>
        <tr><td>Firefox</td><td>Install <code>foldpad.user.js</code> via Tampermonkey / Violentmonkey</td><td><span class="check">✓ Works</span></td></tr>
        <tr><td>Any (bookmarklet)</td><td>Drag bookmarklet link above to bookmarks bar</td><td><span class="check">✓ Works</span></td></tr>
      </table>
    </section>

    <section class="section">
      <h2><span class="badge warn">Limitations</span></h2>
      <ul>
        <li><b>Cross-origin iframes</b> cannot be reached (browser security). The cursor stops at the page's top frame.</li>
        <li><b>Strict CSP</b> (Content-Security-Policy: script-src 'self') blocks bookmarklets. Use the Safari/Chrome extension instead.</li>
        <li><b>iOS Chrome/Firefox/Edge</b> are WebKit-based and don't support extensions — bookmarklet only.</li>
        <li><b>Fold detection</b> requires Device Posture API or Viewport Segments API (iOS 17+ on foldable hardware). Without them, Foldpad uses a 45% bottom panel fallback.</li>
        <li>CSS <code>:hover</code> cannot be forced by synthetic events; Foldpad adds <code>data-foldpad-hover</code> attribute — style it in your page if needed.</li>
      </ul>
    </section>

    <section class="section">
      <h2><span class="badge">Gestures</span></h2>
      <table>
        <tr><th>Gesture</th><th>Action</th></tr>
        <tr><td>1 finger move</td><td>Move cursor (with acceleration)</td></tr>
        <tr><td>1 finger tap</td><td>Left click at cursor</td></tr>
        <tr><td>2 finger tap</td><td>Right click (contextmenu)</td></tr>
        <tr><td>2 finger drag</td><td>Scroll (natural, with momentum)</td></tr>
        <tr><td>Double tap + hold + drag</td><td>Drag mode (mousedown → move → mouseup+click)</td></tr>
        <tr><td>3 finger swipe left/right</td><td>History back/forward</td></tr>
        <tr><td>Keyboard button (⌨)</td><td>Focus nearest input</td></tr>
      </table>
    </section>

    <footer>
      Foldpad — Virtual touchpad for iPhone Duo &nbsp;|&nbsp;
      <a href="https://github.com/foldpad">GitHub</a> &nbsp;|&nbsp;
      <a href="https://github.com/foldpad/blob/main/LICENSE">MIT License</a>
    </footer>
  </div>

  <script>
    const bookmarkletCode = ` + bookmarkletJs + `;
    const link = document.getElementById('bookmarkletLink');
    const copyBtn = document.getElementById('copyBtn');
    link.href = bookmarkletCode;

    link.addEventListener('dragstart', e => {
      e.dataTransfer.setData('text/uri-list', bookmarkletCode);
      e.dataTransfer.setData('text/plain', bookmarkletCode);
      e.dataTransfer.effectAllowed = 'copyLink';
    });

    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(bookmarkletCode);
        copyBtn.textContent = 'Copied!';
        copyBtn.classList.add('copied');
        setTimeout(() => {
          copyBtn.textContent = 'Copy bookmarklet code';
          copyBtn.classList.remove('copied');
        }, 2000);
      } catch {
        copyBtn.textContent = 'Failed — select and copy manually';
      }
    });
  </script>
</body>
></html>`);

  // 5. The other browsers. Same extension, same files: only the manifest differs.
  //    Chromium: Chrome, Edge, Brave, Opera, Vivaldi, Kiwi, Orion. Firefox: desktop and Android.
  console.log('  \u{1F310} Chromium and Firefox extensions...');
  const safariManifest = JSON.parse(read(join(EXT_DIR, 'manifest.json')));
  const others = {
    'chromium-extension': m => { delete m.browser_specific_settings; m.minimum_chrome_version = '111'; },
    'firefox-extension': m => {
      m.browser_specific_settings = {
        gecko: { id: 'foldpad@foldpad.netlify.app', strict_min_version: '121.0', data_collection_permissions: { required: ['none'] } },
        gecko_android: { strict_min_version: '121.0' },
      };
    },
  };
  for (const [folder, adapt] of Object.entries(others)) {
    const dir = join(DIST, folder);
    cpSync(EXT_DIR, dir, { recursive: true });
    const m = JSON.parse(JSON.stringify(safariManifest)); adapt(m);
    write(join(dir, 'manifest.json'), JSON.stringify(m, null, 2));
  }

  // 6. The packages: one archive per store (manifest at the root, as the stores ask), and one with everything.
  console.log('  \u{1F4E6} Packages...');
  writeZip(join(DIST, 'foldpad-chromium.zip'), zipOf(join(DIST, 'chromium-extension')));
  writeZip(join(DIST, 'foldpad-firefox.zip'), zipOf(join(DIST, 'firefox-extension')));
  const notice = `Foldpad ${safariManifest.version} — every browser in one package

safari/      Safari Web Extension (iPhone, iPad, Mac). Its files go into the Xcode project of the App Store app.
             Two tools in one extension: the trackpad (foldpad.js) and full width on the front screen of
             iPhone Duo (wide.js).
chromium/    Chrome, Edge, Brave, Opera, Vivaldi, Kiwi, Orion. To try it: chrome://extensions, developer mode,
             "Load unpacked". For the Chrome Web Store and Edge Add-ons, send foldpad-chromium.zip.
firefox/     Firefox on computers and on Android. To try it: about:debugging, "Load Temporary Add-on".
             For addons.mozilla.org, send foldpad-firefox.zip.
foldpad.user.js   the same pad as a userscript (Userscripts, Tampermonkey, Violentmonkey).
bookmarklet.txt   the same pad as a bookmark, for browsers without extensions.
install.html      installation page for the userscript and the bookmarklet.

On iPhone, Apple lets extensions run in Safari only (Orion accepts them in part): Chrome, Firefox and Edge for
iPhone cannot load any. The Chromium and Firefox builds are for Android foldables and for computers.
`;
  writeZip(join(DIST, 'foldpad-all-browsers.zip'), [
    { name: 'README.txt', data: Buffer.from(notice, 'utf8') },
    ...zipOf(EXT_DIR, 'safari/'), ...zipOf(join(DIST, 'chromium-extension'), 'chromium/'), ...zipOf(join(DIST, 'firefox-extension'), 'firefox/'),
    ...['foldpad.user.js', 'bookmarklet.txt', 'install.html'].map(name => ({ name, data: readFileSync(join(DIST, name)) })),
  ]);

  // 7. Demo page
  console.log('  \u{1F3AE} Demo page...');
  write(join(DEMO_DIR, 'index.html'), getDemoHtml());

  // 6. README.md (French)
  // README.md is hand-maintained; not generated.

  console.log('\n\u{2705} Build complete!');
  console.log(`   \u{1F4C1} ${DIST}/`);
  console.log(`   \u{1F4C1} ${DEMO_DIR}/`);
}

build().catch(err => {
  console.error('\u{274C} Build failed:', err);
  process.exit(1);
});
// Site de Foldpad : pages statiques (accueil et confidentialité, FR / EN), sur le modèle du site de Fold Holo.
// `node build.mjs` écrit public/index.html, public/<langue>/index.html et public/<langue>/privacy/index.html.
// Les fichiers de public/assets (caractères, three.js, demo.js, images) ne sont pas générés ici.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const SITE = (process.env.SITE || 'https://foldpad.netlify.app').replace(/\/$/, '');
const MAIL = 'hfreecsapple@gmail.com';
const NAME = 'Foldpad';

// ------------------------------------------------------------------ les textes
const T = {
  fr: {
    other: 'en', otherName: 'English', otherShort: 'EN',
    title: 'Foldpad — un pavé tactile et un curseur, pour l\'iPhone Duo',
    description: 'Foldpad transforme la moitié basse de l\'iPhone Duo plié en pavé tactile, avec un curseur sur les pages web de Safari : clic, défilement, sélection, zoom.',
    forDevice: 'Pour iPhone Duo', support: 'Assistance', privacy: 'Confidentialité',
    canvas: 'Démonstration : un iPhone Duo plié à angle droit. Une page web sur la moitié relevée, le pavé tactile de Foldpad sur la moitié à plat. Les flèches du clavier déplacent le curseur, Entrée clique.',
    stillAlt: 'Un iPhone Duo plié à angle droit : une page web et un curseur bleu sur la moitié relevée, un pavé tactile gris semé de points sur la moitié à plat.',
    figMouse: 'Fig. 1 — Passez la souris sur la moitié à plat : c\'est votre doigt',
    figTouch: 'Fig. 1 — Glissez un doigt sur la moitié à plat',
    figFlat: 'Fig. 1 — Foldpad sur un iPhone Duo',
    h1: 'Un pavé<br class="w"> <em>tactile</em>,<br class="w"> dans le pli<br class="w"> de votre écran.',
    indexLabel: 'Geste montré',
    index: [['click', 'Clic'], ['double', 'Double-clic'], ['right', 'Clic droit'], ['scroll', 'Défilement'], ['zoom', 'Zoom']],
    noteOn: 'Simulation. Sur l\'iPhone Duo, vous posez les doigts sur la moitié à plat ; ici, la souris fait le doigt. Sans vous, les gestes se jouent tout seuls.',
    noteFlat: 'Image de synthèse. La démonstration animée demande WebGL.',
    read: 'X %x · Y %y', speed: 'Vitesse du curseur :', decimal: ',',
    s1: '01 — Le geste',
    big1: 'Pliez l\'iPhone Duo à angle droit et posez-le comme un petit ordinateur. La moitié du bas devient un pavé tactile, et un <em>curseur</em> apparaît sur la page, en haut. Glissez un doigt : il suit.',
    soon: 'Bientôt sur l\'App Store', terms: 'Gratuit · Foldpad Pro 4,99 € · pour Safari, sur l\'iPhone Duo',
    plate: 'Pl. 1 — Foldpad sur un iPhone Duo. Image de synthèse.',
    notTitle: 'Ce que ce n\'est pas',
    not: ['Ce n\'est pas un navigateur. Foldpad est une extension pour Safari : elle s\'ajoute aux pages que vous y ouvrez. Elle ne fonctionne ni dans les autres navigateurs, ni dans les autres apps.',
      'Ce n\'est pas non plus la souris d\'un ordinateur. Foldpad envoie à la page les mêmes signaux qu\'une souris. Presque tout y répond ; quelques éléments dessinés par le système, comme certaines listes déroulantes, attendent encore votre doigt.'],
    s2: '02 — Le principe',
    diagram: 'Schéma de face : la page et son curseur sur la moitié relevée, le pavé et le doigt sur la moitié à plat. Le curseur suit le même chemin que le doigt, en plus long.',
    labels: { upper: 'Moitié relevée', page: 'Page web', fold: 'Pli · 90°', bar: 'Barre', lower: 'Moitié à plat', cursor: 'Curseur', finger: 'Doigt' },
    fig2: 'Fig. 2 — L\'écran, vu de face. En bas, le chemin du doigt sur le pavé. En lavande, celui du curseur sur la page : le même, une fois et demie plus long. Cette vitesse se règle, de 1× à 3×.',
    steps: ['Le téléphone est plié à angle droit : une moitié à plat, l\'autre debout.', 'La moitié à plat devient le pavé. Elle suit vos doigts, d\'un à quatre à la fois.', 'Sur la moitié debout, le curseur clique, fait défiler et sélectionne.'],
    s3: '03 — Les gestes',
    gesturesTitle: 'Dix-huit gestes, <em>d\'un à quatre doigts</em>.',
    see: 'Voir ↑', fingers: n => n === 1 ? '1 doigt' : n + ' doigts',
    gestures: [
      [1, 'Glisser', 'le curseur suit'], [1, 'Tap', 'clic', 'click'], [1, 'Double tap', 'double-clic ; sélectionne le mot', 'double'],
      [1, 'Triple tap', 'sélectionne le paragraphe'], [1, 'Tap, puis tap maintenu', 'glisser-déposer, sélection de texte <b class="pro">Pro</b>'], [1, 'Appui long', 'clic droit ; en glissant, glisser-déposer <b class="pro">Pro</b>'],
      [2, 'Tap', 'clic droit', 'right'], [2, 'Double tap', 'zoom rapide, de 1× à 1,6×'], [2, 'Glisser', 'défilement, avec élan', 'scroll'],
      [2, 'Pincer', 'zoom, de 0,5× à 3×', 'zoom'], [2, 'Tourner', 'rotation, pour les pages qui la prévoient'], [2, 'Balayer depuis un bord', 'page précédente ou suivante'],
      [3, 'Tap', 'clic milieu <b class="pro">Pro</b>'], [3, 'Balayer de côté', 'page précédente ou suivante'], [3, 'Balayer en hauteur', 'haut ou bas de la page'],
      [3, 'Maintenir, puis glisser', 'glisser à trois doigts <b class="pro">Pro</b>'], [4, 'Tap', 'affiche ou masque le clavier'], [4, 'Balayer vers le bas', 'masque le pavé'],
    ],
    s4: '04 — Le prix',
    priceBig: 'Le pavé est <em>gratuit</em>. Foldpad Pro : 4,99 €, <em>une seule fois</em>.',
    priceList: ['Gratuit : le pavé, le curseur, le clic droit, le défilement, le zoom', 'Foldpad Pro, d\'abord : la pleine largeur sur l\'écran avant, les pages jusqu\'au bord de la vitre, sous les boutons de Safari', 'Et aussi : les onglets et la recherche dans le pavé, le clavier pleine largeur, les réglages fins, la taille et la couleur du curseur, le glisser, le clic milieu', 'Un seul achat dans l\'app : pas d\'abonnement, pas de publicité, pas de compte', 'Prix des États-Unis ; il varie selon le pays'],
    s5: '05 — Vos pages',
    pagesTitle: 'Rien ne sort de <em>l\'appareil</em>.',
    pagesText: 'Foldpad travaille dans la page que vous regardez, sur votre appareil. Il n\'envoie rien, n\'enregistre pas vos gestes et ne collecte aucune donnée.',
    pagesLink: 'Lire la page de confidentialité',
    s6: '06 — Assistance',
    faq: [
      ['Sur quels appareils et dans quels navigateurs ?', 'Sur l\'iPhone Duo, dans Safari. Foldpad est une extension pour Safari : elle ne s\'installe pas dans Chrome, Firefox ou Edge. Sur un iPhone qui ne se plie pas, elle s\'installe aussi et s\'allume à la main, mais elle est pensée pour l\'écran plié.'],
      ['Comment activer l\'extension ?', 'Ouvrez Réglages › Apps › Safari › Extensions, allumez Foldpad et autorisez-le sur tous les sites web. Vous pouvez aussi passer par le bouton de page de Safari, près de l\'adresse, puis « Gérer les extensions ».'],
      ['Je plie le téléphone et le pavé n\'apparaît pas.', 'Dans Safari, touchez le bouton de page, puis Foldpad, puis « Activer le pavé ». Pour qu\'il apparaisse tout seul au pliage, Safari doit signaler le pli aux pages : dans Réglages › Apps › Safari › Avancé › Feature Flags, allumez « Device Posture API » et « Viewport Segments API ».'],
      ['Le curseur va trop vite, ou trop lentement.', 'Touchez le bouton « 1.5× » dans la barre du pavé : la vitesse passe à 2×, 3×, puis 1×.'],
      ['Comment écrire dans un champ ?', 'Amenez le curseur sur le champ et tapez une fois. Le bouton clavier de la barre, ou un tap à quatre doigts, affiche et masque le clavier. Avec Foldpad Pro, un clavier pleine largeur prend la place du pavé.'],
      ['Un bouton ou un menu ne réagit pas.', 'Foldpad envoie à la page les signaux d\'une souris. Quelques éléments dessinés par le système, comme certaines listes déroulantes ou les commandes d\'une vidéo, n\'y répondent pas. Touchez-les directement sur la moitié du haut : elle reste tactile.'],
      ['Comment savoir quel geste a été reconnu ?', 'Une étiquette s\'affiche en haut du pavé à chaque geste : « Clic », « Défilement », « Zoom 1.6× »… La liste des gestes est <a href="./#gestures">plus haut sur cette page</a>.'],
      ['Comment masquer le pavé ?', 'Touchez la croix de la barre, ou balayez vers le bas avec quatre doigts. Si le pavé s\'est allumé tout seul au pliage, il disparaît quand vous dépliez le téléphone.'],
      ['Comment retrouver mon achat ?', 'Foldpad est gratuit ; Foldpad Pro s\'achète une fois, dans l\'app. Sur un nouvel iPhone, ou après avoir réinstallé Foldpad, ouvrez l\'app et touchez « Restaurer mes achats », avec le même compte Apple.'],
    ],
    contact: 'Une question, un problème ? Écrivez-nous :',
    credits: ['Extension pour Safari', 'iPhone et Safari sont des marques d\'Apple Inc.'], fonts: 'Caractères : Instrument Serif, Instrument Sans, JetBrains Mono (OFL)', three: '3D : three.js (MIT)',
    demo: {
      hints: { click: 'Clic', doubleClick: 'Double-clic', rightClick: 'Clic droit', scroll: 'Défilement', zoom: 'Zoom' },
      page: {
        url: 'carnet.example', brand: 'Le Carnet', nav: ['Cartes', 'Récits', 'Archives'], kicker: 'Récit · 12 min',
        title: ['Traverser les Alpes', 'par les petits cols'],
        para: ['Entre', { link: 'p0', s: 'Briançon' }, 'et la vallée de la Clarée, la route quitte le fond de vallée et grimpe par des lacets que les cartes signalent à peine. On y croise plus de', { link: 'p1', s: 'marmottes' }, 'que de voitures.'],
        pick: 'lacets', save: 'Enregistrer l\'article', saved: 'Article enregistré', share: 'Partager', caption: 'La montée, côté sud',
        more: 'À lire aussi', rows: ['Le tour du Queyras en six jours', 'Dormir au refuge, mode d\'emploi', 'Quand la neige ferme les cols'],
        para2: ['Le col se passe à pied en juillet, quand les derniers névés ont fondu. Comptez une journée entière, et partez tôt : l\'orage arrive souvent avant le goûter.'],
        foot: 'Le Carnet · page d\'exemple',
      },
    },
    privacyTitle: 'Confidentialité', updated: 'Dernière mise à jour : 9 décembre 2026',
    privacyText: [
      ['En bref', 'Foldpad n\'a pas de compte et ne collecte aucune donnée. L\'app et son extension ne contiennent ni publicité ni outil de statistiques, et ne se connectent à aucun serveur, hormis l\'App Store d\'Apple pour l\'achat de Foldpad Pro.'],
      ['L\'accès aux pages web', 'Pour dessiner le curseur et le pavé, et pour transmettre vos gestes à la page, l\'extension doit pouvoir agir dans les pages que vous ouvrez dans Safari. C\'est pourquoi Safari vous demande de l\'autoriser sur les sites web. Foldpad ne regarde la page que pour savoir ce qui se trouve sous le curseur (un lien, un bouton, du texte), à l\'instant, sur votre appareil. Il n\'enregistre pas le contenu des pages, ne l\'envoie nulle part, et ne consulte ni votre historique ni vos autres onglets.'],
      ['Vos gestes', 'Les mouvements de vos doigts sur le pavé sont utilisés à l\'instant pour déplacer le curseur, cliquer ou faire défiler. Ils ne sont jamais enregistrés ni envoyés hors de l\'appareil.'],
      ['Ce qui reste sur votre appareil', 'Vos réglages (vitesse du curseur, défilement, clavier…) sont enregistrés par Safari et par l\'app Foldpad, sur votre appareil uniquement.'],
      ['Achat', 'L\'achat de Foldpad Pro est traité par Apple (App Store). Nous ne recevons ni votre nom ni vos moyens de paiement. Pour savoir si Foldpad Pro a été acheté, l\'extension le demande à l\'app, sur votre appareil : rien n\'en sort.'],
      ['Réseau', 'Foldpad fonctionne hors ligne. Ni l\'app ni l\'extension n\'ouvrent de connexion à Internet, sauf l\'App Store d\'Apple quand vous achetez ou restaurez Foldpad Pro.'],
      ['Enfants', 'L\'app ne demande aucune information personnelle.'],
    ],
    privacyContact: ['Contact', 'Pour toute question sur cette page :'],
  },
  en: {
    other: 'fr', otherName: 'Français', otherShort: 'FR',
    title: 'Foldpad — a trackpad and a cursor, for iPhone Duo',
    description: 'Foldpad turns the lower half of a folded iPhone Duo into a trackpad, with a cursor on web pages in Safari: click, scroll, select, zoom.',
    forDevice: 'For iPhone Duo', support: 'Support', privacy: 'Privacy',
    canvas: 'Demo: an iPhone Duo folded at a right angle. A web page on the raised half, the Foldpad trackpad on the flat half. Arrow keys move the cursor, Enter clicks.',
    stillAlt: 'An iPhone Duo folded at a right angle: a web page and a blue cursor on the raised half, a grey trackpad covered in dots on the flat half.',
    figMouse: 'Fig. 1 — Move the mouse over the flat half: it is your finger',
    figTouch: 'Fig. 1 — Slide a finger on the flat half',
    figFlat: 'Fig. 1 — Foldpad on an iPhone Duo',
    h1: 'A <em>trackpad</em><br class="w"> and a cursor,<br class="w"> in the fold<br class="w"> of your screen.',
    indexLabel: 'Gesture shown',
    index: [['click', 'Click'], ['double', 'Double-click'], ['right', 'Right-click'], ['scroll', 'Scroll'], ['zoom', 'Zoom']],
    noteOn: 'Simulation. On iPhone Duo, your fingers rest on the flat half; here, the mouse is the finger. Left alone, the gestures play by themselves.',
    noteFlat: 'Computer-generated image. The animated demo needs WebGL.',
    read: 'X %x · Y %y', speed: 'Cursor speed:', decimal: '.',
    s1: '01 — The gesture',
    big1: 'Fold iPhone Duo at a right angle and set it down like a small laptop. The lower half becomes a trackpad, and a <em>cursor</em> appears on the page above. Slide a finger: it follows.',
    soon: 'Coming soon to the App Store', terms: 'Free · Foldpad Pro $3.99 · for Safari, on iPhone Duo',
    plate: 'Pl. 1 — Foldpad on an iPhone Duo. Computer-generated image.',
    notTitle: 'What it is not',
    not: ['It is not a browser. Foldpad is an extension for Safari: it is added to the pages you open there. It does not work in other browsers, or in other apps.',
      'It is not a computer mouse either. Foldpad sends the page the same signals a mouse does. Almost everything responds; a few elements drawn by the system, such as some drop-down lists, still wait for your finger.'],
    s2: '02 — The principle',
    diagram: 'Front view: the page and its cursor on the raised half, the trackpad and the finger on the flat half. The cursor follows the same path as the finger, only longer.',
    labels: { upper: 'Raised half', page: 'Web page', fold: 'Fold · 90°', bar: 'Bar', lower: 'Flat half', cursor: 'Cursor', finger: 'Finger' },
    fig2: 'Fig. 2 — The screen, seen from the front. Below, the path of the finger on the trackpad. In lavender, the path of the cursor on the page: the same one, one and a half times longer. That speed can be set from 1× to 3×.',
    steps: ['The phone is folded at a right angle: one half flat, the other upright.', 'The flat half becomes the trackpad. It follows your fingers, one to four at a time.', 'On the upright half, the cursor clicks, scrolls and selects.'],
    s3: '03 — The gestures',
    gesturesTitle: 'Eighteen gestures, <em>one to four fingers</em>.',
    see: 'See ↑', fingers: n => n === 1 ? '1 finger' : n + ' fingers',
    gestures: [
      [1, 'Slide', 'the cursor follows'], [1, 'Tap', 'click', 'click'], [1, 'Double tap', 'double-click; selects the word', 'double'],
      [1, 'Triple tap', 'selects the paragraph'], [1, 'Tap, then tap and hold', 'drag and drop, text selection <b class="pro">Pro</b>'], [1, 'Long press', 'right-click; while sliding, drag and drop <b class="pro">Pro</b>'],
      [2, 'Tap', 'right-click', 'right'], [2, 'Double tap', 'quick zoom, from 1× to 1.6×'], [2, 'Slide', 'scrolling, with momentum', 'scroll'],
      [2, 'Pinch', 'zoom, from 0.5× to 3×', 'zoom'], [2, 'Rotate', 'rotation, for pages built for it'], [2, 'Swipe from an edge', 'previous or next page'],
      [3, 'Tap', 'middle click <b class="pro">Pro</b>'], [3, 'Swipe sideways', 'previous or next page'], [3, 'Swipe up or down', 'top or bottom of the page'],
      [3, 'Hold, then slide', 'three-finger drag <b class="pro">Pro</b>'], [4, 'Tap', 'shows or hides the keyboard'], [4, 'Swipe down', 'hides the trackpad'],
    ],
    s4: '04 — The price',
    priceBig: 'The trackpad is <em>free</em>. Foldpad Pro: $3.99, <em>once</em>.',
    priceList: ['Free: the trackpad, the cursor, right-click, scrolling, zoom', 'Foldpad Pro, first: full width on the front screen, pages to the edge of the glass, under Safari’s buttons', 'Also: tabs and search in the trackpad, the full-width keyboard, fine settings, the pointer’s size and color, dragging, middle click', 'One in-app purchase: no subscription, no ads, no account', 'United States price; it varies by country'],
    s5: '05 — Your pages',
    pagesTitle: 'Nothing leaves <em>the device</em>.',
    pagesText: 'Foldpad works inside the page you are looking at, on your device. It sends nothing, does not record your gestures and collects no data.',
    pagesLink: 'Read the privacy page',
    s6: '06 — Support',
    faq: [
      ['Which devices and which browsers?', 'iPhone Duo, in Safari. Foldpad is an extension for Safari: it cannot be installed in Chrome, Firefox or Edge. On an iPhone that does not fold, it installs too and can be turned on by hand, but it is designed for the folded screen.'],
      ['How do I turn the extension on?', 'Open Settings › Apps › Safari › Extensions, turn on Foldpad and allow it on all websites. You can also use Safari\'s page button, next to the address, then "Manage Extensions".'],
      ['I fold the phone and the trackpad does not appear.', 'In Safari, tap the page button, then Foldpad, then the button that turns the trackpad on. For it to appear by itself when you fold, Safari has to tell pages about the fold: in Settings › Apps › Safari › Advanced › Feature Flags, turn on "Device Posture API" and "Viewport Segments API".'],
      ['The cursor is too fast, or too slow.', 'Tap the "1.5×" button in the trackpad bar: the speed goes to 2×, 3×, then 1×.'],
      ['How do I type in a field?', 'Bring the cursor over the field and tap once. The keyboard button in the bar, or a four-finger tap, shows and hides the keyboard. With Foldpad Pro, a full-width keyboard takes the place of the trackpad.'],
      ['A button or a menu does not respond.', 'Foldpad sends the page the signals of a mouse. A few elements drawn by the system, such as some drop-down lists or video controls, do not respond to them. Touch them directly on the upper half: it still responds to touch.'],
      ['How do I know which gesture was recognized?', 'A label appears at the top of the trackpad with each gesture: "Click", "Scroll", "Zoom 1.6×"… The list of gestures is <a href="./#gestures">higher up on this page</a>.'],
      ['How do I hide the trackpad?', 'Tap the cross in the bar, or swipe down with four fingers. If the trackpad came on by itself when you folded the phone, it goes away when you unfold it.'],
      ['How do I get my purchase back?', 'Foldpad is free; Foldpad Pro is bought once, in the app. On a new iPhone, or after reinstalling Foldpad, open the app and tap "Restore purchases", with the same Apple Account.'],
    ],
    contact: 'A question, a problem? Write to us:',
    credits: ['Extension for Safari', 'iPhone and Safari are trademarks of Apple Inc.'], fonts: 'Typefaces: Instrument Serif, Instrument Sans, JetBrains Mono (OFL)', three: '3D: three.js (MIT)',
    demo: {
      hints: { click: 'Click', doubleClick: 'Double-click', rightClick: 'Right-click', scroll: 'Scroll', zoom: 'Zoom' },
      page: {
        url: 'notebook.example', brand: 'The Notebook', nav: ['Maps', 'Stories', 'Archive'], kicker: 'Story · 12 min',
        title: ['Crossing the Alps', 'by the small passes'],
        para: ['Between', { link: 'p0', s: 'Briançon' }, 'and the Clarée valley, the road leaves the valley floor and climbs through hairpins that maps barely mention. You meet more', { link: 'p1', s: 'marmots' }, 'than cars up there.'],
        pick: 'hairpins', save: 'Save this story', saved: 'Story saved', share: 'Share', caption: 'The climb, south side',
        more: 'Read next', rows: ['Around the Queyras in six days', 'Sleeping in a mountain hut', 'When snow closes the passes'],
        para2: ['The pass is crossed on foot in July, once the last snow patches have melted. Allow a full day, and leave early: the storm often arrives before tea.'],
        foot: 'The Notebook · sample page',
      },
    },
    privacyTitle: 'Privacy', updated: 'Last updated: December 9, 2026',
    privacyText: [
      ['In short', 'Foldpad has no account and collects no data. The app and its extension contain no ads and no analytics, and connect to no server, apart from Apple\'s App Store for the purchase of Foldpad Pro.'],
      ['Access to web pages', 'To draw the cursor and the trackpad, and to pass your gestures on to the page, the extension must be able to act inside the pages you open in Safari. That is why Safari asks you to allow it on websites. Foldpad only looks at the page to know what is under the cursor (a link, a button, some text), at that instant, on your device. It does not record the content of pages, does not send it anywhere, and reads neither your history nor your other tabs.'],
      ['Your gestures', 'The movements of your fingers on the trackpad are used at that instant to move the cursor, click or scroll. They are never recorded or sent off the device.'],
      ['What stays on your device', 'Your settings (cursor speed, scrolling, keyboard…) are saved by Safari and the Foldpad app, on your device only.'],
      ['Purchase', 'The purchase of Foldpad Pro is handled by Apple (App Store). We receive neither your name nor your payment details. To know whether Foldpad Pro was bought, the extension asks the app, on your device: nothing leaves it.'],
      ['Network', 'Foldpad works offline. Neither the app nor the extension opens any Internet connection, except Apple\'s App Store when you buy or restore Foldpad Pro.'],
      ['Children', 'The app asks for no personal information.'],
    ],
    privacyContact: ['Contact', 'For any question about this page:'],
  },
};

// ------------------------------------------------------------------ la mise en page (celle de Fold Holo)
const css = up => `
@font-face{font-family:"Instrument Serif";src:url(${up}assets/fonts/instrument-serif-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Serif";src:url(${up}assets/fonts/instrument-serif-latin-400-italic.woff2) format("woff2");font-weight:400;font-style:italic;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(${up}assets/fonts/instrument-sans-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(${up}assets/fonts/instrument-sans-latin-500-normal.woff2) format("woff2");font-weight:500;font-style:normal;font-display:swap}
@font-face{font-family:"JetBrains Mono";src:url(${up}assets/fonts/jetbrains-mono-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
:root{--ink:#ECE8DF;--dim:#8A8A85;--line:#232323;--accent:#9FB2FF;--serif:"Instrument Serif",Georgia,"Times New Roman",serif;--sans:"Instrument Sans","Helvetica Neue",Helvetica,Arial,sans-serif;--mono:"JetBrains Mono",ui-monospace,Menlo,Consolas,monospace;--m:clamp(18px,3.9vw,56px);--gap:clamp(12px,1.7vw,24px)}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;background:#000;color:var(--ink);font:400 17px/1.55 var(--sans);-webkit-font-smoothing:antialiased}
a{color:inherit;text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.24em}
a:hover,button:hover{color:var(--accent)}
button{font:inherit;color:inherit;letter-spacing:inherit;text-transform:inherit;text-align:inherit;background:none;border:0;border-radius:0;padding:0;margin:0;cursor:pointer}
:focus-visible{outline:1px solid var(--accent);outline-offset:3px}
h1,h2,h3{margin:0;font-family:var(--serif);font-weight:400}
em{font-style:italic}
.mono{font:400 12px/1.5 var(--mono);letter-spacing:.08em;text-transform:uppercase}
.dim{color:var(--dim)}

.top{display:grid;grid-template-columns:1fr auto 1fr;align-items:center;height:48px;padding:0 var(--m)}
.top .name{text-decoration:none}
.top nav{justify-self:end;display:flex;gap:clamp(14px,2vw,30px)}

.stage{position:relative;height:calc(100vh - 48px);height:calc(100svh - 48px);min-height:520px;overflow:hidden}
.stage canvas,.stage .still{position:absolute;top:0;left:0;width:100%;height:100%}
.stage canvas{display:block;outline:none;opacity:0;transition:opacity .8s;touch-action:pan-y;-webkit-tap-highlight-color:transparent;-webkit-user-select:none;user-select:none}
.stage.on canvas{opacity:1}
.stage .still{display:none;object-fit:contain;padding:9vh var(--m) 17vh 42%}
.stage h1{position:absolute;left:var(--m);bottom:clamp(18px,4.4vh,44px);font-size:clamp(56px,min(9.4vw,15.4vh),172px);line-height:.94;letter-spacing:-.012em;pointer-events:none}
.fig{position:absolute;top:8px;left:var(--m);margin:0;max-width:44vw;pointer-events:none}
.fig .touch,.fig .flat{display:none}
@media (hover:none){.fig .mouse{display:none}.fig .touch{display:inline}}
.read{position:absolute;top:8px;right:var(--m);margin:0;text-align:right}
.read>span{display:block}
.panel{position:absolute;right:var(--m);bottom:clamp(18px,4.4vh,44px);width:min(40em,48vw);text-align:right;pointer-events:none}
.panel button{pointer-events:auto}
.index{margin:0}
.index i{margin:0 .7em;font-style:normal;color:var(--dim)}
.index button,#speed{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.3em}
.index button[aria-pressed=true]{color:var(--accent)}
.note{margin:12px 0 0 auto;max-width:35em;min-height:2.9em;font-size:13px;line-height:1.45;color:var(--dim)}
.note .flat{display:none}
.flat canvas,.flat .read,.flat .index,.flat .note .on,.flat .fig .mouse,.flat .fig .touch{display:none}
.flat .still{display:block}
.flat .note .flat,.flat .fig .flat{display:inline}

.sec{margin-top:clamp(84px,11vw,168px);padding:0 var(--m)}
.num{margin:0;padding-top:13px;border-top:1px solid var(--line)}
.grid{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);margin-top:clamp(30px,4.4vw,64px)}
.big{margin:0;font:400 clamp(31px,4.1vw,64px)/1.05 var(--serif);letter-spacing:-.006em}
.store{display:inline-block;padding:15px 22px 14px;border:1px solid var(--ink);color:var(--ink);text-decoration:none}
a.store:hover{background:var(--ink);color:#000}
.store+.mono{margin:14px 0 0}

.e-big{grid-column:1/10}
.e-left{grid-column:1/5;margin-top:clamp(44px,5.4vw,84px)}
.e-not{grid-column:7/12;margin-top:clamp(44px,5.4vw,84px)}
.e-not h2{font-size:clamp(28px,2.7vw,40px);line-height:1.05;margin-bottom:18px}
.e-not p{margin:0 0 14px;max-width:34em}
.plate{margin:clamp(40px,5vw,72px) 0 0}
.plate img{display:block;width:100%;max-width:330px;height:auto}
.plate figcaption,.diagram figcaption{margin-top:14px;max-width:44em}

.diagram{grid-column:1/8;margin:0}
.diagram svg{display:block;width:100%;height:auto;overflow:visible}
.diagram line,.diagram path,.diagram circle,.diagram polygon,.diagram rect{fill:none;stroke:var(--ink);stroke-width:1;vector-effect:non-scaling-stroke}
.diagram .faint{stroke:var(--dim)}
.diagram .dash{stroke:var(--dim);stroke-dasharray:3 4}
.diagram .drawn{stroke:var(--accent);stroke-width:3}
.diagram .full{fill:var(--ink);stroke:none}
.diagram .lit{fill:var(--accent);stroke:none}
.diagram text{font:400 10.5px var(--mono);letter-spacing:.08em;text-transform:uppercase;fill:var(--dim)}
.steps{grid-column:9/13;margin:0;padding:0;list-style:none}
.steps li{display:grid;grid-template-columns:1.9em 1fr;padding:18px 0 22px;border-top:1px solid var(--line);font:400 clamp(23px,2.1vw,31px)/1.14 var(--serif)}
.steps li:last-child{border-bottom:1px solid var(--line)}
.steps b{font-weight:400;font-style:italic;color:var(--dim)}

.o-title{grid-column:1/10;font-size:clamp(38px,6.2vw,96px);line-height:.98;letter-spacing:-.01em}
.o-list{grid-column:1/13;display:grid;grid-template-columns:1fr 1fr;grid-template-rows:repeat(9,auto);grid-auto-flow:column;column-gap:calc(var(--gap)*3);margin:clamp(34px,4.4vw,64px) 0 0;padding:0;list-style:none;border-top:1px solid var(--line)}
.o-list li{display:grid;grid-template-columns:2.7em auto 1fr auto;align-items:baseline;column-gap:14px;padding:12px 0 13px;border-bottom:1px solid var(--line)}
.o-name{font:400 27px/1.1 var(--serif)}
button.o-name{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.2em}
.o-cap{font-size:14.5px;line-height:1.35;color:var(--dim)}
.o-cap .pro{margin-left:.5em;font:400 10.5px/1 var(--mono);letter-spacing:.08em;text-transform:uppercase;color:var(--accent)}
.o-list li>:last-child{white-space:nowrap}

.x-big{grid-column:1/12;font-size:clamp(38px,6.2vw,96px);line-height:.98;letter-spacing:-.01em}
.x-left{grid-column:1/5;margin-top:clamp(44px,5.4vw,84px)}
.x-list{grid-column:7/13;margin:clamp(44px,5.4vw,84px) 0 0;padding:0;list-style:none}
.x-list li{padding:11px 0;border-top:1px solid var(--line)}
.x-list li:last-child{border-bottom:1px solid var(--line)}
.c-h{grid-column:5/13}
.c-p{grid-column:5/11;margin:24px 0 0;max-width:34em}
.c-p+.c-p{margin-top:16px}

.qa{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);padding:22px 0 26px;border-top:1px solid var(--line)}
.qa:first-of-type{margin-top:clamp(30px,4.4vw,64px)}
.qa h3{grid-column:1/6;font-size:clamp(23px,2.1vw,29px);line-height:1.14}
.qa p{grid-column:7/13;margin:0;max-width:36em}
.contact{margin:0;padding:22px 0 0;border-top:1px solid var(--line)}
.contact a{text-transform:none;letter-spacing:.02em}

.colophon{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);row-gap:22px;margin-top:clamp(84px,11vw,168px);padding:14px var(--m) 44px;border-top:1px solid var(--line);color:var(--dim)}
.colophon p{grid-column:span 3;margin:0}
.colophon span{display:block}
.colophon a{text-transform:none;letter-spacing:.02em}
.colophon a.mono-link{text-transform:uppercase;letter-spacing:.08em}

.page{padding:0 var(--m);margin-top:clamp(48px,8vw,120px)}
.page h1{font-size:clamp(52px,8.4vw,132px);line-height:.94;letter-spacing:-.012em}
.page .date{margin:18px 0 0}
.page .text{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);margin-top:clamp(40px,6vw,88px)}
.page .text>div{grid-column:5/11;padding:20px 0 30px;border-top:1px solid var(--line)}
.page h2{font-size:clamp(26px,2.4vw,34px);line-height:1.1;margin-bottom:12px}
.page .text p{margin:0;max-width:36em}

@media (max-width:759px){
.top{grid-template-columns:1fr auto;grid-template-rows:auto auto;height:auto;padding:12px var(--m) 8px;row-gap:2px}
.top .for{grid-row:2;grid-column:1/3}
.top nav{gap:14px}
.mono{font-size:11px}
.stage{display:flex;flex-direction:column;height:auto;min-height:0;overflow:visible}
.stage canvas,.stage .still{position:relative;height:min(62vh,126vw);height:min(62svh,126vw)}
.stage .still{padding:8% 6% 12%}
.stage h1{position:relative;left:auto;bottom:auto;margin:-.9em var(--m) 0;font-size:clamp(46px,14.4vw,104px)}
.fig{max-width:none}
.panel{display:contents}
.index,.read,.note{position:static;margin:0 var(--m);text-align:left;width:auto}
.index{order:3;margin-top:26px;line-height:2.1}
.read{order:4;margin-top:14px}
.note{order:5;margin-top:14px;max-width:none;min-height:4.35em}
.sec{margin-top:88px}
.grid>*,.qa h3,.qa p,.page .text>div{grid-column:1/-1}
.e-not,.x-list,.steps{margin-top:44px}
.o-list{grid-template-columns:1fr;grid-template-rows:none;grid-auto-flow:row}
.o-list li{grid-template-columns:2.4em 1fr auto}
.o-cap{grid-column:2/4;grid-row:2}
.o-list li>:last-child{grid-column:3;grid-row:1}
.o-name{font-size:25px}
.diagram text{font-size:17px}
.qa h3{margin-bottom:10px}
.colophon p{grid-column:1/-1}
}
@media (prefers-reduced-motion:reduce){*{transition:none!important}}
`.trim();

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');

function head(t, lang, up, path, extra = '') {
  const url = `${SITE}/${lang}/${path}`;
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${path ? t.privacyTitle + ' — ' + NAME : t.title}</title>
<meta name="description" content="${esc(t.description)}">
<meta name="theme-color" content="#000000">
<meta name="color-scheme" content="dark">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="fr" href="${SITE}/fr/${path}">
<link rel="alternate" hreflang="en" href="${SITE}/en/${path}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="${NAME}">
<meta property="og:title" content="${esc(t.title)}">
<meta property="og:description" content="${esc(t.description)}">
<meta property="og:url" content="${url}">
<meta property="og:image" content="${SITE}/assets/partage.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="${up}assets/icon-192.png">
<link rel="apple-touch-icon" href="${up}assets/icon-192.png">
<link rel="preload" href="${up}assets/fonts/instrument-serif-latin-400-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="${up}assets/fonts/jetbrains-mono-latin-400-normal.woff2" as="font" type="font/woff2" crossorigin>
${extra}<style>
${css(up)}
</style>
</head>
<body>`;
}

// `home` : le chemin de l'accueil de la langue depuis la page ; `swap` : la même page dans l'autre langue.
const top = (t, home, swap) => `
<header class="top mono">
<a class="name" href="${home}">${NAME}</a>
<span class="for dim">${t.forDevice}</span>
<nav><a href="${home}#support">${t.support}</a><a href="${home}privacy/">${t.privacy}</a><a href="${swap}" lang="${t.other}" aria-label="${t.otherName}">${t.otherShort}</a></nav>
</header>`;

const foot = (t, home, swap) => `
<footer class="colophon mono">
<p><span>${NAME}</span><span>© 2026</span></p><p><span>${t.credits[0]}</span><span>${t.credits[1]}</span></p><p><span>${t.fonts}</span><span>${t.three}</span></p>
<p><span><a class="mono-link" href="${home}#support">${t.support}</a></span><span><a class="mono-link" href="${home}privacy/">${t.privacy}</a></span><span><a class="mono-link" href="${swap}" lang="${t.other}">${t.otherName}</a></span><span><a href="mailto:${MAIL}">${MAIL}</a></span></p>
</footer>
</body>
</html>
`;

/** Fig. 2 : les deux moitiés de l'écran vues de face, le chemin du doigt et celui du curseur. */
function diagram(t) {
  // Les étiquettes tiennent dans le cadre même sur un téléphone, où elles sont écrites plus gros.
  const L = 204, R = 484, T0 = 50, MID = 249, B = 448, BAR = 26, n = x => x.toFixed(1);
  let dots = '';
  for (let y = MID + BAR + 20; y < B - 8; y += 17) for (let x = L + 14; x < R - 8; x += 17) dots += `<circle class="full" cx="${n(x)}" cy="${n(y)}" r="1.1"/>`;
  const left = (s, y, to = L) => `<line class="faint" x1="${L - 28}" y1="${y}" x2="${to}" y2="${y}"/><text x="${L - 34}" y="${y + 4}" text-anchor="end">${s}</text>`;
  const right = (s, x, y) => `<line class="faint" x1="${x}" y1="${y}" x2="${R + 28}" y2="${y}"/><text x="${R + 34}" y="${y + 4}">${s}</text>`;
  // Le doigt va de (262, 410) à (372, 346) ; le curseur fait le même chemin, une fois et demie plus long.
  return `<svg viewBox="0 0 640 480" role="img" aria-label="${esc(t.diagram)}">
<path d="M${L} ${MID}V${T0 + 14}Q${L} ${T0} ${L + 14} ${T0}H${R - 14}Q${R} ${T0} ${R} ${T0 + 14}V${MID}"/>
<path d="M${L} ${MID}V${B - 14}Q${L} ${B} ${L + 14} ${B}H${R - 14}Q${R} ${B} ${R} ${B - 14}V${MID}"/>
<line class="dash" x1="${L - 28}" y1="${MID}" x2="${R + 28}" y2="${MID}"/>
<line class="faint" x1="${L}" y1="${MID + BAR}" x2="${R}" y2="${MID + BAR}"/>
<line class="faint" x1="${L + 16}" y1="${T0 + 28}" x2="${L + 96}" y2="${T0 + 28}"/><line class="faint" x1="${L + 16}" y1="${T0 + 41}" x2="${L + 156}" y2="${T0 + 41}"/><line class="faint" x1="${L + 16}" y1="${T0 + 54}" x2="${L + 132}" y2="${T0 + 54}"/>
${dots}
<path d="M262 410C294 410 302 362 372 346"/>
<circle cx="372" cy="346" r="11" style="fill:#000"/>
<path class="drawn" d="M236 206C284 206 296 134 401 110"/>
<polygon class="lit" points="401,110 401,130 406.6,124.8 410.5,133.8 414,132.3 410.2,123.5 417.9,123.5"/>
${left(t.labels.upper, T0 + 14)}
${left(t.labels.page, T0 + 50, L + 12)}
<text x="${L - 34}" y="${MID + 4}" text-anchor="end">${t.labels.fold}</text>
${left(t.labels.lower, B - 16)}
${right(t.labels.cursor, 422, 120)}
${right(t.labels.bar, R, MID + 13)}
${right(t.labels.finger, 384, 346)}
</svg>`;
}

function home(lang) {
  const t = T[lang], up = '../';
  const preload = `<link rel="modulepreload" href="${up}assets/demo.js">\n<link rel="modulepreload" href="${up}assets/three.module.js">\n`;
  const index = t.index.map(([id, s]) => `<button type="button" data-gesture="${id}" aria-pressed="false">${s}</button>`).join('<i>·</i>');
  const gestures = t.gestures.map(([n, name, cap, id], i) => `<li><span class="mono dim">${String(i + 1).padStart(2, '0')}</span>${id ? `<button type="button" class="o-name" data-gesture="${id}" title="${t.see}">${name}</button>` : `<span class="o-name">${name}</span>`}<span class="o-cap">${cap}</span><span class="mono dim">${t.fingers(n)}</span></li>`).join('');
  const still = `<img class="still" src="${up}assets/duo-foldpad-${lang}.webp" width="1100" height="1031" loading="lazy" alt="${esc(t.stillAlt)}">`;
  const store = `<span class="store mono">${t.soon}</span><p class="mono dim">${t.terms}</p>`;
  return `${head(t, lang, up, '', preload)}${top(t, './', `../${t.other}/`)}
<main>
<section class="stage" id="demo" data-read="${t.read}" data-decimal="${t.decimal}">
<canvas id="scene" tabindex="0" role="img" aria-label="${esc(t.canvas)}"></canvas>
${still}
<p class="fig mono dim"><span class="mouse">${t.figMouse}</span><span class="touch">${t.figTouch}</span><span class="flat">${t.figFlat}</span></p>
<h1>${t.h1}</h1>
<div class="panel">
<p class="index mono" role="group" aria-label="${t.indexLabel}">${index}</p>
<p class="note"><span class="on">${t.noteOn}</span><span class="flat">${t.noteFlat}</span></p>
</div>
<p class="read mono"><span id="read" class="dim" aria-hidden="true">${t.read.replace('%x', '375').replace('%y', '238')}</span><button type="button" id="speed">${t.speed} <span>1${t.decimal}5×</span></button></p>
</section>

<section class="sec" id="effect">
<p class="num mono dim">${t.s1}</p>
<div class="grid">
<p class="big e-big">${t.big1}</p>
<div class="e-left">
${store}
<figure class="plate"><img src="${up}assets/duo-foldpad-${lang}.webp" width="1100" height="1031" loading="lazy" alt="${esc(t.stillAlt)}"><figcaption class="mono dim">${t.plate}</figcaption></figure>
</div>
<div class="e-not"><h2>${t.notTitle}</h2>${t.not.map(p => `<p>${p}</p>`).join('')}</div>
</div>
</section>

<section class="sec" id="principle">
<p class="num mono dim">${t.s2}</p>
<div class="grid">
<figure class="diagram">${diagram(t)}<figcaption class="mono dim">${t.fig2}</figcaption></figure>
<ol class="steps">${t.steps.map((s, i) => `<li><b>${i + 1}</b><span>${s}</span></li>`).join('')}</ol>
</div>
</section>

<section class="sec" id="gestures">
<p class="num mono dim">${t.s3}</p>
<div class="grid">
<h2 class="o-title">${t.gesturesTitle}</h2>
<ol class="o-list">${gestures}</ol>
</div>
</section>

<section class="sec" id="price">
<p class="num mono dim">${t.s4}</p>
<div class="grid">
<p class="big x-big">${t.priceBig}</p>
<div class="x-left">${store}</div>
<ul class="x-list mono">${t.priceList.map(s => `<li>${s}</li>`).join('')}</ul>
</div>
</section>

<section class="sec" id="pages">
<p class="num mono dim">${t.s5}</p>
<div class="grid">
<h2 class="big c-h">${t.pagesTitle}</h2>
<p class="c-p">${t.pagesText}</p>
<p class="c-p mono"><a href="privacy/">${t.pagesLink}</a></p>
</div>
</section>

<section class="sec" id="support">
<p class="num mono dim">${t.s6}</p>
${t.faq.map(([q, a]) => `<div class="qa"><h3>${q}</h3><p>${a}</p></div>`).join('')}
<p class="contact mono dim">${t.contact} <a href="mailto:${MAIL}">${MAIL}</a></p>
</section>
</main>
<noscript><style>.stage canvas,.stage .read,.stage .index,.stage .note .on,.stage .fig .mouse,.stage .fig .touch{display:none}.stage .still{display:block}.stage .note .flat,.stage .fig .flat{display:inline}</style></noscript>
<script nomodule>document.getElementById('demo').classList.add('flat')</script>
<script type="module">
const demo = document.getElementById('demo'), words = demo.dataset;
(async () => {
  try {
    if (!document.createElement('canvas').getContext('webgl2')) throw new Error('WebGL 2');
    const { createDemo } = await import('${up}assets/demo.js');
    const wide = matchMedia('(min-width: 760px)'), calm = matchMedia('(prefers-reduced-motion: reduce)');
    const read = document.getElementById('read'), speed = document.getElementById('speed');
    const picks = [...document.querySelectorAll('[data-gesture]')];
    let shown = '';
    const scene = createDemo(document.getElementById('scene'), {
      page: ${JSON.stringify(t.demo.page)},
      hints: ${JSON.stringify(t.demo.hints)},
      // Où le téléphone doit tenir dans l'image : à droite du titre sur un grand écran, toute la largeur sur un petit.
      region: () => wide.matches ? [0.41, 0.075, 0.985, 0.845] : [0.03, 0.06, 0.97, 0.86],
      onCursor(x, y) {
        const text = words.read.replace('%x', String(x).padStart(3, '0')).replace('%y', String(y).padStart(3, '0'));
        if (text !== shown) read.textContent = shown = text;
      },
      // Le geste en train d'être joué est souligné dans la liste.
      onGesture(name) { picks.forEach(pick => { if (pick.closest('#demo')) pick.setAttribute('aria-pressed', String(pick.dataset.gesture === name)); }); },
    });
    window.foldpadDemo = scene;
    picks.forEach(pick => pick.addEventListener('click', () => {
      scene.play(pick.dataset.gesture);
      if (!pick.closest('#demo')) document.documentElement.scrollTo({ top: 0, behavior: calm.matches ? 'auto' : 'smooth' });
    }));
    speed.addEventListener('click', () => { speed.querySelector('span').textContent = String(scene.nextSpeed()).replace('.', words.decimal) + '×'; });
    scene.start();
    demo.classList.add('on');
  } catch (error) {
    demo.classList.add('flat');
  }
})();
</script>${foot(t, './', `../${t.other}/`)}`;
}

function privacy(lang) {
  const t = T[lang], up = '../../';
  const blocks = [...t.privacyText.map(([h, p]) => `<div><h2>${h}</h2><p>${p}</p></div>`),
    `<div><h2>${t.privacyContact[0]}</h2><p>${t.privacyContact[1]} <a href="mailto:${MAIL}">${MAIL}</a></p></div>`].join('');
  return `${head(t, lang, up, 'privacy/')}${top(t, '../', `../../${t.other}/privacy/`)}
<main class="page">
<h1>${t.privacyTitle}</h1>
<p class="date mono dim">${t.updated}</p>
<div class="text">${blocks}</div>
</main>${foot(t, '../', `../../${t.other}/privacy/`)}`;
}

const root = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${T.en.title}</title>
<meta name="description" content="${esc(T.en.description)}">
<meta name="theme-color" content="#000000">
<meta property="og:type" content="website">
<meta property="og:site_name" content="${NAME}">
<meta property="og:title" content="${esc(T.en.title)}">
<meta property="og:description" content="${esc(T.en.description)}">
<meta property="og:url" content="${SITE}/">
<meta property="og:image" content="${SITE}/assets/partage.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="assets/icon-192.png">
<script>location.replace((navigator.language||"en").toLowerCase().indexOf("fr")===0?"fr/":"en/")</script>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#000;color:#ECE8DF;font:12px/1.5 ui-monospace,Menlo,Consolas,monospace;letter-spacing:.08em;text-transform:uppercase}a{color:inherit;margin:0 12px}</style>
</head>
<body><p><a href="en/">English</a><a href="fr/">Français</a></p></body>
</html>
`;

// Une page d'essai, hors du menu : quel retour haptique ce téléphone donne-t-il à une page web ? Chaque case est une
// des façons de faire tiquer l'iPhone depuis Safari ; un compteur dit que le toucher a bien basculé l'interrupteur.
const TICK = {
  fr: {
    title: 'Essai du retour haptique', lead: 'Touchez chaque cadre d’un doigt, une fois, sans glisser, même s’il paraît vide : la zone à toucher est invisible, comme dans le pavé. Puis dites-moi dans quelles cases vous sentez un petit tic.',
    check: 'D’abord : Réglages › Sons et vibrations › Retour haptique système doit être activé.',
    hint: 'Touchez ici', got: 'reçus', flipped: 'basculés',
    cases: [
      ['A', 'Interrupteur visible', 'L’interrupteur de Safari, tel quel.'],
      ['B', 'Foldpad, nouvelle version', 'Une étiquette invisible sur un interrupteur caché : ce que fait le pavé maintenant.'],
      ['C', 'Foldpad, ancienne version', 'L’interrupteur invisible sous le doigt, appui annulé.'],
      ['D', 'Étiquette, appui annulé', 'Comme B, avec l’appui annulé.'],
      ['E', 'Étiquette, interrupteur visible', 'Comme B, mais l’interrupteur se voit au milieu.'],
      ['F', 'Étiquette, interrupteur presque invisible', 'Comme B, l’interrupteur à 1 % d’opacité au lieu de 0.'],
      ['G', 'Interrupteur invisible sous le doigt', 'Comme C, sans annuler l’appui.'],
      ['H', 'Interrupteur presque invisible sous le doigt', 'Comme G, à 1 % d’opacité.'],
    ],
    system: 'Système',
  },
  en: {
    title: 'Haptics test', lead: 'Tap each frame once with one finger, without sliding, even if it looks empty: the area to tap is invisible, as in the trackpad. Then tell me in which boxes you feel a small tick.',
    check: 'First: Settings › Sounds & Haptics › System Haptics must be on.',
    hint: 'Tap here', got: 'received', flipped: 'flipped',
    cases: [
      ['A', 'Visible switch', 'Safari’s switch, as it is.'],
      ['B', 'Foldpad, new build', 'An invisible label over a hidden switch: what the pad does now.'],
      ['C', 'Foldpad, old build', 'The invisible switch under the finger, press cancelled.'],
      ['D', 'Label, press cancelled', 'Like B, with the press cancelled.'],
      ['E', 'Label, visible switch', 'Like B, but the switch shows in the middle.'],
      ['F', 'Label, nearly invisible switch', 'Like B, the switch at 1% opacity instead of 0.'],
      ['G', 'Invisible switch under the finger', 'Like C, without cancelling the press.'],
      ['H', 'Nearly invisible switch under the finger', 'Like G, at 1% opacity.'],
    ],
    system: 'System',
  },
};

function tick(lang) {
  const t = T[lang], w = TICK[lang], up = '../../';
  const box = ([k, h, p]) => `<div class="case"><p class="mono dim">${k} — <span id="g${k}">0</span> ${w.got} · <span id="n${k}">0</span> ${w.flipped}</p><h2>${h}</h2><p class="dim">${p}</p><div class="pad" id="pad${k}"><span class="hint mono dim">${w.hint}</span>${k === 'A' ? '<input type="checkbox" switch id="swA">' : ''}</div></div>`;
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${w.title} — ${NAME}</title>
<meta name="robots" content="noindex">
<meta name="theme-color" content="#000000">
<meta name="color-scheme" content="dark">
<link rel="icon" href="${up}assets/icon-192.png">
<style>${css(up)}
.page .lead{max-width:34em;margin:22px 0 0}
.cases{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:var(--gap);margin:clamp(34px,5vw,64px) 0 80px}
.case{border-top:1px solid var(--line);padding-top:12px}
.case h2{font-size:28px;margin:8px 0 6px}
.case p{margin:0;font-size:14px}
.pad{position:relative;height:150px;margin-top:14px;border:1px dashed var(--dim);touch-action:none;-webkit-user-select:none;user-select:none;-webkit-tap-highlight-color:transparent;display:grid;place-items:center}
.pad .hint{position:absolute;left:0;right:0;bottom:10px;text-align:center;pointer-events:none}
.pad label{position:absolute;inset:0;display:grid;place-items:center}
.pad .hid,.pad .faint{position:absolute;left:0;top:0;margin:0;opacity:0;pointer-events:none}
.pad .faint{opacity:.01}
.pad .seen{margin:0;transform:scale(1.6);pointer-events:none}
.pad .over{position:absolute;inset:0;width:100%;height:100%;margin:0;opacity:0}
.pad .over.faint{opacity:.01;pointer-events:auto}
#swA{transform:scale(1.6)}
.ua{margin-top:10px;word-break:break-all}
</style>
</head>
<body>${top(t, '../', `../../${t.other}/tick/`)}
<main class="page">
<h1>${w.title}</h1>
<p class="lead">${w.lead}</p>
<p class="lead dim">${w.check}</p>
<div class="cases">${w.cases.map(box).join('')}</div>
<p class="mono dim ua">${w.system} : <span id="ua"></span></p>
</main>
<script>
(() => {
  const add = (id) => { const n = document.getElementById(id); n.textContent = String(Number(n.textContent) + 1); };
  const sw = () => { const i = document.createElement('input'); i.type = 'checkbox'; i.setAttribute('switch', ''); return i; };
  const pad = k => document.getElementById('pad' + k);
  // Every touch that ends in a frame (received), and every time its switch flips (flipped).
  for (const k of 'ABCDEFGH') pad(k).addEventListener('pointerup', () => add('g' + k), { capture: true, passive: true });
  document.getElementById('swA').addEventListener('change', () => add('nA'));
  // A label over the frame, a switch inside it (look: hid, faint or seen); the press cancelled or not.
  const label = (k, look, cancel) => {
    const l = document.createElement('label'), i = sw(); i.className = look; l.appendChild(i);
    i.addEventListener('change', () => add('n' + k));
    if (cancel) l.addEventListener('pointerdown', e => e.preventDefault());
    pad(k).appendChild(l);
  };
  // The switch itself over the frame, invisible (over) or nearly (over faint); the press cancelled or not.
  const over = (k, look, cancel) => {
    const i = sw(); i.className = look; i.tabIndex = -1; i.addEventListener('change', () => add('n' + k));
    if (cancel) i.addEventListener('pointerdown', e => e.preventDefault());
    pad(k).appendChild(i);
  };
  label('B', 'hid', false);
  over('C', 'over', true);
  label('D', 'hid', true);
  label('E', 'seen', false);
  label('F', 'faint', false);
  over('G', 'over', false);
  over('H', 'over faint', false);
  const m = navigator.userAgent.match(/OS (\\d+)_(\\d+)(?:_(\\d+))?/);
  document.getElementById('ua').textContent = (m ? 'iOS ' + m[1] + '.' + m[2] + (m[3] ? '.' + m[3] : '') + ' — ' : '') + navigator.userAgent;
})();
</script>${foot(t, '../', `../../${t.other}/tick/`)}`;
}

const write = (path, text) => { const file = join(HERE, 'public', path); mkdirSync(dirname(file), { recursive: true }); writeFileSync(file, text); console.log('écrit', path, text.length); };
write('index.html', root);
for (const lang of ['fr', 'en']) { write(`${lang}/index.html`, home(lang)); write(`${lang}/privacy/index.html`, privacy(lang)); write(`${lang}/tick/index.html`, tick(lang)); }

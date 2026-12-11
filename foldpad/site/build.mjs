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
    title: 'Foldpad — un pavé tactile et un curseur pour Safari, sur iPhone et iPad',
    description: 'Foldpad ajoute à Safari un pavé tactile et un curseur : clic, défilement, sélection, zoom. Pensé pour l\'iPhone Duo plié, il marche aussi sur tout iPhone et tout iPad sous iOS 16.4 ou plus récent.',
    forDevice: 'Pour iPhone Duo, iPhone et iPad', support: 'Assistance', privacy: 'Confidentialité',
    nav: [['devices', 'Appareils'], ['gestures', 'Gestes'], ['price', 'Prix']],
    store: 'https://apps.apple.com/fr/app/id6844929220', get: 'Télécharger sur l\'App Store', getShort: 'App Store',
    getNote: 'Gratuit · iPhone, iPad et iPhone Duo',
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
    s1: '01 — Le principe',
    h1s: 'Le doigt en bas, <em>le curseur en haut</em>.',
    lead1: 'Foldpad ajoute à Safari un pavé tactile et un curseur, comme sur un ordinateur portable. Le pavé prend le bas de l\'écran, la page reste au-dessus. Glissez un doigt sur le pavé : le curseur suit, clique, fait défiler et sélectionne.',
    diagram: 'Schéma de face : la page et son curseur sur la moitié relevée, le pavé et le doigt sur la moitié à plat. Le curseur suit le même chemin que le doigt, en plus long.',
    labels: { upper: 'Moitié relevée', page: 'Page web', fold: 'Pli · 90°', bar: 'Barre', lower: 'Moitié à plat', cursor: 'Curseur', finger: 'Doigt' },
    fig2: 'Fig. 2 — L\'écran de l\'iPhone Duo, vu de face. En bas, le chemin du doigt sur le pavé ; en lavande, celui du curseur sur la page : le même, une fois et demie plus long. Cette vitesse se règle de 1× à 3×.',
    steps: ['Le pavé s\'ouvre en bas de l\'écran : tout seul quand vous pliez l\'iPhone Duo, d\'un geste sur un autre iPhone ou sur l\'iPad.', 'Il suit vos doigts, d\'un à quatre à la fois.', 'Sur la page, au-dessus, le curseur clique, fait défiler et sélectionne.'],
    notTitle: 'Ce que ce n\'est pas',
    not: [['Pas un navigateur', 'Foldpad est une extension pour Safari : il s\'ajoute aux pages que vous y ouvrez. Il ne marche ni dans les autres navigateurs, ni dans les autres apps.'],
      ['Pas tout à fait une souris', 'Foldpad envoie à la page les mêmes signaux qu\'une souris. Presque tout y répond ; quelques éléments dessinés par le système, comme certaines listes déroulantes, attendent encore votre doigt.']],
    s2: '02 — Les appareils',
    devicesTitle: 'Sur l\'iPhone Duo, sur l\'iPhone, <em>sur l\'iPad</em>.',
    devicesLead: 'Foldpad est né pour l\'iPhone Duo plié, mais il marche dans Safari sur tout iPhone et tout iPad sous iOS 16.4 ou plus récent. Partout, le pavé prend la moitié du bas de l\'écran et la page reste au-dessus.',
    devicesCanvas: 'Animation : un iPad et un iPhone debout. Sur chacun, une page web en haut de l\'écran et le pavé de Foldpad en bas ; les gestes se jouent tout seuls.',
    devicesAlt: 'Un iPad et un iPhone debout. Sur chacun, une page web en haut de l\'écran et le pavé de Foldpad en bas.',
    fig3: 'Fig. 3 — Foldpad sur un iPad et sur un iPhone. Image de synthèse ; les gestes se jouent tout seuls.',
    devices: [
      ['iPhone Duo', 'Pliez-le à angle droit : la moitié du bas devient le pavé, toute seule. Avec Foldpad Pro, les pages prennent toute la largeur de l\'écran avant.', 'L\'appareil pour lequel Foldpad est fait'],
      ['iPhone', 'Ouvrez le pavé depuis le bouton de page de Safari. Il prend le bas de l\'écran ; la page reste au-dessus, et le curseur s\'y promène.', 'Depuis l\'iPhone 8 · iOS 16.4 ou plus récent'],
      ['iPad', 'Le même pavé et le même curseur, avec plus de place. Ouvrez-le depuis le bouton de page de Safari : il prend le bas de l\'écran.', 'Tous les iPad sous iPadOS 16.4 ou plus récent'],
    ],
    s3: '03 — Les gestes',
    gesturesTitle: 'Dix-huit gestes, <em>d\'un à quatre doigts</em>.',
    gesturesLead: 'Les plus courants sont ceux d\'un pavé d\'ordinateur. Touchez un geste souligné pour le voir joué en haut de la page.',
    see: 'Voir ↑', fingers: n => n === 1 ? '1 doigt' : n + ' doigts',
    gestures: [
      [1, 'Glisser', 'le curseur suit'], [1, 'Tap', 'clic', 'click'], [1, 'Double tap', 'double-clic ; sélectionne le mot', 'double'],
      [1, 'Triple tap', 'sélectionne le paragraphe'], [1, 'Tap, puis tap maintenu', 'glisser-déposer, sélection de texte <b class="pro">Pro</b>'], [1, 'Appui long', 'clic droit ; en glissant, glisser-déposer <b class="pro">Pro</b>'],
      [2, 'Tap', 'clic droit', 'right'], [2, 'Double tap', 'zoom rapide, de 1× à 1,6×'], [2, 'Glisser', 'défilement, avec élan', 'scroll'],
      [2, 'Pincer', 'zoom, de 0,5× à 3×', 'zoom'], [2, 'Tourner', 'rotation, pour les pages qui la prévoient'], [2, 'Balayer depuis un bord', 'page précédente ou suivante'],
      [3, 'Tap', 'clic milieu <b class="pro">Pro</b>'], [3, 'Balayer de côté', 'page précédente ou suivante'], [3, 'Balayer en hauteur', 'haut ou bas de la page'],
      [3, 'Maintenir, puis glisser', 'glisser à trois doigts <b class="pro">Pro</b>'], [4, 'Tap', 'affiche ou masque le clavier'], [4, 'Balayer vers le bas', 'masque le pavé'],
    ],
    s4: '04 — L\'installation',
    installTitle: 'Prêt en <em>une minute</em>.',
    install: [
      ['Téléchargez Foldpad', 'Il est gratuit sur l\'App Store, pour iPhone et iPad.'],
      ['Allumez l\'extension', 'Réglages › Apps › Safari › Extensions (avant iOS 18 : Réglages › Safari › Extensions). Allumez Foldpad et autorisez-le sur tous les sites web.'],
      ['Ouvrez le pavé', 'Dans Safari, touchez le bouton de page, près de l\'adresse, puis Foldpad, puis « Activer le pavé ». Sur l\'iPhone Duo, il peut aussi s\'ouvrir tout seul au pliage.'],
    ],
    s5: '05 — Le prix',
    priceBig: 'Le pavé est <em>gratuit</em>. Foldpad Pro : 4,99 €, <em>une seule fois</em>.',
    plans: [
      ['Gratuit', '0 €', ['Le pavé et le curseur, sur tous les appareils', 'Clic, double-clic, clic droit', 'Défilement avec élan, zoom', 'Page précédente ou suivante, haut ou bas de la page', 'La vitesse du curseur']],
      ['Foldpad Pro', '4,99 €, une fois', ['Sur l\'iPhone Duo : la pleine largeur de l\'écran avant, les pages jusqu\'au bord de la vitre', 'Les onglets et la recherche dans le pavé', 'Le clavier pleine largeur', 'Le glisser-déposer, la sélection de texte, le glisser à trois doigts, le clic milieu', 'Les réglages fins, la taille et la couleur du curseur']],
    ],
    priceNote: 'Un seul achat dans l\'app : pas d\'abonnement, pas de publicité, pas de compte. Prix en euros ; il varie selon le pays.',
    s6: '06 — Vos données',
    pagesTitle: 'Rien ne sort de <em>l\'appareil</em>.',
    pagesText: 'Foldpad travaille dans la page que vous regardez, sur votre appareil. Il n\'envoie rien, n\'enregistre pas vos gestes et ne collecte aucune donnée.',
    facts: ['Pas de compte', 'Aucune donnée collectée', 'Marche hors ligne'],
    pagesLink: 'Lire la page de confidentialité',
    s7: '07 — Assistance',
    faqTitle: 'Questions <em>fréquentes</em>.',
    faq: [
      ['Sur quels appareils et dans quels navigateurs ?', 'Dans Safari, sur tout iPhone et tout iPad sous iOS 16.4 ou plus récent, c\'est-à-dire depuis l\'iPhone 8. Foldpad est pensé pour l\'iPhone Duo plié, mais marche partout ; seule la pleine largeur de Foldpad Pro est propre à l\'écran avant de l\'iPhone Duo. Foldpad est une extension pour Safari : il ne s\'installe pas dans Chrome, Firefox ou Edge.'],
      ['Comment activer l\'extension ?', 'Ouvrez Réglages › Apps › Safari › Extensions (avant iOS 18 : Réglages › Safari › Extensions), allumez Foldpad et autorisez-le sur tous les sites web. Vous pouvez aussi passer par le bouton de page de Safari, près de l\'adresse, puis « Gérer les extensions ».'],
      ['Comment ouvrir le pavé sur un iPhone ou un iPad ?', 'Dans Safari, touchez le bouton de page, puis Foldpad, puis « Activer le pavé ». Il prend le bas de l\'écran ; la croix de sa barre le referme.'],
      ['Je plie le téléphone et le pavé n\'apparaît pas.', 'Dans Safari, touchez le bouton de page, puis Foldpad, puis « Activer le pavé ». Pour qu\'il apparaisse tout seul au pliage, Safari doit signaler le pli aux pages : dans Réglages › Apps › Safari › Avancé › Feature Flags, allumez « Device Posture API » et « Viewport Segments API ».'],
      ['Le curseur va trop vite, ou trop lentement.', 'Touchez le bouton « 1.5× » dans la barre du pavé : la vitesse passe à 2×, 3×, puis 1×.'],
      ['Comment écrire dans un champ ?', 'Amenez le curseur sur le champ et tapez une fois. Le bouton clavier de la barre, ou un tap à quatre doigts, affiche et masque le clavier. Avec Foldpad Pro, un clavier pleine largeur prend la place du pavé.'],
      ['Un bouton ou un menu ne réagit pas.', 'Foldpad envoie à la page les signaux d\'une souris. Quelques éléments dessinés par le système, comme certaines listes déroulantes ou les commandes d\'une vidéo, n\'y répondent pas. Touchez-les directement sur la page : elle reste tactile.'],
      ['Comment savoir quel geste a été reconnu ?', 'Une étiquette s\'affiche en haut du pavé à chaque geste : « Clic », « Défilement », « Zoom 1.6× »… La liste des gestes est <a href="./#gestures">plus haut sur cette page</a>.'],
      ['Comment masquer le pavé ?', 'Touchez la croix de la barre, ou balayez vers le bas avec quatre doigts. Si le pavé s\'est allumé tout seul au pliage, il disparaît quand vous dépliez le téléphone.'],
      ['Comment retrouver mon achat ?', 'Foldpad est gratuit ; Foldpad Pro s\'achète une fois, dans l\'app. Sur un nouvel appareil, ou après avoir réinstallé Foldpad, ouvrez l\'app et touchez « Restaurer mes achats », avec le même compte Apple.'],
    ],
    contact: 'Une question, un problème ? Écrivez-nous :',
    credits: ['Extension pour Safari', 'iPhone, iPad et Safari sont des marques d\'Apple Inc.'], fonts: 'Caractères : Instrument Serif, Instrument Sans, JetBrains Mono (OFL)', three: '3D : three.js (MIT)',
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
    title: 'Foldpad — a trackpad and a cursor for Safari, on iPhone and iPad',
    description: 'Foldpad adds a trackpad and a cursor to Safari: click, scroll, select, zoom. Designed for a folded iPhone Duo, it also works on any iPhone and any iPad running iOS 16.4 or later.',
    forDevice: 'For iPhone Duo, iPhone and iPad', support: 'Support', privacy: 'Privacy',
    nav: [['devices', 'Devices'], ['gestures', 'Gestures'], ['price', 'Price']],
    store: 'https://apps.apple.com/us/app/id6844929220', get: 'Download on the App Store', getShort: 'App Store',
    getNote: 'Free · iPhone, iPad and iPhone Duo',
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
    s1: '01 — The principle',
    h1s: 'Your finger below, <em>the cursor above</em>.',
    lead1: 'Foldpad adds a trackpad and a cursor to Safari, as on a laptop. The trackpad takes the bottom of the screen and the page stays above it. Slide a finger on the trackpad: the cursor follows, clicks, scrolls and selects.',
    diagram: 'Front view: the page and its cursor on the raised half, the trackpad and the finger on the flat half. The cursor follows the same path as the finger, only longer.',
    labels: { upper: 'Raised half', page: 'Web page', fold: 'Fold · 90°', bar: 'Bar', lower: 'Flat half', cursor: 'Cursor', finger: 'Finger' },
    fig2: 'Fig. 2 — The screen of iPhone Duo, seen from the front. Below, the path of the finger on the trackpad; in lavender, the path of the cursor on the page: the same one, one and a half times longer. That speed can be set from 1× to 3×.',
    steps: ['The trackpad opens at the bottom of the screen: by itself when you fold iPhone Duo, with a tap on another iPhone or on iPad.', 'It follows your fingers, one to four at a time.', 'On the page above, the cursor clicks, scrolls and selects.'],
    notTitle: 'What it is not',
    not: [['Not a browser', 'Foldpad is an extension for Safari: it is added to the pages you open there. It does not work in other browsers, or in other apps.'],
      ['Not quite a mouse', 'Foldpad sends the page the same signals a mouse does. Almost everything responds; a few elements drawn by the system, such as some drop-down lists, still wait for your finger.']],
    s2: '02 — The devices',
    devicesTitle: 'On iPhone Duo, on iPhone, <em>on iPad</em>.',
    devicesLead: 'Foldpad was made for a folded iPhone Duo, but it works in Safari on any iPhone and any iPad running iOS 16.4 or later. Everywhere, the trackpad takes the lower half of the screen and the page stays above it.',
    devicesCanvas: 'Animation: an iPad and an iPhone standing up. On each, a web page at the top of the screen and the Foldpad trackpad at the bottom; the gestures play by themselves.',
    devicesAlt: 'An iPad and an iPhone standing up. On each, a web page at the top of the screen and the Foldpad trackpad at the bottom.',
    fig3: 'Fig. 3 — Foldpad on an iPad and on an iPhone. Computer-generated; the gestures play by themselves.',
    devices: [
      ['iPhone Duo', 'Fold it at a right angle: the lower half becomes the trackpad, by itself. With Foldpad Pro, pages take the full width of the front screen.', 'The device Foldpad was made for'],
      ['iPhone', 'Open the trackpad from Safari’s page button. It takes the bottom of the screen; the page stays above, and the cursor moves around it.', 'iPhone 8 or later · iOS 16.4 or later'],
      ['iPad', 'The same trackpad and the same cursor, with more room. Open it from Safari’s page button: it takes the bottom of the screen.', 'Any iPad running iPadOS 16.4 or later'],
    ],
    s3: '03 — The gestures',
    gesturesTitle: 'Eighteen gestures, <em>one to four fingers</em>.',
    gesturesLead: 'The most common ones are those of a laptop trackpad. Tap an underlined gesture to see it played at the top of the page.',
    see: 'See ↑', fingers: n => n === 1 ? '1 finger' : n + ' fingers',
    gestures: [
      [1, 'Slide', 'the cursor follows'], [1, 'Tap', 'click', 'click'], [1, 'Double tap', 'double-click; selects the word', 'double'],
      [1, 'Triple tap', 'selects the paragraph'], [1, 'Tap, then tap and hold', 'drag and drop, text selection <b class="pro">Pro</b>'], [1, 'Long press', 'right-click; while sliding, drag and drop <b class="pro">Pro</b>'],
      [2, 'Tap', 'right-click', 'right'], [2, 'Double tap', 'quick zoom, from 1× to 1.6×'], [2, 'Slide', 'scrolling, with momentum', 'scroll'],
      [2, 'Pinch', 'zoom, from 0.5× to 3×', 'zoom'], [2, 'Rotate', 'rotation, for pages built for it'], [2, 'Swipe from an edge', 'previous or next page'],
      [3, 'Tap', 'middle click <b class="pro">Pro</b>'], [3, 'Swipe sideways', 'previous or next page'], [3, 'Swipe up or down', 'top or bottom of the page'],
      [3, 'Hold, then slide', 'three-finger drag <b class="pro">Pro</b>'], [4, 'Tap', 'shows or hides the keyboard'], [4, 'Swipe down', 'hides the trackpad'],
    ],
    s4: '04 — Setting up',
    installTitle: 'Ready in <em>a minute</em>.',
    install: [
      ['Download Foldpad', 'It is free on the App Store, for iPhone and iPad.'],
      ['Turn on the extension', 'Settings › Apps › Safari › Extensions (before iOS 18: Settings › Safari › Extensions). Turn on Foldpad and allow it on all websites.'],
      ['Open the trackpad', 'In Safari, tap the page button next to the address, then Foldpad, then the button that turns the trackpad on. On iPhone Duo, it can also open by itself when you fold.'],
    ],
    s5: '05 — The price',
    priceBig: 'The trackpad is <em>free</em>. Foldpad Pro: $3.99, <em>once</em>.',
    plans: [
      ['Free', '$0', ['The trackpad and the cursor, on every device', 'Click, double-click, right-click', 'Scrolling with momentum, zoom', 'Previous or next page, top or bottom of the page', 'Cursor speed']],
      ['Foldpad Pro', '$3.99, once', ['On iPhone Duo: the full width of the front screen, pages to the edge of the glass', 'Tabs and search in the trackpad', 'The full-width keyboard', 'Drag and drop, text selection, three-finger drag, middle click', 'Fine settings, the pointer’s size and color']],
    ],
    priceNote: 'One in-app purchase: no subscription, no ads, no account. United States price; it varies by country.',
    s6: '06 — Your data',
    pagesTitle: 'Nothing leaves <em>the device</em>.',
    pagesText: 'Foldpad works inside the page you are looking at, on your device. It sends nothing, does not record your gestures and collects no data.',
    facts: ['No account', 'No data collected', 'Works offline'],
    pagesLink: 'Read the privacy page',
    s7: '07 — Support',
    faqTitle: 'Common <em>questions</em>.',
    faq: [
      ['Which devices and which browsers?', 'Safari, on any iPhone and any iPad running iOS 16.4 or later, which means iPhone 8 or later. Foldpad is designed for a folded iPhone Duo but works everywhere; only Foldpad Pro’s full width is specific to the front screen of iPhone Duo. Foldpad is an extension for Safari: it cannot be installed in Chrome, Firefox or Edge.'],
      ['How do I turn the extension on?', 'Open Settings › Apps › Safari › Extensions (before iOS 18: Settings › Safari › Extensions), turn on Foldpad and allow it on all websites. You can also use Safari\'s page button, next to the address, then "Manage Extensions".'],
      ['How do I open the trackpad on an iPhone or an iPad?', 'In Safari, tap the page button, then Foldpad, then the button that turns the trackpad on. It takes the bottom of the screen; the cross in its bar closes it.'],
      ['I fold the phone and the trackpad does not appear.', 'In Safari, tap the page button, then Foldpad, then the button that turns the trackpad on. For it to appear by itself when you fold, Safari has to tell pages about the fold: in Settings › Apps › Safari › Advanced › Feature Flags, turn on "Device Posture API" and "Viewport Segments API".'],
      ['The cursor is too fast, or too slow.', 'Tap the "1.5×" button in the trackpad bar: the speed goes to 2×, 3×, then 1×.'],
      ['How do I type in a field?', 'Bring the cursor over the field and tap once. The keyboard button in the bar, or a four-finger tap, shows and hides the keyboard. With Foldpad Pro, a full-width keyboard takes the place of the trackpad.'],
      ['A button or a menu does not respond.', 'Foldpad sends the page the signals of a mouse. A few elements drawn by the system, such as some drop-down lists or video controls, do not respond to them. Touch them directly on the page: it still responds to touch.'],
      ['How do I know which gesture was recognized?', 'A label appears at the top of the trackpad with each gesture: "Click", "Scroll", "Zoom 1.6×"… The list of gestures is <a href="./#gestures">higher up on this page</a>.'],
      ['How do I hide the trackpad?', 'Tap the cross in the bar, or swipe down with four fingers. If the trackpad came on by itself when you folded the phone, it goes away when you unfold it.'],
      ['How do I get my purchase back?', 'Foldpad is free; Foldpad Pro is bought once, in the app. On a new device, or after reinstalling Foldpad, open the app and tap "Restore purchases", with the same Apple Account.'],
    ],
    contact: 'A question, a problem? Write to us:',
    credits: ['Extension for Safari', 'iPhone, iPad and Safari are trademarks of Apple Inc.'], fonts: 'Typefaces: Instrument Serif, Instrument Sans, JetBrains Mono (OFL)', three: '3D: three.js (MIT)',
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

// En français, une espace insécable devant « ? : ; ! » et à l'intérieur des guillemets : la ponctuation ne part
// jamais seule à la ligne. La page d'exemple de la démonstration (dessinée dans un canvas) n'est pas touchée.
(function tie(o) {
  for (const k in o) {
    if (k === 'demo') continue;
    if (typeof o[k] === 'string') o[k] = o[k].replace(/ ([?:;!»])/g, '\u00a0$1').replace(/« /g, '«\u00a0');
    else if (o[k] && typeof o[k] === 'object') tie(o[k]);
  }
})(T.fr);

// ------------------------------------------------------------------ la mise en page (celle de Fold Holo)
const css = up => `
@font-face{font-family:"Instrument Serif";src:url(${up}assets/fonts/instrument-serif-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Serif";src:url(${up}assets/fonts/instrument-serif-latin-400-italic.woff2) format("woff2");font-weight:400;font-style:italic;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(${up}assets/fonts/instrument-sans-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(${up}assets/fonts/instrument-sans-latin-500-normal.woff2) format("woff2");font-weight:500;font-style:normal;font-display:swap}
@font-face{font-family:"JetBrains Mono";src:url(${up}assets/fonts/jetbrains-mono-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
:root{--ink:#ECE8DF;--dim:#A3A29B;--line:#2B2B29;--card:#0C0C0B;--accent:#9FB2FF;--serif:"Instrument Serif",Georgia,"Times New Roman",serif;--sans:"Instrument Sans","Helvetica Neue",Helvetica,Arial,sans-serif;--mono:"JetBrains Mono",ui-monospace,Menlo,Consolas,monospace;--m:clamp(18px,3.9vw,56px);--gap:clamp(12px,1.7vw,24px)}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%;scroll-padding-top:64px}
body{margin:0;background:#000;color:var(--ink);font:400 17px/1.6 var(--sans);-webkit-font-smoothing:antialiased}
a{color:inherit;text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.24em}
a:hover,button:hover{color:var(--accent)}
button{font:inherit;color:inherit;letter-spacing:inherit;text-transform:inherit;text-align:inherit;background:none;border:0;border-radius:0;padding:0;margin:0;cursor:pointer}
:focus-visible{outline:1px solid var(--accent);outline-offset:3px}
h1,h2,h3{margin:0;font-family:var(--serif);font-weight:400}
em{font-style:italic}
.mono{font:400 12px/1.5 var(--mono);letter-spacing:.08em;text-transform:uppercase}
.dim{color:var(--dim)}
.cap{margin:14px 0 0;max-width:46em;font-size:14px;line-height:1.5;color:var(--dim)}

.top{position:sticky;top:0;z-index:20;display:flex;align-items:center;gap:clamp(14px,2vw,30px);height:52px;padding:0 var(--m);background:rgba(0,0,0,.84);-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px)}
.top .name{text-decoration:none;color:var(--ink)}
.top .for{flex:1}
.top nav{display:flex;align-items:center;gap:clamp(14px,1.8vw,28px)}
.top nav a{text-decoration:none}
.top nav a:hover{text-decoration:underline}
.top .get{padding:7px 12px 6px;border:1px solid var(--ink)}
.top .get:hover{background:var(--ink);color:#000;text-decoration:none}

.stage{position:relative;height:calc(100vh - 52px);height:calc(100svh - 52px);min-height:560px;overflow:hidden}
.stage canvas,.stage .still{position:absolute;top:0;left:0;width:100%;height:100%}
.stage canvas{display:block;outline:none;opacity:0;transition:opacity .8s;touch-action:pan-y;-webkit-tap-highlight-color:transparent;-webkit-user-select:none;user-select:none}
.stage.on canvas{opacity:1}
.stage .still{display:none;object-fit:contain;padding:9vh var(--m) 17vh 42%}
.lede{position:absolute;left:var(--m);bottom:clamp(18px,4.4vh,44px);max-width:calc(50vw - 2 * var(--m));pointer-events:none}
.stage h1{font-size:clamp(52px,min(8.6vw,13.4vh),160px);line-height:.94;letter-spacing:-.012em}
.cta{display:flex;flex-wrap:wrap;align-items:center;gap:12px 20px;margin:clamp(22px,3.4vh,36px) 0 0;pointer-events:auto}
.fig{position:absolute;top:10px;left:var(--m);margin:0;max-width:44vw;pointer-events:none}
.fig .touch,.fig .flat{display:none}
@media (hover:none){.fig .mouse{display:none}.fig .touch{display:inline}}
.read{position:absolute;top:10px;right:var(--m);margin:0;text-align:right}
.read>span{display:block}
.panel{position:absolute;right:var(--m);bottom:clamp(18px,4.4vh,44px);width:min(40em,48vw);text-align:right;pointer-events:none}
.panel button{pointer-events:auto}
.index{margin:0}
.index i{margin:0 .7em;font-style:normal;color:var(--dim)}
.index button,#speed{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.3em}
.index button[aria-pressed=true]{color:var(--accent)}
.note{margin:12px 0 0 auto;max-width:35em;min-height:2.9em;font-size:13.5px;line-height:1.45;color:var(--dim)}
.note .flat{display:none}
.flat canvas,.flat .read,.flat .index,.flat .note .on,.flat .fig .mouse,.flat .fig .touch{display:none}
.flat .still{display:block}
.flat .note .flat,.flat .fig .flat{display:inline}

.store{display:inline-block;padding:15px 22px 14px;background:var(--ink);color:#000;font:500 15px/1.2 var(--sans);text-decoration:none;border:1px solid var(--ink)}
a.store:hover{background:#000;color:var(--ink)}

.sec{margin-top:clamp(96px,11vw,164px);padding:0 var(--m)}
.num{margin:0;padding-top:13px;border-top:1px solid var(--line)}
.h{margin-top:clamp(26px,3.4vw,48px);max-width:15em;font-size:clamp(38px,5.6vw,88px);line-height:1;letter-spacing:-.01em}
.lead{margin:clamp(20px,2.4vw,32px) 0 0;max-width:33em;font-size:clamp(18px,1.5vw,21px);line-height:1.55}
.grid{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);margin-top:clamp(40px,5vw,76px)}
.card{padding:24px 0 0;border-top:1px solid var(--line)}
.card h3{font-size:clamp(28px,2.5vw,36px);line-height:1.05}
.card p{margin:12px 0 0;max-width:30em}
.card .req{margin-top:14px;font-size:14px;color:var(--dim)}

.diagram{grid-column:1/8;margin:0}
.diagram svg{display:block;width:100%;height:auto;overflow:visible}
.diagram line,.diagram path,.diagram circle,.diagram polygon,.diagram rect{fill:none;stroke:var(--ink);stroke-width:1;vector-effect:non-scaling-stroke}
.diagram .faint{stroke:var(--dim)}
.diagram .dash{stroke:var(--dim);stroke-dasharray:3 4}
.diagram .drawn{stroke:var(--accent);stroke-width:3}
.diagram .full{fill:var(--ink);stroke:none}
.diagram .lit{fill:var(--accent);stroke:none}
.diagram text{font:400 10.5px var(--mono);letter-spacing:.08em;text-transform:uppercase;fill:var(--dim)}
.steps{grid-column:9/13;align-self:center;margin:0;padding:0;list-style:none;counter-reset:step}
.steps li{display:grid;grid-template-columns:2.6em 1fr;align-items:baseline;padding:20px 0 22px;border-top:1px solid var(--line);font-size:clamp(18px,1.4vw,20px);line-height:1.45}
.steps li:last-child{border-bottom:1px solid var(--line)}
.steps b{font:italic 400 1.5em/1 var(--serif);color:var(--dim)}
.nots{grid-column:1/-1;display:grid;grid-template-columns:1fr 1fr;column-gap:calc(var(--gap)*2);margin-top:clamp(56px,6vw,96px)}
.nots>p{grid-column:1/-1;margin:0 0 18px}

.devices{position:relative;grid-column:1/-1;margin:0}
.devices canvas,.devices .still{display:block;width:100%;height:clamp(380px,46vw,700px)}
.devices canvas{opacity:0;transition:opacity .8s;touch-action:pan-y}
.devices.on canvas{opacity:1}
.devices .still{display:none;object-fit:contain}
.devices.flat canvas{display:none}
.devices.flat .still{display:block}
.trio{grid-column:1/-1;display:grid;grid-template-columns:repeat(3,minmax(0,1fr));column-gap:calc(var(--gap)*2);margin-top:clamp(40px,4.4vw,64px)}

.groups{grid-column:1/-1;display:grid;grid-template-columns:repeat(4,minmax(0,1fr));column-gap:calc(var(--gap)*1.6);row-gap:48px}
.group h3{display:flex;align-items:center;justify-content:space-between;padding:0 0 12px;border-bottom:1px solid var(--ink);font:400 12px/1.5 var(--mono);letter-spacing:.08em;text-transform:uppercase}
.dots{display:flex;gap:4px}
.dots i{width:7px;height:7px;border-radius:50%;background:var(--ink)}
.group ol{margin:0;padding:0;list-style:none}
.group li{padding:14px 0 15px;border-bottom:1px solid var(--line)}
.o-name{display:inline-block;font:400 25px/1.1 var(--serif)}
button.o-name{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.2em}
.o-cap{display:block;margin-top:4px;font-size:15px;line-height:1.4;color:var(--dim)}
.pro{margin-left:.5em;font:400 10.5px/1 var(--mono);letter-spacing:.08em;text-transform:uppercase;color:var(--accent)}

.install{grid-column:1/-1;display:grid;grid-template-columns:repeat(3,minmax(0,1fr));column-gap:calc(var(--gap)*2);margin:0;padding:0;list-style:none}
.install b{display:block;margin-bottom:18px;font:italic 400 clamp(54px,5vw,76px)/.8 var(--serif);color:var(--dim)}

.plans{grid-column:1/-1;display:grid;grid-template-columns:1fr 1fr;column-gap:calc(var(--gap)*2)}
.plan{padding:24px clamp(20px,2.4vw,36px) 30px;background:var(--card);border:1px solid var(--line)}
.plan.pro-plan{border-color:#3A3F55;border-top:2px solid var(--accent)}
.plan .price{margin-top:8px;font:400 clamp(38px,3.6vw,54px)/1 var(--serif)}
.plan ul{margin:22px 0 0;padding:0;list-style:none}
.plan li{position:relative;padding:11px 0 11px 22px;border-top:1px solid var(--line)}
.plan li::before{content:"";position:absolute;left:2px;top:1.15em;width:7px;height:7px;border-radius:50%;background:var(--dim)}
.plan.pro-plan li::before{background:var(--accent)}
.buy{grid-column:1/-1;display:flex;flex-wrap:wrap;align-items:center;gap:14px 26px;margin-top:clamp(28px,3vw,44px)}
.buy .cap{margin:0;max-width:40em}

.facts{display:flex;flex-wrap:wrap;gap:10px;margin:28px 0 0;padding:0;list-style:none}
.facts li{padding:8px 14px 7px;border:1px solid var(--line)}
.more{margin:26px 0 0}

.qa{border-top:1px solid var(--line)}
.qa:last-of-type{border-bottom:1px solid var(--line)}
.qa summary{display:grid;grid-template-columns:1fr auto;align-items:baseline;gap:20px;padding:20px 0 21px;list-style:none;cursor:pointer;font:400 clamp(23px,2vw,29px)/1.15 var(--serif)}
.qa summary::-webkit-details-marker{display:none}
.qa summary::after{content:"+";font:400 22px/1 var(--mono);color:var(--dim);transition:transform .2s}
.qa[open] summary::after{transform:rotate(45deg)}
.qa summary:hover{color:var(--accent)}
.qa p{margin:0;padding:0 0 26px;max-width:40em;font-size:17px}
.faq{grid-column:1/11}
.contact{margin:28px 0 0}
.contact a{white-space:nowrap}

.colophon{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));column-gap:var(--gap);row-gap:22px;margin-top:clamp(96px,11vw,164px);padding:14px var(--m) 44px;border-top:1px solid var(--line);color:var(--dim)}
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

@media (max-width:1180px){
.top .for{visibility:hidden}
.groups{grid-template-columns:repeat(2,minmax(0,1fr))}
.steps{grid-column:8/13}
}
@media (max-width:759px){
html{scroll-padding-top:56px}
.top{height:48px;gap:14px}
.top .for,.top .wide{display:none}
.top .name{flex:1}
.top nav{gap:12px}
.top .get{padding:6px 9px 5px}
.mono{font-size:11px}
.stage{display:flex;flex-direction:column;height:auto;min-height:0;overflow:visible}
.stage canvas,.stage .still{position:relative;height:min(62vh,126vw);height:min(62svh,126vw)}
.stage .still{padding:8% 6% 12%}
.lede{position:relative;left:auto;bottom:auto;max-width:none;margin:-.9em var(--m) 0}
.stage h1{font-size:clamp(46px,14.4vw,104px)}
.cta{margin-top:24px}
.fig{max-width:none}
.panel{display:contents}
.index,.read,.note{position:static;margin:0 var(--m);text-align:left;width:auto}
.index{order:3;margin-top:30px;line-height:2.1}
.read{order:4;margin-top:14px}
.note{order:5;margin-top:14px;max-width:none;min-height:4.35em}
.sec{margin-top:96px}
.grid>*,.page .text>div{grid-column:1/-1}
.steps{margin-top:40px}
.nots,.trio,.install,.plans{grid-template-columns:1fr;row-gap:34px}
.plans{row-gap:18px}
.devices canvas,.devices .still{height:min(94vw,520px)}
.groups{grid-template-columns:1fr;row-gap:40px}
.diagram text{font-size:17px}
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
<nav>${t.nav.map(([id, s]) => `<a class="wide" href="${home}#${id}">${s}</a>`).join('')}<a href="${home}#support">${t.support}</a><a class="wide" href="${home}privacy/">${t.privacy}</a><a href="${swap}" lang="${t.other}" aria-label="${t.otherName}">${t.otherShort}</a><a class="get" href="${t.store}">${t.getShort}</a></nav>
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
  // Les gestes, rangés par nombre de doigts.
  const groups = [1, 2, 3, 4].map(n => `<div class="group"><h3><span>${t.fingers(n)}</span><span class="dots" aria-hidden="true">${'<i></i>'.repeat(n)}</span></h3><ol>${t.gestures.filter(g => g[0] === n).map(([, name, cap, id]) => `<li>${id ? `<button type="button" class="o-name" data-gesture="${id}" title="${t.see}">${name}</button>` : `<span class="o-name">${name}</span>`}<span class="o-cap">${cap}</span></li>`).join('')}</ol></div>`).join('');
  const still = `<img class="still" src="${up}assets/duo-foldpad-${lang}.webp" width="1100" height="1031" loading="lazy" alt="${esc(t.stillAlt)}">`;
  const store = `<a class="store" href="${t.store}">${t.get}</a>`;
  const head2 = (n, title, lead) => `<p class="num mono dim">${n}</p><h2 class="h">${title}</h2>${lead ? `<p class="lead">${lead}</p>` : ''}`;
  return `${head(t, lang, up, '', preload)}${top(t, './', `../${t.other}/`)}
<main>
<section class="stage" id="demo" data-read="${t.read}" data-decimal="${t.decimal}">
<canvas id="scene" tabindex="0" role="img" aria-label="${esc(t.canvas)}"></canvas>
${still}
<p class="fig mono dim"><span class="mouse">${t.figMouse}</span><span class="touch">${t.figTouch}</span><span class="flat">${t.figFlat}</span></p>
<div class="lede">
<h1>${t.h1}</h1>
<p class="cta">${store}<span class="mono dim">${t.getNote}</span></p>
</div>
<div class="panel">
<p class="index mono" role="group" aria-label="${t.indexLabel}">${index}</p>
<p class="note"><span class="on">${t.noteOn}</span><span class="flat">${t.noteFlat}</span></p>
</div>
<p class="read mono"><span id="read" class="dim" aria-hidden="true">${t.read.replace('%x', '375').replace('%y', '238')}</span><button type="button" id="speed">${t.speed} <span>1${t.decimal}5×</span></button></p>
</section>

<section class="sec" id="principle">
${head2(t.s1, t.h1s, t.lead1)}
<div class="grid">
<figure class="diagram">${diagram(t)}<figcaption class="cap">${t.fig2}</figcaption></figure>
<ol class="steps">${t.steps.map((s, i) => `<li><b>${i + 1}</b><span>${s}</span></li>`).join('')}</ol>
<div class="nots"><p class="mono dim">${t.notTitle}</p>${t.not.map(([h, p]) => `<div class="card"><h3>${h}</h3><p>${p}</p></div>`).join('')}</div>
</div>
</section>

<section class="sec" id="devices">
${head2(t.s2, t.devicesTitle, t.devicesLead)}
<div class="grid">
<figure class="devices" id="pair">
<canvas id="devices-scene" role="img" aria-label="${esc(t.devicesCanvas)}"></canvas>
<img class="still" src="${up}assets/devices-${lang}.webp" width="1400" height="761" loading="lazy" alt="${esc(t.devicesAlt)}">
<figcaption class="cap">${t.fig3}</figcaption>
</figure>
<div class="trio">${t.devices.map(([h, p, r]) => `<div class="card"><h3>${h}</h3><p>${p}</p><p class="req">${r}</p></div>`).join('')}</div>
</div>
</section>

<section class="sec" id="gestures">
${head2(t.s3, t.gesturesTitle, t.gesturesLead)}
<div class="grid"><div class="groups">${groups}</div></div>
</section>

<section class="sec" id="install">
${head2(t.s4, t.installTitle)}
<div class="grid"><ol class="install">${t.install.map(([h, p], i) => `<li class="card"><b aria-hidden="true">${i + 1}</b><h3>${h}</h3><p>${p}</p></li>`).join('')}</ol></div>
</section>

<section class="sec" id="price">
${head2(t.s5, t.priceBig)}
<div class="grid">
<div class="plans">${t.plans.map(([name, price, items], i) => `<div class="plan${i ? ' pro-plan' : ''}"><p class="mono dim">${name}</p><p class="price">${price}</p><ul>${items.map(s => `<li>${s}</li>`).join('')}</ul></div>`).join('')}</div>
<div class="buy">${store}<p class="cap">${t.priceNote}</p></div>
</div>
</section>

<section class="sec" id="pages">
${head2(t.s6, t.pagesTitle, t.pagesText)}
<ul class="facts mono">${t.facts.map(s => `<li>${s}</li>`).join('')}</ul>
<p class="more"><a href="privacy/">${t.pagesLink}</a></p>
</section>

<section class="sec" id="support">
${head2(t.s7, t.faqTitle)}
<div class="grid"><div class="faq">
${t.faq.map(([q, a], i) => `<details class="qa"${i ? '' : ' open'}><summary>${q}</summary><p>${a}</p></details>`).join('')}
<p class="contact">${t.contact} <a href="mailto:${MAIL}">${MAIL}</a></p>
</div></div>
</section>
</main>
<noscript><style>.stage canvas,.stage .read,.stage .index,.stage .note .on,.stage .fig .mouse,.stage .fig .touch,.devices canvas{display:none}.stage .still,.devices .still{display:block}.stage .note .flat,.stage .fig .flat{display:inline}</style></noscript>
<script nomodule>document.getElementById('demo').classList.add('flat');document.getElementById('pair').classList.add('flat')</script>
<script type="module">
const demo = document.getElementById('demo'), pair = document.getElementById('pair'), words = demo.dataset;
const page = ${JSON.stringify(t.demo.page)}, hints = ${JSON.stringify(t.demo.hints)};
const gl = !!document.createElement('canvas').getContext('webgl2');
(async () => {
  try {
    if (!gl) throw new Error('WebGL 2');
    const { createDemo } = await import('${up}assets/demo.js');
    const wide = matchMedia('(min-width: 760px)'), calm = matchMedia('(prefers-reduced-motion: reduce)');
    const read = document.getElementById('read'), speed = document.getElementById('speed');
    const picks = [...document.querySelectorAll('[data-gesture]')];
    let shown = '';
    const scene = createDemo(document.getElementById('scene'), {
      page, hints,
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
// L'iPad et l'iPhone : chargés quand la section approche de l'écran.
(() => {
  if (!gl || !('IntersectionObserver' in window)) { pair.classList.add('flat'); return; }
  const seen = new IntersectionObserver(async entries => {
    if (!entries.some(e => e.isIntersecting)) return;
    seen.disconnect();
    try {
      const { createDevices } = await import('${up}assets/devices.js');
      const devices = createDevices(document.getElementById('devices-scene'), { page, hints });
      window.foldpadDevices = devices;
      devices.start();
      pair.classList.add('on');
    } catch (error) {
      pair.classList.add('flat');
    }
  }, { rootMargin: '600px 0px' });
  seen.observe(pair);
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

"""Le site de Fold Holo (accueil avec la démonstration, assistance, confidentialité), en français et en anglais.

python3 holofold/tools/site.py  ->  holofold/site/ en entier :
    index.html                      renvoie vers la langue du navigateur
    fr/, en/  index.html, privacy.html
    assets/                         la démonstration (three.js + site-src/demo.js), les cartes des astres réduites,
                                    le T-Rex de l'app, les caractères, les images
    icon.png

L'habillage est celui d'une notice d'instrument : fond noir, un blanc cassé, un gris, des filets, une seule couleur
(un lavande), trois caractères (Instrument Serif, Instrument Sans, JetBrains Mono). Ni dégradé,
ni ombre, ni coin arrondi.
Le site ne demande rien à l'extérieur : ni police, ni script, ni image venus d'ailleurs. Les liens sont relatifs.
La rubrique « Face data (TrueDepth camera) » reprend mot pour mot le texte cité à Apple (listing.py) : le texte des
pages de confidentialité ne se change pas ici sans changer aussi les notes de validation.
"""
import math
import os
import re
import shutil
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import FACE_POLICY  # noqa: E402

SITE = os.path.join(HERE, "..", "site")
SRC = os.path.join(HERE, "site-src")
APP = os.path.join(HERE, "..", "Holofold")
# L'adresse publique du site : elle ne sert qu'aux balises de partage. Si un domaine vient, c'est la seule ligne à changer.
URL = "https://fold-holo.netlify.app"
# L'app est-elle en vente ? Tant que non, le site dit « Bientôt sur l'App Store » et ne mène nulle part.
LIVE = False
STORE = "https://apps.apple.com/app/id6844555737"
# Le prix de Fold Holo Pro aux États-Unis (le prix de base de l'achat intégré).
PRICE = {"fr": "4,99 $", "en": "$4.99"}
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "20 décembre 2026", "en": "December 20, 2026"}

ICON = os.path.join(APP, "Assets.xcassets", "AppIcon.appiconset", "icon.png")
THREE = os.path.join(HERE, "..", "..", "clapet", "tools", "video", "render", "lib", "three.module.js")   # three.js r160, licence MIT
# Les caractères (licence OFL, fichiers et licences dans site-src/fonts) : ceux que les pages appellent, pas plus.
FONTS = ["instrument-serif-latin-400-normal.woff2", "instrument-serif-latin-400-italic.woff2", "instrument-sans-latin-400-normal.woff2",
         "instrument-sans-latin-500-normal.woff2", "jetbrains-mono-latin-400-normal.woff2",
         "OFL-InstrumentSerif.txt", "OFL-InstrumentSans.txt", "OFL-JetBrainsMono.txt"]
# Les cartes des astres de l'app (NASA / USGS, domaine public), réduites pour le site.
MAPS = {"terre": "astre-terre.jpg", "lune": "astre-lune.jpg", "jupiter": "astre-jupiter.jpg"}
# Les objets de l'app, dans l'ordre de sa galerie ; `True` : la démonstration du site sait le montrer.
OBJECTS = [("earth", True), ("holo", True), ("moon", False), ("saturn", True), ("jupiter", True), ("mars", False), ("trex", True),
           ("diplodocus", False), ("rocket", False), ("lighthouse", False), ("gyro", False), ("crystal", False), ("bonsai", False)]
# Ceux que l'index sous la démonstration propose, dans l'ordre.
DEMO = ["earth", "holo", "saturn", "jupiter", "trex"]

CSS = """
@font-face{font-family:"Instrument Serif";src:url(../assets/fonts/instrument-serif-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Serif";src:url(../assets/fonts/instrument-serif-latin-400-italic.woff2) format("woff2");font-weight:400;font-style:italic;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(../assets/fonts/instrument-sans-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
@font-face{font-family:"Instrument Sans";src:url(../assets/fonts/instrument-sans-latin-500-normal.woff2) format("woff2");font-weight:500;font-style:normal;font-display:swap}
@font-face{font-family:"JetBrains Mono";src:url(../assets/fonts/jetbrains-mono-latin-400-normal.woff2) format("woff2");font-weight:400;font-style:normal;font-display:swap}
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
.index button,#track{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.3em}
.index button[aria-pressed=true]{color:var(--accent)}
.note{margin:12px 0 0 auto;max-width:35em;min-height:2.9em;font-size:13px;line-height:1.45;color:var(--dim)}
.note .off,.note .flat{display:none}
.untracked .note .on{display:none}
.untracked .note .off{display:inline}
.flat canvas,.flat .read,.flat .index,.flat .note .on,.flat .note .off,.flat .fig .mouse,.flat .fig .touch{display:none}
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
.diagram line,.diagram path,.diagram circle,.diagram polygon{fill:none;stroke:var(--ink);stroke-width:1;vector-effect:non-scaling-stroke}
.diagram .faint{stroke:var(--dim)}
.diagram .dash{stroke:var(--dim);stroke-dasharray:3 4}
.diagram .drawn{stroke:var(--accent);stroke-width:3}
.diagram .full{fill:var(--ink);stroke:none}
.diagram text{font:400 10.5px var(--mono);letter-spacing:.08em;text-transform:uppercase;fill:var(--dim)}
.steps{grid-column:9/13;margin:0;padding:0;list-style:none}
.steps li{display:grid;grid-template-columns:1.9em 1fr;padding:18px 0 22px;border-top:1px solid var(--line);font:400 clamp(23px,2.1vw,31px)/1.14 var(--serif)}
.steps li:last-child{border-bottom:1px solid var(--line)}
.steps b{font-weight:400;font-style:italic;color:var(--dim)}

.o-title{grid-column:1/10;font-size:clamp(38px,6.2vw,96px);line-height:.98;letter-spacing:-.01em}
.o-list{grid-column:1/13;display:grid;grid-template-columns:1fr 1fr;grid-template-rows:repeat(7,auto);grid-auto-flow:column;column-gap:calc(var(--gap)*3);margin:clamp(34px,4.4vw,64px) 0 0;padding:0;list-style:none;border-top:1px solid var(--line)}
.o-list li{display:grid;grid-template-columns:2.7em auto 1fr auto;align-items:baseline;column-gap:14px;padding:12px 0 13px;border-bottom:1px solid var(--line)}
.o-list li:nth-child(8){border-top:0}
.o-name{font:400 27px/1.1 var(--serif)}
button.o-name{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:.2em}
.o-cap{font-size:14.5px;line-height:1.35;color:var(--dim)}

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
"""

# La mise en route de la démonstration. Sans WebGL 2 (ou si le script ne se charge pas), la page montre une image.
SCRIPT = """
const demo = document.getElementById('demo'), words = demo.dataset;
(async () => {
  try {
    if (!document.createElement('canvas').getContext('webgl2')) throw new Error('WebGL 2');
    const { createDemo } = await import('../assets/demo.js');
    const wide = matchMedia('(min-width: 760px)'), calm = matchMedia('(prefers-reduced-motion: reduce)');
    const read = document.getElementById('read'), track = document.getElementById('track');
    const two = n => String(Math.abs(n)).padStart(2, '0');
    let shown = '';
    const scene = createDemo(document.getElementById('scene'), {
      assets: '../assets/',
      // Où le téléphone doit tenir dans l'image : à droite du titre sur un grand écran, toute la largeur sur un petit.
      region: () => wide.matches ? [0.41, 0.075, 0.985, 0.845] : [0.03, 0.06, 0.97, 0.86],
      onView(turn, rise) {
        const t = Math.round(turn * 180 / Math.PI), text = words.read.replace('%t', (t < 0 ? '\\u2212' : '+') + two(t)).replace('%h', two(Math.round(rise * 180 / Math.PI)));
        if (text !== shown) read.textContent = shown = text;
      },
    });
    window.foldholo = scene;
    const picks = [...document.querySelectorAll('[data-object]')];
    picks.forEach(pick => pick.addEventListener('click', () => {
      picks.forEach(other => other.setAttribute('aria-pressed', String(other.dataset.object === pick.dataset.object)));
      scene.show(pick.dataset.object);
      if (!pick.closest('#demo')) document.documentElement.scrollTo({ top: 0, behavior: calm.matches ? 'auto' : 'smooth' });
    }));
    track.addEventListener('click', () => {
      const on = track.getAttribute('aria-pressed') !== 'true';
      track.setAttribute('aria-pressed', String(on));
      track.querySelector('span').textContent = on ? words.on : words.off;
      scene.setTracking(on);
      demo.classList.toggle('untracked', !on);
    });
    scene.start();
    await scene.show('earth');
    demo.classList.add('on');
  } catch (error) {
    demo.classList.add('flat');
  }
})();
"""

FACE_FR = (
    "Sur les appareils dotés d'une caméra TrueDepth, Fold Holo utilise le suivi du visage d'ARKit (Apple) dans deux buts. "
    "D'abord, savoir où sont vos yeux devant l'écran, afin de redessiner l'objet 3D depuis votre point de vue : l'app lit "
    "la position de votre tête et de vos deux yeux, image par image, et si la pièce est trop sombre pour le suivi. Ensuite, "
    "dans le Miroir holographique, faire qu'un buste dessiné vous imite : l'app lit huit valeurs d'expression (bouche "
    "ouverte, sourire, chaque œil fermé, sourcils levés ou froncés). Elle n'utilise pas de carte de votre visage, et elle "
    "ne peut pas vous identifier. Ces valeurs sont utilisées à l'instant, sur votre appareil, puis oubliées : elles ne sont "
    "jamais enregistrées, jamais envoyées hors de l'appareil, jamais partagées avec nous ni avec un tiers, et jamais "
    "utilisées pour de la publicité, des statistiques ou du profilage. Rien n'est conservé : il n'y a donc rien à supprimer."
)

T = {
    "fr": dict(
        other="en", other_name="English", privacy="Confidentialité", support="Assistance",
        title="Fold Holo — comme un hologramme, pour l'iPhone Duo",
        desc="Fold Holo fait tenir un objet 3D debout dans le coin de l'iPhone Duo plié à angle droit, comme un hologramme : la Terre, un robot, un T-Rex ou vos propres modèles.",
        faq_h="Assistance",
        faq=[("Sur quels appareils Fold Holo fonctionne-t-il ?", "Sur l'iPhone Duo. L'effet a besoin d'un écran plié à angle droit ; sur un iPhone qui ne se plie pas, l'app affiche seulement un message."),
             ("L'app me demande de plier le téléphone.", "Ouvrez l'iPhone Duo, pliez-le à peu près à angle droit, puis posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous. Si l'app dit « Tournez le téléphone », le pli est à la verticale : tournez l'appareil d'un quart de tour."),
             ("L'illusion n'est pas convaincante.", "Fermez un œil : c'est ce qui change tout. Dans les réglages, choisissez l'œil qui reste ouvert. Baissez la lumière de la pièce, montez la luminosité, et regardez seul : l'image n'est juste que pour une personne à la fois."),
             ("L'objet se casse au niveau du pli, ou n'a pas la bonne taille.", "Ouvrez les réglages (la roue dentée), puis « Régler le pli et la taille réelle ». Suivez les trois repères : les rails doivent rester droits en passant le pli, le mât doit paraître vertical, la barre doit mesurer 5 cm."),
             ("La vue part du mauvais côté quand je bouge.", "Dans « Régler le pli et la taille réelle », ouvrez « La vue part du mauvais côté ? » et inversez l'axe concerné."),
             ("Où sont les commandes ?", "En bas de la moitié posée. À gauche : la pause et le recentrage. Au centre : le choix de l'objet. À droite : la taille, les réglages et le bouton « … »."),
             ("Comment importer un modèle 3D ?", "Avec Fold Holo Pro : touchez « Importer » dans la liste des objets et choisissez un fichier USDZ dans Fichiers. Le modèle reste sur votre appareil."),
             ("Comment retrouver mon achat ?", "Ouvrez la carte Fold Holo Pro (réglages, ou un objet marqué d'un cadenas), puis touchez « Restaurer mes achats »."),
             ("Puis-je me passer de la caméra ?", "Oui. Coupez « Suivi du visage » dans les réglages : la caméra est éteinte et la vue reste fixe. Si vous refusez l'accès à la caméra, la vue suit l'inclinaison de l'appareil.")],
        contact="Une question, un problème ? Écrivez-nous :",
        p_title="Confidentialité", p_updated="Dernière mise à jour :",
        p=[("Données du visage (caméra TrueDepth)", FACE_FR),
           ("La caméra", "Quand le suivi du visage d'ARKit n'est pas disponible, Fold Holo utilise la caméra avant et Vision (Apple) de la même façon : chaque image est analysée sur votre appareil pour trouver vos yeux et, dans le Miroir holographique, les contours de votre visage (yeux, bouche, sourcils), puis oubliée. La caméra avant voit aussi votre main, pour les gestes sans toucher l'écran : chaque image est analysée sur votre appareil pour y trouver les articulations de la main, puis oubliée. Aucune photo ni vidéo n'est enregistrée ou envoyée. La caméra n'est allumée que pendant que l'objet est affiché : elle est éteinte sur l'accueil, sur les consignes et quand l'app passe en arrière-plan. Vous pouvez refuser l'accès à la caméra, ou couper le suivi du visage et les gestes de la main dans les réglages de l'app : elle continue de fonctionner, avec une vue fixe ou en suivant l'inclinaison de l'appareil."),
           ("En bref", "Fold Holo n'a pas de compte et ne collecte aucune donnée. L'app ne contient ni publicité ni outil de statistiques, et ne se connecte à aucun serveur qui nous appartienne."),
           ("Ce qui reste sur votre appareil", "Vos réglages, le réglage du pli et le modèle 3D que vous importez sont enregistrés sur votre appareil uniquement. Ils disparaissent si vous supprimez l'app."),
           ("Achat", "L'achat Fold Holo Pro est traité par Apple (App Store). Nous ne recevons ni votre nom ni vos moyens de paiement."),
           ("Réseau", "L'app fonctionne hors ligne. Elle n'utilise Internet que pour l'achat Fold Holo Pro et sa restauration, auprès de l'App Store."),
           ("Enfants", "L'app ne demande aucune information personnelle. Elle contient un achat intégré, soumis aux réglages de contrôle parental de l'appareil."),
           ("Contact", "Pour toute question sur cette page :")],
    ),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="Fold Holo — like a hologram, for iPhone Duo",
        desc="Fold Holo makes a 3D object stand in the corner of an iPhone Duo folded at a right angle, like a hologram: the Earth, a robot, a T-Rex or your own models.",
        faq_h="Support",
        faq=[("Which devices does Fold Holo work on?", "iPhone Duo. The effect needs a screen folded at a right angle; on an iPhone that does not fold, the app only shows a message."),
             ("The app asks me to fold the phone.", "Open your iPhone Duo, fold it at roughly a right angle, then set it down like a tiny laptop: one half flat on the table, the other raised, facing you. If the app says “Turn your phone”, the fold is vertical: turn the device a quarter turn."),
             ("The illusion is not convincing.", "Close one eye: that changes everything. In the settings, pick the eye that stays open. Dim the room, turn the brightness up, and watch alone: the picture is only right for one person at a time."),
             ("The object breaks at the fold, or is the wrong size.", "Open the settings (the gear), then “Adjust the fold and the true size”. Follow the three guides: the rails must stay straight across the fold, the pole must look upright, the bar must measure 5 cm."),
             ("The view moves the wrong way when I move.", "In “Adjust the fold and the true size”, open “Does the view move the wrong way?” and flip the axis concerned."),
             ("Where are the controls?", "At the bottom of the flat half. On the left: pause and recentre. In the middle: the choice of object. On the right: size, settings and the “…” button."),
             ("How do I import a 3D model?", "With Fold Holo Pro: tap “Import” in the list of objects and pick a USDZ file in Files. The model stays on your device."),
             ("How do I restore my purchase?", "Open the Fold Holo Pro card (settings, or any object marked with a padlock), then tap “Restore purchases”."),
             ("Can I do without the camera?", "Yes. Switch “Face tracking” off in the settings: the camera is off and the view stays fixed. If you refuse camera access, the view follows the tilt of the device.")],
        contact="A question, a problem? Write to us:",
        p_title="Privacy", p_updated="Last updated:",
        p=[("Face data (TrueDepth camera)", FACE_POLICY),
           ("The camera", "Where ARKit face tracking is not available, Fold Holo uses the front camera and Apple's Vision framework in the same way: each image is analysed on your device to find your eyes and, in the Holo mirror, the outlines of your face (eyes, mouth, eyebrows), then discarded. The front camera also sees your hand, for gestures made without touching the screen: each image is analysed on your device to find the joints of the hand, then discarded. No photo and no video is ever recorded or sent. The camera is on only while the object is displayed: it is off on the welcome screens, on the instruction screens and when the app goes to the background. You can refuse camera access, or switch face tracking and hand gestures off in the app's settings: the app keeps working, with a fixed view or by following the tilt of the device."),
           ("In short", "Fold Holo has no account and collects no data. The app contains no ads and no analytics, and connects to no server of ours."),
           ("What stays on your device", "Your settings, the fold calibration and the 3D model you import are saved on your device only. They are gone if you delete the app."),
           ("Purchase", "The Fold Holo Pro purchase is handled by Apple (App Store). We receive neither your name nor your payment details."),
           ("Network", "The app works offline. It only uses the Internet for the Fold Holo Pro purchase and its restoration, with the App Store."),
           ("Children", "The app asks for no personal information. It contains one in-app purchase, subject to the device's parental controls."),
           ("Contact", "For any question about this page:")],
    ),
}

# Les textes de l'accueil. Honnêteté : c'est un effet de perspective suivi par la caméra avant, pas un hologramme ni
# du relief sans lunettes ; les deux yeux reçoivent la même image ; l'effet est le plus net avec un œil fermé.
T["fr"].update(
    made_for="Pour iPhone Duo", short="EN",
    h1='Comme un<br class="w"> <em>hologramme</em>,<br class="w"> dans le pli<br class="w"> de votre écran.',
    demo_label="Démonstration : un iPhone Duo plié à angle droit, un objet debout dans le coin de son écran. Les flèches du clavier déplacent le point de vue.",
    fig_mouse="Fig. 1 — Déplacez la souris : vous tournez autour du téléphone", fig_touch="Fig. 1 — Glissez : le téléphone tourne",
    fig_flat="Fig. 1 — L'app sur un iPhone Duo",
    read="Tour %t° · Hauteur %h°", track="Suivi du visage :", on="allumé", off="coupé",
    index_label="Objet montré",
    note_on="Simulation. Sur l'iPhone Duo, la caméra avant suit vos yeux ; ici, c'est vous qui déplacez le point de vue.",
    note_off="Suivi coupé. L'image reste collée à l'écran : l'objet s'aplatit dès que l'on bouge.",
    note_flat="Image de l'app. La démonstration animée demande WebGL.",
    still_alt="Un iPhone Duo plié à angle droit : la Terre et la Lune semblent tenir debout dans le coin de l'écran.",
    sections=["L'effet", "Le principe", "Les objets", "Le prix", "La caméra", "Assistance"],
    effect="Pliez l'iPhone Duo à angle droit et posez-le comme un petit ordinateur. La Terre se tient <em>debout</em> dans le coin de l'écran. Penchez-vous à droite : vous voyez son côté droit, et le décor défile derrière elle.",
    soon="Bientôt sur l'App Store", get="Télécharger sur l'App Store", store_note="Gratuite · pour l'iPhone Duo",
    not_h="Ce que ce n'est pas",
    not_p=["Ce n'est pas un écran holographique. Rien n'est projeté dans l'air, et l'écran n'affiche pas de relief : vos deux yeux reçoivent la même image.",
           "L'illusion tient à la perspective, recalculée d'après la position de vos yeux. Elle ne vaut que pour une personne à la fois. Elle est plus forte avec un œil fermé."],
    plate="Pl. 1 — L'app sur un iPhone Duo. Image de synthèse.",
    steps=["Le téléphone est plié à angle droit : une moitié à plat, l'autre debout.",
           "La caméra avant repère vos yeux, image après image.",
           "Les deux moitiés d'écran dessinent l'objet tel qu'on le verrait de là."],
    diagram=dict(eye="Œil", camera="Caméra avant", raised="Moitié relevée", drawn="Image dessinée", fold="Pli", flat="Moitié à plat",
                 table="Table", sight="Lignes de visée", thing="Objet", backdrop="Décor, derrière la vitre",
                 title="Schéma de profil : l'œil, les deux moitiés de l'écran, l'objet calculé sur le pli et son décor derrière la vitre."),
    diagram_cap="Fig. 2 — Vue de profil. L'objet n'existe pas : il est calculé, son milieu sur le pli. En lavande, ce que l'écran dessine pour qu'il paraisse à sa place. Le décor à points est calculé lui aussi, plus loin derrière la vitre : c'est lui qui défile quand vous bougez.",
    objects_h="Treize objets, <em>et les vôtres</em>.",
    objects=dict(earth=("Terre", "avec la Lune en orbite"), holo=("Hologramme", "un petit robot bleu, projeté par un socle"), moon=("Lune", "ses mers et ses cratères"),
                 saturn=("Saturne", "ses anneaux, deux lunes"), jupiter=("Jupiter", "ses bandes, quatre lunes"), mars=("Mars", "Phobos et Deimos autour"),
                 trex=("T-Rex", "animé ; il rugit"), diplodocus=("Diplodocus", "animé, lui aussi"), rocket=("Fusée", "sa flamme allumée"),
                 lighthouse=("Phare", "son faisceau tourne"), gyro=("Astrolabe", "des anneaux autour d'un globe"), crystal=("Cristaux", "plantés sur un rocher"),
                 bonsai=("Bonsaï", "des lucioles autour")),
    own=("Votre modèle", "un fichier USDZ, importé depuis Fichiers"), free_tag="Offert", pro_tag="Pro", see="Voir ↑",
    price="Gratuite. La Terre est offerte. Tout le reste : {price}, <em>une seule fois</em>.",
    price_list=["Fold Holo Pro : les treize objets et l'import de vos modèles USDZ", "Pas d'abonnement", "Pas de publicité, pas de compte", "Prix des États-Unis ; il varie selon le pays"],
    camera_h="Rien ne sort de <em>l'appareil</em>.",
    camera_p="Les images de la caméra sont analysées sur place, puis oubliées. Aucune photo, aucune vidéo, aucune donnée collectée.",
    camera_more="Lire la page de confidentialité",
    colophon=[["Fold Holo", "© 2026"], ["Cartes des astres : NASA, USGS (domaine public)", "Dinosaures : Quaternius (CC0)"],
              ["Caractères : Instrument Serif, Instrument Sans, JetBrains Mono (OFL)", "3D : three.js (MIT)"]],
)
T["en"].update(
    made_for="For iPhone Duo", short="FR",
    h1='Like a <em>hologram</em>,<br class="w"> in the fold<br class="w"> of your screen.',
    demo_label="Demo: an iPhone Duo folded at a right angle, with an object standing in the corner of its screen. The arrow keys move the viewpoint.",
    fig_mouse="Fig. 1 — Move the mouse: you look around the phone", fig_touch="Fig. 1 — Drag: the phone turns",
    fig_flat="Fig. 1 — The app on an iPhone Duo",
    read="Turn %t° · Elevation %h°", track="Face tracking:", on="on", off="off",
    index_label="Object on show",
    note_on="A simulation. On iPhone Duo, the front camera follows your eyes; here, you move the viewpoint yourself.",
    note_off="Tracking off. The picture stays stuck to the screen: the object flattens as soon as you move.",
    note_flat="A picture of the app. The animated demo needs WebGL.",
    still_alt="An iPhone Duo folded at a right angle: the Earth and the Moon seem to stand in the corner of the screen.",
    sections=["The effect", "The principle", "The objects", "The price", "The camera", "Support"],
    effect="Fold your iPhone Duo at a right angle and set it down like a tiny laptop. The Earth stands <em>upright</em> in the corner of the screen. Lean to the right: you see its right side, and the backdrop slides behind it.",
    soon="Coming soon to the App Store", get="Download on the App Store", store_note="Free · for iPhone Duo",
    not_h="What it is not",
    not_p=["It is not a holographic display. Nothing is projected into the air, and the screen shows no depth: both of your eyes receive the same picture.",
           "The illusion rests on perspective, recomputed from the position of your eyes. It holds for one person at a time. It is stronger with one eye closed."],
    plate="Pl. 1 — The app on an iPhone Duo. Computer-generated image.",
    steps=["The phone is folded at a right angle: one half flat, the other upright.",
           "The front camera finds your eyes, frame after frame.",
           "The two halves of the screen draw the object as it would be seen from there."],
    diagram=dict(eye="Eye", camera="Front camera", raised="Raised half", drawn="Drawn image", fold="Fold", flat="Flat half",
                 table="Table", sight="Lines of sight", thing="Object", backdrop="Backdrop, behind the glass",
                 title="Side-view diagram: the eye, the two halves of the screen, the computed object on the fold and its backdrop behind the glass."),
    diagram_cap="Fig. 2 — Side view. The object does not exist: it is computed, its middle on the fold. In lavender, what the screen draws so that it appears in its place. The dotted backdrop is computed too, further behind the glass: it is what slides when you move.",
    objects_h="Thirteen objects, <em>plus your own</em>.",
    objects=dict(earth=("Earth", "with the Moon in orbit"), holo=("Hologram", "a little blue robot, cast by a projector base"), moon=("Moon", "its seas and craters"),
                 saturn=("Saturn", "its rings, two moons"), jupiter=("Jupiter", "its bands, four moons"), mars=("Mars", "Phobos and Deimos around it"),
                 trex=("T-Rex", "animated; it roars"), diplodocus=("Diplodocus", "animated too"), rocket=("Rocket", "its flame lit"),
                 lighthouse=("Lighthouse", "its beam turns"), gyro=("Astrolabe", "rings around a globe"), crystal=("Crystals", "set on a rock"),
                 bonsai=("Bonsai", "fireflies around it")),
    own=("Your own model", "a USDZ file, imported from Files"), free_tag="Free", pro_tag="Pro", see="See ↑",
    price="Free. The Earth is included. Everything else: {price}, <em>once</em>.",
    price_list=["Fold Holo Pro: all thirteen objects, and import of your own USDZ models", "No subscription", "No ads, no account", "US price; it varies by country"],
    camera_h="Nothing leaves <em>the device</em>.",
    camera_p="Camera images are analysed on the spot, then forgotten. No photo, no video, no data collected.",
    camera_more="Read the privacy page",
    colophon=[["Fold Holo", "© 2026"], ["Planet maps: NASA, USGS (public domain)", "Dinosaurs: Quaternius (CC0)"],
              ["Typefaces: Instrument Serif, Instrument Sans, JetBrains Mono (OFL)", "3D: three.js (MIT)"]],
)


def page(lang, title, desc, body, here, head=""):
    t = T[lang]
    other = f"../{t['other']}/{here}"
    links = (f'<a href="./#support">{t["support"]}</a><a href="privacy.html">{t["privacy"]}</a>'
             f'<a href="{other}" lang="{t["other"]}" aria-label="{t["other_name"]}">{t["short"]}</a>')
    colophon = "".join("<p>" + "".join(f"<span>{line}</span>" for line in block) + "</p>" for block in t["colophon"])
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<meta name="theme-color" content="#000000">
<meta name="color-scheme" content="dark">
<link rel="canonical" href="{URL}/{lang}/{here}">
<link rel="alternate" hreflang="{lang}" href="{URL}/{lang}/{here}">
<link rel="alternate" hreflang="{t['other']}" href="{URL}/{t['other']}/{here}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Fold Holo">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{URL}/{lang}/{here}">
<meta property="og:image" content="{URL}/assets/partage.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="../assets/icon-192.png">
<link rel="apple-touch-icon" href="../assets/icon-192.png">
<link rel="preload" href="../assets/fonts/instrument-serif-latin-400-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="../assets/fonts/jetbrains-mono-latin-400-normal.woff2" as="font" type="font/woff2" crossorigin>
{head}<style>{CSS}</style>
</head>
<body>
<header class="top mono">
<a class="name" href="./">Fold Holo</a>
<span class="for dim">{t['made_for']}</span>
<nav>{links}</nav>
</header>
{body}
<footer class="colophon mono">
{colophon}
<p>{links.replace('<a ', '<span><a class="mono-link" ').replace('</a>', '</a></span>').replace(f'>{t["short"]}<', f'>{t["other_name"]}<')}<span><a href="mailto:{MAIL}">{MAIL}</a></span></p>
</footer>
</body>
</html>
"""


def french(html):
    """Les espaces insécables de la typographie française, pour qu'aucune ligne ne commence par un deux-points."""
    return re.sub(r" ([:;?!»$])", "\u00a0\\1", html).replace("« ", "«\u00a0")


def store(lang):
    """Le bouton vers l'App Store : un rectangle au filet. Tant que l'app n'est pas en vente, une simple annonce."""
    t = T[lang]
    return f'<a class="store mono" href="{STORE}">{t["get"]}</a>' if LIVE else f'<span class="store mono">{t["soon"]}</span>'


def diagram(lang):
    """Le schéma du principe, vu de profil et calculé : l'œil, le téléphone en équerre, l'objet, son décor, et ce que
    l'écran dessine.

    Les proportions sont celles de l'app : l'objet a son milieu sur le pli ; son décor (un sol, un mur) est reculé
    derrière la vitre, juste assez pour que, de l'œil à 50° au-dessus de l'horizon, l'arête du décor se dessine sur
    le pli. Seule la distance de l'œil est raccourcie pour tenir dans la planche.
    """
    w = T[lang]["diagram"]
    half = 210.0                                    # une moitié d'écran : 78,75 mm
    fx, fy = 300.0, 366.0                           # le pli
    rise = math.radians(50)
    ex, ey = fx + 420 * math.cos(rise), fy - 420 * math.sin(rise)
    r = half * 0.30                                 # l'objet : un astre, son milieu sur le pli
    waist = half * 0.45
    bx, by = fx - waist / math.tan(rise), fy + waist        # l'arête du décor : le pied de son mur
    # Les deux lignes de visée qui frôlent l'objet : l'une traverse la moitié relevée, l'autre la moitié à plat.
    middle, away = math.atan2(fy - ey, fx - ex), math.hypot(fx - ex, fy - ey)
    spread, reach = math.asin(r / away), math.sqrt(away * away - r * r)
    low, high = middle - spread, middle + spread            # en repère d'écran (y vers le bas) : `high` est la plus rasante
    floor_x = ex + (fy - ey) / math.tan(low)
    wall_y = ey + (fx - ex) * math.tan(high)
    touch = lambda a: (ex + reach * math.cos(a), ey + reach * math.sin(a))  # noqa: E731
    (lx, ly), (hx, hy) = touch(low), touch(high)
    # Ce que l'on voit du décor à travers les deux moitiés : jusqu'où montent son mur et s'avance son sol.
    top = (fy - half) + (bx - fx) * (fy - half - ey) / (fx - ex)
    front = (fx + half) + (by - fy) * (fx + half - ex) / (fy - ey)
    pitch = half / (0.07875 / (0.1108 / 22))
    dots = "".join(f'<circle class="full" cx="{bx + 6:.1f}" cy="{by - (k + 0.5) * pitch:.1f}" r="1.2"/>' for k in range(1, int((by - top) / pitch)))
    dots += "".join(f'<circle class="full" cx="{bx + (k + 0.5) * pitch:.1f}" cy="{by - 6:.1f}" r="1.2"/>' for k in range(1, int((front - bx) / pitch)))
    lens_y, edge_y = fy - half + 28, fy - half + 6
    px, py = ex + 6.5 * math.cos(middle), ey + 6.5 * math.sin(middle)
    sight_y = fy - 50.0
    sight_x = ex + (sight_y - ey) / math.tan(low)
    left = bx - 14
    ox, oy = fx + r * math.cos(math.radians(38)), fy + r * math.sin(math.radians(38))
    return f"""<svg viewBox="0 0 640 512" role="img" aria-label="{w['title']}">
<line class="faint" x1="{fx + half + 8}" y1="{fy + 7.5}" x2="632" y2="{fy + 7.5}"/>
<line class="dash" x1="{bx:.1f}" y1="{top:.1f}" x2="{bx:.1f}" y2="{by:.1f}"/>
<line class="dash" x1="{bx:.1f}" y1="{by:.1f}" x2="{front:.1f}" y2="{by:.1f}"/>
{dots}
<polygon points="{fx},{fy - half} {fx},{fy} {fx + half},{fy} {fx + half},{fy + 7} {fx - 7},{fy + 7} {fx - 7},{fy - half}"/>
<circle cx="{fx}" cy="{fy}" r="{r:.1f}" stroke-dasharray="2 4"/>
<line x1="{ex:.1f}" y1="{ey:.1f}" x2="{fx}" y2="{fy}"/>
<line x1="{ex:.1f}" y1="{ey:.1f}" x2="{floor_x:.1f}" y2="{fy}"/>
<line x1="{ex:.1f}" y1="{ey:.1f}" x2="{fx}" y2="{wall_y:.1f}"/>
<line class="dash" x1="{fx}" y1="{fy}" x2="{bx:.1f}" y2="{by:.1f}"/>
<line class="dash" x1="{floor_x:.1f}" y1="{fy}" x2="{lx:.1f}" y2="{ly:.1f}"/>
<line class="dash" x1="{fx}" y1="{wall_y:.1f}" x2="{hx:.1f}" y2="{hy:.1f}"/>
<line class="drawn" x1="{fx}" y1="{wall_y:.1f}" x2="{fx}" y2="{fy}"/>
<line class="drawn" x1="{fx}" y1="{fy}" x2="{floor_x:.1f}" y2="{fy}"/>
<line class="dash" x1="{fx + 4}" y1="{lens_y}" x2="{ex - 12:.1f}" y2="{ey + 3:.1f}"/>
<circle cx="{fx}" cy="{lens_y}" r="3.5" style="fill:#000"/>
<circle cx="{ex:.1f}" cy="{ey:.1f}" r="11" style="fill:#000"/>
<circle class="full" cx="{px:.1f}" cy="{py:.1f}" r="3.2"/>
<line class="faint" x1="{left + 4:.1f}" y1="{lens_y}" x2="{fx - 7}" y2="{lens_y}"/>
<line class="faint" x1="{left + 4:.1f}" y1="{edge_y}" x2="{fx - 7}" y2="{edge_y}"/>
<line class="faint" x1="{left + 4:.1f}" y1="{(wall_y + fy) / 2:.1f}" x2="{fx - 2}" y2="{(wall_y + fy) / 2:.1f}"/>
<line class="faint" x1="{left + 4:.1f}" y1="{fy + 3.5}" x2="{fx - 7}" y2="{fy + 3.5}"/>
<line class="faint" x1="{fx + 158}" y1="{fy + 7}" x2="{fx + 158}" y2="{fy + 24}"/>
<line class="faint" x1="{sight_x + 4:.1f}" y1="{sight_y}" x2="{sight_x + 22:.1f}" y2="{sight_y}"/>
<line class="faint" x1="{ox:.1f}" y1="{oy:.1f}" x2="{ox + 14:.1f}" y2="{oy + 17:.1f}"/>
<line class="faint" x1="{bx + 30:.1f}" y1="{by}" x2="{bx + 30:.1f}" y2="{by + 16}"/>
<text x="{left:.1f}" y="{edge_y + 4}" text-anchor="end">{w['raised']}</text>
<text x="{left:.1f}" y="{lens_y + 4}" text-anchor="end">{w['camera']}</text>
<text x="{left:.1f}" y="{(wall_y + fy) / 2 + 4:.1f}" text-anchor="end">{w['drawn']}</text>
<text x="{left:.1f}" y="{fy + 7.5}" text-anchor="end">{w['fold']} · 90°</text>
<text x="{fx + 158}" y="{fy + 40}" text-anchor="middle">{w['flat']}</text>
<text x="632" y="{fy + 40}" text-anchor="end">{w['table']}</text>
<text x="{sight_x + 28:.1f}" y="{sight_y + 4}">{w['sight']}</text>
<text x="{ex:.1f}" y="{ey - 20:.1f}" text-anchor="middle">{w['eye']}</text>
<text x="{ox + 18:.1f}" y="{oy + 27:.1f}">{w['thing']}</text>
<text x="{bx + 24:.1f}" y="{by + 32}">{w['backdrop']}</text>
</svg>"""


def home(lang):
    t = T[lang]
    index = "<i>·</i>".join(f'<button type="button" data-object="{k}" aria-pressed="{str(i == 0).lower()}">{t["objects"][k][0]}</button>' for i, k in enumerate(DEMO))
    num = lambda i: f'<p class="num mono dim">{i + 1:02d} — {t["sections"][i]}</p>'  # noqa: E731
    steps = "".join(f"<li><b>{i + 1}</b><span>{text}</span></li>" for i, text in enumerate(t["steps"]))

    def row(i, name, caption, tag, key=None):
        label = f'<button type="button" class="o-name" data-object="{key}" title="{t["see"]}">{name}</button>' if key else f'<span class="o-name">{name}</span>'
        return f'<li><span class="mono dim">{i:02d}</span>{label}<span class="o-cap">{caption}</span><span class="mono{"" if tag == t["free_tag"] else " dim"}">{tag}</span></li>'
    rows = "".join(row(i + 1, *t["objects"][k], t["free_tag"] if i == 0 else t["pro_tag"], k if shown else None) for i, (k, shown) in enumerate(OBJECTS))
    rows += row(len(OBJECTS) + 1, *t["own"], t["pro_tag"])
    faq = "".join(f'<div class="qa"><h3>{q}</h3><p>{a}</p></div>' for q, a in t["faq"])
    content = f"""<main>
<section class="stage" id="demo" data-read="{t['read']}" data-on="{t['on']}" data-off="{t['off']}">
<canvas id="scene" tabindex="0" role="img" aria-label="{t['demo_label']}"></canvas>
<img class="still" src="../assets/duo-terre.webp" width="1100" height="1031" loading="lazy" alt="{t['still_alt']}">
<p class="fig mono dim"><span class="mouse">{t['fig_mouse']}</span><span class="touch">{t['fig_touch']}</span><span class="flat">{t['fig_flat']}</span></p>
<h1>{t['h1']}</h1>
<div class="panel">
<p class="index mono" role="group" aria-label="{t['index_label']}">{index}</p>
<p class="note"><span class="on">{t['note_on']}</span><span class="off">{t['note_off']}</span><span class="flat">{t['note_flat']}</span></p>
</div>
<p class="read mono"><span id="read" class="dim" aria-hidden="true">{t['read'].replace('%t', '+00').replace('%h', '50')}</span><button type="button" id="track" aria-pressed="true">{t['track']} <span>{t['on']}</span></button></p>
</section>

<section class="sec" id="effect">
{num(0)}
<div class="grid">
<p class="big e-big">{t['effect']}</p>
<div class="e-left">
{store(lang)}
<p class="mono dim">{t['store_note']}</p>
<figure class="plate"><img src="../assets/duo-terre.webp" width="1100" height="1031" loading="lazy" alt="{t['still_alt']}"><figcaption class="mono dim">{t['plate']}</figcaption></figure>
</div>
<div class="e-not"><h2>{t['not_h']}</h2>{''.join(f'<p>{p}</p>' for p in t['not_p'])}</div>
</div>
</section>

<section class="sec" id="principle">
{num(1)}
<div class="grid">
<figure class="diagram">{diagram(lang)}<figcaption class="mono dim">{t['diagram_cap']}</figcaption></figure>
<ol class="steps">{steps}</ol>
</div>
</section>

<section class="sec" id="objects">
{num(2)}
<div class="grid">
<h2 class="o-title">{t['objects_h']}</h2>
<ol class="o-list">{rows}</ol>
</div>
</section>

<section class="sec" id="price">
{num(3)}
<div class="grid">
<p class="big x-big">{t['price'].format(price=PRICE[lang])}</p>
<div class="x-left">{store(lang)}<p class="mono dim">{t['store_note']}</p></div>
<ul class="x-list mono">{''.join(f'<li>{line}</li>' for line in t['price_list'])}</ul>
</div>
</section>

<section class="sec" id="camera">
{num(4)}
<div class="grid">
<h2 class="big c-h">{t['camera_h']}</h2>
<p class="c-p">{t['camera_p']}</p>
<p class="c-p mono"><a href="privacy.html">{t['camera_more']}</a></p>
</div>
</section>

<section class="sec" id="support">
{num(5)}
{faq}
<p class="contact mono dim">{t['contact']} <a href="mailto:{MAIL}">{MAIL}</a></p>
</section>
</main>"""
    body = (french(content) if lang == "fr" else content) + f"""
<noscript><style>.stage canvas,.stage .read,.stage .index,.stage .note .on,.stage .fig .mouse,.stage .fig .touch{{display:none}}.stage .still{{display:block}}.stage .note .flat,.stage .fig .flat{{display:inline}}</style></noscript>
<script nomodule>document.getElementById('demo').classList.add('flat')</script>
<script type="module">{SCRIPT}</script>"""
    head = '<link rel="modulepreload" href="../assets/demo.js">\n<link rel="modulepreload" href="../assets/three.module.js">\n'
    return page(lang, t["title"], t["desc"], body, "", head)


def privacy(lang):
    t = T[lang]
    mail = f' <a href="mailto:{MAIL}">{MAIL}</a>'
    parts = "".join(f"<div><h2>{a}</h2><p>{b}{mail if i == len(t['p']) - 1 else ''}</p></div>" for i, (a, b) in enumerate(t["p"]))
    body = f"""<main class="page">
<h1>{t['p_title']}</h1>
<p class="date mono dim">{t['p_updated']} {UPDATED[lang]}</p>
<div class="text">{parts}</div>
</main>"""
    return page(lang, f"{t['p_title']} · Fold Holo", t["desc"], body, "privacy.html")


def root():
    """La racine : elle renvoie vers la langue du navigateur, et porte les balises de partage pour qui colle l'adresse nue."""
    t = T["en"]
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{t['title']}</title>
<meta name="description" content="{t['desc']}">
<meta name="theme-color" content="#000000">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Fold Holo">
<meta property="og:title" content="{t['title']}">
<meta property="og:description" content="{t['desc']}">
<meta property="og:url" content="{URL}/">
<meta property="og:image" content="{URL}/assets/partage.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="assets/icon-192.png">
<script>location.replace((navigator.language||"en").toLowerCase().indexOf("fr")===0?"fr/":"en/")</script>
<style>body{{margin:0;min-height:100vh;display:grid;place-items:center;background:#000;color:#ECE8DF;font:12px/1.5 ui-monospace,Menlo,Consolas,monospace;letter-spacing:.08em;text-transform:uppercase}}a{{color:inherit;margin:0 12px}}</style>
</head>
<body><p><a href="en/">English</a><a href="fr/">Français</a></p></body>
</html>
"""


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def assets():
    """Tout ce dont les pages ont besoin, copié ou réduit à côté d'elles : le site ne demande rien à l'extérieur."""
    out = os.path.join(SITE, "assets")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(os.path.join(out, "fonts"))
    shutil.copyfile(THREE, os.path.join(out, "three.module.js"))
    shutil.copyfile(os.path.join(SRC, "demo.js"), os.path.join(out, "demo.js"))
    for name in FONTS:
        shutil.copyfile(os.path.join(SRC, "fonts", name), os.path.join(out, "fonts", name))
    shutil.copyfile(os.path.join(APP, "Dinos", "trex.dino"), os.path.join(out, "trex.dino"))
    for name, source in MAPS.items():
        Image.open(os.path.join(APP, "Astres", source)).convert("RGB").resize((1024, 512), Image.LANCZOS).save(
            os.path.join(out, name + ".jpg"), quality=82, optimize=True, progressive=True)
    Image.open(ICON).convert("RGB").resize((192, 192), Image.LANCZOS).save(os.path.join(out, "icon-192.png"), optimize=True)
    # Les deux rendus du vrai iPhone Duo (tools/fiche3d) : l'image de secours et la planche, et l'image de partage.
    still = Image.open(os.path.join(SRC, "img", "duo-terre.png")).convert("RGBA")
    still.resize((1100, round(1100 * still.height / still.width)), Image.LANCZOS).save(os.path.join(out, "duo-terre.webp"), quality=84, method=6)
    shutil.copyfile(os.path.join(SRC, "img", "partage.jpg"), os.path.join(out, "partage.jpg"))
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))


def main():
    for lang in ("fr", "en"):
        write(os.path.join(SITE, lang, "index.html"), home(lang))
        write(os.path.join(SITE, lang, "privacy.html"), privacy(lang))
    write(os.path.join(SITE, "index.html"), root())
    assets()
    weight = sum(os.path.getsize(os.path.join(folder, name)) for folder, _, names in os.walk(SITE) for name in names)
    print("écrit", os.path.normpath(SITE), f"({weight / 1e6:.2f} Mo)")


if __name__ == "__main__":
    main()

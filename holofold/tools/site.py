"""Le site de Duo-gram (accueil + assistance, confidentialité), en français et en anglais.

python3 holofold/tools/site.py  -> holofold/site/{fr,en}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
La rubrique « Face data (TrueDepth camera) » reprend mot pour mot le texte cité à Apple (listing.py).
"""
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import FACE_POLICY  # noqa: E402

SITE = os.path.join(HERE, "..", "site")
URL = "https://duo-gram.netlify.app"
ICON = os.path.join(HERE, "..", "Holofold", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "9 décembre 2026", "en": "December 9, 2026"}

CSS = """
:root{--night:#05070C;--card:#0E1420;--line:#1F2B40;--ink:#EEF4FF;--dim:#9FB0C8;--blue:#58C8FF;--violet:#A878FF}
*{box-sizing:border-box}
body{margin:0;background:var(--night);color:var(--ink);font:17px/1.6 ui-rounded,"SF Pro Rounded","Nunito",system-ui,sans-serif}
a{color:var(--blue)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--ink);text-decoration:none}
.brand img{border-radius:22%}
nav a{margin-left:14px;font-weight:700;text-decoration:none}
.hero{background:radial-gradient(circle at 50% 0,#16264A,var(--card));border:1px solid var(--line);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
.hero img{border-radius:22%;box-shadow:0 0 60px rgba(88,200,255,.35)}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:14px 0 12px;background:linear-gradient(135deg,var(--blue),var(--violet));-webkit-background-clip:text;background-clip:text;color:transparent}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto;color:var(--ink)}
.pill{display:inline-block;margin-top:20px;background:linear-gradient(135deg,var(--blue),var(--violet));color:#05070C;font-weight:800;padding:12px 26px;border-radius:999px}
.note{max-width:620px;margin:16px auto 0;color:var(--dim);font-size:15px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:18px 20px;color:var(--dim)}
.card b{display:block;font-size:18px;margin-bottom:4px;color:var(--ink)}
details{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:14px 18px;margin:10px 0}
details p{color:var(--dim)}
summary{font-weight:800;cursor:pointer}
footer{margin:48px 0 30px;padding-top:18px;border-top:2px dashed var(--line);font-size:15px;display:flex;flex-wrap:wrap;gap:8px 18px;justify-content:space-between;color:var(--dim)}
.page{max-width:680px}
.page h1{margin-top:8px}
.page p{color:var(--dim)}
"""

FACE_FR = (
    "Sur les appareils dotés d'une caméra TrueDepth, Duo-gram utilise le suivi du visage d'ARKit (Apple) dans un seul but : "
    "savoir où sont vos yeux devant l'écran (à gauche ou à droite, plus haut ou plus bas, et à quelle distance), afin de "
    "redessiner l'objet 3D depuis votre point de vue. L'app ne lit que la position de votre tête et de vos deux yeux, image "
    "par image, et si la pièce est trop sombre pour le suivi. Elle n'utilise ni les traits de votre visage, ni vos "
    "expressions, ni une carte de votre visage, et elle ne peut pas vous identifier. Cette position est utilisée à "
    "l'instant, sur votre appareil, puis oubliée : elle n'est jamais enregistrée, jamais envoyée hors de l'appareil, jamais "
    "partagée avec nous ni avec un tiers, et jamais utilisée pour de la publicité, des statistiques ou du profilage. Rien "
    "n'est conservé : il n'y a donc rien à supprimer."
)

T = {
    "fr": dict(
        other="en", other_name="English", privacy="Confidentialité", support="Assistance",
        title="Duo-gram : hologram",
        desc="Duo-gram fait tenir un objet 3D debout dans le coin de l'iPhone Duo plié à angle droit, comme un hologramme : la Terre, un robot, un T-Rex ou vos propres modèles.",
        h1="Comme un hologramme, dans le pli de votre écran.",
        lede="Pliez l'iPhone Duo à angle droit, posez-le comme un petit ordinateur : la Terre, un robot ou un T-Rex se dresse dans le coin de l'écran, et l'image suit votre regard.",
        cta="Gratuit sur l'App Store",
        note="Duo-gram est fait pour l'iPhone Duo. Ce n'est pas un écran holographique : l'effet vient de la perspective, recalculée d'après la position de vos yeux, pour une personne à la fois.",
        cards=[("L'image suit votre regard", "La caméra avant repère vos yeux et l'objet est redessiné à chaque instant pour l'endroit exact d'où vous regardez."),
               ("Des astres et des bêtes", "La Terre et sa Lune, Saturne, Jupiter, Mars, un robot en hologramme, un T-Rex et un Diplodocus animés, et d'autres objets."),
               ("Vos propres modèles", "Avec Duo-gram Pro, importez un fichier USDZ et exposez-le dans le coin de votre écran."),
               ("Rien ne sort de l'appareil", "Les images de la caméra sont analysées sur place puis oubliées. Pas de compte, pas de publicité.")],
        faq_h="Assistance",
        faq=[("Sur quels appareils Duo-gram fonctionne-t-il ?", "Sur l'iPhone Duo. L'effet a besoin d'un écran plié à angle droit ; sur un iPhone qui ne se plie pas, l'app affiche seulement un message."),
             ("L'app me demande de plier le téléphone.", "Ouvrez l'iPhone Duo, pliez-le à peu près à angle droit, puis posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous. Si l'app dit « Tournez le téléphone », le pli est à la verticale : tournez l'appareil d'un quart de tour."),
             ("L'illusion n'est pas convaincante.", "Fermez un œil : c'est ce qui change tout. Dans les réglages, choisissez l'œil qui reste ouvert. Baissez la lumière de la pièce, montez la luminosité, et regardez seul : l'image n'est juste que pour une personne à la fois."),
             ("L'objet se casse au niveau du pli, ou n'a pas la bonne taille.", "Ouvrez les réglages (la roue dentée), puis « Régler le pli et la taille réelle ». Suivez les trois repères : les rails doivent rester droits en passant le pli, le mât doit paraître vertical, la barre doit mesurer 5 cm."),
             ("La vue part du mauvais côté quand je bouge.", "Dans « Régler le pli et la taille réelle », ouvrez « La vue part du mauvais côté ? » et inversez l'axe concerné."),
             ("Comment tourner ou grossir l'objet ?", "Touchez l'écran pour afficher les commandes. Sur la moitié posée, glissez le doigt le long du demi-cercle pour tourner l'objet ; écartez deux doigts, ou montez le curseur, pour le grossir."),
             ("Comment importer un modèle 3D ?", "Avec Duo-gram Pro : touchez « Importer » dans la rangée d'objets et choisissez un fichier USDZ dans Fichiers. Le modèle reste sur votre appareil."),
             ("Comment retrouver mon achat ?", "Ouvrez la carte Duo-gram Pro (réglages, ou un objet marqué d'un cadenas), puis touchez « Restaurer mes achats »."),
             ("Puis-je me passer de la caméra ?", "Oui. Coupez « Suivi du visage » dans les réglages : la caméra est éteinte et la vue reste fixe. Si vous refusez l'accès à la caméra, la vue suit l'inclinaison de l'appareil.")],
        contact="Une question, un problème ? Écrivez-nous :",
        p_title="Confidentialité", p_updated="Dernière mise à jour :",
        p=[("Données du visage (caméra TrueDepth)", FACE_FR),
           ("La caméra", "Quand le suivi du visage d'ARKit n'est pas disponible, Duo-gram utilise la caméra avant et Vision (Apple) de la même façon : chaque image est analysée sur votre appareil pour trouver vos yeux, puis oubliée. Aucune photo ni vidéo n'est enregistrée ou envoyée. La caméra n'est allumée que pendant que l'objet est affiché : elle est éteinte sur l'accueil, sur les consignes et quand l'app passe en arrière-plan. Vous pouvez refuser l'accès à la caméra ou couper le suivi du visage dans les réglages de l'app : elle continue de fonctionner, avec une vue fixe ou en suivant l'inclinaison de l'appareil."),
           ("En bref", "Duo-gram n'a pas de compte et ne collecte aucune donnée. L'app ne contient ni publicité ni outil de statistiques, et ne se connecte à aucun serveur qui nous appartienne."),
           ("Ce qui reste sur votre appareil", "Vos réglages, le réglage du pli et le modèle 3D que vous importez sont enregistrés sur votre appareil uniquement. Ils disparaissent si vous supprimez l'app."),
           ("Achat", "L'achat Duo-gram Pro est traité par Apple (App Store). Nous ne recevons ni votre nom ni vos moyens de paiement."),
           ("Réseau", "L'app fonctionne hors ligne. Elle n'utilise Internet que pour l'achat Duo-gram Pro et sa restauration, auprès de l'App Store."),
           ("Enfants", "L'app ne demande aucune information personnelle. Elle contient un achat intégré, soumis aux réglages de contrôle parental de l'appareil."),
           ("Contact", "Pour toute question sur cette page :")],
    ),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="Duo-gram: hologram",
        desc="Duo-gram makes a 3D object stand in the corner of an iPhone Duo folded at a right angle, like a hologram: the Earth, a robot, a T-Rex or your own models.",
        h1="Like a hologram, in the fold of your screen.",
        lede="Fold your iPhone Duo at a right angle and set it down like a tiny laptop: the Earth, a robot or a T-Rex stands in the corner of the screen, and the picture follows your eyes.",
        cta="Free on the App Store",
        note="Duo-gram is made for iPhone Duo. It is not a holographic display: the effect comes from perspective, recomputed from the position of your eyes, for one person at a time.",
        cards=[("The picture follows your eyes", "The front camera finds your eyes and the object is redrawn at every instant for the exact spot you are looking from."),
               ("Planets and beasts", "The Earth and its Moon, Saturn, Jupiter, Mars, a hologram robot, an animated T-Rex and Diplodocus, and more."),
               ("Your own models", "With Duo-gram Pro, import a USDZ file and display it in the corner of your screen."),
               ("Nothing leaves the device", "Camera images are analysed on the spot, then forgotten. No account, no ads.")],
        faq_h="Support",
        faq=[("Which devices does Duo-gram work on?", "iPhone Duo. The effect needs a screen folded at a right angle; on an iPhone that does not fold, the app only shows a message."),
             ("The app asks me to fold the phone.", "Open your iPhone Duo, fold it at roughly a right angle, then set it down like a tiny laptop: one half flat on the table, the other raised, facing you. If the app says “Turn your phone”, the fold is vertical: turn the device a quarter turn."),
             ("The illusion is not convincing.", "Close one eye: that changes everything. In the settings, pick the eye that stays open. Dim the room, turn the brightness up, and watch alone: the picture is only right for one person at a time."),
             ("The object breaks at the fold, or is the wrong size.", "Open the settings (the gear), then “Adjust the fold and the true size”. Follow the three guides: the rails must stay straight across the fold, the pole must look upright, the bar must measure 5 cm."),
             ("The view moves the wrong way when I move.", "In “Adjust the fold and the true size”, open “Does the view move the wrong way?” and flip the axis concerned."),
             ("How do I turn or resize the object?", "Tap the screen to show the controls. On the flat half, slide a finger along the half-circle to turn the object; spread two fingers, or raise the slider, to make it bigger."),
             ("How do I import a 3D model?", "With Duo-gram Pro: tap “Import” in the row of objects and pick a USDZ file in Files. The model stays on your device."),
             ("How do I restore my purchase?", "Open the Duo-gram Pro card (settings, or any object marked with a padlock), then tap “Restore purchases”."),
             ("Can I do without the camera?", "Yes. Switch “Face tracking” off in the settings: the camera is off and the view stays fixed. If you refuse camera access, the view follows the tilt of the device.")],
        contact="A question, a problem? Write to us:",
        p_title="Privacy", p_updated="Last updated:",
        p=[("Face data (TrueDepth camera)", FACE_POLICY),
           ("The camera", "Where ARKit face tracking is not available, Duo-gram uses the front camera and Apple's Vision framework in the same way: each image is analysed on your device to find your eyes, then discarded. No photo and no video is ever recorded or sent. The camera is on only while the object is displayed: it is off on the welcome screens, on the instruction screens and when the app goes to the background. You can refuse camera access, or switch face tracking off in the app's settings: the app keeps working, with a fixed view or by following the tilt of the device."),
           ("In short", "Duo-gram has no account and collects no data. The app contains no ads and no analytics, and connects to no server of ours."),
           ("What stays on your device", "Your settings, the fold calibration and the 3D model you import are saved on your device only. They are gone if you delete the app."),
           ("Purchase", "The Duo-gram Pro purchase is handled by Apple (App Store). We receive neither your name nor your payment details."),
           ("Network", "The app works offline. It only uses the Internet for the Duo-gram Pro purchase and its restoration, with the App Store."),
           ("Children", "The app asks for no personal information. It contains one in-app purchase, subject to the device's parental controls."),
           ("Contact", "For any question about this page:")],
    ),
}


def page(lang, title, desc, body, here):
    t = T[lang]
    other = f"../{t['other']}/{here}"
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:image" content="{URL}/icon.png">
<link rel="icon" href="../icon.png">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
<a class="brand" href="./"><img src="../icon.png" width="40" height="40" alt="">Duo-gram</a>
<nav><a href="./#support">{t['support']}</a><a href="privacy.html">{t['privacy']}</a><a href="{other}">{t['other_name']}</a></nav>
</header>
{body}
<footer><span>© 2026 Duo-gram</span><span><a href="./">Duo-gram</a> · <a href="privacy.html">{t['privacy']}</a> · <a href="mailto:{MAIL}">{MAIL}</a></span></footer>
</div>
</body>
</html>
"""


def home(lang):
    t = T[lang]
    cards = "".join(f'<div class="card"><b>{a}</b>{b}</div>' for a, b in t["cards"])
    faq = "".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    body = f"""<section class="hero">
<img src="../icon.png" width="120" height="120" alt="Duo-gram">
<h1>{t['h1']}</h1>
<p class="lede">{t['lede']}</p>
<span class="pill">{t['cta']}</span>
<p class="note">{t['note']}</p>
</section>
<div class="grid">{cards}</div>
<h2 id="support">{t['faq_h']}</h2>
{faq}
<p>{t['contact']} <a href="mailto:{MAIL}">{MAIL}</a></p>"""
    return page(lang, t["title"], t["desc"], body, "")


def privacy(lang):
    t = T[lang]
    mail = f' <a href="mailto:{MAIL}">{MAIL}</a>'
    parts = "".join(f"<h2>{a}</h2><p>{b}{mail if i == len(t['p']) - 1 else ''}</p>" for i, (a, b) in enumerate(t["p"]))
    body = f"""<div class="page">
<h1>{t['p_title']}</h1>
<p>{t['p_updated']} {UPDATED[lang]}</p>
{parts}
</div>"""
    return page(lang, f"{t['p_title']} · Duo-gram", t["desc"], body, "privacy.html")


def main():
    for lang in ("fr", "en"):
        os.makedirs(os.path.join(SITE, lang), exist_ok=True)
        with open(os.path.join(SITE, lang, "index.html"), "w", encoding="utf-8") as f:
            f.write(home(lang))
        with open(os.path.join(SITE, lang, "privacy.html"), "w", encoding="utf-8") as f:
            f.write(privacy(lang))
    # La racine renvoie vers la langue du navigateur.
    with open(os.path.join(SITE, "index.html"), "w", encoding="utf-8") as f:
        f.write('<!doctype html><meta charset="utf-8"><title>Duo-gram</title><script>location.replace((navigator.language||"en").toLowerCase().indexOf("fr")===0?"fr/":"en/")</script><a href="en/">Duo-gram</a>\n')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    print("écrit", os.path.normpath(SITE))


if __name__ == "__main__":
    main()

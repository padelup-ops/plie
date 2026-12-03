"""Le site de Peekaclaw (accueil + assistance, confidentialité), en français et en anglais.

python3 pince/tools/site.py  -> clapet/tools/site/peekaclaw/{fr,en}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
"""
import os, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "peekaclaw")
ICON = os.path.join(HERE, "..", "Pince", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
HERO = os.path.join(HERE, "..", "store", "site-hero.jpg")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "3 décembre 2026", "en": "December 3, 2026"}

CSS = """
:root{--cream:#FFF6EC;--rose:#E8558C;--pink:#FFD6E4;--plum:#4A2C4F;--mint:#8FD9C4;--gold:#FFB02E}
*{box-sizing:border-box}
body{margin:0;background:var(--cream);color:var(--plum);font:17px/1.6 ui-rounded,"SF Pro Rounded","Hiragino Maru Gothic ProN","Nunito",system-ui,sans-serif}
a{color:var(--rose)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--plum);text-decoration:none}
.brand img{border-radius:22%}
nav a{margin-left:16px;font-weight:700;text-decoration:none}
.hero{background:linear-gradient(180deg,var(--pink),#FFE9C9);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
.hero img.shot{display:block;max-width:100%;width:520px;margin:26px auto 0;border-radius:24px;box-shadow:0 14px 40px rgba(74,44,79,.22)}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--rose)}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto}
.pill{display:inline-block;margin-top:20px;background:var(--rose);color:#fff;font-weight:800;padding:12px 26px;border-radius:999px;text-decoration:none}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:#fff;border-radius:22px;padding:18px 20px;box-shadow:0 4px 0 rgba(74,44,79,.08)}
.card b{display:block;font-size:18px;margin-bottom:4px}
details{background:#fff;border-radius:18px;padding:14px 18px;margin:10px 0;box-shadow:0 4px 0 rgba(74,44,79,.08)}
summary{font-weight:800;cursor:pointer}
footer{margin:48px 0 30px;padding-top:18px;border-top:2px dashed var(--pink);font-size:15px;display:flex;flex-wrap:wrap;gap:8px 18px;justify-content:space-between}
.page{max-width:680px}
"""

T = {
    "fr": dict(
        other="en", other_name="English", privacy="Confidentialité", support="Assistance",
        title="Peekaclaw : la machine à pince en relief",
        desc="Peekaclaw est une machine à pince en relief : bouge la tête, l'écran devient une vitrine. Quinze doudous à attraper, sur iPhone, iPad et iPhone Duo.",
        h1="La machine à pince en relief",
        lede="Bouge la tête : l'écran devient une vitrine. Regarde derrière la vitre, vise juste et attrape quinze doudous, du plus courant au légendaire.",
        cta="Gratuit sur l'App Store",
        cards=[("Un vrai relief", "La caméra avant repère ta tête et l'image se redessine comme si l'écran était une vitre. Sans lunettes."),
               ("Comme une vraie machine", "Une pièce dans la fente, trois essais, une pince à trois griffes qui se balance au bout de son câble."),
               ("Quinze doudous", "Des courants, des rares et des légendaires, plus lourds et plus difficiles à attraper."),
               ("Pensé pour l'iPhone Duo", "Ouvert, c'est la plus grande vitrine. À moitié plié, la machine se dresse et les commandes restent sous tes doigts.")],
        faq_h="Assistance",
        faq=[("L'image ne suit pas ma tête.", "Place-toi face à l'écran, dans la lumière, et vérifie que la caméra est autorisée dans Réglages > Peekaclaw. Dans le jeu, Réglages > « Régler le relief pour cet écran » recale le suivi en trois poses. Le bouton Recentrer remet la vue en face."),
             ("Puis-je jouer sans la caméra ?", "Oui. Si tu refuses la caméra, le relief suit l'inclinaison de l'appareil. Tu peux aussi le couper dans Réglages > Relief."),
             ("Comment avoir des pièces ?", "Chaque doudou attrapé rapporte des pièces, et un cadeau t'attend chaque jour quand la bourse est vide. Le Pass Peekaclaw (un seul achat, sans abonnement) donne des pièces à volonté et la pince dorée."),
             ("J'ai changé d'appareil : où est mon Pass ?", "Ouvre la carte du Pass (la pastille étoilée en haut du jeu, ou Réglages > Pass Peekaclaw) et touche « Restaurer mes achats »."),
             ("C'est trop difficile.", "Bouge la tête pour vérifier que la pince est bien au-dessus du doudou, de côté comme de face. Réglages > Mode facile rend les prises plus tolérantes.")],
        contact="Une question, un souci ? Écris-nous :",
        p_title="Peekaclaw : confidentialité",
        p_short="Peekaclaw ne collecte aucune donnée. Pas de compte, pas de publicité, pas de statistiques, aucun service tiers.",
        p=[("Données du visage (caméra TrueDepth)", "Sur les appareils équipés d'une caméra TrueDepth, Peekaclaw utilise le suivi du visage d'ARKit, fourni par Apple, dans un seul but : savoir où se trouve ta tête devant l'écran (à gauche ou à droite, plus haut ou plus bas, et à quelle distance), pour redessiner la machine en relief depuis ton point de vue. L'app lit uniquement la position de ta tête et de tes yeux, image après image. Elle n'utilise ni les traits de ton visage, ni tes expressions, ni une carte de ton visage, et elle ne peut pas t'identifier. Cette position sert à l'instant, sur ton appareil, puis elle est oubliée : elle n'est jamais enregistrée, jamais envoyée hors de l'appareil, jamais partagée avec nous ni avec un tiers, et jamais utilisée pour de la publicité, des statistiques ou du profilage. Rien n'est conservé : il n'y a donc rien à supprimer. Le seul réglage que l'app garde est le calage facultatif de l'écran (où sont la gauche, la droite, le haut et le bas pour ton écran), qui ne contient aucune donnée de visage. Sur les appareils sans TrueDepth, la caméra avant et l'outil Vision d'Apple servent de la même façon, avec les mêmes règles."),
           ("La caméra", "La caméra avant sert uniquement à repérer la position de ta tête, pour dessiner la machine en relief. Le calcul se fait sur ton appareil, à chaque image, avec les outils d'Apple (ARKit et Vision). Aucune image et aucune donnée de visage ne sont enregistrées ni envoyées, à nous ou à qui que ce soit. Tu peux refuser la caméra : le relief suit alors l'inclinaison de l'appareil."),
           ("Sur ton appareil", "Tes pièces, tes doudous et tes réglages restent sur ton appareil. Ils n'en sortent jamais."),
           ("Achat", "L'achat du Pass Peekaclaw est géré par Apple. Nous ne recevons aucune information de paiement."),
           ("Enfants", "Le jeu ne demande aucune information personnelle et ne contient ni publicité ni lien vers des réseaux sociaux."),
           ("Ce site", "Ce site n'utilise ni cookies ni traceurs.")],
        contact_h="Contact", updated="Mis à jour le", made="Fait pour l'iPhone Duo. © 2026"),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="Peekaclaw: the claw machine in real 3D",
        desc="Peekaclaw is a claw machine with real depth: move your head and the screen becomes a window. Fifteen plushies to grab, on iPhone, iPad and iPhone Duo.",
        h1="The claw machine in real 3D",
        lede="Move your head and the screen becomes a window. Peek behind the glass, aim true and grab fifteen plushies, from common to legendary.",
        cta="Free on the App Store",
        cards=[("Real depth", "The front camera finds your head and the picture is redrawn as if the screen were a pane of glass. No glasses needed."),
               ("Like a real machine", "A coin in the slot, three tries, a three-prong claw that swings on its cable."),
               ("Fifteen plushies", "Common, rare and legendary ones, heavier and harder to grab."),
               ("Made for iPhone Duo", "Unfolded, it is the biggest window. Half folded, the machine stands up and the controls stay under your fingers.")],
        faq_h="Support",
        faq=[("The picture does not follow my head.", "Sit facing the screen, in good light, and check that the camera is allowed in Settings > Peekaclaw. In the game, Settings > “Tune the 3D effect for this screen” recalibrates tracking in three poses. The Recenter button brings the view back to the front."),
             ("Can I play without the camera?", "Yes. If you refuse the camera, the effect follows the tilt of the device. You can also turn it off in Settings > 3D effect."),
             ("How do I get coins?", "Every plushie you grab pays coins, and a gift is waiting each day when you run out. The Peekaclaw Pass (one purchase, no subscription) gives unlimited coins and the golden claw."),
             ("I changed device: where is my Pass?", "Open the Pass card (the star pill at the top of the game, or Settings > Peekaclaw Pass) and tap “Restore purchases”."),
             ("It is too hard.", "Move your head to check that the claw is right above the plushie, from the side as well as from the front. Settings > Easy mode makes grabs more forgiving.")],
        contact="A question or a problem? Write to us:",
        p_title="Peekaclaw: privacy",
        p_short="Peekaclaw collects no data. No account, no ads, no analytics, no third-party service.",
        p=[("Face data (TrueDepth camera)", "On devices with a TrueDepth camera, Peekaclaw uses Apple's ARKit face tracking for one purpose only: to know where your head is in front of the screen (left or right, higher or lower, and how far away), so that the 3D machine can be redrawn from your point of view. The app reads only the position of your head and eyes, frame by frame. It does not use your facial features, your expressions or a map of your face, and it cannot identify you. This position is used instantly, on your device, and then discarded: it is never stored, never sent off the device, never shared with us or with any third party, and never used for advertising, analytics or profiling. Nothing is retained, so there is nothing to delete. The only setting the app keeps is the optional screen calibration (which way is left, right, up and down for your screen), which contains no face data. On devices without TrueDepth, the front camera and Apple's Vision framework are used in the same way, under the same rules."),
           ("The camera", "The front camera is only used to find the position of your head, so the machine can be drawn with depth. The computation happens on your device, frame by frame, with Apple's own tools (ARKit and Vision). No image and no face data are stored or sent, to us or to anyone. You can refuse the camera: the effect then follows the tilt of the device."),
           ("On your device", "Your coins, plushies and settings stay on your device. They never leave it."),
           ("Purchase", "The Peekaclaw Pass purchase is handled by Apple. We receive no payment information."),
           ("Children", "The game asks for no personal information and contains no ads and no links to social networks."),
           ("This site", "This site uses no cookies and no trackers.")],
        contact_h="Contact", updated="Updated", made="Made for iPhone Duo. © 2026"),
}


def head(t, lang, title, privacy=False):
    other = f"../{t['other']}/" + ("privacy.html" if privacy else "")
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{t['p_short'] if privacy else t['desc']}">
<meta name="theme-color" content="#FFD6E4">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{t['p_short'] if privacy else t['desc']}">
<meta property="og:image" content="https://foldly.netlify.app/peekaclaw/icon.png">
<link rel="icon" href="../icon.png">
<link rel="apple-touch-icon" href="../icon.png">
<link rel="alternate" hreflang="{t['other']}" href="{other}">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
  <a class="brand" href="./"><img src="../icon.png" alt="" width="40" height="40">Peekaclaw</a>
  <nav><a href="./#support">{t['support']}</a><a href="privacy.html">{t['privacy']}</a><a href="{other}" lang="{t['other']}">{t['other_name']}</a></nav>
</header>
"""


def foot(t, lang):
    return f"""<footer>
  <span>{t['made']}</span>
  <span><a href="./#support">{t['support']}</a> · <a href="privacy.html">{t['privacy']}</a> · <a href="mailto:{MAIL}">{MAIL}</a></span>
</footer>
</div>
</body>
</html>
"""


def home(lang):
    t = T[lang]
    cards = "\n".join(f'  <div class="card"><b>{a}</b>{b}</div>' for a, b in t["cards"])
    faq = "\n".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    shot = '\n  <img class="shot" src="../hero.jpg" alt="">' if os.path.exists(HERO) else ""
    return head(t, lang, t["title"]) + f"""<main>
<section class="hero">
  <h1>{t['h1']}</h1>
  <p class="lede">{t['lede']}</p>
  <span class="pill">{t['cta']}</span>{shot}
</section>
<div class="grid">
{cards}
</div>
<h2 id="support">{t['faq_h']}</h2>
{faq}
<p>{t['contact']} <a href="mailto:{MAIL}">{MAIL}</a></p>
</main>
""" + foot(t, lang)


def privacy(lang):
    t = T[lang]
    body = "\n".join(f"<h2>{a}</h2>\n<p>{b}</p>" for a, b in t["p"])
    return head(t, lang, t["p_title"], privacy=True) + f"""<main class="page">
<h1>{t['privacy']}</h1>
<p class="lede" style="margin:0">{t['p_short']}</p>
{body}
<h2>{t['contact_h']}</h2>
<p><a href="mailto:{MAIL}">{MAIL}</a></p>
<p style="margin-top:36px">{t['updated']} {UPDATED[lang]}.</p>
</main>
""" + foot(t, lang)


def main():
    for lang in T:
        os.makedirs(os.path.join(SITE, lang), exist_ok=True)
        open(os.path.join(SITE, lang, "index.html"), "w", encoding="utf-8").write(home(lang))
        open(os.path.join(SITE, lang, "privacy.html"), "w", encoding="utf-8").write(privacy(lang))
    open(os.path.join(SITE, "index.html"), "w", encoding="utf-8").write(
        '<!doctype html><meta charset="utf-8"><title>Peekaclaw</title>'
        '<script>location.replace((navigator.language||"en").startsWith("fr")?"fr/":"en/")</script><a href="en/">Peekaclaw</a>')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    if os.path.exists(HERO):
        shutil.copyfile(HERO, os.path.join(SITE, "hero.jpg"))
    print("site écrit dans", os.path.normpath(SITE))


if __name__ == "__main__":
    main()

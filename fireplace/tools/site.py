"""FIREPLACE : le site de l'app (accueil + assistance, confidentialité), en anglais et en français.

    python3 fireplace/tools/site.py   -> clapet/tools/site/fireplace/{index,privacy}.html et .../fireplace/fr/{index,privacy}.html

Le dossier clapet/tools/site est le site commun des apps (foldly.netlify.app), publié par le workflow « Clapet - site » :
les pages de Fireplace sont à https://foldly.netlify.app/fireplace/.

Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
L'image d'en-tête est la scène elle-même, dessinée par tools/preview.js.
"""
import os
import shutil
import subprocess

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "fireplace")
ICON = os.path.join(HERE, "..", "Fireplace", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"en": "December 26, 2026", "fr": "26 décembre 2026"}

CSS = """
:root{--night:#120806;--coal:#1d0f0b;--brick:#8f3a24;--ember:#ff8a3c;--flame:#ffc46b;--ash:#e9d8cc;--soft:#b9a093}
*{box-sizing:border-box}
body{margin:0;background:var(--night);color:var(--ash);font:17px/1.65 ui-rounded,"SF Pro Rounded","Nunito",system-ui,-apple-system,sans-serif}
a{color:var(--ember)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--ash);text-decoration:none}
.brand img{border-radius:22%}
nav{display:flex;flex-wrap:wrap;gap:4px 16px}
nav a{font-weight:700;text-decoration:none}
.hero{background:radial-gradient(120% 90% at 50% 0%,#5a2114 0%,var(--coal) 62%);border-radius:32px;padding:38px 26px 30px;text-align:center;margin:8px 0 34px;border:1px solid #2c1711}
.hero img.shot{display:block;max-width:100%;width:340px;margin:28px auto 0;border-radius:26px;box-shadow:0 0 0 6px #050302,0 18px 60px rgba(255,110,40,.28)}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--flame)}
h2{font-size:24px;margin:36px 0 8px;color:var(--flame)}
.lede{font-size:19px;max-width:620px;margin:0 auto}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:var(--coal);border:1px solid #2c1711;border-radius:22px;padding:18px 20px}
.card b{display:block;font-size:18px;margin-bottom:4px;color:var(--ember)}
details{background:var(--coal);border:1px solid #2c1711;border-radius:18px;padding:14px 18px;margin:10px 0}
summary{font-weight:800;cursor:pointer}
.soft{color:var(--soft)}
footer{margin:48px 0 30px;padding-top:18px;border-top:1px dashed #3a2018;font-size:15px;display:flex;flex-wrap:wrap;gap:8px 18px;justify-content:space-between;color:var(--soft)}
"""

TEXT = {
    "en": {
        "title": "Fireplace: a hearth that folds",
        "description": "A crackling fire and a sleeping cat. Half-fold your iPhone Duo: one half becomes the wall, the other the floor.",
        "nav": [("#how", "How it works"), ("#questions", "Help"), ("privacy.html", "Privacy")],
        "h1": "A hearth that folds",
        "lede": "Half-fold your iPhone Duo and set it on the table. The upright half becomes the brick wall and the fire. "
                "The half lying flat becomes the floor: the hearth, the boards, the rug, and a cat fast asleep.",
        "how": "How it works",
        "cards": [
            ("A fire that is never the same", "Flames, sparks and the glow on the bricks are drawn live. You will not see the same fire twice."),
            ("Stoke it", "Tap the fire: the flames jump, sparks fly up the chimney, the logs crackle."),
            ("The cat", "It breathes, flicks an ear, dreams. Stroke it and it purrs. You can feel it under your finger."),
            ("Crackling, over your music", "The sound of the fire mixes with whatever is already playing, and follows the silent switch."),
            ("Sleep timer", "15 minutes to 2 hours. The fire dies down to embers, then the screen is allowed to sleep."),
            ("Only on iPhone Duo", "Fireplace needs the fold. Closed, the outer screen invites you to open it; another iPhone only gets a preview."),
        ],
        "help": "Help",
        "faq": [
            ("Where are the settings?", "Tap anywhere that is not the fire or the cat. Three buttons appear at the bottom, then fade away on their own: sound, cat, sleep timer."),
            ("There is no sound.", "Check the silent switch and the volume: the fire respects both. Then check that the Sound button is lit."),
            ("How do I light the fire again after the sleep timer?", "Tap the screen. The fire picks up at once."),
            ("Does it keep the screen on?", "Yes, as long as the fire burns. Plug your iPhone in for a long evening. With the sleep timer, the screen is allowed to turn off once only embers are left."),
            ("Does it use a lot of battery?", "The fire is drawn live, so it uses more than a still picture. In Low Power Mode the app draws half as many pictures per second."),
            ("How do I contact you?", 'Write to <a href="mailto:%s">%s</a>.' % (MAIL, MAIL)),
        ],
        "privacy_title": "Privacy Policy",
        "privacy": [
            ("In one sentence", "Fireplace collects nothing, stores nothing on a server and shares nothing."),
            ("No account, nothing sent", "The app works entirely on your device. It contains no advertising, no analytics and no third-party code. Its only connection is to the App Store, when you look at or buy Fireplace+: the purchase is handled by Apple, and we never see your name or your payment details. The motion sensor that gives the firebox its depth is read on the device and never recorded."),
            ("What stays on your device", "Your settings (sound, the cat or the dog, where you left the rug, the options below, whether the first hint was shown) are saved on the device only. Deleting the app deletes them."),
            ("Microphone", "Only if you turn on the finger-snap setting, which is off until you do. The microphone is then listened to while the fire is on screen, only to recognise that sound: it is analysed on the device, never recorded and never sent. The same button turns it off."),
            ("Camera", "Only if you turn on the 3D setting, which is off until you do. The front camera then looks for your face while the fire is on screen, only to know where your head is and give the fireplace its depth: the picture is analysed on the device, never shown, never recorded and never sent. The same button turns it off."),
            ("Location, contacts, photos", "The app asks for none of them."),
            ("Children", "The app is suitable for all ages and collects no data from anyone."),
            ("Changes", "If this policy changes, the new version will be published on this page with its date."),
            ("Contact", 'Questions: <a href="mailto:%s">%s</a>.' % (MAIL, MAIL)),
        ],
        "updated": "Last updated: ",
        "other": ("fr/", "Français"),
        "home": "Home",
    },
    "fr": {
        "title": "Fireplace : un feu de cheminée qui se plie",
        "description": "Un feu qui crépite et un chat qui dort. Pliez l'iPhone Duo à moitié : un volet devient le mur, l'autre le sol.",
        "nav": [("#how", "Comment ça marche"), ("#questions", "Aide"), ("privacy.html", "Confidentialité")],
        "h1": "Un feu de cheminée qui se plie",
        "lede": "Pliez l'iPhone Duo à moitié et posez-le sur la table. Le volet debout devient le mur de briques et le feu. "
                "Le volet couché devient le sol : l'âtre, le parquet, le tapis, et un chat qui dort.",
        "how": "Comment ça marche",
        "cards": [
            ("Un feu jamais pareil", "Les flammes, les étincelles et la lueur sur les briques sont dessinées en direct. On ne voit jamais deux fois le même feu."),
            ("Attisez-le", "Touchez le feu : les flammes bondissent, des étincelles montent dans la cheminée, les bûches craquent."),
            ("Le chat", "Il respire, remue une oreille, rêve. Caressez-le, il ronronne. On le sent sous le doigt."),
            ("Le crépitement, par-dessus votre musique", "Le son du feu se mêle à ce qui joue déjà, et respecte le bouton silence."),
            ("Veille", "De 15 minutes à 2 heures. Le feu retombe en braises, puis l'écran a le droit de s'éteindre."),
            ("Seulement sur iPhone Duo", "Fireplace a besoin de la pliure. Fermé, l'écran extérieur invite à l'ouvrir ; un autre iPhone n'a qu'un aperçu."),
        ],
        "help": "Aide",
        "faq": [
            ("Où sont les réglages ?", "Touchez l'écran ailleurs que sur le feu ou le chat. Trois boutons apparaissent en bas, puis s'effacent seuls : son, chat, veille."),
            ("Je n'entends rien.", "Vérifiez le bouton silence et le volume : le feu respecte les deux. Vérifiez ensuite que le bouton Son est allumé."),
            ("Comment rallumer le feu après la veille ?", "Touchez l'écran. Le feu reprend aussitôt."),
            ("L'écran reste-t-il allumé ?", "Oui, tant que le feu brûle. Branchez l'iPhone pour une longue soirée. Avec la veille, l'écran a le droit de s'éteindre quand il ne reste que des braises."),
            ("Est-ce que ça consomme beaucoup ?", "Le feu est dessiné en direct : il consomme plus qu'une image fixe. En mode économie d'énergie, l'app dessine deux fois moins d'images par seconde."),
            ("Comment vous écrire ?", 'À <a href="mailto:%s">%s</a>.' % (MAIL, MAIL)),
        ],
        "privacy_title": "Politique de confidentialité",
        "privacy": [
            ("En une phrase", "Fireplace ne collecte rien, ne stocke rien sur un serveur et ne partage rien."),
            ("Ni compte, ni envoi", "L'app fonctionne entièrement sur votre appareil. Elle ne contient ni publicité, ni mesure d'audience, ni code d'un tiers. Sa seule connexion est celle de l'App Store, quand vous regardez ou achetez Fireplace+ : l'achat est traité par Apple, et nous ne voyons ni votre nom ni vos moyens de paiement. Le capteur de mouvement qui donne du relief au foyer est lu sur l'appareil et jamais enregistré."),
            ("Ce qui reste sur votre appareil", "Vos réglages (le son, le chat ou le chien, la place où vous avez laissé le tapis, les options ci-dessous, le fait d'avoir vu le premier conseil) sont enregistrés sur l'appareil uniquement. Supprimer l'app les supprime."),
            ("Micro", "Seulement si vous allumez le réglage des claquements de doigts, éteint tant que vous ne l'avez pas choisi. Le micro est alors écouté tant que le feu est à l'écran, uniquement pour reconnaître ce bruit : le son est analysé sur l'appareil, jamais enregistré, jamais envoyé. Le même bouton l'éteint."),
            ("Caméra", "Seulement si vous allumez le réglage 3D, éteint tant que vous ne l'avez pas choisi. La caméra de devant cherche alors votre visage tant que le feu est à l'écran, uniquement pour savoir où est votre tête et donner son relief à la cheminée : l'image est analysée sur l'appareil, jamais affichée, jamais enregistrée, jamais envoyée. Le même bouton l'éteint."),
            ("Position, contacts, photos", "L'app n'en demande aucun."),
            ("Enfants", "L'app convient à tous les âges et ne collecte de données sur personne."),
            ("Modifications", "Si cette politique change, la nouvelle version sera publiée sur cette page avec sa date."),
            ("Contact", 'Une question : <a href="mailto:%s">%s</a>.' % (MAIL, MAIL)),
        ],
        "updated": "Dernière mise à jour : ",
        "other": ("../", "English"),
        "home": "Accueil",
    },
}


def page(lang, title, description, body, root):
    t = TEXT[lang]
    nav = "".join('<a href="%s">%s</a>' % (("index.html" + href if href.startswith("#") else href), label) for href, label in t["nav"])
    return """<!DOCTYPE html>
<html lang="%s">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%s</title>
<meta name="description" content="%s">
<meta name="theme-color" content="#120806">
<link rel="icon" href="%sicon.png">
<style>%s</style>
</head>
<body>
<div class="wrap">
<header>
<a class="brand" href="index.html"><img src="%sicon.png" width="40" height="40" alt="">Fireplace</a>
<nav>%s<a href="%s">%s</a></nav>
</header>
%s
<footer><span>Fireplace</span><span><a href="index.html">%s</a> · <a href="privacy.html">%s</a> · <a href="mailto:%s">%s</a></span></footer>
</div>
</body>
</html>
""" % (lang, title, description, root, CSS, root, nav, t["other"][0], t["other"][1], body, t["home"], t["privacy_title"], MAIL, MAIL)


def home(lang, root):
    t = TEXT[lang]
    cards = "".join('<div class="card"><b>%s</b>%s</div>' % c for c in t["cards"])
    faq = "".join("<details><summary>%s</summary><p>%s</p></details>" % q for q in t["faq"])
    body = """<section class="hero">
<h1>%s</h1>
<p class="lede">%s</p>
<img class="shot" src="%shero.jpg" width="340" height="483" alt="">
</section>
<h2 id="how">%s</h2>
<div class="grid">%s</div>
<h2 id="questions">%s</h2>
%s""" % (t["h1"], t["lede"], root, t["how"], cards, t["help"], faq)
    return page(lang, t["title"], t["description"], body, root)


def privacy(lang, root):
    t = TEXT[lang]
    parts = "".join("<h2>%s</h2><p>%s</p>" % p for p in t["privacy"])
    body = "<h1>%s</h1><p class=\"soft\">%s%s</p>%s" % (t["privacy_title"], t["updated"], UPDATED[lang], parts)
    return page(lang, t["privacy_title"] + " · Fireplace", t["description"], body, root)


def main():
    shutil.rmtree(SITE, ignore_errors=True)
    os.makedirs(os.path.join(SITE, "fr"))
    Image.open(ICON).resize((256, 256), Image.LANCZOS).save(os.path.join(SITE, "icon.png"), optimize=True)
    shot = os.path.join(SITE, "hero.png")
    subprocess.run(["node", os.path.join(HERE, "preview.js"), shot, "535", "760", "t=31.4", "2"], check=True)
    Image.open(shot).convert("RGB").resize((680, 966), Image.LANCZOS).save(os.path.join(SITE, "hero.jpg"), quality=86)
    os.remove(shot)
    for lang, folder, root in (("en", "", ""), ("fr", "fr", "../")):
        for name, make in (("index.html", home), ("privacy.html", privacy)):
            with open(os.path.join(SITE, folder, name), "w", encoding="utf-8") as f:
                f.write(make(lang, root))
    for base, _, files in os.walk(SITE):
        for name in sorted(files):
            path = os.path.join(base, name)
            print(os.path.relpath(path, SITE), os.path.getsize(path) // 1024, "ko")


if __name__ == "__main__":
    main()

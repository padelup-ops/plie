"""Le site de Lucarne (accueil + assistance, confidentialité), en français et en anglais.

python3 lucarne/tools/site.py  -> clapet/tools/site/lucarne/{fr,en}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "lucarne")
ICON = os.path.join(HERE, "..", "Lucarne", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "1er décembre 2026", "en": "December 1, 2026"}

CSS = """
:root{--night:#0B1410;--card:#16291F;--line:#2C4A3A;--chalk:#F5F7F2;--dim:#A3B5AA;--grass:#3FBF6B;--gold:#FFD75E}
*{box-sizing:border-box}
body{margin:0;background:var(--night);color:var(--chalk);font:17px/1.6 ui-rounded,"SF Pro Rounded","Nunito",system-ui,sans-serif}
a{color:var(--gold)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--chalk);text-decoration:none}
.brand img{border-radius:22%}
nav a{margin-right:14px;font-weight:700;text-decoration:none}
.hero{background:radial-gradient(circle at 50% 0,#1F3A2B,var(--card));border:1px solid var(--line);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--gold)}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto;color:var(--chalk)}
.pill{display:inline-block;margin-top:20px;background:var(--grass);color:var(--night);font-weight:800;padding:12px 26px;border-radius:999px;text-decoration:none}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:18px 20px;color:var(--dim)}
.card b{display:block;font-size:18px;margin-bottom:4px;color:var(--chalk)}
details{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:14px 18px;margin:10px 0}
details p{color:var(--dim)}
summary{font-weight:800;cursor:pointer}
footer{margin:48px 0 30px;padding-top:18px;border-top:2px dashed var(--line);font-size:15px;display:flex;flex-wrap:wrap;gap:8px 18px;justify-content:space-between;color:var(--dim)}
.page{max-width:680px}
.page p{color:var(--dim)}
"""

T = {
    "fr": dict(
        other="en", other_name="English", privacy="Confidentialité", support="Assistance",
        title="Lucarne : le ballon, c'est toi",
        desc="Lucarne est un jeu de football d'arcade où tu es le ballon : esquive toute une équipe, saute les tacles et arme ta frappe dans la surface. Sur iPhone et iPad.",
        h1="Le ballon, c'est toi.",
        lede="Tu roules, tu sautes, tu files entre les défenseurs et tu vas te loger au fond des filets. Chaque but te fait monter d'un niveau. Si tu sors du terrain, c'est fini.",
        cta="Gratuit sur l'App Store",
        cards=[("Des gestes simples", "Un coup de doigt pour rouler, un toucher pour sauter. Dans la surface, tire le doigt en arrière, vise et relâche."),
               ("Toujours plus loin", "À chaque but, l'équipe d'en face revient plus nombreuse, plus pressante et plus rapide. Il n'y a pas de dernier niveau."),
               ("Des gestes qui comptent", "Lucarne, boulet de canon, reprise de volée, tacle esquivé, saute-mouton : chaque geste rapporte des points et fait monter en rang."),
               ("Six ballons, quatre stades", "Débloque de nouveaux ballons et joue de nuit, au crépuscule ou en plein jour.")],
        faq_h="Assistance",
        faq=[("Comment faire rouler le ballon ?", "Donne un coup de doigt dans une direction : le ballon part dans ce sens, d'autant plus vite que le coup est vif. Un doigt qui reste posé et glisse lentement ne fait rien."),
             ("Comment sauter ?", "Touche l'écran sans glisser. C'est ce qui permet de passer par-dessus un tacle glissé."),
             ("Comment tirer ?", "Entre dans la surface de réparation : le jeu se fige. Tire le doigt vers l'arrière, vise, puis relâche. Trop fort, la frappe passe au-dessus de la barre."),
             ("Le ballon est trop lent ou trop rapide.", "Ouvre « Réglages » sur l'accueil, ou mets la partie en pause : un curseur règle la vitesse du ballon."),
             ("Pourquoi la partie s'arrête-t-elle ?", "La partie est finie dès que le ballon sort entièrement du terrain. Les adversaires dégagent vers la touche : freine le ballon avant la ligne."),
             ("Comment revoir le tutoriel ?", "Touche « Comment jouer » sur l'accueil."),
             ("Je n'entends rien.", "Les sons respectent le bouton silencieux de l'iPhone. Désactive le mode silencieux et monte le volume.")],
        contact="Une question, un problème ? Écris-nous :",
        p_title="Confidentialité", p_updated="Dernière mise à jour :",
        p=[("En bref", "Lucarne n'a pas de compte et ne te demande aucune information. Le jeu est gratuit et affiche des publicités fournies par Google AdMob ; l'achat Lucarne Pro les retire."),
           ("Publicités", "Entre deux parties, le jeu peut afficher une publicité fournie par Google AdMob. Pour cela, Google peut recevoir l'identifiant publicitaire de l'appareil, son adresse IP (qui donne une position approximative), des informations sur l'appareil et sur l'usage de l'app, et des données de diagnostic. Au premier lancement, tu choisis si ces données peuvent servir à personnaliser les publicités ; tu peux revenir sur ce choix dans Réglages > Mes choix de publicité, et dans les réglages d'iOS (Confidentialité > Suivi). Avec Lucarne Pro, plus aucune publicité n'est chargée. Règles de Google : https://policies.google.com/technologies/partner-sites"),
           ("Ce qui reste sur ton appareil", "Tes records, tes points, le ballon choisi et le réglage de vitesse sont enregistrés sur ton appareil uniquement. Ils disparaissent si tu supprimes l'app."),
           ("Réseau", "Le jeu se joue hors ligne. Il n'utilise Internet que pour les publicités et pour l'achat Lucarne Pro, traité par Apple."),
           ("Partage", "Le bouton de partage de fin de partie ouvre la feuille de partage d'iOS avec un court texte. Rien n'est envoyé tant que tu ne choisis pas toi-même un destinataire."),
           ("Enfants", "Le jeu ne demande aucune information personnelle. Il contient des publicités et un achat intégré, soumis aux réglages de contrôle parental de l'appareil."),
           ("Contact", "Pour toute question sur cette page :")],
    ),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="Lucarne: You Are the Ball",
        desc="Lucarne is an arcade football game where you are the ball: dodge a whole team, jump the tackles and wind up your shot in the box. On iPhone and iPad.",
        h1="You are the ball.",
        lede="You roll, you jump, you slip between defenders and tuck yourself into the back of the net. Every goal takes you up a level. Leave the pitch and it's over.",
        cta="Free on the App Store",
        cards=[("Simple moves", "Flick to roll, tap to jump. In the box, pull your finger back, aim and let go."),
               ("Further every time", "With every goal, the other team comes back bigger, pressing harder and running faster. There is no last level."),
               ("Moves that count", "Top corner, thunderbolt, volley, tackle dodged, leapfrog: every move scores points and takes you up the ranks."),
               ("Six balls, four stadiums", "Unlock new balls and play at night, at dusk or in broad daylight.")],
        faq_h="Support",
        faq=[("How do I roll the ball?", "Flick your finger in a direction: the ball goes that way, faster for a sharper flick. A finger that stays down and drags slowly does nothing."),
             ("How do I jump?", "Tap the screen without dragging. That is how you clear a sliding tackle."),
             ("How do I shoot?", "Roll into the penalty box: the game freezes. Pull your finger back, aim, then let go. Too hard and the shot sails over the bar."),
             ("The ball is too slow or too fast.", "Open “Settings” on the home screen, or pause the game: a slider sets the ball speed."),
             ("Why does the run end?", "The run is over as soon as the ball fully leaves the pitch. Opponents kick it towards the touchline: slow the ball down before the line."),
             ("How do I replay the tutorial?", "Tap “How to play” on the home screen."),
             ("I can't hear anything.", "Sounds follow the iPhone's silent switch. Turn silent mode off and raise the volume.")],
        contact="A question, a problem? Write to us:",
        p_title="Privacy", p_updated="Last updated:",
        p=[("In short", "Lucarne has no account and asks you for no information. The game is free and shows ads provided by Google AdMob; the Lucarne Pro purchase removes them."),
           ("Advertising", "Between two runs, the game may show an ad provided by Google AdMob. To do so, Google may receive the device's advertising identifier, its IP address (which gives an approximate location), information about the device and how the app is used, and diagnostic data. On first launch you choose whether this data may be used to personalise ads; you can change that choice in Settings > Ad privacy choices, and in the iOS settings (Privacy > Tracking). With Lucarne Pro, no ads are loaded at all. Google's rules: https://policies.google.com/technologies/partner-sites"),
           ("What stays on your device", "Your best scores, your points, the ball you chose and the speed setting are saved on your device only. They are gone if you delete the app."),
           ("Network", "The game plays offline. It only uses the Internet for ads and for the Lucarne Pro purchase, handled by Apple."),
           ("Sharing", "The share button on the end screen opens the iOS share sheet with a short text. Nothing is sent unless you pick a recipient yourself."),
           ("Children", "The game asks for no personal information. It contains ads and one in-app purchase, subject to the device's parental controls."),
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
<meta property="og:image" content="https://foldly.netlify.app/lucarne/icon.png">
<link rel="icon" href="../icon.png">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
<a class="brand" href="./"><img src="../icon.png" width="40" height="40" alt="">Lucarne</a>
<nav><a href="./#support">{t['support']}</a><a href="privacy.html">{t['privacy']}</a><a href="{other}">{t['other_name']}</a></nav>
</header>
{body}
<footer><span>© 2026 Lucarne</span><span><a href="./">Lucarne</a> · <a href="privacy.html">{t['privacy']}</a> · <a href="mailto:{MAIL}">{MAIL}</a></span></footer>
</div>
</body>
</html>
"""


def home(lang):
    t = T[lang]
    cards = "".join(f'<div class="card"><b>{a}</b>{b}</div>' for a, b in t["cards"])
    faq = "".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    body = f"""<section class="hero">
<h1>{t['h1']}</h1>
<p class="lede">{t['lede']}</p>
<span class="pill">{t['cta']}</span>
</section>
<div class="grid">{cards}</div>
<h2 id="support">{t['faq_h']}</h2>
{faq}
<p>{t['contact']} <a href="mailto:{MAIL}">{MAIL}</a></p>"""
    return page(lang, t["title"], t["desc"], body, "")


def privacy(lang):
    t = T[lang]
    parts = "".join(f"<h2>{a}</h2><p>{b}{' <a href=' + chr(34) + 'mailto:' + MAIL + chr(34) + '>' + MAIL + '</a>' if a == 'Contact' else ''}</p>" for a, b in t["p"])
    body = f"""<div class="page">
<h1>{t['p_title']}</h1>
<p>{t['p_updated']} {UPDATED[lang]}</p>
{parts}
</div>"""
    return page(lang, f"{t['p_title']} · Lucarne", t["desc"], body, "privacy.html")


def main():
    for lang in ("fr", "en"):
        os.makedirs(os.path.join(SITE, lang), exist_ok=True)
        with open(os.path.join(SITE, lang, "index.html"), "w", encoding="utf-8") as f:
            f.write(home(lang))
        with open(os.path.join(SITE, lang, "privacy.html"), "w", encoding="utf-8") as f:
            f.write(privacy(lang))
    # La racine renvoie vers la langue du navigateur.
    with open(os.path.join(SITE, "index.html"), "w", encoding="utf-8") as f:
        f.write('<!doctype html><meta charset="utf-8"><title>Lucarne</title><script>location.replace((navigator.language||"en").toLowerCase().indexOf("fr")===0?"fr/":"en/")</script><a href="en/">Lucarne</a>\n')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    print("écrit", os.path.normpath(SITE))


if __name__ == "__main__":
    main()

"""Le site de Punching, nom de code Pichenette (accueil + assistance, confidentialité), en français et en anglais.

python3 pichenette/tools/site.py  -> clapet/tools/site/pichenette/{fr,en}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "pichenette")
ICON = os.path.join(HERE, "..", "Pichenette", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "3 décembre 2026", "en": "December 3, 2026"}

CSS = """
:root{--night:#101A3A;--card:#1A2752;--line:#31407A;--chalk:#FFF7E8;--dim:#B4BEDD;--grass:#FF5A4E;--gold:#FFC83D}
*{box-sizing:border-box}
body{margin:0;background:var(--night);color:var(--chalk);font:17px/1.6 ui-rounded,"SF Pro Rounded","Nunito",system-ui,sans-serif}
a{color:var(--gold)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--chalk);text-decoration:none}
.brand img{border-radius:22%}
nav a{margin-right:14px;font-weight:700;text-decoration:none}
.hero{background:radial-gradient(circle at 50% 0,#2A3C7A,var(--card));border:1px solid var(--line);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--gold)}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto;color:var(--chalk)}
.pill{display:inline-block;margin-top:20px;background:var(--grass);color:#fff;font-weight:800;padding:12px 26px;border-radius:999px;text-decoration:none}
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
        title="Punching : qui est le plus fort ?",
        desc="Punching est la machine à coup de poing de la fête foraine, pour le doigt : le bouton fait descendre le ballon, tu frappes l'écran, l'accéléromètre de l'iPhone note ton coup de 0 à 999.",
        h1="Qui est le plus fort ?",
        lede="Appuie sur le bouton rouge : le ballon descend. Frappe l'écran d'un doigt. L'accéléromètre mesure le choc et la borne te note de 000 à 999. À 999, la cloche sonne.",
        cta="Gratuit sur l'App Store",
        cards=[("Trois coups par partie", "Comme sur les vraies machines : trois coups, le meilleur est retenu, et ton record reste affiché sur la borne."),
               ("Une vraie mesure", "Le choc est lu par l'accéléromètre de l'iPhone, cent fois par seconde. C'est la sécheresse du coup qui fait le score."),
               ("Dix rangs, cinq lieux", "De Poids plume à K.-O., en passant par Uppercut et Marteau-pilon. Salle de boxe, salle d'arcade, fête foraine, toit de la ville ou entrepôt."),
               ("Gratuit", "Pas de compte. Une publicité de temps en temps entre deux parties, jamais pendant tes trois coups ; l'achat Punching Pro les retire pour toujours.")],
        faq_h="Assistance",
        faq=[("Comment jouer ?", "Touche « Jouer », puis le gros bouton rouge : le ballon descend. Tiens ton iPhone dans une main et frappe l'écran d'un doigt de l'autre, n'importe où. Le score s'affiche sur la borne. Une partie compte trois coups."),
             ("Mon score est toujours très bas.", "Le téléphone doit être tenu en main : posé sur une table, il ne bouge pas et il n'y a rien à mesurer. C'est la sécheresse du coup qui compte : un coup bref du bout du doigt, pas une pression."),
             ("Le jeu me dit « Sans secouer ! ».", "Le téléphone bougeait déjà avant le coup. Tiens-le immobile un instant, puis frappe. Ce coup-là ne compte pas dans tes trois coups."),
             ("Est-ce que je peux abîmer mon téléphone ?", "Un coup du bout du doigt ne risque rien. Ne frappe jamais avec le poing ni avec un objet, et tiens bien ton téléphone pour ne pas le faire tomber."),
             ("Les lumières clignotent trop pour moi.", "Pendant que le score monte, les lumières de la borne battent, jamais plus de trois fois par seconde. Pour les arrêter, active « Réduire les animations » dans Réglages, Accessibilité, Mouvement."),
             ("Comment enlever les publicités ?", "Sur l'accueil, touche « Jouer sans pub » sous le bouton Jouer : l'achat unique Punching Pro retire toutes les publicités, pour toujours."),
             ("J'ai acheté Punching Pro et je vois encore des publicités.", "Sur l'accueil, touche « Jouer sans pub », puis « Restaurer mes achats », avec le compte Apple qui a servi à l'achat."),
             ("Comment changer de lieu ?", "Sur l'accueil, touche l'une des cinq pastilles : le décor change aussitôt."),
             ("Je n'entends rien.", "Les sons respectent le bouton silencieux de l'iPhone. Désactive le mode silencieux et monte le volume.")],
        contact="Une question, un problème ? Écris-nous :",
        p_title="Confidentialité", p_updated="Dernière mise à jour :",
        p=[("En bref", "Punching n'a pas de compte et ne te demande aucune information. Le jeu est gratuit et affiche des publicités fournies par Google AdMob ; l'achat Punching Pro les retire."),
           ("Publicités", "Entre deux parties, le jeu peut afficher une publicité fournie par Google AdMob. Pour cela, Google peut recevoir l'identifiant publicitaire de l'appareil, son adresse IP (qui donne une position approximative), des informations sur l'appareil et sur l'usage de l'app, et des données de diagnostic. Au premier lancement, tu choisis si ces données peuvent servir à personnaliser les publicités ; tu peux revenir sur ce choix depuis l'accueil (« Jouer sans pub », puis « Mes choix de publicité », là où la loi le prévoit), et dans les réglages d'iOS (Confidentialité > Suivi). Avec Punching Pro, plus aucune publicité n'est chargée. Règles de Google : https://policies.google.com/technologies/partner-sites"),
           ("L'accéléromètre", "Pour mesurer ton coup de doigt, le jeu lit l'accéléromètre de l'iPhone pendant que tu joues. Ces mesures servent à calculer ton score sur l'instant : elles ne sont ni enregistrées, ni envoyées où que ce soit."),
           ("Ce qui reste sur ton appareil", "Tes records et le lieu choisi sont enregistrés sur ton appareil uniquement. Ils disparaissent si tu supprimes l'app."),
           ("Réseau", "Le jeu se joue hors ligne. Il n'utilise Internet que pour les publicités et pour l'achat Punching Pro, traité par Apple."),
           ("Partage", "Le bouton de partage ouvre la feuille de partage d'iOS avec un court texte. Rien n'est envoyé tant que tu ne choisis pas toi-même un destinataire."),
           ("Enfants", "Le jeu ne demande aucune information personnelle. Il contient des publicités et un achat intégré, soumis aux réglages de contrôle parental de l'appareil."),
           ("Contact", "Pour toute question sur cette page :")],
    ),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="Punching: Who's the Strongest?",
        desc="Punching is the funfair boxing machine, for your finger: the button drops the bag, you hit the screen, and the iPhone's accelerometer scores your hit from 0 to 999.",
        h1="Who's the strongest?",
        lede="Press the red button: the bag drops. Hit the screen with one finger. The accelerometer measures the hit and the cabinet scores you from 000 to 999. At 999, the bell rings.",
        cta="Free on the App Store",
        cards=[("Three hits a game", "Just like the real machines: three hits, the best one counts, and your best score stays lit on the cabinet."),
               ("A real measurement", "The hit is read by the iPhone's accelerometer, a hundred times a second. A sharp hit scores more than a heavy one."),
               ("Ten ranks, five venues", "From Featherweight to Knockout, by way of Uppercut and Pile driver. Boxing gym, arcade, funfair, city rooftop or warehouse."),
               ("Free", "No account. An ad from time to time between two games, never during your three hits; the Punching Pro purchase removes them forever.")],
        faq_h="Support",
        faq=[("How do I play?", "Tap “Play”, then the big red button: the bag drops. Hold your iPhone in one hand and hit the screen with one finger of the other, anywhere. The score shows on the cabinet. A game is three hits."),
             ("My score is always very low.", "The phone has to be held in your hand: lying on a table it does not move, so there is nothing to measure. Sharpness is what counts: a quick tap with your fingertip, not a press."),
             ("The game says “No shaking!”.", "The phone was already moving before the hit. Hold it still for a moment, then hit. That one does not count as one of your three hits."),
             ("Can I damage my phone?", "A fingertip tap is harmless. Never hit the screen with your fist or an object, and hold your phone firmly so you do not drop it."),
             ("The lights flash too much for me.", "While the score counts up, the cabinet's lights pulse, never more than three times a second. To stop them, turn on “Reduce Motion” in Settings, Accessibility, Motion."),
             ("How do I remove the ads?", "On the home screen, tap “Play without ads” under the Play button: the one-time purchase Punching Pro removes all ads, forever."),
             ("I bought Punching Pro and still see ads.", "On the home screen, tap “Play without ads”, then “Restore purchases”, with the Apple account used for the purchase."),
             ("How do I change the venue?", "On the home screen, tap one of the five swatches: the scenery changes right away."),
             ("I can't hear anything.", "Sounds follow the iPhone's silent switch. Turn silent mode off and raise the volume.")],
        contact="A question, a problem? Write to us:",
        p_title="Privacy", p_updated="Last updated:",
        p=[("In short", "Punching has no account and asks you for no information. The game is free and shows ads provided by Google AdMob; the Punching Pro purchase removes them."),
           ("Advertising", "Between two games, the game may show an ad provided by Google AdMob. To do so, Google may receive the device's advertising identifier, its IP address (which gives an approximate location), information about the device and how the app is used, and diagnostic data. On first launch you choose whether this data may be used to personalise ads; you can change that choice from the home screen (“Play without ads”, then “My ad choices”, where the law provides for it), and in the iOS settings (Privacy > Tracking). With Punching Pro, no ads are loaded at all. Google's rules: https://policies.google.com/technologies/partner-sites"),
           ("The accelerometer", "To measure your finger hit, the game reads the iPhone's accelerometer while you play. These readings are used to work out your score on the spot: they are neither saved nor sent anywhere."),
           ("What stays on your device", "Your best scores and the venue you chose are saved on your device only. They are gone if you delete the app."),
           ("Network", "The game is played offline. It uses the Internet only for ads and for the Punching Pro purchase, handled by Apple."),
           ("Sharing", "The share button opens the iOS share sheet with a short text. Nothing is sent unless you pick a recipient yourself."),
           ("Children", "The game asks for no personal information. It contains ads and an in-app purchase, subject to the device's parental control settings."),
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
<meta property="og:image" content="https://foldly.netlify.app/pichenette/icon.png">
<link rel="icon" href="../icon.png">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
<a class="brand" href="./"><img src="../icon.png" width="40" height="40" alt="">Punching</a>
<nav><a href="./#support">{t['support']}</a><a href="privacy.html">{t['privacy']}</a><a href="{other}">{t['other_name']}</a></nav>
</header>
{body}
<footer><span>© 2026 Punching</span><span><a href="./">Punching</a> · <a href="privacy.html">{t['privacy']}</a> · <a href="mailto:{MAIL}">{MAIL}</a></span></footer>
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
    return page(lang, f"{t['p_title']} · Punching", t["desc"], body, "privacy.html")


def main():
    for lang in ("fr", "en"):
        os.makedirs(os.path.join(SITE, lang), exist_ok=True)
        with open(os.path.join(SITE, lang, "index.html"), "w", encoding="utf-8") as f:
            f.write(home(lang))
        with open(os.path.join(SITE, lang, "privacy.html"), "w", encoding="utf-8") as f:
            f.write(privacy(lang))
    # La racine renvoie vers la langue du navigateur.
    with open(os.path.join(SITE, "index.html"), "w", encoding="utf-8") as f:
        f.write('<!doctype html><meta charset="utf-8"><title>Punching</title><script>location.replace((navigator.language||"en").toLowerCase().indexOf("fr")===0?"fr/":"en/")</script><a href="en/">Punching</a>\n')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    print("écrit", os.path.normpath(SITE))


if __name__ == "__main__":
    main()

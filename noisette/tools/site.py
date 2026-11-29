"""Le site de ButterPanic (accueil + assistance, confidentialité), en français et en anglais.

python3 noisette/tools/site.py  -> clapet/tools/site/butterpanic/{fr,en}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
"""
import os, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "butterpanic")
ICON = os.path.join(HERE, "..", "Noisette", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
HERO = os.path.join(HERE, "..", "store", "site-hero.jpg")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "29 novembre 2026", "en": "November 29, 2026"}

CSS = """
:root{--stove:#17181B;--card:#24262B;--line:#3A3D44;--cream:#FFF6DE;--dim:#B9B3A6;--butter:#FFD75E;--deep:#E5A823;--night:#2A1E05}
*{box-sizing:border-box}
body{margin:0;background:var(--stove);color:var(--cream);font:17px/1.6 ui-rounded,"SF Pro Rounded","Hiragino Maru Gothic ProN","Nunito",system-ui,sans-serif}
a{color:var(--butter)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--cream);text-decoration:none}
.brand img{border-radius:22%}
nav a{margin-right:14px;font-weight:700;text-decoration:none}
.hero{background:radial-gradient(circle at 50% 0,#33363D,var(--card));border:1px solid var(--line);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
.hero img.shot{display:block;max-width:100%;width:520px;margin:26px auto 0;border-radius:24px;box-shadow:0 14px 40px rgba(0,0,0,.5)}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--butter)}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto;color:var(--cream)}
.pill{display:inline-block;margin-top:20px;background:var(--butter);color:var(--night);font-weight:800;padding:12px 26px;border-radius:999px;text-decoration:none}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:18px 20px;color:var(--dim)}
.card b{display:block;font-size:18px;margin-bottom:4px;color:var(--cream)}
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
        title="ButterPanic : incline, fais fondre, nappe tout",
        desc="ButterPanic est un jeu d'adresse au gyroscope : incline ton téléphone comme une poêle pour faire glisser le beurre et napper tout le fond. Sur iPhone, iPad et iPhone Duo.",
        h1="Incline. Fais fondre. Nappe tout.",
        lede="Ton téléphone devient une poêle. Incline-le : le beurre glisse, fond et nappe le fond. Plus vite tu nappes tout, plus tu gagnes d'étoiles.",
        cta="Gratuit sur l'App Store",
        cards=[("Tout au gyroscope", "Aucun bouton pendant la partie : la poêle à l'écran suit ta main, et tu sens le beurre glisser grâce aux vibrations."),
               ("Douze poêles", "Wok creux, poêle bombée, gril à rainures, moule à savarin, tomate cerise qui roule, réchaud bancal : chaque poêle a son piège."),
               ("Quatre ingrédients", "Le beurre, le miel lent et collant, le chocolat qui fige dès qu'il s'arrête, l'huile qui file partout."),
               ("Contre la montre", "Enchaîne les poêles sur un seul chrono et vise le classement mondial Game Center.")],
        faq_h="Assistance",
        faq=[("Le beurre part tout seul d'un côté.", "Tiens ton appareil comme tu veux jouer, puis touche « Recentrer » : cette position devient « la poêle à plat ». Le jeu fait ce réglage tout seul quand tu touches « C'est parti ! »."),
             ("Je n'entends rien.", "Les sons respectent le bouton silencieux de l'iPhone. Désactive le mode silencieux et monte le volume."),
             ("Le chocolat ne bouge plus.", "C'est normal : le chocolat fige dès qu'il s'arrête. Donne un coup sec en inclinant franchement pour le décoller."),
             ("J'ai changé d'appareil : où est mon Pass ?", "Touche une poêle ou un ingrédient marqué « Pass », puis « Restaurer l'achat » en bas de l'écran."),
             ("Je ne vois pas le classement.", "Le classement utilise Game Center. Connecte-toi dans l'app Réglages > Game Center, puis touche le trophée dans « Contre la montre »."),
             ("Puis-je jouer sans incliner l'appareil ?", "Oui : fais glisser ton doigt sur la poêle, elle s'incline dans ce sens.")],
        contact="Une question, un souci ? Écris-nous :",
        p_title="ButterPanic : confidentialité",
        p_short="ButterPanic ne collecte aucune donnée. Pas de compte, pas de publicité, pas de statistiques, aucun service tiers.",
        p=[("Les capteurs de mouvement", "Le jeu lit l'inclinaison de ton appareil (gyroscope et accéléromètre) pour faire glisser le beurre. Ces mesures servent uniquement pendant la partie, sur ton appareil. Elles ne sont ni enregistrées ni envoyées."),
           ("Sur ton appareil", "Tes records, tes étoiles et ton réglage d'ingrédient restent sur ton appareil. Ils n'en sortent jamais."),
           ("Game Center", "Si tu es connecté à Game Center, tes temps du contre-la-montre sont envoyés à Apple pour figurer dans le classement, sous ton pseudo Game Center. Ce service est géré par Apple, selon sa propre politique de confidentialité. Sans connexion à Game Center, rien n'est envoyé."),
           ("Achat", "L'achat du Pass ButterPanic est géré par Apple. Nous ne recevons aucune information de paiement."),
           ("Enfants", "Le jeu ne demande aucune information personnelle et ne contient ni publicité ni lien vers des réseaux sociaux."),
           ("Ce site", "Ce site n'utilise ni cookies ni traceurs.")],
        contact_h="Contact", updated="Mis à jour le", made="Pour iPhone, iPad et iPhone Duo. © 2026"),
    "en": dict(
        other="fr", other_name="Français", privacy="Privacy", support="Support",
        title="ButterPanic: tilt, melt, coat it all",
        desc="ButterPanic is a gyroscope skill game: tilt your phone like a pan to slide the butter and coat the whole bottom. On iPhone, iPad and iPhone Duo.",
        h1="Tilt. Melt. Coat it all.",
        lede="Your phone becomes a pan. Tilt it: the butter slides, melts and coats the bottom. The faster you coat it all, the more stars you earn.",
        cta="Free on the App Store",
        cards=[("All gyroscope", "No buttons while you play: the pan on screen follows your hand, and you feel the butter slide through the haptics."),
               ("Twelve pans", "Curved wok, warped pan, ridged grill, ring mould, rolling cherry tomato, wobbly stove: every pan has its trick."),
               ("Four ingredients", "Butter, slow sticky honey, chocolate that sets the moment it stops, and oil that shoots everywhere."),
               ("Time attack", "Chain the pans on a single clock and climb the Game Center world ranking.")],
        faq_h="Support",
        faq=[("The butter drifts to one side on its own.", "Hold your device the way you want to play, then tap “Recentre”: that position becomes “pan held flat”. The game does this by itself when you tap “Let's go!”."),
             ("I hear nothing.", "Sounds respect the iPhone silent switch. Turn silent mode off and raise the volume."),
             ("The chocolate will not move.", "That is by design: chocolate sets as soon as it stops. Give it a sharp tilt to break it free."),
             ("I changed device: where is my Pass?", "Tap a pan or an ingredient marked “Pass”, then “Restore purchase” at the bottom of the screen."),
             ("I cannot see the ranking.", "The ranking uses Game Center. Sign in under Settings > Game Center, then tap the trophy in “Time attack”."),
             ("Can I play without tilting the device?", "Yes: drag your finger on the pan and it tilts that way.")],
        contact="A question or a problem? Write to us:",
        p_title="ButterPanic: privacy",
        p_short="ButterPanic collects no data. No account, no ads, no analytics, no third-party service.",
        p=[("Motion sensors", "The game reads the tilt of your device (gyroscope and accelerometer) to slide the butter. These readings are used only while you play, on your device. They are neither stored nor sent anywhere."),
           ("On your device", "Your best times, stars and ingredient choice stay on your device. They never leave it."),
           ("Game Center", "If you are signed in to Game Center, your time-attack times are sent to Apple to appear on the leaderboard under your Game Center nickname. That service is run by Apple under its own privacy policy. If you are not signed in to Game Center, nothing is sent."),
           ("Purchase", "The ButterPanic Pass purchase is handled by Apple. We receive no payment information."),
           ("Children", "The game asks for no personal information and contains no ads and no links to social networks."),
           ("This site", "This site uses no cookies and no trackers.")],
        contact_h="Contact", updated="Updated", made="For iPhone, iPad and iPhone Duo. © 2026"),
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
<meta name="theme-color" content="#17181B">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{t['p_short'] if privacy else t['desc']}">
<meta property="og:image" content="https://foldly.netlify.app/butterpanic/icon.png">
<link rel="icon" href="../icon.png">
<link rel="apple-touch-icon" href="../icon.png">
<link rel="alternate" hreflang="{t['other']}" href="{other}">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
  <a class="brand" href="./"><img src="../icon.png" alt="" width="40" height="40">ButterPanic</a>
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
        '<!doctype html><meta charset="utf-8"><title>ButterPanic</title>'
        '<script>location.replace((navigator.language||"en").startsWith("fr")?"fr/":"en/")</script><a href="en/">ButterPanic</a>')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    if os.path.exists(HERO):
        shutil.copyfile(HERO, os.path.join(SITE, "hero.jpg"))
    print("site écrit dans", os.path.normpath(SITE))


if __name__ == "__main__":
    main()

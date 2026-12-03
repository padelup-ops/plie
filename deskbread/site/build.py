#!/usr/bin/env python3
"""Construit le site de Deskbread (dossier public/) à partir des textes ci-dessous.

    python3 build.py

Pour changer le nom du produit, l'adresse du site ou l'e-mail de contact, modifier les
trois constantes qui suivent, relancer ce script, puis publier le dossier public/.
"""
import html
import shutil
from pathlib import Path

NAME = "Deskbread"
SITE = "https://deskbread.netlify.app"
EMAIL = "hfreecsapple@gmail.com"
YEAR = "2026"

HERE = Path(__file__).parent
SRC = HERE / "src"
OUT = HERE / "public"

# Couleurs proposées au vote dans le formulaire : (valeur envoyée, teinte, nom français, nom anglais).
COLORS = [
    ("black", "#23252B", "Noir", "Black"),
    ("chalk", "#F4F1EA", "Craie", "Chalk"),
    ("cobalt", "#2438E8", "Cobalt", "Cobalt"),
    ("citron", "#DDF247", "Citron", "Citron"),
    ("coral", "#FF6F59", "Corail", "Coral"),
    ("forest", "#1F6B4E", "Sapin", "Forest"),
]

T = {
    "fr": {
        "home": "/fr/",
        "other": ("/", "EN", "English version"),
        "privacy": "/fr/confidentialite/",
        "thanks": "/fr/merci",
        "title": f"{NAME} : le patin qui empêche l’iPhone Duo de basculer",
        "desc": f"{NAME} est un petit patin en caoutchouc qui se colle au dos de l’iPhone Duo et l’empêche de basculer sur son bloc photo quand il est posé à plat. Inscrivez-vous pour être prévenu de la sortie.",
        "skip": "Aller au contenu",
        "nav_cta": "Me prévenir",
        "eyebrow": "Pour iPhone Duo",
        "h1": "Votre Duo, enfin calé<i>.</i>",
        "lede": f"Posé à plat, l’iPhone Duo bascule sur son bloc photo dès qu’on touche l’écran. {NAME} est un petit patin qui le tient immobile.",
        "demo_label": f"Rendu 3D : un iPhone Duo posé à plat sur un bureau, avec et sans {NAME}",
        "seg_off": "Sans",
        "seg_on": "Avec",
        "seg_legend": f"Avec ou sans {NAME}",
        "color_legend": "Couleur du patin",
        "hint": "Touchez l’écran pour tester",
        "rocks": "Ça bascule.",
        "steady": "Rien ne bouge.",
        "note": f"Rendu 3D. {NAME} est en cours de mise au point : le produit final peut différer.",
        "alts": [
            "Rendu 3D : le dos d’un iPhone Duo, avec le bloc photo en relief dans le coin du haut",
            f"Rendu 3D : le dos d’un iPhone Duo ouvert, avec un {NAME} bleu collé sous les caméras, dans le coin du bas",
            f"Rendu 3D : gros plan sur {NAME}, sous le coin d’un iPhone Duo posé sur un bureau",
        ],
        "how_h2": "Un patin, et ça ne bouge plus.",
        "steps": [
            ("Le bloc photo dépasse", "Posé à plat, le Duo repose sur ses objectifs. Un coin reste en l’air."),
            ("Un patin comble le vide", f"{NAME} se colle au dos, sous les caméras."),
            ("Il reste en place", "Vous tapez, l’écran ne bouge plus."),
        ],
        "join_h2": "Soyez prévenu de la sortie<i>.</i>",
        "join_intro": f"{NAME} n’est pas encore en vente. Laissez votre e-mail : nous vous écrirons à l’ouverture des commandes.",
        "f_email": "Votre e-mail",
        "f_email_ph": "vous@exemple.fr",
        "picked": "Couleur choisie :",
        "submit": "Me prévenir",
        "fine": f"Votre e-mail sert uniquement à vous prévenir de la sortie de {NAME}. Il est supprimé sur simple demande.",
        "privacy_link": "Confidentialité",
        "done_h": "C’est noté.",
        "done_p": "Nous vous écrirons dès l’ouverture des commandes.",
        "error": f"L’envoi n’a pas abouti. Réessayez, ou écrivez-nous à {EMAIL}.",
        "hp": "Ne remplissez pas ce champ",
        "faq_h2": "Questions",
        "faq": [
            (f"Qu’est-ce que {NAME} ?", f"Un petit patin en caoutchouc autocollant, avec un petit visage, pour le dos de l’iPhone Duo. Il empêche le téléphone de basculer sur son bloc photo quand il est posé à plat."),
            ("Quand sera-t-il disponible ?", f"{NAME} est en cours de mise au point et nous n’annonçons pas encore de date. Les inscrits à la liste la recevront en premier."),
            ("Combien coûtera-t-il ?", "Le prix sera communiqué à l’ouverture des commandes, d’abord aux inscrits."),
            ("Où livrerez-vous ?", "En France et aux États-Unis pour commencer."),
            ("Que faites-vous de mon e-mail ?", f"Il sert uniquement à vous prévenir de la sortie de {NAME}. Il n’est ni vendu ni partagé, et vous pouvez demander sa suppression à tout moment à {EMAIL}."),
        ],
        "legal": f"iPhone est une marque d’Apple Inc. {NAME} est un produit indépendant, qui n’est ni fabriqué, ni approuvé, ni parrainé par Apple.",
        "contact": "Contact",
        "back": "Retour à l’accueil",
        "thanks_title": "Merci",
        "p_title": "Confidentialité",
        "p_updated": "Mis à jour le 3 décembre 2026.",
        "p_sections": [
            ("En bref", [f"Ce site ne dépose aucun cookie et n’utilise aucun outil de mesure d’audience ni de publicité. Il ne collecte que ce que vous saisissez dans le formulaire d’inscription."]),
            ("Ce que nous collectons", ["Si vous vous inscrivez à la liste d’attente : votre adresse e-mail, la couleur choisie dans la démonstration et la langue de la page."]),
            ("À quoi cela sert", [f"Votre e-mail sert à vous prévenir de l’ouverture des commandes de {NAME}. La couleur choisie sert à décider de celles que nous fabriquerons. Le traitement repose sur votre consentement, donné en envoyant le formulaire."]),
            ("Où sont conservées vos réponses", ["Chez notre hébergeur, Netlify, Inc. (États-Unis), qui reçoit les formulaires du site et les filtre contre le spam. Comme tout hébergeur, Netlify traite aussi l’adresse IP des visiteurs dans ses journaux techniques. Vos réponses ne sont ni vendues ni partagées avec d’autres tiers."]),
            ("Combien de temps", [f"Jusqu’à l’ouverture des commandes de {NAME}, puis douze mois au plus, sauf si vous demandez leur suppression avant."]),
            ("Vos droits", [f"Vous pouvez demander à consulter, corriger ou supprimer vos données, ou retirer votre consentement, en écrivant à {EMAIL}. Si vous êtes dans l’Union européenne, vous pouvez aussi saisir l’autorité de protection des données de votre pays (en France, la CNIL)."]),
            ("Contact", [EMAIL]),
        ],
    },
    "en": {
        "home": "/",
        "other": ("/fr/", "FR", "Version française"),
        "privacy": "/privacy/",
        "thanks": "/thanks",
        "title": f"{NAME}: the foot that stops iPhone Duo from rocking",
        "desc": f"{NAME} is a small rubber foot that sticks to the back of iPhone Duo and stops it from rocking on its camera bump when it lies flat. Sign up to hear when it’s available.",
        "skip": "Skip to content",
        "nav_cta": "Get notified",
        "eyebrow": "For iPhone Duo",
        "h1": "Your Duo, finally steady<i>.</i>",
        "lede": f"Lay an iPhone Duo flat and it rocks on its camera bump every time you touch the screen. {NAME} is a small foot that keeps it still.",
        "demo_label": f"3D render: an iPhone Duo lying flat on a desk, with and without {NAME}",
        "seg_off": "Without",
        "seg_on": "With",
        "seg_legend": f"With or without {NAME}",
        "color_legend": "Foot color",
        "hint": "Tap the screen to try it",
        "rocks": "It rocks.",
        "steady": "Nothing moves.",
        "note": f"3D render. {NAME} is still in development: the final product may differ.",
        "alts": [
            "3D render: the back of an iPhone Duo, with the raised camera bump in the top corner",
            f"3D render: the back of an open iPhone Duo with a blue {NAME} stuck below the cameras, in the bottom corner",
            f"3D render: close-up of {NAME} under the corner of an iPhone Duo on a desk",
        ],
        "how_h2": "One small foot. No more rocking.",
        "steps": [
            ("The camera bump sticks out", "Lying flat, the Duo rests on its lenses. One corner hangs in the air."),
            ("A foot fills the gap", f"{NAME} sticks to the back, below the cameras."),
            ("It stays put", "You tap, and the screen no longer moves."),
        ],
        "join_h2": "Hear about it first<i>.</i>",
        "join_intro": f"{NAME} isn’t on sale yet. Leave your email and we’ll write to you when orders open.",
        "f_email": "Your email",
        "f_email_ph": "you@example.com",
        "picked": "Color picked:",
        "submit": "Notify me",
        "fine": f"We use your email only to tell you when {NAME} is available. Ask us and we’ll delete it.",
        "privacy_link": "Privacy",
        "done_h": "You’re on the list.",
        "done_p": "We’ll write to you as soon as orders open.",
        "error": f"That didn’t go through. Please try again, or write to {EMAIL}.",
        "hp": "Leave this field empty",
        "faq_h2": "Questions",
        "faq": [
            (f"What is {NAME}?", f"A small self-adhesive rubber foot with a little face, for the back of iPhone Duo. It stops the phone from rocking on its camera bump when it lies flat."),
            ("When will it be available?", f"{NAME} is still in development and we aren’t announcing a date yet. People on the list will get it first."),
            ("How much will it cost?", "We’ll share the price when orders open, with the people on the list first."),
            ("Where will you ship?", "France and the United States to begin with."),
            ("What do you do with my email?", f"We use it only to tell you when {NAME} is available. We don’t sell or share it, and you can ask us to delete it any time at {EMAIL}."),
        ],
        "legal": f"iPhone is a trademark of Apple Inc. {NAME} is an independent product. It is not made, approved or sponsored by Apple.",
        "contact": "Contact",
        "back": "Back to the home page",
        "thanks_title": "Thank you",
        "p_title": "Privacy",
        "p_updated": "Updated December 3, 2026.",
        "p_sections": [
            ("In short", ["This site sets no cookies and uses no analytics or advertising tools. It collects only what you type into the sign-up form."]),
            ("What we collect", ["If you join the waitlist: your email address, the color you picked in the demo and the language of the page."]),
            ("What it’s for", [f"We use your email to tell you when orders for {NAME} open. The color you picked helps us decide which ones to make. We rely on your consent, which you give by sending the form."]),
            ("Where your answers are kept", ["With our hosting provider, Netlify, Inc. (United States), which receives the site’s forms and filters them for spam. Like any host, Netlify also processes visitors’ IP addresses in its technical logs. We don’t sell your answers or share them with anyone else."]),
            ("How long", [f"Until orders for {NAME} open, then for twelve months at most, unless you ask us to delete them sooner."]),
            ("Your rights", [f"You can ask to see, correct or delete your data, or withdraw your consent, by writing to {EMAIL}. If you are in the European Union, you can also contact your country’s data protection authority."]),
            ("Contact", [EMAIL]),
        ],
    },
}

MARK = '<svg viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="9" fill="#14161B"/><path d="M6 23v-2.5C6 14.7 10.5 10 16 10s10 4.7 10 10.5V23z" fill="#DDF247"/></svg>'
ARROW = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M3 8h9M8.5 4l4 4-4 4"/></svg>'


def e(s):
    return html.escape(s, quote=True)


def head(lang, t, path, title, desc, index=True):
    alt = ""
    if index:
        alt = (
            f'<link rel="canonical" href="{SITE}{path}">\n'
            f'<link rel="alternate" hreflang="en" href="{SITE}/">\n'
            f'<link rel="alternate" hreflang="fr" href="{SITE}/fr/">\n'
            f'<link rel="alternate" hreflang="x-default" href="{SITE}/">\n'
            f'<meta property="og:type" content="website">\n'
            f'<meta property="og:site_name" content="{e(NAME)}">\n'
            f'<meta property="og:title" content="{e(title)}">\n'
            f'<meta property="og:description" content="{e(desc)}">\n'
            f'<meta property="og:url" content="{SITE}{path}">\n'
            f'<meta property="og:image" content="{SITE}/og-{lang}.png">\n'
            f'<meta property="og:locale" content="{"fr_FR" if lang == "fr" else "en_US"}">\n'
            f'<meta name="twitter:card" content="summary_large_image">\n'
        )
    else:
        alt = '<meta name="robots" content="noindex">\n'
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<meta name="theme-color" content="#F3EFE6">
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="preload" href="/assets/fonts/bricolage-grotesque-latin-wght-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="/assets/fonts/instrument-sans-latin-wght-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="/assets/site.css">
{alt}</head>
"""


def header(t, links=True):
    href, code, label = t["other"]
    nav = ""
    cta = ""
    if links:
        cta = f'<a class="btn small" href="#liste">{t["nav_cta"]}</a>'
    return f"""<a class="skip" href="#main">{t["skip"]}</a>
<header class="top">
  <div class="wrap top-in">
    <a class="brand" href="{t["home"]}">{MARK}{e(NAME)}</a>
    {nav}
    <a class="lang" href="{href}" hreflang="{code.lower()}" aria-label="{label}">{code}</a>
    {cta}
  </div>
</header>
"""


def footer(t):
    href, code, label = t["other"]
    return f"""<footer class="foot">
  <div class="wrap">
    <div class="foot-in">
      <a class="brand" href="{t["home"]}">{MARK}{e(NAME)}</a>
      <span>© {YEAR} {e(NAME)}</span>
      <nav aria-label="Liens"><a href="{t["privacy"]}">{t["privacy_link"]}</a><a href="mailto:{EMAIL}">{t["contact"]}</a><a href="{href}" hreflang="{code.lower()}">{label}</a></nav>
    </div>
    <p class="legal">{t["legal"]}</p>
  </div>
</footer>
"""


def demo(lang, t):
    swatches = "".join(
        f'<label title="{e(fr if lang == "fr" else en)}"><input type="radio" name="tint" value="{v}" data-label="{e(fr if lang == "fr" else en)}"{" checked" if v == "citron" else ""}><span style="--c:{c}"></span><b class="hp">{e(fr if lang == "fr" else en)}</b></label>'
        for v, c, fr, en in COLORS
    )
    return f"""<div class="tester" id="test" data-demo data-on="0" data-rocks="{e(t["rocks"])}" data-steady="{e(t["steady"])}">
  <div class="stage">
    <video data-clip="0" muted playsinline preload="auto" aria-label="{e(t["demo_label"])}" poster="/assets/media/rock.jpg" src="/assets/media/rock.mp4"></video>
    <video data-clip="1" muted playsinline preload="auto" aria-label="{e(t["demo_label"])}" poster="/assets/media/steady-citron.jpg" src="/assets/media/steady-citron.mp4"></video>
    <img class="loupe" src="/assets/media/loupe-citron.jpg" width="480" height="480" alt="">
    <p class="status" data-status aria-live="polite"></p>
    <button class="hint" type="button" data-tap><i></i>{t["hint"]}</button>
  </div>
  <div class="bar">
    <fieldset class="seg">
      <legend class="hp">{t["seg_legend"]}</legend>
      <label><input type="radio" name="demo" value="0" checked><span>{t["seg_off"]}</span></label><label><input type="radio" name="demo" value="1"><span>{t["seg_on"]}</span></label>
    </fieldset>
    <fieldset class="tints">
      <legend class="hp">{t["color_legend"]}</legend>
      {swatches}
    </fieldset>
  </div>
  <p class="note">{t["note"]}</p>
</div>"""


def form(lang, t):
    return f"""<div class="form" data-form data-error="{e(t["error"])}">
  <form name="waitlist" method="POST" action="{t["thanks"]}" data-netlify="true" netlify-honeypot="bot-field">
    <p class="hp"><label>{t["hp"]} <input name="bot-field" tabindex="-1" autocomplete="off"></label></p>
    <input type="hidden" name="lang" value="{lang}">
    <input type="hidden" name="color" value="citron">
    <div class="row">
      <label class="hp" for="email">{t["f_email"]}</label>
      <input id="email" type="email" name="email" required autocomplete="email" inputmode="email" placeholder="{t["f_email_ph"]}">
      <button class="btn" type="submit">{t["submit"]}{ARROW}</button>
    </div>
    <p class="msg" role="alert"></p>
    <p class="fine"><span class="picked">{t["picked"]} <b data-picked>Citron</b>.</span> {t["fine"]} <a href="{t["privacy"]}">{t["privacy_link"]}</a></p>
  </form>
  <div class="done" tabindex="-1" role="status">
    <h3>{t["done_h"]}</h3>
    <p>{t["done_p"]}</p>
  </div>
</div>"""


def home(lang):
    t = T[lang]
    steps = "".join(
        f'<li><img src="/assets/media/{img}.jpg" width="800" height="600" loading="lazy" alt="{e(alt)}"><h3>{h}</h3><p>{p}</p></li>'
        for (h, p), img, alt in zip(t["steps"], ("bump", "back", "detail"), t["alts"])
    )
    faq = "".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    return (
        head(lang, t, t["home"], t["title"], t["desc"])
        + f"""<body>
{header(t)}
<main id="main">
  <section class="hero">
    <div class="wrap">
      <p class="eyebrow">{t["eyebrow"]}</p>
      <h1>{t["h1"]}</h1>
      <p class="lede">{t["lede"]}</p>
      {demo(lang, t)}
    </div>
  </section>

  <section class="join" id="liste" aria-labelledby="join-h">
    <div class="wrap">
      <h2 id="join-h">{t["join_h2"]}</h2>
      <p class="intro">{t["join_intro"]}</p>
      {form(lang, t)}
    </div>
  </section>

  <section class="sec" aria-labelledby="how-h">
    <div class="wrap">
      <h2 id="how-h">{t["how_h2"]}</h2>
      <ol class="steps">{steps}</ol>
    </div>
  </section>

  <section class="sec faq" id="questions" aria-labelledby="faq-h">
    <div class="wrap faq-grid">
      <h2 id="faq-h">{t["faq_h2"]}</h2>
      <div>{faq}</div>
    </div>
  </section>
</main>
{footer(t)}<script src="/assets/site.js" defer></script>
</body>
</html>
"""
    )


def privacy(lang):
    t = T[lang]
    body = ""
    for h, paras in t["p_sections"]:
        body += f"<h2>{h}</h2>" + "".join(
            f'<p><a href="mailto:{p}">{p}</a></p>' if p == EMAIL else f"<p>{p}</p>" for p in paras
        )
    title = f'{t["p_title"]} · {NAME}'
    return (
        head(lang, t, t["privacy"], title, t["p_sections"][0][1][0], index=False)
        + f"""<body>
{header(t, links=False)}
<main id="main" class="prose">
  <h1>{t["p_title"]}</h1>
  {body}
  <p class="upd">{t["p_updated"]}</p>
  <p class="upd"><a href="{t["home"]}">{t["back"]}</a></p>
</main>
{footer(t)}</body>
</html>
"""
    )


def thanks(lang):
    t = T[lang]
    title = f'{t["thanks_title"]} · {NAME}'
    return (
        head(lang, t, t["thanks"], title, t["done_p"], index=False)
        + f"""<body>
{header(t, links=False)}
<main id="main" class="prose">
  <h1>{t["done_h"]}</h1>
  <p>{t["done_p"]}</p>
  <p class="upd"><a href="{t["home"]}">{t["back"]}</a></p>
</main>
{footer(t)}</body>
</html>
"""
    )


def write(rel, text):
    p = OUT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def main():
    keep = {n: (OUT / n).read_bytes() for n in ("og-fr.png", "og-en.png") if (OUT / n).exists()}
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "assets" / "fonts").mkdir(parents=True)
    for n, b in keep.items():
        (OUT / n).write_bytes(b)
    shutil.copy(SRC / "site.css", OUT / "assets" / "site.css")
    shutil.copy(SRC / "site.js", OUT / "assets" / "site.js")
    for f in (SRC / "fonts").iterdir():
        shutil.copy(f, OUT / "assets" / "fonts" / f.name)
    shutil.copytree(SRC / "media", OUT / "assets" / "media")
    write("icon.svg", MARK.replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ').replace(' aria-hidden="true"', ""))
    write("index.html", home("en"))
    write("fr/index.html", home("fr"))
    write("privacy/index.html", privacy("en"))
    write("fr/confidentialite/index.html", privacy("fr"))
    write("thanks.html", thanks("en"))
    write("fr/merci.html", thanks("fr"))
    # Les mêmes règles que netlify.toml, pour une mise en ligne directe du dossier public/.
    write("_redirects", "/  /fr/  302!  Language=fr\n")
    write("_headers", "/assets/fonts/*\n  Cache-Control: public, max-age=31536000, immutable\n")
    write("robots.txt", f"User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n")
    write(
        "sitemap.xml",
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        f"<url><loc>{SITE}/</loc></url>\n<url><loc>{SITE}/fr/</loc></url>\n</urlset>\n",
    )
    print("public/ :", ", ".join(sorted(str(p.relative_to(OUT)) for p in OUT.rglob("*") if p.is_file())))


if __name__ == "__main__":
    main()

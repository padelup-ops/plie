#!/usr/bin/env python3
"""Construit le site de Cale (dossier public/) à partir des textes ci-dessous.

    python3 build.py

Pour changer le nom du produit, l'adresse du site ou l'e-mail de contact, modifier les
trois constantes qui suivent, relancer ce script, puis publier le dossier public/.
"""
import html
import shutil
from pathlib import Path

NAME = "Cale"
SITE = "https://cale-duo.netlify.app"
EMAIL = "hfreecsapple@gmail.com"
YEAR = "2026"

HERE = Path(__file__).parent
SRC = HERE / "src"
OUT = HERE / "public"

# Couleurs proposées au vote dans le formulaire : (valeur envoyée, teinte, nom français, nom anglais).
COLORS = [
    ("black", "#1B1D22", "Noir", "Black"),
    ("chalk", "#F4F1EA", "Craie", "Chalk"),
    ("cobalt", "#2438E8", "Cobalt", "Cobalt"),
    ("citron", "#DDF247", "Citron", "Citron"),
    ("coral", "#FF6F59", "Corail", "Coral"),
    ("forest", "#1F5D45", "Sapin", "Forest"),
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
        "nav_demo": "Comment ça marche",
        "nav_faq": "Questions",
        "nav_cta": "Me prévenir",
        "eyebrow": "Pour iPhone Duo",
        "h1": "Votre Duo, enfin calé<i>.</i>",
        "lede": f"Posé à plat sur un bureau, l’iPhone Duo bascule sur son bloc photo <b>dès qu’on touche l’écran.</b> {NAME} est un petit patin en caoutchouc qui se colle au dos et le tient immobile.",
        "cta": "Me prévenir de la sortie",
        "cta2": "Voir comment ça marche",
        "state": f"{NAME} est en cours de mise au point. Les inscrits seront les premiers prévenus de l’ouverture des commandes.",
        "demo_label": f"Rendu 3D : un iPhone Duo posé à plat sur un bureau, avec et sans {NAME}",
        "seg_off": f"Sans {NAME}",
        "seg_on": f"Avec {NAME}",
        "seg_legend": "Choisir la situation",
        "tap": "Toucher l’écran",
        "idle": "Touchez l’écran.",
        "rocks": "Ça bascule.",
        "steady": "Rien ne bouge.",
        "note": f"Rendu 3D. {NAME} est en cours de mise au point : le produit final peut différer.",
        "alts": [
            "Rendu 3D : un iPhone Duo posé à plat, vu au ras du bureau, en appui sur son bloc photo",
            f"Rendu 3D : le dos d’un iPhone Duo ouvert, avec {NAME} collé sous les caméras, dans le coin du bas",
            f"Rendu 3D : gros plan sur {NAME}, sous le coin d’un iPhone Duo posé sur un bureau",
        ],
        "how_h2": "Un patin, et ça ne bouge plus.",
        "steps": [
            ("Le bloc photo dépasse", "Le dos du Duo n’est pas plat. Sur un bureau, il repose sur ses objectifs, et un coin reste en l’air."),
            ("Un patin comble le vide", f"{NAME} se colle au dos, sous les caméras, et donne au téléphone l’appui qui lui manquait."),
            ("Vous tapez, il reste en place", "Écrire, dessiner ou jouer, le téléphone à plat sur la table : l’écran ne bouge plus sous le doigt."),
        ],
        "join_h2": "Soyez prévenu <i>en premier.</i>",
        "join_intro": f"{NAME} n’est pas encore en vente. Laissez votre e-mail : nous vous écrirons à l’ouverture des commandes, avec le prix et la date de livraison.",
        "f_email": "Votre e-mail",
        "f_email_ph": "vous@exemple.fr",
        "f_country": "Où faudrait-il vous livrer ?",
        "countries": [("FR", "France"), ("US", "États-Unis"), ("other", "Un autre pays")],
        "f_color": "Quelle couleur vous plairait ?",
        "f_case": "Votre Duo est-il dans une coque ?",
        "optional": "(facultatif)",
        "yes": "Oui",
        "no": "Non",
        "submit": "M’inscrire",
        "fine": f"Votre e-mail sert uniquement à vous prévenir de la sortie de {NAME}. Il est supprimé sur simple demande.",
        "privacy_link": "Confidentialité",
        "done_h": "C’est noté.",
        "done_p": "Nous vous écrirons dès l’ouverture des commandes.",
        "error": f"L’envoi n’a pas abouti. Réessayez, ou écrivez-nous à {EMAIL}.",
        "hp": "Ne remplissez pas ce champ",
        "faq_h2": "Questions",
        "faq": [
            (f"Qu’est-ce que {NAME} ?", f"Un petit patin en caoutchouc autocollant pour le dos de l’iPhone Duo. Il empêche le téléphone de basculer sur son bloc photo quand il est posé à plat."),
            ("Quand sera-t-il disponible ?", f"{NAME} est en cours de mise au point et nous n’annonçons pas encore de date. Les inscrits à la liste la recevront en premier."),
            ("Combien coûtera-t-il ?", "Le prix sera communiqué à l’ouverture des commandes, d’abord aux inscrits."),
            ("Où livrerez-vous ?", "En France et aux États-Unis pour commencer. Indiquez votre pays en vous inscrivant : c’est ce qui décidera des suivants."),
            ("Et si mon Duo est dans une coque ?", "Dites-le-nous en vous inscrivant. Vos réponses servent à choisir les hauteurs que nous fabriquerons."),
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
            ("Ce que nous collectons", ["Si vous vous inscrivez à la liste d’attente : votre adresse e-mail, le pays de livraison souhaité et, si vous les indiquez, la couleur qui vous plairait et la présence d’une coque. La langue de la page est enregistrée avec votre inscription."]),
            ("À quoi cela sert", [f"Votre e-mail sert à vous prévenir de l’ouverture des commandes de {NAME}. Les autres réponses servent à décider des couleurs, des hauteurs et des pays de livraison. Le traitement repose sur votre consentement, donné en envoyant le formulaire."]),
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
        "nav_demo": "How it works",
        "nav_faq": "Questions",
        "nav_cta": "Get notified",
        "eyebrow": "For iPhone Duo",
        "h1": "Your Duo, finally steady<i>.</i>",
        "lede": f"Lay an iPhone Duo flat on a desk and it rocks on its camera bump <b>every time you touch the screen.</b> {NAME} is a small rubber foot that sticks to the back and keeps it still.",
        "cta": "Tell me when it’s out",
        "cta2": "See how it works",
        "state": f"{NAME} is in development. People on the list will be the first to hear when orders open.",
        "demo_label": f"3D render: an iPhone Duo lying flat on a desk, with and without {NAME}",
        "seg_off": f"Without {NAME}",
        "seg_on": f"With {NAME}",
        "seg_legend": "Choose a setup",
        "tap": "Tap the screen",
        "idle": "Tap the screen.",
        "rocks": "It rocks.",
        "steady": "Nothing moves.",
        "note": f"3D render. {NAME} is still in development: the final product may differ.",
        "alts": [
            "3D render: an iPhone Duo lying flat, seen at desk level, resting on its camera bump",
            f"3D render: the back of an open iPhone Duo with {NAME} stuck below the cameras, in the bottom corner",
            f"3D render: close-up of {NAME} under the corner of an iPhone Duo on a desk",
        ],
        "how_h2": "One small foot. No more rocking.",
        "steps": [
            ("The camera bump sticks out", "The back of the Duo isn’t flat. On a desk it rests on its lenses, and one corner is left hanging in the air."),
            ("A foot fills the gap", f"{NAME} sticks to the back, below the cameras, and gives the phone the support it was missing."),
            ("You tap, it stays put", "Type, sketch or play with the phone flat on the table. The screen no longer moves under your finger."),
        ],
        "join_h2": "Be the first <i>to know.</i>",
        "join_intro": f"{NAME} isn’t on sale yet. Leave your email and we’ll write to you when orders open, with the price and the delivery date.",
        "f_email": "Your email",
        "f_email_ph": "you@example.com",
        "f_country": "Where would we ship it?",
        "countries": [("US", "United States"), ("FR", "France"), ("other", "Another country")],
        "f_color": "Which color would you like?",
        "f_case": "Is your Duo in a case?",
        "optional": "(optional)",
        "yes": "Yes",
        "no": "No",
        "submit": "Sign me up",
        "fine": f"We use your email only to tell you when {NAME} is available. Ask us and we’ll delete it.",
        "privacy_link": "Privacy",
        "done_h": "You’re on the list.",
        "done_p": "We’ll write to you as soon as orders open.",
        "error": f"That didn’t go through. Please try again, or write to {EMAIL}.",
        "hp": "Leave this field empty",
        "faq_h2": "Questions",
        "faq": [
            (f"What is {NAME}?", f"A small self-adhesive rubber foot for the back of iPhone Duo. It stops the phone from rocking on its camera bump when it lies flat."),
            ("When will it be available?", f"{NAME} is still in development and we aren’t announcing a date yet. People on the list will get it first."),
            ("How much will it cost?", "We’ll share the price when orders open, with the people on the list first."),
            ("Where will you ship?", "France and the United States to begin with. Tell us your country when you sign up: that’s how we’ll pick the next ones."),
            ("What if my Duo is in a case?", "Tell us when you sign up. Your answers help us choose which heights to make."),
            (f"Why “{NAME}”?", "It’s the French word for a wedge: the small thing you slip under a wobbly table leg."),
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
            ("What we collect", ["If you join the waitlist: your email address, the country you’d want it shipped to and, if you tell us, the color you’d like and whether your phone is in a case. The language of the page is saved with your sign-up."]),
            ("What it’s for", [f"We use your email to tell you when orders for {NAME} open. The other answers help us decide on colors, heights and shipping countries. We rely on your consent, which you give by sending the form."]),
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
        nav = f'<nav aria-label="Sections"><a href="#demo">{t["nav_demo"]}</a><a href="#questions">{t["nav_faq"]}</a></nav>'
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


def demo(t):
    return f"""<div class="demo" id="demo" data-demo data-on="0" data-idle="{e(t["idle"])}" data-rocks="{e(t["rocks"])}" data-steady="{e(t["steady"])}">
  <div class="demo-stage" role="img" aria-label="{e(t["demo_label"])}">
    <video data-clip="0" muted playsinline preload="auto" poster="/assets/media/rock.jpg" src="/assets/media/rock.mp4"></video>
    <video data-clip="1" muted playsinline preload="auto" poster="/assets/media/steady.jpg" src="/assets/media/steady.mp4"></video>
  </div>
  <div class="demo-bar">
    <fieldset class="seg" style="margin:0;min-width:0">
      <legend class="hp">{t["seg_legend"]}</legend>
      <label><input type="radio" name="demo" value="0" checked><span>{t["seg_off"]}</span></label><label><input type="radio" name="demo" value="1"><span>{t["seg_on"]}</span></label>
    </fieldset>
    <button class="btn ghost small" type="button" data-tap>{t["tap"]}</button>
    <p class="demo-status" data-status aria-live="polite">{t["idle"]}</p>
  </div>
  <p class="demo-note">{t["note"]}</p>
</div>"""


def form(lang, t):
    countries = "".join(f'<option value="{v}">{e(n)}</option>' for v, n in t["countries"])
    colors = "".join(
        f'<label><input type="radio" name="color" value="{v}"><span><i style="--c:{c}"></i>{e(names[0] if lang == "fr" else names[1])}</span></label>'
        for v, c, *names in COLORS
    )
    return f"""<div class="form" data-form data-error="{e(t["error"])}">
  <form name="waitlist" method="POST" action="{t["thanks"]}" data-netlify="true" netlify-honeypot="bot-field">
    <p class="hp"><label>{t["hp"]} <input name="bot-field" tabindex="-1" autocomplete="off"></label></p>
    <input type="hidden" name="lang" value="{lang}">
    <div class="field">
      <label for="email">{t["f_email"]}</label>
      <input id="email" type="email" name="email" required autocomplete="email" inputmode="email" placeholder="{t["f_email_ph"]}">
    </div>
    <div class="field">
      <label for="country">{t["f_country"]}</label>
      <select id="country" name="country" required>{countries}</select>
    </div>
    <fieldset class="field">
      <legend>{t["f_color"]} <small>{t["optional"]}</small></legend>
      <div class="chips">{colors}</div>
    </fieldset>
    <fieldset class="field">
      <legend>{t["f_case"]} <small>{t["optional"]}</small></legend>
      <div class="chips"><label class="plain"><input type="radio" name="case" value="yes"><span>{t["yes"]}</span></label><label class="plain"><input type="radio" name="case" value="no"><span>{t["no"]}</span></label></div>
    </fieldset>
    <button class="btn" type="submit">{t["submit"]}{ARROW}</button>
    <p class="msg" role="alert"></p>
    <p class="fine">{t["fine"]} <a href="{t["privacy"]}">{t["privacy_link"]}</a></p>
  </form>
  <div class="done" tabindex="-1" role="status">
    <h3>{t["done_h"]}</h3>
    <p>{t["done_p"]}</p>
  </div>
</div>"""


def home(lang):
    t = T[lang]
    steps = "".join(
        f'<li><img src="/assets/media/{img}.jpg" width="800" height="600" loading="lazy" alt="{e(alt)}"><div><span class="n" aria-hidden="true">{i}</span><h3>{h}</h3><p>{p}</p></div></li>'
        for i, ((h, p), img, alt) in enumerate(zip(t["steps"], ("bump", "back", "detail"), t["alts"]), 1)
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
      <div class="hero-grid">
        <div>
          <p class="lede">{t["lede"]}</p>
          <div class="cta"><a class="btn" href="#liste">{t["cta"]}{ARROW}</a><a class="btn ghost" href="#demo">{t["cta2"]}</a></div>
          <p class="state">{t["state"]}</p>
        </div>
        {demo(t)}
      </div>
    </div>
  </section>

  <section class="sec" aria-labelledby="how-h">
    <div class="wrap">
      <h2 id="how-h">{t["how_h2"]}</h2>
      <ol class="steps">{steps}</ol>
    </div>
  </section>

  <section class="sec join" id="liste" aria-labelledby="join-h">
    <div class="wrap join-grid">
      <div>
        <h2 id="join-h">{t["join_h2"]}</h2>
        <p class="intro">{t["join_intro"]}</p>
      </div>
      {form(lang, t)}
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

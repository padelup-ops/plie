#!/usr/bin/env python3
"""Construit le site de Deskbread (dossier public/) à partir des textes de texts.py.

    python3 build.py

Les textes, les langues, les prix et l'e-mail de contact sont dans texts.py.
Relancer ce script après toute modification, puis publier le dossier public/.
"""
import html
import os
import shutil
import zipfile
from urllib.parse import quote
from pathlib import Path

from texts import COLORS, COUNTRIES, EMAIL, EXTRA, EXTRA_LABEL, LANGS, MONEY, NAME, NOEL, NOEL_PRICE, T

SITE = "https://deskbread.com"
OLD_SITE = "https://deskbread.netlify.app"  # ancienne adresse, redirigée vers la nouvelle
YEAR = "2026"
DEFAULT = "en"  # langue servie à la racine quand ni la langue ni le pays ne correspondent
# Saison de Noël : bandeau du prix réduit, neige, accent rouge, et l'édition Noël présélectionnée. None après les fêtes.
SEASON = "noel"
TINT = NOEL if SEASON == "noel" else "citron"  # couleur présélectionnée dans le testeur

HERE = Path(__file__).parent
SRC = HERE / "src"
OUT = HERE / "public"

MARK = '<svg viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="9" fill="#14161B"/><path d="M6 23v-2.5C6 14.7 10.5 10 16 10s10 4.7 10 10.5V23z" fill="#DDF247"/></svg>'
ARROW = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M3 8h9M8.5 4l4 4-4 4"/></svg>'
SPEAKER = '<svg viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3.5 7.8h2.6L10 4.6v10.8l-3.9-3.2H3.5z" fill="currentColor"/><path class="on" d="M13 7.4a3.6 3.6 0 0 1 0 5.2M15.2 5.4a6.5 6.5 0 0 1 0 9.2"/><path class="off" d="M13.2 7.8l4 4.4M17.2 7.8l-4 4.4"/></svg>'


def e(s):
    return html.escape(s, quote=True)


def url(lang, kind="home"):
    """Adresse d'une page : accueil, confidentialité ou remerciement, dans une langue."""
    base = f"/{lang}/"
    if kind == "privacy":
        return base + T[lang]["privacy_slug"]
    if kind == "thanks":
        return base + T[lang]["thanks_slug"]
    return base


def head(lang, t, path, title, desc, index=True):
    if index:
        alt = f'<link rel="canonical" href="{SITE}{path}">\n'
        alt += "".join(f'<link rel="alternate" hreflang="{T[l]["html_lang"]}" href="{SITE}{url(l)}">\n' for l in LANGS)
        alt += (
            f'<link rel="alternate" hreflang="x-default" href="{SITE}/">\n'
            f'<meta property="og:type" content="website">\n'
            f'<meta property="og:site_name" content="{e(NAME)}">\n'
            f'<meta property="og:title" content="{e(title)}">\n'
            f'<meta property="og:description" content="{e(desc)}">\n'
            f'<meta property="og:url" content="{SITE}{path}">\n'
            f'<meta property="og:image" content="{SITE}/og-{lang}.png">\n'
            f'<meta property="og:locale" content="{t["locale"]}">\n'
            f'<meta name="twitter:card" content="summary_large_image">\n'
        )
    else:
        alt = '<meta name="robots" content="noindex">\n'
    return f"""<!doctype html>
<html lang="{t["html_lang"]}">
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


def header(lang, t, kind="home"):
    cta = f'<a class="btn small" href="#order">{t["nav_cta"]}</a>' if kind == "home" else ""
    current = ' aria-current="true"'
    items = "".join(
        f'<li><a href="{url(l, kind)}" hreflang="{T[l]["html_lang"]}" lang="{T[l]["html_lang"]}"{current if l == lang else ""}>{T[l]["native"]}</a></li>'
        for l in LANGS
    )
    bar = ""
    if SEASON == "noel" and kind == "home":
        bar = (f'<a class="xmas-bar" href="#order" data-pick-noel><b>{t["xmas_name"]}</b><span>{t["xmas_deal"]}</span>'
               f'<i>{t["xmas_badge"]}</i><u>{t["xmas_cta"]} →</u></a>')
    return f"""<a class="skip" href="#main">{t["skip"]}</a>
{bar}<header class="top">
  <div class="wrap top-in">
    <a class="brand" href="{url(lang)}">{MARK}{e(NAME)}</a>
    <details class="langs"><summary aria-label="{e(t["lang_label"])}">{t["code"]}</summary><ul>{items}</ul></details>
    {cta}
  </div>
</header>
"""


def footer(lang, t):
    langs = "".join(
        f'<a href="{url(l)}" hreflang="{T[l]["html_lang"]}" lang="{T[l]["html_lang"]}">{T[l]["native"]}</a>' for l in LANGS if l != lang
    )
    return f"""<footer class="foot">
  <div class="wrap">
    <div class="foot-in">
      <a class="brand" href="{url(lang)}">{MARK}{e(NAME)}</a>
      <span>© {YEAR} {e(NAME)}</span>
      <nav aria-label="{e(t["contact"])}"><a href="{url(lang, "privacy")}">{t["privacy_link"]}</a><a href="mailto:{EMAIL}">{t["contact"]}</a><button type="button" data-consent-open>{t["cookies_link"]}</button></nav>
    </div>
    <nav class="foot-langs" aria-label="{e(t["lang_label"])}">{langs}</nav>
    <p class="legal">{t["legal"]}</p>
  </div>
</footer>
<div class="consent" data-consent hidden role="region" aria-label="{e(t["cookies_link"])}">
  <p>{t["consent_text"]} <a href="{url(lang, "privacy")}">{t["privacy_link"]}</a></p>
  <div><button class="btn small ghost" type="button" data-consent-no>{t["consent_no"]}</button><button class="btn small" type="button" data-consent-yes>{t["consent_yes"]}</button></div>
</div>
"""


def demo(lang, t):
    swatches = "".join(
        f'<label title="{e(names[lang])}"><input type="radio" name="tint" value="{v}" data-label="{e(names[lang])}"{" checked" if v == TINT else ""}><span style="--c:{c}"{' class="noel"' if v == NOEL else ''}></span><b class="hp">{e(names[lang])}</b></label>'
        for v, c, names in COLORS
    )
    return f"""<div class="tester" id="test" data-demo data-on="0" data-rocks="{e(t["rocks"])}" data-steady="{e(t["steady"])}">
  <div class="stage">
    <video data-clip="0" muted playsinline preload="auto" aria-label="{e(t["demo_label"])}" poster="/assets/media/rock.jpg" src="/assets/media/rock.mp4"></video>
    <video data-clip="1" muted playsinline preload="auto" aria-label="{e(t["demo_label"])}" poster="/assets/media/steady-{TINT}.jpg" src="/assets/media/steady-{TINT}.mp4"></video>
    <img class="loupe" src="/assets/media/loupe-{TINT}.jpg" width="480" height="480" alt="">
    <p class="status" data-status aria-live="polite"></p>
    <button class="mute" type="button" data-sound aria-pressed="true" aria-label="{e(t["sound"])}" title="{e(t["sound"])}">{SPEAKER}</button>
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


def spin(lang, t):
    """Vue 3D à 360° : une planche de 36 vues par couleur (render/spin360.js), que l'on fait défiler en glissant. Démarre sur la couleur du testeur."""
    swatches = "".join(
        f'<label title="{e(names[lang])}"><input type="radio" name="spin" value="{v}"{" checked" if v == TINT else ""}><span style="--c:{c}"{' class="noel"' if v == NOEL else ''}></span><b class="hp">{e(names[lang])}</b></label>'
        for v, c, names in COLORS
    )
    return f"""<div class="spin" data-spin>
  <div class="spin-view" role="slider" tabindex="0" aria-label="{e(t["spin_label"])}" aria-valuemin="0" aria-valuemax="350" aria-valuenow="0" aria-valuetext="0°" data-sheet="/assets/media/spin-{TINT}.webp">
    <span class="spin-ring" aria-hidden="true">360°</span>
  </div>
  <fieldset class="tints">
    <legend class="hp">{t["color_legend"]}</legend>
    {swatches}
  </fieldset>
</div>"""


def share(t):
    """Après la précommande : envoyer le lien du site à quelqu'un. L'adresse partagée est la racine, qui choisit la langue du destinataire."""
    link = SITE + "/"
    text = t["share_text"]
    apps = {
        "whatsapp": ("WhatsApp", f"https://wa.me/?text={quote(text + ' ' + link)}"),
        "line": ("LINE", f"https://line.me/R/share?text={quote(text + ' ' + link)}"),
        "x": ("X", f"https://x.com/intent/post?text={quote(text)}&url={quote(link, safe='')}"),
    }
    links = "".join(f'<a class="btn small ghost" href="{apps[a][1]}" target="_blank" rel="noopener">{apps[a][0]}</a>' for a in t["share_apps"])
    return f"""<div class="share" data-share data-url="{link}" data-text="{e(text)}">
      <p>{t["share_p"]}</p>
      <div><button class="btn small" type="button" data-share-native hidden>{t["share"]}</button>{links}<button class="btn small ghost" type="button" data-share-copy data-done="{e(t["share_copied"])}">{t["share_copy"]}</button></div>
    </div>"""


def option(name, value, title, sub, price="", amount=None, checked=False, required=False, noel=None):
    # noel : (prix affiché, montant, sous-titre) de l'édition Noël ; "off" : option indisponible pour l'édition Noël.
    alt = lambda std, new: f' data-std="{e(std)}" data-noel="{e(new)}"' if isinstance(noel, tuple) else ""
    on = isinstance(noel, tuple) and TINT == NOEL       # l'édition Noël est présélectionnée : prix des fêtes dès le chargement
    if isinstance(noel, tuple):
        tag = f'<em><s class="was">{price}</s><span{alt(price, noel[0])}>{noel[0] if on else price}</span></em>'
    else:
        tag = f"<em>{price}</em>" if price else ""
    data = f' data-amount="{amount:.2f}"' if amount is not None else ""
    off = noel == "off" and TINT == NOEL
    if isinstance(noel, tuple):
        data = f' data-amount="{(noel[1] if on else amount):.2f}" data-amount-std="{amount:.2f}" data-amount-noel="{noel[1]:.2f}"'
    elif noel == "off":
        data += " data-noel-off" + (" disabled" if off else "")
    small = f"<small{alt(sub, noel[2]) if isinstance(noel, tuple) else ''}>{noel[2] if on else sub}</small>"
    return (
        f'<label{" class=\"off\"" if off else ""}><input type="radio" name="{name}" value="{value}"{data}{" checked" if checked else ""}{" required" if required else ""}>'
        f"<span><b>{title}</b>{tag}{small}</span></label>"
    )


def form(lang, t):
    tint_name = next(names[lang] for v, _, names in COLORS if v == TINT)
    p2, p4 = t["price"]
    currency, pre, post, dec, a2, a4 = MONEY[t["price"]]
    n2, n4, na2, na4 = NOEL_PRICE[t["price"]]
    return f"""<div class="form" data-form{' data-edition="noel"' if TINT == NOEL else ""} data-error="{e(t["error"])}" data-currency="{currency}" data-pre="{pre}" data-post="{post}" data-dec="{dec}">
  <form name="preorder" method="POST" action="{url(lang, "thanks")}" data-netlify="true" netlify-honeypot="bot-field">
    <p class="hp"><label>{t["hp"]} <input name="bot-field" tabindex="-1" autocomplete="off"></label></p>
    <input type="hidden" name="lang" value="{lang}">
    <input type="hidden" name="color" value="{TINT}">
    <fieldset class="opts">
      <legend>{t["pack_legend"]}<i class="incl">{t["ship_tag"]}</i></legend>
      {option("pack", "2", *t["pack2"], price=p2, amount=a2, checked=True, noel=(n2, na2, t["noel_sub2"]))}
      {option("pack", "4", *t["pack4"], price=p4, amount=a4, noel=(n4, na4, t["noel_sub4"]))}
    </fieldset>
    <fieldset class="opts">
      <legend>{t["fix_legend"]}</legend>
      {option("fix", "adhesive", *t["fix_glue"], amount=0, required=True)}
      {option("fix", "magnetic", *t["fix_mag"], price=EXTRA_LABEL[t["price"]], amount=EXTRA, noel="off")}
    </fieldset>
    <p class="fine noel-note" data-noel-note{"" if TINT == NOEL else " hidden"}>{t["noel_note"]}</p>
    <div class="row">
      <label class="hp" for="email">{t["f_email"]}</label>
      <input id="email" type="email" name="email" required autocomplete="email" inputmode="email" placeholder="{t["f_email_ph"]}">
      <button class="btn" type="submit">{t["submit"]}<span data-total></span>{ARROW}</button>
    </div>
    <p class="msg" role="alert"></p>
    <p class="fine">{t["ship"]}</p>
    <p class="fine"><span class="picked">{t["picked"]} <b data-picked>{e(tint_name)}</b>.</span> {t["fine"]} <a href="{url(lang, "privacy")}">{t["privacy_link"]}</a></p>
  </form>
  <div class="done" tabindex="-1" role="status">
    <h3>{t["done_h"]}</h3>
    <p>{t["done_p"]}</p>
    {share(t)}
  </div>
</div>"""


def home(lang, path=None):
    t = T[lang]
    steps = "".join(
        f'<li><img src="/assets/media/{img}.jpg" width="800" height="600" loading="lazy" alt="{e(alt)}"><h3>{h}</h3><p>{p}</p></li>'
        for (h, p), img, alt in zip(t["steps"], ("bump", "back", "detail"), t["alts"])
    )
    faq = "".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    return (
        head(lang, t, path or url(lang), t["title"], t["desc"])
        + f"""<body{' class="xmas"' if SEASON == "noel" else ""}>
{header(lang, t)}
<main id="main">
  <section class="hero">
    {'<div class="snow" aria-hidden="true"></div>' if SEASON == "noel" else ""}
    <div class="wrap">
      {f'<a class="eyebrow deal" href="#order" data-pick-noel><b>{t["xmas_name"]}</b> {t["xmas_deal"]} <i>{t["xmas_badge"]}</i></a>' if SEASON == "noel" else f'<p class="eyebrow">{t["eyebrow"]}</p>'}
      <h1>{t["h1"]}</h1>
      <p class="lede">{t["lede"]}</p>
      {demo(lang, t)}
    </div>
  </section>

  <section class="sec spin3d" aria-labelledby="spin-h">
    <div class="wrap">
      <h2 id="spin-h">{t["spin_h2"]}</h2>
      <p class="intro">{t["spin_intro"]}</p>
      {spin(lang, t)}
    </div>
  </section>

  <section class="join" id="order" aria-labelledby="join-h">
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
{footer(lang, t)}<script src="/assets/site.js" defer></script>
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
        head(lang, t, url(lang, "privacy"), title, t["p_sections"][0][1][0], index=False)
        + f"""<body>
{header(lang, t, "privacy")}
<main id="main" class="prose">
  <h1>{t["p_title"]}</h1>
  {body}
  <p class="upd">{t["p_updated"]}</p>
  <p class="upd"><a href="{url(lang)}">{t["back"]}</a></p>
</main>
{footer(lang, t)}<script src="/assets/site.js" defer></script>
</body>
</html>
"""
    )


def thanks(lang):
    t = T[lang]
    title = f'{t["thanks_title"]} · {NAME}'
    return (
        head(lang, t, url(lang, "thanks"), title, t["done_p"], index=False)
        + f"""<body>
{header(lang, t, "thanks")}
<main id="main" class="prose">
  <h1>{t["done_h"]}</h1>
  <p>{t["done_p"]}</p>
  <p class="upd"><a href="{url(lang)}">{t["back"]}</a></p>
</main>
{footer(lang, t)}<script src="/assets/site.js" defer></script>
</body>
</html>
"""
    )


def redirects():
    """À la racine : d'abord la langue du navigateur, sinon le pays, sinon la version par défaut."""
    rules = [f"{OLD_SITE}/*  {SITE}/:splat  301!"]
    rules += [f"/  /{l}/  302!  Language={l}" for l in LANGS]
    rules += [f"/  /{l}/  302!  Country={COUNTRIES[l]}" for l in LANGS if l in COUNTRIES]
    # Anciennes adresses de la version anglaise, du temps où elle vivait à la racine.
    rules += ["/privacy/  /en/privacy/  301", "/thanks  /en/thanks  301"]
    return "\n".join(rules) + "\n"


def write(rel, text):
    p = OUT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


# Dossier fournisseur : fiche technique et modèles 3D, à une adresse non répertoriée (liens envoyés par e-mail aux fabricants).
RFQ_DIR = Path(__file__).parent.parent / "supplier" / "files"
RFQ_TOKEN_FILE = Path(__file__).parent / ".rfq-token"   # hors dépôt : le dossier du lien envoyé aux fabricants


def rfq():
    token = os.environ.get("RFQ_TOKEN") or (RFQ_TOKEN_FILE.read_text().strip() if RFQ_TOKEN_FILE.exists() else "")
    if not token or not (RFQ_DIR / "deskbread-spec-rfq.pdf").exists():
        print("ATTENTION : dossier fournisseur absent du site (.rfq-token manquant) : les liens envoyés aux fabricants ne marcheront plus après ce déploiement.")
        return
    dest = OUT / "rfq" / token
    dest.mkdir(parents=True)
    for name in ("deskbread-spec-rfq.pdf", "deskbread-face-artwork.dxf", "deskbread-noel-sheet.png", "deskbread-noel-artwork.dxf"):
        if (RFQ_DIR / name).exists():
            shutil.copy(RFQ_DIR / name, dest / name)
    with zipfile.ZipFile(dest / "deskbread-3d-files.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(RFQ_DIR.iterdir()):
            if f.suffix in (".step", ".stl", ".svg", ".dxf"):
                z.write(f, f.name)


def main():
    keep = {p.name: p.read_bytes() for p in OUT.glob("og-*.png")} if OUT.exists() else {}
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
    # La racine sert la version par défaut à ceux qu'aucune règle ne redirige ; son adresse de référence reste /en/.
    write("index.html", home(DEFAULT))
    for lang in LANGS:
        write(f"{lang}/index.html", home(lang))
        write(f"{lang}/{T[lang]['privacy_slug']}index.html", privacy(lang))
        write(f"{lang}/{T[lang]['thanks_slug']}.html", thanks(lang))
    write("_redirects", redirects())
    write("_headers", "/assets/fonts/*\n  Cache-Control: public, max-age=31536000, immutable\n"
          "/rfq/*\n  X-Robots-Tag: noindex, nofollow\n")
    rfq()
    write("robots.txt", f"User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n")
    write(
        "sitemap.xml",
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        + "".join(f"<url><loc>{SITE}{url(l)}</loc></url>\n" for l in LANGS)
        + "</urlset>\n",
    )
    print("public/ :", len([p for p in OUT.rglob("*") if p.is_file()]), "fichiers,", ", ".join(LANGS))


if __name__ == "__main__":
    main()

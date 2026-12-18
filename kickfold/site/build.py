#!/usr/bin/env python3
"""Construit le site de Kickfold (dossier public/) à partir des textes de texts.py.

    python3 build.py

Le prix, l'objectif, le nombre de précommandes (COUNT) et les liens de paiement (GUMROAD ou STRIPE) sont dans texts.py.
Relancer ce script après toute modification, puis publier le dossier public/.
"""
import html
import shutil
from pathlib import Path

from texts import COLORS, COUNT, COUNTRIES, EMAIL, GOAL, LANGS, LINKS, LOCAL, NAME, PAUSED, PROMO, PROMO_PARAM, T, money

SITE = "https://kickfold-stand.netlify.app"
YEAR = "2026"
DEFAULT = "en"       # langue servie à la racine quand ni la langue ni le pays ne correspondent
FIRST = COLORS[0][0]  # couleur présélectionnée
OPEN = all(LINKS.get(c) for c, _ in COLORS)   # le paiement est ouvert quand chaque couleur a son lien
SALE = bool(OPEN and PROMO)                      # l'offre (code de réduction) est affichée

HERE = Path(__file__).parent
SRC = HERE / "src"
OUT = HERE / "public"

MARK = '<svg viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="8" fill="#1D2123"/><path d="M9.5 23.5 15 8.5h2l5.5 15" fill="none" stroke="#ECEAE4" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>'
ARROW = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M3 8h9M8.5 4l4 4-4 4"/></svg>'
CHECK = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 8.5l3.2 3.2L13 5"/></svg>'


def e(s):
    return html.escape(s, quote=True)


def url(lang, kind="home"):
    return f"/{lang}/" + (T[lang]["privacy_slug"] if kind == "privacy" else "")


def fill(lang, s):
    """Remplace {price}, {goal}, {date}, {n} dans un texte."""
    _, price, date = LOCAL[lang]
    return s.format(price=price, goal=GOAL, date=date, n=COUNT)


SALE_ATTR = f' data-promo-until="{PROMO["until"]}"' if SALE else ""


def promo_price(lang):
    """Le prix de l'offre, écrit comme le prix normal de la langue."""
    return money(lang, PROMO["price_usd"])


def link(c):
    """Lien de paiement d'une couleur, avec le code de l'offre tant qu'elle est ouverte."""
    href = LINKS.get(c, "")
    return f"{href}?{PROMO_PARAM}={PROMO['code']}" if (href and SALE) else href


def both(lang, promo, full):
    """Deux versions d'un même bout de page : pendant l'offre, et au prix normal (affichée par site.js une fois l'offre finie)."""
    return f'<span data-promo>{promo}</span><span data-full hidden>{full}</span>' if SALE else full


def price_html(lang):
    _, price, _ = LOCAL[lang]
    return both(lang, f'<b>{promo_price(lang)}</b> <s>{price}</s>', f'<b>{price}</b>')


def buy_label(lang, t):
    _, price, _ = LOCAL[lang]
    return both(lang, t["buy"].format(price=promo_price(lang)), t["buy"].format(price=price))


def promo_line(lang, t):
    if not SALE:
        return ""
    _, price, _ = LOCAL[lang]
    return f'<p class="promo" data-promo><b>{t["promo_tag"]}</b> {t["promo_text"].format(promo=promo_price(lang), price=price)}</p>'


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
            f'<meta property="og:image" content="{SITE}/assets/media/open-{FIRST}.jpg">\n'
            f'<meta property="og:locale" content="{t["locale"]}">\n'
            f'<meta name="twitter:card" content="summary_large_image">\n'
        )
    else:
        alt = '<meta name="robots" content="noindex">\n'
    return f"""<!doctype html>
<html lang="{t["html_lang"]}"{SALE_ATTR}>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<meta name="theme-color" content="#ECEAE4">
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="preload" href="/assets/fonts/bricolage-grotesque-latin-wght-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="/assets/fonts/instrument-sans-latin-wght-normal.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="/assets/site.css">
{alt}</head>
"""


def header(lang, t, kind="home"):
    cta = f'<a class="btn small" href="#order">{t["nav_cta"]}</a>' if kind == "home" else ""
    items = "".join(
        f'<li><a href="{url(l, kind)}" hreflang="{T[l]["html_lang"]}" lang="{T[l]["html_lang"]}"{" aria-current=\"true\"" if l == lang else ""}>{T[l]["native"]}</a></li>'
        for l in LANGS
    )
    return f"""<a class="skip" href="#main">{t["skip"]}</a>
<header class="top">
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
      <nav aria-label="{e(t["contact"])}"><a href="{url(lang, "privacy")}">{t["privacy_link"]}</a><a href="mailto:{EMAIL}">{t["contact"]}</a></nav>
    </div>
    <nav class="foot-langs" aria-label="{e(t["lang_label"])}">{langs}</nav>
    <p class="legal">{t["legal"]}</p>
  </div>
</footer>
"""


def meter(lang, t):
    """Le compteur : « n sur 500 » et sa petite barre."""
    p = min(1.0, COUNT / GOAL)
    return (f'<p class="meter"><b>{fill(lang, t["count"])}</b>'
            f'<span class="bar" role="img" aria-label="{e(fill(lang, t["count"]))}"><i style="width:{max(p * 100, 1.5 if COUNT else 0):.1f}%"></i></span></p>')


def spin(t):
    """Vue à 360° : 36 images par couleur (render/spin.js), une tous les 10°, que l'on fait défiler en glissant. Sans script : la première image."""
    return (f'<div class="spin-view" data-spin data-base="/assets/media/spin/" data-color="{FIRST}" role="slider" tabindex="0" aria-label="{e(t["spin_label"])}" aria-valuemin="0" aria-valuemax="350" aria-valuenow="0" aria-valuetext="0°">'
            f'<img src="/assets/media/spin/{FIRST}-00.webp" width="1080" height="810" alt="{e(t["alts"][2])}" fetchpriority="high">'
            f'<canvas width="1080" height="810" aria-hidden="true"></canvas>'
            f'<span class="spin-hint" aria-hidden="true">{t["spin_hint"]}</span></div>')


def road(lang, t):
    """Les trois étapes, reliées par un fil qui se remplit à mesure des précommandes."""
    p = min(1.0, COUNT / GOAL)
    shown = max(p, 0.04) if COUNT else 0          # un début de fil dès la première précommande
    tags = [t["now"], t["goal_tag"], t["next"]]
    cls = ["now", "goal" + (" done" if COUNT >= GOAL else ""), "next"]
    steps = [(fill(lang, h), fill(lang, b)) for h, b in t["road"]]
    if not OPEN:
        steps[0] = (t["soon"], t["soon_p"])
    items = ""
    for i, (h, b) in enumerate(steps):
        extra = f'<i class="fill" style="--p:{shown:.3f}"></i>' if i == 0 else ""
        count = f'<p class="count">{fill(lang, t["count"])}</p>' if i == 1 else ""
        items += (f'<li class="{cls[i]}">{extra}<span class="tag">{tags[i]}</span>'
                  f'<h3>{h}</h3><p>{b}</p>{count}</li>')
    return f"""<section class="road" id="road">
  <div class="wrap road-in">
    <div class="road-head">
      <h2>{t["road_h2"]}</h2>
      <p>{t["road_intro"]}</p>
    </div>
    <ol class="thread" data-thread>{items}</ol>
  </div>
</section>
"""


def order(lang, t):
    names, price, _ = LOCAL[lang]
    swatches = "".join(
        f'<label><input type="radio" name="color" value="{c}" data-href="{e(link(c))}"{" checked" if c == FIRST else ""}>'
        f'<span class="sw" style="--c:{hexa}"></span><b>{e(names[c])}</b></label>'
        for c, hexa in COLORS
    )
    incl = "".join(f"<li>{CHECK}<span>{fill(lang, s)}</span></li>" for s in t["incl"])
    if OPEN:
        buy = f'<a class="btn big" data-buy href="{e(link(FIRST))}" rel="noopener">{buy_label(lang, t)}{ARROW}</a>'
        intro = t["order_intro"]
    else:
        buy = f'<span class="btn big off" aria-disabled="true">{t["soon"]}</span>'
        intro = t["soon_p"]
    return f"""<section class="order" id="order">
  <div class="wrap order-in">
    <figure class="order-pic"><img data-still="open" src="/assets/media/open-{FIRST}.jpg" width="900" height="900" alt="{e(t["alts"][1])}" loading="lazy"></figure>
    <div class="order-card">
      <h2>{t["order_h2"]}</h2>
      <p class="order-intro">{intro}</p>
      <fieldset class="colors" data-colors><legend>{t["color_legend"]}</legend>{swatches}</fieldset>
      <p class="price">{price_html(lang)}<span class="pn">{t["price_note"]}</span></p>
      {promo_line(lang, t)}
      {buy}
      {meter(lang, t)}
      <ul class="incl">{incl}</ul>
    </div>
  </div>
</section>
"""


def home(lang):
    t = T[lang]
    _, price, _ = LOCAL[lang]
    stills = ["closed", "open", "front"]
    feats = "".join(
        f'<li><figure><img data-still="{stills[i]}" src="/assets/media/{stills[i]}-{FIRST}.jpg" width="900" height="900" alt="{e(t["alts"][i])}" loading="lazy"></figure>'
        f'<span class="num">{i + 1}</span><h3>{h}</h3><p>{b}</p></li>'
        for i, (h, b) in enumerate(t["feats"])
    )
    faq = "".join(f"<details><summary>{q}</summary><p>{fill(lang, a)}</p>{promo_line(lang, t) if i == 0 else ''}</details>" for i, (q, a) in enumerate(t["faq"]))
    eyebrow = t["eyebrow"] if OPEN else t["eyebrow"].split(" · ")[0] + " · " + t["soon"]
    cta = (f'<a class="btn" href="#order">{buy_label(lang, t)}{ARROW}</a>' if OPEN
           else f'<a class="btn" href="#road">{t["soon"]}{ARROW}</a>')
    return (
        head(lang, t, url(lang), t["title"], t["desc"])
        + f"""<body>
{header(lang, t)}
<main id="main">
<section class="hero">
  <div class="wrap hero-in">
    <div class="hero-text">
      <p class="eyebrow">{eyebrow}</p>
      <h1>{t["hook"]}</h1>
      <p class="beats">{t["h1"]}</p>
      <p class="lede">{t["lede"]}</p>
      <div class="hero-cta">{cta}<p class="hero-price">{price_html(lang)} {t["price_note"]}</p></div>
      {promo_line(lang, t)}
      {meter(lang, t)}
    </div>
    <div class="hero-media">
      {spin(t)}
    </div>
  </div>
</section>

<section class="feats">
  <div class="wrap">
    <h2>{t["feat_h2"]}</h2>
    <div class="clip"><video data-clip muted loop playsinline preload="metadata" poster="/assets/media/stand.jpg" src="/assets/media/stand.mp4" width="1200" height="800" aria-label="{e(t["video_label"])}"></video></div>
    <ol class="feat-list">{feats}</ol>
    <p class="note">{t["note"]}</p>
  </div>
</section>

{road(lang, t)}
{order(lang, t)}
<section class="faq">
  <div class="wrap faq-in">
    <h2>{t["faq_h2"]}</h2>
    <div class="faq-list">{faq}</div>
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
    body = "".join(f"<h2>{h}</h2>" + "".join(f"<p>{p}</p>" for p in paras) for h, paras in t["p_sections"])
    return (
        head(lang, t, url(lang, "privacy"), f'{t["p_title"]} · {NAME}', t["p_sections"][0][1][0], index=False)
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


def redirects():
    """À la racine : d'abord la langue du navigateur, sinon le pays, sinon la version par défaut."""
    rules = [f"/  /{l}/  302!  Language={l}" for l in LANGS]
    rules += [f"/  /{l}/  302!  Country={COUNTRIES[l]}" for l in LANGS if l in COUNTRIES]
    return "\n".join(rules) + "\n"


def write(rel, text):
    p = OUT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def paused():
    """La seule page du site quand il est coupé (PAUSED) : aucun prix, aucun lien de paiement."""
    return f"""<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>{NAME}</title>
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<style>
html,body{{height:100%;margin:0}}
body{{display:grid;place-items:center;background:#ECEAE4;color:#1D2123;font:17px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;text-align:center;padding:24px;box-sizing:border-box}}
main{{max-width:30em}}
h1{{font-size:clamp(30px,6vw,44px);letter-spacing:-.03em;margin:0 0 18px}}
p{{margin:0 0 10px}}
p.en{{color:#5F676A}}
a{{color:inherit}}
</style>
</head>
<body>
<main>
<h1>{NAME}</h1>
<p>Le site est en pause pour le moment. Les précommandes sont fermées.</p>
<p class="en" lang="en">The site is paused for now. Pre-orders are closed.</p>
<p><a href="mailto:{EMAIL}">{EMAIL}</a></p>
</main>
</body>
</html>
"""


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    if PAUSED:
        write("index.html", paused())
        write("icon.svg", MARK.replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ').replace(' aria-hidden="true"', ""))
        write("_redirects", "/icon.svg  /icon.svg  200\n/*  /index.html  200\n")
        write("robots.txt", "User-agent: *\nDisallow: /\n")
        print("public/ : site en pause, une seule page")
        return
    (OUT / "assets" / "fonts").mkdir(parents=True)
    shutil.copy(SRC / "site.css", OUT / "assets" / "site.css")
    shutil.copy(SRC / "site.js", OUT / "assets" / "site.js")
    for f in (SRC / "fonts").iterdir():
        shutil.copy(f, OUT / "assets" / "fonts" / f.name)
    shutil.copytree(SRC / "media", OUT / "assets" / "media")
    write("icon.svg", MARK.replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ').replace(' aria-hidden="true"', ""))
    write("index.html", home(DEFAULT))
    for lang in LANGS:
        write(f"{lang}/index.html", home(lang))
        write(f"{lang}/{T[lang]['privacy_slug']}index.html", privacy(lang))
    write("_redirects", redirects())
    write("_headers", "/assets/fonts/*\n  Cache-Control: public, max-age=31536000, immutable\n")
    write("robots.txt", f"User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n")
    write(
        "sitemap.xml",
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        + "".join(f"<url><loc>{SITE}{url(l)}</loc></url>\n" for l in LANGS)
        + "</urlset>\n",
    )
    print("public/ :", len([p for p in OUT.rglob("*") if p.is_file()]), "fichiers,", ", ".join(LANGS),
          "· paiement", "ouvert" if OPEN else "pas encore ouvert", f"· {COUNT} / {GOAL}")


if __name__ == "__main__":
    main()

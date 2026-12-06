"""Prepare a Bulle assistant and its demo page for one business.

usage: python3 tools/prepare.py URL [--name NAME] [--city CITY] [--id ID]

Reads the business's site (home page plus a few useful internal pages),
asks Nemotron for a fact sheet, and writes:
  public/k/<id>.json         the facts the assistant answers from
  public/demo/<id>/index.html  the demo page sent to the business
Prints the id. Needs NVIDIA_API_KEY (any placeholder where a proxy injects it).
"""
import argparse
import html
import json
import os
import re
import sys
import unicodedata
from pathlib import Path
from urllib.parse import urljoin, urlparse

import httpx

ROOT = Path(__file__).resolve().parent.parent
MODEL = "nvidia/nemotron-3-ultra-550b-a55b"
USEFUL = re.compile(
    r"contact|tarif|prix|horaire|acc[eè]s|venir|menu|carte|chambre|room|camping|emplacement|"
    r"service|prestation|r[eé]serv|booking|faq|info|equipement|activit|plan|about|propos", re.I)
SKIP = re.compile(r"\.(pdf|jpe?g|png|gif|webp|svg|zip|docx?)$|mailto:|tel:|javascript:|#", re.I)
UA = {"User-Agent": "Mozilla/5.0 (compatible; BulleDemo/0.1)"}


def slug(text: str) -> str:
    t = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", t).strip("-")[:50] or "site"


def page_text(raw: str) -> str:
    raw = re.sub(r"(?is)<(script|style|noscript|svg|iframe)[^>]*>.*?</\1>", " ", raw)
    raw = re.sub(r"(?i)<br\s*/?>|</(p|div|li|h[1-6]|tr|section)>", "\n", raw)
    text = html.unescape(re.sub(r"<[^>]+>", " ", raw))
    lines = [re.sub(r"\s+", " ", l).strip() for l in text.split("\n")]
    out, seen = [], set()
    for l in lines:
        if len(l) > 2 and l not in seen:
            seen.add(l)
            out.append(l)
    return "\n".join(out)


def crawl(url: str, limit: int = 7) -> tuple[str, str]:
    """Home page plus useful same-site pages. Returns (title, text)."""
    with httpx.Client(headers=UA, follow_redirects=True, timeout=20) as c:
        home = c.get(url)
        home.raise_for_status()
        base = str(home.url)
        host = urlparse(base).netloc.removeprefix("www.")
        title = html.unescape((re.search(r"(?is)<title>(.*?)</title>", home.text) or [None, ""])[1]).strip()
        links = []
        for href, label in re.findall(r'(?is)<a[^>]+href=["\']([^"\']+)["\'][^>]*>(.*?)</a>', home.text):
            full = urljoin(base, href.strip())
            if SKIP.search(full) or urlparse(full).netloc.removeprefix("www.") != host:
                continue
            if USEFUL.search(full) or USEFUL.search(re.sub(r"<[^>]+>", "", label)):
                if full.rstrip("/") != base.rstrip("/") and full not in links:
                    links.append(full)
        parts = [f"### {base}\n{page_text(home.text)[:6000]}"]
        for link in links[: limit - 1]:
            try:
                r = c.get(link)
                if r.status_code == 200 and "html" in r.headers.get("content-type", ""):
                    parts.append(f"### {link}\n{page_text(r.text)[:4000]}")
            except httpx.HTTPError:
                continue
    return title, "\n\n".join(parts)[:30000]


def nemotron(prompt: str) -> str:
    key = os.environ.get("NVIDIA_API_KEY", "proxy-injected")
    r = httpx.post(
        "https://integrate.api.nvidia.com/v1/chat/completions",
        headers={"Authorization": f"Bearer {key}"},
        json={"model": MODEL, "temperature": 0.2, "max_tokens": 8000,
              "messages": [{"role": "user", "content": prompt}]},
        timeout=180,
    )
    r.raise_for_status()
    content = r.json()["choices"][0]["message"]["content"] or ""
    return re.sub(r"(?is)<think>.*?</think>", "", content).strip()


def fact_sheet(url: str, title: str, text: str, name: str, city: str) -> dict:
    prompt = f"""Voici le texte du site web d'un établissement ({url}).
Rédige une fiche d'informations en français qui servira à un assistant pour répondre aux clients.

Réponds UNIQUEMENT avec un objet JSON valide, sans texte autour, avec ces clés :
- "name" : le nom de l'établissement{f' (indice : {name})' if name else ''}
- "city" : la ville{f' (indice : {city})' if city else ''}
- "kind" : le type d'établissement en 1 à 3 mots (ex. "restaurant", "hôtel", "camping", "garage")
- "contact" : téléphone et/ou email et/ou adresse tels qu'écrits sur le site, en une ligne
- "booking" : comment réserver ou prendre rendez-vous (outil, lien, téléphone), ou ""
- "facts" : une fiche complète en texte simple (pas de markdown) avec tout ce qui est utile à un client : présentation, adresse et accès, horaires, prix et tarifs, offres, menu ou chambres ou prestations, équipements, conditions, langues parlées, etc., en 3000 caractères maximum. Recopie fidèlement les chiffres. N'invente rien : si une information n'est pas dans le texte, ne la mets pas.
- "questions" : 3 questions courtes qu'un client poserait et auxquelles la fiche permet de répondre

Titre de la page : {title}

Texte du site :
{text}"""
    data = None
    for _ in range(2):
        raw = nemotron(prompt)
        m = re.search(r"\{.*\}", raw, re.S)
        try:
            data = json.loads(m.group(0)) if m else None
        except json.JSONDecodeError:
            data = None
        if data:
            break
    if not data:
        raise SystemExit(f"Nemotron n'a pas renvoyé de JSON : {raw[:120]}")
    for k in ("name", "city", "kind", "contact", "booking", "facts"):
        data[k] = str(data.get(k) or "").strip()
    data["questions"] = [str(q).strip() for q in (data.get("questions") or [])][:3]
    if data["booking"]:
        data["facts"] += f"\nRéservation : {data['booking']}"
    if data["contact"]:
        data["facts"] += f"\nContact : {data['contact']}"
    data["url"] = url
    return data


DEMO = """<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Démo · l'assistant de {name}</title>
<style>
  body {{ margin: 0; font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; color: #1c1c1c; background: #f6f7f8; line-height: 1.55; }}
  main {{ max-width: 720px; margin: 0 auto; padding: 48px 20px 140px; }}
  .tag {{ display: inline-block; background: #e3efeb; color: #1f6f5c; border-radius: 12px; padding: 2px 10px; font-size: 13px; font-weight: 600; }}
  h1 {{ font-size: clamp(26px, 4.5vw, 38px); line-height: 1.2; margin: 14px 0 12px; }}
  p {{ color: #3b4044; }}
  .card {{ background: #fff; border-radius: 16px; padding: 22px; margin: 24px 0; border: 1px solid #e4e6e8; }}
  .q {{ display: block; width: 100%; text-align: left; background: #f6f7f8; border: 1px solid #e4e6e8; border-radius: 12px; padding: 10px 14px; margin: 8px 0; font: inherit; cursor: pointer; }}
  .q:hover {{ border-color: #1f6f5c; }}
  small {{ color: #6b7176; }}
  a {{ color: #1f6f5c; }}
</style>
</head>
<body>
<main>
  <span class="tag">Démo préparée pour {name}</span>
  <h1>Voici l'assistant de {name}, déjà prêt.</h1>
  <p>Nous avons lu votre site <a href="{url}" rel="nofollow">{host}</a> et préparé un assistant qui répond à vos clients avec vos informations, à toute heure et dans leur langue. Essayez-le dans la bulle en bas à droite : posez la question que vos clients vous posent le plus souvent.</p>
  <div class="card">
    <strong>Quelques questions pour commencer</strong>
    {questions}
  </div>
  <div class="card">
    <strong>Pour l'avoir sur votre site</strong>
    <p>Une seule ligne à coller sur votre site, et la bulle apparaît sur toutes vos pages. 29 € par mois, premier mois offert, sans engagement. Si une réponse ne vous convient pas, dites-le-nous : on corrige ses informations.</p>
    <p>Intéressé ? Répondez simplement à l'email qui vous a amené ici.</p>
  </div>
  <small>Démo réalisée à partir des pages publiques de votre site. L'assistant n'invente rien : quand il ne sait pas, il renvoie vers vous. <a href="/">À propos de Bulle</a></small>
</main>
<script>
  document.querySelectorAll(".q").forEach(function (b) {{
    b.onclick = function () {{
      var host = document.querySelector("body > div:last-of-type");
      var root = host && host.shadowRoot;
      if (!root) return;
      root.querySelector(".panel").classList.add("open");
      var input = root.querySelector("input");
      input.value = b.textContent;
      root.querySelector("form").requestSubmit();
    }};
  }});
</script>
<script src="/widget.js" data-site="{id}" data-name="{name}" data-open="true" defer></script>
</body>
</html>
"""


def write_demo(site_id: str, k: dict) -> None:
    esc = html.escape
    questions = "\n    ".join(f'<button class="q">{esc(q)}</button>' for q in k["questions"]) or ""
    page = DEMO.format(name=esc(k["name"]), url=esc(k["url"]), host=esc(urlparse(k["url"]).netloc),
                       questions=questions, id=site_id)
    d = ROOT / "public" / "demo" / site_id
    d.mkdir(parents=True, exist_ok=True)
    (d / "index.html").write_text(page, encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("--name", default="")
    ap.add_argument("--city", default="")
    ap.add_argument("--id", default="")
    a = ap.parse_args()
    url = a.url if a.url.startswith("http") else f"https://{a.url}"
    title, text = crawl(url)
    if len(text) < 300:
        raise SystemExit(f"Trop peu de texte sur {url} ({len(text)} caractères) : site vide ou en JavaScript.")
    k = fact_sheet(url, title, text, a.name, a.city)
    if len(k["facts"]) < 200:
        raise SystemExit(f"Fiche trop maigre pour {url} : pas assez d'informations utiles.")
    site_id = a.id or slug(f"{k['name'] or a.name} {k['city'] or a.city}")
    (ROOT / "public" / "k").mkdir(parents=True, exist_ok=True)
    (ROOT / "public" / "k" / f"{site_id}.json").write_text(
        json.dumps({"name": k["name"], "city": k["city"], "contact": k["contact"], "facts": k["facts"]},
                   ensure_ascii=False, indent=1), encoding="utf-8")
    write_demo(site_id, k)
    print(site_id)


if __name__ == "__main__":
    main()

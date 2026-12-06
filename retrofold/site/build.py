"""Assemble le site du guide : la partie libre (page.html, en français, et ses dictionnaires en.json, ja.json, zh.json,
ko.json) et le contenu payant (premium.html en français, premium.<langue>.html traduit), chiffré avec le
code d'accès remis après paiement. La page publiée ne contient que le contenu chiffré : sans le code, il est illisible.

    GUIDE_CODE=XXXX-XXXX python3 build.py            -> dist/index.html

Le code n'est écrit nulle part dans le dépôt. Pour le changer (code qui a fuité), reconstruire avec un autre code.
"""
import base64, hashlib, html as html_lib, json, os, re, sys
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

HERE = os.path.dirname(os.path.abspath(__file__))
ITERATIONS = 250_000
# Les langues traduites : un dictionnaire <langue>.json pour la partie libre, un premium.<langue>.html pour le guide.
LANGS = ("en", "ja", "zh", "ko")

# Le pixel X (mesure des conversions de la pub), dans le <head> de la page publique seulement.
X_PIXEL = """<!-- X conversion tracking base code -->
<script>
!function(e,t,n,s,u,a){e.twq||(s=e.twq=function(){s.exe?s.exe.apply(s,arguments):s.queue.push(arguments);
},s.version='1.1',s.queue=[],u=t.createElement(n),u.async=!0,u.src='https://static.ads-twitter.com/uwt.js',
a=t.getElementsByTagName(n)[0],a.parentNode.insertBefore(u,a))}(window,document,'script');
twq('config','rigcx');
</script>
<!-- End X conversion tracking base code -->
"""


def normalise(code):
    """Le code tel que la page le reforme à la saisie : majuscules, sans espace ni tiret."""
    return "".join(c for c in code.upper() if c.isalnum())


def sections(html, ids):
    """Le texte lisible des sections demandées de premium*.html (une ligne par paragraphe, élément de liste ou titre)."""
    out = []
    for sid in ids:
        m = re.search(r'<section[^>]*\bid="' + re.escape(sid) + r'"[^>]*>(.*?)</section>', html, re.S)
        if not m:
            sys.exit(f"premium : section {sid} introuvable")
        t = re.sub(r"<(script|style)\b.*?</\1>", " ", m.group(1), flags=re.S)
        t = re.sub(r"<br\s*/?>|</(p|li|h[1-6]|div|tr|summary|figcaption)>", "\n", t)
        t = re.sub(r"<[^>]+>", " ", t)
        t = html_lib.unescape(t).replace("\u00a0", " ").replace("\u202f", " ")
        lines = [re.sub(r"[ \t]+", " ", l).strip() for l in t.split("\n")]
        out.append("\n".join(l for l in lines if l))
    return "\n\n".join(out)


def coffre(html, code):
    salt, iv = os.urandom(16), os.urandom(12)
    key = PBKDF2HMAC(hashes.SHA256(), 32, salt, ITERATIONS).derive(normalise(code).encode())
    data = AESGCM(key).encrypt(iv, html.encode(), None)
    b64 = lambda b: base64.b64encode(b).decode()
    return {"salt": b64(salt), "iv": b64(iv), "data": b64(data), "iterations": ITERATIONS}


def main():
    code = os.environ.get("GUIDE_CODE", "")
    if len(normalise(code)) < 8:
        sys.exit("GUIDE_CODE : le code d'accès doit compter au moins 8 lettres ou chiffres")
    page = open(os.path.join(HERE, "page.html"), encoding="utf-8").read()
    read = lambda name: open(os.path.join(HERE, name), encoding="utf-8").read()
    premium = read("premium.html")
    marker, words = "/*__COFFRE__*/null", "/*__DICT__*/{}"
    if page.count(marker) != 1 or page.count(words) != 1:
        sys.exit("page.html : repère du coffre ou du dictionnaire introuvable")
    # Un coffre par langue, ouvert par le même code ; les dictionnaires de la partie libre viennent de <langue>.json.
    guides = {"fr": premium, **{l: read(f"premium.{l}.html") for l in LANGS}}
    vaults = {l: coffre(src, code) for l, src in guides.items()}
    dicts = {l: json.loads(read(f"{l}.json")) for l in LANGS}
    for l, d in dicts.items():
        if set(d) != set(dicts["en"]):
            sys.exit(f"{l}.json : les clés ne sont pas celles de en.json")
    out = page.replace(marker, json.dumps(vaults)).replace(words, json.dumps(dicts, ensure_ascii=False).replace("<", "\\u003c"))
    os.makedirs(os.path.join(HERE, "dist"), exist_ok=True)
    with open(os.path.join(HERE, "dist", "index.html"), "w", encoding="utf-8") as f:
        f.write(out)
    print(f"dist/index.html : {len(out) // 1024} Ko, contenu payant chiffré en {len(vaults)} langues ({len(premium) // 1024} Ko en clair en français)")
    # Le même site en page complète pour l'hébergement public (Netlify) : SITE_URL donne l'adresse absolue de l'aperçu.
    site = os.environ.get("SITE_URL", "https://switch-iphone-guide.netlify.app").rstrip("/")
    head = f"""<!doctype html>
<html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="description" content="Switch games on your iPhone: the step-by-step guide. No jailbreak, no computer. iPhone, iPad and Apple TV.">
<meta property="og:type" content="website"><meta property="og:url" content="{site}/">
<meta property="og:title" content="Switch games on your iPhone — the step-by-step guide">
<meta property="og:description" content="No jailbreak. No computer. iPhone, iPad and Apple TV, every step explained.">
<meta property="og:image" content="{site}/og.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="675">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="{site}/og.jpg">
<meta name="theme-color" content="#020604">
""" + X_PIXEL + """</head><body>
"""
    pub = os.path.join(HERE, "public", "web")
    os.makedirs(pub, exist_ok=True)
    with open(os.path.join(pub, "index.html"), "w", encoding="utf-8") as f:
        f.write(head + out + "\n</body></html>\n")
    print("public/web/index.html : la page complète pour Netlify")
    # Pour l'assistant du site public (public/netlify/functions/assistant.mts) : le texte du guide par langue et par
    # parcours, et l'empreinte du code d'accès (jamais le code). Ce fichier n'est pas servi : il part avec la fonction.
    texte = {lang: {"iphone": sections(src, ["guide", "fulldex", "depannage"]), "appletv": sections(src, ["guide-tv"])}
             for lang, src in guides.items()}
    texte["hash"] = hashlib.sha256(normalise(code).encode()).hexdigest()
    fn = os.path.join(HERE, "public", "netlify", "functions", "guide.json")
    with open(fn, "w", encoding="utf-8") as f:
        json.dump(texte, f, ensure_ascii=False, indent=1)
    print(f"public/netlify/functions/guide.json : {os.path.getsize(fn) // 1024} Ko de guide pour l'assistant")


if __name__ == "__main__":
    main()

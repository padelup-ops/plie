"""Assemble le site du guide : la partie libre (page.html, en français, et son dictionnaire anglais en.json) et le
contenu payant (premium.html en français, premium.en.html en anglais), chiffré avec le
code d'accès remis après paiement. La page publiée ne contient que le contenu chiffré : sans le code, il est illisible.

    GUIDE_CODE=XXXX-XXXX python3 build.py            -> dist/index.html

Le code n'est écrit nulle part dans le dépôt. Pour le changer (code qui a fuité), reconstruire avec un autre code.
"""
import base64, json, os, sys
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

HERE = os.path.dirname(os.path.abspath(__file__))
ITERATIONS = 250_000


def normalise(code):
    """Le code tel que la page le reforme à la saisie : majuscules, sans espace ni tiret."""
    return "".join(c for c in code.upper() if c.isalnum())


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
    marker, words = "/*__COFFRE__*/null", "/*__EN__*/{}"
    if page.count(marker) != 1 or page.count(words) != 1:
        sys.exit("page.html : repère du coffre ou du dictionnaire introuvable")
    # Un coffre par langue, ouvert par le même code ; le dictionnaire anglais de la partie libre vient de en.json.
    vaults = {"fr": coffre(premium, code), "en": coffre(read("premium.en.html"), code)}
    out = page.replace(marker, json.dumps(vaults)).replace(words, json.dumps(json.loads(read("en.json")), ensure_ascii=False).replace("<", "\\u003c"))
    os.makedirs(os.path.join(HERE, "dist"), exist_ok=True)
    with open(os.path.join(HERE, "dist", "index.html"), "w", encoding="utf-8") as f:
        f.write(out)
    print(f"dist/index.html : {len(out) // 1024} Ko, contenu payant chiffré ({len(premium) // 1024} Ko en clair)")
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
</head><body>
"""
    pub = os.path.join(HERE, "dist", "public")
    os.makedirs(pub, exist_ok=True)
    with open(os.path.join(pub, "index.html"), "w", encoding="utf-8") as f:
        f.write(head + out + "\n</body></html>\n")
    print("dist/public/index.html : la page complète pour Netlify")


if __name__ == "__main__":
    main()

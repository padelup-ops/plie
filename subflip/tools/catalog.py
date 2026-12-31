"""SUBFLIP : fabrique assets/catalog.json, la liste des services proposés à l'ajout d'un abonnement.

  python3 tools/catalog.py <dossier du paquet simple-icons>

Le dossier vient de `npm pack simple-icons && tar xzf simple-icons-*.tgz` (dossier « package »). Les dessins
de simple-icons sont sous licence CC0 ; les marques restent la propriété de leurs détenteurs (voir NOTICE.md).

Chaque service a une tuile : une couleur de fond, une couleur de dessin, et soit un tracé (case 24 x 24),
soit plusieurs tracés de couleurs différentes, soit, quand simple-icons n'a pas le logo, une ou deux lettres.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "catalog.json")

# id, nom, slug simple-icons (None = lettres), puis options :
#   bg / fg  couleurs de la tuile (par défaut la couleur de la marque, dessin blanc ou noir selon le contraste)
#   scale    part de la tuile occupée par le dessin (0.70 par défaut)
#   mono     lettres affichées quand il n'y a pas de dessin (par défaut l'initiale)
#   top      proposé en premier dans la liste
SERVICES = [
    # Vidéo
    ("netflix", "Netflix", "netflix", dict(bg="000000", fg="E50914", scale=0.74, top=1)),
    ("youtube", "YouTube Premium", "youtube", dict(bg="FFFFFF", fg="FF0000", top=1)),
    ("disneyplus", "Disney+", None, dict(bg="0C2B6B", mono="D+", top=1)),
    ("primevideo", "Prime Video", None, dict(bg="1A98FF", mono="P", top=1)),
    ("appletv", "Apple TV+", "appletv", dict(bg="000000")),
    ("max", "Max", "max", dict()),
    ("hbo", "HBO", "hbo", dict()),
    ("hulu", "Hulu", None, dict(bg="1CE783", fg="0B0C0F", mono="h")),
    ("paramountplus", "Paramount+", "paramountplus", dict()),
    ("peacock", "Peacock", None, dict(bg="000000", mono="P")),
    ("crunchyroll", "Crunchyroll", "crunchyroll", dict()),
    ("canalplus", "Canal+", None, dict(bg="000000", mono="C+")),
    ("mubi", "MUBI", "mubi", dict()),
    ("plex", "Plex", "plex", dict(bg="1F2326", fg="EBAF00")),
    ("dazn", "DAZN", "dazn", dict(bg="0C161C", fg="F8F8F5")),
    ("twitch", "Twitch", "twitch", dict()),
    ("viaplay", "Viaplay", "viaplay", dict()),
    ("molotov", "Molotov", None, dict(bg="101010", fg="FFD100", mono="M")),
    ("espnplus", "ESPN+", None, dict(bg="D50A0A", mono="E+")),
    # Musique et audio
    ("spotify", "Spotify", "spotify", dict(bg="121212", fg="1ED760", scale=0.78, top=1)),
    ("applemusic", "Apple Music", "applemusic", dict(bg="FA243C", fg="FFFFFF", top=1)),
    ("youtubemusic", "YouTube Music", "youtubemusic", dict(bg="FFFFFF", fg="FF0000", scale=0.76)),
    ("deezer", "Deezer", "deezer", dict()),
    ("tidal", "TIDAL", "tidal", dict()),
    ("soundcloud", "SoundCloud", "soundcloud", dict()),
    ("qobuz", "Qobuz", None, dict(bg="000000", mono="Q")),
    ("amazonmusic", "Amazon Music", None, dict(bg="25D1DA", fg="0B0C0F", mono="am")),
    ("pandora", "Pandora", "pandora", dict()),
    ("audible", "Audible", "audible", dict()),
    # Stockage
    ("icloud", "iCloud+", "icloud", dict(bg="FFFFFF", fg="3693F3", top=1)),
    ("googleone", "Google One", "@googleone", dict(bg="FFFFFF", scale=0.95, top=1)),
    ("dropbox", "Dropbox", "dropbox", dict(scale=0.79, top=1)),
    ("googledrive", "Google Drive", "googledrive", dict(bg="FFFFFF", fg="4285F4")),
    ("onedrive", "OneDrive", None, dict(bg="0364B8", mono="O")),
    ("box", "Box", "box", dict()),
    ("mega", "MEGA", "mega", dict()),
    ("pcloud", "pCloud", None, dict(bg="17BED0", mono="p")),
    ("backblaze", "Backblaze", "backblaze", dict()),
    # Travail et création
    ("notion", "Notion", "notion", dict(bg="FFFFFF", fg="000000", scale=0.90, top=1)),
    ("figma", "Figma", "@figma", dict(bg="1E1E1E", scale=0.80, top=1)),
    ("microsoft365", "Microsoft 365", None, dict(bg="0078D4", mono="M", top=1)),
    ("adobe", "Adobe Creative Cloud", None, dict(bg="DA1F26", mono="Cc", top=1)),
    ("canva", "Canva", None, dict(bg="00C4CC", mono="C")),
    ("slack", "Slack", None, dict(bg="4A154B", mono="S")),
    ("zoom", "Zoom", "zoom", dict()),
    ("github", "GitHub", "github", dict()),
    ("evernote", "Evernote", "evernote", dict()),
    ("todoist", "Todoist", "todoist", dict()),
    ("trello", "Trello", "trello", dict()),
    ("linear", "Linear", "linear", dict()),
    ("obsidian", "Obsidian", "obsidian", dict()),
    ("grammarly", "Grammarly", "grammarly", dict()),
    ("setapp", "Setapp", "setapp", dict()),
    ("raycast", "Raycast", "raycast", dict()),
    ("framer", "Framer", "framer", dict()),
    ("sketch", "Sketch", "sketch", dict()),
    ("jetbrains", "JetBrains", "jetbrains", dict()),
    ("cursor", "Cursor", "cursor", dict()),
    ("replit", "Replit", "replit", dict()),
    ("airtable", "Airtable", "airtable", dict()),
    ("asana", "Asana", "asana", dict()),
    ("clickup", "ClickUp", "clickup", dict()),
    ("miro", "Miro", "miro", dict()),
    ("loom", "Loom", "loom", dict()),
    ("calendly", "Calendly", "calendly", dict()),
    ("typeform", "Typeform", "typeform", dict()),
    ("mailchimp", "Mailchimp", "mailchimp", dict()),
    ("hubspot", "HubSpot", "hubspot", dict()),
    ("zapier", "Zapier", "zapier", dict()),
    ("things", "Things", "things", dict()),
    ("hey", "HEY", "hey", dict()),
    ("protonmail", "Proton Mail", "protonmail", dict()),
    ("tuta", "Tuta", "tuta", dict()),
    ("fastmail", "Fastmail", None, dict(bg="0067B9", mono="F")),
    ("superhuman", "Superhuman", None, dict(bg="1B1B1F", mono="S")),
    # IA
    ("chatgpt", "ChatGPT", None, dict(bg="0D0D0D", mono="G", top=1)),
    ("claude", "Claude", "claude", dict(top=1)),
    ("perplexity", "Perplexity", "perplexity", dict()),
    ("midjourney", "Midjourney", None, dict(bg="0B0F2B", mono="M")),
    # Mots de passe et VPN
    ("1password", "1Password", "1password", dict()),
    ("dashlane", "Dashlane", "dashlane", dict()),
    ("bitwarden", "Bitwarden", "bitwarden", dict()),
    ("lastpass", "LastPass", "lastpass", dict()),
    ("nordvpn", "NordVPN", "nordvpn", dict()),
    ("expressvpn", "ExpressVPN", "expressvpn", dict()),
    ("proton", "Proton", "proton", dict()),
    ("mullvad", "Mullvad VPN", "mullvad", dict()),
    ("surfshark", "Surfshark", "surfshark", dict()),
    # Jeux
    ("playstation", "PlayStation Plus", "playstation", dict()),
    ("xbox", "Xbox Game Pass", None, dict(bg="107C10", mono="X")),
    ("nintendo", "Nintendo Switch Online", None, dict(bg="E60012", mono="N")),
    ("steam", "Steam", "steam", dict()),
    ("ea", "EA Play", "ea", dict()),
    ("ubisoft", "Ubisoft+", "ubisoft", dict()),
    ("applearcade", "Apple Arcade", "applearcade", dict()),
    ("geforcenow", "GeForce NOW", "nvidia", dict()),
    ("roblox", "Roblox", "roblox", dict()),
    ("epicgames", "Epic Games", "epicgames", dict()),
    ("riotgames", "Riot Games", "riotgames", dict()),
    ("discord", "Discord Nitro", "discord", dict()),
    # Sport, santé, apprentissage
    ("strava", "Strava", "strava", dict()),
    ("peloton", "Peloton", "peloton", dict()),
    ("fitbit", "Fitbit Premium", "fitbit", dict()),
    ("headspace", "Headspace", "headspace", dict()),
    ("calm", "Calm", None, dict(bg="2D6CDF", mono="C")),
    ("myfitnesspal", "MyFitnessPal", None, dict(bg="0066EE", mono="M")),
    ("duolingo", "Duolingo", "duolingo", dict()),
    ("babbel", "Babbel", None, dict(bg="FF6B00", mono="B")),
    ("coursera", "Coursera", "coursera", dict()),
    ("udemy", "Udemy", "udemy", dict()),
    ("skillshare", "Skillshare", "skillshare", dict()),
    ("masterclass", "MasterClass", None, dict(bg="000000", fg="E32652", mono="M")),
    # Lecture et médias
    ("nytimes", "The New York Times", None, dict(bg="000000", mono="T")),
    ("medium", "Medium", "medium", dict()),
    ("substack", "Substack", "substack", dict()),
    ("patreon", "Patreon", "patreon", dict()),
    ("kindle", "Kindle Unlimited", None, dict(bg="1A98FF", mono="K")),
    ("scribd", "Scribd", None, dict(bg="1E7B85", mono="S")),
    ("feedly", "Feedly", "feedly", dict()),
    ("instapaper", "Instapaper", "instapaper", dict()),
    ("lemonde", "Le Monde", None, dict(bg="000000", mono="M")),
    # Réseaux
    ("x", "X Premium", "x", dict()),
    ("telegram", "Telegram Premium", "telegram", dict()),
    ("linkedin", "LinkedIn Premium", None, dict(bg="0A66C2", mono="in")),
    ("tinder", "Tinder", "tinder", dict()),
    ("bumble", "Bumble", None, dict(bg="FFC629", fg="1D1D1F", mono="B")),
    # Achats, argent, téléphone
    ("amazonprime", "Amazon Prime", None, dict(bg="232F3E", mono="a", top=1)),
    ("uber", "Uber One", "uber", dict()),
    ("revolut", "Revolut", "revolut", dict()),
    ("n26", "N26", "n26", dict()),
    ("orange", "Orange", "orange", dict()),
    ("free", "Free", None, dict(bg="CD1E25", mono="f")),
    ("sfr", "SFR", None, dict(bg="E2001A", mono="S")),
    ("bouygues", "Bouygues Telecom", None, dict(bg="009DCC", mono="B")),
    # Sites et serveurs
    ("shopify", "Shopify", "shopify", dict()),
    ("squarespace", "Squarespace", "squarespace", dict()),
    ("wix", "Wix", "wix", dict()),
    ("webflow", "Webflow", "webflow", dict()),
    ("vercel", "Vercel", "vercel", dict()),
    ("netlify", "Netlify", "netlify", dict()),
    ("digitalocean", "DigitalOcean", "digitalocean", dict()),
    ("cloudflare", "Cloudflare", "cloudflare", dict()),
    ("heroku", "Heroku", None, dict(bg="430098", mono="H")),
]

# Logos en plusieurs couleurs, dessinés ici dans une case 24 x 24.
LAYERS = {
    "@figma": [
        ("F24E1E", "M12 0H8a4 4 0 0 0 0 8h4z"),
        ("FF7262", "M12 0h4a4 4 0 0 1 0 8h-4z"),
        ("A259FF", "M12 8H8a4 4 0 0 0 0 8h4z"),
        ("1ABCFE", "M20 12a4 4 0 1 1-8 0a4 4 0 1 1 8 0z"),
        ("0ACF83", "M12 16H8a4 4 0 0 0 0 8a4 4 0 0 0 4-4z"),
    ],
    "@googleone": [
        ("EA4335", "M9.744 10.434L16.744 5.934A2.3 2.3 0 0 0 14.256 2.066L7.256 6.566A2.3 2.3 0 0 0 9.744 10.434z"),
        ("FBBC04", "M13.2 9.5V4a2.3 2.3 0 0 1 4.6 0v5.5z"),
        ("34A853", "M13.2 9.5h4.6v5h-4.6z"),
        ("4285F4", "M13.2 14.5h4.6V20a2.3 2.3 0 0 1-4.6 0z"),
    ],
}


def luminance(hex6):
    r, g, b = (int(hex6[i:i + 2], 16) / 255 for i in (0, 2, 4))
    lin = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    package = sys.argv[1]
    brands = {x["slug"]: x for x in json.load(open(os.path.join(package, "data", "simple-icons.json"), encoding="utf8"))}
    version = json.load(open(os.path.join(package, "package.json"), encoding="utf8"))["version"]
    out, missing, seen = [], [], set()
    for sid, name, slug, opt in SERVICES:
        if sid in seen:
            print("ÉCHEC   identifiant en double :", sid)
            sys.exit(1)
        seen.add(sid)
        entry = {"id": sid, "name": name}
        if slug and slug.startswith("@"):
            entry["layers"] = [{"color": c, "path": p} for c, p in LAYERS[slug]]
            bg = opt["bg"]
        elif slug:
            svg = os.path.join(package, "icons", slug + ".svg")
            if slug not in brands or not os.path.exists(svg):
                missing.append(slug)
                continue
            entry["path"] = re.search(r'<path d="([^"]+)"', open(svg, encoding="utf8").read()).group(1)
            bg = opt.get("bg") or brands[slug]["hex"].upper()
        else:
            entry["mono"] = opt.get("mono") or name[0]
            bg = opt["bg"]
        entry["bg"] = bg
        entry["fg"] = opt.get("fg") or ("FFFFFF" if luminance(bg) < 0.6 else "111111")
        if luminance(bg) > 0.85:
            entry["border"] = True
        if "scale" in opt:
            entry["scale"] = opt["scale"]
        if opt.get("top"):
            entry["top"] = True
        out.append(entry)
    if missing:
        print("ÉCHEC   dessins absents de simple-icons", version, ":", ", ".join(missing))
        sys.exit(1)
    with open(OUT, "w", encoding="utf8") as f:
        f.write("[\n" + ",\n".join(json.dumps(e, ensure_ascii=False, separators=(",", ":")) for e in out) + "\n]\n")
    drawn = sum(1 for e in out if "mono" not in e)
    print(f"ok      {len(out)} services ({drawn} dessinés, {len(out) - drawn} en lettres), simple-icons {version} ->", os.path.relpath(OUT))


main()

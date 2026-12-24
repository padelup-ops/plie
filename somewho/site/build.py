"""Builds the landing page of Somewho into site/dist, from what the App Store page already says.

    python3 site/build.py          (needs ffmpeg, to make the screenshots lighter)

Texts come from store/listing.json (subtitle and promotional text), store/shots.json (captions, used as
descriptions of the pictures) and, for the letters, from the app's own words in app/src/locales; the pictures are
the iPhone screenshots of store/shots. The few words that only exist here are in WORDS below. The page shows « coming soon » until Apple lists the app, then links to it.
"""
import json
import os
import re
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "dist")
APP_ID = "6845779365"
PLAY_ID = "com.padelup.somewho"
SERVER = "https://server-production-7c66f09c.up.railway.app"
SITE = "https://somewho.netlify.app"  # where the page is published: link previews need full addresses

# Language of the app -> its locale on the App Store, and its own name.
LANGS = {
    "fr": ("fr-FR", "Français"), "en": ("en-US", "English"), "es": ("es-ES", "Español"), "pt": ("pt-BR", "Português"),
    "de": ("de-DE", "Deutsch"), "it": ("it", "Italiano"), "ru": ("ru", "Русский"), "ar": ("ar-SA", "العربية"),
    "hi": ("hi", "हिन्दी"), "zh": ("zh-Hans", "中文"), "ja": ("ja", "日本語"), "ko": ("ko", "한국어"),
    "id": ("id", "Bahasa Indonesia"), "tr": ("tr", "Türkçe"),
}
# soon, get, free, privacy, help
WORDS = {
    "fr": ("Bientôt sur l’App Store", "Télécharger sur l’App Store", "Gratuit · iPhone et iPad", "Confidentialité et règles", "Aide"),
    "en": ("Coming soon on the App Store", "Download on the App Store", "Free · iPhone and iPad", "Privacy and rules", "Help"),
    "es": ("Próximamente en el App Store", "Descargar en el App Store", "Gratis · iPhone y iPad", "Privacidad y normas", "Ayuda"),
    "pt": ("Em breve na App Store", "Baixar na App Store", "Grátis · iPhone e iPad", "Privacidade e regras", "Ajuda"),
    "de": ("Bald im App Store", "Im App Store laden", "Kostenlos · iPhone und iPad", "Datenschutz und Regeln", "Hilfe"),
    "it": ("Presto su App Store", "Scarica su App Store", "Gratis · iPhone e iPad", "Privacy e regole", "Aiuto"),
    "ru": ("Скоро в App Store", "Загрузить в App Store", "Бесплатно · iPhone и iPad", "Конфиденциальность и правила", "Помощь"),
    "ar": ("قريبًا على App Store", "التنزيل من App Store", "مجاني · iPhone و iPad", "الخصوصية والقواعد", "المساعدة"),
    "hi": ("जल्द ही App Store पर", "App Store से डाउनलोड करें", "मुफ़्त · iPhone और iPad", "गोपनीयता और नियम", "सहायता"),
    "zh": ("即将登陆 App Store", "在 App Store 下载", "免费 · iPhone 和 iPad", "隐私与规则", "帮助"),
    "ja": ("まもなく App Store に登場", "App Store からダウンロード", "無料 · iPhone と iPad", "プライバシーとルール", "ヘルプ"),
    "ko": ("곧 App Store에 출시", "App Store에서 다운로드", "무료 · iPhone 및 iPad", "개인정보 및 규칙", "도움말"),
    "id": ("Segera hadir di App Store", "Unduh di App Store", "Gratis · iPhone dan iPad", "Privasi dan aturan", "Bantuan"),
    "tr": ("Yakında App Store’da", "App Store’dan indir", "Ücretsiz · iPhone ve iPad", "Gizlilik ve kurallar", "Yardım"),
}

listing = json.load(open(os.path.join(ROOT, "store", "listing.json"), encoding="utf-8"))["locales"]
captions = json.load(open(os.path.join(ROOT, "store", "shots.json"), encoding="utf-8"))["captions"]



def app_words(lang, *keys):
    """Texts of the letters as the app says them: `key: '...'` lines of the `letters` block of a locale file."""
    source = open(os.path.join(ROOT, "app", "src", "locales", f"{lang}.ts"), encoding="utf-8").read()
    block = source[source.index("\n  letters: {"):]
    found = []
    for key in keys:
        m = re.search(r"\n    %s:\s*(['\"`])((?:\\.|(?!\1).)*)\1,\n" % key, block)
        if not m or "${" in m.group(2):
            raise SystemExit(f"{lang}.ts: letters.{key} not found as a plain text")
        found.append(re.sub(r"\\(.)", r"\1", m.group(2)))
    return found


text = {}
for lang, (locale, _) in LANGS.items():
    soon, get, free, privacy, help_ = WORDS[lang]
    tagline, pitch, one_reader, one_reply = app_words(lang, "tagline", "pitch", "writeHint", "replyHint")
    text[lang] = {
        "h1": listing[locale]["subtitle"], "lead": listing[locale]["promotionalText"],
        "soon": soon, "get": get, "free": free, "privacy": privacy, "help": help_,
        "shots": [c.replace("\n", " ") for c in captions[lang]],
        "letters": {"title": tagline, "pitch": pitch, "points": [one_reader, one_reply]},
    }

shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(os.path.join(OUT, "shots"))
os.makedirs(os.path.join(OUT, "fonts"))

page = open(os.path.join(HERE, "page.html"), encoding="utf-8").read()
options = "".join(f'<option value="{lang}">{name}</option>' for lang, (_, name) in LANGS.items())
page = (page.replace("__APP_ID__", APP_ID).replace("__SERVER__", SERVER).replace("__LANGUAGE_OPTIONS__", options)
        .replace("__TEXT__", json.dumps(text, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")))
# What a visitor without scripts, a search engine or a link preview reads: the English words.
en = text["en"]
about = f"{en['lead']} {en['letters']['title']} {en['letters']['pitch']}"
page = (page.replace("<title>Somewho</title>", f"<title>Somewho · {en['h1']}</title>")
        .replace('name="description" content=""', f'name="description" content="{about}"')
        .replace('property="og:description" content=""', f'property="og:description" content="{about}"')
        .replace('property="og:title" content="Somewho"', f'property="og:title" content="Somewho · {en["h1"]}"')
        .replace('property="og:image" content="og.jpg"', f'property="og:image" content="{SITE}/og.jpg">\n<meta property="og:url" content="{SITE}/"'))
open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(page)

# One link for every phone (/get): it sends an iPhone to the App Store and an Android phone to Google Play.
get = (open(os.path.join(HERE, "get.html"), encoding="utf-8").read()
       .replace("__APPLE__", f"https://apps.apple.com/app/id{APP_ID}")
       .replace("__PLAY__", f"https://play.google.com/store/apps/details?id={PLAY_ID}")
       .replace("__SITE__", SITE).replace("__ABOUT__", about))
os.makedirs(os.path.join(OUT, "get"), exist_ok=True)
open(os.path.join(OUT, "get", "index.html"), "w", encoding="utf-8").write(get)

for font in ("Satoshi-Medium.ttf", "Satoshi-Bold.ttf"):
    shutil.copy(os.path.join(ROOT, "app", "assets", "fonts", font), os.path.join(OUT, "fonts", font))
shutil.copy(os.path.join(HERE, "og.jpg"), os.path.join(OUT, "og.jpg"))
subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(ROOT, "app", "assets", "icon.png"), "-vf", "scale=180:180:flags=lanczos",
                os.path.join(OUT, "icon.png")], check=True)
for lang in LANGS:
    for i in range(1, 7):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(ROOT, "store", "shots", f"iphone-{lang}-{i}.jpg"),
                        "-vf", "scale=645:-1:flags=lanczos", "-q:v", "4", os.path.join(OUT, "shots", f"{lang}-{i}.jpg")], check=True)
size = sum(os.path.getsize(os.path.join(d, f)) for d, _, files in os.walk(OUT) for f in files)
print(f"site/dist: {len(LANGS)} languages, {size / 1e6:.1f} MB")

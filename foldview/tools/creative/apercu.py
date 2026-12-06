"""L'aperçu vidéo de la fiche App Store de FoldView Clock : 886 × 1920, 30 images par seconde, H.264 et son AAC,
24 secondes, en français et en anglais.

    python3 apercu.py <dossier des films>

Les images sont celles de l'app elle-même : les films « iphone-apercu-*.mp4 » que la CI enregistre dans le simulateur
(branche ci-foldview), la tête qui va et vient. Six plans de quatre secondes, coupés net, une ligne de texte en haut
de chacun. Le son est fabriqué par ../promo/son.py.
"""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FILMS = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(HERE, "..", "..", "promo")
BRICOLAGE = os.path.join(HERE, "..", "..", "site", "assets", "bricolage.woff2")
W, H, FPS, CUT = 886, 1920, 30, 4.0
START = 2.6   # on saute le début de chaque film : la pièce finit de s'installer

# Le plan, puis sa ligne dans chaque langue.
PLANS = [
    ("vivant", {"fr": "Bouge la tête :\nla pièce te suit.", "en": "Move your head:\nthe room follows."}),
    ("serre", {"fr": "Une horloge posée\ndans son décor.", "en": "A clock sitting\nin its own room."}),
    ("focus", {"fr": "Minuteur\net concentration.", "en": "Timer\nand focus."}),
    ("nuit", {"fr": "La nuit,\nelle veille.", "en": "At night,\nit keeps watch."}),
    ("noel", {"fr": "Des décors\npour chaque saison.", "en": "Rooms for\nevery season."}),
    ("neon", {"fr": "FoldView Clock", "en": "FoldView Clock"}),
]


def caption(text, path):
    """La ligne de texte, sur fond transparent : blanche, avec une ombre douce pour rester lisible sur tous les décors."""
    font = ImageFont.truetype(BRICOLAGE, 66)
    font.set_variation_by_name(b"ExtraBold")
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    at = (W / 2, 250)
    ImageDraw.Draw(shadow).multiline_text(at, text, font=font, fill=(0, 0, 0, 210), anchor="ma", align="center", spacing=10)
    layer.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(14)))
    layer.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(5)))
    ImageDraw.Draw(layer).multiline_text(at, text, font=font, fill=(255, 255, 255, 255), anchor="ma", align="center", spacing=10)
    layer.save(path)


def run(*args):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args], check=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    missing = [name for name, _ in PLANS if not os.path.exists(os.path.join(FILMS, f"iphone-apercu-{name}.mp4"))]
    if missing:
        sys.exit("films manquants : " + ", ".join(missing))
    total = CUT * len(PLANS)
    with tempfile.TemporaryDirectory() as work:
        sound = os.path.join(work, "son.wav")
        cuts = ",".join(str(CUT * i) for i in range(1, len(PLANS)))
        subprocess.run([sys.executable, os.path.join(HERE, "..", "promo", "son.py"), sound, str(total), str(total - CUT), cuts], check=True)
        for lang in ("fr", "en"):
            inputs, chain = [], []
            for i, (name, lines) in enumerate(PLANS):
                text = os.path.join(work, f"{lang}-{i}.png")
                caption(lines[lang], text)
                inputs += ["-ss", str(START), "-t", str(CUT), "-i", os.path.join(FILMS, f"iphone-apercu-{name}.mp4"), "-i", text]
                # Le film remplit le cadre (on rogne un cheveu sur les côtés), puis reçoit sa ligne de texte.
                chain.append(f"[{2 * i}:v]fps={FPS},scale={W}:{H}:force_original_aspect_ratio=increase:flags=lanczos,"
                             f"crop={W}:{H},tpad=stop_mode=clone:stop_duration={CUT},trim=duration={CUT},setpts=PTS-STARTPTS[v{i}];[v{i}][{2 * i + 1}:v]overlay=0:0[p{i}]")
            chain.append("".join(f"[p{i}]" for i in range(len(PLANS))) + f"concat=n={len(PLANS)}:v=1:a=0,format=yuv420p[v]")
            out = os.path.join(OUT, f"foldview-apercu-{lang}.mp4")
            run(*inputs, "-i", sound, "-filter_complex", ";".join(chain), "-map", "[v]", "-map", f"{2 * len(PLANS)}:a",
                "-r", str(FPS), "-c:v", "libx264", "-preset", "slow", "-profile:v", "high", "-level:v", "4.0",
                "-b:v", "10M", "-maxrate", "12M", "-bufsize", "20M", "-tag:v", "avc1",
                "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-t", str(total), "-movflags", "+faststart", out)
            print("vidéo :", out)

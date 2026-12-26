# SAVEGIF : dessine l'icône de l'app et celles du tiroir iMessage. `python3 tools/icons.py` dans savegif/.
# Le motif du site : fond citron vert, « GIF » en vert forêt.
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

LIME = (0x9F, 0xE8, 0x70)
FOREST = (0x16, 0x33, 0x00)
FONT = "/usr/share/fonts/opentype/inter/Inter-Black.otf"


def icon(width, height):
    """L'icône, dessinée quatre fois trop grande puis réduite pour des bords nets."""
    scale = 4
    image = Image.new("RGB", (width * scale, height * scale), LIME)
    draw = ImageDraw.Draw(image)
    size = int(min(width, height) * scale * 0.44)
    font = ImageFont.truetype(FONT, size)
    box = draw.textbbox((0, 0), "GIF", font=font)
    x = (width * scale - (box[2] - box[0])) / 2 - box[0]
    y = (height * scale - (box[3] - box[1])) / 2 - box[1]
    draw.text((x, y), "GIF", font=font, fill=FOREST)
    return image.resize((width, height), Image.LANCZOS)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    app = os.path.join(root, "App", "Assets.xcassets", "AppIcon.appiconset")
    icon(1024, 1024).save(os.path.join(app, "icon.png"))
    with open(os.path.join(app, "Contents.json"), "w") as out:
        json.dump({"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
                   "info": {"author": "xcode", "version": 1}}, out, indent=2)

    # Les tailles que Messages demande (largeur × hauteur en points, échelle, usage).
    sizes = [
        ("iphone", 29, 29, 2, None), ("iphone", 29, 29, 3, None),
        ("iphone", 60, 45, 2, None), ("iphone", 60, 45, 3, None),
        ("ipad", 29, 29, 2, None), ("ipad", 67, 50, 2, None), ("ipad", 74, 55, 2, None),
        ("ios-marketing", 1024, 1024, 1, None),
        ("universal", 27, 20, 2, "ios"), ("universal", 27, 20, 3, "ios"),
        ("universal", 32, 24, 2, "ios"), ("universal", 32, 24, 3, "ios"),
        ("ios-marketing", 1024, 768, 1, "ios"),
    ]
    messages = os.path.join(root, "Messages", "Assets.xcassets", "iMessage App Icon.stickersiconset")
    images = []
    for idiom, w, h, scale, platform in sizes:
        name = f"icon-{idiom}-{w}x{h}@{scale}x.png"
        icon(w * scale, h * scale).save(os.path.join(messages, name))
        entry = {"filename": name, "idiom": idiom, "scale": f"{scale}x", "size": f"{w}x{h}"}
        if platform:
            entry["platform"] = platform
        images.append(entry)
    with open(os.path.join(messages, "Contents.json"), "w") as out:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, out, indent=2)
    for folder in (os.path.join(root, "App", "Assets.xcassets"), os.path.join(root, "Messages", "Assets.xcassets")):
        with open(os.path.join(folder, "Contents.json"), "w") as out:
            json.dump({"info": {"author": "xcode", "version": 1}}, out, indent=2)
    accent = os.path.join(root, "App", "Assets.xcassets", "AccentColor.colorset", "Contents.json")
    with open(accent, "w") as out:
        json.dump({"colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
            "red": "0x16", "green": "0x33", "blue": "0x00", "alpha": "1.000"}}}],
            "info": {"author": "xcode", "version": 1}}, out, indent=2)


if __name__ == "__main__":
    sys.exit(main())

"""FOLDHOLO (anciennement FoldView Clock) : le site (accueil, assistance, confidentialité), en français et en anglais.

    python3 foldview/tools/site.py   ->  foldview/site/{index.html, fr/, en/}

Les pages sont écrites ici, d'après un seul gabarit et deux jeux de textes. La feuille de style, le script et les
images (assets/) sont à côté ; les suites d'images viennent de `node tools/sim/capture.mjs site`.
Ni police ni script venus d'ailleurs, aucun traceur.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "site")
ICON = os.path.join(HERE, "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
MAIL = "hfreecsapple@gmail.com"
# L'adresse publique du site (à remplacer par le nom de domaine quand il sera acheté).
BASE = "https://foldview-clock.netlify.app"
UPDATED = {"fr": "7 décembre 2026", "en": "December 7, 2026"}
LOOK_COLUMNS, LOOK_ROWS, TURN_FRAMES = 31, 5, 90

T = {
    "fr": {
        "lang": "fr", "other": "en", "other_label": "EN", "title": "FoldHolo — tes modèles 3D en relief dans ton écran",
        "description": "FoldHolo montre tes modèles 3D en relief dans l'iPhone : importe un fichier, pose-le derrière la vitre, tourne autour en bougeant la tête. Pensée pour l'iPhone Duo.",
        "nav": [("#essaie", "L'effet"), ("#comment", "Comment"), ("#dedans", "Fonctions"), ("#duo", "iPhone Duo"), ("#prix", "Prix")],
        "soon": "Bientôt sur l'App Store",
        "h1": 'Ton écran devient une fenêtre.',
        "lede": "FoldHolo transforme l'iPhone en vitrine : importe tes modèles 3D, pose-les derrière la vitre, et tourne autour en bougeant la tête. La perspective te suit.",
        "scroll": "Défile",
        "b2_tag": "Déplie", "b2_h": "Déplie. Pose. Regarde.",
        "b2_p": "Posé à moitié plié sur le bureau, l'iPhone Duo devient une petite scène. La moitié à plat est le sol, le mur du fond est juste derrière la moitié relevée, et l'horloge se dresse sur la pliure, dans le coin des deux écrans.",
        "b3_tag": "Suivi de la tête", "b3_h": "Penche-toi. La pièce ne bouge pas.",
        "b3_p": "La caméra avant repère tes yeux et la perspective est recalculée à chaque image. Ce qui est derrière la vitre reste derrière. Ce qui en sort, sort.",
        "hud_angle": "Écran", "hud_eyes": "Yeux", "hud_room": "Pièce 11 × 8 × 9 cm", "hud_scale": "Échelle 1:1",
        "look_tag": "Essaie", "look_h": "Ta souris, c'est ta tête.",
        "look_p": "Déplace le pointeur, ou ton doigt : tu vois ce que verrait quelqu'un assis devant l'iPhone en bougeant la tête. Pas d'effet vidéo, pas de trucage : la même géométrie que dans l'app.",
        "look_p2": "En allant à droite, tu découvres le flanc de l'horloge et ce qu'elle cachait. Elle se tient debout sur la pliure, et les deux moitiés de l'écran la montrent du même œil : rien ne se casse à la charnière.",
        "look_hint": "Bouge le pointeur", "hud_x": "Tête x", "hud_y": "Tête y",
        "turn_tag": "Tourne", "turn_h": "Fais-le tourner.",
        "turn_p": "Glisse pour faire pivoter l'iPhone. Vu de côté, on comprend le tour : la pièce n'existe que pour tes yeux. Les deux moitiés de l'écran, elles, restent parfaitement plates.",
        "turn_p2": "C'est pour ça que l'effet demande de savoir où tu es : chaque image est peinte pour un seul point de vue, le tien.",
        "turn_hint": "Glisse pour tourner", "hud_az": "Azimut",
        "how_tag": "Comment", "how_h": "Trois mesures, à chaque image.",
        "how_p": "Tout se calcule sur l'iPhone, entre deux rafraîchissements de l'écran : jusqu'à 120 fois par seconde.",
        "steps": [
            ("Tes yeux", "La caméra avant mesure la position de tes yeux, en vrais centimètres. Avec le capteur de profondeur quand il existe, à l'écart de tes pupilles sinon. Un filtre calme le tremblement sans ajouter de retard."),
            ("Ton bureau", "Le capteur de mouvement donne l'inclinaison de l'écran ; sur l'iPhone Duo, la charnière donne l'angle exact. Le sol de la pièce reste dans le plan de ton bureau, quelle que soit la pose."),
            ("La perspective", "La pyramide de vue part de tes yeux et passe par les quatre coins réels de l'écran, mesuré au millimètre. Elle devient oblique dès que tu bouges : c'est toute l'illusion."),
        ],
        "in_tag": "Dedans", "in_h": "Une pièce qui vit.",
        "in_p": "Tes modèles 3D d'abord. Puis une horloge, et tout ce qu'on aime avoir sur un bureau, en relief.",
        "free": "Gratuit", "pro": "Pro", "pack": "Pack",
        "tiles": [
            ("model", "wide", "free", "Modèles 3D", "Tes objets, derrière la vitre", "Importe un fichier USDZ, USD, SCN, OBJ ou DAE : il se pose sur le présentoir d'une scène vide. Glisse pour le faire tourner, pince pour l'agrandir, appuie un instant puis glisse pour le déplacer. Un modèle gratuit, six avec Pro. Tes fichiers restent sur l'appareil."),
            ("room", "wide", "free", "Décors", "Quatre pièces, ta lumière", "Bureau zen, chambre de nuit, néon rétro, serre au clair de lune. Tu règles la lumière : sa direction, son intensité, sa chaleur."),
            ("clock", "wide pink", "free", "Horloges", "Quatre horloges en volume", "À volets, à aiguilles, néon, chiffres en relief. Tu les déplaces, les agrandis et les tournes du bout des doigts."),
            ("fish", "", "pro", "Aquarium", "Cinq poissons, un bac en verre", "Ils nagent derrière la vitre, et les reflets du verre suivent ton regard."),
            ("timer", "", "pro", "Minuteur et alarme", "Le temps, posé au sol", "Compte à rebours en relief, pétales ou étoiles à la fin, sonneries douces, notifications."),
            ("photo", "pink", "free", "Photos", "Tes photos, vraiment accrochées", "Encadrées au mur avec une vraie épaisseur. Cinq styles de cadre, diaporama. Elles restent sur l'appareil."),
            ("focus", "", "free", "Concentration", "Un Pomodoro dans la pièce", "25 minutes, 5 de pause. La lumière baisse et se réchauffe pendant les pauses. Statistiques, série de jours."),
            ("sky", "wide", "pro", "Pièce vivante", "Dehors, c'est dedans", "La météo du jour à la fenêtre, la lumière qui suit le soleil, ton prochain rendez-vous sur un post-it, la musique en affiche et une enceinte qui vibre."),
            ("friend", "pink", "pro", "Compagnon", "Pliou te voit", "Il te regarde, te salue quand tu arrives, travaille avec toi, et s'endort quand tu t'éloignes."),
            ("moon", "", "pro", "Nuit", "Un réveil de chevet", "Lumière rouge, écran au minimum, pluie ou vagues pour dormir, et le jour qui monte dix minutes avant l'alarme."),
            ("gift", "", "pack", "Saisons", "Noël, Halloween, Saint-Valentin", "Un décor de fête et son effet de fin de minuteur, par saison."),
        ],
        "duo_tag": "iPhone Duo", "duo_h": "Pensée pour l'écran qui se plie.",
        "duo_p": "Un iPhone à moitié plié tient debout tout seul : c'est une petite scène posée sur le bureau. Ton modèle 3D se dresse sur la pliure, et l'horloge veille à côté. FoldHolo est dessinée pour cette pose, et marche sur tous les autres iPhone.",
        "poses": [
            ("En portable", "La moitié relevée est la fenêtre. La moitié posée prolonge le sol et porte les réglages : la pièce reste toujours entière."),
            ("Ouvert ou fermé", "Sur un support, tout l'écran devient la fenêtre, en portrait comme en paysage. La pièce s'adapte à sa taille réelle."),
            ("Tout iPhone", "iOS 17 ou plus récent. 120 images par seconde sur les écrans ProMotion. Sans capteur de profondeur, la caméra ordinaire suffit."),
        ],
        "priv_tag": "Confidentialité", "priv_h": "Ta caméra regarde. Rien ne sort.",
        "priv_p": "Les images de la caméra sont analysées sur l'appareil, à la volée. Aucune n'est enregistrée, aucune n'est envoyée.",
        "facts": [
            ("Sur l'appareil", "Le suivi de la tête, tes photos et ton calendrier ne quittent jamais l'iPhone."),
            ("Un bouton", "Le suivi se coupe d'un geste. La caméra s'éteint avec lui ; tu regardes alors autour en glissant le doigt."),
            ("Ni compte, ni pub", "Pas d'inscription, pas de traceur, pas de publicité. Dans l'app comme sur ce site."),
        ],
        "price_tag": "Prix", "price_h": "Une fois. Pas d'abonnement.",
        "plans": [
            ("Gratuit", "0 €", "", ["1 modèle 3D, la scène vide", "2 décors", "2 horloges", "Concentration 25 / 5", "3 photos au mur"]),
            ("Pro", "4,99 €", "une fois", ["Jusqu'à 6 modèles 3D", "Tous les décors et toutes les horloges", "Aquarium, minuteur, alarme", "Pièce vivante, compagnon, mode nuit", "Photos sans limite, diaporama, statistiques"]),
            ("Packs de saison", "1,99 €", "chacun", ["Noël", "Halloween", "Saint-Valentin", "Un décor et un effet par pack"]),
        ],
        "final_h": 'Pose ton iPhone. Regarde dedans.',
        "foot_support": "Assistance", "foot_privacy": "Confidentialité", "foot_note": "FoldHolo n'est pas affiliée à Apple. iPhone est une marque d'Apple Inc.",
        "support_title": "Assistance", "privacy_title": "Confidentialité", "home": "Accueil",
    },
    "en": {
        "lang": "en", "other": "fr", "other_label": "FR", "title": "FoldHolo — your 3D models, in real depth inside your screen",
        "description": "FoldHolo shows your 3D models with real depth inside your iPhone: import a file, set it behind the glass, look around it by moving your head. Designed for iPhone Duo.",
        "nav": [("#essaie", "The effect"), ("#comment", "How"), ("#dedans", "Features"), ("#duo", "iPhone Duo"), ("#prix", "Pricing")],
        "soon": "Coming soon to the App Store",
        "h1": 'Your screen becomes a window.',
        "lede": "FoldHolo turns your iPhone into a display case: import your 3D models, set them behind the glass, and look around them by moving your head. The perspective follows you.",
        "scroll": "Scroll",
        "b2_tag": "Unfold", "b2_h": "Unfold. Set down. Look.",
        "b2_p": "Half folded on your desk, iPhone Duo becomes a tiny stage. The flat half is the floor, the back wall sits just behind the raised half, and the clock stands on the fold, in the corner between the two screens.",
        "b3_tag": "Head tracking", "b3_h": "Lean over. The room stays put.",
        "b3_p": "The front camera finds your eyes and the perspective is recomputed every frame. What is behind the glass stays behind. What sticks out, sticks out.",
        "hud_angle": "Screen", "hud_eyes": "Eyes", "hud_room": "Room 11 × 8 × 9 cm", "hud_scale": "Scale 1:1",
        "look_tag": "Try it", "look_h": "Your mouse is your head.",
        "look_p": "Move the pointer, or your finger: you see what someone sitting in front of the iPhone would see while moving their head. No video trick: the same geometry as in the app.",
        "look_p2": "Go right and the side of the clock comes into view, along with what it was hiding. It stands on the fold, and both halves of the screen show it from the same eye: nothing breaks at the hinge.",
        "look_hint": "Move the pointer", "hud_x": "Head x", "hud_y": "Head y",
        "turn_tag": "Turn it", "turn_h": "Spin it around.",
        "turn_p": "Drag to rotate the iPhone. From the side you can see the trick: the room only exists for your eyes. Both halves of the screen stay perfectly flat.",
        "turn_p2": "That is why the effect needs to know where you are: every frame is painted for a single point of view, yours.",
        "turn_hint": "Drag to rotate", "hud_az": "Azimuth",
        "how_tag": "How", "how_h": "Three measurements, every frame.",
        "how_p": "Everything is computed on the iPhone, between two screen refreshes: up to 120 times a second.",
        "steps": [
            ("Your eyes", "The front camera measures where your eyes are, in real centimetres. With the depth sensor when there is one, from the distance between your pupils otherwise. A filter calms the jitter without adding lag."),
            ("Your desk", "The motion sensor gives the tilt of the screen; on iPhone Duo, the hinge gives the exact angle. The floor of the room stays in the plane of your desk, whatever the pose."),
            ("The perspective", "The viewing pyramid starts at your eyes and passes through the four real corners of the screen, measured to the millimetre. It turns oblique as soon as you move: that is the whole illusion."),
        ],
        "in_tag": "Inside", "in_h": "A room that lives.",
        "in_p": "Your 3D models first. Then a clock, and everything you like to keep on a desk, in depth.",
        "free": "Free", "pro": "Pro", "pack": "Pack",
        "tiles": [
            ("model", "wide", "free", "3D models", "Your objects, behind the glass", "Import a USDZ, USD, SCN, OBJ or DAE file: it stands on the turntable of an empty stage. Drag to spin it, pinch to resize, press for a moment then drag to move it. One model free, six with Pro. Your files stay on the device."),
            ("room", "wide", "free", "Rooms", "Four rooms, your light", "Zen desk, night bedroom, retro neon, moonlit greenhouse. You set the light: its direction, its strength, its warmth."),
            ("clock", "wide pink", "free", "Clocks", "Four clocks with real volume", "Flip, analog, neon, block digits. Move them, resize them and turn them with your fingers."),
            ("fish", "", "pro", "Aquarium", "Five fish, a glass tank", "They swim behind the glass, and the reflections follow your gaze."),
            ("timer", "", "pro", "Timer and alarm", "Time, standing on the floor", "A countdown in depth, petals or stars when it ends, gentle sounds, notifications."),
            ("photo", "pink", "free", "Photos", "Your photos, truly hung", "Framed on the wall with real thickness. Five frame styles, slideshow. They stay on the device."),
            ("focus", "", "free", "Focus", "A Pomodoro in the room", "25 minutes, 5 of rest. The light dims and warms during breaks. Stats and day streaks."),
            ("sky", "wide", "pro", "Living room", "Outside comes inside", "Today's weather at the window, light that follows the sun, your next event on a sticky note, your music as a poster and a speaker that thumps."),
            ("friend", "pink", "pro", "Companion", "Pliou sees you", "It looks at you, waves when you arrive, works alongside you, and dozes off when you leave."),
            ("moon", "", "pro", "Night", "A bedside clock", "Red light, screen at its dimmest, rain or waves to fall asleep, and daylight rising ten minutes before your alarm."),
            ("gift", "", "pack", "Seasons", "Christmas, Halloween, Valentine", "A festive room and its end-of-timer effect, one per season."),
        ],
        "duo_tag": "iPhone Duo", "duo_h": "Designed for the screen that folds.",
        "duo_p": "A half-folded iPhone stands on its own: a tiny stage sitting on your desk. Your 3D model stands on the fold, with the clock keeping watch beside it. FoldHolo is designed for that pose, and works on every other iPhone.",
        "poses": [
            ("Like a laptop", "The raised half is the window. The half on the desk continues the floor and holds the controls: the room is never covered."),
            ("Open or closed", "On a stand, the whole screen becomes the window, portrait or landscape. The room adapts to its real size."),
            ("Any iPhone", "iOS 17 or later. 120 frames a second on ProMotion displays. Without a depth sensor, the plain camera is enough."),
        ],
        "priv_tag": "Privacy", "priv_h": "Your camera looks. Nothing leaves.",
        "priv_p": "Camera images are analysed on the device, on the fly. None is recorded, none is sent.",
        "facts": [
            ("On device", "Head tracking, your photos and your calendar never leave the iPhone."),
            ("One button", "Tracking turns off with a tap. The camera turns off with it; you then look around by dragging a finger."),
            ("No account, no ads", "No sign-up, no tracker, no advertising. In the app and on this site."),
        ],
        "price_tag": "Pricing", "price_h": "Once. No subscription.",
        "plans": [
            ("Free", "€0", "", ["1 3D model, the empty stage", "2 rooms", "2 clocks", "Focus 25 / 5", "3 photos on the wall"]),
            ("Pro", "€4.99", "once", ["Up to 6 3D models", "Every room and every clock", "Aquarium, timer, alarm", "Living room, companion, night mode", "Unlimited photos, slideshow, stats"]),
            ("Season packs", "€1.99", "each", ["Christmas", "Halloween", "Valentine", "One room and one effect per pack"]),
        ],
        "final_h": 'Set your iPhone down. Look inside.',
        "foot_support": "Support", "foot_privacy": "Privacy", "foot_note": "FoldHolo is not affiliated with Apple. iPhone is a trademark of Apple Inc.",
        "support_title": "Support", "privacy_title": "Privacy", "home": "Home",
    },
}

T["fr"].update({
    "facts_hero": ["iPhone, iOS 17 ou plus récent", "Pensée pour l'iPhone Duo", "Achat unique, sans abonnement"],
    "fig": "Fig.",
    "fig1": "L'iPhone Duo posé sur un bureau, écran relevé à 70°. Derrière la vitre : le bureau zen et son horloge.",
    "fig2": "Déplace le pointeur, ou ton doigt, sur l'image.",
    "fig3": "Glisse pour le faire pivoter.",
    "video_alt": "Un iPhone Duo se déplie sur un bureau ; la pièce affichée change de perspective quand le point de vue bouge.",
})
T["en"].update({
    "facts_hero": ["iPhone, iOS 17 or later", "Designed for iPhone Duo", "One-time purchase, no subscription"],
    "fig": "Fig.",
    "fig1": "iPhone Duo on a desk, screen raised to 70°. Behind the glass: the zen desk and its clock.",
    "fig2": "Move the pointer, or your finger, over the picture.",
    "fig3": "Drag to spin it.",
    "video_alt": "An iPhone Duo unfolds on a desk; the room it shows changes perspective as the viewpoint moves.",
})

# Les schémas des trois mesures.
DIAGRAMS = [
    # Les yeux : la caméra, le visage, la distance
    '<svg viewBox="0 0 300 150" aria-hidden="true"><rect class="stroke" x="22" y="30" width="16" height="90" rx="4"/><circle class="dot" cx="30" cy="42" r="2.5"/>'
    '<path class="stroke dim dash" d="M32 42L232 60M32 42L232 92"/><ellipse class="stroke" cx="246" cy="76" rx="26" ry="34"/>'
    '<circle class="dot" cx="236" cy="68" r="3"/><circle class="dot" cx="256" cy="68" r="3"/><path class="stroke hot" d="M236 68h20"/>'
    '<path class="stroke dim" d="M60 132h160M60 128v8M220 128v8"/><text x="140" y="124" text-anchor="middle">55 CM</text></svg>',
    # Le bureau : l'écran incliné, le sol dans le plan du bureau
    '<svg viewBox="0 0 300 150" aria-hidden="true"><path class="stroke dim" d="M20 118h260"/><path class="stroke" d="M150 118h96"/><path class="stroke" d="M150 118L118 30"/>'
    '<path class="stroke hot" d="M184 118a34 34 0 0 0-46-32"/><text x="196" y="96">70°</text>'
    '<path class="stroke dim dash" d="M150 118H60M118 30H60M60 30v88"/><path class="stroke dim" d="M96 62v30M96 92l-4-7M96 92l4-7"/>'
    '<text x="76" y="140">g</text></svg>',
    # La perspective : la pyramide oblique qui part des yeux et passe par les coins de l'écran
    '<svg viewBox="0 0 300 150" aria-hidden="true"><path class="stroke" d="M150 28v94"/><circle class="dot" cx="262" cy="100" r="3.5"/>'
    '<path class="stroke dim" d="M262 100L150 28 34 -46M262 100L150 122 34 144"/><path class="stroke hot dash" d="M262 100L60 62"/>'
    '<rect class="stroke dim" x="40" y="14" width="110" height="122"/><circle class="stroke" cx="86" cy="67" r="9"/>'
    '<circle class="dot" cx="150" cy="79" r="2.5"/></svg>',
]


def version():
    """Une empreinte des images et du code du site : collée aux adresses, elle force les navigateurs à recharger
    ce qui a changé (les suites d'images gardent leur nom d'un rendu à l'autre)."""
    import hashlib
    mark = hashlib.sha1()
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "site", "assets")
    for folder, _, names in sorted(os.walk(root)):
        for name in sorted(names):
            with open(os.path.join(folder, name), "rb") as f:
                mark.update(name.encode() + f.read())
    return mark.hexdigest()[:8]


V = version()


def head(t, page_title, depth, path):
    up = "../" * depth
    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{page_title}</title>
<meta name="description" content="{t['description']}">
<meta name="theme-color" content="#e9e7e1">
<meta property="og:title" content="{page_title}">
<meta property="og:description" content="{t['description']}">
<meta property="og:image" content="{BASE}/assets/share.jpg">
<meta property="og:type" content="website">
<meta name="twitter:card" content="summary_large_image">
<link rel="alternate" hreflang="{t['other']}" href="{up}{t['other']}/{path}">
<link rel="icon" href="{up}assets/icon.png">
<link rel="apple-touch-icon" href="{up}assets/icon.png">
<link rel="preload" href="{up}assets/bricolage.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="{up}assets/site.css?v={V}">
</head>
<body>
"""


def top(t, depth, path, anchors=True):
    up = "../" * depth
    home = "" if anchors else "./"
    links = "".join(f'<a href="{home}{href}">{label}</a>' for href, label in t["nav"])
    return f"""<header class="top">
  <a class="brand" href="./"><img src="{up}assets/icon.png" alt="" width="28" height="28">FoldHolo</a>
  <nav aria-label="{'Sections' if t['lang'] == 'en' else 'Rubriques'}">{links}</nav>
  <a class="lang" href="{up}{t['other']}/{path}" hreflang="{t['other']}">{t['other_label']}</a>
  <span class="soon">{t['soon']}</span>
</header>
"""


def foot(t, depth):
    return f"""<footer><div class="wrap">
  <span class="sp">© 2026 FoldHolo</span>
  <a href="support.html">{t['foot_support']}</a>
  <a href="privacy.html">{t['foot_privacy']}</a>
  <span style="flex-basis:100%">{t['foot_note']}</span>
</div></footer>
"""


def home(t):
    up = "../"
    items = ""
    for _icon, _kind, tier, _tag, title, text in t["tiles"]:
        items += f'<div class="item"><h3>{title}</h3><span class="tier{"" if tier == "free" else " pro"}">{t[tier]}</span><p>{text}</p></div>\n'
    steps = "".join(f'<div class="step">{DIAGRAMS[i]}<h3>{i + 1}. {title}</h3><p>{text}</p></div>\n' for i, (title, text) in enumerate(t["steps"]))
    pose_images = ["pose-laptop.webp", "pose-open.webp", "pose-any.webp"]
    poses = "".join(f'<div class="pose"><div class="plate"><img src="{up}assets/{pose_images[i]}?v={V}" alt="" loading="lazy" width="1200" height="750"></div><h3>{title}</h3><p>{text}</p></div>\n'
                    for i, (title, text) in enumerate(t["poses"]))
    facts = "".join(f"<div><b>{a}</b><span>{b}</span></div>" for a, b in t["facts"])
    plans = ""
    for name, price, unit, lines in t["plans"]:
        lis = "".join(f"<li>{x}</li>" for x in lines)
        small = f"<small>{unit}</small>" if unit else ""
        plans += f'<div class="plan"><span class="name">{name}</span><div class="price">{price}{small}</div><ul>{lis}</ul></div>\n'
    hero_facts = "".join(f"<li>{x}</li>" for x in t["facts_hero"])
    fig = t["fig"]
    return head(t, t["title"], 1, "") + top(t, 1, "") + f"""
<main>
<div class="wrap hero">
  <div class="text">
    <h1>{t['h1']}</h1>
    <p class="lede">{t['lede']}</p>
    <span class="soon">{t['soon']}</span>
    <ul class="facts">{hero_facts}</ul>
  </div>
  <figure>
    <div class="plate"><video src="{up}assets/film.mp4?v={V}" poster="{up}assets/film.jpg?v={V}" autoplay muted loop playsinline preload="auto" aria-label="{t['video_alt']}"></video></div>
    <figcaption><b>{fig} 1</b><span>{t['fig1']}</span></figcaption>
  </figure>
</div>

<section id="essaie"><div class="wrap">
  <div class="head"><h2>{t['look_h']}</h2><p class="lede">{t['look_p']}</p><p class="mute">{t['look_p2']}</p></div>
  <figure>
    <div class="plate lab look" data-columns="{LOOK_COLUMNS}" data-rows="{LOOK_ROWS}"><canvas aria-hidden="true"></canvas><span class="hint">{t['look_hint']}</span></div>
    <figcaption><b>{fig} 2</b><span>{t['fig2']}</span><output data-read="look"></output></figcaption>
  </figure>
</div></section>

<section id="tourne"><div class="wrap duo">
  <div class="text"><h2>{t['turn_h']}</h2><p class="lede">{t['turn_p']}</p><p class="mute">{t['turn_p2']}</p></div>
  <figure>
    <div class="plate lab turn" data-frames="{TURN_FRAMES}" tabindex="0" role="img" aria-label="{t['turn_h']}"><canvas aria-hidden="true"></canvas><span class="hint">{t['turn_hint']}</span></div>
    <figcaption><b>{fig} 3</b><span>{t['fig3']}</span><output data-read="turn"></output></figcaption>
  </figure>
</div></section>

<section id="comment"><div class="wrap">
  <div class="head"><h2>{t['how_h']}</h2><p class="lede">{t['how_p']}</p></div>
  <div class="steps">
{steps}  </div>
</div></section>

<section id="dedans"><div class="wrap">
  <div class="head"><h2>{t['in_h']}</h2><p class="lede">{t['in_p']}</p></div>
  <div class="list">
{items}  </div>
</div></section>

<section id="duo"><div class="wrap">
  <div class="head"><h2>{t['duo_h']}</h2><p class="lede">{t['duo_p']}</p></div>
  <div class="poses">
{poses}  </div>
</div></section>

<section><div class="wrap">
  <div class="head"><h2>{t['priv_h']}</h2><p class="lede">{t['priv_p']}</p></div>
  <div class="facts3">{facts}</div>
</div></section>

<section id="prix"><div class="wrap">
  <div class="head"><h2>{t['price_h']}</h2></div>
  <div class="plans">
{plans}  </div>
</div></section>

<section><div class="wrap final"><h2>{t['final_h']}</h2><span class="soon">{t['soon']}</span></div></section>
</main>
""" + foot(t, 1) + f'<script src="{up}assets/site.js?v={V}" data-assets="{up}assets/" data-version="{V}" defer></script>\n</body>\n</html>\n'


def support(t):
    fr = t["lang"] == "fr"
    faq = [
        ("L'effet ne suit pas ma tête", "Vérifie que le suivi est allumé (l'œil, en bas de l'écran) et que la caméra est autorisée dans Réglages > FoldHolo. Place-toi à 40–70 cm, face à l'écran, visage éclairé. Dans Réglages de l'app, « Recentrer sur ma position » recale le centre.")
        if fr else
        ("The effect does not follow my head", "Check that tracking is on (the eye button at the bottom) and that the camera is allowed in Settings > FoldHolo. Sit 40–70 cm away, facing the screen, with your face lit. In the app's settings, “Recentre on my position” realigns the centre."),
        ("L'horizon semble de travers", "Pose l'iPhone à plat, écran vers le haut, puis Réglages > Calibrer. Le sol de la pièce se recale sur ton bureau.")
        if fr else
        ("The horizon looks tilted", "Lay the iPhone flat, screen up, then Settings > Calibrate. The floor of the room lines up with your desk again."),
        ("La profondeur me paraît fausse", "À « Force de l'effet × 1 », la perspective est exacte : c'est le réglage le plus convaincant. Sans capteur de profondeur, étalonne la distance avec « Je suis à 55 cm de l'écran ».")
        if fr else
        ("The depth feels wrong", "At “Effect strength × 1” the perspective is exact: it is the most convincing setting. Without a depth sensor, calibrate distance with “I'm 55 cm from the screen”."),
        ("Le personnage ne m'entend pas ou ne discute pas", "Touche-le, ou le bouton du micro, puis parle. Vérifie que le micro et la reconnaissance vocale sont autorisés dans Réglages > FoldHolo. Sans rien de plus, il donne l'heure et la date, et lance le minuteur ou la concentration. Pour tenir une conversation, il lui faut Apple Intelligence, activé dans Réglages, sur un iPhone compatible avec iOS 26 ou plus récent.")
        if fr else
        ("The character does not hear me, or does not chat", "Touch it, or the microphone button, then speak. Check that the microphone and speech recognition are allowed in Settings > FoldHolo. With nothing more, it tells the time and the date, and starts the timer or a focus session. To hold a conversation it needs Apple Intelligence, turned on in Settings, on a compatible iPhone with iOS 26 or later."),
        ("Restaurer mes achats", "Boutique > Restaurer les achats. Les achats sont liés à ton compte Apple : pas de compte à créer.")
        if fr else
        ("Restore my purchases", "Shop > Restore purchases. Purchases are tied to your Apple account: there is no account to create."),
        ("La météo ne s'affiche pas", "La fenêtre météo demande ta position approximative et une connexion. Sans elles, elle montre un ciel d'après l'heure.")
        if fr else
        ("The weather does not show", "The weather window needs your approximate location and a connection. Without them it shows a sky based on the time of day."),
    ]
    items = "".join(f"<details><summary>{q}</summary><p>{a}</p></details>\n" for q, a in faq)
    intro = ("Une question, un bug, une idée de décor ? Écris-nous, on répond en français ou en anglais."
             if fr else "A question, a bug, an idea for a room? Write to us, we answer in French or English.")
    return head(t, f"{t['support_title']} — FoldHolo", 1, "support.html") + top(t, 1, "support.html", anchors=False) + f"""
<main class="doc">
<h1>{t['support_title']}</h1>
<p>{intro}</p>
<p><a href="mailto:{MAIL}?subject=FoldHolo">{MAIL}</a></p>
<h2>{'Questions fréquentes' if fr else 'Frequent questions'}</h2>
{items}</main>
""" + foot(t, 1) + "</body>\n</html>\n"


def privacy(t):
    fr = t["lang"] == "fr"
    if fr:
        body = f"""
<p>Dernière mise à jour : {UPDATED['fr']}.</p>
<p>FoldHolo ne collecte aucune donnée personnelle. L'app n'a ni compte, ni publicité, ni outil de mesure d'audience. Voici, fonction par fonction, ce qui est utilisé et où cela reste.</p>
<h2>Caméra</h2>
<p>La caméra avant sert uniquement à repérer la position de tes yeux pour dessiner la pièce depuis ton point de vue, et à savoir si un visage est présent. Les images sont analysées sur l'appareil, à la volée. Aucune image n'est enregistrée, aucune n'est envoyée. Le suivi se coupe d'un bouton : la caméra est alors éteinte.</p>
<h2>Micro et voix</h2>
<p>Le micro ne s'ouvre que quand tu touches le personnage ou le bouton du micro pour lui parler, et il se referme dès que tu te tais. Ta voix est transcrite sur l'appareil, par la reconnaissance vocale du système réglée sur « sur l'appareil seulement » : si ta langue n'est pas disponible ainsi, l'app n'écoute pas. Les réponses viennent du modèle de langage d'Apple installé sur l'iPhone, quand il est disponible, et sont lues par la voix du système. Ni ta voix, ni ce que tu dis, ni les réponses ne sont envoyés ni enregistrés : la conversation reste en mémoire le temps de l'échange, puis elle est oubliée.</p>
<h2>Photos</h2>
<p>Tu choisis toi-même les photos à accrocher, avec le sélecteur du système : l'app n'a pas accès au reste de ta photothèque. Une copie réduite est gardée dans l'app, sur l'appareil, et n'est jamais envoyée ni incluse dans les sauvegardes.</p>
<h2>Calendrier et musique</h2>
<p>Si tu l'actives, l'app lit ton prochain rendez-vous et le morceau en cours pour les afficher dans la pièce. Ces informations sont lues sur l'appareil et ne le quittent pas.</p>
<h2>Météo et position</h2>
<p>Si tu actives la météo, ta position approximative est transmise au service Météo d'Apple (WeatherKit) pour obtenir le temps qu'il fait. Nous ne la recevons pas et elle n'est pas gardée.</p>
<h2>Achats</h2>
<p>Les achats passent par l'App Store. Nous ne recevons ni ton nom, ni ton moyen de paiement.</p>
<h2>Ce site</h2>
<p>Ce site n'utilise ni cookie, ni traceur, ni police ou script venus d'ailleurs.</p>
<h2>Contact</h2>
<p><a href="mailto:{MAIL}">{MAIL}</a></p>"""
    else:
        body = f"""
<p>Last updated: {UPDATED['en']}.</p>
<p>FoldHolo collects no personal data. The app has no account, no advertising and no analytics. Here is what each feature uses, and where it stays.</p>
<h2>Camera</h2>
<p>The front camera is only used to find where your eyes are, so the room can be drawn from your point of view, and to know whether a face is present. Images are analysed on the device, on the fly. No image is recorded and none is sent. Tracking turns off with one button: the camera is then off.</p>
<h2>Microphone and voice</h2>
<p>The microphone only opens when you touch the character or the microphone button to talk to it, and it closes as soon as you stop speaking. Your voice is transcribed on the device, by the system's speech recognition set to “on device only”: if your language is not available that way, the app does not listen. Answers come from Apple's language model installed on the iPhone, when it is available, and are read by the system voice. Neither your voice, nor what you say, nor the answers are sent or stored: the conversation stays in memory while you talk, then it is forgotten.</p>
<h2>Photos</h2>
<p>You pick the photos to hang yourself, with the system picker: the app has no access to the rest of your library. A reduced copy is kept inside the app, on the device, and is never sent nor included in backups.</p>
<h2>Calendar and music</h2>
<p>If you turn them on, the app reads your next event and the song playing to show them in the room. This information is read on the device and does not leave it.</p>
<h2>Weather and location</h2>
<p>If you turn the weather on, your approximate location is sent to Apple's Weather service (WeatherKit) to get the current conditions. We do not receive it and it is not stored.</p>
<h2>Purchases</h2>
<p>Purchases go through the App Store. We receive neither your name nor your payment details.</p>
<h2>This site</h2>
<p>This site uses no cookie, no tracker, and no font or script from elsewhere.</p>
<h2>Contact</h2>
<p><a href="mailto:{MAIL}">{MAIL}</a></p>"""
    return head(t, f"{t['privacy_title']} — FoldHolo", 1, "privacy.html") + top(t, 1, "privacy.html", anchors=False) + f"""
<main class="doc">
<h1>{t['privacy_title']}</h1>{body}
</main>
""" + foot(t, 1) + "</body>\n</html>\n"


ROOT = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>FoldHolo</title>
<meta name="description" content="FoldHolo shows your 3D models with real depth inside your iPhone.">
<meta name="theme-color" content="#e9e7e1">
<link rel="icon" href="assets/icon.png">
<link rel="alternate" hreflang="fr" href="fr/">
<link rel="alternate" hreflang="en" href="en/">
<script>location.replace((navigator.language || 'en').toLowerCase().startsWith('fr') ? 'fr/' : 'en/');</script>
<style>body{margin:0;background:#e9e7e1;color:#16150f;font:17px/1.6 -apple-system,system-ui,sans-serif;display:grid;place-items:center;min-height:100vh}a{color:inherit;margin:0 12px}</style>
</head>
<body><p><a href="fr/">Français</a><a href="en/">English</a></p></body>
</html>
"""


def write(path, text):
    full = os.path.join(SITE, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8") as f:
        f.write(text)
    print(path, len(text) // 1024, "Ko")


if __name__ == "__main__":
    write("index.html", ROOT)
    for lang in ("fr", "en"):
        write(f"{lang}/index.html", home(T[lang]))
        write(f"{lang}/support.html", support(T[lang]))
        write(f"{lang}/privacy.html", privacy(T[lang]))
    if os.path.exists(ICON):
        # L'icône du site : une copie réduite de celle de l'app.
        try:
            from PIL import Image
            Image.open(ICON).convert("RGB").resize((256, 256), Image.LANCZOS).save(os.path.join(SITE, "assets", "icon.png"), optimize=True)
        except ImportError:
            shutil.copy(ICON, os.path.join(SITE, "assets", "icon.png"))

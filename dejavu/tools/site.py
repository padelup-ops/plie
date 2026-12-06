"""Rewind Mirror : fabrique les pages du site (français et anglais) dans dejavu/site (le site rewindmirror.netlify.app).

    python3 dejavu/tools/site.py

Le style (assets/rm.css), les animations (assets/rm.js) et les images sont à côté, écrits à la main.
L'adresse d'assistance est celle des autres apps du site : elle est lue dans leurs pages, pas recopiée ici.
"""
import html
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[2]
SITE = ROOT / "clapet" / "tools" / "site"
OUT = ROOT / "dejavu" / "site"
BASE = "https://rewindmirror.netlify.app"

found = re.search(r'mailto:([^"?]+)', (SITE / "retrofold" / "fr" / "index.html").read_text(encoding="utf-8"))
MAIL = found.group(1) if found else ""

TEXT = {
    "fr": {
        "lang": "fr", "other": "en", "other_name": "English",
        "title": "Rewind Mirror : le miroir différé pour iPhone Duo",
        "description": "Rewind Mirror te montre ce que tu faisais il y a quelques secondes. Fais ton geste, regarde l'écran : il te le rejoue. Sur iPhone Duo, plie le téléphone pour remonter le temps.",
        "skip": "Aller au contenu",
        "nav": [("#try", "Essayer"), ("#wheel", "Molette"), ("#duo", "Duo ouvert"), ("#download", "Disponibilité")],
        "tally": "Pour iPhone Duo et iPhone",
        "h1": "Le miroir qui a <em>quelques secondes</em> de retard.",
        "lede": "Fais ton geste, puis regarde l'écran : <b>il te le rejoue juste après</b>. Rien à enregistrer, rien à relire. Et sur iPhone Duo, tu plies le téléphone pour remonter le temps.",
        "status": "Bientôt sur l'App Store",
        "try": "Essayer dans le navigateur",
        "cover_fine": "Danse, sport, musique, prise de parole : tout ce qui se corrige en se voyant faire.",
        "s1": ("01 / Le miroir différé", "Fais ton geste. Regarde-le juste après.",
               "Un miroir te montre le présent, et une vidéo se relit plus tard. Rewind Mirror fait autre chose : l'écran a toujours quelques secondes de retard. Tu fais, tu regardes, tu recommences."),
        "ruler_cap": ("Différé, en secondes", "12 à 60 : Pro"),
        "camera": "Activer ma caméra",
        "camera_note": "Simulation web. Sans caméra, c'est un personnage dessiné qui fait le geste.",
        "s1_copy": [("Essaie ici, tout de suite.", "Choisis un retard sur la règle, lève les bras, puis regarde : l'écran du Duo te suit avec du retard, la vignette te montre le direct."),
                    ("", "Avec ta caméra, c'est toi. L'image reste dans cet onglet : elle n'est ni enregistrée ni envoyée, et elle s'efface en quelques secondes.")],
        "s2": ("02 / La molette temporelle", "Plie le téléphone, le temps recule.",
               "Sur iPhone Duo, la charnière devient une commande. Plus tu plies, plus l'image remonte loin, jusqu'à 10 secondes. Tu déplies : tu reviens au miroir."),
        "fold_cap": ("À plat · 180° · −3 s", "Plié · 122° · −13 s"),
        "hero_alt": "iPhone Duo ouvert : le direct à gauche de la pliure, le même geste trois secondes plus tôt à droite.",
        "outer_alt": "iPhone Duo ouvert, vu de dos : les caméras, et l'écran extérieur qui montre le reflet différé.",
        "diagram": "Qui voit quoi : les caméras arrière filment, l'écran extérieur renvoie le reflet, tu gardes le direct à l'intérieur.",
        "fold_label": "Plier le téléphone",
        "s2_copy": [("Un geste, pas un menu.", "Tu viens de rater un appui ou de réussir une figure ? Pas besoin de chercher un bouton : tu plies, tu revois l'instant, tu déplies."),
                    ("", "Un cran sous les doigts toutes les demi-secondes parcourues. La molette est offerte, et elle se coupe dans les réglages.")],
        "shot_wheel": "L'app sur iPhone Duo ouvert : la molette a ramené l'image 4,4 secondes en arrière. Rendu réel, avec le personnage de démonstration.",
        "s3": ("03 / Duo ouvert", "Tu filmes, l'autre se voit.",
               "Duo ouvert, les caméras arrière filment la personne en face. L'écran extérieur lui montre son reflet différé ; toi, tu gardes le direct et les commandes à l'intérieur."),
        "s3_copy": [("Une console de coach.", "Le direct d'un côté de la pliure, le différé de l'autre. La personne filmée n'a rien à tenir, rien à toucher : elle bouge, puis elle se regarde."),
                    ("", "Professeur de danse, entraîneur, kiné, parent au bord du terrain : tu corriges pendant que ça se passe, pas après.")],
        "shot_console": "La console sur l'écran intérieur : le direct à gauche, trois secondes plus tôt à droite.",
        "s4": ("04 / Trois postures", "Fermé, à moitié plié, ouvert.", "L'app change de visage avec le téléphone. Sur un iPhone classique, c'est la première."),
        "postures": [("Fermé, ou iPhone", "Le miroir plein écran", "Cale le téléphone, recule d'un pas, fais ton geste. Les commandes restent sous le pouce."),
                     ("À moitié plié", "Il tient debout tout seul", "Posé comme un petit ordinateur : ton reflet sur la moitié relevée, les commandes sur la moitié à plat. Pas besoin de trépied."),
                     ("Ouvert", "La console et l'écran extérieur", "Les caméras arrière filment, l'écran extérieur montre le reflet à la personne filmée.")],
        "shots_app": ("Écran extérieur du Duo, ou iPhone : le miroir différé plein écran.", "Écran intérieur : le direct, le différé, la règle et les six touches."),
        "s5": ("05 / Pour quoi faire", "Tout ce qui se corrige en se voyant.", "Quelques secondes de retard suffisent pour finir son geste, lever les yeux et se voir le faire."),
        "uses": [("Danse", "Un pas, un tour, une arrivée : tu vérifies la ligne sans casser l'élan."),
                 ("Sport", "Swing, service, squat, lancer franc : la répétition suivante est déjà meilleure."),
                 ("Musique", "La tenue de l'archet, la position des mains, la posture au piano."),
                 ("Prise de parole", "Tes gestes, ton regard, ta façon de tenir debout, vus de l'extérieur."),
                 ("Rééducation", "Le mouvement prescrit, contrôlé tout de suite, seul ou avec son kiné.")],
        "s6": ("06 / Gratuit, puis Pro", "Un seul achat. Pas d'abonnement.", "L'essentiel est offert. Rewind Mirror Pro ajoute les outils pour les gestes longs et le travail image par image."),
        "free": ("Offert", "Rewind Mirror", [("Différés de 2 à 8 secondes", "Pour les gestes courts."), ("Molette temporelle", "Plier pour remonter jusqu'à 10 secondes."),
                                             ("Écran extérieur", "Le reflet face à la personne filmée."), ("Miroir et grille", "Retourner l'image, se placer dans le cadre.")]),
        "pro": ("Achat unique", "Rewind Mirror Pro", [("Longs différés, de 12 à 60 secondes", "Un enchaînement, une chorégraphie, un parcours."), ("Boucle au ralenti", "Les dernières secondes, sans fin, à vitesse ×0,5 ou ×0,25."),
                                                    ("Pause et image par image", "Au doigt ou à la charnière."), ("Garder un clip", "Les dernières secondes, dans Photos."), ("Ultra grand-angle", "Tout le corps, même dans une petite pièce.")]),
        "quiet": ("Rien n'est envoyé.", "Les images vivent quelques secondes dans la mémoire du téléphone, puis s'effacent toutes seules. Pas de compte, pas de publicité, pas de suivi. Un clip n'est gardé que si tu touches « Garder »."),
        "avail": ("Disponibilité", "Bientôt sur l'App Store.", "Rewind Mirror est en test sur TestFlight. Il fonctionne sur iPhone (iOS 17 ou plus récent) et tire parti de la charnière et de l'écran extérieur de l'iPhone Duo."),
        "contact": "Une question, une idée, envie de tester ?",
        "write": "Écrire à l'assistance",
        "privacy": "Confidentialité", "support": "Assistance",
        "legal": "iPhone, App Store et TestFlight sont des marques d'Apple Inc. Le téléphone animé est un modèle 3D, et ses écrans y sont redessinés d'après l'app. Les captures de l'app sont des rendus réels, avec le personnage de démonstration.",
        "words": {"comma": True, "lang": "fr", "filmed": "LA PERSONNE FILMÉE", "you": "TOI",
                  "outerScreen": "ÉCRAN EXTÉRIEUR", "live": "DIRECT", "warmup": "TON REFLET ARRIVE DANS",
                  "start": "Activer ma caméra", "stop": "Couper la caméra",
                  "cameraOn": "C'est toi, avec du retard. Rien ne quitte cet onglet.",
                  "cameraOff": "Caméra coupée. Le personnage dessiné a repris.",
                  "noCamera": "Pas de caméra disponible ici : le personnage dessiné fait le geste à ta place."},
        "p_title": "Confidentialité",
        "p_intro": "Rewind Mirror a été conçu pour ne rien savoir de toi. Voici, précisément, ce qui se passe.",
        "p_sections": [
            ("La caméra", ["L'app filme pour te montrer ce que tu faisais il y a quelques secondes. Les images restent dans la mémoire vive du téléphone : elles ne sont ni écrites sur le disque, ni envoyées où que ce soit.",
                           "Elles s'effacent toutes seules au bout de quelques secondes (le différé choisi, plus dix secondes pour la molette et la pause), et tout de suite quand tu quittes l'app."]),
            ("Les clips", ["Avec Rewind Mirror Pro, la touche « Garder » enregistre les dernières secondes dans ta photothèque. C'est toi qui la touches, et le clip ne va nulle part ailleurs. L'app demande seulement le droit d'ajouter à Photos : elle ne peut pas lire tes photos."]),
            ("Ce que l'app ne fait pas", ["Pas de compte, pas de publicité, pas d'outil de mesure d'audience, pas de serveur. L'app ne se connecte à Internet que pour l'achat de Rewind Mirror Pro, géré par Apple."]),
            ("Les achats", ["L'achat de Rewind Mirror Pro passe par l'App Store. Apple traite le paiement ; l'app sait seulement si l'achat est actif."]),
            ("La démonstration de ce site", ["Sur la page d'accueil, « Activer ma caméra » affiche ton image avec du retard dans ton navigateur. Elle reste dans l'onglet : rien n'est enregistré ni envoyé, et la caméra se coupe quand tu changes d'onglet."]),
            ("Nous écrire", ["Une question sur cette page : {mail}."]),
        ],
        "p_date": "Dernière mise à jour : décembre 2026.",
    },
    "en": {
        "lang": "en", "other": "fr", "other_name": "Français",
        "title": "Rewind Mirror: the delayed mirror for iPhone Duo",
        "description": "Rewind Mirror shows you what you were doing a few seconds ago. Do your move, look at the screen: it plays it back. On iPhone Duo, fold the phone to rewind time.",
        "skip": "Skip to content",
        "nav": [("#try", "Try it"), ("#wheel", "Time wheel"), ("#duo", "Duo open"), ("#download", "Availability")],
        "tally": "For iPhone Duo and iPhone",
        "h1": "The mirror that runs <em>a few seconds</em> late.",
        "lede": "Do your move, then look at the screen: <b>it plays it back right after</b>. Nothing to record, nothing to rewatch. And on iPhone Duo, you fold the phone to rewind time.",
        "status": "Coming soon to the App Store",
        "try": "Try it in your browser",
        "cover_fine": "Dance, sport, music, public speaking: anything you fix by watching yourself do it.",
        "s1": ("01 / The delayed mirror", "Do your move. Watch it right after.",
               "A mirror shows you the present, and a video is watched later. Rewind Mirror does something else: the screen always runs a few seconds late. You do, you look, you go again."),
        "ruler_cap": ("Delay, in seconds", "12 to 60: Pro"),
        "camera": "Turn on my camera",
        "camera_note": "Web simulation. Without a camera, a drawn figure does the move.",
        "s1_copy": [("Try it here, right now.", "Pick a delay on the ruler, raise your arms, then look: the Duo's screen follows you late, the small picture shows you live."),
                    ("", "With your camera, it is you. The picture stays in this tab: it is neither recorded nor uploaded, and it is gone within seconds.")],
        "s2": ("02 / The time wheel", "Fold the phone, time rewinds.",
               "On iPhone Duo, the hinge becomes a control. The more you fold, the further back the picture goes, up to 10 seconds. Unfold and you are back at the mirror."),
        "fold_cap": ("Flat · 180° · −3 s", "Folded · 122° · −13 s"),
        "hero_alt": "An open iPhone Duo: live on the left of the fold, the same move three seconds earlier on the right.",
        "outer_alt": "An open iPhone Duo seen from the back: the cameras, and the outer screen showing the delayed replay.",
        "diagram": "Who sees what: the rear cameras film, the outer screen plays the replay back, you keep the live view inside.",
        "fold_label": "Fold the phone",
        "s2_copy": [("A gesture, not a menu.", "Just missed a landing, or nailed a trick? No button to hunt for: fold, see the moment again, unfold."),
                    ("", "One click under your fingers for every half second travelled. The time wheel is free, and you can switch it off in settings.")],
        "shot_wheel": "The app on an open iPhone Duo: the time wheel has taken the picture 4.4 seconds back. Real render, with the demo figure.",
        "s3": ("03 / Duo open", "You film, they watch themselves.",
               "With the Duo open, the rear cameras film the person in front of you. The outer screen shows them their delayed replay; you keep the live view and the controls inside."),
        "s3_copy": [("A coach's console.", "Live on one side of the fold, delayed on the other. The person filmed has nothing to hold and nothing to tap: they move, then they look."),
                    ("", "Dance teacher, coach, physio, parent on the sideline: you correct while it happens, not afterwards.")],
        "shot_console": "The console on the inner screen: live on the left, three seconds earlier on the right.",
        "s4": ("04 / Three postures", "Closed, half folded, open.", "The app changes with the phone. On a regular iPhone, it is the first one."),
        "postures": [("Closed, or iPhone", "The mirror, full screen", "Prop the phone up, step back, do your move. The controls stay under your thumb."),
                     ("Half folded", "It stands on its own", "Set down like a tiny laptop: your replay on the upright half, the controls on the flat half. No tripod needed."),
                     ("Open", "The console and the outer screen", "The rear cameras film, the outer screen shows the replay to the person filmed.")],
        "shots_app": ("The Duo's outer screen, or an iPhone: the delayed mirror, full screen.", "Inner screen: live, delayed, the ruler and the six keys."),
        "s5": ("05 / What it is for", "Anything you fix by watching.", "A few seconds of delay is enough to finish your move, look up and watch yourself do it."),
        "uses": [("Dance", "A step, a turn, a landing: check the line without losing the flow."),
                 ("Sport", "Swing, serve, squat, free throw: the next rep is already better."),
                 ("Music", "Bow hold, hand position, posture at the piano."),
                 ("Public speaking", "Your gestures, your gaze, the way you stand, seen from outside."),
                 ("Rehab", "The prescribed movement, checked at once, alone or with your physio.")],
        "s6": ("06 / Free, then Pro", "One purchase. No subscription.", "The essentials are free. Rewind Mirror Pro adds the tools for long moves and frame by frame work."),
        "free": ("Free", "Rewind Mirror", [("Delays from 2 to 8 seconds", "For short moves."), ("Time wheel", "Fold to go back up to 10 seconds."),
                                           ("Outer screen", "The replay, facing the person filmed."), ("Mirror and grid", "Flip the picture, line yourself up.")]),
        "pro": ("One-time purchase", "Rewind Mirror Pro", [("Long delays, from 12 to 60 seconds", "A routine, a choreography, a full run."), ("Slow-motion loop", "The last seconds, endlessly, at ×0.5 or ×0.25."),
                                                         ("Pause and frame by frame", "By finger or by hinge."), ("Keep a clip", "The last seconds, saved to Photos."), ("Ultra wide lens", "Your whole body, even in a small room.")]),
        "quiet": ("Nothing is uploaded.", "Frames live for a few seconds in the phone's memory, then erase themselves. No account, no ads, no tracking. A clip is only kept when you tap Keep."),
        "avail": ("Availability", "Coming soon to the App Store.", "Rewind Mirror is in testing on TestFlight. It runs on iPhone (iOS 17 or later) and makes the most of the hinge and outer screen of iPhone Duo."),
        "contact": "A question, an idea, want to test it?",
        "write": "Write to support",
        "privacy": "Privacy", "support": "Support",
        "legal": "iPhone, App Store and TestFlight are trademarks of Apple Inc. The animated phone is a 3D model, with its screens redrawn from the app. App captures are real renders, with the demo figure.",
        "words": {"comma": False, "lang": "en", "filmed": "THE PERSON FILMED", "you": "YOU",
                  "outerScreen": "OUTER SCREEN", "live": "LIVE", "warmup": "YOUR REPLAY STARTS IN",
                  "start": "Turn on my camera", "stop": "Turn the camera off",
                  "cameraOn": "That is you, running late. Nothing leaves this tab.",
                  "cameraOff": "Camera off. The drawn figure is back.",
                  "noCamera": "No camera available here: the drawn figure does the move for you."},
        "p_title": "Privacy",
        "p_intro": "Rewind Mirror was built to know nothing about you. Here is exactly what happens.",
        "p_sections": [
            ("The camera", ["The app films so it can show you what you were doing a few seconds ago. Frames stay in the phone's working memory: they are never written to disk and never sent anywhere.",
                            "They erase themselves after a few seconds (the delay you chose, plus ten seconds for the time wheel and pause), and at once when you leave the app."]),
            ("Clips", ["With Rewind Mirror Pro, the Keep key saves the last seconds to your photo library. You are the one who taps it, and the clip goes nowhere else. The app only asks for permission to add to Photos: it cannot read your photos."]),
            ("What the app does not do", ["No account, no ads, no analytics, no server. The app only goes online for the Rewind Mirror Pro purchase, which Apple handles."]),
            ("Purchases", ["The Rewind Mirror Pro purchase goes through the App Store. Apple processes the payment; the app only knows whether the purchase is active."]),
            ("The demo on this site", ["On the home page, \"Turn on my camera\" shows your picture with a delay in your browser. It stays in the tab: nothing is recorded or uploaded, and the camera turns off when you switch tabs."]),
            ("Contact", ["A question about this page: {mail}."]),
        ],
        "p_date": "Last updated: December 2026.",
    },
}

POSTURE_ART = [
    # Fermé : une tranche épaisse. À moitié plié : un L. Ouvert : une ligne longue.
    '<svg viewBox="0 0 220 92" aria-hidden="true"><line x1="20" y1="80" x2="200" y2="80" stroke="#383531"/><rect x="100" y="14" width="20" height="64" rx="5" fill="none" stroke="#efebe2" stroke-width="2.5"/><line x1="110" y1="14" x2="110" y2="78" stroke="#ff5b26" stroke-width="1.5"/></svg>',
    '<svg viewBox="0 0 220 92" aria-hidden="true"><line x1="20" y1="80" x2="200" y2="80" stroke="#383531"/><path d="M80 78 H140 L162 18" fill="none" stroke="#efebe2" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="140" cy="78" r="5" fill="#ff5b26"/></svg>',
    '<svg viewBox="0 0 220 92" aria-hidden="true"><line x1="20" y1="80" x2="200" y2="80" stroke="#383531"/><line x1="110" y1="12" x2="110" y2="76" stroke="#efebe2" stroke-width="5" stroke-linecap="round"/><rect x="104" y="22" width="3" height="44" fill="#ff5b26"/><path d="M60 44 H96 M124 44 H160" stroke="#948f85" stroke-width="1.5" stroke-dasharray="5 6"/></svg>',
]


def esc(text):
    return html.escape(text, quote=True)


def head(t, title, depth, page):
    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{esc(title)}</title>
<meta name="description" content="{esc(t['description'])}">
<meta name="theme-color" content="#0a0a0a">
<meta property="og:title" content="{esc(title)}">
<meta property="og:description" content="{esc(t['description'])}">
<meta property="og:image" content="{BASE}/assets/img/og.png">
<meta property="og:type" content="website">
<link rel="canonical" href="{BASE}/{t['lang']}/{page}">
<link rel="alternate" hreflang="{t['other']}" href="{BASE}/{t['other']}/{page}">
<link rel="icon" href="{depth}icon.png">
<link rel="apple-touch-icon" href="{depth}icon.png">
<link rel="stylesheet" href="{depth}assets/rm.css">
</head>
<body>
<a class="skip" href="#main">{esc(t['skip'])}</a>
"""


def bar(t, page, home):
    links = "".join(f'<a class="hide-s" href="{home}{href}">{esc(name)}</a>' for href, name in t["nav"])
    return f"""<header class="bar"><div class="wrap">
  <a class="brand" href="./"><img src="../icon.png" alt="" width="28" height="28">REWIND MIRROR</a>
  <nav aria-label="Menu">{links}<a class="lang" href="../{t['other']}/{page}" lang="{t['other']}" hreflang="{t['other']}">{t['other_name']}</a></nav>
</div></header>
"""


def footer(t):
    mail = f'<a href="mailto:{MAIL}?subject=Rewind%20Mirror">{esc(t["support"])}</a>' if MAIL else ""
    return f"""<footer><div class="wrap">
  <a class="brand" href="./"><img src="../icon.png" alt="" width="28" height="28">REWIND MIRROR</a>
  <nav aria-label="{esc(t['support'])}"><a href="privacy.html">{esc(t['privacy'])}</a>{mail}<a href="../{t['other']}/" lang="{t['other']}">{t['other_name']}</a></nav>
  <p class="legal">{esc(t['legal'])}</p>
</div></footer>
"""


def section_head(parts):
    index, title, text = parts
    return f"""<div class="head" data-reveal>
    <div><p class="label index">{esc(index)}</p><h2>{esc(title)}</h2></div>
    <p>{esc(text)}</p>
  </div>"""


def copy(blocks):
    out = []
    for title, text in blocks:
        if title:
            out.append(f"<h3>{esc(title)}</h3>")
        out.append(f"<p>{esc(text)}</p>")
    return "\n      ".join(out)


def rows(items):
    lines = "".join(f'<li><span class="n">{i:02d}</span><div><b>{esc(a)}</b><span>{esc(b)}</span></div></li>' for i, (a, b) in enumerate(items, 1))
    return f'<ul class="rows">{lines}</ul>'


def index(t):
    delays = "".join(f'<button type="button" data-delay="{d}" aria-pressed="{"true" if d == 3 else "false"}">{d}</button>' for d in (2, 3, 5, 8))
    postures = "".join(
        f'<div class="card" data-reveal>{POSTURE_ART[i]}<p class="label">{esc(a)}</p><h3>{esc(b)}</h3><p>{esc(c)}</p></div>'
        for i, (a, b, c) in enumerate(t["postures"]))
    words = json.dumps(t["words"], ensure_ascii=False).replace("</", "<\\/")
    mail = f'<a class="key ghost" href="mailto:{MAIL}?subject=Rewind%20Mirror">{esc(t["write"])}</a>' if MAIL else ""
    return head(t, t["title"], "../", "") + bar(t, "", "") + f"""<main id="main">

<section class="cover" aria-labelledby="hero-title"><div class="wrap">
  <div>
    <p class="label tally"><i></i>{esc(t['tally'])}</p>
    <h1 id="hero-title">{t['h1']}</h1>
    <p class="lede">{t['lede']}</p>
    <div class="actions">
      <a class="key" href="#download">{esc(t['status'])}</a>
      <a class="text-cta" href="#try">{esc(t['try'])} &darr;</a>
    </div>
    <p class="fine">{esc(t['cover_fine'])}</p>
  </div>
  <div class="stage render">
    <video autoplay muted loop playsinline preload="metadata" width="1000" height="800" poster="../assets/3d/hero-{t['lang']}.webp" aria-label="{esc(t['hero_alt'])}">
      <source src="../assets/3d/hero-{t['lang']}.mp4" type="video/mp4">
    </video>
  </div>
</div></section>

<section class="section" id="try"><div class="wrap">
  {section_head(t['s1'])}
  <div class="split">
    <div data-reveal>
      <div class="stage device mirror">
        <div class="duo">
          <canvas data-scene="mirror" aria-hidden="true"></canvas>
          <img src="../assets/3d/closed.webp" width="760" height="1040" alt="">
        </div>
        <p class="hud"><i></i><span class="digits" id="mirror-delay">&minus;3 s</span></p>
      </div>
      <div class="deck">
        <div class="ruler">
          <p class="cap"><span>{esc(t['ruler_cap'][0])}</span><span class="signal">{esc(t['ruler_cap'][1])}</span></p>
          <div class="scale" style="--n:4">{delays}</div>
        </div>
        <div class="row">
          <button class="key ghost" type="button" id="camera-button">{esc(t['camera'])}</button>
          <p class="fine" id="camera-note" aria-live="polite">{esc(t['camera_note'])}</p>
        </div>
      </div>
    </div>
    <div class="copy" data-reveal>
      {copy(t['s1_copy'])}
    </div>
  </div>
</div></section>

<section class="section" id="wheel"><div class="wrap">
  {section_head(t['s2'])}
  <div class="split flip">
    <div class="copy" data-reveal>
      {copy(t['s2_copy'])}
    </div>
    <div data-reveal>
      <div class="stage render wheel"><canvas data-scene="fold" aria-hidden="true"></canvas></div>
      <input class="fold-range" id="fold" type="range" min="0" max="100" value="0" aria-label="{esc(t['fold_label'])}">
      <p class="fold-cap"><span>{esc(t['fold_cap'][0])}</span><span>{esc(t['fold_cap'][1])}</span></p>
    </div>
  </div>
  <figure class="shot big" data-reveal style="margin-top:44px">
    <img src="../assets/img/wheel.webp" width="1400" height="985" loading="lazy" alt="{esc(t['shot_wheel'])}">
    <figcaption>{esc(t['shot_wheel'])}</figcaption>
  </figure>
</div></section>

<section class="section" id="duo"><div class="wrap">
  {section_head(t['s3'])}
  <div class="split">
    <div class="stage render wheel" data-reveal>
      <video autoplay muted loop playsinline preload="metadata" width="880" height="660" poster="../assets/3d/outer.webp" aria-label="{esc(t['outer_alt'])}">
        <source src="../assets/3d/outer.mp4" type="video/mp4">
      </video>
    </div>
    <div class="copy" data-reveal>
      {copy(t['s3_copy'])}
    </div>
  </div>
  <figure class="shot big" data-reveal style="margin-top:44px">
    <div class="stage strip"><canvas data-scene="outer" aria-hidden="true"></canvas></div>
    <figcaption>{esc(t['diagram'])}</figcaption>
  </figure>
</div></section>

<section class="section" id="postures"><div class="wrap">
  {section_head(t['s4'])}
  <div class="cols three">{postures}</div>
  <div class="pair" style="margin-top:44px">
    <figure class="shot phone" data-reveal>
      <img src="../assets/img/cover.webp" width="700" height="1018" loading="lazy" alt="{esc(t['shots_app'][0])}">
      <figcaption>{esc(t['shots_app'][0])}</figcaption>
    </figure>
    <figure class="shot" data-reveal>
      <img src="../assets/img/console.webp" width="1400" height="985" loading="lazy" alt="{esc(t['shots_app'][1])}">
      <figcaption>{esc(t['shots_app'][1])}</figcaption>
    </figure>
  </div>
</div></section>

<section class="section" id="uses"><div class="wrap">
  {section_head(t['s5'])}
  <div data-reveal>{rows(t['uses'])}</div>
</div></section>

<section class="section" id="pro"><div class="wrap">
  {section_head(t['s6'])}
  <div class="cols">
    <div class="tier" data-reveal><p class="label">{esc(t['free'][0])}</p><h3>{esc(t['free'][1])}</h3>{rows(t['free'][2])}</div>
    <div class="tier pro" data-reveal><p class="label">{esc(t['pro'][0])}</p><h3>{esc(t['pro'][1])}</h3>{rows(t['pro'][2])}</div>
  </div>
</div></section>

<section class="section quiet"><div class="wrap" data-reveal>
  <h2>{esc(t['quiet'][0])}</h2>
  <p>{esc(t['quiet'][1])} <a href="privacy.html">{esc(t['privacy'])}</a></p>
</div></section>

<section class="availability" id="download"><div class="wrap">
  <div data-reveal>
    <img class="icon" src="../icon.png" width="96" height="96" alt="">
    <p class="label index" style="margin-top:22px">{esc(t['avail'][0])}</p>
    <h2>{esc(t['avail'][1])}</h2>
    <p class="lede">{esc(t['avail'][2])}</p>
    <p class="label status"><i></i>TestFlight</p>
  </div>
  <div data-reveal>
    <h3>{esc(t['contact'])}</h3>
    <div class="actions">{mail}</div>
  </div>
</div></section>

</main>
""" + footer(t) + f"""<script type="application/json" id="rm-words">{words}</script>
<script src="../assets/rm.js" defer></script>
</body>
</html>
"""


def privacy(t):
    parts = []
    link = f'<a href="mailto:{MAIL}?subject=Rewind%20Mirror">{esc(MAIL)}</a>' if MAIL else ""
    for title, paragraphs in t["p_sections"]:
        parts.append(f"<h2>{esc(title)}</h2>")
        for text in paragraphs:
            parts.append("<p>" + esc(text).replace("{mail}", link) + "</p>")
    body = "\n".join(parts)
    return head(t, f"{t['p_title']} | Rewind Mirror", "../", "privacy.html") + bar(t, "privacy.html", "./") + f"""<main id="main"><div class="wrap prose">
<p class="label signal">REWIND MIRROR</p>
<h1>{esc(t['p_title'])}</h1>
<p>{esc(t['p_intro'])}</p>
{body}
<p class="fine" style="margin-top:40px">{esc(t['p_date'])}</p>
</div></main>
""" + footer(t) + "</body>\n</html>\n"


for lang, t in TEXT.items():
    (OUT / lang).mkdir(parents=True, exist_ok=True)
    (OUT / lang / "index.html").write_text(index(t), encoding="utf-8")
    (OUT / lang / "privacy.html").write_text(privacy(t), encoding="utf-8")
(OUT / "index.html").write_text(
    '<!doctype html><meta charset="utf-8"><title>Rewind Mirror</title>'
    '<script>location.replace((navigator.language||"en").startsWith("fr")?"fr/":"en/")</script>'
    '<a href="en/">Rewind Mirror</a>', encoding="utf-8")
print("pages écrites dans", OUT.relative_to(ROOT), "- adresse d'assistance", "trouvée" if MAIL else "absente")

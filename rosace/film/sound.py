"""La bande-son du film de Rosace : de vrais enregistrements, rien de synthétisé (sauf l'écho de la pièce).

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

La musique est jouée au piano droit, aux violoncelles et aux violons, note par note, avec des prises de studio ; les
gestes sont des bruits d'objets (cartes, papier, livre, souris, doigt sur une table). Les prises sont dans sons/,
toutes en licence CC0 : provenance dans sons/SOURCES.md.

L'idée : tout ce que fait l'app a une matière. Les mots sont des cartes qu'on pose, le bouton les ramasse, la rosace
est un jeu de cartes ouvert en éventail, le calendrier de l'iPhone un paquet qu'on distribue, le pointeur un vrai clic de souris, l'appareil un livre qu'on ouvre.
Un geste = un bruit, et le silence autour. Tempo 100 (un temps = 0,6 s), ré majeur : chaque appui tombe sur un temps.
Les instants sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import sys

import instruments as band
from instruments import A2, A3, A4, A5, B4, CS5, D2, D3, D4, D5, D6, E4, E5, FS3, FS4, FS5, G4, G5, bow, drum, hand, piano, short

SECONDS = 28.8
BEAT = 0.6

# ——— Les instants du film (secondes), comme T dans film.js ———
POP, WORDS, GATHER, ONE = 0.1, 0.3, 2.4, 3
PHONE, LAND = 4.8, 5.4
ASK, FILL = 6.6, (7.2, 8.8)
CAM = (11.4, 12)
WHEEL, HOVER, PAD = 13.8, (14.4, 15), 15.6
DRAG, CLICK = (16.2, 17.3), 17.4
LIST, MARKS, TICKET = 18, (18.6, 19.2), 19.8
FOLD, OPEN, ROW = 21, 21.6, 22.8
END, NAME, SIGN = 24.6, 25.2, 25.8

band.start(SECONDS, seed=11)

# ——— L'ouverture, sans tempo : un accord grave tenu, cinq cartes posées, le bouton les ramasse ———
WORD_PAN = [-0.5, 0.5, 0.6, -0.6, 0.05]
hand("doigt-2", POP + 0.06, -5)
piano(D2, POP + 0.05, -5, 4.6)
piano(A2, POP + 0.09, -8, 4.4)
bow("violoncelles", D2, 0.5, 4.2, -13, attack=1.4, release=0.9, pan=-0.2)
for i, card in enumerate(("carte-posee-1", "carte-posee-3", "carte-posee-2", "carte-posee-1", "carte-posee-3")):
    hand(card, WORDS + i * 0.17 + 0.08, -9 - (i % 2) * 1.5, WORD_PAN[i], on="pic", rate=1 + (i - 2) * 0.025)
for midi, at, db in ((FS4, 0.38, -6), (A4, 0.72, -7), (E5, 1.08, -5), (D5, 1.74, -8)):
    piano(midi, at, db, 3.0)
for i, card in enumerate(("carte-glissee-5", "carte-glissee-1", "carte-glissee-6", "carte-glissee-2", "carte-glissee-4")):
    hand(card, GATHER + i * 0.1 + 0.45, -9 + i * 0.4, WORD_PAN[i] * (1 - i / 6), on="pic")
for i, midi in enumerate((A3, D4, E4, FS4, A4)):                               # la main monte pendant que les cartes rentrent
    piano(midi, GATHER + 0.42 + i * 0.105, -8 + i * 0.7, 1.8)
for i, (midi, db) in enumerate(((D3, -5), (A3, -7), (D4, -6), (FS4, -6), (A4, -6), (D5, -3))):      # « Tout au même endroit. »
    piano(midi, ONE + 0.5 + i * 0.028, db, 2.4, loose=0.002)
bow("violons", FS4, ONE + 0.4, 1.7, -15, attack=0.8, release=0.7, pan=0.25)
bow("violons", A4, ONE + 0.4, 1.7, -16, attack=0.8, release=0.7, pan=0.35)

# ——— Le téléphone monte, le bouton s'y pose : la musique prend son pas ———
RIGHT = 0.36                                                                   # le téléphone est à droite
hand("souffle-doux", PHONE + 0.3, -10, RIGHT * 0.6, on="pic")
hand("livre-pose-2", LAND, -4, RIGHT)

# Huit mesures : ré, sol (le calendrier arrive), puis ré, si mineur, sol, la, si mineur, enfin sol et la.
MELODY = [
    [(0, D5), (1.5, A4), (3, A4), (3.25, B4), (3.5, CS5), (3.75, D5)],
    [(0, G5), (1, D5), (2, B4), (3, D5), (3.5, E5)],
    [(0, FS5), (1.5, E5), (2, D5), (3, A4)],
    [(0, FS5), (1.5, E5), (2, D5), (3, B4), (3.5, D5)],
    [(0, G5), (1.5, FS5), (2, D5), (3, B4), (3.5, D5)],
    [(0, E5), (1.5, CS5), (2, A4), (3, CS5), (3.5, E5)],
    [(0, FS5), (1.5, A5), (2, FS5), (3, E5), (3.5, D5)],
    [(0, D5), (1, B4), (2, CS5), (3, E5)]
]
LEFT = [(D2, A2, FS3), (43, D3, 59), (D2, A2, FS3), (47, FS3, D4), (43, D3, 59), (A2, 52, 61), (47, FS3, D4), (43, D3, 59)]        # basse, quinte, tierce
ROOT = [38, 43, 38, 35, 43, 45, 35, 43]                                                # les violoncelles
UPPER = [(FS4, A4), (G4, B4), (FS4, A4), (FS4, D5), (G4, B4), (E4, CS5), (FS4, D5), (G4, B4)]         # les violons
FORCE = [-2.5, -1, -1, -0.5, 0, 0, 1, 0.5]                                      # la phrase monte, puis se pose
for b in range(8):
    start = LAND + b * 4 * BEAT
    last = b == 7
    for beat, midi in MELODY[b]:
        piano(midi, start + beat * BEAT, -3 + FORCE[b] - (0 if beat == 0 else 1.8), 2.2)
    for beat, k in ((0, 0), (1, 1), (1.5, 2), (2, 0), (3, 1)):
        midi = (A2, 52, 61)[k] if last and beat >= 2 else LEFT[b][k]
        piano(midi, start + beat * BEAT, -8 + FORCE[b] - (0 if beat == 0 else 1.5), 1.7)
    drum(start, -9 + FORCE[b], 1 + b % 2)
    if b:
        drum(start + 2 * BEAT, -14 + FORCE[b], 2 - b % 2)
        halves = [(0, 2, 43, (G4, B4)), (2, 2, 45, (E4, CS5))] if last else [(0, 4, ROOT[b], UPPER[b])]
        for beat, beats, low, upper in halves:
            bow("violoncelles", low, start + beat * BEAT, beats * BEAT, -13 + FORCE[b], pan=-0.25)
            if b == 1 or b >= 4:
                bow("violons", upper[0], start + beat * BEAT, beats * BEAT, -17 + FORCE[b], pan=0.2)
                bow("violons", upper[1], start + beat * BEAT, beats * BEAT, -16 + FORCE[b], pan=0.35)
        # Les archets brefs portent les croches, avec l'appui sur les temps.
        for i in range(8):
            low = 45 if last and i >= 4 else ROOT[b]
            short(low + (12 if i in (3, 6) else 0), start + i * BEAT / 2, -13 + FORCE[b] + b * 0.3 + (2.5 if i in (0, 4) else 0 if i % 2 == 0 else -2))

# ——— Les gestes ———
hand("doigt-3", ASK, -1, RIGHT)                                                # « Afficher le calendrier de l'iPhone »
hand("carte-glissee-5", ASK + 0.24, -9, RIGHT, on="pic")                       # le mois vide s'ouvre
hand("cartes-poussees", FILL[0] + 0.12, -9, RIGHT, on="pic")                   # le paquet sort du bouton…
hand("cartes-eventail", FILL[0] + 0.5, -7, RIGHT - 0.1)
for i in range(9):                                                             # … et les cartes se posent dans leurs cases
    hand(f"carte-posee-{(1, 3, 2)[i % 3]}", FILL[0] + 0.62 + i * 0.118 + band.rng.normal(0, 0.012), -13 - (i % 3) * 1.6 + i * 0.25,
         RIGHT + 0.12 - i * 0.045, on="pic", rate=1 + ((i * 5) % 7 - 3) * 0.03)
hand("doigt-1", WHEEL, -1, RIGHT)
hand("cartes-eventail", WHEEL + 0.05, -6, RIGHT)                               # la rosace s'ouvre comme un jeu de cartes
for i, at in enumerate(HOVER):                                                 # deux secteurs survolés : le bord d'une carte
    hand(("carte-glissee-1", "carte-glissee-2")[i], at, -8, RIGHT + 0.05 * i, on="pic")
hand("doigt-3", PAD, -1, RIGHT)
hand("cartes-poussees", PAD + 0.09, -8, RIGHT, on="pic")                       # le jeu se referme, le pavé monte
hand("tissu", (DRAG[0] + DRAG[1]) / 2 - 0.3, -13, RIGHT, on="pic", rate=0.6, cutoff=2600)      # le doigt glisse sur le pavé
hand("souris-appui", CLICK, -3, RIGHT, wet=0.05)
hand("souris-relache", CLICK + 0.085, -6, RIGHT, wet=0.05)
for i, at in enumerate(MARKS):                                                 # Itinéraire, Lien : entourés au feutre
    hand("feutre", at, -10, RIGHT, part=((0.0, 0.34), (0.42, 0.76))[i], cutoff=5200)
hand("doigt-4", TICKET, -1, RIGHT)
hand("carte-sortie", TICKET + 0.16, -6, RIGHT, on="pic")                       # le billet sort de sa pochette
hand("souffle-doux", FOLD + 0.2, -8, RIGHT, on="pic")                          # l'appareil se retourne
hand("cliquet", FOLD + 0.45, -15, 0.25, cutoff=4200)                           # la charnière
hand("livre-ouvert", FOLD + 0.62, -7, 0.2)
hand("livre-pose-1", FOLD + 0.74, -3, 0.15)                                    # ouvert à plat
hand("doigt-1", ROW, -1, 0.05)
hand("carte-glissee-6", ROW + 0.12, -7, RIGHT, on="pic")                       # le détail se glisse à droite

# ——— La fin : le bouton rejoint le nom, un accord, et on laisse mourir les cordes ———
hand("souffle-2", END + 0.32, -15, 0.15, on="pic", cutoff=3500)
drum(NAME, -5, 1)
for i, (midi, db) in enumerate(((D2, -3), (A2, -6), (D3, -5), (FS3, -6), (A3, -6), (D4, -5), (FS4, -4), (D5, -1))):
    piano(midi, NAME + i * 0.022, db, 3.5, loose=0.002)
bow("violoncelles", D2, NAME, 1.9, -10, attack=0.12, release=1.5, pan=-0.25)
bow("violons", FS4, NAME, 1.9, -14, attack=0.2, release=1.5, pan=0.2)
bow("violons", A4, NAME, 1.9, -14, attack=0.2, release=1.5, pan=0.35)
piano(A5, SIGN, -7, 2.6)
piano(D6, SIGN + 0.3, -8, 2.6)

bus = band.finish()

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    result = stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-16)
    print(result)

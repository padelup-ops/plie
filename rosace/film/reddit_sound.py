"""La bande-son de la démonstration (reddit.js) : les mêmes instruments et les mêmes bruits d'objets que le film de lancement.

    python film/reddit_sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

Chaque geste du doigt a son bruit, pris à l'heure exacte des prises (footage/marks.js, écrit par reddit_prepare.py).
Tempo 100 (un temps = 0,6 s), ré majeur ; les instants sont ceux de T dans reddit.js : si l'un bouge, l'autre doit suivre.
"""

import json
import pathlib
import sys

import instruments as band
from instruments import A2, A3, A4, A5, B4, CS5, D2, D3, D4, D5, D6, E4, E5, FS3, FS4, FS5, G4, G5, bow, drum, hand, piano, short

SECONDS, BEAT = 40.2, 0.6
HERE = pathlib.Path(__file__).resolve().parent
TAKES = json.loads((HERE / "footage" / "marks.js").read_text(encoding="utf-8").split("export default ", 1)[1].rstrip().rstrip(";"))

# ——— Les instants du film (secondes), comme T dans reddit.js ———
HALO, RISE, LAND = 0.45, 1.5, 2.4
CLOSED = {"roue": 3, "roue-lache": 5.4, "billet": 7.2, "billet-ferme": 9, "tache": 10.2, "pave-roue": 12, "pave": 12.6, "pointeur": 13.8,
          "pointeur-clic": 15, "pave-ferme": 16.2, "roue-saisie": 17.4, "roue-saisie-lache": 19.2, "ecrire": 19.8, "ajoute": 22.8}
FOLD = 24.6
OPEN = {"aquarium": 26.4, "courses": 28.2, "calendrier": 30, "jour": 31.8, "mois-suivant": 33.6}
END, NAME, SIGN, FREE = 35.1, 36, 36.6, 37.2


def shown(take, name, later=0.0):
    """L'instant du film où l'on voit ce qui arrive `later` secondes après un geste dans la prise (voir inTake dans reddit.js)."""
    film = CLOSED if take == "closed" else OPEN
    at, want = TAKES[take]["at"], TAKES[take]["at"][name] + later
    names = list(film)
    for a, b in zip(names, names[1:]):
        if at[a] <= want <= at[b]:
            return film[a] + (want - at[a]) / (at[b] - at[a]) * (film[b] - film[a])
    return film[names[-1]] + want - at[names[-1]]


band.start(SECONDS, seed=23)
rng = band.rng

# ——— L'ouverture : un accord grave, la rosace en éventail, le téléphone monte et se pose ———
piano(D2, 0.06, -4, 3.2)
piano(A2, 0.1, -7, 3.0)
bow("violoncelles", D2, 0.3, 2.0, -12, attack=0.9, release=0.7, pan=-0.2)
hand("cartes-eventail", HALO + 0.05, -6)
for midi, at, db in ((FS4, 0.45, -6), (A4, 0.75, -6), (D5, 1.05, -5), (E5, 1.35, -7)):
    piano(midi, at, db, 2.2)
hand("souffle-doux", RISE + 0.35, -7, on="pic")
for i, midi in enumerate((A3, D4, E4, FS4, A4)):
    piano(midi, RISE + 0.3 + i * 0.11, -8 + i * 0.7, 1.6)
hand("livre-pose-2", LAND, -4)

# ——— Quatorze mesures, de l'écran qui s'allume au nom ———
D = [(0, D5), (1.5, A4), (3, A4), (3.25, B4), (3.5, CS5), (3.75, D5)]
G = [(0, G5), (1, D5), (2, B4), (3, D5), (3.5, E5)]
D_HIGH = [(0, FS5), (1.5, E5), (2, D5), (3, A4)]
B = [(0, FS5), (1.5, E5), (2, D5), (3, B4), (3.5, D5)]
G_TURN = [(0, G5), (1.5, FS5), (2, D5), (3, B4), (3.5, D5)]
A = [(0, E5), (1.5, CS5), (2, A4), (3, CS5), (3.5, E5)]
B_HIGH = [(0, FS5), (1.5, A5), (2, FS5), (3, E5), (3.5, D5)]
HALF = [(0, D5), (1, B4), (2, CS5), (3, E5)]                                     # sol puis la : on va conclure
BREATH = [(0, A4), (2, E5)]                                                      # l'appareil se déplie : presque rien
CHORD = {"D": ((D2, A2, FS3), 38, (FS4, A4)), "G": ((43, D3, 59), 43, (G4, B4)), "B": ((47, FS3, D4), 35, (FS4, D5)), "A": ((A2, 52, 61), 45, (E4, CS5))}
BARS = [("D", D, -2.5), ("G", G, -1.5), ("D", D_HIGH, -1), ("B", B, -1), ("G", G_TURN, -0.5), ("A", A, 0), ("D", D, -1.5), ("G", G, -1.5),
        ("B", B_HIGH, 0), ("A", BREATH, -3), ("D", D_HIGH, 0), ("B", B_HIGH, 0.5), ("G", G_TURN, 1), ("GA", HALF, 1)]
for b, (key, melody, force) in enumerate(BARS):
    start, quiet = LAND + b * 4 * BEAT, melody is BREATH
    halves = [(0, 2, "G"), (2, 2, "A")] if key == "GA" else [(0, 4, key)]
    for beat, midi in melody:
        piano(midi, start + beat * BEAT, -3 + force - (0 if beat == 0 else 1.8), 2.2)
    for beat, k in ((0, 0), (1, 1), (1.5, 2), (2, 0), (3, 1)) if not quiet else ((0, 0),):
        left = CHORD[halves[-1][2] if beat >= 2 else halves[0][2]][0]
        piano(left[k], start + beat * BEAT, -8 + force - (0 if beat == 0 else 1.5), 1.7)
    if not quiet:
        drum(start, -9 + force, 1 + b % 2)
        if b:
            drum(start + 2 * BEAT, -14 + force, 2 - b % 2)
    for beat, beats, name in halves:
        _, root, upper = CHORD[name]
        if b:
            bow("violoncelles", root, start + beat * BEAT, beats * BEAT, -13 + force, pan=-0.25)
        if b in (1, 4, 5, 8, 9) or b >= 10:
            bow("violons", upper[0], start + beat * BEAT, beats * BEAT, -17 + force, pan=0.2)
            bow("violons", upper[1], start + beat * BEAT, beats * BEAT, -16 + force, pan=0.35)
        if b and not quiet:
            for i in range(beats * 2):
                short(root + (12 if i in (3, 6) else 0), start + (beat + i / 2) * BEAT, -13 + force + min(b, 9) * 0.25 + (2.5 if i in (0, 4) else 0 if i % 2 == 0 else -2))

# ——— Les gestes, à l'heure des prises ———
for name in ("roue", "roue-saisie"):                                            # la rosace s'ouvre, le doigt passe trois secteurs, il lâche
    hand("doigt-1", CLOSED[name] - 0.03, -2, 0.15)
    hand("cartes-eventail", CLOSED[name] + 0.06, -7, 0.1)
    for i, later in enumerate((0.3 + 0.5, 0.3 + 0.62 + 0.1 + 0.3, 0.3 + 0.62 + 0.52 + 0.1 + 0.3)):
        hand(f"carte-glissee-{(1, 2, 5)[i]}", shown("closed", name, later), -9, (-0.05, 0.05, 0.12)[i], on="pic")
    hand("cartes-poussees", CLOSED[name + "-lache"] + 0.1, -8, 0.1, on="pic")
hand("doigt-4", CLOSED["billet"] - 0.03, -1, 0.2)
hand("carte-sortie", CLOSED["billet"] + 0.16, -6, 0.15, on="pic")               # le billet sort de sa pochette
hand("doigt-2", CLOSED["billet-ferme"] - 0.03, -3, 0.15)
hand("carte-glissee-6", CLOSED["billet-ferme"] + 0.14, -9, 0.1, on="pic")
hand("doigt-3", CLOSED["tache"] - 0.03, -2, -0.2)
hand("feutre", CLOSED["tache"] + 0.04, -9, -0.15, part=(0.0, 0.34), cutoff=5200)          # cochée au feutre
hand("doigt-1", CLOSED["pave-roue"] - 0.03, -2, 0.15)
hand("cartes-eventail", CLOSED["pave-roue"] + 0.05, -9, 0.1)
hand("doigt-3", CLOSED["pave"] - 0.03, -1, 0.15)
hand("cartes-poussees", CLOSED["pave"] + 0.1, -8, 0.05, on="pic")
hand("tissu", CLOSED["pointeur"] + 0.3, -13, 0, on="pic", rate=0.6, cutoff=2600)           # le doigt glisse sur le pavé
hand("souris-appui", CLOSED["pointeur-clic"] - 0.02, -3, 0.15, wet=0.05)
hand("souris-relache", CLOSED["pointeur-clic"] + 0.07, -6, 0.15, wet=0.05)
hand("doigt-2", CLOSED["pave-ferme"] - 0.03, -4, 0.1)
at = 0.0
for i, letter in enumerate("Dentist tomorrow 3pm"):                             # une touche par lettre, jamais deux fois pareille
    hand(f"doigt-{(2, 4, 3, 1)[(i * 3) % 4]}", shown("closed", "ecrire", at), -10 - (i * 7) % 4, -0.25 + 0.5 * ((i * 5) % 9) / 8, wet=0.05, rate=1.25 + 0.05 * ((i * 4) % 5))
    at += 0.1 if letter == " " else 0.075
hand("doigt-4", CLOSED["ajoute"] - 0.03, -1, -0.15)
hand("carte-posee-2", CLOSED["ajoute"] + 0.14, -6, -0.1, on="pic")               # le rendez-vous est posé
hand("souffle-doux", FOLD + 0.1, -9, on="pic")                                  # l'appareil se déplie : la charnière, puis un livre ouvert à plat
hand("cliquet", FOLD + 0.3, -15, cutoff=4200)
hand("livre-ouvert", FOLD + 0.55, -6, -0.05)
hand("livre-pose-1", FOLD + 1.0, -4)
for i, (name, pan) in enumerate((("aquarium", -0.35), ("courses", -0.35), ("calendrier", 0.4), ("jour", -0.4), ("mois-suivant", 0))):
    hand(f"doigt-{(1, 3, 4, 2, 3)[i]}", OPEN[name] - 0.03, -1, pan)
    hand(f"carte-glissee-{(6, 4, 5, 6, 1)[i]}", OPEN[name] + 0.13, -8, 0.3 if i in (0, 1, 3) else 0, on="pic")

# ——— La fin : l'appareil se referme comme un livre, le bouton rejoint le nom, on laisse mourir les cordes ———
hand("souffle-2", END + 0.3, -14, on="pic", cutoff=3500)
hand("livre-pose-2", END + 1.02, -6)
drum(NAME, -5, 1)
for i, (midi, db) in enumerate(((D2, -3), (A2, -6), (D3, -5), (FS3, -6), (A3, -6), (D4, -5), (FS4, -4), (D5, -1))):
    piano(midi, NAME + i * 0.022, db, 4.0, loose=0.002)
bow("violoncelles", D2, NAME, 2.6, -10, attack=0.12, release=1.5, pan=-0.25)
bow("violons", FS4, NAME, 2.6, -14, attack=0.2, release=1.5, pan=0.2)
bow("violons", A4, NAME, 2.6, -14, attack=0.2, release=1.5, pan=0.35)
piano(A5, SIGN, -7, 2.8)
piano(D6, FREE, -7, 2.8)

bus = band.finish()

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    print(stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-16))

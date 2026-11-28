"""Les « creative assets » iOS 27 de Peekaclaw : la vidéo d'en-tête de la fiche App Store (21:9, 3840 × 1646)
et celle des résultats de recherche (3:2, 2400 × 1600). Boucle muette de 12 s, sans saut.

Les images viennent du jeu lui-même, en mode affiche (`-shot poster`) : la machine vue de plus loin, le point de vue
qui tourne comme une tête qui bouge, la pince qui se promène. Le workflow « Peekaclaw - film » les tourne sur un iPad
debout, le jeu dessiné couché (langs « header search ») ; ce script les redresse, les rogne, referme la boucle par un
fondu d'une demi-seconde et les met au format.

python3 pince/tools/creative.py <dossier des rushes> [début en secondes]
-> pince/store/creative/en-US/{header,search}.mp4 ; les autres langues pointent sur ce dossier (la vidéo n'a pas de texte).
"""
import os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store", "creative")
RUSHES = sys.argv[1]
START = float(sys.argv[2]) if len(sys.argv) > 2 else 14.0     # après le lancement, quand la pince ne tangue plus
LOOP, FADE, FPS = 12.0, 0.5, 30
# nom : taille finale, taille du jeu dans le rush (en pixels, une fois redressé)
KINDS = {"header": ((3840, 1646), (2752, 1180)), "search": ((2400, 1600), (2752, 1834))}
LOCALES = ["fr-FR", "fr-CA", "en-GB", "en-AU", "en-CA", "es-ES", "es-MX", "de-DE", "it", "pt-BR", "pt-PT", "ja", "ko",
           "zh-Hans", "zh-Hant", "ru", "ar-SA", "hi", "id", "tr"]


def make(kind):
    (w, h), (cw, ch) = KINDS[kind]
    src = os.path.join(RUSHES, f"film-{kind}.mov")
    out = os.path.join(OUT, "en-US", kind + ".mp4")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    # Le rush est debout : un quart de tour le redresse, puis on garde le rectangle du jeu, au milieu.
    upright = f"fps={FPS},transpose=2,crop={cw}:{ch},scale={w}:{h}:flags=lanczos,setsar=1"
    graph = (
        f"[0:v]{upright},split=3[a][b][c];"
        f"[a]trim={START}:{START + LOOP - FADE},setpts=PTS-STARTPTS[head];"
        f"[b]trim={START + LOOP - FADE}:{START + LOOP},setpts=PTS-STARTPTS[tail];"
        f"[c]trim={START - FADE}:{START},setpts=PTS-STARTPTS[pre];"
        # la fin se fond dans ce qui précédait le début : la dernière image rejoint la première
        f"[tail][pre]xfade=transition=fade:duration={FADE}:offset=0[end];"
        f"[head][end]concat=n=2:v=1:a=0,format=yuv420p[v]"
    )
    subprocess.check_call(["ffmpeg", "-v", "error", "-y", "-i", src, "-filter_complex", graph, "-map", "[v]",
                           "-frames:v", str(int(LOOP * FPS)), "-r", str(FPS),
                           "-c:v", "libx264", "-profile:v", "high", "-level", "5.1", "-preset", "slow", "-crf", "19",
                           "-maxrate", "9M", "-bufsize", "18M", "-tag:v", "avc1", "-movflags", "+faststart", "-an", out])
    print(kind, os.path.getsize(out) // 1024, "Ko")


def main():
    for kind in KINDS:
        make(kind)
    for locale in LOCALES:
        link = os.path.join(OUT, locale)
        if not os.path.lexists(link):
            os.symlink("en-US", link)


if __name__ == "__main__":
    main()

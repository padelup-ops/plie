"""Les « creative assets » iOS 27 de Peekaclaw : la vidéo d'en-tête de la fiche App Store (21:9, 3840 × 1646)
et celle des résultats de recherche (3:2, 2400 × 1600). Boucle muette de 12 s, sans saut.

Les images viennent du jeu lui-même, en mode affiche (`-shot poster`) : la machine vue de plus loin, le point de vue
qui tourne comme une tête qui bouge, la pince qui se promène. Le workflow « Peekaclaw - film » les tourne sur un iPad
debout, le jeu dessiné couché (langs « header search ») ; ce script les redresse, les rogne, recalcule les images que
le simulateur a figées (il saccade parfois), referme la boucle par un fondu d'une demi-seconde et les met au format.

python3 pince/tools/creative.py <dossier des rushes> [début en secondes]
-> pince/store/creative/en-US/{header,search}.mp4 ; les autres langues pointent sur ce dossier (la vidéo n'a pas de texte).
"""
import os, subprocess, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store", "creative")
RUSHES = sys.argv[1]
START = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0      # le rush commence quand le jeu tourne déjà
LOOP, FADE, FPS = 12.0, 0.5, 30
# nom : taille finale, taille du jeu dans le rush (en pixels, une fois redressé)
KINDS = {"header": ((3840, 1646), (2752, 1180)), "search": ((2400, 1600), (2752, 1834))}
LOCALES = ["fr-FR", "fr-CA", "en-GB", "en-AU", "en-CA", "es-ES", "es-MX", "de-DE", "it", "pt-BR", "pt-PT", "ja", "ko",
           "zh-Hans", "zh-Hant", "ru", "ar-SA", "hi", "id", "tr"]


def frozen(src, cw, ch):
    """Les images où le simulateur s'est figé : presque identiques à la précédente, alors que tout bouge autour."""
    w, h = 240, 240 * ch // cw
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", src, "-vf", f"fps={FPS},transpose=2,crop={cw}:{ch},scale={w}:{h}",
                          "-f", "rawvideo", "-pix_fmt", "gray", "-"], capture_output=True).stdout
    a = np.frombuffer(raw, np.uint8).reshape(-1, h, w).astype(np.float32)
    d = np.abs(a[1:] - a[:-1]).mean((1, 2))
    stale = []
    for i in range(len(d)):
        # le mouvement « normal » alentour : le haut du panier, car un passage saccadé est fait surtout d'images figées
        around = np.percentile(d[max(0, i - 45):i + 46], 75)
        if d[i] < 0.33 * around:
            stale.append(i + 1)
    # Après un gel, l'image suivante est souvent encore en retard (elle montre ce qu'on aurait dû voir au début du gel),
    # et c'est la suivante qui rattrape d'un bond : cette image en retard part aussi.
    late = []
    for j in stale:
        k = j + 1
        if k not in stale and k < len(d):
            around = np.percentile(d[max(0, k - 45):k + 46], 75)
            if d[k] > 1.7 * around:
                late.append(k)
    return sorted(set(stale + late))


def make(kind):
    (w, h), (cw, ch) = KINDS[kind]
    src = os.path.join(RUSHES, f"film-{kind}.mov")
    out = os.path.join(OUT, "en-US", kind + ".mp4")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    stale = frozen(src, cw, ch)
    print(kind, len(stale), "images figées, recalculées")
    # Le rush est debout : un quart de tour le redresse, puis on garde le rectangle du jeu, au milieu. Les images figées
    # sont retirées, et remplacées par des images calculées d'après le mouvement de leurs voisines.
    drop = "+".join(f"eq(n,{i})" for i in stale) or "0"
    small = min(1.0, w / cw)
    upright = (f"fps={FPS},transpose=2,crop={cw}:{ch},scale={int(cw * small) // 2 * 2}:{int(ch * small) // 2 * 2}:flags=lanczos,"
               f"select='not({drop})',minterpolate=fps={FPS}:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1:scd=none,"
               f"scale={w}:{h}:flags=lanczos,setsar=1")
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
        if len(sys.argv) <= 3 or kind in sys.argv[3:]:        # un troisième argument : ne refaire que cette vidéo
            make(kind)
    for locale in LOCALES:
        link = os.path.join(OUT, locale)
        if not os.path.lexists(link):
            os.symlink("en-US", link)


if __name__ == "__main__":
    main()

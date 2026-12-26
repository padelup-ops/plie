"""FIREPLACE : le détecteur de claquements de doigts, tel qu'il tourne dans l'app (Fireplace/Ears.swift en est la
copie, case par case). Sert à l'essayer sur des enregistrements, et à vérifier que les sons de l'app ne le
déclenchent pas.

    python3 fireplace/tools/snap.py enregistrement.wav [autre.wav ...]      les claquements trouvés, et pourquoi les
                                                                            autres sommets ont été écartés
    python3 fireplace/tools/snap.py --sons                                  les sons de l'app : aucun ne doit en compter

Mis au point sur une vidéo de vrais claquements (deux à 0,46 s d'écart, puis un seul) : un doigt qui claque arrive
d'un coup (plus de 8 fois le niveau des 44 à 22 ms d'avant), retombe aussitôt (moins de 1/3,5 du sommet 22 à 44 ms
après), dépasse de loin ce qu'on entendait (10 fois la moyenne de la seconde d'avant), et presque toute son énergie
tient entre 1,2 et 3,8 kHz. Les craquements du feu de l'app lui ressembleraient : tools/sounds.py ne les laisse
jamais seuls (`escorted` : un plus petit les précède ou les suit de 3 centièmes de seconde), si bien qu'aucun n'a à
la fois l'attaque et la retombée d'un doigt. `--sons` le vérifie, à travers plusieurs haut-parleurs, à plusieurs
niveaux, et avec des seuils deux fois plus accueillants que ceux de l'app (sauf pour la boîte à musique, pendant
laquelle l'app n'écoute pas).

Le feu sort du haut-parleur, à deux doigts du micro : le son un peu fort, il couvrait le doigt (le « fond » montait,
et un claquement sur cinq passait). Il y a donc une seconde écoute, dans une bande de garde étroite autour de
1,8 kHz, là où un doigt claque le plus fort : le feu joué pendant qu'on écoute (fire-snap.wav, tools/sounds.py
`guarded`) n'y met rien, et le doigt s'y juge de la même façon, attaque, retombée, fond. Son timbre se compte en
retirant ce que le feu apportait juste avant. Un claquement entendu par l'une ou l'autre écoute compte une fois.

    python3 fireplace/tools/snap.py --feu enregistrement.wav       de vrais claquements, avec le feu de l'app par-dessus
                                                                   de plus en plus fort : combien sont encore entendus
"""
import wave, math, os, numpy as np, sys

def load(path, sr=48000):
    w = wave.open(path); n = w.getnframes(); ch = w.getnchannels(); wid = w.getsampwidth()
    raw = np.frombuffer(w.readframes(n), dtype='<i2' if wid == 2 else '<i4').astype(float) / (32768 if wid == 2 else 2**31)
    if ch > 1: raw = raw.reshape(-1, ch).mean(1)
    r = w.getframerate()
    if r != sr:
        t = np.arange(int(len(raw) * sr / r)) * r / sr
        raw = np.interp(t, np.arange(len(raw)), raw)
    return raw

class Biquad:
    """Un filtre du second ordre (formules de R. Bristow-Johnson)."""
    def __init__(self, kind, f, sr, q=0.7071):
        w = 2 * math.pi * f / sr; c = math.cos(w); al = math.sin(w) / (2 * q)
        if kind == 'high': b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
        else: b = [(1 - c) / 2, 1 - c, (1 - c) / 2]
        a0 = 1 + al
        self.b0, self.b1, self.b2 = (v / a0 for v in b); self.a1 = -2 * c / a0; self.a2 = (1 - al) / a0
        self.z1 = self.z2 = 0.0
    def run(self, x):
        y = self.b0 * x + self.z1
        self.z1 = self.b1 * x - self.a1 * y + self.z2
        self.z2 = self.b2 * x - self.a2 * y
        return y

class Detector:
    HOP = 0.002          # une case : 2 ms
    WAIT = 22            # on juge un pic 44 ms plus tard, une fois sa retombée connue
    TONE = 1800.0        # le milieu de la bande de garde
    NULL = 380.0         # ce qui s'en écarte de 380 Hz ou plus n'y entre pas
    def __init__(self, sr, verbose=False, attack=8.0, fall=3.5, floor=10.0, clear=0.25, least=0.008, share=0.10):
        # Les seuils de l'app. `--sons` les desserre pour s'assurer que ses propres sons en restent loin.
        self.attack, self.fall, self.floor, self.clear, self.least, self.share = attack, fall, floor, clear, least, share
        self.sr = sr; self.hop = max(1, int(round(sr * self.HOP))); self.verbose = verbose
        # La bande où claque un doigt (1,2 à 3,8 kHz), et tout ce qui s'entend au-dessus de 250 Hz.
        self.mid = [Biquad('high', 1200, sr), Biquad('high', 1200, sr), Biquad('low', 3800, sr), Biquad('low', 3800, sr)]
        self.all = [Biquad('high', 250, sr)]
        self.peak = []; self.emid = []; self.eall = []
        self.pk = self.sm = self.sa = 0.0; self.count = 0; self.frame = 0; self.last = -10**9
        # La bande de garde : on ramène 1,8 kHz à zéro (un tour de cadran par période), puis quatre moyennes
        # glissantes de suite ne laissent passer que ce qui en est tout près. Elle sort avec `lag` cases de retard.
        self.span = max(2, int(round(sr / self.NULL)))
        self.lag = int(round(2.0 * (self.span - 1) / self.hop))
        step = 2 * math.pi * self.TONE / sr; self.cs = math.cos(step); self.sn = math.sin(step); self.re = 1.0; self.im = 0.0
        self.rings = [[0.0] * (2 * self.span) for _ in range(4)]; self.sums = [0.0] * 8; self.at = 0
        self.gpeak = []; self.egrd = []; self.gp = self.sg = 0.0; self.glast = -10**9
        self.told = -10.0
        self.events = []; self.near = []; self.wide = []; self.narrow = []
    def feed(self, samples):
        span = self.span
        for s in samples:
            m = s
            for f in self.mid: m = f.run(m)
            a = self.all[0].run(s)
            xr = s * self.re; xi = -s * self.im
            self.re, self.im = self.re * self.cs - self.im * self.sn, self.re * self.sn + self.im * self.cs
            i = 2 * self.at
            for k in range(4):
                ring = self.rings[k]
                self.sums[2 * k] += xr - ring[i]; ring[i] = xr; xr = self.sums[2 * k] / span
                self.sums[2 * k + 1] += xi - ring[i + 1]; ring[i + 1] = xi; xi = self.sums[2 * k + 1] / span
            self.at = (self.at + 1) % span
            g = 4 * (xr * xr + xi * xi)                        # le carré de l'enveloppe dans la bande de garde
            self.pk = max(self.pk, abs(m)); self.sm += m * m; self.sa += a * a; self.count += 1
            self.gp = max(self.gp, g); self.sg += g / 2
            if self.count == self.hop:
                self.peak.append(self.pk); self.emid.append(self.sm); self.eall.append(self.sa)
                self.gpeak.append(math.sqrt(self.gp)); self.egrd.append(self.sg)
                self.pk = self.sm = self.sa = self.gp = self.sg = 0.0; self.count = 0; self.frame += 1
                norm = math.hypot(self.re, self.im); self.re /= norm; self.im /= norm
                for time, event, kind in (self.check(), self.guard()):
                    if time is None: continue
                    (self.wide if kind == 'large' else self.narrow).append(event)
                    if time - self.told < 0.1: continue           # les deux écoutes ont entendu le même
                    self.told = time; self.events.append(event)
    def check(self):
        """L'écoute large : le sommet d'il y a 44 ms, entre 1,2 et 3,8 kHz."""
        none = (None, None, 'large')
        n = self.frame - 1 - self.WAIT
        if n < 640: return none                               # il faut une seconde de fond derrière soi
        e = self.peak; p = e[n]
        if p < self.least: return none
        if n - self.last < 60: return none                    # 120 ms de repos après un claquement
        if p < max(e[n-10:n+11]): return none                 # le sommet, à 20 ms près (un doigt fait souvent deux bruits)
        before = max(e[n-22:n-10])                            # de 44 à 22 ms avant
        after = max(e[n+11:n+23])                             # de 22 à 44 ms après
        hist = e[n - 600:n-22]                                # la seconde d'avant
        mean = sum(hist) / len(hist)
        mid = sum(self.emid[n-1:n+5]); al = sum(self.eall[n-1:n+5]); clear = mid / max(al, 1e-12)
        why = None
        if before * self.attack > p: why = 'attaque'          # il arrive d'un coup
        elif after * self.fall > p: why = 'retombée'          # il retombe aussitôt
        elif p < self.floor * mean: why = 'fond'              # bien plus fort que ce qu'on entendait
        elif clear < self.clear: why = 'timbre'               # et il sonne dans la bande d'un doigt
        if self.verbose and p > 0.03:
            print('      %.3fs pic %.3f fond x%.0f attaque x%.0f retombée x%.0f timbre %.2f -> %s' % (n * self.hop / self.sr, p, p / max(mean, 1e-9), p / max(before, 1e-9), p / max(after, 1e-9), clear, why or 'CLAQUEMENT'))
        if why == 'timbre': self.near.append(clear)           # tout d'un claquement, sauf le timbre
        if why: return none
        self.last = n
        for k in range(n - 12, min(len(e), n + 23)): e[k] = min(e[k], mean)   # il ne compte pas dans le fond des suivants
        time = n * self.hop / self.sr
        return time, (time, p, p / max(mean, 1e-9), p / max(before, 1e-9), p / max(after, 1e-9), clear), 'large'
    def guard(self):
        """L'écoute dans la bande de garde : le même jugement, là où le feu de l'app ne met rien."""
        none = (None, None, 'garde')
        n = self.frame - 1 - self.WAIT
        if n < 640 + self.lag: return none
        e = self.gpeak; p = e[n]
        if p < self.least: return none
        if n - self.glast < 60: return none
        if p < max(e[n-10:n+11]): return none
        before = max(e[n-22:n-10])
        after = max(e[n+11:n+23])
        hist = e[n - 600:n-22]
        mean = sum(hist) / len(hist)
        # Son timbre : la part de la bande de garde dans tout ce que le claquement a ajouté. Le feu joue fort par-dessus :
        # on retire, des deux côtés, ce qu'on entendait en moyenne dans la seconde d'avant.
        lag = self.lag
        band = sum(self.egrd[n-2:n+4]) - 6 * sum(self.egrd[n-600:n-22]) / 578
        al = sum(self.eall[n-2-lag:n+4-lag]) - 6 * sum(self.eall[n-600-lag:n-22-lag]) / 578
        share = band / al if al > 0 else 0.0
        why = None
        if before * self.attack > p: why = 'attaque'
        elif after * self.fall > p: why = 'retombée'
        elif p < self.floor * mean: why = 'fond'
        elif share < self.share: why = 'timbre'
        if self.verbose and p > 0.03:
            print('      %.3fs garde : pic %.3f fond x%.0f attaque x%.0f retombée x%.0f part %.2f -> %s' % ((n - lag) * self.hop / self.sr, p, p / max(mean, 1e-9), p / max(before, 1e-9), p / max(after, 1e-9), share, why or 'CLAQUEMENT'))
        if why: return none
        self.glast = n
        for k in range(n - 12, min(len(e), n + 23)): e[k] = min(e[k], mean)
        time = (n - lag) * self.hop / self.sr
        return time, (time, p, p / max(mean, 1e-9), p / max(before, 1e-9), p / max(after, 1e-9), share), 'garde'

def run(x, sr=48000, name='', verbose=False, quiet=False, **thresholds):
    d = Detector(sr, verbose, **thresholds)
    for i in range(0, len(x), 4096): d.feed(x[i:i+4096])
    if not quiet: print(name, ': %d claquement(s)' % len(d.events), ' '.join('%.2fs' % e[0] for e in d.events))
    return d

def speaker(x, sr=48000, cut=800, bump=3000):
    """À peu près le haut-parleur d'un téléphone : peu de graves, et une bosse dans le médium."""
    hp = [Biquad('high', cut, sr), Biquad('high', cut, sr)]; y = np.empty_like(x)
    for i, s in enumerate(x):
        for f in hp: s = f.run(s)
        y[i] = s
    spectrum = np.fft.rfft(y); freqs = np.fft.rfftfreq(len(y), 1 / sr)
    return np.fft.irfft(spectrum * (1 + 1.8 * np.exp(-((freqs - bump) / 900) ** 2)), len(y))

def pushed(x, bend=0.15):
    """Un petit haut-parleur poussé à fond : le son, ramené à une crête de 1, sort un peu déformé."""
    y = x / max(np.abs(x).max(), 1e-12)
    return y + bend * y * y + bend * y ** 3

SOUNDS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Fireplace', 'Sounds')
# Des seuils deux fois plus accueillants que ceux de l'app : ses sons doivent en rester loin, pas tout près.
EASY = dict(attack=4.0, fall=1.75, floor=5.0, clear=0.12, least=0.004, share=0.05)

def _count(job):
    x, thresholds = job
    return len(run(x, quiet=True, **thresholds).events)

def _over(job):
    x, own, times = job
    mixed = run(x + own, quiet=True).events
    good = sum(1 for t in times if any(abs(e[0] - t) < 0.05 for e in mixed))
    return good, len(mixed) - good, len(run(own, quiet=True).events)

def sounds_check(pool):
    """Aucun son de l'app ne doit passer pour un claquement de doigts."""
    found = 0
    for name in sorted(os.listdir(SOUNDS)):
        x = load(os.path.join(SOUNDS, name))
        if name.startswith('fire') or name == 'purr.wav': x = np.concatenate([x, x])        # ils tournent en boucle
        heard = [x, speaker(x), speaker(x, cut=500, bump=2200), speaker(x, cut=1100, bump=3600)]
        strict = pool.map(_count, [(x, {}), (heard[1], {})])
        print(name, ': %d claquement(s), %d par un haut-parleur' % tuple(strict))
        found += sum(strict)
        # La boîte à musique : des lames pincées, ce qui ressemble le plus à un doigt. L'app n'écoute pas le temps
        # qu'elle joue (Hearth.snapped) : elle n'a à tenir que les seuils de l'app, vérifiés juste au-dessus.
        if name == 'musicbox.wav': continue
        # Le feu d'origine ne joue jamais pendant qu'on écoute (c'est fire-snap.wav qui le remplace) : l'écoute dans
        # la bande de garde, qu'il remplit, ne le concerne pas. Il reste jugé aux seuils de l'app, juste au-dessus.
        if name == 'fire.wav': continue
        jobs = [(h * gain, EASY) for h in heard for gain in (1.0, 0.3, 0.08)]
        # Et le haut-parleur poussé à fond, qui déforme le son : ce qu'il ajoute dans la bande de garde.
        jobs += [(pushed(h, bend) * gain, EASY) for h in heard[1:] for bend in (0.15, 0.3) for gain in (1.0, 0.3)]
        loose = sum(pool.map(_count, jobs))
        print(name, ', seuils desserrés, %d écoutes : %d claquement(s)' % (len(jobs), loose))
        found += loose
    return found

def over_fire(pool, path):
    """De vrais claquements, et le feu de l'app par-dessus, de plus en plus fort (1 : ses craquements arrivent au
    micro à pleine échelle)."""
    x = load(path); times = [e[0] for e in run(x, name=os.path.basename(path)).events]
    gains = (0.5, 1.0, 2.0, 4.0, 8.0)
    for name in ('fire.wav', 'fire-snap.wav'):
        f = load(os.path.join(SOUNDS, name))
        for label, heard in (('haut-parleur', speaker(f)), ('haut-parleur poussé', pushed(speaker(f), 0.3)),
                             ('autre haut-parleur', speaker(f, cut=500, bump=2200))):
            own = np.tile(heard / np.abs(heard).max(), 1 + len(x) // len(heard))[:len(x)]
            rows = pool.map(_over, [(x, own * g, times) for g in gains])
            print('%-14s %-20s' % (name, label), ' | '.join('x%g : %d/%d (%d en trop, %d feu seul)' % (g, r[0], len(times), r[1], r[2]) for g, r in zip(gains, rows)))

if __name__ == '__main__':
    from multiprocessing import Pool
    if sys.argv[1:] == ['--sons']:
        with Pool() as pool: found = sounds_check(pool)
        sys.exit('des sons de l\'app passent pour des claquements de doigts' if found else 0)
    if sys.argv[1:2] == ['--feu']:
        with Pool() as pool:
            for path in sys.argv[2:]: over_fire(pool, path)
        sys.exit(0)
    for path in sys.argv[1:]: run(load(path), name=os.path.basename(path), verbose=True)

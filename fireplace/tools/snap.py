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
"""
import wave, math, numpy as np, sys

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
    def __init__(self, sr, verbose=False, attack=8.0, fall=3.5, floor=10.0, clear=0.25, least=0.008):
        # Les seuils de l'app. `--sons` les desserre pour s'assurer que ses propres sons en restent loin.
        self.attack, self.fall, self.floor, self.clear, self.least = attack, fall, floor, clear, least
        self.sr = sr; self.hop = max(1, int(round(sr * self.HOP))); self.verbose = verbose
        # La bande où claque un doigt (1,2 à 3,8 kHz), et tout ce qui s'entend au-dessus de 250 Hz.
        self.mid = [Biquad('high', 1200, sr), Biquad('high', 1200, sr), Biquad('low', 3800, sr), Biquad('low', 3800, sr)]
        self.all = [Biquad('high', 250, sr)]
        self.peak = []; self.emid = []; self.eall = []
        self.pk = self.sm = self.sa = 0.0; self.count = 0; self.frame = 0; self.last = -10**9
        self.events = []; self.near = []
    def feed(self, samples):
        for s in samples:
            m = s
            for f in self.mid: m = f.run(m)
            a = self.all[0].run(s)
            self.pk = max(self.pk, abs(m)); self.sm += m * m; self.sa += a * a; self.count += 1
            if self.count == self.hop:
                self.peak.append(self.pk); self.emid.append(self.sm); self.eall.append(self.sa)
                self.pk = self.sm = self.sa = 0.0; self.count = 0; self.frame += 1; self.check()
    def check(self):
        n = self.frame - 1 - self.WAIT
        if n < 80: return
        e = self.peak; p = e[n]
        if p < self.least: return
        if n - self.last < 60: return                         # 120 ms de repos après un claquement
        if p < max(e[n-10:n+11]): return                      # le sommet, à 20 ms près (un doigt fait souvent deux bruits)
        before = max(e[n-22:n-10])                            # de 44 à 22 ms avant
        after = max(e[n+11:n+23])                             # de 22 à 44 ms après
        hist = e[max(0, n - 600):n-22]                        # la seconde d'avant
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
        if why: return
        self.last = n
        self.events.append((n * self.hop / self.sr, p, p / max(mean, 1e-9), p / max(before, 1e-9), p / max(after, 1e-9), clear))
        for k in range(n - 12, min(len(e), n + 23)): e[k] = min(e[k], mean)   # il ne compte pas dans le fond des suivants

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

if __name__ == '__main__':
    import os
    if sys.argv[1:] == ['--sons']:
        folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Fireplace', 'Sounds')
        found = 0
        # Des seuils deux fois plus accueillants que ceux de l'app : ses sons doivent en rester loin, pas tout près.
        easy = dict(attack=4.0, fall=1.75, floor=5.0, clear=0.12, least=0.004)
        for name in sorted(os.listdir(folder)):
            x = load(os.path.join(folder, name))
            if name == 'fire.wav' or name == 'purr.wav': x = np.concatenate([x, x])        # ils tournent en boucle
            found += len(run(x, name=name).events)
            found += len(run(speaker(x), name=name + ', par un haut-parleur').events)
            # La boîte à musique : des lames pincées, ce qui ressemble le plus à un doigt. L'app n'écoute pas le temps
            # qu'elle joue (Hearth.snapped) : elle n'a à tenir que les seuils de l'app, vérifiés juste au-dessus.
            if name == 'musicbox.wav': continue
            loose = 0
            for heard in (x, speaker(x), speaker(x, cut=500, bump=2200), speaker(x, cut=1100, bump=3600)):
                for gain in (1.0, 0.3, 0.08):
                    loose += len(run(heard * gain, quiet=True, **easy).events)
            print(name, ', seuils desserrés, 4 écoutes x 3 niveaux : %d claquement(s)' % loose)
            found += loose
        sys.exit('des sons de l\'app passent pour des claquements de doigts' if found else 0)
    for path in sys.argv[1:]: run(load(path), name=os.path.basename(path), verbose=True)

import Foundation

// Tests du moteur de SISYPHE. Il ne dépend que de Foundation : on peut les lancer partout.
//   swiftc -O Plie/Games/Sisyphe/SisypheEngine.swift Tests/Sisyphe/main.swift -o sisyphe-tests
//   ./sisyphe-tests

var failures = 0

func check(_ ok: Bool, _ label: String) {
    print((ok ? "OK    " : "ÉCHEC ") + label)
    if !ok { failures += 1 }
}

let dt = 1.0 / 60.0

func degrees(forSlope s: Double) -> Double { asin(min(1, max(0, s))) * 180 / .pi }

/// Fait tourner le moteur `seconds` secondes. `control` choisit la pente à chaque image.
/// Renvoie tout ce qui s'est passé.
@discardableResult
func run(_ e: inout SisypheEngine, seconds: Double, step: Double = dt,
         control: ((inout SisypheEngine) -> Void)? = nil) -> [SisypheEngine.Event] {
    var all: [SisypheEngine.Event] = []
    var t = 0.0
    while t < seconds {
        control?(&e)
        e.tick(dt: step)
        all += e.drainEvents()
        t += step
    }
    return all
}

func fresh(aspect: Double = 1.4, seed: UInt64 = 7) -> SisypheEngine {
    var e = SisypheEngine(seed: seed)
    e.configure(aspect: aspect, lead: 0.03, trail: 0.03)
    return e
}

// MARK: Géométrie
for aspect in [1.0, 1.25, 1.33, 1.4, 1.78, 2.16, 3.0] {
    var e = SisypheEngine()
    e.configure(aspect: aspect, lead: 0.07, trail: 0.07)
    check(e.heroFloor - e.heroHalf >= 0.07 - 1e-9, "aspect \(aspect) : Sisyphe couché reste dans l'écran")
    check(e.floorX < SisypheEngine.hinge - e.radius * 0.4, "aspect \(aspect) : le départ est sur la moitié à plat")
    check(e.topX > SisypheEngine.hinge + e.radius * 0.4 && e.topX + e.radius <= 1, "aspect \(aspect) : le sommet est sur la colline, dans l'écran")
    check(e.topX - SisypheEngine.hinge > 0.2, "aspect \(aspect) : la colline est assez longue (\(e.topX - SisypheEngine.hinge))")
    check(e.slope(at: e.floorX) == 0, "aspect \(aspect) : pas de pente au départ")
}

// MARK: À plat, il arrive au sommet
do {
    var e = fresh()
    let expected = (e.topX - e.floorX) / SisypheEngine.walkSpeed(level: 0)
    var reached: Double?
    var t = 0.0
    while t < 30 && reached == nil {
        e.tick(dt: dt)
        t += dt
        if e.drainEvents().contains(.summit) { reached = t }
    }
    check(reached != nil, "à plat : il atteint le sommet")
    check(abs((reached ?? 0) - expected) < 0.6, "à plat : en \(reached ?? 0) s (attendu \(expected))")
    check(e.mode == .over && e.hero == .cheering, "au sommet : il a gagné, il lève les bras")
    check(e.falls == 0, "au sommet sans chute : aucune chute comptée")
    run(&e, seconds: 5)
    check(e.rockX > 1 + e.radius, "au sommet : le rocher sort de l'écran")
    check(e.mode == .over, "après le sommet : rien ne bouge tant qu'on ne repart pas")
    e.restart()
    check(e.mode == .playing && e.hero == .pushing, "on repart : il pousse de nouveau")
    check(abs(e.rockX - e.floorX) < 1e-9 && e.rockV == 0, "on repart : le rocher est revenu en bas")
    check(e.drainEvents().isEmpty, "on repart : sans bruit")
    let events = run(&e, seconds: 30)
    check(events.contains(.summit), "on repart : et il remonte jusqu'en haut")
}

// MARK: On plie quand il est haut : il retombe
do {
    var e = fresh()
    var folded = false
    var events: [SisypheEngine.Event] = []
    var t = 0.0
    // Jusqu'à ce qu'il se soit relevé et qu'il pousse de nouveau.
    while t < 30 && !(folded && e.hero == .pushing && e.falls == 1) {
        if !folded && e.rockHeight >= 0.8 { folded = true; e.setTilt(45) }
        if folded && e.hero == .dazed { e.setTilt(0) }
        e.tick(dt: dt)
        events += e.drainEvents()
        t += dt
    }
    check(folded, "il monte jusqu'à 80 %")
    check(events.contains(.knocked), "plié à 45° : il est renversé")
    check(events.contains(.rollback), "le rocher repart en arrière avant de le renverser")
    check(events.contains { if case .bump = $0 { return true }; return false }, "le rocher tape en bas")
    check(e.falls == 1 && e.level == 1, "une chute comptée, il devient plus fort")
    check(e.hero == .pushing && e.mode == .playing, "il s'est relevé et repousse (au bout de \(t) s)")
    check(e.rockHeight < 0.15, "il repart d'en bas, après un petit rebond du rocher (\(e.rockHeight))")
}

// MARK: Toujours plié : il n'arrive jamais à monter
do {
    var e = fresh()
    e.setTilt(60)
    let events = run(&e, seconds: 40)
    check(e.mode == .playing, "toujours plié à 60° : jamais de sommet")
    check(e.rockX < SisypheEngine.hinge + e.radius, "toujours plié : il reste au pied de la colline (\(e.rockX))")
    check(!events.contains(.summit), "toujours plié : pas de sommet")
}

// MARK: Une pente douce le ralentit sans l'arrêter
do {
    var e = fresh()
    e.setTilt(degrees(forSlope: SisypheEngine.grip(level: 0) * 0.6))
    var reached: Double?
    var t = 0.0
    while t < 60 && reached == nil {
        e.tick(dt: dt)
        t += dt
        if e.drainEvents().contains(.summit) { reached = t }
    }
    let flat = (e.topX - e.floorX) / SisypheEngine.walkSpeed(level: 0)
    check(reached != nil, "pente douce : il arrive quand même au sommet")
    check((reached ?? 0) > flat * 1.1, "pente douce : mais plus lentement (\(reached ?? 0) s contre \(flat) s)")
    check(e.falls == 0, "pente douce : aucune chute")
}

// MARK: Second souffle : une pente juste au-dessus de sa limite ne suffit pas longtemps
do {
    var e = fresh()
    let events = run(&e, seconds: 60) { g in
        g.setTilt(g.rockHeight > 0.45 ? degrees(forSlope: SisypheEngine.grip(level: 0) * 1.08) : 0)
    }
    check(events.contains(.summit) && e.falls == 0, "freiner à peine : il s'arc-boute et finit par passer")
}
do {
    var e = fresh()
    var seen = false
    let events = run(&e, seconds: 12) { g in
        if g.rockHeight > 0.6 { seen = true }
        g.setTilt(seen ? degrees(forSlope: SisypheEngine.grip(level: 0) * 2.2) : 0)
    }
    check(events.contains(.knocked), "plier franchement : il tombe")
}

// MARK: Déplier tout de suite : le rocher s'arrête à mi-pente, et il repart de là
do {
    var e = fresh()
    var stage = 0
    var restHeight = 0.0
    var t = 0.0
    while t < 40 && stage < 3 {
        if stage == 0 && e.rockHeight >= 0.9 { stage = 1; e.setTilt(50) }
        // Renversé : on déplie aussitôt, le rocher n'a pas encore pris de vitesse.
        if stage == 1 && e.hero == .tumbling { stage = 2; e.setTilt(0) }
        if stage == 2 && e.hero == .pushing { stage = 3 }
        e.tick(dt: dt)
        t += dt
        for ev in e.drainEvents() {
            if case .landed(let h) = ev { restHeight = h }
        }
    }
    check(restHeight > 0.5 && restHeight < 0.9, "déplié aussitôt : le rocher s'arrête à mi-pente (\(restHeight))")
    check(stage == 3 && e.rockHeight > 0.5, "il se relève et repart de là où le rocher s'est arrêté (\(e.rockHeight))")
    check(e.falls == 1, "une seule chute comptée")
    // On replie pendant qu'il est par terre : le rocher lui retombe dessus et finit sa descente.
    var again = fresh()
    var step = 0
    var lowest = 1.0
    t = 0
    while t < 40 && step < 4 {
        if step == 0 && again.rockHeight >= 0.9 { step = 1; again.setTilt(50) }
        if step == 1 && again.hero == .tumbling { step = 2; again.setTilt(0) }
        if step == 2 && again.hero == .dazed { step = 3; again.setTilt(50) }
        again.tick(dt: dt)
        t += dt
        for ev in again.drainEvents() {
            if case .landed(let h) = ev, step == 3 { lowest = h; if h < 0.15 { step = 4 } }
        }
    }
    check(step == 4, "replié pendant qu'il est par terre : le rocher finit sa descente (\(lowest))")
    check(again.falls == 1, "c'est toujours la même chute")
}

// MARK: Plier tôt le fait tomber plus souvent
do {
    func falls(foldAt height: Double, seconds: Double) -> Int {
        var e = fresh(seed: 3)
        var folded = false
        run(&e, seconds: seconds) { g in
            if g.hero == .pushing && !folded && g.rockHeight >= height { folded = true; g.setTilt(70) }
            if folded && g.hero == .dazed { folded = false; g.setTilt(0) }
        }
        return e.falls
    }
    let low = falls(foldAt: 0.45, seconds: 60)
    let high = falls(foldAt: 0.85, seconds: 60)
    check(low > high && high >= 2, "plier tôt : plus de chutes (\(low) contre \(high))")
}

// MARK: Il progresse : de plus en plus dur à arrêter, et il finit toujours par passer
do {
    var last = 0.0
    var growing = true
    for level in 0...200 {
        let w = SisypheEngine.walkSpeed(level: level)
        if w < last - 1e-12 { growing = false }
        last = w
    }
    check(growing && last.isFinite && last < 50, "sa vitesse ne baisse jamais et reste bornée (\(last))")
    check(SisypheEngine.walkSpeed(level: 30) > 4 * SisypheEngine.walkSpeed(level: 0), "à la 30e chute, il va plus de 4 fois plus vite")
    check(SisypheEngine.grip(level: 100) * (1 + SisypheEngine.windMax) < 0.9, "plié à 90°, la pente reste plus forte que lui")

    // Un joueur parfait, qui plie à fond d'un seul coup dès la mi-colline.
    var earliest = Int.max
    var latest = 0
    for seed in 1...12 {
        var e = fresh(seed: UInt64(seed))
        var folded = false
        run(&e, seconds: 600) { g in
            if g.hero == .pushing && !folded && g.rockHeight >= 0.5 { folded = true; g.setTilt(90) }
            if folded && g.hero == .dazed { folded = false; g.setTilt(0) }
        }
        check(e.mode == .over, "graine \(seed) : même contre un joueur parfait, il finit par arriver en haut (\(e.falls) chutes)")
        earliest = min(earliest, e.falls)
        latest = max(latest, e.falls)
    }
    check(earliest >= 25, "plier à fond dès la mi-colline marche pendant au moins 25 chutes (\(earliest))")
    check(latest <= 70, "et plus du tout après 70 (\(latest))")
}

// MARK: Le coup de rein
do {
    var sprints = 0
    var early = 0
    for seed in 1...20 {
        var e = fresh(seed: UInt64(seed))
        var folded = false
        var t = 0.0
        while t < 120 {
            if e.hero == .pushing && !folded && e.rockHeight >= 0.92 { folded = true; e.setTilt(90) }
            if folded && e.hero == .dazed { folded = false; e.setTilt(0) }
            e.tick(dt: dt)
            t += dt
            for ev in e.drainEvents() where ev == .sprint {
                sprints += 1
                if e.level < 2 { early += 1 }
            }
        }
    }
    check(sprints > 10, "il lui arrive d'accélérer d'un coup (\(sprints) fois)")
    check(early == 0, "jamais pendant les deux premières montées")
}

// MARK: Même graine, même partie
do {
    func play(seed: UInt64) -> (Int, Double, Double) {
        var e = fresh(seed: seed)
        var folded = false
        run(&e, seconds: 90) { g in
            if g.hero == .pushing && !folded && g.rockHeight >= 0.8 { folded = true; g.setTilt(60) }
            if folded && g.hero == .dazed { folded = false; g.setTilt(0) }
        }
        return (e.falls, e.rockX, e.rockAngle)
    }
    let a = play(seed: 11), b = play(seed: 11)
    check(a.0 == b.0 && a.1 == b.1 && a.2 == b.2, "même graine, mêmes gestes : même partie")
}

// MARK: Rien ne sort des bornes, quelle que soit la cadence
do {
    var ok = true
    var reason = ""
    for step in [1.0 / 120, 1.0 / 60, 1.0 / 30, 0.1] {
        for seed in 1...6 {
            var e = fresh(aspect: seed % 2 == 0 ? 2.16 : 1.33, seed: UInt64(seed))
            var t = 0.0
            var k = 0
            while t < 60 {
                // Une charnière agitée dans tous les sens.
                k += 1
                let wobble = 45 + 45 * sin(t * (0.7 + Double(seed) * 0.31)) * cos(t * 0.23)
                e.setTilt(k % 97 == 0 ? .nan : wobble)
                e.tick(dt: step)
                _ = e.drainEvents()
                t += step
                let values = [e.rockX, e.rockV, e.heroX, e.rockAngle, e.heroSpin, e.strain, e.walkCycle]
                if values.contains(where: { !$0.isFinite }) { ok = false; reason = "valeur non finie" }
                if e.mode != .over && (e.rockX < e.floorX - 1e-9 || e.rockX > e.topX + 0.05) { ok = false; reason = "rocher hors du chemin \(e.rockX)" }
                if e.heroX < e.heroFloor - 1e-9 { ok = false; reason = "Sisyphe hors de l'écran \(e.heroX)" }
                if e.hero != .cheering && e.heroX > e.rockX - e.radius + 1e-9 { ok = false; reason = "Sisyphe dans le rocher" }
                if e.strain < -1e-9 || e.strain > 1 + 1e-9 { ok = false; reason = "effort hors bornes" }
                // Arrivé en haut, on repart, comme dans le jeu.
                if e.mode == .over && e.rockX > 1.5 { e.restart() }
            }
        }
    }
    check(ok, "charnière agitée, de 10 à 120 images par seconde : tout reste dans les bornes \(reason)")
}

// MARK: Changer de taille d'écran en pleine partie
do {
    var e = fresh(aspect: 2.16)
    run(&e, seconds: 3)
    e.configure(aspect: 1.3, lead: 0.05, trail: 0.05)
    check(e.rockX >= e.floorX && e.rockX <= e.topX, "nouvelle taille d'écran : le rocher reste sur le chemin")
    check(abs(e.heroX - (e.rockX - e.radius - e.pushGap)) < 1e-9, "nouvelle taille d'écran : Sisyphe reste derrière le rocher")
    let events = run(&e, seconds: 30)
    check(events.contains(.summit), "nouvelle taille d'écran : il continue jusqu'en haut")
}

print(failures == 0 ? "\nTout est bon." : "\n\(failures) échec(s).")
exit(failures == 0 ? 0 : 1)

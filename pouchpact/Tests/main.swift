import Foundation

// Les essais du cœur de PouchPact : se compilent avec Shared/Pact.swift, sans Xcode.
//   swiftc -o essais Shared/Pact.swift Tests/main.swift && ./essais
// Une journée se rejoue à la main : tout calcul reçoit l'heure et le calendrier.

var failures = 0, checks = 0

func check(_ ok: Bool, _ what: String, file: String = #file, line: Int = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("ÉCHEC  \(what)  (ligne \(line))")
    }
}

func near(_ a: Double, _ b: Double, _ what: String, tolerance: Double = 0.0001, line: Int = #line) {
    check(abs(a - b) <= tolerance, "\(what) : \(a) au lieu de \(b)", line: line)
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Chicago")!

func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// Un pacte qui commence le 4 janvier 2027 à 8 h : 8 sachets par jour, boîte de 15 à 6 $ (0,40 $ le sachet, 3,20 $ par jour).
func pact(_ mode: QuitMode = .coldTurkey) -> PactState {
    var s = PactState()
    s.pouchesPerDay = 8
    s.canPrice = 6
    s.pouchesPerCan = 15
    s.goalName = "Weekend trip"
    s.goalAmount = 320
    s.mode = mode
    s.weekly = PactState.suggestedPlan(for: 8)
    s.begin(at(2027, 1, 4, 8))
    return s
}

// MARK: L'argent

do {
    let s = pact()
    near(s.pricePerPouch, 0.40, "prix d'un sachet")
    near(s.dailySpend, 3.20, "dépense par jour")
    near(s.yearlySpend, 1168, "dépense par an")
    near(s.saved(at(2027, 1, 4, 8)), 0, "rien au départ")
    near(s.saved(at(2027, 1, 5, 8)), 3.20, "un jour sans sachet")
    near(s.saved(at(2027, 1, 4, 20)), 1.60, "une demi-journée")
    check(s.saved(at(2027, 1, 4, 8, 1)) > s.saved(at(2027, 1, 4, 8)), "l'argent monte d'une minute à l'autre")
    near(s.saved(at(2027, 1, 3)), 0, "jamais négatif avant le départ")
    check(s.avoided(at(2027, 1, 5, 8)) == 8, "8 sachets évités en un jour")
    near(s.goalProgress(at(2027, 1, 14, 8)), 0.1, "jauge à 10 % après 10 jours")
    near(s.goalProgress(at(2028, 1, 14, 8)), 1, "la jauge s'arrête à 100 %")
}

// Un écart retire le prix des sachets pris, jamais le reste.
do {
    var s = pact()
    s.log(1, at(2027, 1, 6, 21))
    near(s.saved(at(2027, 1, 7, 8)), 3 * 3.20 - 0.40, "un écart coûte un sachet")
    s.log(3, at(2027, 1, 7, 9))
    near(s.saved(at(2027, 1, 8, 8)), 4 * 3.20 - 4 * 0.40, "deux écarts, quatre sachets")
    check(s.totalUsed == 4, "quatre sachets déclarés")
    check(s.avoided(at(2027, 1, 8, 8)) == 28, "28 sachets évités sur 32")
    // Plus de sachets que l'habitude : l'argent reste à zéro, pas en dessous.
    var heavy = pact()
    heavy.log(40, at(2027, 1, 4, 9))
    near(heavy.saved(at(2027, 1, 5, 8)), 0, "jamais sous zéro")
}

// MARK: Les billets et les pièces du porte-monnaie

do {
    // La monnaie : le moins de billets et de pièces possible.
    check(Purse(cents: 3842, top: 20) == Purse(bills: [20, 10, 5], coins: [100, 100, 100, 25, 10, 5, 1, 1]), "38,42 $ en billets de 20 au plus")
    check(Purse(cents: 3842, top: 5).bills == Array(repeating: 5, count: 7), "38,42 $ en billets de 5")
    check(Purse(cents: 0, top: 20) == Purse() && Purse(cents: -5, top: 20).count == 0, "rien, ou moins que rien")
    check(Purse(cents: 99, top: 20).coins == [25, 25, 25, 10, 10, 1, 1, 1, 1], "99 cents : neuf pièces")
    check(Purse(cents: 40_000, top: 20) == Purse(bills: Array(repeating: 20, count: 20)), "400 $ : vingt billets de 20")
    for c in stride(from: 0, through: 90_000, by: 137) {
        for top in [5, 10, 20, 50, 100] {
            let p = Purse(cents: c, top: top)
            check(p.cents == c, "la monnaie de \(c) cents vaut \(c) cents")
            check(p.coins.count <= 13 && p.bills.allSatisfy { $0 <= top }, "peu de pièces, pas de billet trop gros")
            check(p.bills == p.bills.sorted(by: >) && p.coins == p.coins.sorted(by: >), "du plus gros au plus petit")
        }
    }
    check([20.0, 150, 400, 500, 900, 2500].map { Purse.topBill(for: $0) } == [5, 5, 20, 20, 50, 100], "le plus gros billet suit l'objectif")
    for goal in stride(from: 20.0, through: 5000, by: 35) {
        var s = PactState()
        s.goalAmount = goal
        check(s.billsToGoal >= 4 && s.billsToGoal <= 50, "objectif de \(goal) $ : \(s.billsToGoal) billets pour le remplir")
    }

    var s = pact()                       // 3,20 $ par jour, objectif 320 $ : des billets de 10
    check(s.topBill == 10 && s.billsToGoal == 32, "objectif de 320 $ : 32 billets de 10")
    check(s.purse(at(2027, 1, 4, 8)) == Purse(), "porte-monnaie vide au départ")
    check(s.purse(at(2027, 1, 4, 11)).coins == [25, 10, 5], "40 cents après trois heures")
    check(s.purse(at(2027, 1, 7, 11)) == Purse(bills: [10]), "un billet de 10 après trois jours et trois heures")
    check(s.purse(at(2027, 1, 14, 8)) == Purse(bills: [10, 10, 10], coins: [100, 100]), "32 $ après dix jours")
    let full = s.purse(at(2028, 1, 14, 8))
    check(full == Purse(bills: Array(repeating: 10, count: 32)), "plein : 32 billets de 10, pas un de plus")
    // Un écart retire le prix d'un sachet, pas le reste.
    s.log(1, at(2027, 1, 14, 8))
    let after = s.purse(at(2027, 1, 14, 8))
    check(after == Purse(bills: [10, 10, 10], coins: [100, 25, 25, 10]), "un écart coûte 40 cents : \(after)")
    // L'objectif atteint, le suivant repart d'un sachet vide ; l'argent reste compté.
    let done = at(2027, 4, 20, 8)
    check(s.goalProgress(done) >= 1, "objectif atteint")
    let total = s.saved(done)
    s.nextGoal("New phone", 900, done)
    near(s.saved(done), total, "l'argent mis de côté ne bouge pas")
    near(s.goalSaved(done), total - 320, "la jauge repart du surplus")
    check(s.goalName == "New phone" && s.purse(done).cents < 2000, "nouveau porte-monnaie presque vide")
    // Changer d'objectif en route ne remet rien à zéro.
    var early = pact()
    early.nextGoal("Sneakers", 160, at(2027, 1, 14, 8))
    near(early.goalProgress(at(2027, 1, 14, 8)), 0.2, "objectif changé en route : la jauge garde l'argent")
}

// MARK: Les pièces qui tombent dans le porte-monnaie

do {
    func world(_ coins: [Coin]) -> CoinWorld {
        let w = CoinWorld()
        w.left = 40.5; w.right = 361.5; w.top = 96; w.bottom = 370.5
        w.corner = 99; w.flareTop = 50; w.flareHeight = 330; w.unit = 0.86
        w.stack(coins)
        return w
    }
    func inside(_ w: CoinWorld, _ what: String) {
        var out = 0.0, overlap = 0.0
        let mid = (w.left + w.right) / 2
        for (i, b) in w.bodies.enumerated() {
            let hw = w.half(b.pos.y)
            out = max(out, mid - hw - (b.pos.x - b.R), b.pos.x + b.R - mid - hw, b.pos.y + b.R - w.bottom, w.top - (b.pos.y - b.R))
            // Les coins ronds du bas.
            if b.pos.y > w.bottom - w.corner, abs(b.pos.x - mid) > (w.right - w.left) / 2 - w.corner {
                let c = Vec(b.pos.x < mid ? w.left + w.corner : w.right - w.corner, w.bottom - w.corner)
                out = max(out, (b.pos - c).length + b.R - w.corner)
            }
            for c in w.bodies[(i + 1)...] { overlap = max(overlap, b.R + c.R - (b.pos - c.pos).length) }
        }
        check(out < 0.6, "\(what) : aucune pièce ne sort du porte-monnaie (\(out))")
        check(overlap < 1.5, "\(what) : les pièces ne se chevauchent pas (\(overlap))")
    }
    // Le plus de pièces possible : 4 dollars, 3 de 25, 2 de 10 et 4 de 1.
    let change = Purse(cents: 499, top: 5).coins.compactMap(Coin.init(rawValue:))
    check(change.count == 13, "treize pièces au plus")
    let w = world(change)
    check(Set(w.bodies.map(\.id)).count == 13, "une pièce par numéro")
    w.settle()
    check(w.asleep, "les pièces se posent et s'endorment")
    inside(w, "pièces posées")
    check((w.bodies.map { $0.pos.y - $0.R }.min() ?? 0) > w.bottom - 110, "les pièces restent au fond")
    near(w.half(w.bottom), (w.right - w.left) / 2, "en bas, toute la largeur")
    check(w.half(w.flareTop) < w.half(w.bottom) - 30, "en haut, le porte-monnaie est plus étroit")
    // Une secousse : tout retombe de haut et finit par se poser.
    for i in w.bodies.indices {
        w.bodies[i].pos = Vec(w.left + 70 + Double((i * 73) % 180), w.top + 30 + Double((i * 37) % 120))
        w.bodies[i].vel = Vec(Double((i * 91) % 200) - 100, 0)
    }
    w.wake()
    var steps = 0
    while !w.asleep && steps < 3000 { w.step(1.0 / 60); steps += 1 }
    check(w.asleep, "après une secousse, le tas s'endort (\(steps) pas)")
    inside(w, "après la secousse")
    check(w.bodies.allSatisfy { $0.vel == .zero && $0.spin == 0 }, "endormi : plus rien ne bouge")
    // Le doigt pousse une pièce sans la sortir.
    let one = world([.dollar])
    one.settle()
    let rest = one.bodies[0].pos
    check(abs(rest.y - (one.bottom - 19.5 * 0.86)) < 1.5, "une pièce seule repose au fond (\(rest.y))")
    one.finger = Vec(rest.x - 24, rest.y)
    one.wake()
    for _ in 0..<30 { one.step(1.0 / 60) }
    check(one.bodies[0].pos.x > rest.x + 8, "le doigt pousse la pièce")
    one.finger = nil
    for _ in 0..<900 where !one.asleep { one.step(1.0 / 60) }
    check(one.asleep, "la pièce poussée se rendort")
    inside(one, "pièce poussée")
    // Un pas de zéro seconde, ou un porte-monnaie vide, ne cassent rien.
    let empty = world([])
    empty.step(1.0 / 60); empty.step(0); empty.settle()
    check(empty.bodies.isEmpty && empty.asleep, "porte-monnaie vide")
}

// MARK: La scène : la liasse, la fermeture éclair, ce qui entre et ce qui sort

do {
    let box = Box(x: 31, y: 50, w: 340, h: 330)
    func scene(_ cents: Int, full: Int = 20) -> PurseScene {
        let s = PurseScene()
        s.fullCount = full
        s.layout(box)
        s.set(Purse(cents: cents, top: 20), animated: false)
        return s
    }
    /// Fait tourner la scène jusqu'au repos ; rend ce qu'on a vu en route.
    func run(_ s: PurseScene, limit: Int = 1500) -> (steps: Int, widest: Double, tokens: Int, events: [PurseScene.Event]) {
        var steps = 0, widest = 0.0, tokens = 0, events: [PurseScene.Event] = []
        while s.busy && steps < limit {
            s.step(1.0 / 60)
            steps += 1
            widest = max(widest, s.opening)
            tokens = max(tokens, s.tokens().count)
            events += s.events
            s.events = []
            check(s.rows().count % 16 == 0, "seize nombres par billet ou pièce")
        }
        return (steps, widest, tokens, events)
    }
    /// Les quatre coins de chaque billet restent dans le porte-monnaie.
    func notesInside(_ s: PurseScene, _ what: String) {
        let w = s.world, mid = (w.left + w.right) / 2
        var out = 0.0
        for n in s.notes {
            for (sx, sy) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
                let a = n.angle.value, lx = sx * Note.half * s.unit, ly = sy * Note.halfHeight * s.unit
                let p = Vec(n.x.value + lx * cos(a) - ly * sin(a), n.y.value + lx * sin(a) + ly * cos(a))
                out = max(out, abs(p.x - mid) - w.half(p.y), p.y - w.bottom)
                if p.y > w.bottom - w.corner, abs(p.x - mid) > (w.right - w.left) / 2 - w.corner {
                    let c = Vec(p.x < mid ? w.left + w.corner : w.right - w.corner, w.bottom - w.corner)
                    out = max(out, (p - c).length - w.corner)
                }
            }
        }
        check(out < 4, "\(what) : les billets restent dans le porte-monnaie (\(out))")
    }

    let s = scene(18_743)                 // 187,43 $ : 9 billets de 20, un de 5, 2 dollars, 25, 10, 5 et 3 cents
    check(s.notes.count == 10 && s.world.bodies.count == 8, "posé d'un coup : 10 billets, 8 pièces")
    check(!s.busy && s.opening == 0 && s.tokens().isEmpty, "au repos, fermeture close")
    check(s.rows().count == 18 * 16, "18 rangées pour le shader")
    notesInside(s, "liasse de départ")
    check(abs(s.gapX - (box.x + 200)) < 8 && s.gapHalf * 2 > Note.half * 2 * s.unit + 20, "un billet passe par l'ouverture")
    check(s.lip().count == 29 && s.yawn(s.gapX) == 0, "fermée, la fermeture ne bâille pas")

    // Un billet de 20 de plus : la fermeture s'ouvre, il glisse dedans, elle se referme.
    s.set(Purse(cents: 20_743, top: 20), animated: true)
    check(s.busy, "un billet arrive")
    var r = run(s)
    check(r.steps < 1500 && !s.busy, "la scène retrouve le repos (\(r.steps) pas)")
    check(r.widest > 0.95 && s.opening == 0, "la fermeture s'est ouverte en grand, puis refermée")
    check(r.tokens >= 1 && s.tokens().isEmpty, "le billet a dépassé de la fermeture, puis plus rien")
    check(r.events.filter { $0 == .bill }.count == 1 && s.notes.count == 11, "un billet de plus")
    check(s.notes.allSatisfy { $0.settled }, "tous les billets sont rangés")
    notesInside(s, "après le billet")

    // Un cent de plus : une pièce tombe.
    s.set(Purse(cents: 20_744, top: 20), animated: true)
    r = run(s)
    check(r.events == [.coin] && s.world.bodies.count == 9 && !s.busy, "une pièce d'un cent est tombée")
    check(s.world.bodies.allSatisfy { !$0.entering && $0.pos.y - $0.R >= s.world.top - 0.6 }, "elle est passée sous la fermeture")

    // Un écart : 37 cents ressortent (207,44 → 207,07 : un 25, un 10 et deux 1 en moins).
    s.set(Purse(cents: 20_707, top: 20), animated: true)
    r = run(s)
    check(r.events.filter { $0 == .out }.count == 4 && r.events.count == 4, "quatre pièces sont sorties : \(r.events)")
    check(s.world.bodies.map { $0.coin.rawValue }.sorted() == [1, 1, 5, 100, 100] && s.leavers.isEmpty, "il reste la bonne monnaie")
    check(r.widest > 0.95 && s.opening == 0 && !s.busy, "la fermeture s'est rouverte, puis refermée")

    // De la monnaie qui devient un billet : 4,99 $ puis un cent.
    let small = scene(499)
    check(small.notes.isEmpty && small.world.bodies.count == 13, "4,99 $ : treize pièces")
    small.set(Purse(cents: 500, top: 20), animated: true)
    r = run(small)
    check(small.notes.map(\.value) == [5] && small.world.bodies.isEmpty && !small.busy, "les pièces fondent, un billet de 5 entre")
    check(r.events == [.bill] && small.leavers.isEmpty, "la monnaie changée ne ressort pas : \(r.events)")
    // Quatre cents puis un cinquième : un nickel tombe, les cents fondent sur place.
    let cents = scene(4)
    cents.set(Purse(cents: 5, top: 20), animated: true)
    cents.step(1.0 / 60)
    check(cents.leavers.count == 4 && cents.leavers.allSatisfy(\.melt) && cents.tokens().isEmpty, "les quatre cents fondent tout de suite, à l'intérieur")
    r = run(cents)
    check(cents.world.bodies.map { $0.coin.rawValue } == [5] && r.events == [.coin] && !cents.busy, "un nickel à la place de cinq cents")

    // Trop de changements d'un coup (retour après des jours) : tout est posé sans défilé.
    s.set(Purse(cents: 80_000, top: 20), animated: true)
    check(s.notes.count == 40 && s.world.bodies.isEmpty && !s.busy, "800 $ posés d'un coup")
    let fullPurse = scene(40_000)
    check(fullPurse.notes.count == 20 && !fullPurse.busy, "400 $ : vingt billets")
    notesInside(fullPurse, "porte-monnaie plein")
    let tops = fullPurse.notes.map { $0.y.value - Note.halfHeight * fullPurse.unit }
    check((tops.min() ?? 0) > box.y + 70, "la liasse pleine reste sous la fermeture éclair (\(tops.min() ?? 0))")
    // Un objectif à 50 billets : la liasse se serre.
    let tight = scene(250_000 / 2, full: 50)
    notesInside(tight, "liasse serrée")
    // Le même billet a toujours la même place ; l'écran qui change de taille garde tout dedans.
    let a = s.seat(rank: 3, id: 7), b = s.seat(rank: 3, id: 7)
    check(a.pos == b.pos && a.angle == b.angle, "une place stable")
    s.layout(Box(x: 20, y: 40, w: 300, h: 290))
    notesInside(s, "écran plus petit")
    check(s.unit < 0.80 && s.unit >= 0.6, "l'échelle suit le porte-monnaie")
    for k in 0..<200 { let c = PurseScene.chance(k, k % 5); check(c >= 0 && c < 1, "le hasard reste entre 0 et 1") }
    // Rien à afficher : rien ne casse.
    let none = PurseScene()
    none.set(Purse(cents: 12_345, top: 20), animated: true)
    none.step(1.0 / 60)
    none.layout(box)
    check(none.notes.count == 6, "contenu posé avant la mise en page")
    notesInside(none, "mise en page après coup")
}

// MARK: Les séries en arrêt net

do {
    var s = pact()
    near(s.pouchFreeSeconds(at(2027, 1, 6, 8)), 2 * 86_400, "deux jours sans sachet")
    check(s.onPlanStreak(at(2027, 1, 6, 8), cal) == 3, "trois jours au calendrier, aujourd'hui compris")
    s.log(1, at(2027, 1, 6, 21))
    near(s.pouchFreeSeconds(at(2027, 1, 6, 22)), 3600, "la série repart de l'écart")
    check(s.onPlanStreak(at(2027, 1, 6, 22), cal) == 0, "le jour de l'écart ne compte pas")
    check(s.onPlanStreak(at(2027, 1, 8, 10), cal) == 2, "la série reprend le lendemain")
    near(s.bestPouchFreeSeconds(at(2027, 1, 7, 8)), 2 * 86_400 + 13 * 3600, "le record reste celui d'avant l'écart")
    near(s.bestPouchFreeSeconds(at(2027, 1, 12, 21)), 6 * 86_400, "le record suit la série en cours")
    check(s.daysOnPlan(at(2027, 1, 8, 10), cal) == 4, "l'historique garde les jours tenus")
    let h = s.history(at(2027, 1, 8, 10), days: 14, cal)
    check(h.count == 5, "cinq jours d'historique")
    check(h.first?.day == at(2027, 1, 8) && h.last?.day == at(2027, 1, 4), "du plus récent au départ")
    check(h[2].used == 1 && !h[2].onPlan, "le 6 janvier porte l'écart")
    check(s.undoLast(at(2027, 1, 6, 21, 5)) && s.events.isEmpty, "un toucher de trop s'annule")
    s.log(1, at(2027, 1, 9, 10))
    check(!s.undoLast(at(2027, 1, 9, 10, 11)) && s.events.count == 1, "plus d'annulation après 10 minutes")
}

// MARK: Le plan de réduction

do {
    check(PactState.suggestedPlan(for: 8) == [6, 4, 2, 1], "plan pour 8 par jour")
    check(PactState.suggestedPlan(for: 15) == [11, 8, 4, 2], "plan pour 15 par jour")
    check(PactState.suggestedPlan(for: 20) == [15, 10, 5, 2], "plan pour 20 par jour")
    check(PactState.suggestedPlan(for: 2) == [1, 1, 1, 0], "plan pour 2 par jour")
    check(PactState.suggestedPlan(for: 1) == [1, 1, 0, 0], "plan pour 1 par jour")
    for n in 0...60 {
        let w = PactState.suggestedPlan(for: n)
        check(w.count == 4, "4 semaines pour \(n)")
        check(zip(w, w.dropFirst()).allSatisfy { $0 >= $1 }, "jamais une semaine plus haute pour \(n)")
        check(w.allSatisfy { $0 >= 0 && $0 <= max(1, n) }, "limites entre 0 et le départ pour \(n)")
        if n >= 2 { check(w[0] < n, "la première semaine baisse déjà pour \(n)") }
    }
}

do {
    var s = pact(.taper)
    check(s.weekly == [6, 4, 2, 1], "le plan proposé est gardé")
    check(s.limit(on: at(2027, 1, 4, 9), cal) == 6, "semaine 1 : 6")
    check(s.limit(on: at(2027, 1, 10, 23), cal) == 6, "7e jour : encore la semaine 1")
    check(s.limit(on: at(2027, 1, 11, 0, 1), cal) == 4, "8e jour : semaine 2")
    check(s.limit(on: at(2027, 1, 18, 12), cal) == 2, "semaine 3 : 2")
    check(s.limit(on: at(2027, 1, 25, 12), cal) == 1, "semaine 4 : 1")
    check(s.limit(on: at(2027, 2, 1, 12), cal) == 0, "après le plan : 0")
    check(s.planWeek(at(2027, 1, 4, 9), cal) == 0 && s.planWeek(at(2027, 1, 31, 9), cal) == 3, "semaines 1 et 4")
    check(s.planWeek(at(2027, 2, 1, 9), cal) == nil, "plus de semaine après le plan")
    check(s.quitDay(cal) == at(2027, 2, 1), "le jour sans sachet : 1er février")

    // Une journée dans le plan, une journée au-dessus.
    for h in [9, 11, 13, 15, 17, 19] { s.log(1, at(2027, 1, 4, h)) }
    check(s.used(on: at(2027, 1, 4, 23), cal) == 6, "6 sachets le premier jour")
    check(s.onPlanStreak(at(2027, 1, 4, 23), cal) == 1, "6 sur 6 : dans le plan")
    s.log(1, at(2027, 1, 4, 22))
    check(s.onPlanStreak(at(2027, 1, 4, 23), cal) == 0, "7 sur 6 : au-dessus")
    check(s.onPlanStreak(at(2027, 1, 5, 7), cal) == 1, "le lendemain repart")
    near(s.saved(at(2027, 1, 5, 8)), 3.20 - 7 * 0.40, "l'argent suit les sachets déclarés")

    // Modifier le plan.
    s.setWeek(1, 5)
    check(s.weekly == [6, 5, 2, 1], "semaine 2 passée à 5")
    s.setWeek(2, 6)
    check(s.weekly == [6, 6, 6, 1], "une semaine relevée relève celles d'avant")
    s.setWeek(0, 3)
    check(s.weekly == [3, 3, 3, 1], "une semaine baissée baisse celles d'après")
    s.setWeek(3, 99)
    check(s.weekly == [8, 8, 8, 8], "jamais plus que la consommation de départ")
    s.setWeek(0, -4)
    check(s.weekly == [0, 0, 0, 0], "jamais sous zéro")
}

// Changer le plan ne réécrit pas les jours passés.
do {
    var s = pact(.taper)
    for h in [9, 11, 13, 15, 17, 19] { s.log(1, at(2027, 1, 4, h)) }
    let later = at(2027, 1, 6, 10)
    check(s.history(later, days: 14, cal).last?.onPlan == true, "le premier jour est dans le plan")
    s.freezePast(later, cal)
    s.setWeek(0, 3)
    check(s.limit(on: at(2027, 1, 4, 12), cal) == 6, "le premier jour garde sa limite de 6")
    check(s.limit(on: at(2027, 1, 5, 12), cal) == 6, "hier aussi")
    check(s.limit(on: later, cal) == 3, "aujourd'hui suit le nouveau plan")
    check(s.onPlanStreak(later, cal) == 3, "la série tient toujours")

    // Passer à l'arrêt net : les jours de réduction restent tenus.
    s.setMode(.coldTurkey, later, cal)
    check(s.limit(on: later, cal) == 0, "arrêt net : plus de limite")
    check(s.history(later, days: 14, cal).last?.onPlan == true, "le premier jour reste dans le plan")
    // Revenir à la réduction : le plan repart d'aujourd'hui.
    s.setMode(.taper, at(2027, 1, 20, 10), cal)
    check(s.planWeek(at(2027, 1, 20, 12), cal) == 0, "le plan repart en semaine 1")
    check(s.limit(on: at(2027, 1, 12, 12), cal) == 0, "les jours d'arrêt net restent à 0")
}

// MARK: La date de l'objectif

do {
    let s = pact()     // 320 $ à 3,20 $ par jour : 100 jours après le 4 janvier 8 h
    check(s.goalDate(at(2027, 1, 4, 8), cal) == at(2027, 4, 14), "objectif le 14 avril en arrêt net")
    check(s.goalDate(at(2027, 6, 1), cal) == at(2027, 6, 1), "objectif déjà atteint : aujourd'hui")
    var none = PactState()
    none.pouchesPerDay = 0
    check(none.goalDate(at(2027, 1, 4), cal) == nil, "pas de date sans dépense")

    // En réduction l'objectif arrive plus tard qu'en arrêt net, et il arrive.
    let t = pact(.taper)
    let cold = s.goalDate(at(2027, 1, 4, 8), cal)!, taper = t.goalDate(at(2027, 1, 4, 8), cal)
    check(taper != nil && taper! > cold, "la réduction atteint l'objectif plus tard")
    // 4 semaines : (2 + 4 + 6 + 7) sachets évités par jour, soit 133 sachets = 53,20 $. Reste 266,80 $ à 3,20 $ par jour : 84 jours.
    check(taper == at(2027, 4, 25), "objectif le 25 avril en réduction : \(String(describing: taper))")
}

// MARK: Le changement d'heure ne casse ni les jours ni le plan

do {
    var s = PactState()
    s.pouchesPerDay = 10
    s.mode = .taper
    s.weekly = PactState.suggestedPlan(for: 10)
    s.begin(at(2027, 3, 10, 9))                       // l'heure d'été commence le 14 mars 2027
    check(s.limit(on: at(2027, 3, 16, 23), cal) == s.weekly[0], "7e jour malgré le changement d'heure")
    check(s.limit(on: at(2027, 3, 17, 0, 30), cal) == s.weekly[1], "8e jour : semaine 2")
    check(s.onPlanStreak(at(2027, 3, 20, 12), cal) == 11, "11 jours d'affilée à travers le changement d'heure")
    check(s.history(at(2027, 3, 20, 12), days: 30, cal).count == 11, "11 jours d'historique")
}

// MARK: Les données se relisent

do {
    var s = pact(.taper)
    s.log(2, at(2027, 1, 5, 10))
    s.beatCraving(at(2027, 1, 5, 11))
    s.partnerCode = "K7Q2M9"
    let data = try JSONEncoder().encode(s)
    let back = try JSONDecoder().decode(PactState.self, from: data)
    check(back == s, "ce qui est enregistré se relit à l'identique")
    // Des données d'une version plus ancienne (des champs en moins) s'ouvrent quand même.
    let old = try JSONDecoder().decode(PactState.self, from: Data(#"{"onboarded":true,"pouchesPerDay":12}"#.utf8))
    check(old.onboarded && old.pouchesPerDay == 12 && old.weekly.count == 4 && old.events.isEmpty, "anciennes données lisibles")
    let odd = try JSONDecoder().decode(PactState.self, from: Data(#"{"pouchesPerDay":12,"weekly":[3]}"#.utf8))
    check(odd.weekly == PactState.suggestedPlan(for: 12), "un plan abîmé est refait")
}

// MARK: Les codes d'invitation

do {
    var g = SystemRandomNumberGenerator()
    for _ in 0..<200 {
        let code = PactState.newInviteCode(using: &g)
        check(code.count == 6 && !code.contains(where: { "O0I1L".contains($0) }), "code lisible : \(code)")
    }
    check(PactState.cleanCode(" k7q-2m9 ") == "K7Q2M9", "un code tapé est remis au propre")
    check(PactState.cleanCode("K7Q2") == nil, "un code trop court est refusé")
}

// MARK: L'affichage

do {
    check(PactFormat.money(0) == "$0.00", "zéro")
    check(PactFormat.money(12.349) == "$12.34", "les cents ne s'arrondissent pas vers le haut")
    check(PactFormat.money(0.29) == "$0.29", "29 cents restent 29 cents")
    check(PactFormat.money(1284.5) == "$1,284.50", "séparateur de milliers")
    check(PactFormat.money(1_234_567.891) == "$1,234,567.89", "millions")
    check(PactFormat.dollars(1168) == "$1,168" && PactFormat.dollars(400) == "$400", "dollars ronds")
    check(PactFormat.micro(12.345678) == "567", "les chiffres qui bougent")
    check(PactFormat.micro(0) == "000", "micro à zéro")
    let long: TimeInterval = 273_128
    check(PactFormat.clock(long) == "3d 03:52:08", "horloge avec jours")
    check(PactFormat.clock(59) == "00:00:59", "horloge sans jour")
    check(PactFormat.span(86_400) == "1 day" && PactFormat.span(3 * 86_400) == "3 days", "jours en mots")
    check(PactFormat.span(5 * 3600) == "5 h" && PactFormat.span(125) == "2 min", "heures et minutes en mots")
}

print(failures == 0 ? "ESSAIS  ok (\(checks) vérifications)" : "ESSAIS  \(failures) échec(s) sur \(checks)")
exit(failures == 0 ? 0 : 1)

import Foundation

// Les essais du cœur de Sisyfold, sans interface : la physique du rocher, les chutes et leurs points, les attitudes
// de Sisyphe et le dessin. Se compilent avec les fichiers de Sisyfold/Core :
//   swiftc -O -o essais Sisyfold/Core/*.swift Tests/main.swift && ./essais
// La dernière ligne dit « ESSAIS OK » quand tout passe.

var failures = 0
var checks = 0

func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok {
        failures += 1
        print("ÉCHEC : \(what)")
    }
}

func deg(_ d: Double) -> Double { d * Double.pi / 180 }

/// Fait tourner un monde à 60 images par seconde. `fold` donne le pli voulu ; `stop` arrête avant la fin.
@discardableResult
func play(_ w: inout World, seconds: Double, fold: (World) -> Double, stop: (World) -> Bool = { _ in false },
          each: (World, [Happening]) -> Void = { _, _ in }) -> Double {
    var t = 0.0
    while t < seconds && !stop(w) {
        w.advance(1.0 / 60, fold: fold(w))
        t += 1.0 / 60
        each(w, w.drain())
    }
    return t
}

/// Laisse monter Sisyphe jusqu'à `part` du versant, puis lève la pente d'un coup : rend les points de la chute.
func dropPoints(at part: Double, angle: Double, mode: Mode = .challenge) -> (points: Int, surprise: Bool, close: Bool, world: World) {
    var w = World(width: 1.42, mode: mode)
    var folded = false
    var result = (points: -1, surprise: false, close: false)
    play(&w, seconds: 40, fold: { w in
        if w.progress >= part { folded = true }
        return folded ? angle : 0
    }, stop: { _ in result.points >= 0 }, each: { _, events in
        for e in events {
            if case .slip(let p, let s, let c) = e { result = (p, s, c) }
        }
    })
    return (result.points, result.surprise, result.close, w)
}

// MARK: À plat

do {
    var w = World(width: 1.42, mode: .challenge)
    check(abs(w.hinge - 0.71) < 1e-9, "la charnière est au milieu du terrain")
    check(w.summit > w.hinge + 0.3, "le sommet est bien au-delà de la charnière")
    let t = play(&w, seconds: 30, fold: { _ in 0 }, stop: { $0.over })
    check(w.over, "à plat, en Défi, Sisyphe atteint le sommet et la partie s'arrête")
    check(t > 4 && t < 20, "il met entre 4 et 20 secondes à monter à plat (\(t) s)")
    check(w.falls == 0 && w.score == 0, "sans pli, ni chute ni point")
    check(w.act == .cheering, "au sommet, il lève les bras")
}

do {
    var w = World(width: 1.42, mode: .eternity)
    var summits = 0, curses = 0, bumps = 0, ups = 0
    play(&w, seconds: 60, fold: { _ in 0 }, each: { _, events in
        for e in events {
            switch e {
            case .summit: summits += 1
            case .curse: curses += 1
            case .bump: bumps += 1
            case .up: ups += 1
            default: break
            }
        }
    })
    check(!w.over, "l'Éternité ne s'arrête jamais")
    check(summits >= 2 && curses >= 2, "en Éternité, il atteint le sommet puis le rocher repart, encore et encore (\(summits) sommets)")
    check(w.days >= 3, "chaque retour du rocher ouvre un nouveau jour (\(w.days))")
    check(bumps >= 2 && ups >= 2, "le rocher cogne le bord, Sisyphe se relève")
    check(w.score == 0, "pas de score en Éternité")
}

// MARK: Les chutes

do {
    let low = dropPoints(at: 0.25, angle: deg(30))
    let mid = dropPoints(at: 0.6, angle: deg(30))
    let high = dropPoints(at: 0.92, angle: deg(30))
    check(low.points > 0, "une chute de bas rapporte quelque chose (\(low.points))")
    check(mid.points > low.points, "plus il tombe de haut, plus on marque (\(low.points) < \(mid.points))")
    check(high.points > mid.points * 2, "tout près du sommet, la chute vaut bien plus (\(high.points))")
    check(high.close && !mid.close, "« si près » n'est dit que tout près du sommet")
    check(low.surprise && mid.surprise, "un pli levé d'un coup est une surprise")
    check(low.points % 5 == 0 && mid.points % 5 == 0 && high.points % 5 == 0, "les points sont des multiples de 5")
    check(mid.world.falls == 1 && mid.world.score == mid.points, "la chute est comptée, les points ajoutés")
    check(mid.world.act == .tumbling, "après avoir lâché prise, il dévale")
}

do {
    // Après la chute, le rocher et Sisyphe finissent en bas, sur la plaine, et il repart.
    var w = World(width: 1.42, mode: .challenge)
    var folded = false
    var sawDazed = false, sawRising = false
    play(&w, seconds: 40, fold: { w in
        if w.progress >= 0.7 && w.falls == 0 { folded = true }
        if w.act == .dazed { folded = false }
        return folded ? deg(32) : 0
    }, stop: { $0.falls == 1 && $0.act == .pushing && $0.actTime > 0.5 }, each: { w, _ in
        if w.act == .dazed { sawDazed = true }
        if w.act == .rising { sawRising = true }
    })
    check(w.falls == 1, "une seule chute")
    check(sawDazed && sawRising, "il reste sonné, puis se relève")
    check(w.act == .pushing, "puis il se remet à pousser")
    check(w.b < w.hinge, "le rocher est redescendu sur la plaine (b = \(w.b))")
    check(w.h < w.b, "Sisyphe est derrière son rocher")
    check(w.level == 1 && w.pace > World(width: 1.42, mode: .challenge).pace, "après une chute, il pousse plus vite")
    check(w.holdAngle > World(width: 1.42, mode: .challenge).holdAngle, "et il tient des pentes plus fortes")
}

do {
    // Une pente douce, tenue : il peine, puis finit par lâcher. Ce n'est pas une surprise.
    var w = World(width: 1.42, mode: .challenge)
    var strained = false
    var slip: (points: Int, surprise: Bool)?
    var folded = false
    play(&w, seconds: 60, fold: { w in
        if w.progress >= 0.3 { folded = true }
        return folded ? deg(12) : 0
    }, stop: { _ in slip != nil }, each: { w, events in
        if w.act == .straining { strained = true }
        for e in events {
            if case .slip(let p, let s, _) = e { slip = (p, s) }
        }
    })
    check(strained, "sur une pente un peu trop forte, il peine")
    check(slip != nil, "et finit par lâcher prise")
    check(slip?.surprise == false, "une pente levée depuis longtemps n'est pas une surprise")
}

do {
    // Une pente très forte dès le début : il ne s'y engage pas, il attend au pied. Aucun point à gagner ainsi.
    var w = World(width: 1.42, mode: .challenge)
    var grumbles = 0
    play(&w, seconds: 30, fold: { _ in deg(45) }, each: { _, events in
        for e in events {
            if case .grumble = e { grumbles += 1 }
        }
    })
    check(w.act == .waiting, "devant une pente dressée, il attend (\(w.act))")
    check(w.score == 0, "tenir le téléphone plié ne rapporte rien (\(w.score))")
    check(w.b < w.hinge + 0.12, "le rocher reste au pied du versant")
    check(grumbles >= 1 && w.rage > 0, "et il s'impatiente")
    // On remet à plat : il repart et arrive au sommet.
    play(&w, seconds: 30, fold: { _ in 0 }, stop: { $0.over })
    check(w.over, "à plat de nouveau, il repart jusqu'au sommet")
}

// MARK: Rien ne casse, quoi qu'on fasse du pli

for width in [1.2, 1.33, 1.42, 1.6, 1.86] {
    for mode in [Mode.eternity, Mode.challenge] {
        var w = World(width: width, mode: mode)
        var dice = Dice(UInt64(width * 1000) + (mode == .challenge ? 7 : 0))
        var target = 0.0
        var steady = true
        var most = 0
        play(&w, seconds: 240, fold: { w in
            if dice.next() < 0.02 { target = dice.next() < 0.4 ? 0 : deg(dice.range(0, 95)) }
            return target
        }, stop: { $0.over }, each: { w, _ in
            let numbers = [w.b, w.vb, w.h, w.turn, w.fold, w.gait, w.spin, w.squash, w.stamina, w.rage, w.peak, w.shake]
            if numbers.contains(where: { !$0.isFinite }) { steady = false }
            if w.b < w.floorLeft - 0.02 || w.b > w.summit + 0.02 { steady = false }
            if w.h > w.b + 0.3 || w.h < 0 { steady = false }
            if w.fold < 0 || w.fold > World.maxFold + 1e-9 { steady = false }
            most = max(most, w.bits.count)
        })
        check(steady, "largeur \(width), \(mode) : le rocher et Sisyphe restent sur le terrain, les nombres restent finis")
        check(most < 400, "largeur \(width) : les poussières ne s'accumulent pas (\(most))")
        check(w.score >= 0 && w.falls >= 0, "largeur \(width) : score et chutes ne sont jamais négatifs")
    }
}

do {
    // Une image très longue (l'app revient de l'arrière-plan) ne fait pas sauter le monde.
    var w = World(width: 1.42, mode: .challenge)
    let before = w.b
    w.advance(30, fold: 0)
    check(w.b - before < 0.2, "une image de 30 secondes n'avance le monde que d'un instant")
    w.advance(-1, fold: 0)
    w.advance(.nan, fold: 0)
    check(w.b.isFinite, "un temps négatif ou absurde est ignoré")
}

// MARK: Sisyphe

do {
    var w = World(width: 1.42, mode: .challenge)
    var worst = 0.0
    var worstAct = Act.pushing
    var finite = true
    var folded = false
    play(&w, seconds: 40, fold: { w in
        if w.progress >= 0.6 { folded = true }
        if w.act == .dazed { folded = false }
        return folded ? deg(30) : 0
    }, stop: { $0.falls >= 2 }, each: { w, _ in
        let f = Figure.wanted(w)
        let points = [f.hip, f.chest, f.head, f.elbowA, f.handA, f.elbowB, f.handB, f.kneeA, f.ankleA, f.toeA, f.kneeB, f.ankleB, f.toeB]
        if points.contains(where: { !$0.x.isFinite || !$0.y.isFinite }) { finite = false }
        // Debout, les os gardent leur longueur (quand il dévale ou se relève, le dessin s'étire exprès).
        guard w.act == .pushing || w.act == .straining || w.act == .walking else { return }
        let gap = max(abs((f.kneeA - f.hip).length - Figure.thigh), abs((f.ankleA - f.kneeA).length - Figure.shin),
                      abs((f.elbowA - f.chest).length - Figure.upperArm), abs((f.handA - f.elbowA).length - Figure.foreArm))
        if gap > worst {
            worst = gap
            worstAct = w.act
        }
    })
    check(finite, "les points du corps sont toujours des nombres")
    check(worst < 0.02, "debout, cuisses, jambes et bras gardent leur longueur (écart \(worst) en \(worstAct))")
}

do {
    // Quand il pousse à plat, ses mains touchent le rocher.
    var w = World(width: 1.42, mode: .challenge)
    play(&w, seconds: 2, fold: { _ in 0 })
    let f = Figure.wanted(w)
    let k = Figure.height
    let center = Vec((w.b - w.h) / k, World.radius / k)
    let reach = (f.handA - center).length * k
    check(abs(reach - World.radius) < 0.03, "ses mains sont posées sur le rocher (à \(reach) du centre, rayon \(World.radius))")
    let mixed = f.blended(Figure.dazed(time: 0.3), 0.5)
    check(mixed.hip.y < f.hip.y && mixed.hip.y.isFinite, "entre deux attitudes, le corps glisse de l'une à l'autre")
}

// MARK: Le dessin

func finite(_ pen: Pen) -> Bool {
    for mark in pen.marks {
        switch mark {
        case .fill(let t, _), .stroke(let t, _, _):
            for s in t.segs {
                switch s {
                case .move(let v), .line(let v):
                    if !v.x.isFinite || !v.y.isFinite { return false }
                case .quad(let c, let v):
                    if !c.x.isFinite || !c.y.isFinite || !v.x.isFinite || !v.y.isFinite { return false }
                case .cubic(let a, let b, let v):
                    if !a.x.isFinite || !a.y.isFinite || !b.x.isFinite || !b.y.isFinite || !v.x.isFinite || !v.y.isFinite { return false }
                case .close:
                    break
                }
            }
        case .text(_, let at, let size, _, _):
            if !at.x.isFinite || !at.y.isFinite || !size.isFinite { return false }
        }
    }
    return true
}

do {
    let duo = Layout(long: 951, short: 669, drawnHill: false)
    let phone = Layout(long: 956, short: 440, drawnHill: true)
    let closed = Layout(long: 678, short: 466, drawnHill: false)
    check(abs(duo.width - 951.0 / 669.0) < 1e-9 && abs(duo.left) < 1e-9, "sur l'iPhone Duo ouvert, le terrain prend tout l'écran")
    check(phone.width == Layout.maxWidth && phone.left > 0, "sur un écran très allongé, le terrain est centré")
    check(abs(duo.place(Vec(duo.width / 2, 0), tilt: 0).x - 951.0 / 2) < 1e-6, "le pied de la colline tombe sur la charnière, au milieu de l'écran")
    check(duo.drawnTilt(0.5) == 0, "avec une charnière, la colline n'est pas dessinée penchée : c'est le téléphone qui penche")
    check(phone.drawnTilt(0.5) > 0 && phone.drawnTilt(2) <= 0.25, "sans charnière, la colline se lève à l'image, sans sortir de l'écran")
    // Le sommet dessiné reste dans l'image, même au plus fort de la pente.
    let top = phone.place(Vec(phone.width - World.border, 0.3), tilt: phone.drawnTilt(World.maxFold))
    check(top.y > 0 && top.x < phone.long, "le haut de la colline reste dans l'écran (\(top.x), \(top.y))")
    // Le sol est continu au passage de la charnière.
    let a = phone.place(Vec(phone.width / 2 - 0.0001, 0), tilt: 0.3), b = phone.place(Vec(phone.width / 2 + 0.0001, 0), tilt: 0.3)
    check((a - b).length < 0.5, "le sol ne saute pas au pied de la colline")

    for layout in [duo, phone, closed] {
        check(finite(Art.backdrop(layout)) && Art.backdrop(layout).marks.count > 100, "le décor se dessine (\(Int(layout.long))×\(Int(layout.short)))")
        var w = World(width: layout.width, mode: .challenge)
        var figure = Figure.wanted(w)
        var folded = false
        var ok = true
        var fewest = Int.max
        play(&w, seconds: 30, fold: { w in
            if w.progress >= 0.75 { folded = true }
            if w.act == .dazed { folded = false }
            return folded ? deg(33) : 0
        }, stop: { $0.falls >= 2 && $0.act == .pushing }, each: { w, _ in
            figure = figure.blended(Figure.wanted(w), 0.3)
            let popups = [Popup(text: "+120", x: w.b, y: 0.34, age: 0.4, big: true)]
            let pen = Art.scene(w, figure, layout, popups: popups)
            if !finite(pen) { ok = false }
            fewest = min(fewest, pen.marks.count)
        })
        check(ok, "la scène se dessine sans nombre absurde (\(Int(layout.long))×\(Int(layout.short)))")
        check(fewest > 40, "la scène contient toujours Sisyphe, son rocher et le cadre (\(fewest) formes)")
    }
}

// MARK: Les outils du dessin

do {
    check(Ink(hex: 0xFF8000).r == 1 && abs(Ink(hex: 0xFF8000).g - 128.0 / 255) < 1e-9 && Ink(hex: 0xFF8000).b == 0, "une encre se lit en hexadécimal")
    check(abs(Vec(3, 4).length - 5) < 1e-12, "la longueur d'un vecteur")
    check(abs(Vec(1, 0).rotated(Double.pi / 2).y - 1) < 1e-12, "un quart de tour")
    check(clamp(5, 0, 1) == 1 && clamp(-5, 0, 1) == 0, "borner un nombre")
    check(smoothstep(0) == 0 && smoothstep(1) == 1 && abs(smoothstep(0.5) - 0.5) < 1e-12, "la courbe douce va de 0 à 1")
    var a = Dice(4), b = Dice(4)
    check(a.next() == b.next() && a.range(2, 3) >= 2, "le hasard est le même à chaque partie d'essai")
    let limb = Trace.limb(Vec(0, 0), 2, Vec(10, 0), 1)
    check(limb.segs.count > 10 && limb.segs.last == .close, "un membre est un seul contour fermé")
}

print("\(checks) vérifications, \(failures) échec\(failures == 1 ? "" : "s")")
if failures == 0 {
    print("ESSAIS OK")
} else {
    print("ÉCHEC des essais")
    exit(1)
}

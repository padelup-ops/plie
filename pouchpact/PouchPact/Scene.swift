import Foundation

// La scène du porte-monnaie : les billets rangés en liasse, les pièces qui roulent au fond, la fermeture éclair qui
// s'ouvre pour laisser entrer ou sortir l'argent. Rien d'autre que Foundation : la scène s'essaie sans iPhone
// (Tests/main.swift) et ses mesures sont les mêmes que dans le shader (Shaders.metal, `bag` et `zipper`).

/// Le cadre du porte-monnaie à l'écran, en points.
struct Box: Equatable {
    var x = 0.0, y = 0.0, w = 0.0, h = 0.0
    var midX: Double { x + w / 2 }
    var maxX: Double { x + w }
    var maxY: Double { y + h }
}

/// Un billet. Il ne tombe pas comme une pièce : il glisse jusqu'à sa place dans la liasse.
struct Note {
    /// Demi-longueur et demi-hauteur, pour un porte-monnaie à l'échelle 1.
    static let half = 70.0, halfHeight = 30.0
    static let rgb = (0.55, 0.78, 0.60)
    /// Le numéro du billet dans le shader.
    static let kind = 7.0

    var id: Int
    var value: Int
    var x: Spring
    var y: Spring
    var angle: Spring
    /// Sa vitesse de chute tant qu'il passe la fermeture éclair ; nil une fois dedans.
    var fall: Double?
    var settled: Bool { fall == nil && x.settled && y.settled && angle.settled }
}

/// De l'argent qui s'en va : il ressort par la fermeture éclair (un écart), ou il fond sur place quand la monnaie
/// est changée en une pièce plus grosse ou en billet.
struct Leaver {
    var id: Int
    var bill: Bool
    /// Dollars pour un billet, cents pour une pièce.
    var value: Int
    var from: Vec
    var fromAngle: Double
    var age = 0.0
    var pos: Vec
    var angle: Double
    var alpha = 1.0
    /// Fond sur place au lieu de ressortir.
    var melt = false
    var scale = 1.0
}

/// Ce qui dépasse de la fermeture éclair, à dessiner par-dessus le porte-monnaie.
struct Token: Equatable, Identifiable {
    var id: Int
    var bill: Bool
    var value: Int
    var x: Double
    var y: Double
    var angle: Double
    var scale: Double
    var alpha: Double
}

final class PurseScene {
    enum Event { case coin, bill, out }

    let world = CoinWorld()
    private(set) var notes: [Note] = []
    private(set) var leavers: [Leaver] = []
    private(set) var box = Box()
    /// L'échelle des billets et des pièces : elle suit la taille du porte-monnaie.
    private(set) var unit = 1.0
    /// La fermeture éclair : 0 fermée, 1 ouverte.
    private(set) var zip = Spring(0, stiffness: 230, damping: 26)
    /// Combien de billets rempliront le porte-monnaie : la liasse se serre pour qu'ils tiennent tous.
    var fullCount = 20 { didSet { if fullCount != oldValue { seatAll(jump: false) } } }
    /// Ce qui vient d'arriver, pour les sons : à vider après lecture.
    var events: [Event] = []

    private struct Pass { var bill: Bool; var value: Int; var melt = false }
    private var incoming: [Pass] = []
    private var outgoing: [Pass] = []
    private var content = Purse()
    private var nextID = 1
    private var gate = 0.0
    private var linger = 0.0

    // MARK: Les mesures

    /// L'axe de la fermeture éclair.
    var zipY: Double { box.y + 27 }
    private var stopL: Double { box.x + box.w * 0.094 + 27 }
    private var stopR: Double { box.x + box.w * 0.906 - 27 }
    /// Le curseur, selon l'ouverture.
    private func slider(_ open: Double) -> Double { mix(stopR - 10, stopL + (stopR - stopL) * 0.26, open) }
    /// Le milieu de l'ouverture quand la fermeture est grande ouverte, et sa demi-longueur.
    var gapX: Double { (slider(1) + 6 + stopR - 3) / 2 }
    var gapHalf: Double { (stopR - 3 - slider(1) - 6) / 2 }
    /// Le haut de la liasse : au-dessus, le porte-monnaie se resserre.
    private var wadTop: Double { box.y + box.h * 0.30 }
    /// De combien la fermeture bâille à l'abscisse x (la moitié de l'écart entre les deux rangées de dents).
    func yawn(_ x: Double) -> Double {
        let open = clamp(zip.value, 0, 1)
        let from = slider(open) + 6, to = stopR - 3
        guard x > from, x < to else { return 0 }
        return 12.5 * smooth(0, 0.55, open) * sin(.pi * (x - from) / max(to - from, 1)).squareRoot()
    }
    /// Le bord bas de l'ouverture, de gauche à droite : ce qui est dessous est déjà dans le porte-monnaie.
    func lip(samples: Int = 28) -> [Vec] {
        (0...samples).map { i in
            let x = box.x + box.w * Double(i) / Double(samples)
            return Vec(x, zipY + yawn(x) - 1.7)
        }
    }

    func layout(_ b: Box) {
        guard b != box else { return }
        let old = box
        box = b
        unit = clamp(b.w / 395, 0.6, 1.1)
        world.left = b.x + CoinWorld.rim
        world.right = b.maxX - CoinWorld.rim
        world.top = b.y + 46
        world.bottom = b.maxY - CoinWorld.rim
        world.corner = min(b.w, b.h) * 0.0118 * 28 - CoinWorld.rim
        world.flareTop = b.y
        world.flareHeight = b.h
        world.unit = unit
        if old.w > 0, old.h > 0 {
            for i in world.bodies.indices {
                world.bodies[i].pos = Vec(b.x + (world.bodies[i].pos.x - old.x) / old.w * b.w, b.y + (world.bodies[i].pos.y - old.y) / old.h * b.h)
            }
        }
        seatAll(jump: true)
        world.wake()
    }

    // MARK: La liasse

    /// Du plus gros billet au plus petit ; à valeur égale, le plus ancien dessous.
    private var ranked: [Int] {
        notes.indices.sorted { notes[$0].value != notes[$1].value ? notes[$0].value > notes[$1].value : notes[$0].id < notes[$1].id }
    }

    /// La place d'un billet dans la liasse : son rang monte, un peu de travers, jamais hors du porte-monnaie.
    func seat(rank: Int, id: Int) -> (pos: Vec, angle: Double) {
        let R = Note.halfHeight * unit, L = Note.half * unit
        let floor = world.bottom - R - 4
        let step = min(15 * unit, max(0, floor - wadTop - R) / Double(max(fullCount - 1, 1)))
        let y = floor - Double(rank) * step
        // Tout en bas, entre les deux coins ronds, les billets restent au milieu et bien à plat.
        let low = world.corner > 0 ? smooth(0, 1, (y + R - (world.bottom - world.corner)) / world.corner) : 0
        let angle = (Self.chance(id, 2) - 0.5) * 0.44 * (1 - 0.75 * low)
        let reach = L * abs(cos(angle)) + R * abs(sin(angle))
        let room = max(0, world.half(y - R) - reach - 3 - low * world.corner * 0.6)
        return (Vec((world.left + world.right) / 2 + (Self.chance(id, 1) - 0.5) * 2 * room, y), angle)
    }

    private func seatAll(jump: Bool) {
        for (rank, i) in ranked.enumerated() {
            let s = seat(rank: rank, id: notes[i].id)
            if jump, notes[i].fall == nil {
                notes[i].x.jump(s.pos.x); notes[i].y.jump(s.pos.y); notes[i].angle.jump(s.angle)
            } else {
                notes[i].x.target = s.pos.x; notes[i].y.target = s.pos.y; notes[i].angle.target = s.angle
            }
        }
    }

    /// Un nombre entre 0 et 1, toujours le même pour un billet donné.
    static func chance(_ seed: Int, _ k: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: seed &* 73_856_093 ^ k &* 19_349_663)
        h ^= h >> 13
        h = h &* 0x9E37_79B9_7F4A_7C15
        h ^= h >> 29
        return Double(h % 10_000) / 10_000
    }

    // MARK: Ce que contient le porte-monnaie

    /// Le porte-monnaie doit contenir `purse`. `animated` : ce qui change entre ou sort par la fermeture éclair ;
    /// sinon (premier affichage, trop de changements d'un coup) tout est posé à sa place.
    func set(_ purse: Purse, animated: Bool) {
        let before = content
        content = purse
        func delta(_ new: [Int], _ old: [Int]) -> [Int: Int] {
            var d: [Int: Int] = [:]
            for v in new { d[v, default: 0] += 1 }
            for v in old { d[v, default: 0] -= 1 }
            return d.filter { $0.value != 0 }
        }
        let bills = delta(purse.bills, before.bills), coins = delta(purse.coins, before.coins)
        let changes = bills.values.reduce(0) { $0 + abs($1) } + coins.values.reduce(0) { $0 + abs($1) }
        guard changes > 0 else { return }
        guard animated, changes <= 30, box.w > 0 else { rebuild(); return }
        // L'argent monte : ce qui disparaît est de la monnaie qu'on change, elle ne ressort pas.
        let rising = purse.cents >= before.cents
        for (bill, d) in [(true, bills), (false, coins)] {
            for (v, n) in d.sorted(by: { $0.key > $1.key }) {
                if n < 0 { outgoing += Array(repeating: Pass(bill: bill, value: v, melt: rising), count: -n) }
                if n > 0 { incoming += Array(repeating: Pass(bill: bill, value: v), count: n) }
            }
        }
    }

    /// Tout à sa place, d'un coup : les billets rangés, les pièces au fond, la fermeture close.
    private func rebuild() {
        incoming = []
        outgoing = []
        leavers = []
        notes = content.bills.enumerated().map { k, v in
            Note(id: nextID + k, value: v, x: Self.glide(0), y: Self.glide(0), angle: Self.glide(0))
        }
        nextID += notes.count
        seatAll(jump: true)
        let coins = content.coins.compactMap(Coin.init(rawValue:))
        world.stack(coins, firstID: nextID)
        nextID += coins.count
        world.settle()
        zip.jump(0)
        linger = 0
        gate = 0
    }

    private static func glide(_ v: Double) -> Spring { Spring(v, stiffness: 120, damping: 17) }

    private func enter(_ p: Pass) {
        let id = nextID
        nextID += 1
        if p.bill {
            var n = Note(id: id, value: p.value, x: Self.glide(gapX), y: Self.glide(box.y - Note.halfHeight * unit - 10), angle: Self.glide(0))
            n.fall = 230
            notes.append(n)
            seatAll(jump: false)
            events.append(.bill)
        } else if let coin = Coin(rawValue: p.value) {
            let r = coin.radius * unit
            let spread = max(0, gapHalf - r - 24)
            var b = Body(id: id, coin: coin, pos: Vec(gapX + (Self.chance(id, 3) - 0.5) * 2 * spread, box.y - r - 8), angle: Self.chance(id, 4) * 6.28)
            b.vel = Vec(0, 260)
            b.spin = (Self.chance(id, 5) - 0.5) * 9
            b.entering = true
            b.scale.jump(unit)
            world.bodies.append(b)
            world.wake()
            events.append(.coin)
        }
    }

    private func leave(_ p: Pass) {
        if p.bill {
            // Le dernier rangé de cette valeur : celui du dessus.
            guard let i = ranked.last(where: { notes[$0].value == p.value && notes[$0].fall == nil }) else { return }
            let n = notes.remove(at: i)
            var a = n.angle.value.truncatingRemainder(dividingBy: 2 * .pi)
            if a > .pi { a -= 2 * .pi }
            leavers.append(Leaver(id: n.id, bill: true, value: n.value, from: Vec(n.x.value, n.y.value), fromAngle: a, pos: Vec(n.x.value, n.y.value), angle: a, melt: p.melt))
            seatAll(jump: false)
        } else {
            // La pièce de cette valeur la plus haute sur le tas.
            let found = world.bodies.indices.filter { world.bodies[$0].coin.rawValue == p.value && !world.bodies[$0].entering }
            guard let i = found.min(by: { world.bodies[$0].pos.y < world.bodies[$1].pos.y }) else { return }
            let b = world.bodies.remove(at: i)
            leavers.append(Leaver(id: b.id, bill: false, value: p.value, from: b.pos, fromAngle: b.angle, pos: b.pos, angle: b.angle, melt: p.melt))
            world.wake()
        }
        if !p.melt { events.append(.out) }
    }

    // MARK: Le temps qui passe

    /// De l'argent est en train de passer la fermeture éclair.
    private var crossing: Bool {
        notes.contains { $0.fall != nil } || world.bodies.contains { $0.entering } || !leavers.isEmpty
    }

    /// Quelque chose bouge encore : tant que c'est vrai, l'écran doit être redessiné.
    var busy: Bool {
        !incoming.isEmpty || !outgoing.isEmpty || crossing || linger > 0 || !zip.settled || !world.asleep || notes.contains { !$0.settled }
    }

    func step(_ dt: Double) {
        guard dt > 0 else { return }
        let working = !incoming.isEmpty || !outgoing.isEmpty || crossing
        linger = working ? 0.30 : max(0, linger - dt)
        zip.target = working || linger > 0 ? 1 : 0
        zip.step(dt)
        gate = max(0, gate - dt)
        // La monnaie changée fond tout de suite, sans attendre la fermeture éclair.
        for p in outgoing where p.melt { leave(p) }
        outgoing.removeAll { $0.melt }
        // La fermeture ouverte, l'argent passe, un à la fois : d'abord ce qui sort.
        if zip.value > 0.86, gate == 0 {
            if let p = outgoing.first {
                outgoing.removeFirst()
                leave(p)
                gate = outgoing.count > 3 ? 0.08 : 0.14
            } else if let p = incoming.first {
                incoming.removeFirst()
                enter(p)
                gate = p.bill ? 0.26 : 0.15
            }
        }

        let inside = zipY + 15 + Note.halfHeight * unit
        for i in notes.indices {
            if let speed = notes[i].fall {
                // Il descend tout droit par l'ouverture ; une fois passé, il glisse vers sa place.
                let v = speed + 2400 * dt
                notes[i].y.value += v * dt
                notes[i].y.speed = v
                notes[i].fall = notes[i].y.value >= inside ? nil : v
            } else {
                notes[i].x.step(dt)
                notes[i].y.step(dt)
                notes[i].angle.step(dt)
            }
        }

        for i in leavers.indices {
            leavers[i].age += dt
            let l = leavers[i]
            let r = (l.bill ? Note.halfHeight : (Coin(rawValue: l.value)?.radius ?? 15)) * unit
            let door = Vec(gapX, zipY + 15 + r), out = Vec(gapX, box.y - r - 70)
            let reach = 0.30, rise = 0.30
            if l.melt {
                leavers[i].scale = 1 - smooth(0, 1, l.age / 0.26)
            } else if l.age < reach {
                let k = smooth(0, 1, l.age / reach)
                leavers[i].pos = l.from + (door - l.from) * k
                leavers[i].angle = l.bill ? l.fromAngle * (1 - k) : l.fromAngle
            } else {
                let k = clamp((l.age - reach) / rise, 0, 1)
                leavers[i].pos = door + (out - door) * (k * k)
                leavers[i].angle = l.bill ? 0 : l.fromAngle
                leavers[i].alpha = 1 - smooth(0.55, 1, k)
            }
        }
        leavers.removeAll { $0.age >= ($0.melt ? 0.26 : 0.60) }

        world.step(dt)
    }

    // MARK: Ce qu'on dessine

    /// Les billets et les pièces pour le shader du porte-monnaie : 16 nombres chacun, ce qui est dessous d'abord.
    func rows() -> [Float] {
        var out: [Float] = []
        out.reserveCapacity((notes.count + world.bodies.count + leavers.count) * 16)
        func bill(_ x: Double, _ y: Double, _ angle: Double, _ value: Int, _ layer: Double, _ scale: Double = 1) {
            let c = Note.rgb
            let row: [Double] = [x, y, cos(angle), sin(angle), unit * scale, Note.kind, Note.half, Note.halfHeight, c.0, c.1, c.2, Double(value), layer, 0, 0.15, 0]
            out += row.map { Float($0) }
        }
        func coin(_ pos: Vec, _ angle: Double, _ coin: Coin, _ scale: Double, _ wrap: Double) {
            let c = coin.rgb
            let row: [Double] = [pos.x, pos.y, cos(angle), sin(angle), scale, Coin.kind, 0, coin.radius, c.0, c.1, c.2, coin.strike, 0, 0, wrap, 0]
            out += row.map { Float($0) }
        }
        for (rank, i) in ranked.enumerated() {
            bill(notes[i].x.value, notes[i].y.value, notes[i].angle.value, notes[i].value, Double(min(rank, 62)) / 64)
        }
        for l in leavers where l.bill && (l.melt || l.alpha > 0.98) { bill(l.pos.x, l.pos.y, l.angle, l.value, 63.0 / 64, l.scale) }
        for b in world.bodies { coin(b.pos, b.angle, b.coin, b.scale.value, b.wrap) }
        for l in leavers where !l.bill && (l.melt || l.alpha > 0.98) {
            if let c = Coin(rawValue: l.value) { coin(l.pos, l.angle, c, unit * l.scale, 1) }
        }
        return out
    }

    /// Ce qui dépasse au-dessus de l'ouverture : à dessiner par-dessus, coupé au bord bas de la fermeture éclair.
    func tokens() -> [Token] {
        var out: [Token] = []
        let line = zipY + 14
        for n in notes where n.fall != nil || n.y.value - Note.halfHeight * unit < line {
            out.append(Token(id: n.id, bill: true, value: n.value, x: n.x.value, y: n.y.value, angle: n.angle.value, scale: unit, alpha: 1))
        }
        for b in world.bodies where b.entering || b.pos.y - b.R < line {
            out.append(Token(id: b.id, bill: false, value: b.coin.rawValue, x: b.pos.x, y: b.pos.y, angle: b.angle, scale: b.scale.value, alpha: 1))
        }
        for l in leavers where !l.melt {
            let r = (l.bill ? Note.halfHeight : (Coin(rawValue: l.value)?.radius ?? 15)) * unit
            if l.pos.y - r < line {
                out.append(Token(id: l.id, bill: l.bill, value: l.value, x: l.pos.x, y: l.pos.y, angle: l.angle, scale: unit, alpha: l.alpha))
            }
        }
        return out
    }

    /// De combien ouvrir la fermeture éclair dans le shader.
    var opening: Double { clamp(zip.value, 0, 1) }
}

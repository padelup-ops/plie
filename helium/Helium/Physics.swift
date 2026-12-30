import Foundation

// Les pilules dans le sachet : des corps allongés qui tombent, se cognent et roulent les uns sur les autres. La
// prochaine à prendre est tirée dans la poche. Méthode : positions corrigées à chaque petit pas (PBD).

struct Vec: Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    static let zero = Vec(0, 0)
    static func + (a: Vec, b: Vec) -> Vec { Vec(a.x + b.x, a.y + b.y) }
    static func - (a: Vec, b: Vec) -> Vec { Vec(a.x - b.x, a.y - b.y) }
    static func * (a: Vec, k: Double) -> Vec { Vec(a.x * k, a.y * k) }
    static func += (a: inout Vec, b: Vec) { a = a + b }
    static func -= (a: inout Vec, b: Vec) { a = a - b }
    func dot(_ b: Vec) -> Double { x * b.x + y * b.y }
    func cross(_ b: Vec) -> Double { x * b.y - y * b.x }
    var length: Double { (x * x + y * y).squareRoot() }
}

func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = clamp((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
}

/// Une valeur qui rejoint sa cible avec un léger rebond.
struct Spring {
    var value: Double
    var speed = 0.0
    var target: Double
    var stiffness = 190.0
    var damping = 21.0
    init(_ v: Double, stiffness: Double = 190, damping: Double = 21) {
        value = v; target = v; self.stiffness = stiffness; self.damping = damping
    }
    mutating func step(_ dt: Double) {
        var left = dt
        while left > 0 {
            let h = min(left, 1.0 / 240)
            speed += ((target - value) * stiffness - speed * damping) * h
            value += speed * h
            left -= h
        }
        if settled { value = target; speed = 0 }
    }
    mutating func jump(_ v: Double) { value = v; target = v; speed = 0 }
    var settled: Bool { abs(target - value) < 0.0008 && abs(speed) < 0.01 }
}

struct Body {
    var id: String
    var shape: PillShape
    var c1: PillTint
    var c2: PillTint
    var pos: Vec
    var angle: Double
    var vel = Vec.zero
    var spin = 0.0
    var scale = Spring(1)
    var wrap = 1.0
    var pocket = false
    var old = Vec.zero
    var oldAngle = 0.0

    var R: Double { shape.radius * scale.value }
    var L: Double { shape.half * scale.value }
    var axis: Vec { Vec(cos(angle), sin(angle)) }
    /// Distance d'un point au bord (négative dedans).
    func distance(_ p: Vec) -> Double {
        let v = p - pos
        let t = clamp(v.dot(axis), -L, L)
        return (v - axis * t).length - R
    }
}

final class PillWorld {
    var bodies: [Body] = []
    /// L'intérieur du sachet : gauche, haut, droite, bas.
    var left = 0.0, top = 0.0, right = 0.0, bottom = 0.0
    /// Le centre de la poche.
    var pocket = Vec.zero
    /// De combien le doigt étire la poche.
    var pull = Vec.zero
    var gravity = Vec(0, 1500)
    /// Le doigt qui pousse, ou rien.
    var finger: Vec?
    var asleep = false
    /// Taille commune : elle diminue quand la journée est chargée ou le sachet petit.
    var unit = 1.0
    private var calm = 0.0

    func wake() { asleep = false; calm = 0 }

    func step(_ dt: Double) {
        guard !asleep, dt > 0 else { return }
        let n = 10
        let h = min(dt, 1.0 / 30) / Double(n)
        for i in bodies.indices {
            bodies[i].scale.target = (bodies[i].pocket ? bodies[i].shape.pocketScale * pocketFit : 1) * unit
            bodies[i].scale.step(min(dt, 1.0 / 30))
        }
        for _ in 0..<n { substep(h) }
        var moving = finger != nil
        for b in bodies where b.vel.length > 6 || abs(b.spin) > 0.12 || !b.scale.settled { moving = true }
        calm = moving ? 0 : calm + dt
        if calm > 0.45 {
            asleep = true
            for i in bodies.indices { bodies[i].vel = .zero; bodies[i].spin = 0 }
        }
    }

    /// La poche suit la largeur du sachet ; la pilule aussi. Le tassement (`unit`) n'y joue pas.
    var pocketFit: Double { (right - left) / 347 / max(unit, 0.01) }

    private func substep(_ h: Double) {
        for i in bodies.indices {
            bodies[i].old = bodies[i].pos
            bodies[i].oldAngle = bodies[i].angle
            if bodies[i].pocket {
                // Tirée vers la poche par un ressort, bien plus raide quand on tire dessus.
                let to = pocket + pull - bodies[i].pos, held = pull.length > 0.5
                bodies[i].vel += (to * (held ? 1900 : 260) - bodies[i].vel * (held ? 78 : 26)) * h
                var goal = bodies[i].shape.pocketAngle * .pi / 180
                let turn = bodies[i].shape.half > 0 || bodies[i].shape == .round ? Double.pi : 2 * Double.pi
                goal += ((bodies[i].angle - goal) / turn).rounded() * turn
                bodies[i].spin += ((goal - bodies[i].angle) * 170 - bodies[i].spin * 22) * h
            } else {
                bodies[i].vel += gravity * h
            }
            bodies[i].pos += bodies[i].vel * h
            bodies[i].angle += bodies[i].spin * h
        }
        for i in bodies.indices {
            for j in (i + 1)..<max(i + 1, bodies.count) { collide(i, j) }
            if let f = finger { push(i, f, 24) }
        }
        for i in bodies.indices where !bodies[i].pocket { walls(i) }
        for i in bodies.indices {
            let k = bodies[i].pocket ? 1.0 : 1 - 2.2 * h
            var v = (bodies[i].pos - bodies[i].old) * (1 / h) * k
            let s = v.length
            if s > 2200 { v = v * (2200 / s) }
            // Écartée par celle qui descend dans la poche, une pilule fait un petit saut, sans traverser le sachet.
            if !bodies[i].pocket { v = Vec(clamp(v.x, -700, 700), max(v.y, -330)) }
            // Presque immobile : on l'arrête, sinon la pile grelotte.
            if !bodies[i].pocket && s < 14 { v = v * 0.90 }
            bodies[i].vel = v
            bodies[i].spin = clamp((bodies[i].angle - bodies[i].oldAngle) / h, -26, 26) * (bodies[i].pocket ? 1 : 1 - 4 * h)
        }
    }

    private func inverse(_ b: Body) -> (Double, Double) {
        if b.pocket { return (0, 0) }
        let r = b.R, l = b.L
        let m = r * (r + 1.3 * l)
        return (1 / m, 1 / (m * (0.5 * r * r + 0.55 * l * l + 0.3 * r * l)))
    }

    /// Écarte le corps `i` de `depth` le long de `n`, appuyé au point `at`.
    private func shift(_ i: Int, _ n: Vec, _ at: Vec, _ lambda: Double) {
        let (w, wi) = inverse(bodies[i])
        bodies[i].pos += n * (lambda * w)
        bodies[i].angle += (at - bodies[i].pos).cross(n) * lambda * wi
    }

    private func weight(_ i: Int, _ n: Vec, _ at: Vec) -> Double {
        let (w, wi) = inverse(bodies[i])
        let rn = (at - bodies[i].pos).cross(n)
        return w + rn * rn * wi
    }

    private func collide(_ i: Int, _ j: Int) {
        let a = bodies[i], b = bodies[j]
        let reach = a.R + a.L + b.R + b.L
        let d = b.pos - a.pos
        if d.dot(d) > reach * reach { return }
        let (p, q) = closest(a, b)
        var n = q - p
        var l = n.length
        if l < 0.01 { n = d.length > 0.01 ? d * (1 / d.length) : Vec(0, -1); l = 0 } else { n = n * (1 / l) }
        let depth = a.R + b.R - l
        if depth <= 0 { return }
        let at = p + n * (a.R - depth / 2)
        let wa = weight(i, n, at), wb = weight(j, n, at)
        if wa + wb <= 0 { return }
        let lambda = min(depth, 3) / (wa + wb)
        shift(i, n, at, -lambda)
        shift(j, n, at, lambda)
        // Frottement : une partie du glissement est retirée.
        rub(i, n, at); rub(j, n, at)
    }

    private func rub(_ i: Int, _ n: Vec, _ at: Vec) {
        if bodies[i].pocket { return }
        let t = Vec(-n.y, n.x)
        let slide = (bodies[i].pos - bodies[i].old).dot(t)
        bodies[i].pos -= t * (slide * 0.06)
        bodies[i].angle -= (bodies[i].angle - bodies[i].oldAngle) * 0.05
    }

    private func push(_ i: Int, _ f: Vec, _ r: Double) {
        if bodies[i].pocket { return }
        let b = bodies[i]
        let v = f - b.pos
        let p = b.pos + b.axis * clamp(v.dot(b.axis), -b.L, b.L)
        let d = p - f
        let l = d.length
        let depth = b.R + r - l
        if depth <= 0 { return }
        let n = l > 0.01 ? d * (1 / l) : Vec(0, -1)
        let w = weight(i, n, p)
        shift(i, n, p, min(depth, 6) / w)
    }

    private func walls(_ i: Int) {
        for (n, wall) in [(Vec(0, -1), -bottom), (Vec(1, 0), left), (Vec(-1, 0), -right), (Vec(0, 1), top)] {
            for side in [-1.0, 1.0] {
                let b = bodies[i]
                if side > 0 && b.L < 0.01 { continue }
                let e = b.pos + b.axis * (b.L * side)
                let depth = wall + b.R - e.dot(n)
                if depth <= 0 { continue }
                let at = e - n * b.R
                shift(i, n, at, min(depth, 12) / weight(i, n, at))
                if n.y != 0 { rub(i, n, at) }
            }
        }
    }

    /// Les deux points les plus proches de deux segments.
    private func closest(_ a: Body, _ b: Body) -> (Vec, Vec) {
        let u = a.axis, v = b.axis
        let r = a.pos - b.pos
        let c = u.dot(v), d = u.dot(r), e = v.dot(r)
        let det = 1 - c * c
        var s = det > 1e-6 ? clamp((c * e - d) / det, -a.L, a.L) : 0
        var t = clamp(e + s * c, -b.L, b.L)
        s = clamp(t * c - d, -a.L, a.L)
        t = clamp(e + s * c, -b.L, b.L)
        return (a.pos + u * s, b.pos + v * t)
    }

    /// Fait avancer d'un coup jusqu'au repos (premier affichage, captures).
    func settle() {
        wake()
        for _ in 0..<420 where !asleep { step(1.0 / 60) }
    }
}

// MARK: - Les billes de la composition

struct Bead {
    var column: Int
    var pos: Vec
    var old: Vec
    /// 0 : pas encore sortie ; 1 : en vol ; 2 : dans le sachet ; 3 : revenue.
    var state = 0
    var time: Double
    var from = Vec.zero
}

final class BeadWorld {
    struct Column { var x0: Double; var x1: Double; var total: Int; var landed = 0; var percent: Double }
    var columns: [Column] = []
    var beads: [Bead] = []
    var radius = 5.7
    var top = 0.0
    var bottom = 0.0
    var source = Vec.zero
    var finger: Vec?
    var clock = 0.0
    var closing = false
    private(set) var asleep = true
    private var calm = 0.0

    /// Prépare les billes : `percents` donne le remplissage voulu, 100 % arrivant au trait.
    func fill(rects: [(Double, Double)], top: Double, bottom: Double, line: Double, percents: [Double], source: Vec) {
        self.top = top
        self.bottom = bottom
        self.source = source
        columns = []
        beads = []
        clock = 0
        closing = false
        asleep = false
        calm = 0
        let width = (rects.first?.1 ?? 90) - (rects.first?.0 ?? 0)
        radius = clamp(width / 16.2, 5.2, 8.2)
        for (i, r) in rects.enumerated() {
            let full = (r.1 - r.0) * (bottom - line) * 0.86 / (Double.pi * radius * radius)
            // Au-delà du haut du sachet, il est plein.
            let most = (bottom - top - radius * 1.5) / (bottom - line)
            let n = max(percents[i] > 0 ? 1 : 0, Int((full * min(percents[i] / 100, most * 0.97)).rounded()))
            columns.append(Column(x0: r.0, x1: r.1, total: n, percent: percents[i]))
            for k in 0..<n {
                beads.append(Bead(column: i, pos: source, old: source, time: 0.05 + 1.15 * Double(k) / Double(max(n, 24))))
            }
        }
    }

    /// Les billes retournent dans la pilule, les plus hautes d'abord.
    func close() {
        guard !closing else { return }
        closing = true
        asleep = false
        clock = 0
        for i in columns.indices {
            let mine = beads.indices.filter { beads[$0].column == i }
            let inside = mine.filter { beads[$0].state == 2 }.sorted { beads[$0].pos.y < beads[$1].pos.y }
            for (k, b) in inside.enumerated() { beads[b].time = 0.42 * Double(k) / Double(max(inside.count, 1)) }
            for b in mine where beads[b].state < 2 { beads[b].state = 3 }
        }
    }

    var emptied: Bool { closing && beads.allSatisfy { $0.state == 3 } }
    func wake() { if !beads.isEmpty { asleep = false; calm = 0 } }

    func percent(_ i: Int) -> Double {
        let c = columns[i]
        return c.total == 0 ? c.percent : c.percent * Double(c.landed) / Double(c.total)
    }

    private let flight = 0.40

    func step(_ dt: Double) {
        guard !asleep, dt > 0 else { return }
        let h0 = min(dt, 1.0 / 30)
        clock += h0
        for i in beads.indices {
            let c = columns[beads[i].column]
            let mid = (c.x0 + c.x1) / 2
            if !closing {
                if beads[i].state == 0 && clock >= beads[i].time { beads[i].state = 1 }
                if beads[i].state == 1 {
                    let t = (clock - beads[i].time) / flight
                    let jitter = (Double((i * 7919) % 101) / 100 - 0.5) * (c.x1 - c.x0 - radius * 2.4)
                    let to = Vec(mid + jitter, top + radius)
                    let side = mid - source.x
                    let c1 = Vec(source.x + side * 0.62, source.y + 4 + Double((i * 31) % 17))
                    let p = bezier(source, c1, to, min(t, 1))
                    if t >= 1 {
                        beads[i].state = 2
                        beads[i].pos = to
                        beads[i].old = to - Vec(side * 0.004, 4.2)
                        columns[beads[i].column].landed += 1
                    } else { beads[i].pos = p }
                }
            } else if beads[i].state == 2 && clock >= beads[i].time {
                beads[i].state = 1
                beads[i].from = beads[i].pos
                beads[i].time = clock
                columns[beads[i].column].landed -= 1
            } else if beads[i].state == 1 {
                let t = (clock - beads[i].time) / 0.30
                let f = beads[i].from
                beads[i].pos = bezier(f, Vec(f.x * 0.75 + source.x * 0.25, min(top - 12, f.y)), source, min(t * t * (3 - 2 * t), 1))
                if t >= 1 { beads[i].state = 3 }
            }
        }
        let n = 4
        let h = h0 / Double(n)
        for _ in 0..<n { substep(h) }
        var fastest = 0.0
        for b in beads where b.state == 2 { fastest = max(fastest, (b.pos - b.old).length / h) }
        let busy = finger != nil || fastest > 14 || beads.contains { $0.state == 1 || (!closing && $0.state == 0) } || (closing && !emptied)
        calm = busy ? 0 : calm + dt
        if calm > 0.35 { asleep = true }
    }

    private func bezier(_ a: Vec, _ b: Vec, _ c: Vec, _ t: Double) -> Vec {
        let u = 1 - t
        return a * (u * u) + b * (2 * u * t) + c * (t * t)
    }

    private func substep(_ h: Double) {
        let g = 1500 * h * h
        for i in beads.indices where beads[i].state == 2 {
            var v = (beads[i].pos - beads[i].old) * 0.992
            let l = v.length
            if l > radius * 0.9 { v = v * (radius * 0.9 / l) }
            if l < 0.035 { v = v * 0.4 }
            beads[i].old = beads[i].pos
            beads[i].pos += v
            beads[i].pos.y += g
        }
        // Une grille par sachet, pour ne comparer que des voisines.
        let cell = radius * 2
        for (ci, c) in columns.enumerated() {
            let cols = max(1, Int(((c.x1 - c.x0) / cell).rounded(.up)) + 1)
            let rows = max(1, Int(((bottom - top) / cell).rounded(.up)) + 3)
            var heads = [Int](repeating: -1, count: cols * rows)
            var next = [Int](repeating: -1, count: beads.count)
            func place(_ p: Vec) -> (Int, Int) {
                (min(cols - 1, max(0, Int((p.x - c.x0) / cell))), min(rows - 1, max(0, Int((p.y - top) / cell) + 1)))
            }
            for i in beads.indices where beads[i].state == 2 && beads[i].column == ci {
                let (x, y) = place(beads[i].pos)
                next[i] = heads[y * cols + x]
                heads[y * cols + x] = i
            }
            for _ in 0..<2 {
                for y in stride(from: rows - 1, through: 0, by: -1) {
                    for x in 0..<cols {
                        var i = heads[y * cols + x]
                        while i >= 0 {
                            for (dx, dy) in [(0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] {
                                let nx = x + dx, ny = y + dy
                                if nx < 0 || nx >= cols || ny >= rows { continue }
                                var j = dx == 0 && dy == 0 ? next[i] : heads[ny * cols + nx]
                                while j >= 0 {
                                    let d = beads[j].pos - beads[i].pos
                                    let l2 = d.dot(d)
                                    if l2 < cell * cell && l2 > 1e-9 {
                                        let l = l2.squareRoot()
                                        let fix = d * ((cell - l) * 0.5 / l)
                                        beads[i].pos -= fix
                                        beads[j].pos += fix
                                    }
                                    j = next[j]
                                }
                            }
                            i = next[i]
                        }
                    }
                }
                for i in beads.indices where beads[i].state == 2 && beads[i].column == ci {
                    if let f = finger {
                        let d = beads[i].pos - f
                        let l = d.length, r = radius + 15
                        if l < r && l > 0.01 { beads[i].pos += d * (min(r - l, 4) / l) }
                    }
                    beads[i].pos.x = clamp(beads[i].pos.x, c.x0 + radius, c.x1 - radius)
                    if beads[i].pos.y > bottom - radius { beads[i].pos.y = bottom - radius }
                    if beads[i].pos.y < top + radius { beads[i].pos.y = top + radius }
                }
            }
        }
    }
}

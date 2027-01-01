import Foundation

// Les pièces dans le porte-monnaie : des disques qui tombent, se cognent, roulent sur le fond et se tassent.
// Repris de la physique d'Hélium (helium/Helium/Physics.swift) : positions corrigées à chaque petit pas (PBD).
// Rien d'autre que Foundation : ce fichier sert aussi aux essais (Tests/main.swift).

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

/// Les pièces du porte-monnaie : le dollar doré et les quatre pièces en cents.
enum Coin: Int, CaseIterable {
    case penny = 1, nickel = 5, dime = 10, quarter = 25, dollar = 100

    /// Rayon dans le porte-monnaie, en points (porte-monnaie de 360 points de large).
    var radius: Double {
        switch self {
        case .penny: return 13
        case .nickel: return 14.5
        case .dime: return 11.5
        case .quarter: return 17
        case .dollar: return 19.5
        }
    }
    var rgb: (Double, Double, Double) {
        switch self {
        case .penny: return (0.86, 0.56, 0.34)
        case .dollar: return (1.0, 0.80, 0.25)
        default: return (0.80, 0.82, 0.86)
        }
    }
    /// Ce qui est frappé dessus : sa valeur en cents, ou 0 pour le « $ » du dollar.
    var strike: Double { self == .dollar ? 0 : Double(rawValue) }
    /// Le numéro de la pièce de monnaie dans le shader.
    static let kind = 6.0
}

struct Body {
    var id: Int
    var coin: Coin
    var pos: Vec
    var angle: Double
    var vel = Vec.zero
    var spin = 0.0
    var scale = Spring(1)
    /// De combien le plastique épouse la pièce (0 à 1).
    var wrap = 1.0
    /// Elle entre par la fermeture éclair : le haut du porte-monnaie ne la retient pas encore.
    var entering = false
    var old = Vec.zero
    var oldAngle = 0.0

    var R: Double { coin.radius * scale.value }
    /// Distance d'un point au bord (négative dedans).
    func distance(_ p: Vec) -> Double { (p - pos).length - R }
}

final class CoinWorld {
    var bodies: [Body] = []
    /// L'intérieur du sachet : gauche, haut, droite, bas.
    var left = 0.0, top = 0.0, right = 0.0, bottom = 0.0
    /// Le rayon des deux coins du bas, arrondis.
    var corner = 0.0
    /// Le porte-monnaie est plus étroit en haut : le haut et la hauteur de son cadre (0 : des parois droites).
    var flareTop = 0.0, flareHeight = 0.0

    /// La demi-largeur de l'intérieur à la hauteur y. Le même évasement que dans le shader (Shaders.metal, `bag`).
    func half(_ y: Double) -> Double {
        let full = (right - left) / 2
        guard flareHeight > 0 else { return full }
        return (full + CoinWorld.rim) * mix(0.80, 1, smooth(0, 0.62, (y - flareTop) / flareHeight)) - CoinWorld.rim
    }
    /// La largeur du galon cousu autour du porte-monnaie.
    static let rim = 9.5
    var gravity = Vec(0, 1500)
    /// Le doigt qui pousse, ou rien.
    var finger: Vec?
    var asleep = false
    /// Taille commune : elle suit la taille du sachet.
    var unit = 1.0
    private var calm = 0.0

    func wake() { asleep = false; calm = 0 }

    func step(_ dt: Double) {
        guard !asleep, dt > 0 else { return }
        let n = 10
        let h = min(dt, 1.0 / 30) / Double(n)
        for i in bodies.indices {
            bodies[i].scale.target = unit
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

    private func substep(_ h: Double) {
        for i in bodies.indices {
            bodies[i].old = bodies[i].pos
            bodies[i].oldAngle = bodies[i].angle
            bodies[i].vel += gravity * h
            bodies[i].pos += bodies[i].vel * h
            bodies[i].angle += bodies[i].spin * h
        }
        for i in bodies.indices {
            for j in (i + 1)..<max(i + 1, bodies.count) { collide(i, j) }
            if let f = finger { push(i, f, 24) }
        }
        for i in bodies.indices {
            // Contre une paroi, la pièce roule de ce qu'elle a vraiment avancé : posée, elle ne tourne pas.
            if let t = walls(i) {
                let roll = (bodies[i].pos - bodies[i].old).dot(t) * 0.8 / max(bodies[i].R, 1)
                bodies[i].angle = bodies[i].oldAngle + mix(bodies[i].angle - bodies[i].oldAngle, roll, 0.5)
            }
        }
        for i in bodies.indices {
            var v = (bodies[i].pos - bodies[i].old) * (1 / h) * (1 - 2.2 * h)
            let s = v.length
            if s > 2200 { v = v * (2200 / s) }
            // Écartée par une voisine, une pièce fait un petit saut, sans traverser le sachet.
            v = Vec(clamp(v.x, -700, 700), max(v.y, -330))
            // Presque immobile : on l'arrête, sinon la pile grelotte.
            if s < 14 { v = v * 0.90 }
            bodies[i].vel = v
            bodies[i].spin = clamp((bodies[i].angle - bodies[i].oldAngle) / h, -26, 26) * (1 - 4 * h)
        }
    }

    /// Une grosse pièce pèse plus : elle bouge moins quand une petite la pousse.
    private func inverse(_ b: Body) -> Double { 1 / (b.R * b.R) }

    private func collide(_ i: Int, _ j: Int) {
        let a = bodies[i], b = bodies[j]
        let reach = a.R + b.R
        let d = b.pos - a.pos
        let l2 = d.dot(d)
        if l2 > reach * reach { return }
        let l = l2.squareRoot()
        let n = l > 0.01 ? d * (1 / l) : Vec(0, -1)
        let depth = reach - l
        if depth <= 0 { return }
        let wa = inverse(a), wb = inverse(b)
        let lambda = min(depth, 3) / (wa + wb)
        bodies[i].pos -= n * (lambda * wa)
        bodies[j].pos += n * (lambda * wb)
        // Frottement : une partie du glissement est retirée.
        rub(i, n); rub(j, n)
        bodies[i].angle -= (bodies[i].angle - bodies[i].oldAngle) * 0.05
        bodies[j].angle -= (bodies[j].angle - bodies[j].oldAngle) * 0.05
    }

    /// Frottement contre une surface de normale `n`.
    private func rub(_ i: Int, _ n: Vec) {
        let t = Vec(-n.y, n.x)
        let slide = (bodies[i].pos - bodies[i].old).dot(t)
        bodies[i].pos -= t * (slide * 0.06)
    }

    private func push(_ i: Int, _ f: Vec, _ r: Double) {
        let b = bodies[i]
        let d = b.pos - f
        let l = d.length
        let depth = b.R + r - l
        if depth <= 0 { return }
        let n = l > 0.01 ? d * (1 / l) : Vec(0, -1)
        bodies[i].pos += n * min(depth, 6)
    }

    /// Garde la pièce dans le sachet. Rend la direction dans laquelle elle roule si elle touche une paroi (le fond d'abord).
    private func walls(_ i: Int) -> Vec? {
        var along: Vec?
        if bodies[i].entering && bodies[i].pos.y - bodies[i].R >= top { bodies[i].entering = false }
        let mid = (left + right) / 2, hw = half(bodies[i].pos.y)
        for (k, (n, wall)) in [(Vec(0, 1), top), (Vec(-1, 0), -(mid + hw)), (Vec(1, 0), mid - hw), (Vec(0, -1), -bottom)].enumerated() {
            if k == 0 && bodies[i].entering { continue }
            let b = bodies[i]
            let depth = wall + b.R - b.pos.dot(n)
            if depth <= 0 { continue }
            bodies[i].pos += n * min(depth, 12)
            rub(i, n)
            along = Vec(-n.y, n.x)
        }
        // Les deux coins du bas sont ronds : la pièce y roule le long de l'arc.
        let b = bodies[i]
        let reach = corner - b.R
        if reach > 0, b.pos.y > bottom - corner {
            let cx = b.pos.x < left + corner ? left + corner : b.pos.x > right - corner ? right - corner : nil
            if let cx {
                let d = b.pos - Vec(cx, bottom - corner)
                let l = d.length
                if l > reach {
                    let n = d * (-1 / l)
                    bodies[i].pos += n * min(l - reach, 12)
                    rub(i, n)
                    along = Vec(-n.y, n.x)
                }
            }
        }
        return along
    }

    /// Fait avancer d'un coup jusqu'au repos (premier affichage, captures).
    func settle() {
        wake()
        for _ in 0..<600 where !asleep { step(1.0 / 60) }
        asleep = true
        for i in bodies.indices { bodies[i].vel = .zero; bodies[i].spin = 0 }
    }

    /// Pose les pièces au fond, en rangées, dans un ordre mêlé : presque au repos déjà. `settle()` finit le travail.
    func stack(_ coins: [Coin], firstID: Int = 0) {
        bodies = []
        let order = coins.enumerated().sorted { ($0.offset * 7 + 3) % 5 < ($1.offset * 7 + 3) % 5 || (($0.offset * 7 + 3) % 5 == ($1.offset * 7 + 3) % 5 && $0.offset < $1.offset) }
        var y = bottom, x = left + corner * 0.35, rowR = 0.0
        for (k, item) in order.enumerated() {
            let r = item.element.radius * unit
            if x + 2 * r > right - corner * 0.35, rowR > 0 {
                y -= rowR * 1.8
                x = left + corner * 0.5 + r
                rowR = 0
            }
            rowR = max(rowR, r)
            var b = Body(id: firstID + k, coin: item.element, pos: Vec(x + r, max(y - r, top + r)), angle: Double((k * 7919) % 628) / 100)
            if corner > r, b.pos.y > bottom - corner {
                // Dans un coin rond, la pièce remonte le long de l'arc.
                let cx = b.pos.x < left + corner ? left + corner : b.pos.x > right - corner ? right - corner : b.pos.x
                let dx = abs(b.pos.x - cx), reach = corner - r
                if dx > 0 { b.pos.y = min(b.pos.y, bottom - corner + (max(reach * reach - dx * dx, 0)).squareRoot()) }
            }
            b.scale.jump(unit)
            bodies.append(b)
            x += 2 * r + 0.6
        }
        wake()
    }
}

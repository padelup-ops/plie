import Foundation

// Le dessin du jeu ne dépend d'aucune bibliothèque d'affichage : tout est une liste de formes (des tracés remplis
// ou cernés) et de textes, en points d'écran. L'app la rend dans un Canvas de SwiftUI ; l'outil d'aperçu
// (tools/apercu) l'écrit en SVG. Le même code dessine donc sur l'iPhone et sur la machine qui prépare les images.

/// Une couleur, composantes de 0 à 1.
struct Ink: Equatable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1

    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// Une couleur écrite comme sur le web : 0xC9652B.
    init(hex: Int, _ a: Double = 1) {
        self.init(Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255, a)
    }

    func alpha(_ value: Double) -> Ink {
        Ink(r, g, b, a * value)
    }

    func mixed(_ other: Ink, _ t: Double) -> Ink {
        Ink(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t, a + (other.a - a) * t)
    }
}

/// Un point ou un vecteur du plan.
struct Vec: Equatable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    static let zero = Vec(0, 0)

    static func + (a: Vec, b: Vec) -> Vec { Vec(a.x + b.x, a.y + b.y) }
    static func - (a: Vec, b: Vec) -> Vec { Vec(a.x - b.x, a.y - b.y) }
    static func * (a: Vec, k: Double) -> Vec { Vec(a.x * k, a.y * k) }

    var length: Double { (x * x + y * y).squareRoot() }

    var unit: Vec {
        let l = length
        return l > 1e-9 ? Vec(x / l, y / l) : Vec(1, 0)
    }

    /// Le même vecteur tourné d'un quart de tour (sens trigonométrique, y vers le haut).
    var normal: Vec { Vec(-y, x) }

    func rotated(_ angle: Double) -> Vec {
        let c = cos(angle), s = sin(angle)
        return Vec(x * c - y * s, x * s + y * c)
    }

    func lerp(_ other: Vec, _ t: Double) -> Vec {
        Vec(x + (other.x - x) * t, y + (other.y - y) * t)
    }

    static func polar(_ angle: Double, _ radius: Double) -> Vec {
        Vec(cos(angle) * radius, sin(angle) * radius)
    }
}

/// Un morceau de tracé.
enum Seg: Equatable {
    case move(Vec)
    case line(Vec)
    case quad(Vec, Vec)          // point de contrôle, arrivée
    case cubic(Vec, Vec, Vec)    // deux points de contrôle, arrivée
    case close
}

/// Un tracé : une suite de segments.
struct Trace: Equatable {
    var segs: [Seg] = []

    init() {}

    init(polygon points: [Vec], closed: Bool = true) {
        guard let first = points.first else { return }
        segs.append(.move(first))
        for p in points.dropFirst() { segs.append(.line(p)) }
        if closed { segs.append(.close) }
    }

    mutating func move(_ p: Vec) { segs.append(.move(p)) }
    mutating func line(_ p: Vec) { segs.append(.line(p)) }
    mutating func quad(_ c: Vec, _ p: Vec) { segs.append(.quad(c, p)) }
    mutating func cubic(_ c1: Vec, _ c2: Vec, _ p: Vec) { segs.append(.cubic(c1, c2, p)) }
    mutating func close() { segs.append(.close) }

    mutating func add(_ other: Trace) { segs.append(contentsOf: other.segs) }

    /// Une ellipse, en quatre courbes.
    static func ellipse(_ c: Vec, _ rx: Double, _ ry: Double) -> Trace {
        let k = 0.5522847498
        var t = Trace()
        t.move(Vec(c.x + rx, c.y))
        t.cubic(Vec(c.x + rx, c.y + ry * k), Vec(c.x + rx * k, c.y + ry), Vec(c.x, c.y + ry))
        t.cubic(Vec(c.x - rx * k, c.y + ry), Vec(c.x - rx, c.y + ry * k), Vec(c.x - rx, c.y))
        t.cubic(Vec(c.x - rx, c.y - ry * k), Vec(c.x - rx * k, c.y - ry), Vec(c.x, c.y - ry))
        t.cubic(Vec(c.x + rx * k, c.y - ry), Vec(c.x + rx, c.y - ry * k), Vec(c.x + rx, c.y))
        t.close()
        return t
    }

    static func circle(_ c: Vec, _ r: Double) -> Trace {
        ellipse(c, r, r)
    }

    static func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Trace {
        Trace(polygon: [Vec(x, y), Vec(x + w, y), Vec(x + w, y + h), Vec(x, y + h)])
    }

    /// Un membre : deux ronds de rayons différents et la peau tendue entre les deux, d'un seul contour
    /// (des morceaux superposés se troueraient l'un l'autre au remplissage).
    static func limb(_ a: Vec, _ ra: Double, _ b: Vec, _ rb: Double) -> Trace {
        let d = b - a
        guard d.length > 1e-6 else { return Trace.circle(a, max(ra, rb)) }
        let base = atan2(d.y, d.x)
        var points: [Vec] = []
        let steps = 7
        // Le dos du premier rond, puis le devant du second.
        for i in 0...steps {
            points.append(a + Vec.polar(base + Double.pi / 2 + Double.pi * Double(i) / Double(steps), ra))
        }
        for i in 0...steps {
            points.append(b + Vec.polar(base - Double.pi / 2 + Double.pi * Double(i) / Double(steps), rb))
        }
        return Trace(polygon: points)
    }

    /// Une ligne brisée ouverte.
    static func path(_ points: [Vec]) -> Trace {
        Trace(polygon: points, closed: false)
    }

    /// Une courbe douce qui passe par les milieux des côtés d'un polygone fermé (les sommets servent de points de contrôle).
    static func blob(_ points: [Vec]) -> Trace {
        var t = Trace()
        let n = points.count
        guard n >= 3 else { return t }
        t.move(points[n - 1].lerp(points[0], 0.5))
        for i in 0..<n {
            t.quad(points[i], points[i].lerp(points[(i + 1) % n], 0.5))
        }
        t.close()
        return t
    }

    /// Une courbe douce ouverte qui passe par tous les points donnés.
    static func curve(_ points: [Vec]) -> Trace {
        var t = Trace()
        guard points.count >= 2 else { return t }
        t.move(points[0])
        if points.count == 2 {
            t.line(points[1])
            return t
        }
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            t.cubic(p1 + (p2 - p0) * (1.0 / 6), p2 - (p3 - p1) * (1.0 / 6), p2)
        }
        return t
    }

    func mapped(_ f: (Vec) -> Vec) -> Trace {
        var t = Trace()
        t.segs.reserveCapacity(segs.count)
        for s in segs {
            switch s {
            case .move(let p): t.segs.append(.move(f(p)))
            case .line(let p): t.segs.append(.line(f(p)))
            case .quad(let c, let p): t.segs.append(.quad(f(c), f(p)))
            case .cubic(let c1, let c2, let p): t.segs.append(.cubic(f(c1), f(c2), f(p)))
            case .close: t.segs.append(.close)
            }
        }
        return t
    }
}

/// Une transformation affine du plan.
struct Affine: Equatable {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0

    static let identity = Affine()

    func apply(_ p: Vec) -> Vec {
        Vec(a * p.x + c * p.y + tx, b * p.x + d * p.y + ty)
    }

    /// La transformation `inner`, puis celle-ci.
    func after(_ inner: Affine) -> Affine {
        Affine(a: a * inner.a + c * inner.b, b: b * inner.a + d * inner.b,
               c: a * inner.c + c * inner.d, d: b * inner.c + d * inner.d,
               tx: a * inner.tx + c * inner.ty + tx, ty: b * inner.tx + d * inner.ty + ty)
    }

    static func translation(_ v: Vec) -> Affine {
        Affine(a: 1, b: 0, c: 0, d: 1, tx: v.x, ty: v.y)
    }

    static func rotation(_ angle: Double) -> Affine {
        let co = cos(angle), si = sin(angle)
        return Affine(a: co, b: si, c: -si, d: co, tx: 0, ty: 0)
    }

    static func scale(_ sx: Double, _ sy: Double) -> Affine {
        Affine(a: sx, b: 0, c: 0, d: sy, tx: 0, ty: 0)
    }
}

/// Ce qu'il y a à dessiner, dans l'ordre.
enum Mark {
    case fill(Trace, Ink)
    case stroke(Trace, Ink, Double)                      // tracé, couleur, épaisseur en points
    case text(String, Vec, Double, Ink, Bool)            // texte centré sur le point, taille, couleur, gras
}

/// Le crayon : il range les formes dans la liste après les avoir placées (transformation locale, puis mise à l'écran).
struct Pen {
    var marks: [Mark] = []
    /// Les transformations locales, de la plus ancienne à la plus récente.
    private var stack: [Affine] = [.identity]
    /// Du repère du dessin vers les points de l'écran.
    var toScreen: (Vec) -> Vec = { $0 }
    /// Combien de points d'écran vaut une unité du dessin (pour les épaisseurs de trait).
    var unit = 1.0

    init() {}

    private var current: Affine { stack[stack.count - 1] }

    mutating func push(_ t: Affine) {
        stack.append(current.after(t))
    }

    mutating func pop() {
        if stack.count > 1 { stack.removeLast() }
    }

    private func place(_ t: Trace) -> Trace {
        let m = current
        let f = toScreen
        return t.mapped { f(m.apply($0)) }
    }

    mutating func fill(_ t: Trace, _ ink: Ink) {
        marks.append(.fill(place(t), ink))
    }

    /// `width` est en unités du repère local : un trait dessiné dans un repère agrandi s'épaissit avec lui.
    mutating func stroke(_ t: Trace, _ ink: Ink, _ width: Double) {
        let m = current
        let grow = abs(m.a * m.d - m.b * m.c).squareRoot()
        marks.append(.stroke(place(t), ink, max(0.5, width * grow * unit)))
    }

    /// `size` est en unités du dessin.
    mutating func text(_ s: String, at p: Vec, size: Double, _ ink: Ink, bold: Bool = true) {
        marks.append(.text(s, toScreen(current.apply(p)), size * unit, ink, bold))
    }
}

/// Un tirage au sort qui donne toujours la même suite : les taches de l'argile et les bosses du rocher ne bougent pas
/// d'une image à l'autre.
struct Dice {
    private var state: UInt64

    init(_ seed: UInt64) {
        state = seed &* 0x9E3779B97F4A7C15 &+ 0xD1B54A32D192ED03
    }

    mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state % 1_000_000) / 1_000_000
    }

    mutating func range(_ a: Double, _ b: Double) -> Double {
        a + (b - a) * next()
    }
}

func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    min(max(v, lo), hi)
}

func smoothstep(_ t: Double) -> Double {
    let x = clamp(t, 0, 1)
    return x * x * (3 - 2 * x)
}

func mix(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

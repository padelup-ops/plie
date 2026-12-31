import Foundation

// Un pinceau très simple, pour que le décor (Road.swift) se dessine aussi bien dans l'appli (Canvas) que dans un fichier
// image sur n'importe quel ordinateur (tools/apercu). Aucun écran ici : seulement des formes, des couleurs et du texte.

struct Spot: Equatable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

struct Outline {
    enum Step { case move(Spot), line(Spot), quad(Spot, Spot), curve(Spot, Spot, Spot), close, box(Double, Double, Double, Double, Double), oval(Double, Double, Double, Double) }
    var steps: [Step] = []

    static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 0) -> Outline { Outline(steps: [.box(x, y, w, h, r)]) }
    static func disc(_ x: Double, _ y: Double, _ r: Double) -> Outline { Outline(steps: [.oval(x - r, y - r, 2 * r, 2 * r)]) }
    static func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Outline { Outline(steps: [.oval(x, y, w, h)]) }
    static func poly(_ p: [Spot]) -> Outline { Outline(steps: [.move(p[0])] + p.dropFirst().map { .line($0) } + [.close]) }
    static func line(_ a: Spot, _ b: Spot) -> Outline { Outline(steps: [.move(a), .line(b)]) }
}

struct Tint {
    var hex: UInt32
    var alpha = 1.0
    var at = 0.0
    init(_ hex: UInt32, _ alpha: Double = 1, at: Double = 0) { self.hex = hex; self.alpha = alpha; self.at = at }

    /// Le mélange de deux couleurs, pour faire passer l'heure de la journée.
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func part(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return UInt32(min(255, max(0, (x + (y - x) * t).rounded()))) << shift
        }
        return part(16) | part(8) | part(0)
    }
}

enum Ink {
    case flat(Tint)
    case fade([Tint], Spot, Spot)
    case glow([Tint], Spot, Double)
    static func hex(_ h: UInt32, _ alpha: Double = 1) -> Ink { .flat(Tint(h, alpha)) }
}

protocol Brush {
    mutating func fill(_ o: Outline, _ ink: Ink)
    mutating func stroke(_ o: Outline, _ ink: Ink, _ width: Double, dash: [Double], phase: Double)
    /// `width` : largeur à ne pas dépasser, le texte rétrécit s'il le faut. `lead` : calé à gauche au lieu d'être centré.
    mutating func text(_ s: String, _ at: Spot, _ size: Double, _ ink: Ink, width: Double?, lead: Bool)
    mutating func group(x: Double, y: Double, sx: Double, sy: Double, turn: Double, alpha: Double, _ body: (inout Self) -> Void)
}

extension Brush {
    mutating func stroke(_ o: Outline, _ ink: Ink, _ width: Double) { stroke(o, ink, width, dash: [], phase: 0) }
    mutating func text(_ s: String, _ at: Spot, _ size: Double, _ ink: Ink, width: Double? = nil) { text(s, at, size, ink, width: width, lead: false) }
    mutating func at(_ x: Double, _ y: Double, scale: Double = 1, turn: Double = 0, alpha: Double = 1, _ body: (inout Self) -> Void) {
        group(x: x, y: y, sx: scale, sy: scale, turn: turn, alpha: alpha, body)
    }
}

/// Les mouvements. Chaque valeur ne dépend que du temps : une image peut être refaite à l'identique.
enum Move {
    static func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
    /// L'avancement entre deux instants, de 0 à 1.
    static func part(_ t: Double, _ from: Double, _ length: Double) -> Double { clamp((t - from) / length) }
    static func ease(_ v: Double) -> Double { let c = clamp(v); return c * c * (3 - 2 * c) }
    /// Un ressort : dépasse un peu, puis se pose.
    static func spring(_ t: Double, _ bounce: Double = 1) -> Double { t <= 0 ? 0 : 1 - exp(-7 * t) * cos(11 * t * bounce) }
    static func between(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
}

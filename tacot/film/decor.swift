import Foundation

// Film promo : dessine le décor dans des fichiers SVG, pour le voir sans iPhone. Usage : apercu <dossier>, puis ouvrir les fichiers.

struct SVGBrush: Brush {
    final class Page { var body = "", defs = "", count = 0 }
    let page: Page
    private func n(_ v: Double) -> String { String(format: "%.2f", v) }
    private func color(_ t: Tint) -> String { "#" + String(format: "%06X", t.hex) }
    private func path(_ o: Outline) -> String {
        o.steps.map { s in
            switch s {
            case .move(let p): return "M\(n(p.x)) \(n(p.y))"
            case .line(let p): return "L\(n(p.x)) \(n(p.y))"
            case .quad(let c, let p): return "Q\(n(c.x)) \(n(c.y)) \(n(p.x)) \(n(p.y))"
            case .curve(let c, let d, let p): return "C\(n(c.x)) \(n(c.y)) \(n(d.x)) \(n(d.y)) \(n(p.x)) \(n(p.y))"
            case .close: return "Z"
            case .box(let x, let y, let w, let h, let r0):
                let r = min(r0, w / 2, h / 2)
                return "M\(n(x + r)) \(n(y))h\(n(w - 2 * r))a\(n(r)) \(n(r)) 0 0 1 \(n(r)) \(n(r))v\(n(h - 2 * r))a\(n(r)) \(n(r)) 0 0 1 \(n(-r)) \(n(r))h\(n(2 * r - w))a\(n(r)) \(n(r)) 0 0 1 \(n(-r)) \(n(-r))v\(n(2 * r - h))a\(n(r)) \(n(r)) 0 0 1 \(n(r)) \(n(-r))Z"
            case .oval(let x, let y, let w, let h): return "M\(n(x)) \(n(y + h / 2))a\(n(w / 2)) \(n(h / 2)) 0 1 1 \(n(w)) 0a\(n(w / 2)) \(n(h / 2)) 0 1 1 \(n(-w)) 0Z"
            }
        }.joined()
    }
    private func paint(_ ink: Ink, _ what: String) -> String {
        func stops(_ l: [Tint]) -> String { l.map { "<stop offset=\"\($0.at)\" stop-color=\"\(color($0))\" stop-opacity=\"\(n($0.alpha))\"/>" }.joined() }
        page.count += 1
        let id = "i\(page.count)"
        switch ink {
        case .flat(let t): return "\(what)=\"\(color(t))\" \(what)-opacity=\"\(n(t.alpha))\""
        case .fade(let l, let a, let z): page.defs += "<linearGradient id=\"\(id)\" gradientUnits=\"userSpaceOnUse\" x1=\"\(n(a.x))\" y1=\"\(n(a.y))\" x2=\"\(n(z.x))\" y2=\"\(n(z.y))\">\(stops(l))</linearGradient>"
        case .glow(let l, let c, let r): page.defs += "<radialGradient id=\"\(id)\" gradientUnits=\"userSpaceOnUse\" cx=\"\(n(c.x))\" cy=\"\(n(c.y))\" r=\"\(n(r))\">\(stops(l))</radialGradient>"
        }
        return "\(what)=\"url(#\(id))\""
    }
    mutating func fill(_ o: Outline, _ ink: Ink) { page.body += "<path d=\"\(path(o))\" \(paint(ink, "fill"))/>\n" }
    mutating func stroke(_ o: Outline, _ ink: Ink, _ width: Double, dash: [Double], phase: Double) {
        page.body += "<path d=\"\(path(o))\" fill=\"none\" stroke-linecap=\"\(dash.isEmpty ? "round" : "butt")\" stroke-linejoin=\"round\" stroke-width=\"\(n(width))\" stroke-dasharray=\"\(dash.map(n).joined(separator: " "))\" stroke-dashoffset=\"\(n(phase))\" \(paint(ink, "stroke"))/>\n"
    }
    mutating func text(_ s: String, _ at: Spot, _ size: Double, _ ink: Ink, width: Double?, lead: Bool) {
        // La largeur réelle du lettrage d'Apple n'existe pas ici : on l'estime.
        let guess = Double(s.count) * size * 0.5, k = min(1, (width ?? .infinity) / guess)
        page.body += "<text x=\"\(n(at.x))\" y=\"\(n(at.y))\" font-size=\"\(n(size * k))\" text-anchor=\"\(lead ? "start" : "middle")\" dominant-baseline=\"central\" \(paint(ink, "fill"))>\(s)</text>\n"
    }
    mutating func group(x: Double, y: Double, sx: Double, sy: Double, turn: Double, alpha: Double, _ body: (inout SVGBrush) -> Void) {
        page.body += "<g transform=\"translate(\(n(x)) \(n(y))) rotate(\(n(turn * 180 / .pi))) scale(\(String(format: "%.4f", sx)) \(String(format: "%.4f", sy)))\" opacity=\"\(n(alpha))\">\n"
        body(&self)
        page.body += "</g>\n"
    }
}


let folder = URL(fileURLWithPath: CommandLine.arguments[1]), from = Int(CommandLine.arguments[2])!, to = Int(CommandLine.arguments[3])!
let W = 390.0, H = 390.0 * 1920 / 1080
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { Move.between(a, b, Move.ease(t)) }
for f in from..<to {
    let t = Double(f) / 60
    var r: Road
    if t < 25.8 || t >= 30 {
        // Le jour : la voiture entre par la gauche à 13 s ; le soir vient peu à peu ; à la fin, le lever du jour.
        let hour = t < 20 ? 1.0 : t < 25.8 ? mix(1, 2.1, (t - 20) / 5.8) : 0.25
        r = Road(width: W, height: H, ground: t >= 30 ? 592 : 575, top: 60, camera: hour, clock: t, since: [0, -1, -1, -1], scale: t >= 30 ? 0.92 : 1.12, scenes: false)
        r.travel = -hour * W * 1.4 + t * 150 + (t < 16 ? 0 : 0)
        if t < 14.2 { let p = Move.part(t, 13.0, 1.2), d = -430 * pow(1 - p, 3); r.focus = d...(d + W) }
        r.hop = t > 14 && t < 14.5 ? sin((t - 14) * 2 * .pi) * 10 : 0
    } else {
        // La nuit : trois flèches, une seule s'allume.
        let s = t - 25.8
        r = Road(width: W, height: H, ground: 420, top: 55, camera: 3, clock: 3 + s, since: [9, 9, 9, s])
    }
    var b = SVGBrush(page: .init())
    r.draw(&b)
    try "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1080\" height=\"1920\" viewBox=\"0 0 \(W) \(H)\" font-family=\"B\" font-weight=\"800\"><defs>\(b.page.defs)</defs>\n\(b.page.body)</svg>"
        .write(to: folder.appendingPathComponent("\(f).svg"), atomically: true, encoding: .utf8)
}
var b = SVGBrush(page: .init()); Tacot.stop(&b, 100)
try "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-112 -112 224 224\" font-family=\"B\" font-weight=\"800\"><defs>\(b.page.defs)</defs>\(b.page.body)</svg>".write(to: folder.appendingPathComponent("stop.svg"), atomically: true, encoding: .utf8)
for (v, n) in [(Verdict.fine, "fine"), (.careful, "careful")] { var b = SVGBrush(page: .init()); Tacot.sign(&b, v, 100); try "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-112 -112 224 224\" font-family=\"B\" font-weight=\"800\"><defs>\(b.page.defs)</defs>\(b.page.body)</svg>".write(to: folder.appendingPathComponent(n + ".svg"), atomically: true, encoding: .utf8) }

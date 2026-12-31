import Foundation

// Dessine le décor dans des fichiers SVG, pour le voir sans iPhone. Usage : apercu <dossier>, puis ouvrir les fichiers.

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

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
func save(_ name: String, _ w: Double, _ h: Double, _ draw: (inout SVGBrush) -> Void) throws {
    var b = SVGBrush(page: .init())
    draw(&b)
    try "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(w)\" height=\"\(h)\" viewBox=\"0 0 \(w) \(h)\" font-family=\"'Roboto Condensed','Liberation Sans Narrow','DejaVu Sans Condensed',sans-serif\" font-weight=\"800\"><defs>\(b.page.defs)</defs>\n\(b.page.body)</svg>"
        .write(to: folder.appendingPathComponent(name + ".svg"), atomically: true, encoding: .utf8)
}
func road(_ camera: Double, _ t: Double, _ w: Double, _ h: Double, _ focus: ClosedRange<Double>, _ ground: Double, _ top: Double) -> Road {
    let near = Int(camera.rounded())
    return Road(width: w, height: h, focus: focus, ground: ground, top: top, camera: camera, clock: near == 0 ? t : 3 + t, since: (0..<4).map { $0 == near ? t : $0 < near ? 9 : -1 })
}
for i in 0..<4 {
    try save("iphone-\(i)", 440, 956) { road(Double(i), 4, 440, 956, 0...440, 520, 62).draw(&$0) }
    try save("ferme-\(i)", 466, 678) { road(Double(i), 4, 466, 678, 0...466, 372, 20).draw(&$0) }
    try save("ouvert-\(i)", 951, 669) { road(Double(i), 4, 951, 669, 0...475, 540, 24).draw(&$0) }
}
for (i, t) in [0.9, 1.4, 2.2, 2.38, 2.5].enumerated() { try save("lecture-\(i)", 440, 956) { road(1, t, 440, 956, 0...440, 520, 62).draw(&$0) } }
for (i, c) in [0.35, 0.6, 1.5, 2.5].enumerated() { try save("trajet-\(i)", 440, 956) { road(c, 0.2, 440, 956, 0...440, 520, 62).draw(&$0) } }
for (i, t) in [1.2, 1.8, 2.2, 2.55, 2.85].enumerated() { try save("depart-\(i)", 440, 956) { road(0, t, 440, 956, 0...440, 520, 62).draw(&$0) } }
try save("tacot", 400, 340) { b in
    b.fill(.box(0, 0, 400, 340), .hex(0x3A82DA))
    b.at(190, 300, scale: 1.7) { Tacot.draw(&$0, roll: 0.3, clock: 0.4) }
}
for (i, c) in [0.0, 1, 3].enumerated() {
    try save("accueil-\(i)", 440, 260) { Road(width: 440, height: 260, focus: 0...240, ground: 218, top: 50, camera: c, clock: 5, scale: 0.72, scenes: false).draw(&$0) }
}
try save("sortie", 440, 956) { b in var r = road(3, 5, 440, 956, 0...440, 520, 62); r.leave = 0.6; r.draw(&b) }
print("OK")

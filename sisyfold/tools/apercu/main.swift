import Foundation

// Aperçu sans iPhone : fait tourner le monde, puis écrit des images SVG de la scène (le même dessin que dans l'app).
//
//   swiftc -O -o apercu ../../Sisyfold/Core/*.swift main.swift && ./apercu <dossier de sortie>
//
// Chaque scénario donne une image : long × court de l'écran, charnière réelle ou colline dessinée, pli au fil du temps.

func svg(_ pens: [Pen], width: Double, height: Double) -> String {
    func f(_ v: Double) -> String { String(format: "%.2f", v) }
    func color(_ i: Ink) -> String {
        String(format: "rgb(%d,%d,%d)", Int((i.r * 255).rounded()), Int((i.g * 255).rounded()), Int((i.b * 255).rounded()))
    }
    func d(_ t: Trace) -> String {
        var out = ""
        for s in t.segs {
            switch s {
            case .move(let p): out += "M\(f(p.x)) \(f(p.y))"
            case .line(let p): out += "L\(f(p.x)) \(f(p.y))"
            case .quad(let c, let p): out += "Q\(f(c.x)) \(f(c.y)) \(f(p.x)) \(f(p.y))"
            case .cubic(let a, let b, let p): out += "C\(f(a.x)) \(f(a.y)) \(f(b.x)) \(f(b.y)) \(f(p.x)) \(f(p.y))"
            case .close: out += "Z"
            }
        }
        return out
    }
    var out = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(f(width))\" height=\"\(f(height))\" viewBox=\"0 0 \(f(width)) \(f(height))\">\n"
    for pen in pens {
        for m in pen.marks {
            switch m {
            case .fill(let t, let ink):
                out += "<path d=\"\(d(t))\" fill=\"\(color(ink))\" fill-opacity=\"\(f(ink.a))\"/>\n"
            case .stroke(let t, let ink, let w):
                out += "<path d=\"\(d(t))\" fill=\"none\" stroke=\"\(color(ink))\" stroke-opacity=\"\(f(ink.a))\" stroke-width=\"\(f(w))\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>\n"
            case .text(let s, let p, let size, let ink, let bold):
                out += "<text x=\"\(f(p.x))\" y=\"\(f(p.y + size * 0.35))\" font-family=\"Georgia, serif\" font-size=\"\(f(size))\" font-weight=\"\(bold ? "bold" : "normal")\" text-anchor=\"middle\" fill=\"\(color(ink))\" fill-opacity=\"\(f(ink.a))\">\(s)</text>\n"
            }
        }
    }
    return out + "</svg>\n"
}

func deg(_ d: Double) -> Double { d * Double.pi / 180 }

struct Scenario {
    var name: String
    var long: Double
    var short: Double
    var drawnHill: Bool
    var mode: Mode
    /// L'angle du pli selon le temps et l'état du monde.
    var fold: (Double, World) -> Double
    /// L'image est prise dès que cette condition est vraie (ou au bout de 40 secondes).
    var stop: (Double, World) -> Bool
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let duo = (951.0, 669.0), phone = (956.0, 440.0), pad = (1376.0, 1032.0)
/// Plie à `angle` degrés dès que le rocher a monté cette part du versant, et garde le pli.
func drop(at part: Double, _ angle: Double) -> (Double, World) -> Double {
    var folded = false
    return { _, w in
        if w.progress >= part && (w.act == .pushing || w.act == .straining) { folded = true }
        return folded ? deg(angle) : 0
    }
}
/// Pareil, mais remet à plat une fois Sisyphe sonné.
func dropThenFlat(at part: Double, _ angle: Double) -> (Double, World) -> Double {
    var state = 0
    return { _, w in
        if state == 0 && w.progress >= part && (w.act == .pushing || w.act == .straining) { state = 1 }
        if state == 1 && w.act == .dazed { state = 2 }
        return state == 1 ? deg(angle) : 0
    }
}
let scenarios: [Scenario] = [
    Scenario(name: "01-pousse", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: { _, _ in 0 }, stop: { t, _ in t > 2.2 }),
    Scenario(name: "02-versant", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: { _, _ in 0 }, stop: { _, w in w.progress > 0.7 }),
    Scenario(name: "03-peine", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: drop(at: 0.55, 12), stop: { _, w in w.act == .straining && w.actTime > 0.8 }),
    Scenario(name: "04-chute", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: drop(at: 0.8, 28), stop: { _, w in w.act == .tumbling && w.actTime > 0.35 }),
    Scenario(name: "05-chute-2", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: drop(at: 0.8, 28), stop: { _, w in w.act == .tumbling && w.actTime > 0.9 }),
    Scenario(name: "06-sonne", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: dropThenFlat(at: 0.8, 28), stop: { _, w in w.act == .dazed && w.actTime > 0.7 }),
    Scenario(name: "07-releve", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: dropThenFlat(at: 0.8, 28), stop: { _, w in w.act == .rising && w.actTime > 0.25 }),
    Scenario(name: "08-marche", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: dropThenFlat(at: 0.5, 28), stop: { _, w in w.act == .walking && w.actTime > 0.3 }),
    Scenario(name: "09-attend", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: { _, _ in deg(35) }, stop: { _, w in w.act == .waiting && w.actTime > 2.1 }),
    Scenario(name: "10-sommet", long: duo.0, short: duo.1, drawnHill: false, mode: .eternity, fold: { _, _ in 0 }, stop: { _, w in w.act == .cheering && w.actTime > 0.65 }),
    Scenario(name: "11-iphone-pente", long: phone.0, short: phone.1, drawnHill: true, mode: .challenge, fold: { t, w in w.progress > 0.45 ? deg(min(8, (w.progress - 0.45) * 60)) : 0 }, stop: { _, w in w.progress > 0.75 }),
    Scenario(name: "12-iphone-chute", long: phone.0, short: phone.1, drawnHill: true, mode: .challenge, fold: drop(at: 0.93, 36), stop: { _, w in w.act == .tumbling && w.actTime > 0.3 }),
    Scenario(name: "13-ecrase", long: duo.0, short: duo.1, drawnHill: false, mode: .challenge, fold: drop(at: 0.9, 30), stop: { _, w in w.squash > 0.6 }),
    Scenario(name: "14-ipad-pente", long: pad.0, short: pad.1, drawnHill: true, mode: .challenge, fold: drop(at: 0.6, 13), stop: { _, w in w.act == .straining && w.actTime > 0.5 }),
]

for s in scenarios {
    let layout = Layout(long: s.long, short: s.short, drawnHill: s.drawnHill)
    var world = World(width: layout.width, mode: s.mode)
    var figure = Figure.wanted(world)
    var popups: [Popup] = []
    var t = 0.0
    let dt = 1.0 / 60
    while t < 40 && !s.stop(t, world) {
        world.advance(dt, fold: s.fold(t, world))
        figure = figure.blended(Figure.wanted(world), 1 - exp(-dt / 0.05))
        for e in world.drain() {
            if case .slip(let points, let surprise, let close) = e, points > 0 {
                popups.append(Popup(text: "+\(points)", x: world.b, y: 0.34, big: close || surprise))
                if close { popups.append(Popup(text: "SI PRÈS ! ×3", x: world.b, y: 0.43)) }
                if surprise { popups.append(Popup(text: "PAR SURPRISE ×2", x: world.b, y: close ? 0.5 : 0.43)) }
            }
        }
        for i in popups.indices { popups[i].age += dt }
        popups.removeAll { $0.age > 1.3 }
        t += dt
    }
    let text = svg([Art.backdrop(layout), Art.scene(world, figure, layout, popups: popups)], width: s.long, height: s.short)
    try! text.write(toFile: "\(out)/\(s.name).svg", atomically: true, encoding: .utf8)
    print(s.name, world.act, String(format: "b=%.2f h=%.2f", world.b, world.h))
}

// L'icône : Sisyphe arc-bouté sur la pente, cadré serré. Rendue en PNG par tools/icon.py.
do {
    let layout = Layout(long: 951, short: 669, drawnHill: true, hillGain: 2.0, hillCap: deg(25))
    var world = World(width: layout.width, mode: .challenge)
    var figure = Figure.wanted(world)
    var folded = false
    var t = 0.0
    let dt = 1.0 / 60
    while t < 40 && !(world.act == .straining && world.actTime > 0.55) {
        if world.progress >= 0.42 { folded = true }
        world.advance(dt, fold: folded ? deg(12.5) : 0)
        figure = figure.blended(Figure.wanted(world), 1 - exp(-dt / 0.05))
        _ = world.drain()
        t += dt
    }
    world.shake = 0
    let tilt = layout.drawnTilt(world.fold)
    let boulder = layout.place(Vec(world.b, World.radius), tilt: tilt)
    let hip = layout.place(Vec(world.h, Figure.height * 0.5), tilt: tilt)
    let side = 0.6 * layout.short
    let cx = (boulder.x + hip.x) / 2 + 0.01 * layout.short, cy = (boulder.y + hip.y) / 2 + 0.035 * layout.short
    var text = svg([Art.backdrop(layout), Art.scene(world, figure, layout, popups: [])], width: layout.long, height: layout.short)
    let head = text.prefix(while: { $0 != "\n" })
    text = String(format: "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1024\" height=\"1024\" viewBox=\"%.2f %.2f %.2f %.2f\">", cx - side / 2, cy - side / 2, side, side)
        + text.dropFirst(head.count)
    try! text.write(toFile: "\(out)/icone.svg", atomically: true, encoding: .utf8)
    print("icone", world.act, String(format: "pente dessinée %.1f°", tilt * 180 / Double.pi))
}

import Foundation

// Le film d'Hélium : joue la journée d'exemple dans la vraie scène de l'app et note chaque image (60 par seconde).
//   sim/run.sh   → data/scene.json
setenv("TZ", "UTC", 1)
Lang.current = .en
Day.calendar.timeZone = TimeZone(identifier: "UTC")!
Clock.fixed = Day.calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 9, minute: 41))

let FPS = 60.0
let store = Store()
store.persists = false
store.replace(Samples.book(today: Day.today))
let stage = Stage()
stage.day = Day.today
stage.onTake = { id in if let d = store.dose(id) { store.take(d) } }
stage.layout(Geo(size: CGSize(width: 402, height: 874), top: 62, bottom: 34))
stage.sync(store.doses(Day.today))
var known = ""
/// Comme HomeView : dès que la journée change, la scène en est prévenue.
func resync() {
    let all = store.doses(Day.today)
    let key = all.map { "\($0.id) \($0.status) \($0.minutes)" }.joined(separator: ",")
    if known.isEmpty { known = key }
    if key != known { known = key; stage.sync(all) }
}

// ——— La chute : les six points d'interrogation lâchent leur pilule. Positions reçues du montage (film.js, ROWS). ———
let START = 3.5
let input = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [[String: Double]]
let ceiling = stage.world.top
stage.world.top = -9000
var waiting: [(Double, Int)] = []
for i in stage.world.bodies.indices {
    let from = input[i]
    stage.world.bodies[i].pos = Vec(from["x"]!, from["y"]!)
    stage.world.bodies[i].angle = from["a"]!
    stage.world.bodies[i].scale = Spring(from["s"]!, stiffness: 26, damping: 9.5)
    stage.world.bodies[i].pocket = false
    waiting.append((from["t"]!, i))
}
let held = stage.world.bodies                       // chacune attend son départ
var free = [Bool](repeating: false, count: held.count)

// ——— Ce qui se passe, et quand ———
var events: [(Double, () -> Void)] = []
func at(_ t: Double, _ f: @escaping () -> Void) { events.append((t, f)) }
func press(_ t: Double) {                            // le doigt se pose et reste
    at(t) { let c = stage.world.pocket; stage.touchChanged(CGPoint(x: c.x, y: c.y), start: CGPoint(x: c.x, y: c.y)) }
    at(t + 0.62) { _ = stage.touchEnded(0) }
}
at(4.72) { let first = stage.next?.id; for i in stage.world.bodies.indices { stage.world.bodies[i].pocket = stage.world.bodies[i].id == first }; stage.world.wake() }
at(5.4) { stage.world.top = ceiling }
press(6.98)
press(8.98)
at(11.5) { if let d = stage.next { store.move(d, to: Planner.later(d, 240, now: Clock.now)) } }
at(13.0) { if let d = stage.next { stage.openDetail(d.id, Composition(d.treatment.components, store.settings.reference)) } }
at(15.75) { stage.closeDetail(taking: true) }
for t in [17.25, 17.5, 17.75] { at(t) { if let d = stage.next { stage.pop(d.id) } } }
events.sort { $0.0 < $1.0 }

func r(_ v: Double, _ k: Double = 100) -> Double { (v * k).rounded() / k }
func list(_ v: SIMD3<Double>) -> [Double] { [r(v.x, 10000), r(v.y, 10000), r(v.z, 10000)] }
var frames: [[String: Any]] = []
var texts: [[String: Any]] = []
var seen = ""
let END = Double(ProcessInfo.processInfo.environment["END"] ?? "") ?? 19.0
let zero = Date(timeIntervalSinceReferenceDate: 0)
var n = Int(START * FPS)
while Double(n) / FPS <= END {
    let t = Double(n) / FPS
    Feel.time = t
    while let e = events.first, e.0 <= t + 1e-6 { events.removeFirst(); e.1(); Soon.drain(); resync() }
    // Avant son départ, une pilule reste accrochée à sa question.
    stage.wake()
    stage.world.wake()
    let p = stage.frame(zero.addingTimeInterval(t))
    Soon.drain()
    resync()
    for (when, i) in waiting where !free[i] {
        if t < when { stage.world.bodies[i] = held[i] } else {
            free[i] = true
            stage.world.bodies[i].vel = Vec(input[i]["vx"]!, -140)
            stage.world.bodies[i].spin = input[i]["w"]!
        }
    }
    var f: [String: Any] = [
        "f": [r(p.frame.minX), r(p.frame.minY), r(p.frame.width), r(p.frame.height)], "k": [r(p.pocket, 1000), p.columns, r(p.gap), r(p.corner)],
        "e": r(p.seal, 1000), "o": r(p.open, 1000), "t": [r(p.tear.x), r(p.tear.y), r(p.tearAmount, 1000), r(p.tearRadius)], "q": [r(p.pull.x), r(p.pull.y), r(p.shock, 1000), 0],
        "p": p.pills.map { r(Double($0), 1000) },
        "s": (p.sprites + stage.front.sprites).map { s -> [String: Any] in
            ["id": s.id, "k": s.shape.kind, "h": r(s.radius * s.shape.half / s.shape.radius), "r": r(s.radius), "x": r(s.pos.x), "y": r(s.pos.y),
             "c": [s.c1.rgb.0, s.c1.rgb.1, s.c1.rgb.2, s.c2.rgb.0, s.c2.rgb.1, s.c2.rgb.2], "X": list(s.axes.x), "Y": list(s.axes.y), "Z": list(s.axes.z), "o": r(s.open, 1000), "a": r(s.alpha, 1000)]
        }]
    if let b = stage.landing?.coin { f["b"] = [b.tint.rgb.0, b.tint.rgb.1, b.tint.rgb.2, r(b.scale, 1000), r(b.alpha, 1000), r(b.text, 1000)] }
    if stage.detail != nil {
        f["g"] = stage.beads.beads.flatMap { b -> [Double] in b.state == 1 || b.state == 2 ? [Double(b.column), r(b.pos.x, 10), r(b.pos.y, 10)] : [] }
        f["n"] = stage.beads.columns.indices.map { r(stage.beads.percent($0), 1) }
        f["R"] = r(stage.beads.radius)
    }
    frames.append(f)
    let doses = store.doses(Day.today)
    let left = doses.filter { $0.status == .pending }
    let shown = stage.detail ?? left.first
    let ring = doses.map { d -> [String: Any] in
        let c = d.treatment.tint == .white ? (0.70, 0.70, 0.70) : d.treatment.tint.rgb
        return ["id": d.id, "c": [c.0, c.1, c.2], "on": d.status == .taken && !stage.flying.contains(d.id)]
    }
    let state: [String: Any] = ["name": shown?.treatment.name ?? L("Tout est pris"), "caption": shown.map { Planner.caption($0, now: Clock.now) } ?? "",
                                "note": stage.detail?.treatment.note ?? "", "badge": left.isEmpty ? L("Tout est pris") : LF("%d à prendre", left.count),
                                "opened": stage.detail != nil && !stage.closing, "settled": stage.settled, "ring": ring]
    let key = String(data: try! JSONSerialization.data(withJSONObject: state, options: .sortedKeys), encoding: .utf8)!
    if key != seen { seen = key; var s = state; s["at"] = r(t, 1000); texts.append(s) }
    n += 1
}
let c = stage.composition, q = stage.sachets, g = stage.geo
let dose = store.doses(Day.today).first { $0.treatment.tint == .red }
let out: [String: Any] = [
    "start": START, "fps": FPS, "frames": frames, "texts": texts, "title": Show.weekday(Day.today),
    "feel": Feel.log.map { [$0.0, r($0.1, 1000)] as [Any] },
    "parts": c.parts.map { [$0.name, $0.amount] }, "line": c.line, "lineY": r(stage.lineY), "gap": stage.gap,
    "sachets": [r(q.minX), r(q.minY), r(q.width), r(q.height)],
    "later": dose.map { d in [30, 60, 240].map { Show.time(d.planned + $0) } } ?? [],
    "geo": ["pouch": [r(g.pouch.minX), r(g.pouch.minY), r(g.pouch.width), r(g.pouch.height)], "check": [r(g.check.x), r(g.check.y)], "side": [r(g.side.x), r(g.side.y)],
            "nameY": r(g.name.y), "hero": [r(g.hero.x), r(g.hero.y)], "titleY": r(g.title.y), "rowsY": r(q.maxY + g.rowsGap), "rowH": r(g.rowH),
            "captionY": r(g.captionY), "actionY": r(g.actionY), "pocket": [r(stage.world.pocket.x), r(stage.world.pocket.y)]] as [String: Any],
]
try! JSONSerialization.data(withJSONObject: out, options: .sortedKeys).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
print(frames.count, "images ;", Feel.log.filter { $0.0 != "press" }.map { "\($0.0) \(r($0.1))" }.joined(separator: ", "))
for s in texts { print(s["at"]!, s["name"]!, "|", s["caption"]!, "|", s["badge"]!, "| ouvert", s["opened"]!) }

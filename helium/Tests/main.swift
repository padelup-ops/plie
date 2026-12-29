import Foundation

// Les essais du cœur, sans interface : swiftc sur Mac ou Linux (voir README).
var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("ÉCHEC", what) } }

setenv("TZ", "Europe/Paris", 1)
Lang.current = .fr
Day.calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
    Day.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

// Jours
check(Day.key(of: at(2026, 12, 31, 1, 30)) == 20261230, "1 h 30 compte pour la veille")
check(Day.key(of: at(2026, 12, 31, 3, 0)) == 20261231, "3 h commence la journée")
check(Day.add(20261231, 1) == 20270101, "passage d'année")
check(Day.add(20260328, 1) == 20260329 && Day.add(20260329, 1) == 20260330, "heure d'été")
check(Day.between(20260301, 20260401) == 31, "écart de mars")
check(Day.minutes(of: at(2026, 12, 31, 0, 30), in: 20261230) == 1470, "minuit et demi, rang de la veille")
check(Day.date(20261230, 1470) == at(2026, 12, 31, 0, 30), "instant après minuit")

// Prises
Clock.fixed = at(2026, 12, 31, 9, 41)
let store = Store()
store.persists = false
store.replace(Samples.book(today: Day.today))
var doses = store.doses(Day.today)
check(doses.count == 6 && doses[0].treatment.name == "Vitamine D", "six prises, vitamine D d'abord")
check(Planner.caption(doses[0], now: Clock.now) == "Maintenant, avec le petit-déjeuner", "maintenant : \(Planner.caption(doses[0], now: Clock.now))")
check(store.doses(Day.add(Day.today, -1)).allSatisfy { $0.status == .taken }, "hier tout pris")
let stock = store.treatments[0].stock!
store.take(doses[0])
check(store.treatments[0].stock == stock - 1 && store.dose(doses[0].id)?.status == .taken, "prise et stock")
store.take(store.dose(doses[0].id)!)
check(store.treatments[0].stock == stock - 1, "une prise ne se note pas deux fois")
store.undo()
check(store.treatments[0].stock == stock && store.dose(doses[0].id)?.status == .pending && store.undoable == nil, "annuler")
let iron = doses.first { $0.treatment.name == "Fer" }!
store.move(iron, to: Planner.later(iron, 240, now: Clock.now))
check(store.dose(iron.id)!.minutes == 1200 && Planner.line(store.dose(iron.id)!).contains("au lieu de"), "report de 16 h à 20 h")
doses = store.doses(Day.today)
check(doses.map(\.treatment.name) == ["Vitamine D", "Oméga 3", "Probiotique", "Oméga 3", "Fer", "Magnésium"], "ordre après report")
let magnesium = doses.last!
store.move(magnesium, to: magnesium.minutes + 240)
check(Day.date(magnesium.day, store.dose(magnesium.id)!.minutes) == at(2027, 1, 1, 2, 0), "report après minuit")
Clock.fixed = at(2027, 1, 1, 1, 0)
check(store.doses(Day.today).last?.minutes == 1560, "à 1 h, c'est encore la journée du 31")
Clock.fixed = at(2026, 12, 31, 18, 0)
let late = store.doses(Day.today)[0]
check(Planner.later(late, 30, now: Clock.now) == 18 * 60 + 30, "reporter une prise en retard part de maintenant")
check(Planner.caption(late, now: Clock.now).hasPrefix("Prévue à"), "en retard")
store.skip(late)
check(store.dose(late.id)?.status == .skipped, "sautée")
store.undo()
check(store.dose(late.id)?.status == .pending, "sautée annulée")

// Rythmes
var t = Treatment(name: "Test", start: 20261201)
t.rhythm = Rhythm(kind: .interval, weekdays: [], interval: 3)
check(Planner.due(t, 20261201) && !Planner.due(t, 20261202) && Planner.due(t, 20261204), "tous les trois jours")
t.rhythm = Rhythm(kind: .weekdays, weekdays: [5], interval: 2)
check(Planner.due(t, 20261231) && !Planner.due(t, 20261230), "le jeudi")
t.end = 20261230
check(!Planner.due(t, 20261231), "date de fin")

// Modifier les heures ne change pas le passé
Clock.fixed = at(2026, 12, 31, 9, 41)
store.replace(Samples.book(today: Day.today))
var omega = store.treatments[1]
let yesterday = Day.add(Day.today, -1)
omega.times.removeLast()
omega.times.append(DoseTime(minutes: 8 * 60))
store.save(omega)
check(store.doses(yesterday).filter { $0.treatment.id == omega.id }.map(\.minutes) == [780, 1170], "hier garde ses heures")
check(store.doses(Day.today).filter { $0.treatment.id == omega.id }.map(\.minutes) == [480, 780], "aujourd'hui prend les nouvelles")
store.remove(omega.id)
check(store.treatments.count == 4 && store.doses(yesterday).count == 6 && store.doses(Day.today).count == 4, "retiré, mais l'historique reste")
let copy = Store.decode(Store.encode(store.book)!)
check(copy == store.book, "enregistrer puis relire rend la même chose")
check(Planner.csv(store.book, days: 2).split(separator: "\n").count == 17, "tableau : \(Planner.csv(store.book, days: 2).split(separator: "\n").count)")

// Rappels
let soon = Planner.upcoming(store.book, from: Clock.now, limit: 48)
check(soon.count == 48 && zip(soon, soon.dropFirst()).allSatisfy { $0.0 <= $1.0 } && soon[0].0 > Clock.now, "rappels dans l'ordre")
check(Planner.next(store.book, after: Day.today)?.day == 20270101, "demain")

// Composition
let v = Composition([Component(name: "vitamine d3", amount: 25, unit: .ug), Component(name: "Calcium", amount: 260, unit: .mg)], .us)
check(v.usesReference && Int(v.parts[0].percent!.rounded()) == 125 && Int(v.parts[1].percent!.rounded()) == 20, "valeurs FDA")
let e = Composition([Component(name: "Vitamine D", amount: 200, unit: .iu)], .eu)
check(Int(e.parts[0].percent!.rounded()) == 100, "200 UI de vitamine D = 5 µg")
let p = Composition([Component(name: "Acidophilus", amount: 4.5, unit: .billion), Component(name: "Lactis", amount: 3.5, unit: .billion), Component(name: "Rhamnosus", amount: 2, unit: .billion)], .eu)
check(!p.usesReference && p.line == "10 milliards" && Int(p.parts[0].percent!.rounded()) == 45, "part du total : \(p.line)")
let x = Composition([Component(name: "A", amount: 1, unit: .ml), Component(name: "B", amount: 3, unit: .mg)], .eu)
check(x.parts.count == 2 && x.parts[0].percent == nil && x.line.isEmpty, "quantités incomparables")

// Physique : tout reste dans le sachet, se pose et ne se chevauche pas
for count in [1, 6, 12] {
    let w = PillWorld()
    (w.left, w.top, w.right, w.bottom) = (27.5, 76.5, 374.5, 613.5)
    w.pocket = Vec(201, 632)
    w.unit = count > 8 ? 0.82 : 1
    let shapes = PillShape.allCases
    for i in 0..<count {
        w.bodies.append(Body(id: "\(i)", shape: shapes[i % 6], c1: .red, c2: .white, pos: Vec(70 + Double(i * 67 % 260), 120 + Double(i / 4) * 110), angle: Double(i)))
    }
    w.bodies[0].pocket = true
    let t0 = Date()
    var frames = 0
    while !w.asleep && frames < 900 { w.step(1.0 / 60); frames += 1 }
    let ms = Date().timeIntervalSince(t0) * 1000 / Double(frames)
    var worst = 0.0, out = 0.0
    for i in w.bodies.indices {
        let b = w.bodies[i]
        if !b.pocket {
            for s in [-1.0, 1.0] {
                let q = b.pos + b.axis * (b.L * s)
                out = max(out, q.y + b.R - w.bottom, w.left - (q.x - b.R), q.x + b.R - w.right)
            }
        }
        for j in w.bodies.indices where j > i {
            for k in 0...20 {
                let c = w.bodies[j]
                let q = c.pos + c.axis * (c.L * (Double(k) / 10 - 1))
                worst = max(worst, c.R - b.distance(q))
            }
        }
    }
    print("sachet \(count) : repos en \(frames) images, \(String(format: "%.2f", ms)) ms par image, chevauchement \(String(format: "%.1f", worst)), débord \(String(format: "%.1f", out))")
    check(w.asleep, "\(count) pilules s'endorment")
    check(worst < 3 && out < 3, "\(count) pilules sans chevauchement")
    if CommandLine.arguments.contains("--positions") {
        for b in w.bodies { print(b.shape.rawValue, b.pos.x, b.pos.y, b.angle, b.scale.value) }
    }
}

// Billes
let beads = BeadWorld()
beads.fill(rects: [(37, 124), (157, 245), (277, 365)], top: 318, bottom: 544, line: 386, percents: [125, 60, 20], source: Vec(201, 146))
var frames = 0
let t0 = Date()
while !beads.asleep && frames < 900 { beads.step(1.0 / 60); frames += 1 }
let height = 544 - (beads.beads.filter { $0.column == 1 }.map(\.pos.y).min() ?? 0)
print("billes \(beads.beads.count) : repos en \(frames) images, \(String(format: "%.2f", Date().timeIntervalSince(t0) * 1000 / Double(frames))) ms par image, 60 % à \(Int(height)) sur 158")
check(beads.asleep && beads.percent(0) == 125, "toutes les billes sont arrivées")
check(height > 75 && height < 125, "60 % arrive vers 60 % du trait")
beads.close()
frames = 0
while !beads.emptied && frames < 400 { beads.step(1.0 / 60); frames += 1 }
check(beads.emptied && beads.percent(0) == 0, "les billes reviennent (\(frames) images)")

print(failures == 0 ? "ESSAIS OK" : "ESSAIS : \(failures) échec(s)")
exit(failures == 0 ? 0 : 1)

import Foundation

// Essais du cœur de Palmday (dates, répétitions, saisie rapide, jours fériés), sans interface.
// Sur Linux ou macOS : swiftc Palmday/{Model,Dates,Planner,Parser,Store,Samples,Strings}.swift Tests/main.swift -o /tmp/palmday-tests && /tmp/palmday-tests

var failures = 0
func check(_ ok: Bool, _ what: String, file: String = #file, line: Int = #line) {
    if !ok { failures += 1; print("ÉCHEC ligne \(line) : \(what)") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String, line: Int = #line) {
    if a != b { failures += 1; print("ÉCHEC ligne \(line) : \(what) — obtenu \(a), attendu \(b)") }
}

Lang.current = .fr
Cal.reset()
let now = Cal.date(2026, 12, 28, 9, 0)
Clock.fixed = now

// --- Calendrier ---
eq(Cal.key(now), 20261228, "clé du jour")
eq(Cal.weekday(now), 2, "le 28 décembre 2026 est un lundi")
eq(Cal.monthGrid(now).count, 42, "grille de 42 jours")
eq(Cal.key(Cal.monthGrid(now)[0]), 20261130, "en français la grille commence un lundi")
Lang.apply("ja")
eq(Cal.key(Cal.monthGrid(now)[0]), 20261129, "en japonais la grille commence un dimanche")
eq(Cal.key(Cal.monthGrid(now)[41]), 20270109, "la grille finit le 9 janvier")
eq(Fmt.month(now), "2026年12月", "titre du mois en japonais")
eq(Fmt.day(now), "2026年12月28日 月", "jour en japonais")
eq(Holidays.name(Cal.date(2027, 1, 1)) ?? "", "元日", "jour de l'an au Japon")
eq(Holidays.name(Cal.date(2026, 9, 21)) ?? "", "敬老の日", "3e lundi de septembre")
eq(Holidays.name(Cal.date(2026, 9, 22)) ?? "", "国民の休日", "jour pris entre deux fériés")
eq(Holidays.name(Cal.date(2026, 9, 23)) ?? "", "秋分の日", "équinoxe d'automne 2026")
eq(Holidays.name(Cal.date(2026, 5, 6)) ?? "", "振替休日", "report du 3 mai 2026 (dimanche)")
eq(Holidays.name(Cal.date(2026, 3, 20)) ?? "", "春分の日", "équinoxe de printemps 2026")
Lang.apply("fr")
eq(Fmt.month(now), "décembre 2026", "titre du mois en français")
eq(Holidays.name(Cal.date(2027, 3, 29)) ?? "", "Lundi de Pâques", "Pâques 2027 : 28 mars")
eq(Holidays.name(Cal.date(2026, 5, 14)) ?? "", "Ascension", "Ascension 2026")
eq(Holidays.name(Cal.date(2026, 5, 25)) ?? "", "Lundi de Pentecôte", "Pentecôte 2026")
check(Holidays.name(Cal.date(2026, 12, 28)) == nil, "le 28 décembre n'est pas férié")
Lang.apply("en")
eq(Holidays.name(Cal.date(2026, 11, 26)) ?? "", "Thanksgiving", "4e jeudi de novembre 2026")
eq(Holidays.name(Cal.date(2026, 5, 25)) ?? "", "Memorial Day", "dernier lundi de mai 2026")
Lang.apply("fr")
eq(Fmt.time(9 * 60 + 30), "09:30", "heure")
eq(Fmt.looseTime(8 * 60 + 40), "8:40", "heure sans zéro")

// --- Répétitions ---
func keys(_ item: Item, _ from: Date, _ to: Date) -> [Int] { Planner.days(of: item, from: from, to: to).map { Cal.key($0) } }
var weekly = Item(kind: .event, title: "Piano", start: Cal.date(2026, 12, 1, 17, 0), end: Cal.date(2026, 12, 1, 18, 0))
weekly.repeatRule = .weekly
eq(keys(weekly, Cal.date(2026, 12, 1), Cal.date(2026, 12, 31)), [20261201, 20261208, 20261215, 20261222, 20261229], "chaque semaine")
eq(keys(weekly, Cal.date(2026, 12, 9), Cal.date(2026, 12, 22)), [20261215, 20261222], "chaque semaine, intervalle au milieu")
weekly.repeatUntil = Cal.date(2026, 12, 15)
eq(keys(weekly, Cal.date(2026, 11, 1), Cal.date(2027, 1, 31)), [20261201, 20261208, 20261215], "arrêt de la répétition")
var two = weekly; two.repeatUntil = nil; two.repeatRule = .biweekly
eq(keys(two, Cal.date(2026, 12, 2), Cal.date(2027, 1, 12)), [20261215, 20261229, 20270112], "une semaine sur deux")
var monthly = Item(kind: .deadline, title: "Loyer", start: Cal.date(2026, 10, 31), allDay: true)
monthly.repeatRule = .monthly
eq(keys(monthly, Cal.date(2026, 10, 1), Cal.date(2027, 3, 31)), [20261031, 20261231, 20270131, 20270331], "le 31 saute les mois courts")
var yearly = Item(kind: .event, title: "Anniversaire", start: Cal.date(2020, 2, 29), allDay: true)
yearly.repeatRule = .yearly
eq(keys(yearly, Cal.date(2026, 1, 1), Cal.date(2028, 12, 31)), [20280229], "le 29 février ne tombe que les années bissextiles")
var daily = Item(kind: .todo, title: "Arroser", start: Cal.date(2026, 12, 27), allDay: true)
daily.repeatRule = .daily
eq(keys(daily, Cal.date(2026, 12, 26), Cal.date(2026, 12, 29)), [20261227, 20261228, 20261229], "chaque jour")
let long = Item(kind: .event, title: "Vacances", start: Cal.date(2026, 12, 30, 8, 0), end: Cal.date(2027, 1, 2, 18, 0))
eq(keys(long, Cal.date(2026, 12, 1), Cal.date(2027, 1, 31)), [20261230, 20261231, 20270101, 20270102], "plusieurs jours")
let night = Item(kind: .event, title: "Soirée", start: Cal.date(2026, 12, 31, 20, 0), end: Cal.date(2027, 1, 1, 0, 0))
eq(keys(night, Cal.date(2026, 12, 1), Cal.date(2027, 1, 31)), [20261231], "une fin à minuit ne déborde pas sur le lendemain")
let middle = Occ(item: long, day: Cal.date(2026, 12, 31), first: false)
check(middle.allDay, "jour intermédiaire : toute la journée")
let lastDay = Occ(item: long, day: Cal.date(2027, 1, 2), first: false)
eq(lastDay.startMinutes ?? -1, 0, "dernier jour : commence à minuit")
eq(lastDay.endMinutes ?? -1, 18 * 60, "dernier jour : finit à 18 h")

// --- Agenda et filtres ---
var done = Item(kind: .todo, title: "Fait", start: Cal.date(2026, 12, 28), allDay: true); done.done = true
var hidden = Item(kind: .event, title: "Masqué", start: Cal.date(2026, 12, 28, 8, 0)); hidden.hidden = true
let early = Item(kind: .event, title: "Tôt", start: Cal.date(2026, 12, 28, 7, 0))
let all = Item(kind: .event, title: "Journée", start: Cal.date(2026, 12, 28), allDay: true)
let sameTimeTodo = Item(kind: .todo, title: "Tâche", start: Cal.date(2026, 12, 28, 7, 0))
let pool = [done, hidden, early, all, sameTimeTodo, weekly]
let day = Cal.date(2026, 12, 28)
func titles(_ status: Status) -> [String] { (Planner.agenda(pool, from: day, to: day, status: status, tags: [])[20261228] ?? []).map(\.item.title) }
eq(titles(.open), ["Journée", "Tôt", "Tâche"], "à faire : ni fait ni masqué, toute la journée d'abord, rendez-vous avant tâche")
eq(titles(.all), ["Journée", "Fait", "Tôt", "Tâche"], "tout : avec les faits")
eq(titles(.hidden), ["Masqué"], "masqués")
let tagA = UUID()
var tagged = early; tagged.id = UUID(); tagged.tagIDs = [tagA]; tagged.title = "Avec tag"
eq((Planner.agenda(pool + [tagged], from: day, to: day, status: .open, tags: [tagA])[20261228] ?? []).map(\.item.title), ["Avec tag"], "filtre par tag")

// --- Saisie rapide ---
func p(_ text: String) -> Parsed { Parser.parse(text, now: now) }
var r = p("demain 15h dentiste")
eq(r.title, "dentiste", "titre"); eq(Cal.key(r.day ?? now), 20261229, "demain"); eq(r.start ?? -1, 15 * 60, "15h")
r = p("Dentiste le 5 janvier à 9h30")
eq(r.title, "Dentiste", "titre sans « le … à »"); eq(Cal.key(r.day ?? now), 20270105, "5 janvier, l'an prochain"); eq(r.start ?? -1, 9 * 60 + 30, "9h30")
r = p("Réunion 14:00-15:30 vendredi")
eq(r.title, "Réunion", "titre"); eq(Cal.key(r.day ?? now), 20270101, "vendredi prochain"); eq(r.start ?? -1, 14 * 60, "début"); eq(r.end ?? -1, 15 * 60 + 30, "fin")
r = p("Courses 31/12")
eq(r.title, "Courses", "titre"); eq(Cal.key(r.day ?? now), 20261231, "31/12 en français")
r = p("12 heures de route")
eq(r.title, "12 heures de route", "« 12 heures » n'est pas une heure"); check(r.start == nil && r.day == nil, "rien trouvé")
r = p("Acheter du pain")
eq(r.title, "Acheter du pain", "pas de date"); check(r.day == nil, "pas de jour")
Lang.apply("ja")
r = p("12月31日 9:30〜12:30 家族で水族館")
eq(r.title, "家族で水族館", "titre japonais"); eq(Cal.key(r.day ?? now), 20261231, "12月31日"); eq(r.start ?? -1, 570, "9:30"); eq(r.end ?? -1, 750, "12:30")
r = p("明日 午後3時 歯医者")
eq(r.title, "歯医者", "titre"); eq(Cal.key(r.day ?? now), 20261229, "明日"); eq(r.start ?? -1, 15 * 60, "午後3時")
r = p("金曜 18時 飲み会")
eq(r.title, "飲み会", "titre"); eq(Cal.key(r.day ?? now), 20270101, "金曜"); eq(r.start ?? -1, 18 * 60, "18時")
Lang.apply("en")
r = p("Call with Sam Friday 3pm")
eq(r.title, "Call with Sam", "title"); eq(Cal.key(r.day ?? now), 20270101, "Friday"); eq(r.start ?? -1, 15 * 60, "3pm")
r = p("Lunch 12/31 11am-1pm")
eq(r.title, "Lunch", "title"); eq(Cal.key(r.day ?? now), 20261231, "12/31 in English"); eq(r.start ?? -1, 11 * 60, "11am"); eq(r.end ?? -1, 13 * 60, "1pm")
r = p("Dentist January 5 at 9:30")
eq(r.title, "Dentist", "title"); eq(Cal.key(r.day ?? now), 20270105, "January 5"); eq(r.start ?? -1, 570, "9:30")
r = p("tomorrow gym")
eq(r.title, "gym", "title"); eq(Cal.key(r.day ?? now), 20261229, "tomorrow")

// --- Exemples et sauvegarde ---
for lang in ["fr", "en", "ja"] {
    Lang.apply(lang)
    let store = Store()
    store.persists = false
    store.loadSamples()
    let grid = Cal.monthGrid(now)
    let agenda = store.agenda(from: grid[0], to: grid[41], status: .open, tags: [])
    let today = agenda[20261228] ?? []
    check(today.count >= 7, "\(lang) : la journée d'exemple est chargée (\(today.count))")
    eq(today.filter { $0.item.kind == .event }.count, 5, "\(lang) : 5 rendez-vous aujourd'hui")
    eq(store.awaiting().count, 3, "\(lang) : 3 éléments en attente de confirmation")
    eq(store.inbox.count, 2, "\(lang) : 2 éléments dans la boîte")
    check(store.deadlines().count == 3, "\(lang) : 3 échéances")
    check(agenda.keys.count >= 35, "\(lang) : presque tous les jours de la grille ont quelque chose (\(agenda.keys.count))")
    guard let data = store.archiveData() else { check(false, "archive"); continue }
    let copy = Store(); copy.persists = false
    check(copy.restore(from: data), "\(lang) : la sauvegarde se relit")
    eq(copy.items.count, store.items.count, "\(lang) : même nombre d'éléments après relecture")
    eq(copy.items.first?.title ?? "", store.items.first?.title ?? "?", "\(lang) : même premier titre")
    // Une sauvegarde plus ancienne, avec des champs en moins, se lit quand même.
    let old = "{\"version\":1,\"tags\":[],\"settings\":{},\"items\":[{\"title\":\"Vieux\",\"kind\":\"todo\"}]}".data(using: .utf8)!
    check(copy.restore(from: old), "\(lang) : une vieille sauvegarde se relit")
    eq(copy.items.first?.title ?? "", "Vieux", "\(lang) : titre de la vieille sauvegarde")
    // Fait un jour, pas les autres, pour un élément qui se répète.
    if let occ = (store.agenda(from: Cal.date(2026, 12, 15), to: Cal.date(2026, 12, 15), status: .open, tags: [])[20261215] ?? []).first {
        store.setDone(occ, true)
        let after = store.agenda(from: Cal.date(2026, 12, 8), to: Cal.date(2026, 12, 15), status: .open, tags: [])
        check(!(after[20261215] ?? []).contains { $0.item.id == occ.item.id }, "\(lang) : fait le 15")
        check((after[20261208] ?? []).contains { $0.item.id == occ.item.id }, "\(lang) : pas fait le 8")
    } else { check(false, "\(lang) : rien le 15 décembre") }
}

// --- Rosace ---
let wheel = WheelGeometry.place(in: CGSize(width: 466, height: 678), bottomInset: 34, mirrored: false, outerCount: 9)
eq(Int(wheel.center.x), 283, "centre de la rosace, en x")
check(wheel.center.x + wheel.r4 < 466 && wheel.center.y + wheel.r4 < 678 && wheel.center.x - wheel.r4 > 0, "la rosace tient à l'écran")
for i in 0..<6 { eq(wheel.hit(wheel.innerLabel(i)), .inner(i), "secteur intérieur \(i)") }
for j in 0..<9 { eq(wheel.hit(wheel.outerLabel(j)), .outer(j), "secteur extérieur \(j)") }
eq(wheel.hit(wheel.center), .hub, "moyeu")
eq(wheel.hit(CGPoint(x: wheel.center.x, y: wheel.center.y - 60)), .inner(0), "en haut : premier secteur")
eq(wheel.hit(CGPoint(x: wheel.center.x + 60, y: wheel.center.y + 30)), .inner(2), "en bas à droite : troisième secteur")
eq(wheel.hit(CGPoint(x: wheel.center.x + 120, y: wheel.center.y + 60)), .outside, "pas d'anneau extérieur du côté du bouton")
eq(wheel.hit(CGPoint(x: wheel.center.x - 300, y: wheel.center.y)), .outside, "hors de la rosace")
eq(wheel.hit(CGPoint(x: wheel.center.x - 300, y: wheel.center.y), loose: true), .outer(5), "geste glissé : la direction suffit")
let left = WheelGeometry.place(in: CGSize(width: 393, height: 852), bottomInset: 34, mirrored: true, outerCount: 9)
check(left.center.x - left.r4 > 0 && left.center.x + left.r4 < 393, "la rosace en miroir tient à l'écran")
check(left.outerLabel(0).x < left.center.x, "en miroir, l'anneau extérieur part vers la gauche")
for j in 0..<9 { eq(left.hit(left.outerLabel(j)), .outer(j), "miroir : secteur extérieur \(j)") }
let small = WheelGeometry.place(in: CGSize(width: 320, height: 568), bottomInset: 0, mirrored: false, outerCount: 9)
check(small.scale < 1 && small.center.x - small.r4 >= 0, "petit écran : la rosace rétrécit")
check(wheel.sector(inner: wheel.r1, outer: wheel.r2, from: 60, to: 120, gap: 1.5).count > 8, "contour d'un secteur")

// --- Les phrases d'exemple de la saisie rapide, dans les trois langues (now = le « maintenant » des essais) ---
for lang in [Lang.fr, .en, .ja] {
    Lang.current = lang
    Cal.reset()
    Fmt.reset()
    let dentist = p(L("Dentiste demain 15h"))
    eq(dentist.start, 15 * 60, "\(lang) : dentiste à 15 h")
    check(dentist.day != nil && dentist.day! == Cal.addDays(Cal.startOfDay(now), 1), "\(lang) : dentiste demain")
    check(!dentist.title.isEmpty && !dentist.title.contains("15"), "\(lang) : titre du dentiste « \(dentist.title) »")
    let dinner = p(L("Dîner chez Mamie samedi 19h30-22h"))
    eq(dinner.start, 19 * 60 + 30, "\(lang) : dîner à 19 h 30")
    eq(dinner.end, 22 * 60, "\(lang) : dîner jusqu'à 22 h")
    check(dinner.day.map { Cal.weekday($0) == 7 } ?? false, "\(lang) : dîner un samedi")
    let bread = p(L("Acheter du pain"))
    check(bread.day == nil && bread.start == nil && bread.title == L("Acheter du pain"), "\(lang) : le pain n'a pas de date")
    let passport = p(L("Renouveler le passeport 12/03"))
    check(passport.day.map { Cal.parts($0).m == 3 && Cal.parts($0).d == 12 } ?? false, "\(lang) : passeport le 12 mars")
    check(passport.start == nil, "\(lang) : passeport sans heure")
}
Lang.current = .fr
Cal.reset()
Fmt.reset()

print(failures == 0 ? "OK : tous les essais passent" : "\(failures) essai(s) en échec")
exit(failures == 0 ? 0 : 1)

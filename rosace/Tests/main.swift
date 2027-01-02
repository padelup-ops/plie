import Foundation

// Essais du cœur de Rosace (dates, répétitions, saisie rapide, jours fériés), sans interface.
// Sur Linux ou macOS : swiftc Rosace/{Model,Dates,Planner,Parser,Store,PhoneImport,PhoneCopy,Samples,Strings,StringsDE,WheelGeometry}.swift Tests/main.swift -o /tmp/rosace-tests && /tmp/rosace-tests

/// Les bruitages restent dans l'appli (Sound.swift) : ici, le magasin n'a besoin que de leur interrupteur.
enum Sound { static var on = true }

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
eq(keys(monthly, Cal.date(2026, 10, 1), Cal.date(2027, 3, 31)), [20261031, 20261130, 20261231, 20270131, 20270228, 20270331], "le 31 tombe le dernier jour des mois courts")
var yearly = Item(kind: .event, title: "Anniversaire", start: Cal.date(2020, 2, 29), allDay: true)
yearly.repeatRule = .yearly
eq(keys(yearly, Cal.date(2026, 1, 1), Cal.date(2028, 12, 31)), [20260228, 20270228, 20280229], "né un 29 février : le 28 les autres années")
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

// Plusieurs jours, et cela se répète : chaque jour y est.
var weekend = Item(kind: .event, title: "Garde", start: Cal.date(2026, 12, 4, 18, 0), end: Cal.date(2026, 12, 6, 17, 0))
weekend.repeatRule = .biweekly
eq(keys(weekend, Cal.date(2026, 12, 1), Cal.date(2026, 12, 31)), [20261204, 20261205, 20261206, 20261218, 20261219, 20261220], "un week-end sur deux, les trois jours")
eq(keys(weekend, Cal.date(2026, 12, 20), Cal.date(2026, 12, 20)), [20261220], "le dernier jour seul")
do {
    let grid = Planner.agenda([weekend], from: Cal.date(2026, 12, 18), to: Cal.date(2026, 12, 20), status: .open, tags: [])
    let days = [20261218, 20261219, 20261220].map { grid[$0]![0] }
    eq(days.map(\.startMinutes), [18 * 60, nil, 0], "début, journée entière, fin")
    eq(days.map(\.endMinutes), [24 * 60, nil, 17 * 60], "jusqu'à minuit, puis jusqu'à 17 h")
}
var late = Item(kind: .event, title: "Garde de nuit", start: Cal.date(2026, 12, 1, 22, 0), end: Cal.date(2026, 12, 2, 2, 0))
late.repeatRule = .daily
eq(keys(late, Cal.date(2026, 12, 10), Cal.date(2026, 12, 11)), [20261210, 20261211], "chaque nuit : une fois par jour")

// Le jour où l'on change d'heure (28 mars 2027 en France), 9 h reste 9 h.
Cal.zone = TimeZone(identifier: "Europe/Paris"); Cal.reset()
eq(Cal.minutes(Cal.at(Cal.date(2027, 3, 28), 9 * 60)), 9 * 60, "9 h le jour du passage à l'heure d'été")
eq(Cal.minutes(Cal.at(Cal.date(2027, 10, 31), 9 * 60)), 9 * 60, "9 h le jour du passage à l'heure d'hiver")
eq(Cal.key(Cal.at(Cal.date(2026, 12, 31), 24 * 60)), 20270101, "minuit : le lendemain")

// « Toute la journée » reste le même jour quand on voyage ; une heure suit l'endroit où l'on est.
do {
    let trip = Store(); trip.persists = false
    var feast = Item(kind: .event, title: "Anniversaire", start: Cal.date(2027, 5, 10), allDay: true); feast.repeatRule = .yearly
    var stay = Item(kind: .event, title: "Congés", start: Cal.date(2027, 5, 10), end: Cal.date(2027, 5, 12), allDay: true)
    stay.repeatUntil = Cal.date(2027, 6, 1)
    trip.items = [feast, stay, Item(kind: .event, title: "Appel", start: Cal.date(2027, 5, 10, 15, 0), end: Cal.date(2027, 5, 10, 16, 0))]
    // Comme quand l'appareil change de fuseau : le carnet a encore l'ancien.
    let data = trip.archiveData()!
    Cal.zone = TimeZone(identifier: "America/New_York")
    trip.changeZone()
    eq(trip.items.map { Cal.key($0.start!) }, [20270510, 20270510, 20270510], "à New York, toujours le 10 mai")
    eq(Cal.key(trip.items[1].end!), 20270512, "et jusqu'au 12")
    eq(Cal.key(trip.items[1].repeatUntil!), 20270601, "l'arrêt de la répétition aussi")
    eq(Cal.minutes(trip.items[2].start!), 9 * 60, "15 h à Paris : 9 h à New York")
    let other = Store(); other.persists = false
    check(other.restore(from: data), "sauvegarde relue à New York")
    eq(Cal.key(other.items[0].start!), 20270510, "la sauvegarde de Paris donne le même jour")
}
Cal.zone = nil; Lang.apply("fr")

// --- Une tâche qui se répète : cochée jour par jour ---
do {
    let store = Store(); store.persists = false
    var plants = Item(kind: .todo, title: "Arroser", start: Cal.date(2026, 12, 20), allDay: true); plants.repeatRule = .daily
    var bins = Item(kind: .todo, title: "Poubelles", start: Cal.date(2026, 12, 1), allDay: true); bins.repeatRule = .weekly
    let once = Item(kind: .todo, title: "Vieille tâche", start: Cal.date(2026, 12, 20), allDay: true)
    store.items = [plants, bins, once]
    eq(store.todos(status: .open).map(\.title), ["Vieille tâche", "Arroser", "Poubelles"], "dans l'ordre où il faut s'en occuper")
    eq(store.dueDay(plants).map { Cal.key($0) }, 20261228, "commencée il y a une semaine : pour aujourd'hui, pas en retard")
    eq(store.dueDay(bins).map { Cal.key($0) }, 20261229, "chaque mardi : demain")
    store.setDone(plants.id, true)
    eq(store.item(plants.id)?.done, false, "cochée pour un jour seulement")
    eq(store.dueDay(store.item(plants.id)!).map { Cal.key($0) }, 20261229, "la prochaine fois : demain")
    check(store.day(now).allSatisfy { $0.item.id != plants.id }, "elle n'est plus à faire aujourd'hui")
    check(store.day(Cal.date(2026, 12, 29)).contains { $0.item.id == plants.id }, "elle l'est demain")
    store.setDone(plants.id, false)
    eq(store.dueDay(store.item(plants.id)!).map { Cal.key($0) }, 20261228, "décochée")
    var ended = plants; ended.repeatUntil = Cal.date(2026, 12, 28); store.upsert(ended)
    store.setDone(plants.id, true)
    check(store.finished(store.item(plants.id)!), "la dernière fois cochée : la tâche est finie")
    eq(store.todos(status: .open).count, 2, "et quitte la liste")
    eq(store.todos(status: .all).count, 3, "« Tout » la montre encore")
    store.setDone(once.id, true)
    eq(store.item(once.id)?.done, true, "une tâche simple se coche pour de bon")

    // Une échéance annuelle payée : la suivante est dans un an.
    var car = Item(kind: .deadline, title: "Assurance", start: Cal.date(2026, 1, 15), allDay: true); car.repeatRule = .yearly
    store.items = [car]
    eq(store.deadlines().map { Cal.key($0.next) }, [20270115], "prochaine échéance")
    store.setDone(car.id, true)
    eq(store.deadlines().map { Cal.key($0.next) }, [20280115], "payée : la suivante")

    // Sélection multiple : un seul jour d'une répétition, un élément entier sinon.
    store.items = [bins, once]
    let picked = Set(store.agenda(from: Cal.date(2026, 12, 20), to: Cal.date(2026, 12, 22)).values.joined().map(\.pick))
    eq(picked.count, 2, "deux lignes choisies")
    store.setDone(picked, true)
    eq(store.item(bins.id)?.doneDays, [20261222], "fait ce jour-là")
    eq(store.item(once.id)?.done, true, "fait")
    check(picked.allSatisfy { store.isDone($0) }, "tout ce qui est choisi est fait")
    store.setDone(picked, false)
    check(store.item(bins.id)!.doneDays.isEmpty && !store.item(once.id)!.done, "remis à faire")
    store.delete(picked)
    eq(store.items.map(\.title), ["Poubelles"], "l'élément simple est supprimé, la répétition reste")
    eq(keys(store.items[0], Cal.date(2026, 12, 14), Cal.date(2026, 12, 31)), [20261215, 20261229], "sans le jour retiré")
    store.items = [weekend]
    eq(Cal.key(Planner.begin(of: weekend, at: Cal.date(2026, 12, 20))), 20261218, "le dimanche appartient au week-end commencé le vendredi")
    eq(Cal.key(Planner.begin(of: weekend, at: Cal.date(2026, 12, 18))), 20261218, "le premier jour est le sien")
    store.skip(weekend.id, Cal.date(2026, 12, 19))
    eq(keys(store.items[0], Cal.date(2026, 12, 1), Cal.date(2026, 12, 31)), [20261204, 20261205, 20261206], "retirer un jour d'un week-end retire ce week-end")
}

// --- Rechercher ---
do {
    let store = Store(); store.persists = false
    let tag = store.addTag("École")
    var meeting = Item(kind: .event, title: "Réunion de Léa", start: now); meeting.tagIDs = [tag.id]
    var rent = Item(kind: .deadline, title: "Loyer", start: now, allDay: true); rent.amount = "850 €"
    store.items = [meeting, rent]
    eq(store.search("reunion lea").map(\.title), ["Réunion de Léa"], "sans accents ni majuscules")
    eq(store.search("ecole").map(\.title), ["Réunion de Léa"], "par tag")
    eq(store.search("850").map(\.title), ["Loyer"], "par montant")
    check(store.search("reunion loyer").isEmpty && store.search("  ").isEmpty, "tous les mots doivent y être")
}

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
// Ce que la phrase devient, selon ce qu'on en fait.
func made(_ text: String, _ kind: Kind) -> Item {
    var item = Item(kind: kind, title: text)
    Draft.apply(Parser.parse(text, now: now), kind: kind, to: &item, now: now)
    return item
}
var m = made("Dentiste demain 15h", .event)
eq(m.title, "Dentiste", "rendez-vous : le titre seul"); eq(m.start, Cal.date(2026, 12, 29, 15, 0), "demain 15 h"); eq(m.end, Cal.date(2026, 12, 29, 16, 0), "une heure")
eq(made("Dentiste demain 15h", .memo).title, "Dentiste demain 15h", "une note garde toute la phrase")
eq(made("Appeler 8h30", .todo).start, Cal.date(2026, 12, 29, 8, 30), "8 h 30 est déjà passé : demain")
eq(made("Appeler 18h", .todo).start, Cal.date(2026, 12, 28, 18, 0), "18 h : ce soir")
eq(Draft.when(p("Appeler 18h"), now: now), "lun. 28 décembre 2026 · 18:00", "le jour est annoncé")
eq(Draft.when(p("Acheter du pain"), now: now), "", "rien à annoncer")
eq(p("Film 24h30").start, nil, "24 h 30 n'existe pas")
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
r = p("Meeting 28 August 2027")
eq(r.title, "Meeting", "title"); eq(r.day.map { Cal.key($0) }, 20270828, "28 August 2027")
Lang.apply("de")
func de(_ text: String, _ title: String, _ day: Int?, _ start: Int? = nil, _ end: Int? = nil) {
    let r = p(text)
    eq(r.title, title, "« \(text) » : titre"); eq(r.day.map { Cal.key($0) }, day, "« \(text) » : jour")
    eq(r.start, start, "« \(text) » : début"); eq(r.end, end, "« \(text) » : fin")
}
de("Zahnarzt morgen 15 Uhr", "Zahnarzt", 20261229, 900)
de("Morgen um 9.30 Uhr Friseur", "Friseur", 20261229, 570)
de("Übermorgen Müll rausbringen", "Müll rausbringen", 20261230)
de("heute Abend 20 Uhr Kino", "Kino", 20261228, 1200)
de("Meeting Freitag morgen", "Meeting", 20270101)
de("Freitagabend Essen mit Tom", "Essen mit Tom", 20270101)
de("am Samstag 19:30-22 Uhr Abendessen bei Oma", "Abendessen bei Oma", 20270102, 1170, 1320)
de("Workshop nächsten Dienstag von 9 bis 12 Uhr", "Workshop", 20261229, 540, 720)
de("Sonnabend Grillen", "Grillen", 20270102)
de("Elternabend 28. August 2027 um 18 Uhr 30", "Elternabend", 20270828, 1110)
de("Urlaub am 3. März", "Urlaub", 20270303)
de("Reisepass verlängern 12.3.", "Reisepass verlängern", 20270312)
de("TÜV 5.1. 8 Uhr", "TÜV", 20270105, 480)
de("Rechnung 31.12.2026", "Rechnung", 20261231)
de("Uhren putzen", "Uhren putzen", nil)
de("Mai Tai mixen", "Mai Tai mixen", nil)
de("Um die Ecke laufen", "Um die Ecke laufen", nil)
eq(Cal.weekday(Cal.monthGrid(now)[0]), 2, "en allemand, la semaine commence le lundi")
Holidays.setting = "auto"
for (y, m, d, name) in [(2027, 1, 1, "Neujahr"), (2027, 3, 26, "Karfreitag"), (2027, 3, 29, "Ostermontag"), (2027, 5, 1, "Tag der Arbeit"),
                        (2027, 5, 6, "Christi Himmelfahrt"), (2027, 5, 17, "Pfingstmontag"), (2027, 10, 3, "Tag der Deutschen Einheit"),
                        (2026, 12, 25, "1. Weihnachtstag"), (2026, 12, 26, "2. Weihnachtstag")] {
    eq(Holidays.name(Cal.date(y, m, d)), name, "jour férié allemand du \(d)/\(m)/\(y)")
}
eq(Holidays.name(Cal.date(2027, 7, 14)), nil, "le 14 juillet n'est pas férié en Allemagne")
Lang.apply("fr")

// --- Les rendez-vous « toute la journée » réunis sur une ligne ---
do {
    let store = Store(); store.persists = false
    let day = Cal.date(2027, 2, 10)
    func whole(_ title: String) -> Item { Item(kind: .event, title: title, start: day, allDay: true) }
    store.items = [whole("Vacances"), whole("Salon"), whole("Fête"), Item(kind: .event, title: "Dentiste", start: Cal.date(2027, 2, 10, 9, 0), end: Cal.date(2027, 2, 10, 10, 0)),
                   Item(kind: .todo, title: "Colis", start: day, allDay: true)]
    func names(_ lines: [DayLine]) -> [String] {
        lines.map { line in
            switch line {
            case .one(let occ): return occ.item.title
            case .several(let list): return "\(list.count) réunis"
            }
        }
    }
    let occs = store.day(day)
    eq(names(Planner.lines(occs, least: 2)), ["3 réunis", "Colis", "Dentiste"], "réunis à la place du premier, la tâche reste à part")
    eq(names(Planner.lines(occs, least: .max)).count, 5, "tous : un par un")
    eq(names(Planner.lines(Array(occs.prefix(1)), least: 2)), ["Fête"], "un seul : montré tel quel")
    eq(names(Planner.lines(Array(occs.prefix(1)), least: 1)), ["1 réunis"], "masqué ailleurs, réuni même seul")
    store.settings.wholeDays = "hide"
    eq(store.day(day).map(\.item.title), ["Colis", "Dentiste"], "masqués : plus dans la liste")
    eq(store.day(day, inside: true).count, 5, "mais toujours dans la journée ouverte")
    store.items = [whole("Vacances")]
    check(store.agenda(from: day, to: day)[20270210] == nil, "un jour qui n'a que des rendez-vous masqués disparaît de la liste")
    eq(try? JSONDecoder().decode(Settings.self, from: Data("{\"wholeDays\":\"all\"}".utf8)).wholeDays, "all", "le réglage est relu")
    eq(try? JSONDecoder().decode(Settings.self, from: Data("{}".utf8)).wholeDays, "group", "un ancien carnet : regroupés")
}

// --- Cocher dans la liste pendant que le détail est ouvert ---
do {
    let opened = Item(kind: .todo, title: "Colis", start: Cal.date(2026, 12, 28), allDay: true)
    var typed = opened; typed.title = "Poster le colis"
    var book = opened; book.done = true
    let merged = typed.following(book, since: opened)
    check(merged.done && merged.title == "Poster le colis", "« Enregistrer » garde le nouveau titre sans décocher")
    var unticked = opened; unticked.done = true
    var back = opened; back.hidden = true
    let kept = unticked.following(back, since: opened)
    check(kept.done && kept.hidden, "ce que le détail a changé reste, le reste suit le carnet")
}

// --- Exemples et sauvegarde ---
for lang in ["fr", "en", "ja", "de"] {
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

// --- Le calendrier de l'iPhone ---
do {
    let store = Store()
    store.persists = false
    let from = Cal.addDays(Cal.startOfDay(now), -31), to = Cal.addDays(Cal.startOfDay(now), 366)
    let family = PhoneCalendarInfo(id: "F", title: "Famille", color: 1), work = PhoneCalendarInfo(id: "T", title: "Travail", color: 2)
    let feast = PhoneCalendarInfo(id: "J", title: "Jours fériés", standard: false)
    let all = [family, work, feast]
    func at(_ day: Int, _ hour: Int) -> Date { Cal.addMinutes(Cal.addDays(Cal.startOfDay(now), day), hour * 60) }
    func event(_ key: String, _ calendar: String, _ title: String, _ day: Int, _ hour: Int) -> PhoneEvent {
        PhoneEvent(key: key, calendar: calendar, title: title, start: at(day, hour), end: at(day, hour + 1))
    }
    func read(_ events: [PhoneEvent], _ calendars: [PhoneCalendarInfo]? = nil) { store.mergePhone(events, calendars: calendars ?? all, from: from, to: to) }
    func find(_ key: String) -> Item? { store.items.first { $0.phone?.key == key } }
    func change(_ key: String, _ edit: (inout Item) -> Void) { if var item = find(key) { edit(&item); store.upsert(item) } else { check(false, "\(key) introuvable") } }

    let mine = Item(kind: .event, title: "À moi", start: at(1, 9), end: at(1, 10))
    store.upsert(mine)
    var a = event("a", "F", "Dentiste", 1, 15), b = event("b", "T", "Réunion", 2, 10)
    let holiday = event("h", "J", "Noël", 3, 0)
    let weekly = [event("w|20261229", "F", "Piano", 1, 17), event("w|20270105", "F", "Piano", 8, 17)]
    read([a, b, holiday] + weekly)
    eq(store.items.count, 1, "calendrier éteint : rien n'est repris")
    store.settings.phoneOn = true
    read([a, b, holiday] + weekly)
    eq(store.items.count, 5, "quatre rendez-vous repris, sans les jours fériés")
    eq(store.tags.map(\.name).sorted(), ["Famille", "Travail"], "un tag par calendrier")
    eq(store.tags(of: find("b")!).first?.color ?? -1, 2, "le tag a la couleur du calendrier")
    eq(store.day(at(1, 0)).map(\.item.title), ["À moi", "Dentiste", "Piano"], "rangés dans la journée, par heure")
    let before = store.items
    read([a, b, holiday] + weekly)
    check(store.items == before, "relire la même chose ne change rien")

    // Le calendrier change : Rosace suit, et garde ce qui y a été ajouté.
    change("a") { $0.note = "Apporter la carte"; $0.images = ["sample-x"]; $0.title = "Dentiste de Léa" }
    a.start = at(2, 11); a.end = at(2, 12)
    read([a, b] + weekly)
    eq(find("a")?.start, at(2, 11), "l'heure suit le calendrier")
    eq(find("a")?.title, "Dentiste de Léa", "le titre retouché ici reste")
    eq(find("a")?.note, "Apporter la carte", "la note ajoutée ici reste")
    a.title = "Orthodontiste"
    read([a, b] + weekly)
    eq(find("a")?.title, "Orthodontiste", "un titre changé dans le calendrier gagne")
    change("b") { $0.start = at(4, 8); $0.end = at(4, 9) }
    read([a, b] + weekly)
    eq(find("b")?.start, at(4, 8), "une heure changée ici reste tant que le calendrier ne bouge pas")

    // Supprimer.
    store.delete([find("w|20261229")!.id])
    read([a, b] + weekly)
    check(find("w|20261229") == nil, "retiré de Rosace : ne revient pas")
    check(find("w|20270105") != nil, "les autres jours de la répétition restent")
    read([weekly[1]])
    check(find("b") == nil, "supprimé du calendrier : disparaît")
    eq(find("a")?.tentative, true, "supprimé du calendrier mais complété ici : gardé, à confirmer")
    store.confirm(find("a")!.id)
    read([weekly[1]])
    eq(find("a")?.tentative, false, "une fois confirmé, il le reste")
    read([a, weekly[1]])
    eq(find("a")?.phone?.gone, false, "revenu dans le calendrier : le lien reprend")
    check(store.items.contains { $0.id == mine.id }, "ce qui a été créé dans Rosace n'est jamais touché")

    // Un rendez-vous simple devient une répétition : pas de doublon.
    a.key = "a|20261230"
    read([a, weekly[1]])
    eq(store.items.filter { $0.title == "Orthodontiste" }.count, 1, "changement d'identifiant : pas de doublon")
    eq(find("a|20261230")?.images ?? [], ["sample-x"], "et les images suivent")
    // Partagé entre deux calendriers : une seule fois.
    b.calendar = "F"
    read([a, b, event("b", "T", "Réunion", 2, 10), weekly[1]])
    eq(store.items.filter { $0.title == "Réunion" }.count, 1, "un rendez-vous partagé n'apparaît qu'une fois")

    // Le passé lointain reste ; une lecture vide (calendriers pas encore chargés) ne vide rien.
    var old = Item(phone: event("vieux", "F", "Vieux", -90, 9), tag: nil)
    old.done = false
    store.upsert(old)
    let count = store.items.count
    read([], [])
    eq(store.items.count, count, "aucun calendrier : rien n'est touché")
    read([a, b, weekly[1]])
    check(find("vieux") != nil, "un ancien rendez-vous, hors de l'intervalle lu, est gardé")

    // Choisir ses calendriers.
    store.settings.phoneChoices = ["F": false, "J": true]
    read([a, b, holiday, weekly[1]])
    check(find("w|20270105") == nil && find("h") != nil, "un calendrier écarté s'en va, un calendrier choisi arrive")
    check(find("a|20261230") != nil, "ce qui a été complété reste, même si son calendrier est écarté")

    // Sauvegarde et relecture.
    store.settings.introSeen = true
    store.settings.paneShare = 0.45
    let data = store.archiveData()!
    let copy = Store()
    copy.persists = false
    check(copy.restore(from: data) && copy.items == store.items && copy.settings == store.settings, "la sauvegarde garde les liens")

    store.stopPhone()
    eq(store.items.map(\.title).sorted(), ["Orthodontiste", "À moi"].sorted(), "éteint : ne restent que les miens et le complété")
    eq(store.tags.map(\.name), ["Famille"], "les tags qui ne servent plus s'en vont")
    store.settings.phoneOn = true
    store.settings.phoneChoices = [:]
    read([a, b, weekly[1]])
    eq(store.items.filter { $0.title == "Orthodontiste" }.count, 1, "rallumé : pas de doublon")
    store.clearAll()
    check(store.items.isEmpty && !store.settings.phoneOn && store.settings.phoneIgnored.isEmpty, "tout effacer oublie aussi le calendrier")

    // Plusieurs jours, toute la journée ; et la vitesse avec un calendrier bien rempli.
    store.settings.phoneOn = true
    let trip = PhoneEvent(key: "v", calendar: "F", title: "Vacances", start: Cal.addDays(Cal.startOfDay(now), 5), end: Cal.addDays(Cal.startOfDay(now), 8), allDay: true)
    read([trip] + (0..<3000).map { event("n\($0)", "T", "R\($0)", $0 % 360, 8 + $0 % 10) })
    eq((5...8).filter { d in store.day(at(d, 0)).contains { $0.item.title == "Vacances" && $0.allDay } }.count, 4, "quatre jours de vacances")
    check(!store.day(at(9, 0)).contains { $0.item.title == "Vacances" }, "et pas un de plus")
    let clock = Date()
    for _ in 0..<10 { _ = store.agenda(from: Cal.startOfDay(now), to: at(41, 0)) }
    let ms = Date().timeIntervalSince(clock) * 100
    check(ms < 60, "un mois avec 3000 rendez-vous se calcule en \(Int(ms)) ms")
    print("mois avec 3000 rendez-vous : \(Int(ms)) ms")

    eq(PhonePalette.nearest(0.1, 0.4, 1), 2, "bleu")
    eq(PhonePalette.nearest(0.4, 0.8, 0.2), 4, "vert")
    eq(PhonePalette.nearest(1, 0.8, 0), 5, "jaune")
    eq(PhonePalette.nearest(0.5, 0.5, 0.52), 6, "gris")
    eq(PhonePalette.nearest(1, 0.2, 0.25), 8, "rouge")
    eq(PhonePalette.nearest(1, 0.18, 0.55), 9, "rose")
    eq(PhonePalette.nearest(0.35, 0.78, 0.98), 10, "bleu ciel")
}

// --- La copie vers le calendrier de l'iPhone ---
do {
    let spoken = Lang.current
    Lang.current = .fr
    defer { Lang.current = spoken }
    let today = Cal.startOfDay(now)
    func item(_ title: String, _ day: Date, _ from: Int, _ to: Int, _ edit: (inout Item) -> Void = { _ in }) -> Item {
        var item = Item(kind: .event, title: title, start: Cal.at(day, from), end: Cal.at(day, to))
        edit(&item)
        return item
    }
    /// Les jours où la copie tombe, calculés comme le ferait l'app Calendrier (RFC 5545), sans passer par Planner.
    func days(_ copy: PhoneCopy, until: Date) -> [Int] {
        guard let beat = copy.beat else { return [Cal.key(copy.start)] }
        let first = Cal.startOfDay(copy.start), p = Cal.parts(first)
        var out: [Date] = [], turn = 0
        while turn < 5000 {
            var day: Date?
            switch beat.every {
            case .daily: day = Cal.addDays(first, turn * beat.interval)
            case .weekly: day = Cal.addDays(first, 7 * turn * beat.interval)
            case .monthly:
                let month = Cal.addMonths(Cal.date(p.y, p.m, 1), turn * beat.interval), q = Cal.parts(month)
                let length = Cal.daysBetween(month, Cal.addMonths(month, 1))
                let wanted = beat.days.isEmpty ? [p.d] : beat.days.map { $0 < 0 ? length + 1 + $0 : $0 }
                let real = wanted.filter { $0 <= length }
                day = (beat.positions == [-1] ? real.last : real.first).map { Cal.date(q.y, q.m, $0) }
            default: day = Cal.parts(Cal.date(p.y + turn, p.m, p.d)).d == p.d ? Cal.date(p.y + turn, p.m, p.d) : nil
            }
            turn += 1
            guard let day else { continue }
            if let count = beat.count, out.count >= count { break }
            if day > until { break }
            out.append(day)
        }
        return out.filter { day in !copy.skips.contains(day) }.map { Cal.key($0) }
    }
    func same(_ item: Item, _ what: String, years: Int = 3, line: Int = #line) {
        let until = Cal.addDays(Cal.startOfDay(item.start!), years * 366)
        let mine = Planner.starts(of: item, from: Cal.startOfDay(item.start!), to: until).map { Cal.key($0) }
        guard let copy = PhoneCopy(item) else { eq([Int](), mine, what + " : pas de copie", line: line); return }
        eq(days(copy, until: until), mine, what, line: line)
        check(copy.end >= copy.start, what + " : la fin après le début", line: line)
    }

    let plain = item("Dentiste", today, 15 * 60, 16 * 60) { $0.emoji = "🦷"; $0.note = "Carte"; $0.link = "doc.fr"; $0.place = Place(name: "Lille", lat: 50.6, lon: 3) }
    let copy = PhoneCopy(plain)
    eq(copy?.title, "🦷 Dentiste", "titre avec son emoji")
    eq(copy?.start, plain.start, "même début")
    eq(copy?.end, plain.end, "même fin")
    check(copy?.place?.lat == 50.6 && copy?.note == "Carte" && copy?.link == "doc.fr" && copy?.beat == nil, "lieu, note et lien")
    eq(PhoneCopy(item("Cinéma", today, 20 * 60, 22 * 60) { $0.tentative = true })?.title, "Cinéma (à confirmer)", "provisoire")
    eq(PhoneCopy(item("", today, 20 * 60, 22 * 60))?.title, "Sans titre", "sans titre")
    eq(PhoneCopy(item("Court", today, 600, 600) { $0.end = nil })?.end, Cal.at(today, 600), "sans fin : une heure précise")
    // Ce qui n'est pas copié.
    check(PhoneCopy(Item(kind: .todo, title: "Pain", start: now)) == nil, "une tâche n'est pas copiée")
    check(PhoneCopy(Item(kind: .memo, title: "Idée")) == nil, "une note non plus")
    check(PhoneCopy(Item(kind: .event, title: "Un jour")) == nil, "ni un rendez-vous sans date")
    check(PhoneCopy(item("Surprise", today, 600, 660) { $0.hidden = true }) == nil, "ni ce qui est masqué")
    check(PhoneCopy(item("À classer", today, 600, 660) { $0.inbox = true }) == nil, "ni ce qui attend dans la boîte")
    check(PhoneCopy(Item(phone: PhoneEvent(key: "a", calendar: "F", title: "Repris", start: now, end: now), tag: nil)) == nil, "ni ce qui vient du calendrier")
    // Journées entières : du premier au dernier jour compris.
    let trip = Item(kind: .event, title: "Voyage", start: today, end: Cal.addDays(today, 2), allDay: true)
    eq(PhoneCopy(trip)?.start, today, "voyage : premier jour")
    eq(PhoneCopy(trip).map { Cal.key($0.end) }, Cal.key(Cal.addDays(today, 2)), "voyage : dernier jour")
    eq(PhoneCopy(Item(kind: .event, title: "Férié", start: today, allDay: true)).map { Cal.key($0.end) }, Cal.key(today), "un seul jour")
    // Répétitions : les mêmes jours que dans Rosace.
    for rule in Repeat.allCases where rule != .none {
        same(item("R", today, 600, 660) { $0.repeatRule = rule }, "répétition \(rule)")
        same(item("R", today, 600, 660) { $0.repeatRule = rule; $0.repeatUntil = Cal.addDays(today, 800) }, "répétition \(rule), avec une fin")
    }
    for day in 28...31 {
        same(item("Loyer", Cal.date(2027, 1, day), 600, 660) { $0.repeatRule = .monthly }, "le \(day) de chaque mois")
        same(item("Loyer", Cal.date(2027, 1, day), 600, 660) { $0.repeatRule = .monthly; $0.skipDays = [20270100 + day] }, "le \(day), premier mois sauté")
    }
    same(item("Né un 29", Cal.date(2028, 2, 29), 600, 660) { $0.repeatRule = .yearly }, "né un 29 février", years: 9)
    let lesson = item("Piano", today, 17 * 60, 18 * 60) { $0.repeatRule = .weekly; $0.skipDays = [20270104, 20270106, 20270118] }
    eq(PhoneCopy(lesson)?.skips, [Cal.date(2027, 1, 4), Cal.date(2027, 1, 18)], "les jours sautés, sans ceux où rien n'a lieu")
    same(lesson, "piano, deux jours sautés")
    same(item("Piano", today, 600, 660) { $0.repeatRule = .weekly; $0.skipDays = [20261228, 20270104, 20270118]; $0.repeatUntil = Cal.date(2027, 2, 15) }, "les deux premiers sautés, avec une fin")
    check(PhoneCopy(item("Piano", today, 600, 660) { $0.repeatRule = .daily; $0.skipDays = [20261228, 20261229]; $0.repeatUntil = Cal.date(2026, 12, 29) }) == nil, "tous sautés : rien")
    eq(PhoneCopy(item("Nuit", today, 22 * 60, 26 * 60) { $0.repeatRule = .daily }).map { $0.end.timeIntervalSince($0.start) }, 4 * 3600, "de 22 h à 2 h")

    // Ce qui change d'une fois à l'autre.
    var copies = PhoneCopies()
    let a = plain.id.uuidString, b = lesson.id.uuidString
    var wanted = PhoneCopy.all([plain, lesson, Item(kind: .todo, title: "Pain", start: now)])
    eq(copies.plan(wanted), PhoneCopies.Plan(add: [a, b].sorted()), "première fois : tout est à ajouter")
    for (key, copy) in wanted { copies.marks[key] = PhoneCopies.Mark(event: "ev-" + key, copy: copy) }
    check(copies.plan(wanted).isEmpty, "rien n'a changé")
    let saved = try! JSONDecoder().decode(PhoneCopies.self, from: JSONEncoder().encode(copies))
    check(saved == copies && saved.plan(wanted).isEmpty, "rien n'a changé non plus après avoir fermé l'appli")
    var moved = plain
    moved.start = Cal.at(today, 18 * 60); moved.end = Cal.at(today, 19 * 60)
    wanted = PhoneCopy.all([moved])
    eq(copies.plan(wanted), PhoneCopies.Plan(remove: [b], change: [a]), "un changé, un supprimé")
    eq(copies.plan([:]).remove.count, 2, "éteint : tout est à retirer")
    var tinted = plain
    tinted.color = 3; tinted.images = ["x.jpg"]; tinted.modified = Date()
    check(!copies.plan(PhoneCopy.all([tinted, lesson])).change.contains(a), "une couleur ou une image ne change rien là-bas")
    // Nos copies ne reviennent pas dans Rosace.
    check(copies.owns(event: "ev-" + a, title: "Autre", start: now), "reconnue à son identifiant")
    check(copies.owns(event: "nouveau", title: "🦷 Dentiste", start: plain.start!), "reconnue à son titre et à son heure")
    check(copies.owns(event: "nouveau", title: "Piano", start: Cal.at(Cal.addDays(today, 21), 17 * 60)), "une séance reconnue aussi")
    check(copies.owns(event: "ev-" + b + "/RID=1", title: "Piano", start: now), "une séance déplacée à la main aussi")
    check(!copies.owns(event: "nouveau", title: "Piano", start: Cal.at(today, 9 * 60)), "un autre piano, à 9 h, n'est pas à nous")
    check(!copies.owns(event: "nouveau", title: "🦷 Dentiste", start: now), "un autre dentiste non plus")
}

// --- Couleur et page d'ouverture ---
do {
    var item = Item(kind: .event, title: "Piano")
    check(try! JSONDecoder().decode(Item.self, from: JSONEncoder().encode(item)).color == nil, "sans couleur : celle du tag")
    item.color = 10
    eq(try! JSONDecoder().decode(Item.self, from: JSONEncoder().encode(item)).color, 10, "la couleur est gardée")
    var settings = Settings()
    eq(try! JSONDecoder().decode(Settings.self, from: Data("{}".utf8)).opening, "home", "ancienne sauvegarde : l'accueil")
    settings.opening = "month"; settings.phoneCopy = true
    let back = try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
    check(back.opening == "month" && back.phoneCopy, "les nouveaux réglages sont gardés")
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

// --- Les phrases d'exemple de la saisie rapide, dans toutes les langues (now = le « maintenant » des essais) ---
for lang in [Lang.fr, .en, .ja, .de] {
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

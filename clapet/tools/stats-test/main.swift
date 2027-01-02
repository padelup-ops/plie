// Essai autonome du temps ouvert et du mode Repos de Foldly (clapet/Shared/ClapetStats.swift), lancé sur le Mac de
// compilation avant chaque build :
//   swiftc clapet/Shared/ClapetStats.swift clapet/Shared/Flags.swift clapet/tools/stats-test/main.swift -o essai && ./essai
// Le cas d'un utilisateur : le raccourci « Foldly repos » passe le soir, « Foldly utilisé » ne passe pas le matin
// (iPhone verrouillé), le repos restait allumé pour toujours et tout le temps ouvert tombait à 0.

import Foundation

let cal = Calendar.current
/// Le jour 1 à minuit, puis des heures comptées depuis là (36 = le jour 2 à midi).
let base = cal.date(from: DateComponents(year: 2026, month: 11, day: 25))!
func at(_ hours: Double) -> Date { base.addingTimeInterval(hours * 3600) }
let later = at(24 * 6)

func fresh() -> ClapetStats {
    var s = ClapetStats()
    s.nightOn = false   // seulement le repos du raccourci, pas les heures de repos réglées dans l'app
    return s
}

var failed = 0
func check(_ name: String, _ ok: Bool, _ detail: String) {
    if !ok { failed += 1 }
    print("\(ok ? "ok    " : "RATÉ  ") \(name) : \(detail)")
}
func minutes(_ t: TimeInterval) -> Int { Int((t / 60).rounded()) }

// 1. Une nuit normale : ouvert de 22 h à 8 h, repos de 23 h à 7 h (les deux raccourcis passent).
do {
    var s = fresh()
    s.startOpen(at(22), event: true)
    s.startRest(at(23))
    s.endRest(at(31))
    s.endOpen(at(32), event: true)
    let d1 = minutes(s.openTime(at(12), now: later)), d2 = minutes(s.openTime(at(36), now: later))
    check("nuit normale", d1 == 60 && d2 == 60 && !s.isResting(at(33)) && s.restSince == nil,
          "jour 1 \(d1) min, jour 2 \(d2) min (attendu 60 et 60)")
}

// 2. « Foldly utilisé » ne passe pas : le lendemain après-midi, le temps ouvert compte de nouveau.
do {
    var s = fresh()
    s.startRest(at(23))
    s.startOpen(at(39), event: true)
    s.endOpen(at(40), event: true)
    let d2 = minutes(s.openTime(at(36), now: later))
    check("repos resté allumé, l'après-midi", d2 == 60 && s.restSince == nil && !s.isResting(at(41)),
          "jour 2 \(d2) min (attendu 60), repos fini : \(s.restSince == nil)")
}

// 3. Le même, avec une ouverture le matin (encore dans les 12 h : au repos) puis une l'après-midi (comptée).
do {
    var s = fresh()
    s.startRest(at(23))
    s.startOpen(at(33), event: true)
    s.endOpen(at(34), event: true)
    let morning = minutes(s.openTime(at(36), now: later)), rest = minutes(s.restTime(at(36), now: later))
    s.startOpen(at(36), event: true)
    s.endOpen(at(37), event: true)
    let day = minutes(s.openTime(at(36), now: later))
    check("repos resté allumé, matin puis après-midi", morning == 0 && rest == 60 && day == 60,
          "matin \(morning) min compté, \(rest) min au repos, journée \(day) min (attendu 0, 60, 60)")
}

// 4. Un repos commencé avec une ancienne version (pas de début connu) : il finit 12 h après la dernière fermeture.
do {
    var s = fresh()
    s.restSince = at(23)
    s.startOpen(at(33), event: true)
    s.endOpen(at(34), event: true)
    let began = s.restBegan
    s.startOpen(at(36), event: true)
    s.endOpen(at(37), event: true)
    let day = minutes(s.openTime(at(36), now: later))
    check("repos d'une ancienne version", began == at(23) && day == 60 && s.restSince == nil,
          "journée \(day) min (attendu 60), début retrouvé : \(began == at(23))")
}

// 5. En direct : Duo ouvert depuis 15 h, il est 15 h 30, le repos de la veille est resté allumé.
do {
    var s = fresh()
    s.startRest(at(23))
    s.startOpen(at(39), event: true)
    let live = minutes(s.openTime(at(39.5), now: at(39.5)))
    check("en direct, repos de la veille", live == 30 && !s.isResting(at(39.5)), "\(live) min (attendu 30)")
}

// 6. Pendant le repos (dans les 12 h), le temps ouvert n'est pas compté et le repos est annoncé.
do {
    var s = fresh()
    s.startOpen(at(22), event: true)
    s.startRest(at(23))
    let live = minutes(s.openTime(at(26), now: at(26))), rest = minutes(s.restTime(at(26), now: at(26)))
    check("pendant le repos", live == 0 && rest == 120 && s.isResting(at(26)),
          "\(live) min compté, \(rest) min au repos depuis minuit (attendu 0 et 120), repos annoncé : \(s.isResting(at(26)))")
}

// 7. Un nouveau « Foldly repos » le soir suivant repart de zéro, même si le précédent n'a jamais été arrêté.
do {
    var s = fresh()
    s.startRest(at(23))
    s.startRest(at(47))
    check("nouveau repos le lendemain soir", s.restBegan == at(47) && s.isResting(at(48)) && !s.isResting(at(60)),
          "début \(s.restBegan == at(47) ? "le lendemain 23 h" : "ancien"), fini 12 h après : \(!s.isResting(at(60)))")
}

// 8. Les chiffres se relisent tels quels (le début du repos compris).
do {
    var s = fresh()
    s.startRest(at(23))
    let data = try JSONEncoder().encode(s)
    let back = try JSONDecoder().decode(ClapetStats.self, from: data)
    check("enregistrement", back.restBegan == s.restBegan && back.restSince == s.restSince, "début du repos relu : \(back.restBegan == s.restBegan)")
}

// 9. La charnière manipulée à moitié ouverte (entre 16° et 40°, comme dans le carnet d'un utilisateur) : un seul pli.
do {
    var state: Bool? = false
    var closes = 0, opens = 0
    let readings: [(Bool?, Double)] = [(false, 47), (true, 16), (false, 27), (true, 24), (false, 26), (true, 25), (false, 25),
                                       (true, 17), (false, 39), (true, 20), (false, 40), (true, 23), (false, 180), (true, 63), (false, 85)]
    for (c, d) in readings {
        guard let now = ClapetStats.hingeReading(closed: c, degrees: d, wasClosed: state) else { continue }
        if let s = state, s != now { if now { closes += 1 } else { opens += 1 } }
        state = now
    }
    check("charnière à moitié ouverte", closes == 2 && opens == 2, "\(closes) plis, \(opens) ouvertures (attendu 2 et 2)")
}

// 10. Le bilan de la charnière : la comparaison avec la référence, une ouverture trop rapide refusée, l'historique.
do {
    let base = HingeCheckup(date: Date(timeIntervalSince1970: 0), closed: 1, flat: 179, jump: 4, sag: 0.5)
    let same = HingeCheckup(date: Date(), closed: 1.5, flat: 178.5, jump: 6, sag: 1)
    let worn = HingeCheckup(date: Date(), closed: 4.5, flat: 176, jump: 16, sag: 5)
    let ref = HingeCheckup.overall(HingeCheckup.compare(base, to: nil)) == .reference
    let ok1 = HingeCheckup.overall(HingeCheckup.compare(same, to: base)) == .same
    let ok2 = HingeCheckup.compare(worn, to: base).allSatisfy { $0.level == .changed }
    // Peu de lectures (l'app change d'écran pendant l'ouverture) : l'angle à plat est lu, la fluidité n'est pas mesurée
    // ni comparée. Rien n'est refusé.
    let sparse = HingeCheckup.opening([(0, 5), (0.2, 40), (0.4, 120), (0.6, 178), (0.8, 179)])
    let noJump = HingeCheckup(date: Date(), closed: 1, flat: 179, jump: -1, sag: 0.5)
    let fast = sparse.map { $0.flat == 179 && $0.jump == -1 } == true
        && !HingeCheckup.compare(noJump, to: base).contains { $0.metric == .jump }
        && HingeCheckup.overall(HingeCheckup.compare(noJump, to: base)) == .same
    var slow: [(t: Double, deg: Double)] = []
    for i in 0...30 { slow.append((Double(i) * 0.1, min(179.5, 5 + Double(i) * 6))) }
    let m = HingeCheckup.opening(slow)
    let measured = m.map { abs($0.flat - 179.5) < 0.01 && abs($0.jump - 6) < 0.01 } ?? false
    let d = UserDefaults(suiteName: "hinge-test")!
    d.removePersistentDomain(forName: "hinge-test")
    HingeCheckup.save((0..<30).map { HingeCheckup(date: Date(timeIntervalSince1970: Double($0) * 86400 * 31), closed: Double($0), flat: 179, jump: 4, sag: 1) }, d)
    let kept = HingeCheckup.load(d)
    let history = kept.count == 24 && kept.first?.closed == 0 && kept.last?.closed == 29
    let due = HingeCheckup.due([]) && !HingeCheckup.due([same])
        && HingeCheckup.canRun(count: 1, hasPlus: false) && !HingeCheckup.canRun(count: 2, hasPlus: false)
        && HingeCheckup.canRun(count: 9, hasPlus: true) && HingeCheckup.freeLeft(0) == 2 && HingeCheckup.freeLeft(5) == 0
    check("bilan de la charnière", ref && ok1 && ok2 && fast && measured && history && due,
          "référence \(ref), pareil \(ok1), usé \(ok2), peu de lectures acceptées \(fast), mesure \(measured), historique \(history), rappel \(due)")
}

// L'automatisation répond-elle encore ? (AutoHealth) et le test en direct (AutoTest)
do {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func sec(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    // Jamais installée : aucun pli vu par la charnière ne déclenche d'alerte.
    var never = AutoHealth()
    for i in 0..<10 { never.hingeClose(sec(Double(i) * 60)); never.hingeOpen(sec(Double(i) * 60 + 30)) }
    never.settle(sec(3600))
    let quietNever = !never.silent && never.closeMisses == 0 && never.openMisses == 0

    // Installée et qui répond (après ou juste avant la charnière) : rien.
    var good = AutoHealth()
    good.autoClose(sec(0))
    for i in 1...6 {
        let t = Double(i) * 100
        good.hingeClose(sec(t)); good.autoClose(sec(t + 2))
    }
    good.autoClose(sec(1000)); good.hingeClose(sec(1001))
    good.settle(sec(2000))
    let quietGood = !good.silent && good.closeMisses == 0 && good.pendingClose == nil

    // Elle ne répond plus : 2 plis sans réponse ne suffisent pas, le 3e alerte.
    var lost = AutoHealth()
    lost.autoClose(sec(0))
    lost.hingeClose(sec(100)); lost.hingeClose(sec(200)); lost.settle(sec(300))
    let two = lost.closeMisses == 2 && !lost.silent
    lost.hingeClose(sec(400)); lost.settle(sec(500))
    let three = lost.closeMisses == 3 && lost.silent && lost.closeSilent && !lost.openSilent
    // « Masquer » : plus d'alerte, jusqu'à ce qu'elle réponde de nouveau.
    lost.muted = true
    let muted = !lost.silent
    lost.autoClose(sec(600))
    let back = !lost.silent && lost.closeMisses == 0 && !lost.muted
    // Un pli manqué de temps en temps ne s'accumule pas : une réponse remet à zéro.
    var flaky = AutoHealth()
    flaky.autoClose(sec(0))
    for i in 1...5 {
        let t = Double(i) * 1000
        flaky.hingeClose(sec(t)); flaky.hingeClose(sec(t + 100)); flaky.hingeClose(sec(t + 200)); flaky.autoClose(sec(t + 201))
    }
    let neverAlarms = !flaky.silent && flaky.closeMisses == 0

    // L'automatisation « ouvert » est facultative : attendue seulement une fois qu'elle a répondu.
    var opn = AutoHealth()
    opn.autoClose(sec(0))
    for i in 1...5 { opn.hingeOpen(sec(Double(i) * 100)) }
    opn.settle(sec(1000))
    let optionalOK = !opn.silent && opn.openMisses == 0
    opn.autoOpen(sec(1100))
    for i in 0..<3 { opn.hingeOpen(sec(1200 + Double(i) * 100)) }
    opn.settle(sec(2000))
    let openLost = opn.silent && opn.openSilent && !opn.closeSilent

    // Sauvegarde : relue telle quelle ; sans sauvegarde, on part du dernier comptage automatique connu.
    let suite = "foldly.autohealth.test"
    let d = UserDefaults(suiteName: suite)!
    d.removePersistentDomain(forName: suite)
    let seeded = AutoHealth.load(seed: sec(-50), d)
    let seedOK = seeded.closeLast == sec(-50) && seeded.openLast == nil
    AutoHealth.record(seed: nil, d) { $0.autoClose(sec(5), screen: 852) }
    let saved = AutoHealth.load(seed: nil, d)
    let saveOK = saved.closeLast == sec(5) && saved.closeScreen == 852 && saved.closeMisses == 0
    d.removePersistentDomain(forName: suite)

    check("automatisation : suivi", quietNever && quietGood && two && three && muted && back && neverAlarms && optionalOK && openLost && seedOK && saveOK,
          "jamais installée \(quietNever), répond \(quietGood), 2 ratés \(two), 3 ratés \(three), masquée \(muted), revenue \(back), ratés isolés \(neverAlarms), ouvert facultatif \(optionalOK), ouvert perdu \(openLost), départ \(seedOK), sauvegarde \(saveOK)")

    // Le test en direct.
    var test = AutoTest(started: sec(0))
    var h = AutoHealth()
    h.autoClose(sec(-500)); h.autoOpen(sec(-400))   // avant le test : ne compte pas
    let waiting = test.phase(h, now: sec(5)) == .waiting(closed: false)
    test.hingeClosed = sec(10)
    let closed = test.phase(h, now: sec(11)) == .waiting(closed: true)
    test.hingeOpened = sec(20)
    let checking = test.phase(h, now: sec(22)) == .checking
    let noneOK = test.phase(h, now: sec(30)) == .done(AutoTest.Result.none)
    var hClose = h; hClose.autoClose(sec(12))
    let closeOnly = test.phase(hClose, now: sec(30)) == .done(.closeOnly) && test.phase(hClose, now: sec(22)) == .checking
    var hBoth = hClose; hBoth.autoOpen(sec(21))
    let both = test.phase(hBoth, now: sec(22)) == .done(.both)
    var hOpen = h; hOpen.autoOpen(sec(21))
    let openOnly = test.phase(hOpen, now: sec(30)) == .done(.openOnly)
    // Sans geste : le test s'arrête tout seul.
    let idle = AutoTest(started: sec(0))
    let noGesture = idle.phase(h, now: sec(80)) == .waiting(closed: false) && idle.phase(h, now: sec(100)) == .done(.noGesture)
    // La charnière n'a rien donné, mais l'automatisation « fermé » a répondu : le pli est bien vu.
    let autoSeen = idle.phase(hClose, now: sec(15)) == .waiting(closed: true) && idle.phase(hClose, now: sec(100)) == .done(.closeOnly)
    check("automatisation : test en direct", waiting && closed && checking && noneOK && closeOnly && both && openOnly && noGesture && autoSeen,
          "attente \(waiting), fermé \(closed), vérification \(checking), aucune \(noneOK), fermé seul \(closeOnly), les deux \(both), ouvert seul \(openOnly), sans geste \(noGesture), vu par l'automatisation \(autoSeen)")

    // « Fermé » et « ouvert » envoyés ensemble (Rubén, 7/12 : une automatisation sur « ouvert ou fermé »).
    var tTogether = AutoTest(started: sec(0))
    tTogether.hingeClosed = sec(10)
    var hTogether = h; hTogether.autoClose(sec(11)); hTogether.autoOpen(sec(12))
    let togetherTest = tTogether.phase(hTogether, now: sec(13)) == .done(.together)
    // Un vrai pli puis une vraie réouverture rapide reste « les deux ».
    var tQuick = AutoTest(started: sec(0))
    tQuick.hingeClosed = sec(10); tQuick.hingeOpened = sec(11)
    var hQuick = h; hQuick.autoClose(sec(10.5)); hQuick.autoOpen(sec(11.5))
    let quickBoth = tQuick.phase(hQuick, now: sec(12)) == .done(.both)
    // Sur la durée : des paires à 1 ou 2 s, dans les deux ordres.
    var pairs = AutoHealth()
    pairs.autoClose(sec(0)); pairs.autoOpen(sec(11))       // 11 s : pas une paire
    pairs.autoOpen(sec(4000)); pairs.autoClose(sec(4001))
    pairs.autoClose(sec(9000)); pairs.autoOpen(sec(9002))
    let notYet = !pairs.together
    pairs.autoClose(sec(15000)); pairs.autoOpen(sec(15001))
    pairs.autoOpen(sec(20000)); pairs.autoClose(sec(20002))
    let flagged = pairs.together
    // Bien réglé : des plis et des ouvertures espacés, avec un coup d'œil rapide de temps en temps.
    var normal = AutoHealth()
    var clock: TimeInterval = 0
    for i in 0..<10 {
        normal.autoClose(sec(clock)); clock += i == 3 ? 3 : 600
        normal.autoOpen(sec(clock)); clock += 900
    }
    let normalOK = !normal.together
    let pairsSaved = (try? JSONDecoder().decode(AutoHealth.self, from: JSONEncoder().encode(pairs)))?.together == true
    check("automatisation : fermé et ouvert ensemble", togetherTest && quickBoth && notYet && flagged && normalOK && pairsSaved,
          "test \(togetherTest), vrai geste rapide \(quickBoth), pas encore \(notYet), repéré \(flagged), bien réglé \(normalOK), sauvegarde \(pairsSaved)")
}

// Jamais mis en place : l'accueil passe de la proposition à l'alerte (AutoSetup).
do {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let early = !AutoSetup.needsHelp(autoLast: nil, installed: nil, folds: 4, now: t0)
    let many = AutoSetup.needsHelp(autoLast: nil, installed: nil, folds: 5, now: t0)
    let justInstalled = !AutoSetup.needsHelp(autoLast: nil, installed: t0.addingTimeInterval(-60), folds: 1, now: t0)
    let noAnswer = AutoSetup.needsHelp(autoLast: nil, installed: t0.addingTimeInterval(-121), folds: 1, now: t0)
    let works = !AutoSetup.needsHelp(autoLast: t0, installed: t0.addingTimeInterval(-900), folds: 500, now: t0)
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    func d(_ day: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h))! }
    let nextDay = AutoSetup.reminderDate(from: d(5, 15), calendar: cal) == d(6, 15)
    let night = AutoSetup.reminderDate(from: d(5, 23), calendar: cal) == d(7, 10)
    check("comptage automatique jamais mis en place", early && many && justInstalled && noAnswer && works && nextDay && night,
          "peu de plis \(early), 5 plis \(many), vient d'installer \(justInstalled), sans réponse \(noAnswer), marche \(works), rappel \(nextDay), la nuit \(night)")
}

// Certificat de pliage (revente) : plis de ce Duo, depuis quand, moyenne, dernier bilan, corrections à la main.
do {
    var s = fresh()
    s.eachMove = false
    s.firstDay = ClapetStats.key(base)
    s.totalCloses = 900
    let now = at(24 * 9 + 12)                       // jour 10
    let all = FoldCertificate(stats: s, checkups: [], now: now)
    let allOK = all.folds == 900 && all.days == 10 && Int(all.perDay) == 90 && abs(all.benchmarkShare - 0.009) < 1e-9
        && all.checkupDate == nil && !all.handEdited
    // Un nouveau Duo au jour 6 : seulement ses plis, ses jours, ses bilans.
    s.duoStart = 600
    s.duoSince = at(24 * 5 + 10)
    let old = HingeCheckup(date: at(24 * 2), closed: 1, flat: 179, jump: 4, sag: 0.5)
    let first = HingeCheckup(date: at(24 * 6), closed: 1, flat: 179, jump: 4, sag: 0.5)
    let worn = HingeCheckup(date: at(24 * 8), closed: 4.5, flat: 176, jump: 16, sag: 5)
    let duo = FoldCertificate(stats: s, checkups: [worn, old, first], now: now)
    let duoOK = duo.folds == 300 && duo.days == 5 && Int(duo.perDay) == 60 && duo.checkupDate == worn.date && duo.checkupLevel == .changed
    let one = FoldCertificate(stats: s, checkups: [old, first], now: now).checkupLevel == .reference
    // Corrigé à la main : le certificat le dit, même après sauvegarde et fusion.
    var e = s; e.handEdited = true
    let saved = (try? JSONDecoder().decode(ClapetStats.self, from: JSONEncoder().encode(e)))?.handEdited == true
    let merged = s.merged(with: e).handEdited && FoldCertificate(stats: e, checkups: [], now: now).handEdited
    check("certificat de pliage", allOK && duoOK && one && saved && merged,
          "tout \(allOK) (\(all.folds), \(all.days) j), ce Duo \(duoOK) (\(duo.folds), \(duo.days) j, \(String(describing: duo.checkupLevel))), premier bilan \(one), sauvegarde \(saved), fusion \(merged)")
}

// L'automatisation « iPhone fermé » muette (rapport du 12/12) : l'alerte part deux jours après le dernier appel, jamais la nuit.
do {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Paris")!
    func d(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
    let day = AutoHealth.quietAlertDate(after: d(8, 18, 47), calendar: cal) == d(10, 18, 47)
    let late = AutoHealth.quietAlertDate(after: d(8, 23, 10), calendar: cal) == d(11, 10)
    let early = AutoHealth.quietAlertDate(after: d(8, 3, 0), calendar: cal) == d(10, 10)
    check("alerte automatisation muette", day && late && early, "journée \(day), soir \(late), nuit \(early)")
}

// Un Duo resté fermé plus d'un jour (rapport du 14/12 : fermé 26 h, « hier 0 min » et aujourd'hui reparti de zéro) : le
// temps fermé est gardé jusqu'à trois jours, réparti sur les jours traversés ; au-delà il est oublié.
do {
    let t0 = Date().addingTimeInterval(-80 * 3600)
    var s = ClapetStats()
    s.autoLast = t0
    s.addClose(t0)
    let live = s.downSince(now: t0.addingTimeInterval(30 * 3600)) == t0
    let gone = s.downSince(now: t0.addingTimeInterval(73 * 3600)) == nil
    var a = s
    a.noteOpen(t0.addingTimeInterval(30 * 3600))
    let total = a.days.values.reduce(0.0) { $0 + $1.downSeconds }
    let kept = abs(total - 30 * 3600) < 1 && a.days.values.filter { $0.downSeconds > 0 }.count >= 2
    var b = s
    b.noteOpen(t0.addingTimeInterval(73 * 3600))
    let dropped = b.days.values.reduce(0.0) { $0 + $1.downSeconds } == 0
    check("fermé plus d'un jour", live && gone && kept && dropped, "en cours \(live), oublié après 3 j \(gone), 30 h gardées \(kept) (\(Int(total / 3600)) h), 73 h ignorées \(dropped)")
}

// Le carnet du Duo (idée de la boîte à idées) : un repère garde le total des plis de son jour.
do {
    let now = at(24 * 10 + 15)   // jour 11, 15 h
    var s = ClapetStats()
    for (dayBack, n) in [(0, 12), (1, 40), (2, 35), (5, 50)] {
        var d = DayCount()
        d.closes = n
        s.days[ClapetStats.key(now.addingTimeInterval(-Double(dayBack) * 86400))] = d
    }
    s.totalCloses = 600
    let today = DuoLog.folds(at: now, stats: s, now: now)
    let yesterday = DuoLog.folds(at: now.addingTimeInterval(-86400), stats: s, now: now)
    let fiveBack = DuoLog.folds(at: now.addingTimeInterval(-5 * 86400), stats: s, now: now)
    let longAgo = DuoLog.folds(at: now.addingTimeInterval(-60 * 86400), stats: s, now: now)
    let ahead = DuoLog.folds(at: now.addingTimeInterval(3 * 86400), stats: s, now: now)
    check("carnet : plis à une date", today == 600 && yesterday == 588 && fiveBack == 513 && longAgo == 463 && ahead == 600,
          "aujourd'hui \(today), hier \(yesterday), il y a 5 j \(fiveBack), il y a 60 j \(longAgo), futur \(ahead) (attendu 600, 588, 513, 463, 600)")

    // Un repère : jamais dans le futur, note sur une ligne et pas trop longue ; corrigé le même jour, il garde ses plis.
    let m = DuoLog.make(kind: .crease, date: now.addingTimeInterval(86400), note: "  bosse en haut\ndu pli  ", stats: s, now: now)
    let long = DuoLog.make(kind: .other, date: now, note: String(repeating: "a", count: 400), stats: s, now: now)
    var later = s
    later.totalCloses = 650
    let edited = DuoLog.make(m, kind: .crack, date: m.date, note: "fissure", stats: later, now: now)
    let moved = DuoLog.make(m, kind: .crack, date: now.addingTimeInterval(-86400), note: "", stats: later, now: now)
    check("carnet : un repère", m.date == now && m.folds == 600 && m.note == "bosse en haut du pli" && long.note.count == DuoLog.noteLimit
          && edited.id == m.id && edited.folds == 600 && edited.kind == .crack && moved.folds == 638,
          "date ramenée \(m.date == now), plis \(m.folds), note « \(m.note) », corrigé \(edited.folds), déplacé \(moved.folds) (attendu 600, 600, 638)")

    // La liste : le plus récent d'abord, un repère corrigé remplace l'ancien, et tout se relit après enregistrement.
    let old = DuoLog.make(kind: .drop, date: now.addingTimeInterval(-5 * 86400), note: "chute", stats: s, now: now)
    var list = DuoLog.put(old, in: [])
    list = DuoLog.put(m, in: list)
    list = DuoLog.put(edited, in: list)
    let suite = "foldly.essai.carnet"
    let d = UserDefaults(suiteName: suite)!
    d.removePersistentDomain(forName: suite)
    let empty = DuoLog.load(d).isEmpty
    DuoLog.save(list, d)
    let back = DuoLog.load(d)
    d.removePersistentDomain(forName: suite)
    check("carnet : la liste", empty && list.count == 2 && list.first?.id == m.id && list.first?.kind == .crack && list.last?.folds == 513 && back == list,
          "vide au départ \(empty), \(list.count) repères, relus à l'identique \(back == list)")
}

// Les plis fantômes de la nuit (journal d'un client, 28/12) : Duo ouvert, en charge et verrouillé.
do {
    var clock = at(24.63)   // le Duo est ouvert à 0 h 38
    var s = fresh()
    var ghost = NightGhost()
    var folds = 0
    // Les mêmes étapes que l'app : le verdict, puis le comptage.
    func signal(_ close: Bool, idle: Bool) {
        if close {
            guard ghost.close(s, idle: idle, at: clock) == .real else { return }
            s.addClose(clock); s.endOpen(clock, event: true)
        } else {
            switch ghost.open(s, idle: idle, at: clock) {
            case .real: _ = s.closeIfMissed(before: clock); s.addOpen(clock); s.noteOpen(clock); s.startOpen(clock, event: true)
            case .stray: break
            case .undo(let before): s = before
            }
        }
    }
    func start() { s = fresh(); ghost = NightGhost(); clock = at(24.2); signal(true, idle: false); clock = at(24.63); signal(false, idle: false); folds = s.totalCloses }

    // La rafale du journal : ouvert, fermé dans la même seconde, ouvert 3 s après.
    start(); let opens = s.totalOpens, since = s.openSince
    clock = at(25.5); signal(false, idle: true); clock += 0.3; signal(true, idle: true); clock += 3; signal(false, idle: true)
    check("nuit : rafale ouvert, fermé, ouvert", s.totalCloses == folds && s.totalOpens == opens && s.openSince == since,
          "plis \(s.totalCloses) (attendu \(folds)), ouvertures \(s.totalOpens) (attendu \(opens)), session gardée \(s.openSince == since)")

    // La même, la fermeture arrivée en premier.
    start(); let before = s
    clock = at(25.5); signal(true, idle: true); clock += 0.3; signal(false, idle: true); clock += 3; signal(false, idle: true)
    check("nuit : rafale fermé, ouvert, ouvert", s == before, "plis \(s.totalCloses) (attendu \(folds)), chiffres identiques \(s == before)")

    // Le vrai pli du matin compte toujours après une rafale.
    clock = at(35.25); signal(true, idle: false); clock = at(35.5); signal(false, idle: false)
    check("nuit : le pli du matin", s.totalCloses == folds + 1 && s.totalOpens == opens + 1, "plis \(s.totalCloses) (attendu \(folds + 1))")

    // Refermer son Duo la nuit sur le chargeur, puis le rouvrir plus tard : compté.
    start(); clock = at(26); signal(true, idle: true); clock = at(26.1); signal(false, idle: true)
    check("nuit : un vrai pli sur le chargeur", s.totalCloses == folds + 1 && s.totalOpens == opens + 1, "plis \(s.totalCloses) (attendu \(folds + 1))")

    // En journée, une fermeture ratée est toujours déduite à l'ouverture suivante.
    start(); clock = at(38); signal(false, idle: false)
    check("jour : pli déduit", s.totalCloses == folds + 1, "plis \(s.totalCloses) (attendu \(folds + 1))")
}

// Le Duo laissé ouvert plus d'une journée (rapport du 29/12) : le temps ouvert disparaissait au bout de 16 h.
do {
    var s = fresh()
    s.startOpen(at(16.5), event: true)
    let now = at(47.98)
    let first = minutes(s.openTime(at(12), now: now)), second = minutes(s.openTime(now, now: now)), closed = minutes(s.closedTime(now, now: now))
    check("ouvert 31 h, en direct", first == 450 && second == 1439 && closed == 0, "veille \(first) min, jour \(second) min, fermé \(closed) min (attendu 450, 1439, 0)")
    s.endOpen(at(50), event: true)
    let d = [12.0, 36, 49].map { minutes(s.openTime(at($0), now: later)) }
    check("ouvert 33 h 30, après la fermeture", d == [450, 1440, 120] && minutes(s.lifetimeOpen(now: later)) == 2010, "\(d) (attendu [450, 1440, 120])")
}

// Le même avec les heures de repos : ce qu'on voit avant la fermeture est ce qui est enregistré après.
do {
    var s = fresh()
    s.nightOn = true
    s.startOpen(at(16.5), event: true)
    let live = [12.0, 36, 49].map { minutes(s.openTime(at($0), now: at(50))) }
    let rest = [12.0, 36, 49].map { minutes(s.restTime(at($0), now: at(50))) }
    s.endOpen(at(50), event: true)
    let after = [12.0, 36, 49].map { minutes(s.openTime(at($0), now: later)) }
    check("ouvert 33 h 30 avec les heures de repos", live == after && live[1] > 0 && rest.reduce(0, +) + live.reduce(0, +) == 2010,
          "en direct \(live), enregistré \(after), repos \(rest)")
}

// Une fermeture ratée : la nouvelle ouverture, le lendemain, ne compte pas la nuit d'avant. Au-delà de 72 h, on oublie.
do {
    var s = fresh()
    s.startOpen(at(12), event: true)
    s.startOpen(at(36), event: true)
    let day = minutes(s.openTime(at(37), now: at(37)))
    var old = fresh()
    old.startOpen(at(12), event: true)
    let gone = minutes(old.openTime(at(85), now: at(85)))
    check("fermeture ratée", day == 60 && gone == 0, "jour 2 \(day) min, après 73 h \(gone) min (attendu 60 et 0)")
}

// Foldly+ gardé en mémoire : un « aucun achat » passager ne le retire pas, une preuve ou 7 jours sans rien, oui.
do {
    let t0 = at(0), day = 86_400.0
    func run(_ steps: [(PlusAnswer, Double, Bool)], start: Bool = true) -> [Bool] {
        var m = PlusMemory(active: start)
        return steps.map { m.note($0.0, sure: $0.2, now: t0.addingTimeInterval($0.1 * day)); return m.active }
    }
    let passing = run([(.nothing, 0, true), (.nothing, 6.9, true), (.owned, 7, true), (.nothing, 13, true), (.nothing, 19, true)])
    let gone = run([(.nothing, 0, true), (.nothing, 7, true)])
    let refunded = run([(.ended, 0, false), (.ended, 0, true)])
    let hidden = run([(.nothing, 0, false), (.nothing, 30, false), (.nothing, 31, true)])
    let free = run([(.nothing, 0, true), (.owned, 1, false)], start: false)
    check("Foldly+ en mémoire", passing == [true, true, true, true, true] && gone == [true, false] && refunded == [true, false]
            && hidden == [true, true, true] && free == [false, true],
          "passager \(passing), 7 jours \(gone), remboursé \(refunded), app cachée \(hidden), gratuit \(free)")

    let past = t0.addingTimeInterval(-3 * day), justNow = t0.addingTimeInterval(-day)
    let a = [PlusMemory.answer(lifetimeRevoked: false, yearRevoked: nil, yearEnds: nil, now: t0),
             PlusMemory.answer(lifetimeRevoked: true, yearRevoked: nil, yearEnds: nil, now: t0),
             PlusMemory.answer(lifetimeRevoked: nil, yearRevoked: nil, yearEnds: nil, now: t0),
             PlusMemory.answer(lifetimeRevoked: nil, yearRevoked: false, yearEnds: past, now: t0),
             PlusMemory.answer(lifetimeRevoked: true, yearRevoked: false, yearEnds: justNow, now: t0),
             PlusMemory.answer(lifetimeRevoked: nil, yearRevoked: true, yearEnds: justNow, now: t0)]
    check("dernière transaction", a == [.owned, .ended, .nothing, .ended, .nothing, .ended], "\(a)")

    let suite = "plus-test"
    let d = UserDefaults(suiteName: suite)!
    d.removePersistentDomain(forName: suite)
    var m = PlusMemory(active: true)
    m.note(.nothing, sure: true, now: t0)
    m.save(d)
    let kept = PlusMemory.load(known: true, d) == m
    m.note(.owned, sure: true, now: t0)
    m.save(d)
    let cleared = PlusMemory.load(known: true, d).nothingSince == nil
    d.removePersistentDomain(forName: suite)
    check("Foldly+ d'un lancement à l'autre", kept && cleared, "attente gardée \(kept), effacée à l'achat retrouvé \(cleared)")
}

print("RESULT stats \(failed == 0 ? "yes" : "no") (\(failed) raté)")
exit(failed == 0 ? 0 : 1)

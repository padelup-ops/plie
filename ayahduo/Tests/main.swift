import Foundation

// Les essais du cœur d'AyahDuo : se compilent avec Shared/*.swift, sans Xcode ni iPhone.
//   swiftc -swift-version 5 -o essais Shared/*.swift Tests/main.swift && ./essais
// (à lancer depuis le dossier ayahduo : le contenu est relu dans AyahDuo/Content/quran.json)
// Une journée se rejoue à la main : tout calcul reçoit l'heure et le calendrier.

var failures = 0, checks = 0

func check(_ ok: Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("ÉCHEC  \(what)  (ligne \(line))")
    }
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Paris")!

func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 18, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// Une famille d'un enfant, Yanis, 7 ans, créée le 4 janvier 2027.
func family(plus: Bool = false, device: String = "telephone") -> FamilyState {
    var s = FamilyState()
    s.device = device
    s.companion = "Maman"
    s.onboarded = true
    s.plus = plus
    s.addChild(name: "Yanis", age: 7, emblem: 0, tint: 0, id: "yanis", at(2027, 1, 4))
    return s
}

func clip(_ id: String, _ p: Portion, child: String = "yanis", _ when: Date, review: Bool = false, device: String = "telephone") -> Clip {
    var c = Clip()
    c.id = id
    c.child = child
    c.surah = p.surah
    c.from = p.from
    c.to = p.to
    c.at = when
    c.seconds = 12
    c.device = device
    c.review = review
    return c
}

/// Une séance entière : écouter, répéter, s'enregistrer. Rend l'identifiant de l'enregistrement.
@discardableResult
func session(_ s: inout FamilyState, _ p: Portion, _ when: Date, lantern: String? = nil, review: Bool = false, child: String = "yanis") -> String {
    for key in p.keys {
        s.heard(key, child: child, when)
        s.said(key, child: child, when)
    }
    let id = "clip-\(p.surah)-\(p.from)-\(Int(when.timeIntervalSince1970))"
    s.tape(clip(id, p, child: child, when, review: review, device: s.device), verses: Journey.counts[p.surah] ?? 0, lantern: lantern, when, cal)
    return id
}

// MARK: Les jours

do {
    check(Day.key(at(2027, 2, 8, 23, 30), cal) == "2027-02-08", "un jour s'écrit année-mois-jour")
    check(Day.key(at(2027, 2, 9, 0, 10), cal) == "2027-02-09", "après minuit, c'est le lendemain")
    check(Day.gap("2027-02-08", "2027-03-10", cal) == 30, "30 jours du 8 février au 10 mars")
    check(Day.gap("2027-03-10", "2027-02-08", cal) == -30, "l'écart est négatif dans l'autre sens")
    check(Day.shift("2027-02-26", by: 3, cal) == "2027-03-01", "trois jours après le 26 février 2027")
    // Le passage à l'heure d'été (28 mars 2027) ne décale rien.
    check(Day.gap("2027-03-27", "2027-03-29", cal) == 2 && Day.shift("2027-03-27", by: 2, cal) == "2027-03-29", "l'heure d'été ne perd pas de jour")
    check(Day.date("pas un jour", cal) == nil, "un jour illisible n'est pas une date")
}

// MARK: Le parcours

do {
    func sizes(_ n: Int) -> [Int] { Journey.split(n).map { $0.count } }
    check(sizes(3) == [3] && sizes(4) == [4], "une sourate de 3 ou 4 versets tient en une séance")
    check(sizes(5) == [3, 2] && sizes(6) == [3, 3] && sizes(7) == [4, 3], "5, 6 et 7 versets se coupent en deux")
    check(sizes(8) == [4, 4] && sizes(9) == [3, 3, 3] && sizes(11) == [4, 4, 3], "8, 9 et 11 versets")
    check(sizes(19) == [4, 4, 4, 4, 3], "Al-Alaq en cinq séances")
    check(Journey.split(0).isEmpty, "rien à couper")
    for (surah, n) in Journey.counts {
        let parts = Journey.portions(surah)
        check(parts.first?.from == 1 && parts.last?.to == n, "les morceaux de la sourate \(surah) la couvrent")
        check(zip(parts, parts.dropFirst()).allSatisfy { $0.to + 1 == $1.from }, "les morceaux de la sourate \(surah) se suivent")
        check(parts.allSatisfy { $0.count >= 2 && $0.count <= 4 }, "chaque morceau de la sourate \(surah) fait 2 à 4 versets")
    }
    check(Set(Journey.path) == Set(Journey.counts.keys) && Journey.path.count == Journey.counts.count, "le parcours passe une fois par chaque sourate")
    check(Array(Journey.path.prefix(6)) == [1, 112, 113, 114, 108, 103], "le parcours commence par Al-Fatiha, Al-Ikhlas, Al-Falaq, An-Nas, Al-Kawthar, Al-Asr")
    check(Journey.free == [1, 112, 113, 114], "quatre sourates gratuites dans le parcours guidé")
    check(Journey.previous(112) == 1 && Journey.previous(1) == nil, "la sourate d'avant")
}

// MARK: Le contenu

do {
    let url = URL(fileURLWithPath: "AyahDuo/Content/quran.json")
    if let data = try? Data(contentsOf: url), let library = Library.decode(data) {
        check(library.frenchEdition.contains("1."), "la traduction française porte sa version")
        check(Set(library.surahs.map(\.id)) == Set(Journey.path), "le contenu a exactement les sourates du parcours")
        for surah in library.surahs {
            check(surah.verses.count == Journey.counts[surah.id], "la sourate \(surah.id) a ses \(Journey.counts[surah.id] ?? 0) versets")
            check(surah.verses.map(\.n) == Array(1...max(1, surah.verses.count)), "les versets de la sourate \(surah.id) sont numérotés dans l'ordre")
            check(!surah.ar.isEmpty && !surah.name.isEmpty && !surah.en.isEmpty && !surah.fr.isEmpty, "la sourate \(surah.id) a ses noms")
            check((surah.basmala == nil) == (surah.id == 1), "la basmala ouvre la sourate \(surah.id), sauf Al-Fatiha où elle est le premier verset")
            for verse in surah.verses {
                check(!verse.ar.isEmpty && !verse.tl.isEmpty && !verse.en.isEmpty && !verse.fr.isEmpty, "le verset \(surah.id):\(verse.n) a son texte, sa translittération et ses traductions")
                check(!verse.words.isEmpty && verse.words.allSatisfy { !$0.isEmpty }, "le verset \(surah.id):\(verse.n) a ses mots")
                // Le verset affiché est exactement la suite de ses mots : aucun caractère perdu ni ajouté au découpage.
                check(verse.words.joined(separator: " ") == verse.ar, "les mots du verset \(surah.id):\(verse.n) redonnent le verset")
                check(!verse.en.contains("<") && !verse.fr.contains("<"), "pas de balise dans les traductions du verset \(surah.id):\(verse.n)")
                // Une traduction qui renvoie à une note a sa note : rien n'est retiré du texte du traducteur.
                check(!verse.fr.contains("[1]") || verse.frNote != nil, "la note du verset \(surah.id):\(verse.n) accompagne sa traduction")
            }
        }
        let opening = library.surah(1)?.verses.first?.ar ?? ""
        check(opening.split(separator: " ").count == 4 && library.surah(112)?.basmala == opening, "la basmala d'Al-Ikhlas est le premier verset d'Al-Fatiha")
        check(library.surah(112)?.verses.first?.words.count == 4, "« Qul huwa Allahu ahad » : quatre mots")
        check(library.verses(Portion(surah: 1, from: 5, to: 7)).map(\.n) == [5, 6, 7], "les versets d'un morceau")
        check(library.surahs.reduce(0) { $0 + $1.verses.count } == 164, "164 versets en tout")
        let first = Recitation.all(library.verses(Portion(surah: 112, from: 1, to: 4)), surah: 112)
        check(first.count == 4 + (library.surah(112)?.wordCount ?? 0) && Set(first.map(\.file)).count == first.count, "une portion annonce ses versets et ses mots, chacun une fois")
    } else {
        check(false, "le contenu AyahDuo/Content/quran.json se lit")
    }
    check(Recitation.verse(1, 7).hasSuffix("/Husary_Muallim_128kbps/001007.mp3") && Recitation.word(112, 1, 4).hasSuffix("/wbw/112_001_004.mp3"), "les adresses des récitations")
    check(Recitation.verseFile(1, 7) == "v_001_007.mp3" && Recitation.wordFile(112, 1, 4) == "w_112_001_004.mp3", "les noms des copies gardées")
    check(Recitation.verse(1, 1).hasPrefix("https://") && Recitation.word(1, 1, 1).hasPrefix("https://"), "les récitations ne voyagent qu'en https")
}

// MARK: Les enfants

do {
    var s = FamilyState()
    s.device = "telephone"
    check(s.kids.isEmpty && s.child == nil, "pas d'enfant au départ")
    check(s.addChild(name: "   ", age: 7, emblem: 0, tint: 0, at(2027, 1, 4)) == nil, "un prénom vide n'ajoute personne")
    let yanis = s.addChild(name: "  Yanis  ", age: 7, emblem: 1, tint: 2, at(2027, 1, 4))
    check(yanis?.name == "Yanis" && s.current == yanis?.id && s.child?.id == yanis?.id, "le premier enfant est à l'écran")
    check(s.addChild(name: "Inès", age: 5, emblem: 0, tint: 0, at(2027, 1, 5)) == nil, "un seul enfant sans l'abonnement Famille")
    s.plus = true
    let ines = s.addChild(name: "Inès", age: 5, emblem: 0, tint: 0, at(2027, 1, 5))
    check(ines != nil && s.kids.map(\.name) == ["Yanis", "Inès"], "avec l'abonnement, un deuxième enfant")
    s.addChild(name: "Adam", age: 30, emblem: 0, tint: 0, at(2027, 1, 6))
    s.addChild(name: "Un prénom vraiment beaucoup trop long", age: 1, emblem: 0, tint: 0, at(2027, 1, 7))
    check(s.kids.count == 4 && s.kids[2].age == 12 && s.kids[3].age == 4 && s.kids[3].name.count == Child.nameLimit, "l'âge et la longueur du prénom sont bornés")
    check(s.addChild(name: "Cinq", age: 6, emblem: 0, tint: 0, at(2027, 1, 8)) == nil, "quatre enfants au plus")
    s.editChild(ines!.id, name: "Ines", age: 6, emblem: 3, tint: 1, at(2027, 1, 9))
    check(s.kid(ines!.id)?.name == "Ines" && s.kid(ines!.id)?.age == 6 && s.kid(ines!.id)?.emblem == 3, "la fiche d'un enfant se modifie")
    s.current = ines!.id
    s.removeChild(ines!.id, at(2027, 1, 10))
    check(s.kids.count == 3 && s.current == yanis?.id && s.children.count == 4, "un enfant retiré quitte l'écran, sa fiche reste pour l'autre appareil")
}

// MARK: La séance, l'étoile, encore une fois

do {
    var s = family()
    let first = Portion(surah: 1, from: 1, to: 4), second = Portion(surah: 1, from: 5, to: 7)
    check(s.stage(1, "yanis") == .open && s.stage(108, "yanis") == .locked, "Al-Fatiha est ouverte, Al-Kawthar demande l'abonnement")
    check(s.nextPortion("yanis") == first, "le parcours commence par Al-Fatiha 1 à 4")
    let id = session(&s, first, at(2027, 1, 4))
    check(s.isDone(first, "yanis") && !s.isStarred(first, "yanis") && s.stage(1, "yanis") == .started, "le morceau enregistré est fait, pas encore étoilé")
    check(s.pending.map(\.id) == [id] && s.waiting(for: "yanis").count == 1, "l'enregistrement attend un parent")
    check(s.track("yanis").feats["2027-01-04"] == 1 && s.track("yanis").practiceDays == 1, "la séance compte pour le jour")
    check(abs(s.progress(1, "yanis") - 4.0 / 7.0) < 0.001, "quatre versets sur sept")
    s.practiced(240, child: "yanis", at(2027, 1, 4), cal)
    check(s.secondsToday("yanis", at(2027, 1, 4, 19), cal) == 240 && s.timeLeft("yanis", at(2027, 1, 4, 19), cal) == 360, "quatre minutes passées, six restantes sur dix")
    s.grant(minutes: 5, child: "yanis", at(2027, 1, 4, 19), cal)
    check(s.timeLeft("yanis", at(2027, 1, 4, 19), cal) == 660, "cinq minutes accordées par un parent")
    check(s.timeLeft("yanis", at(2027, 1, 5), cal) == 600, "le lendemain, la séance repart entière")
    s.set({ $0.sessionMinutes = 0 }, at(2027, 1, 4, 19))
    check(s.timeLeft("yanis", at(2027, 1, 4, 19), cal) == nil, "sans limite, rien ne s'arrête")

    // L'étoile du parent.
    let starred = s.star(id, at(2027, 1, 4, 18, 10), cal)
    check(starred?.id == id && s.pending.isEmpty && s.settled[id] != nil, "l'étoile règle l'enregistrement")
    check(s.isStarred(first, "yanis") && s.track("yanis").stars == 4 && s.stars(1, "yanis") == 4, "quatre versets étoilés")
    check(s.track("yanis").together["2027-01-04"] != nil, "le jour compte « ensemble »")
    check(s.star("inconnu", at(2027, 1, 4), cal) == nil, "un enregistrement inconnu ne donne rien")

    // Le lendemain : la suite, puis « encore une fois ».
    let next = session(&s, second, at(2027, 1, 5))
    check(s.stage(1, "yanis") == .done && s.track("yanis").ended["1"] != nil && s.surahsDone("yanis") == 1, "Al-Fatiha est finie")
    s.again(next, at(2027, 1, 5, 18, 30))
    check(s.pending.isEmpty && s.needsRedo(second, "yanis") && !s.isDone(second, "yanis") && s.redoPortion("yanis") == second, "« encore une fois » : le morceau revient")
    check(s.isStarred(first, "yanis") && s.track("yanis").feats["2027-01-05"] == 1, "rien n'est repris : l'étoile d'hier et la séance du jour restent")
    check(s.today("yanis", at(2027, 1, 5, 19), cal).main == .redo(second), "l'accueil propose de le refaire")
    let redo = session(&s, second, at(2027, 1, 6))
    check(!s.needsRedo(second, "yanis") && s.isDone(second, "yanis"), "refait, le morceau est de nouveau fait")
    s.star(redo, at(2027, 1, 6, 18, 5), cal)
    check(s.stage(1, "yanis") == .starred && s.track("yanis").together.count == 2, "toute la sourate a ses étoiles")

    // Un nouvel enregistrement du même morceau remplace celui qui attendait.
    var t = family()
    let a = session(&t, first, at(2027, 1, 4))
    let b = clip("deuxieme", first, at(2027, 1, 4, 18, 20))
    let replaced = t.tape(b, verses: 7, at(2027, 1, 4, 18, 20), cal)
    check(replaced.map(\.id) == [a] && t.pending.map(\.id) == ["deuxieme"] && t.settled[a] != nil, "un seul enregistrement attend par morceau")

    // L'étoile sans enregistrement : le parent a écouté en direct.
    var u = family()
    u.star(first, child: "yanis", at(2027, 1, 4), cal)
    check(u.isStarred(first, "yanis") && !u.isDone(first, "yanis"), "l'étoile en direct valide sans enregistrement")
}

// MARK: Une sourate par semaine, les révisions espacées

do {
    var s = family(plus: true)
    check(s.today("yanis", at(2027, 6, 1), cal).main == .new(Portion(surah: 1, from: 1, to: 4)), "hors Ramadan, le premier morceau")
    session(&s, Portion(surah: 1, from: 1, to: 4), at(2027, 6, 1))
    check(s.today("yanis", at(2027, 6, 1, 19), cal).main == .rest, "la séance du jour est faite : à demain")
    check(s.more("yanis", at(2027, 6, 1, 19), cal) == .new(Portion(surah: 1, from: 5, to: 7)), "mais on peut continuer si on veut")
    session(&s, Portion(surah: 1, from: 5, to: 7), at(2027, 6, 2))
    // Al-Fatiha commencée le 1er juin : Al-Ikhlas s'ouvre le 8.
    check(s.currentSurah("yanis") == 112 && s.opens("yanis", at(2027, 6, 3), cal) == "2027-06-08", "la sourate suivante s'ouvre une semaine après le début de la précédente")
    check(s.reviewDue(1, "yanis", cal) == "2027-06-03", "première révision le lendemain de la fin")
    check(s.today("yanis", at(2027, 6, 3), cal).main == .review(1), "en attendant : on révise Al-Fatiha")
    s.reviewed(1, child: "yanis", at(2027, 6, 3), cal)
    check(s.reviewDue(1, "yanis", cal) == "2027-06-06" && s.today("yanis", at(2027, 6, 3, 19), cal).main == .rest, "révisée : la suivante dans trois jours")
    check(s.today("yanis", at(2027, 6, 4), cal).main == .review(1), "le lendemain, la sourate de la semaine reste proposée")
    check(s.today("yanis", at(2027, 6, 8), cal).main == .new(Portion(surah: 112, from: 1, to: 4)), "le 8 juin, Al-Ikhlas s'ouvre")
    check(s.today("yanis", at(2027, 6, 8), cal).opens == nil, "plus rien à attendre")
    // À son rythme : pas d'attente.
    s.set({ $0.weekly = false }, at(2027, 6, 3))
    check(s.opens("yanis", at(2027, 6, 3), cal) == nil && s.today("yanis", at(2027, 6, 4), cal).main == .new(Portion(surah: 112, from: 1, to: 4)), "à son rythme, la suite est ouverte tout de suite")
    s.set({ $0.weekly = true }, at(2027, 6, 3, 1))
    // Un jour manqué ne casse rien : trois semaines plus tard, la séance attend.
    let late = s.today("yanis", at(2027, 6, 24), cal)
    check(late.main == .new(Portion(surah: 112, from: 1, to: 4)) && s.track("yanis").practiceDays == 3, "après une longue pause, tout est là et la suite attend")
    // Les révisions s'espacent : 1, 3, 7, 14 jours…
    var r = family(plus: true)
    session(&r, Journey.whole(112), at(2027, 6, 1))
    check(r.track("yanis").ended["112"] != nil && r.reviewDue(112, "yanis", cal) == "2027-06-02", "Al-Ikhlas finie : révision le lendemain")
    r.reviewed(112, child: "yanis", at(2027, 6, 2), cal)
    r.reviewed(112, child: "yanis", at(2027, 6, 5), cal)
    check(r.reviewDue(112, "yanis", cal) == "2027-06-12", "après deux révisions : sept jours")
    r.reviewed(112, child: "yanis", at(2027, 6, 12), cal)
    check(r.reviewDue(112, "yanis", cal) == "2027-06-26" && r.dueReview("yanis", at(2027, 6, 20), cal) == nil && r.dueReview("yanis", at(2027, 6, 26), cal) == 112, "puis quatorze jours")
    // Sans l'abonnement, après les quatre sourates gratuites : la suite est fermée, les révisions restent.
    var f = family()
    f.set({ $0.weekly = false }, at(2027, 6, 1))
    var day = 1
    for surah in [1, 112, 113, 114] {
        for p in Journey.portions(surah) { session(&f, p, at(2027, 6, day)); day += 1 }
    }
    check(f.surahsDone("yanis") == 4 && f.currentSurah("yanis") == 108 && !f.canLearn(108), "les quatre sourates gratuites sont finies")
    let closed = f.today("yanis", at(2027, 6, day + 1), cal).main
    check(closed == .review(1) || closed == .review(112) || closed == .review(113) || closed == .review(114), "gratuit : on continue de réviser ce qu'on sait")
    f.plus = true
    check(f.more("yanis", at(2027, 6, day + 1), cal) == .new(Portion(surah: 108, from: 1, to: 3)), "avec l'abonnement, Al-Kawthar s'ouvre")
}

// MARK: Le Ramadan

do {
    let settings = Settings()
    let season = Ramadan.season(settings, at(2027, 1, 2), cal)
    check(season.year == 1448 && season.start == "2027-02-08" && season.days == 30, "le Ramadan 1448 commence le 8 février 2027, 30 lanternes")
    check(Ramadan.phase(season, at(2027, 1, 2), cal) == .before(37), "37 jours avant, le 2 janvier")
    check(Ramadan.phase(season, at(2027, 2, 8, 6), cal) == .day(1) && Ramadan.phase(season, at(2027, 2, 14), cal) == .day(7), "le premier et le septième jour")
    check(Ramadan.phase(season, at(2027, 3, 9), cal) == .day(30) && Ramadan.phase(season, at(2027, 3, 10), cal) == .eid(1), "le trentième jour, puis l'Aïd")
    check(Ramadan.phase(season, at(2027, 3, 12), cal) == .eid(3) && Ramadan.phase(season, at(2027, 3, 13), cal) == .after, "trois jours d'Aïd")
    check(season.date(of: 27, cal) == "2027-03-06" && season.eid(cal) == "2027-03-10", "la date d'une lanterne, et celle de l'Aïd")
    check(Ramadan.season(settings, at(2027, 4, 1), cal).year == 1448 && Ramadan.season(settings, at(2027, 4, 15), cal).year == 1449, "un mois après la fin, on regarde le Ramadan suivant")
    check(Ramadan.season(settings, at(2027, 4, 15), cal).start == "2028-01-28", "le Ramadan 1449 commence le 28 janvier 2028")

    // Le parent règle d'après la lune : un jour plus tard, 29 jours.
    var s = family()
    s.setRamadan(start: "2027-02-09", days: 29, year: 1448, at(2027, 2, 7))
    let moved = Ramadan.season(s.settings, at(2027, 2, 9), cal)
    check(moved.start == "2027-02-09" && moved.days == 29 && Ramadan.phase(moved, at(2027, 2, 9), cal) == .day(1), "le premier jour réglé par le parent")
    check(Ramadan.phase(moved, at(2027, 3, 9), cal) == .day(29) && Ramadan.phase(moved, at(2027, 3, 10), cal) == .eid(1), "29 jours, puis l'Aïd")
    check(Ramadan.season(s.settings, at(2027, 12, 1), cal).start == "2028-01-28" && Ramadan.season(s.settings, at(2027, 12, 1), cal).days == 30, "le réglage ne vaut que pour son année")

    // Le programme.
    check(Ramadan.plan.count == 30 && Ramadan.deeds.count == 30, "30 jours, 30 bonnes actions")
    check(Ramadan.plan.prefix(Ramadan.freeLanterns).allSatisfy { Journey.free.contains($0.portion.surah) }, "les sept premières lanternes ne prennent que des sourates gratuites")
    check(Ramadan.plan.allSatisfy { $0.review ? $0.portion == Journey.whole($0.portion.surah) : Journey.portions($0.portion.surah).contains($0.portion) }, "chaque jour reprend un morceau du parcours")
    check(Ramadan.plan.allSatisfy { Journey.counts[$0.portion.surah] != nil }, "chaque jour prend une sourate du contenu")
    var known = Set<Int>()
    var ordered = true
    for item in Ramadan.plan {
        if item.review { ordered = ordered && known.contains(item.portion.surah) } else { known.insert(item.portion.surah) }
    }
    check(ordered, "on ne révise que ce qui a déjà été vu")
    check(Set(Ramadan.plan.map(\.deed)).count == 30 && Ramadan.deeds.allSatisfy { !$0.en.isEmpty && !$0.fr.isEmpty }, "une bonne action différente chaque jour, dans les deux langues")
    check(Ramadan.item(0) == Ramadan.plan[0] && Ramadan.item(99) == Ramadan.plan[29], "un jour hors du mois retombe dans le programme")

    // Les lanternes.
    var f = family()
    let ramadan = Ramadan.season(f.settings, at(2027, 2, 8), cal)
    check(f.today("yanis", at(2027, 2, 8), cal).main == .lantern(day: 1), "le premier jour, la première lanterne")
    check(!f.canLight(2, ramadan, at(2027, 2, 8), cal) && f.canLight(1, ramadan, at(2027, 2, 8), cal), "pas de lanterne en avance")
    session(&f, Ramadan.item(1).portion, at(2027, 2, 8), lantern: ramadan.key(1))
    check(f.lit(1, ramadan, "yanis") && f.litCount(ramadan, "yanis") == 1 && f.today("yanis", at(2027, 2, 8, 20), cal).main == .rest, "la lanterne est allumée : à demain")
    // Deux jours manqués : rien ne s'éteint, la lanterne du jour d'abord, celles d'avant se rattrapent.
    check(f.today("yanis", at(2027, 2, 11), cal).main == .lantern(day: 4) && f.lit(1, ramadan, "yanis"), "après deux jours manqués, la lanterne du jour ; la première brille toujours")
    check(f.canLight(2, ramadan, at(2027, 2, 11), cal) && f.canLight(3, ramadan, at(2027, 2, 11), cal), "les lanternes manquées se rattrapent")
    session(&f, Ramadan.item(2).portion, at(2027, 2, 11), lantern: ramadan.key(2))
    check(f.litCount(ramadan, "yanis") == 2 && f.today("yanis", at(2027, 2, 11, 19), cal).main == .lantern(day: 4), "une lanterne rattrapée, celle du jour attend encore")
    // Gratuit : sept lanternes.
    check(f.lanternOpen(7) && !f.lanternOpen(8) && f.today("yanis", at(2027, 2, 15), cal).main == .lanternLocked(day: 8), "la huitième lanterne demande l'abonnement")
    f.plus = true
    check(f.lanternOpen(30) && f.today("yanis", at(2027, 2, 15), cal).main == .lantern(day: 8), "avec l'abonnement, les 30 lanternes")
    // Le dixième jour est une révision.
    check(Ramadan.item(10).review && Ramadan.item(10).portion == Journey.whole(112), "le dixième jour, on révise Al-Ikhlas")
    f.reviewed(112, child: "yanis", lantern: ramadan.key(10), at(2027, 2, 17), cal)
    check(f.lit(10, ramadan, "yanis"), "une révision récitée allume aussi la lanterne")
    // Les badges.
    for day in 1...30 where !f.lit(day, ramadan, "yanis") {
        f.reviewed(Ramadan.item(day).portion.surah, child: "yanis", lantern: ramadan.key(day), at(2027, 3, 9), cal)
        if f.litCount(ramadan, "yanis") == 10 { check(f.badges(ramadan, "yanis", at(2027, 3, 9), cal) == [.ten], "le badge des 10 lanternes") }
        if f.litCount(ramadan, "yanis") == 20 { check(f.badges(ramadan, "yanis", at(2027, 3, 9), cal) == [.ten, .twenty], "le badge des 20 lanternes") }
    }
    check(f.badges(ramadan, "yanis", at(2027, 3, 9), cal) == [.ten, .twenty, .whole], "le badge du mois entier")
    check(f.badges(ramadan, "yanis", at(2027, 3, 10), cal) == [.ten, .twenty, .whole, .eid], "le badge de l'Aïd")
    var one = family()
    session(&one, Ramadan.item(1).portion, at(2027, 2, 8), lantern: ramadan.key(1))
    check(one.badges(ramadan, "yanis", at(2027, 3, 10), cal) == [.eid], "une seule lanterne suffit pour fêter l'Aïd")
    check(family().badges(ramadan, "yanis", at(2027, 3, 10), cal).isEmpty, "sans lanterne, pas de badge")
    check(one.canLight(5, ramadan, at(2027, 3, 11), cal) && !one.canLight(5, ramadan, at(2027, 3, 20), cal), "le rattrapage reste ouvert pendant l'Aïd, puis le calendrier devient un souvenir")
    // Calendrier masqué par le parent.
    one.set({ $0.ramadanOff = true }, at(2027, 2, 9))
    if case .lantern = one.today("yanis", at(2027, 2, 9), cal).main { check(false, "calendrier masqué : pas de lanterne à l'accueil") } else { check(true, "calendrier masqué") }
}

// MARK: Entre deux appareils

do {
    // Le téléphone de maman et la tablette de Yanis partent de la même famille.
    var phone = family(plus: true)
    var tablet = FamilyState()
    tablet.device = "tablette"
    tablet.companion = "Papa"
    tablet.duo = DuoLink(host: false, seat: DuoSeat(zone: "z", owner: "o"), invite: "", since: at(2027, 2, 1))
    phone.duo = DuoLink(host: true, seat: DuoSeat(zone: "z", owner: "o"), invite: "", since: at(2027, 2, 1))
    check(tablet.absorb(phone.snapshot(at(2027, 2, 1)), at(2027, 2, 1)).isEmpty && tablet.kids.map(\.name) == ["Yanis"] && tablet.current == "yanis", "la tablette apprend l'enfant du téléphone")
    check(tablet.premium && !tablet.plus && tablet.has(.fullPath), "l'abonnement du téléphone vaut pour la tablette reliée")
    check(tablet.met(phone.snapshot(at(2027, 2, 1))) && !tablet.met(phone.snapshot(at(2027, 2, 1))) && tablet.duo?.members["telephone"] == "Maman", "la tablette retient qui est sur le téléphone")

    // Yanis s'enregistre sur la tablette ; maman écoute sur son téléphone et donne l'étoile.
    let p = Portion(surah: 112, from: 1, to: 4)
    let id = session(&tablet, p, at(2027, 2, 2))
    check(tablet.unsent.map(\.id) == [id], "l'enregistrement est à déposer dans iCloud")
    tablet.sent(id)
    check(tablet.unsent.isEmpty, "déposé")
    phone.absorb(tablet.snapshot(at(2027, 2, 2)), at(2027, 2, 2))
    check(phone.isDone(p, "yanis") && phone.pending.isEmpty, "le téléphone sait que c'est fait ; l'enregistrement arrive à part")
    check(phone.receive(tablet.pending[0]) && !phone.receive(tablet.pending[0]) && phone.pending.count == 1, "l'enregistrement arrive une seule fois")
    phone.star(id, at(2027, 2, 2, 20), cal)
    let news = tablet.absorb(phone.snapshot(at(2027, 2, 2, 20)), at(2027, 2, 2, 20, 1))
    check(news == [.star(child: "yanis", surah: 112)], "l'étoile de maman s'annonce sur la tablette")
    check(tablet.isStarred(p, "yanis") && tablet.pending.isEmpty && tablet.track("yanis").together["2027-02-02"] != nil, "la tablette a l'étoile, et plus rien n'attend")
    check(!phone.receive(tablet.snapshot(at(2027, 2, 2)).settled.isEmpty ? clip(id, p, at(2027, 2, 2)) : clip(id, p, at(2027, 2, 2))), "un enregistrement déjà réglé ne revient pas")
    check(tablet.absorb(phone.snapshot(at(2027, 2, 2, 20)), at(2027, 2, 2, 20, 2)).isEmpty, "la même copie relue n'annonce rien")

    // La fusion donne le même résultat dans les deux sens, et la refaire ne change rien.
    var a = family(plus: true, device: "a"), b = family(plus: true, device: "b")
    session(&a, Portion(surah: 1, from: 1, to: 4), at(2027, 2, 3))
    session(&b, Portion(surah: 1, from: 5, to: 7), at(2027, 2, 3, 19))
    b.star(Portion(surah: 1, from: 5, to: 7), child: "yanis", at(2027, 2, 3, 19, 30), cal)
    a.practiced(120, child: "yanis", at(2027, 2, 3), cal)
    b.practiced(300, child: "yanis", at(2027, 2, 3), cal)
    let sa = a.snapshot(at(2027, 2, 4)), sb = b.snapshot(at(2027, 2, 4))
    a.absorb(sb, at(2027, 2, 4))
    b.absorb(sa, at(2027, 2, 4))
    check(a.tracks == b.tracks, "les deux appareils arrivent à la même progression")
    check(a.track("yanis").days["2027-02-03"] == 300 && a.stage(1, "yanis") == .done && a.stars(1, "yanis") == 3, "le temps le plus long, les morceaux des deux, l'étoile de l'un")
    let once = a
    a.absorb(sb, at(2027, 2, 4, 1))
    a.absorb(b.snapshot(at(2027, 2, 4, 2)), at(2027, 2, 4, 2))
    check(a.tracks == once.tracks && a.children == once.children, "fusionner encore ne change rien")

    // Un enfant retiré sur un appareil l'est sur l'autre ; le dernier réglage gagne.
    a.plus = true
    a.addChild(name: "Inès", age: 5, emblem: 2, tint: 1, id: "ines", at(2027, 2, 5))
    b.absorb(a.snapshot(at(2027, 2, 5)), at(2027, 2, 5))
    check(b.kids.map(\.id) == ["yanis", "ines"], "le deuxième enfant arrive sur l'autre appareil")
    b.removeChild("ines", at(2027, 2, 6))
    a.set({ $0.sessionMinutes = 15 }, at(2027, 2, 6))
    a.absorb(b.snapshot(at(2027, 2, 6, 1)), at(2027, 2, 6, 1))
    b.absorb(a.snapshot(at(2027, 2, 6, 1)), at(2027, 2, 6, 1))
    check(a.kids.map(\.id) == ["yanis"] && a.tracks["ines"] == nil && b.settings.sessionMinutes == 15, "l'enfant retiré part des deux côtés, le réglage le plus récent gagne")

    // L'abonnement partagé s'éteint s'il n'est plus confirmé, ou si le lien est rompu.
    tablet.expireSharedPlus(at(2027, 2, 3))
    check(tablet.premium, "confirmé hier : toujours là")
    tablet.expireSharedPlus(at(2027, 2, 9))
    check(!tablet.premium, "plus confirmé depuis trois jours : éteint")
    phone.unlink()
    check(phone.duo == nil && phone.kids.count == 1 && phone.isStarred(p, "yanis"), "le lien rompu, la famille et la progression restent")

    // Un nom qui arrive d'un autre appareil est raccourci comme ceux tapés ici : pas de message caché dans un prénom.
    var host = family(plus: true)
    host.duo = DuoLink(host: true, seat: DuoSeat(zone: "z", owner: "o"), invite: "", since: at(2027, 2, 1))
    var loud = Snapshot()
    loud.device = "autre"
    loud.companion = "Un très long texte qui n'est pas un prénom"
    var note = Cheer()
    note.id = "c1"
    note.from = loud.companion
    note.device = "autre"
    note.to = "yanis"
    note.at = at(2027, 2, 1)
    loud.cheers = [note]
    check(host.met(loud) && (host.duo?.members["autre"] ?? "").count == Child.nameLimit, "le nom d'un autre appareil est raccourci")
    host.absorb(loud, at(2027, 2, 1, 18, 1))
    check(host.cheers.first?.from.count == Child.nameLimit && !host.met(loud), "l'encouragement reçu porte un nom raccourci, et l'appareil est déjà connu")

    // Une copie lue par une version plus ancienne ou plus récente.
    let text = phone.snapshot(at(2027, 2, 2)).text ?? ""
    check(Snapshot(text: text)?.signature == phone.snapshot(at(2027, 2, 9)).signature, "la copie fait l'aller-retour ; l'heure d'envoi ne change pas sa signature")
    check(Snapshot(text: #"{"device":"x","inconnu":1,"children":[{"id":"k","name":"Lina"}]}"#)?.children.first?.age == 7, "une copie d'une autre version se lit quand même")
    check(Snapshot(text: "{}") == nil && Snapshot(text: "pas du json") == nil, "une copie sans appareil ou illisible est ignorée")
    let saved = try JSONDecoder().decode(FamilyState.self, from: JSONEncoder().encode(phone))
    check(saved == phone, "la famille fait l'aller-retour sur l'appareil")
    check((try? JSONDecoder().decode(FamilyState.self, from: Data(#"{"onboarded":true}"#.utf8)))?.settings.sessionMinutes == 10, "des données anciennes s'ouvrent avec les réglages par défaut")
} catch {
    check(false, "entre deux appareils : \(error)")
}

// MARK: Les encouragements

do {
    var phone = family(device: "telephone"), tablet = family(device: "tablette")
    phone.duo = DuoLink(host: true, seat: DuoSeat(zone: "z", owner: "o"), invite: "", since: at(2027, 2, 1))
    tablet.duo = phone.duo
    let sent = phone.cheer(kind: 1, from: "Maman", to: "yanis", at(2027, 2, 2))
    check(sent != nil && sent?.text == tr("I'm proud of you", "Je suis fier de toi"), "un encouragement choisi dans la liste")
    check(!phone.canCheer(to: "yanis", at(2027, 2, 2, 18, 0)) && phone.cheer(kind: 0, from: "Maman", to: "yanis", at(2027, 2, 2)) == nil, "pas deux encouragements coup sur coup")
    check(phone.canCheer(to: "yanis", at(2027, 2, 2, 18, 1)), "une minute plus tard, de nouveau")
    let news = tablet.absorb(phone.snapshot(at(2027, 2, 2)), at(2027, 2, 2, 18, 1))
    check(news == [.cheer(sent!)] && tablet.freshCheers(to: "yanis", at(2027, 2, 2, 18, 1)).count == 1, "il arrive sur la tablette de l'enfant")
    tablet.sawCheers([sent!.id])
    check(tablet.freshCheers(to: "yanis", at(2027, 2, 2, 18, 2)).isEmpty && tablet.absorb(phone.snapshot(at(2027, 2, 2, 19)), at(2027, 2, 2, 19)).isEmpty, "montré une fois, pas deux")
    // Sur le même appareil : le parent le laisse, l'enfant le trouve en ouvrant l'appli.
    check(phone.freshCheers(to: "yanis", at(2027, 2, 2, 19)).map(\.id) == [sent!.id], "laissé par le parent sur le même appareil")
    check(phone.freshCheers(to: "yanis", at(2027, 2, 12)).isEmpty, "un vieil encouragement ne ressort pas")
    // L'enfant remercie : vers les parents.
    tablet.cheer(kind: 0, from: "Yanis", to: "", at(2027, 2, 2, 19))
    check(phone.absorb(tablet.snapshot(at(2027, 2, 2, 19)), at(2027, 2, 2, 19)).count == 1 && phone.freshCheers(to: "", at(2027, 2, 2, 19)).first?.from == "Yanis", "l'enfant peut répondre à ses parents")
    check(Cheer.kinds.count >= 3 && Cheer.kinds.allSatisfy { !$0.icon.isEmpty && !$0.en.isEmpty && !$0.fr.isEmpty }, "chaque encouragement a son image et sa phrase")
    for n in 0..<40 { phone.cheer(kind: 0, from: "Maman", to: "yanis", at(2027, 2, 3, 10, n)) }
    check(phone.cheers.count == 30, "seuls les derniers encouragements sont gardés")
}

// MARK: Le lien d'invitation

do {
    let link = "https://www.icloud.com/share/0c9K7m2QXr4TX9BdPz3A#AyahDuo"
    check(DuoInvite.url(in: link)?.absoluteString == link, "le lien seul")
    check(DuoInvite.url(in: "Rejoins-nous : \(link) à ce soir")?.absoluteString == link, "le lien au milieu d'un message")
    check(DuoInvite.url(in: "0c9K7m2QXr4TX9BdPz3A")?.absoluteString == "https://www.icloud.com/share/0c9K7m2QXr4TX9BdPz3A", "le code seul")
    check(DuoInvite.url(in: "bonjour") == nil && DuoInvite.url(in: "https://example.com/share/abc") == nil, "autre chose n'est pas une invitation")
    check(DuoInvite.short(link) == "icloud.com/share/0c9K7…Pz3A", "le lien en court")
}

// MARK: L'abonnement Famille

do {
    var s = family()
    check(!s.premium && Perk.allCases.allSatisfy { !s.has($0) || Perk.free.contains($0) }, "sans abonnement, seules les portes gratuites sont ouvertes")
    check(s.canLearn(1) && s.canLearn(112) && s.canLearn(113) && s.canLearn(114) && !s.canLearn(108), "gratuit : Al-Fatiha et trois sourates courtes")
    check(s.maxKids == 1 && s.lanternOpen(7) && !s.lanternOpen(8), "gratuit : un enfant, sept lanternes")
    s.plus = true
    check(Perk.allCases.allSatisfy { s.has($0) } && s.maxKids == 4 && Journey.path.allSatisfy { s.canLearn($0) }, "avec l'abonnement, tout est ouvert")
    check(Set(Perk.sold).isDisjoint(with: Perk.free) && Perk.sold.count + Perk.free.count == Perk.allCases.count, "l'écran d'abonnement annonce exactement ce qui est fermé")
    check(Perk.allCases.allSatisfy { !$0.title.isEmpty && !$0.icon.isEmpty }, "chaque porte a son texte")
    Lang.app = .fr
    check(Perk.fullPath.title.contains("parcours") && Badge.eid.title == "L'Aïd" && count(1, "day", "jour") == "1 jour" && count(3, "day", "jour") == "3 jours", "les textes en français")
    Lang.app = .en
    check(Perk.fullPath.title.contains("path") && count(1, "day", "jour") == "1 day" && count(3, "day", "jour") == "3 days", "les textes en anglais")
    check(Lang.from("fr-FR") == .fr && Lang.from("en_US") == .en && Lang.from("ar") == .en && Lang.from(nil) == .en, "la langue vient de l'iPhone, l'anglais par défaut")
}

print(failures == 0 ? "ESSAIS  ok (\(checks) vérifications)" : "ESSAIS  \(failures) échec(s) sur \(checks)")
exit(failures == 0 ? 0 : 1)

import SwiftUI
import Observation

// Ce que l'on voit à l'écran : la page, le mois affiché, les filtres, l'élément ouvert, la rosace, le pavé.

enum Screen: String, CaseIterable {
    case home, inbox, calendar, notes, scan, deadlines, settings, input
}

enum CalMode: String, CaseIterable {
    case list, week, month, tags
}

enum Popup: Equatable {
    case tagFilter, tagManager, monthPicker, datePad, birthdays, unsaved
    case day(Date)
    /// Ce que l'on peut faire d'un élément (Actions.swift), au pointeur du pavé virtuel.
    case actions(ItemRef)
    /// L'achat (Pass.swift), avec ce que l'on voulait faire.
    case pass(Extra?)
}

struct Viewer: Equatable {
    var images: [String]
    var index: Int
}

@Observable
final class UI {
    var screen: Screen = .home
    var calMode: CalMode = .month
    /// Un jour de la période affichée par le calendrier.
    var anchor: Date = Cal.today
    var status: Status = .open
    var tagFilter: Set<UUID> = []
    /// Dans la vue du mois : montrer les images plutôt que les titres.
    var monthImages = false
    var selecting = false
    /// Les lignes choisies (Occ.pick).
    var selection: Set<String> = []
    /// L'onglet de la page des tâches et des notes.
    var notesTab: Kind = .todo

    /// L'élément ouvert dans le détail (une copie : rien n'est gardé avant « Enregistrer »).
    var draft: Item?
    var draftIsNew = false
    /// Change à chaque ouverture, pour repartir d'un détail tout neuf.
    var draftToken = 0
    /// Le jour touché, pour un élément qui se répète.
    var draftDay: Date?
    /// Le détail tel qu'on l'a modifié jusqu'ici. Il survit à un changement de langue ou de taille du texte.
    @ObservationIgnored var working: Item?
    /// Ce que l'on allait faire quand le détail avait des changements non enregistrés.
    @ObservationIgnored private var afterLeaving: (() -> Void)?
    /// Ce que l'on voulait faire quand le Pass a été demandé : repris aussitôt après l'achat.
    @ObservationIgnored private var afterPass: (() -> Void)?
    /// Change pour demander au détail de s'enregistrer.
    var saveToken = 0
    /// Pas de volet à côté de la page : le détail la couvre.
    @ObservationIgnored var onePage = false
    /// Écran large : la part de la liste pendant que l'on glisse la poignée (sinon, Settings.paneShare).
    var paneShare: Double?
    /// Les jours (aaaammjj) dont les rendez-vous « toute la journée » sont dépliés (WholeDays.swift).
    var openDays: Set<Int> = []
    /// Écran large : le jour montré dans le volet de droite.
    var paneDay: Date?

    var popup: Popup?
    var viewer: Viewer?
    var toast: String?
    /// Quand on a quitté l'appli.
    @ObservationIgnored var awaySince: Date?
    /// La présentation du premier lancement (Intro.swift).
    var intro = false

    /// Les tâches que l'on vient de cocher : la coche se dessine, le titre se barre, puis la ligne s'en va. Ce qui
    /// reste à enregistrer est gardé ici, et fait tout de suite si l'on quitte l'appli entre-temps.
    var finishing: [String: () -> Void] = [:]

    var wheel = false
    /// Le doigt, pendant qu'on glisse depuis le bouton jusqu'à un secteur.
    var wheelDrag: CGPoint?

    var pad = false
    var padOffset = CGSize.zero
    /// La hauteur prise par le pavé en bas de l'écran ; 0 s'il est fermé, ou si on l'a monté.
    var padHeight: CGFloat {
        let up = -min(0, padOffset.height)
        return pad && up < 140 ? 98 + 128 * padSize + up : 0
    }
    var padSize: CGFloat = 1
    var cursor = CGPoint(x: 200, y: 200)
    var cursorDown = false
    var cursorPulse = true

    /// Demandes passées aux écrans : revenir à aujourd'hui dans la liste, mettre le curseur dans la saisie.
    var todayToken = 0
    var inputToken = 0
    /// Change quand la langue ou la taille du texte change : tout est redessiné.
    var lookToken = 0
    /// Change quand l'appli revient au premier plan : ce qui dépend de l'heure est recalculé.
    var wakeToken = 0
    @ObservationIgnored private var lastDay = Cal.today

    // MARK: Ouvrir, créer

    /// `day` : le jour touché, pour un élément qui se répète.
    func open(_ item: Item, day: Date? = nil) {
        if draft == item, unsaved { popup = nil; return }          // déjà ouvert, et en train d'être modifié
        present(item, day: day)
    }

    /// Montre le détail d'un élément, à la place de celui qui est ouvert.
    func present(_ item: Item, isNew: Bool = false, day: Date? = nil) {
        leave { [self] in
            draft = item
            draftIsNew = isNew
            draftDay = day
            draftToken += 1
            popup = nil
        }
    }

    func create(_ kind: Kind, day: Date? = nil) {
        if kind == .deadline, !Pass.shared.owned {
            need(.deadlines) { [self] in create(kind, day: day) }
            return
        }
        var item = Item(kind: kind, title: "")
        let base = Cal.startOfDay(day ?? Cal.today)
        switch kind {
        case .event:
            let start = Cal.sameDay(base, Clock.now) ? Cal.nextHour() : Cal.at(base, 9 * 60)
            item.start = start
            item.end = Cal.addMinutes(start, 60)
        case .todo:
            item.start = base
            item.allDay = true
        case .memo:
            break
        case .deadline:
            item.start = day == nil ? Cal.addDays(base, 30) : base
            item.allDay = true
            item.reminder = 24 * 60
        }
        if tagFilter.count == 1, let only = tagFilter.first { item.tagIDs = [only] }
        present(item, isNew: true)
    }

    // MARK: Le Pass

    /// Fait `action` si le Pass est là ; sinon le propose, et la fait juste après l'achat.
    func need(_ extra: Extra, _ action: @escaping () -> Void) {
        if Pass.shared.owned { action(); return }
        Keyboard.hide()
        afterPass = action
        popup = .pass(extra)
    }

    func showPass(_ extra: Extra? = nil) {
        afterPass = nil
        popup = .pass(extra)
    }

    /// Acheté ou retrouvé : on reprend là où l'on en était.
    func passOpened() {
        let action = afterPass
        afterPass = nil
        guard case .pass = popup else { return }          // fenêtre refermée entre-temps
        popup = nil
        say(L("Pass débloqué, merci !"))
        // La fenêtre finit de descendre avant que l'appareil photo ou les photos ne s'ouvrent.
        if let action { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: action) }
    }

    // MARK: Quitter le détail

    /// Le détail ouvert contient-il quelque chose que l'on perdrait en le quittant ?
    var unsaved: Bool {
        guard let draft else { return false }
        let now = working ?? draft
        if draftIsNew {
            return !(now.title.isEmpty && now.note.isEmpty && now.images.isEmpty && now.link.isEmpty && now.amount.isEmpty
                     && now.place == nil && now.belongings.isEmpty)
        }
        return now != draft
    }

    /// Ferme le détail, puis continue. S'il a des changements non enregistrés, on demande d'abord quoi en faire.
    func leave(_ then: @escaping () -> Void = {}) {
        if unsaved {
            afterLeaving = then
            Keyboard.hide()
            popup = .unsaved
        } else {
            closeEditor()
            then()
        }
    }

    /// Réponse à la question : on garde les changements. Le détail s'enregistre, puis appelle `left`.
    func saveAndLeave() {
        popup = nil
        saveToken += 1
    }

    /// Réponse à la question : on les abandonne. Les images ajoutées entre-temps ne restent pas sur le disque.
    func dropAndLeave() {
        let kept = draftIsNew ? [] : Set(draft?.images ?? [])
        for name in (working ?? draft)?.images ?? [] where !kept.contains(name) { ImageStore.remove(name) }
        popup = nil
        closeEditor()
        left()
    }

    func left() {
        let then = afterLeaving
        afterLeaving = nil
        then?()
    }

    func closeEditor() {
        draft = nil
        draftDay = nil
        working = nil
    }

    /// Écran large : montre une journée dans le volet de droite.
    func showDay(_ day: Date) {
        leave { [self] in paneDay = day }
    }

    // MARK: Le temps qui passe

    /// L'appli revient au premier plan, minuit est passé, ou l'on a changé de fuseau.
    func wake(_ store: Store) {
        guard Clock.fixed == nil else { return }
        defer {
            reopen(store.settings)
            awaySince = nil
        }
        NSTimeZone.resetSystemTimeZone()
        let moved = Cal.calendar.timeZone.identifier != TimeZone.current.identifier
        let wasToday = Cal.sameDay(anchor, lastDay)
        if moved { store.changeZone() }
        guard moved || Cal.today != lastDay else {
            wakeToken += 1
            return
        }
        if wasToday { anchor = Cal.today }
        if moved || paneDay == lastDay { paneDay = nil }
        lastDay = Cal.today
        lookToken += 1
        store.onChange?()
    }

    /// La page choisie dans Réglages › Calendrier › « Ouvrir sur ».
    func showOpening(_ settings: Settings) {
        switch settings.opening {
        case "month": screen = .calendar; calMode = .month
        case "week": screen = .calendar; calMode = .week
        case "list": screen = .calendar; calMode = .list
        default: screen = .home
        }
    }

    /// Une demi-heure sans ouvrir Rosace : elle se rouvre sur la page choisie. Sans choix (l'accueil), elle reste où elle
    /// était, et rien ne bouge si l'on était en train de faire quelque chose.
    private func reopen(_ settings: Settings) {
        guard let awaySince, Date().timeIntervalSince(awaySince) > 1800, settings.opening != "home", draft == nil, popup == nil,
              viewer == nil, !selecting, !wheel, !pad, !intro else { return }
        showOpening(settings)
        anchor = Cal.today
        paneDay = nil
        todayToken += 1
    }

    // MARK: Aller quelque part

    func go(_ target: Screen) {
        // Le détail couvre la page : on le quitte d'abord, sinon la nouvelle s'ouvrirait derrière lui.
        if onePage, draft != nil {
            leave { [self] in go(target) }
            return
        }
        screen = target
        selecting = false
        selection = []
        popup = nil
        if target == .input { inputToken += 1 }
    }

    func showCalendar(_ mode: CalMode) {
        go(.calendar)
        calMode = mode
    }

    func goToday() {
        anchor = Cal.today
        todayToken += 1
    }

    /// Période précédente ou suivante : une semaine dans la vue de la semaine, un mois ailleurs.
    func shift(_ direction: Int) {
        Sound.page.play()
        if calMode == .week {
            anchor = Cal.addDays(anchor, 7 * direction)
        } else {
            anchor = Cal.addMonths(Cal.startOfMonth(anchor), direction)
        }
    }

    func jump(to day: Date) {
        anchor = Cal.startOfDay(day)
        if screen != .calendar { showCalendar(calMode) }
        todayToken += 1
    }

    func toggleSelection(_ pick: String) {
        if selection.contains(pick) { selection.remove(pick) } else { selection.insert(pick) }
    }

    func say(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.toast == text { self?.toast = nil }
        }
    }

    // MARK: Cocher

    /// Coche ou décoche. Toucher de nouveau pendant que la ligne se barre annule.
    func toggleDone(_ id: String, done: Bool, _ save: @escaping () -> Void) {
        if done {
            Haptic.tick()
            withAnimation(.easeOut(duration: 0.25)) { save() }
        } else if finishing.removeValue(forKey: id) != nil {
            Haptic.tick()
        } else {
            Haptic.done()
            Sound.done.play()
            finishing[id] = save
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) { [weak self] in
                guard let self, let save = self.finishing[id] else { return }
                withAnimation(.easeOut(duration: 0.25)) {
                    self.finishing[id] = nil
                    save()
                }
            }
        }
    }

    func finishNow() {
        let waiting = finishing.values
        finishing = [:]
        waiting.forEach { $0() }
    }

    // MARK: Rosace et pavé

    func openWheel() {
        Keyboard.hide()          // la rosace a besoin de la place
        Haptic.tap()
        Sound.wheelOpen.play()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { wheel = true }
    }

    /// `sound` : ce que l'on entend, selon ce qui la referme.
    func closeWheel(_ sound: Sound = .wheelClose) {
        if wheel { sound.play() }
        wheelDrag = nil
        withAnimation(.easeOut(duration: 0.16)) { wheel = false }
    }

    func openPad(in size: CGSize) {
        if !wheel { Sound.padOpen.play() }
        closeWheel(.padOpen)
        cursor = CGPoint(x: size.width / 2, y: size.height * 0.3)
        cursorPulse = true
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { pad = true }
    }

    /// L'écran a changé de taille (on a plié, déplié ou tourné) : le pointeur y reste.
    func keepOnScreen(_ size: CGSize) {
        cursor = CGPoint(x: min(size.width - 4, max(2, cursor.x)), y: min(size.height - 4, max(2, cursor.y)))
    }

    func closePad() {
        cursorDown = false
        Sound.padClose.play()
        withAnimation(.easeOut(duration: 0.16)) { pad = false }
    }

    func perform(_ action: WheelAction) {
        Haptic.tick()
        closeWheel(.chosen)
        switch action {
        case .newEvent: create(.event, day: paneDay)
        case .newTodo: create(.todo)
        case .newMemo: create(.memo)
        case .scan: go(.scan)
        case .input: go(.input)
        case .today:
            if screen != .calendar || (onePage && draft != nil) { go(.calendar) }
            goToday()
        case .list: showCalendar(.list)
        case .week: showCalendar(.week)
        case .month: showCalendar(.month)
        case .byTag: showCalendar(.tags)
        case .home: go(.home)
        case .inbox: go(.inbox)
        case .notes: go(.notes)
        case .deadlines: go(.deadlines)
        case .datePad: popup = .datePad
        case .settings: go(.settings)
        }
    }
}

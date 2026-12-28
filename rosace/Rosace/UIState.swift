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
    case tagFilter, tagManager, monthPicker, datePad, birthdays
    case day(Date)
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
    var selection: Set<UUID> = []
    /// L'onglet de la page des tâches et des notes.
    var notesTab: Kind = .todo

    /// L'élément ouvert dans le détail (une copie : rien n'est gardé avant « Enregistrer »).
    var draft: Item?
    var draftIsNew = false
    /// Change à chaque ouverture, pour repartir d'un détail tout neuf.
    var draftToken = 0
    /// Écran large : le jour montré dans le volet de droite.
    var paneDay: Date?

    var popup: Popup?
    var viewer: Viewer?
    var toast: String?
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
    var padSize: CGFloat = 1
    var cursor = CGPoint(x: 200, y: 200)
    var cursorDown = false
    var cursorPulse = true

    /// Demandes passées aux écrans : revenir à aujourd'hui dans la liste, mettre le curseur dans la saisie.
    var todayToken = 0
    var inputToken = 0
    /// Change quand la langue ou la taille du texte change : tout est redessiné.
    var lookToken = 0

    // MARK: Ouvrir, créer

    func open(_ item: Item) {
        draft = item
        draftIsNew = false
        draftToken += 1
        popup = nil
    }

    func create(_ kind: Kind, day: Date? = nil) {
        var item = Item(kind: kind, title: "")
        let base = Cal.startOfDay(day ?? Cal.today)
        switch kind {
        case .event:
            var minutes = 9 * 60
            if Cal.sameDay(base, Clock.now) { minutes = min(22 * 60, (Cal.minutes(Clock.now) / 60 + 1) * 60) }
            item.start = Cal.addMinutes(base, minutes)
            item.end = Cal.addMinutes(base, minutes + 60)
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
        draft = item
        draftIsNew = true
        draftToken += 1
        popup = nil
    }

    func closeEditor() {
        draft = nil
    }

    // MARK: Aller quelque part

    func go(_ target: Screen) {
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

    func toggleSelection(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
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
        Haptic.tap()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { wheel = true }
    }

    func closeWheel() {
        wheelDrag = nil
        withAnimation(.easeOut(duration: 0.16)) { wheel = false }
    }

    func openPad(in size: CGSize) {
        closeWheel()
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
        withAnimation(.easeOut(duration: 0.16)) { pad = false }
    }

    func perform(_ action: WheelAction) {
        Haptic.tick()
        closeWheel()
        switch action {
        case .newEvent: create(.event, day: paneDay)
        case .newTodo: create(.todo)
        case .newMemo: create(.memo)
        case .scan: go(.scan)
        case .input: go(.input)
        case .today:
            if screen != .calendar { go(.calendar) }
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

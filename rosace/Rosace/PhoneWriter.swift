import CoreLocation
import EventKit
import UIKit

// La copie des rendez-vous de Rosace dans le calendrier de l'iPhone (EventKit). Ce qui doit s'y trouver est décidé par
// PhoneCopy.swift ; ici, on l'écrit. Tout va dans un calendrier à part, « Rosace », et l'on n'y touche qu'à ce que l'on a déposé.

extension PhoneCalendar {
    static let ownName = "Rosace"

    /// Allume la copie. `done` reçoit faux si l'accès est refusé, ou si aucun calendrier n'a pu être créé.
    func startCopying(_ done: @escaping (Bool) -> Void) {
        ask { [weak self] granted in
            guard let self, let store = self.store, granted else { done(false); return }
            store.settings.phoneCopy = true
            self.copy { written in
                if !written { store.settings.phoneCopy = false }
                store.touch()
                done(written)
            }
        }
    }

    /// Éteint la copie : ce que Rosace avait copié est retiré, et son calendrier aussi s'il ne contient rien d'autre.
    func stopCopying() {
        store?.settings.phoneCopy = false
        store?.touch()
        copy()
    }

    /// Les changements vont souvent par plusieurs : on attend qu'ils soient finis.
    func copySoon(_ delay: Double = 1.2) {
        copyPending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.copy() }
        copyPending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// On quitte Rosace juste après avoir noté quelque chose : la copie se fait quand même, le système en laisse le temps.
    func copyBeforeLeaving() {
        guard copyPending != nil else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        func finish() {
            guard task != .invalid else { return }
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask { finish() }
        copy { _ in finish() }
    }

    /// Met le calendrier « Rosace » à jour. `done` reçoit faux s'il n'a pas pu l'être.
    func copy(_ done: ((Bool) -> Void)? = nil) {
        copyPending?.cancel()
        copyPending = nil
        guard live, let store, PhoneCalendar.currentAccess == .granted else { done?(false); return }
        let on = store.settings.phoneCopy
        let wanted = on ? PhoneCopy.all(store.items) : [:]
        queue.async { [self] in
            let before = copies
            let ok = settle(wanted, on: on)
            if copies != before { copies.save() }
            DispatchQueue.main.async { done?(ok) }
        }
    }

    // MARK: Écrire (sur `queue`)

    private func settle(_ wanted: [String: PhoneCopy], on: Bool) -> Bool {
        if copies.calendar.isEmpty, !on { return true }
        var calendar = copies.calendar.isEmpty ? nil : source.calendar(withIdentifier: copies.calendar)
        if calendar?.allowsContentModifications != true {
            // Première fois, ou calendrier supprimé depuis : tout est à refaire, ou plus rien n'est à retirer.
            copies = PhoneCopies()
            if !on { return true }
            guard let (own, made) = ownCalendar() else { return false }
            copies.calendar = own.calendarIdentifier
            copies.made = made
            calendar = own
        }
        guard let calendar else { return false }
        let plan = copies.plan(wanted)
        if !plan.isEmpty, !write(plan, wanted, calendar) { return false }
        if !on {
            if copies.made, isEmpty(calendar) { try? source.removeCalendar(calendar, commit: true) }
            copies = PhoneCopies()
        }
        return true
    }

    private func write(_ plan: PhoneCopies.Plan, _ wanted: [String: PhoneCopy], _ calendar: EKCalendar) -> Bool {
        var marks = copies.marks
        var taken = Set(marks.values.map(\.event))
        var written: [(key: String, event: EKEvent)] = []
        for key in plan.remove {
            if let mark = marks[key], let event = find(mark, calendar) { try? source.remove(event, span: .futureEvents, commit: false) }
            marks[key] = nil
        }
        for key in plan.change + plan.add {
            guard let copy = wanted[key] else { continue }
            // Sans marque (marques perdues, autre appareil), un rendez-vous identique déjà présent est repris, pas doublé.
            var event = marks[key].map { find($0, calendar) } ?? look(copy, calendar, except: taken)
            if let old = event, old.hasRecurrenceRules || copy.beat != nil {
                // Une répétition a ses jours sautés : plus sûr de la refaire que de la retoucher.
                try? source.remove(old, span: .futureEvents, commit: false)
                event = nil
            }
            let target = event ?? EKEvent(eventStore: source)
            target.calendar = calendar
            PhoneCalendar.fill(target, copy)
            marks[key] = nil
            // Un rendez-vous que le calendrier refuse n'empêche pas les autres ; il sera retenté au prochain changement.
            guard (try? source.save(target, span: .futureEvents, commit: false)) != nil else { continue }
            if let id = target.eventIdentifier { taken.insert(id) }
            written.append((key, target))
        }
        guard (try? source.commit()) != nil else { source.reset(); return false }
        for (key, event) in written { marks[key] = PhoneCopies.Mark(event: event.eventIdentifier ?? "", copy: wanted[key]!) }
        // Les jours sautés se retirent un par un, une fois la répétition enregistrée.
        let uneven = written.filter { wanted[$0.key]?.skips.isEmpty == false }
        for (key, event) in uneven {
            for day in wanted[key]?.skips ?? [] {
                let next = day.addingTimeInterval(86_400)
                let found = source.events(matching: source.predicateForEvents(withStart: day, end: next, calendars: [calendar]))
                for one in found where one.eventIdentifier == event.eventIdentifier && one.startDate >= day && one.startDate < next {
                    try? source.remove(one, span: .thisEvent, commit: false)
                }
            }
        }
        if !uneven.isEmpty, (try? source.commit()) == nil {
            source.reset()
            for (key, _) in uneven { marks[key] = nil }          // à refaire la prochaine fois
        }
        copies.marks = marks
        return true
    }

    /// Le rendez-vous que l'on avait déposé. Nil : il a été supprimé dans l'app Calendrier.
    private func find(_ mark: PhoneCopies.Mark, _ calendar: EKCalendar) -> EKEvent? {
        if !mark.event.isEmpty, let event = source.event(withIdentifier: mark.event) {
            // Déplacé à la main dans un autre calendrier : il n'est plus à nous.
            return event.calendar?.calendarIdentifier == calendar.calendarIdentifier ? event : nil
        }
        return look(mark.copy, calendar, except: [])
    }

    private func look(_ copy: PhoneCopy, _ calendar: EKCalendar, except taken: Set<String>) -> EKEvent? {
        let from = copy.start.addingTimeInterval(-1), to = copy.start.addingTimeInterval(61)
        return source.events(matching: source.predicateForEvents(withStart: from, end: to, calendars: [calendar])).first {
            $0.title == copy.title && $0.isAllDay == copy.allDay && abs($0.startDate.timeIntervalSince(copy.start)) < 1
                && !taken.contains($0.eventIdentifier ?? "")
        }
    }

    private static func fill(_ event: EKEvent, _ copy: PhoneCopy) {
        event.title = copy.title
        event.isAllDay = copy.allDay
        event.timeZone = copy.allDay ? nil : TimeZone.current
        event.startDate = copy.start
        event.endDate = copy.end
        event.notes = copy.note.isEmpty ? nil : copy.note
        event.url = External.address(copy.link)
        if let place = copy.place, let lat = place.lat, let lon = place.lon {
            let spot = EKStructuredLocation(title: place.name)
            spot.geoLocation = CLLocation(latitude: lat, longitude: lon)
            event.structuredLocation = spot
        } else {
            event.structuredLocation = nil
            event.location = copy.place?.name
        }
        event.recurrenceRules = copy.beat.map { [rule($0)] }
    }

    private static func rule(_ beat: PhoneCopy.Beat) -> EKRecurrenceRule {
        let every: EKRecurrenceFrequency
        switch beat.every {
        case .none, .daily: every = .daily
        case .weekly, .biweekly: every = .weekly
        case .monthly: every = .monthly
        case .yearly: every = .yearly
        }
        let end = beat.count.map { EKRecurrenceEnd(occurrenceCount: $0) }
        if beat.days.isEmpty { return EKRecurrenceRule(recurrenceWith: every, interval: beat.interval, end: end) }
        return EKRecurrenceRule(recurrenceWith: every, interval: beat.interval, daysOfTheWeek: nil,
                                daysOfTheMonth: beat.days.map { NSNumber(value: $0) }, monthsOfTheYear: nil, weeksOfTheYear: nil,
                                daysOfTheYear: nil, setPositions: beat.positions.isEmpty ? nil : beat.positions.map { NSNumber(value: $0) }, end: end)
    }

    /// Le calendrier « Rosace » : celui qui existe déjà (un autre appareil, une ancienne installation), sinon un nouveau,
    /// dans iCloud de préférence, pour qu'il suive sur les autres appareils.
    private func ownCalendar() -> (EKCalendar, made: Bool)? {
        let known = source.calendars(for: .event).first {
            $0.title == PhoneCalendar.ownName && $0.allowsContentModifications && $0.type != .subscription && $0.type != .birthday
        }
        if let known { return (known, false) }
        let accounts = source.sources
        var order = accounts.filter { $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud") }
        if let usual = source.defaultCalendarForNewEvents?.source { order.append(usual) }
        order += accounts.filter { $0.sourceType == .local }
        order += accounts.filter { $0.sourceType == .calDAV || $0.sourceType == .exchange }
        var tried = Set<String>()
        for account in order where tried.insert(account.sourceIdentifier).inserted {
            let calendar = EKCalendar(for: .event, eventStore: source)
            calendar.title = PhoneCalendar.ownName
            calendar.cgColor = UIColor(hex: 0x3661E3).cgColor
            calendar.source = account
            // Certains comptes (Google, par exemple) refusent qu'une app y crée un calendrier : on passe au suivant.
            if (try? source.saveCalendar(calendar, commit: true)) != nil { return (calendar, true) }
        }
        return nil
    }

    /// Plus aucun rendez-vous, sur une trentaine d'années (le système n'en cherche que quatre à la fois).
    private func isEmpty(_ calendar: EKCalendar) -> Bool {
        let year: TimeInterval = 365 * 86_400
        for step in -4..<5 {
            let from = Date(timeIntervalSinceNow: Double(step) * 4 * year)
            let span = source.predicateForEvents(withStart: from, end: from.addingTimeInterval(4 * year), calendars: [calendar])
            if !source.events(matching: span).isEmpty { return false }
        }
        return true
    }
}

#if DEBUG && targetEnvironment(simulator)
extension PhoneCalendar {
    /// La suite de l'essai sur simulateur : de vrais rendez-vous de Rosace copiés dans son calendrier, puis relus là-bas.
    func rehearseCopy(_ store: Store, _ check: @escaping (Bool, String) -> Void, _ done: @escaping () -> Void) {
        let today = Cal.today, far = Cal.addDays(today, 1200)
        func make(_ title: String, _ day: Int, _ hour: Int, _ edit: (inout Item) -> Void = { _ in }) -> Item {
            let start = Cal.at(Cal.addDays(today, day), hour * 60)
            var item = Item(kind: .event, title: title, start: start, end: Cal.addMinutes(start, 45))
            edit(&item)
            return item
        }
        let one = make("Copie simple", 1, 10) {
            $0.place = Place(name: "Gare de Lille", lat: 50.636, lon: 3.071); $0.note = "Carte"; $0.link = "sncf.com/billet"; $0.emoji = "🚆"
        }
        let weekly = make("Copie hebdo", 1, 11) {
            $0.repeatRule = .weekly
            $0.skipDays = [Cal.key(Cal.addDays(today, 8)), Cal.key(Cal.addDays(today, 22))]
            $0.repeatUntil = Cal.addDays(today, 36)
        }
        let trip = make("Copie voyage", 3, 0) { $0.allDay = true; $0.end = Cal.addDays(today, 5) }
        let rent = make("Copie loyer", 0, 9) { $0.start = Cal.date(2027, 1, 30, 9); $0.end = Cal.date(2027, 1, 30, 10); $0.repeatRule = .monthly }
        let last = make("Copie fin de mois", 0, 9) { $0.start = Cal.date(2027, 1, 31); $0.end = nil; $0.allDay = true; $0.repeatRule = .monthly }
        let leap = make("Copie 29 février", 0, 9) { $0.start = Cal.date(2024, 2, 29); $0.end = nil; $0.allDay = true; $0.repeatRule = .yearly }
        let daily = make("Copie tous les jours", 0, 20) { $0.repeatRule = .daily; $0.skipDays = [Cal.key(today)]; $0.repeatUntil = Cal.addDays(today, 9) }
        let whole = make("Copie stage", 2, 0) { $0.allDay = true; $0.end = Cal.addDays(today, 4); $0.repeatRule = .biweekly }
        let mine = [one, weekly, trip, rent, last, leap, daily, whole]
        store.items += mine + [Item(kind: .todo, title: "Copie tâche", start: Cal.at(today, 720))]

        /// Ce que l'app Calendrier montre : les jours où tombe ce titre, dans notre calendrier.
        func seen(_ title: String) -> [EKEvent] {
            let own = source.calendars(for: .event).filter { $0.title == PhoneCalendar.ownName }
            guard !own.isEmpty else { return [] }
            return source.events(matching: source.predicateForEvents(withStart: today, end: far, calendars: own)).filter { $0.title == title }
        }
        func compare(_ item: Item, _ what: String) {
            let wanted = Planner.starts(of: item, from: today, to: Cal.addDays(far, -1)).map { Cal.key($0) }
            let found = seen(PhoneCopy(item)?.title ?? "").map { Cal.key($0.startDate) }.sorted()
            check(found == wanted, what + " : \(found.count) fois" + (found == wanted ? "" : ", attendu \(wanted.count) — \(found.prefix(6)) / \(wanted.prefix(6))"))
        }
        func reread(_ next: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.read { next() } } }

        startCopying { granted in
            check(granted, "copie allumée")
            let first = seen("🚆 Copie simple").first
            check(first?.startDate == one.start && first?.endDate == one.end, "copié à la bonne heure")
            check(first?.structuredLocation?.title == "Gare de Lille" && first?.structuredLocation?.geoLocation != nil, "avec son lieu")
            check(first?.url?.absoluteString == "https://sncf.com/billet" && first?.notes == "Carte", "avec son lien et sa note")
            check(seen("Copie tâche").isEmpty, "une tâche n'est pas copiée")
            for item in mine { compare(item, item.title) }
            let long = seen("Copie voyage").first
            check(long.map { $0.isAllDay && Cal.key($0.endDate.addingTimeInterval(-1)) == Cal.key(Cal.addDays(today, 5)) } ?? false, "voyage de trois jours entiers")
            reread {
                check(!store.items.contains { $0.phone != nil && $0.title.contains("Copie") }, "les copies ne reviennent pas dans Rosace")
                check(!self.calendars.contains { $0.title == PhoneCalendar.ownName }, "le calendrier « Rosace » n'est pas proposé à l'affichage")
                // Une heure changée, une répétition allégée, un rendez-vous supprimé.
                var moved = one, light = weekly
                moved.start = Cal.addMinutes(one.start!, 120); moved.end = Cal.addMinutes(one.end!, 120)
                light.skipDays.append(Cal.key(Cal.addDays(today, 15)))
                store.upsert(moved)
                store.upsert(light)
                store.items.removeAll { $0.id == trip.id }
                self.copy { _ in
                    let now = seen("🚆 Copie simple")
                    check(now.count == 1 && now.first?.startDate == moved.start, "l'heure changée est suivie, sans doublon")
                    compare(light, "répétition changée")
                    check(seen("Copie voyage").isEmpty, "le rendez-vous supprimé s'en va du calendrier")
                    // Les marques perdues (appli réinstallée) : tout est reconnu, rien n'est doublé.
                    self.queue.sync { self.copies = PhoneCopies() }
                    self.copy { _ in
                        check(seen("🚆 Copie simple").count == 1, "après une réinstallation, pas de doublon")
                        compare(light, "répétition après une réinstallation")
                        compare(leap, "29 février après une réinstallation")
                        self.queue.sync { self.copies.made = true }
                        self.stopCopying()
                        self.queue.async {
                            DispatchQueue.main.async {
                                check(!self.source.calendars(for: .event).contains { $0.title == PhoneCalendar.ownName }, "éteinte : le calendrier « Rosace » est retiré")
                                check(!self.source.events(matching: self.source.predicateForEvents(withStart: today, end: far, calendars: nil)).contains { $0.title == "Copie hebdo" }, "et ses copies aussi")
                                store.items.removeAll { $0.title.hasPrefix("Copie") }
                                reread {
                                    check(store.items.contains { $0.title == "Essai piano" }, "les autres calendriers n'ont pas bougé")
                                    done()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
#endif

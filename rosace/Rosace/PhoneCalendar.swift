import EventKit
import Observation
import UIKit

// La lecture du calendrier de l'iPhone (EventKit). Rien n'est écrit ici ; la copie des rendez-vous de Rosace vers un
// calendrier à part, si on la demande, est dans PhoneWriter.swift.
// Une fois allumé, il est relu à chaque retour dans l'app et dès qu'il change. Ce qui est lu est rangé dans le
// carnet par PhoneImport.swift.

@Observable
final class PhoneCalendar {
    static let shared = PhoneCalendar()

    enum Access { case unknown, granted, denied }

    private(set) var access = PhoneCalendar.currentAccess
    private(set) var calendars: [PhoneCalendarInfo] = []

    @ObservationIgnored let source = EKEventStore()
    @ObservationIgnored let queue = DispatchQueue(label: "rosace.calendrier", qos: .userInitiated)
    @ObservationIgnored weak var store: Store?
    @ObservationIgnored private var pending: DispatchWorkItem?
    /// Faux pour les captures : de faux calendriers sont affichés, rien n'est lu.
    @ObservationIgnored private(set) var live = true
    /// Ce que Rosace a copié dans le calendrier (PhoneWriter.swift). Lu et changé sur `queue` seulement.
    @ObservationIgnored lazy var copies = PhoneCopies.load()
    @ObservationIgnored var copyPending: DispatchWorkItem?

    static var currentAccess: Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined, .writeOnly: return .unknown
        default: return .denied
        }
    }

    // MARK: Allumer, éteindre

    /// À appeler une fois, au lancement : relit le calendrier s'il est allumé, puis à chaque changement.
    func watch(_ store: Store) {
        self.store = store
        let center = NotificationCenter.default
        // L'app écoute aussi longtemps qu'elle tourne : pas besoin de garder de quoi arrêter.
        _ = center.addObserver(forName: .EKEventStoreChanged, object: source, queue: .main) { [weak self] _ in self?.readSoon() }
        _ = center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.readSoon(0.1)
            self?.copySoon(0.4)
        }
        _ = center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.copyBeforeLeaving() }
    }

    /// Demande l'accès si besoin, puis affiche le calendrier. `done` reçoit faux si l'accès est refusé.
    func turnOn(_ done: @escaping (Bool) -> Void) {
        ask { [weak self] granted in
            if granted, let self, let store = self.store {
                store.settings.phoneOn = true
                store.settings.welcomed = true
                store.touch()
                self.read()
            }
            done(granted)
        }
    }

    /// La question du système, posée une seule fois ; ensuite, sa réponse.
    func ask(_ done: @escaping (Bool) -> Void) {
        source.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self, self.store != nil else { return }
                self.access = PhoneCalendar.currentAccess
                if granted { self.source.reset() }
                done(granted)
            }
        }
    }

    func turnOff() {
        pending?.cancel()
        store?.stopPhone()
    }

    func choose(_ calendar: PhoneCalendarInfo, _ shown: Bool) {
        store?.settings.phoneChoices[calendar.id] = shown
        store?.touch()
        read()
    }

    // MARK: Lire

    /// Les changements arrivent par rafales (synchronisation iCloud) : on attend qu'ils se calment.
    func readSoon(_ delay: Double = 0.8) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.read() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func read(_ done: (() -> Void)? = nil) {
        guard live else { return }
        access = PhoneCalendar.currentAccess
        guard let store, store.settings.phoneOn, access == .granted else { return }
        // Un mois en arrière, un an en avant. Ce qui sort de cet intervalle en vieillissant reste dans le carnet.
        let from = Cal.addDays(Cal.today, -31), to = Cal.addDays(Cal.today, 366)
        let choices = store.settings.phoneChoices, clock = Cal.calendar, untitled = L("Sans titre")
        queue.async { [weak self, source] in
            guard let self else { return }
            let all = source.calendars(for: .event), copies = self.copies
            var infos = all.map(PhoneCalendar.info).sorted { ($0.account, $0.title) < ($1.account, $1.title) }
            let shown = Set(infos.filter { choices[$0.id] ?? $0.standard }.map(\.id))
            let chosen = all.filter { shown.contains($0.calendarIdentifier) }
            // Une liste vide voudrait dire « tous les calendriers » : on ne demande alors rien.
            var found = chosen.isEmpty ? [] : source.events(matching: source.predicateForEvents(withStart: from, end: to, calendars: chosen))
            if !copies.calendar.isEmpty {
                // Nos propres copies ne reviennent pas. Le calendrier « Rosace » ne se montre que s'il contient autre chose.
                found.removeAll {
                    $0.calendar?.calendarIdentifier == copies.calendar
                        && copies.owns(event: $0.eventIdentifier ?? "", title: $0.title ?? "", start: $0.startDate, clock: clock)
                }
                if choices[copies.calendar] == nil, !found.contains(where: { $0.calendar?.calendarIdentifier == copies.calendar }) {
                    infos.removeAll { $0.id == copies.calendar }
                }
            }
            let events = found.compactMap { PhoneCalendar.event($0, clock, untitled) }
            let seen = infos
            DispatchQueue.main.async {
                guard let store = self.store else { return }
                self.calendars = seen
                // Un calendrier a été coché ou décoché pendant la lecture : elle ne vaut plus rien, on recommence.
                guard store.settings.phoneChoices == choices else { self.readSoon(0.1); return }
                store.mergePhone(events, calendars: seen, from: from, to: to)
                done?()
            }
        }
    }

    private static func info(_ calendar: EKCalendar) -> PhoneCalendarInfo {
        var color = 0
        if let rgb = calendar.cgColor?.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components, rgb.count >= 3 {
            color = PhonePalette.nearest(Double(rgb[0]), Double(rgb[1]), Double(rgb[2]))
        }
        return PhoneCalendarInfo(id: calendar.calendarIdentifier, title: calendar.title, account: calendar.source?.title ?? "", color: color,
                                 standard: calendar.type != .birthday && calendar.type != .subscription)
    }

    private static func event(_ event: EKEvent, _ clock: Calendar, _ untitled: String) -> PhoneEvent? {
        guard event.status != .canceled, let start = event.startDate, let calendar = event.calendar,
              let id = event.calendarItemExternalIdentifier ?? event.eventIdentifier, !id.isEmpty else { return nil }
        // Une invitation refusée n'est pas un rendez-vous.
        if event.hasAttendees, event.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) == true { return nil }
        var key = id
        if event.hasRecurrenceRules || event.isDetached {
            let when: Date = event.occurrenceDate ?? start
            let year = clock.component(.year, from: when), month = clock.component(.month, from: when), day = clock.component(.day, from: when)
            let stamp: Int = year * 10000 + month * 100 + day
            key += "|\(stamp)"
        }
        var end = max(event.endDate ?? start, start)
        var begin = start
        if event.isAllDay {
            // Le calendrier finit une journée entière à 23 h 59 ou à minuit le lendemain ; Rosace note le dernier jour.
            begin = clock.startOfDay(for: start)
            end = max(begin, clock.startOfDay(for: end > start ? end.addingTimeInterval(-1) : end))
        }
        var link = event.url?.absoluteString ?? ""
        var place: Place?
        let raw: String = event.structuredLocation?.title ?? event.location ?? ""
        let rows: [String] = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let address = rows.filter { !$0.isEmpty }.joined(separator: ", ")
        if address.lowercased().hasPrefix("http"), !address.contains(" ") {
            if link.isEmpty { link = address }                 // une réunion en ligne : c'est un lien, pas un lieu
        } else if !address.isEmpty {
            let point = event.structuredLocation?.geoLocation?.coordinate
            place = Place(name: address, lat: point?.latitude, lon: point?.longitude)
        }
        let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return PhoneEvent(key: key, calendar: calendar.calendarIdentifier, title: title.isEmpty ? untitled : title,
                          start: begin, end: end, allDay: event.isAllDay, place: place,
                          note: (event.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines), link: link)
    }

    // MARK: Captures et essai sur simulateur

    /// De faux calendriers, pour montrer les réglages sans rien lire.
    func pretend(_ store: Store) {
        self.store = store
        live = false
        access = .granted
        store.settings.phoneOn = true
        store.settings.phoneCopy = true
        calendars = [PhoneCalendarInfo(id: "1", title: L("Famille|calendrier"), account: "iCloud", color: 1),
                     PhoneCalendarInfo(id: "2", title: L("Travail|calendrier"), account: "iCloud", color: 2),
                     PhoneCalendarInfo(id: "3", title: L("Jours fériés"), account: L("Abonnements|calendrier"), color: 0, standard: false)]
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Sur le simulateur seulement (`-shot essai-calendrier`) : crée de vrais rendez-vous dans son calendrier, vérifie
    /// que Rosace les reprend, suit un changement et une suppression, et l'écrit dans Documents/essai-calendrier.txt.
    func rehearse(_ store: Store) {
        var lines: [String] = []
        func note(_ text: String) {
            lines.append(text)
            try? lines.joined(separator: "\n").write(to: Store.documents.appendingPathComponent("essai-calendrier.txt"), atomically: true, encoding: .utf8)
        }
        func check(_ ok: Bool, _ what: String) { note((ok ? "ok     " : "ÉCHEC  ") + what) }
        store.items = []
        store.tags = []
        watch(store)
        note("accès avant la demande : \(PhoneCalendar.currentAccess)")
        turnOn { granted in
            check(granted, "accès au calendrier")
            guard granted, let calendar = self.source.defaultCalendarForNewEvents else { note("FIN    pas de calendrier"); return }
            func make(_ title: String, _ hour: Int, _ edit: (EKEvent) -> Void = { _ in }) -> EKEvent {
                let event = EKEvent(eventStore: self.source)
                event.calendar = calendar
                event.title = title
                event.startDate = Cal.addMinutes(Cal.today, hour * 60)
                event.endDate = Cal.addMinutes(Cal.today, hour * 60 + 60)
                edit(event)
                do { try self.source.save(event, span: .futureEvents) } catch { note("ÉCHEC  création : \(error.localizedDescription)") }
                return event
            }
            let one = make("Essai dentiste", 15) { $0.location = "12 rue des Lilas\nLille"; $0.notes = "Carte" }
            _ = make("Essai piano", 17) { $0.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)) }
            let trip = make("Essai voyage", 0) { $0.isAllDay = true; $0.endDate = Cal.addDays(Cal.today, 2) }
            func after(_ seconds: Double, _ work: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work) }
            // Aucune lecture demandée ici : c'est l'annonce du système qui doit la déclencher.
            after(3) {
                let first = store.items.first { $0.title == "Essai dentiste" }
                check(first?.place?.name == "12 rue des Lilas, Lille" && first?.note == "Carte", "repris avec son lieu et sa note")
                check(first.map { !store.tags(of: $0).isEmpty } ?? false, "avec le tag de son calendrier")
                let piano = store.items.filter { $0.title == "Essai piano" }.count
                check(piano >= 50 && piano <= 54, "répétition sur un an : \(piano) séances")
                let days = (0...3).filter { d in store.day(Cal.addDays(Cal.today, d)).contains { $0.item.title == "Essai voyage" } }
                check(days == [0, 1, 2], "trois jours entiers : \(days)")
                one.startDate = Cal.addMinutes(Cal.today, 18 * 60)
                one.endDate = Cal.addMinutes(Cal.today, 19 * 60)
                try? self.source.save(one, span: .thisEvent)
                try? self.source.remove(trip, span: .thisEvent)
                after(3) {
                    let moved = store.items.filter { $0.title == "Essai dentiste" }
                    check(moved.count == 1 && moved.first?.start == Cal.addMinutes(Cal.today, 18 * 60), "l'heure changée est suivie")
                    check(!store.items.contains { $0.title == "Essai voyage" }, "le rendez-vous supprimé s'en va")
                    self.rehearseCopy(store, check) { note("FIN    \(store.items.count) rendez-vous dans Rosace") }
                }
            }
        }
    }
    #endif
}

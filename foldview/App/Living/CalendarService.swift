import EventKit
import Foundation

/// Le prochain rendez-vous du calendrier de l'appareil. Lecture seule : rien n'est écrit, rien ne sort de l'appareil.
/// Tout se passe sur le fil principal, sauf la recherche elle-même, faite à part pour ne pas retenir l'affichage.
final class CalendarService {
    struct Next: Equatable {
        var title: String
        var start: Date
        var allDay: Bool
    }

    enum Permission {
        /// Pas encore demandée.
        case unknown
        case granted
        /// Refusée (ou limitée à l'écriture) : il faut passer par Réglages.
        case denied
    }

    /// Appelé quand le prochain rendez-vous ou l'autorisation change.
    var onChange: (() -> Void)?
    private(set) var next: Next?
    private(set) var permission: Permission = .unknown

    /// L'accès au calendrier n'a encore jamais été demandé.
    static var notAsked: Bool { EKEventStore.authorizationStatus(for: .event) == .notDetermined }

    /// Un rendez-vous commencé depuis moins d'un quart d'heure reste affiché : c'est celui où l'on est attendu.
    private static let grace: TimeInterval = 15 * 60

    private var store: EKEventStore?
    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private var running = false
    /// La demande d'accès est affichée : on attend la réponse.
    private var pending = false
    /// Le numéro de la dernière recherche lancée : une réponse plus ancienne est ignorée.
    private var ticket = 0
    private let queue = DispatchQueue(label: "com.padelup.foldview.calendar", qos: .utility)

    /// Met le service en marche. `asking` : on peut demander l'accès au calendrier (l'utilisateur vient d'allumer
    /// l'interrupteur) ; sinon on se contente de ce qui est déjà accordé.
    func start(asking: Bool = true) {
        running = true
        let status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess {
            begin()
        } else if status == .notDetermined {
            guard asking, !pending else { return }
            pending = true
            let asked = EKEventStore()
            store = asked
            asked.requestFullAccessToEvents { [weak self] granted, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pending = false
                    guard self.running else { return }
                    if granted {
                        self.begin()
                    } else {
                        self.set(.denied)
                    }
                }
            }
        } else {
            set(.denied)
        }
    }

    func stop() {
        guard running else { return }
        running = false
        ticket += 1
        timer?.invalidate()
        timer = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func set(_ new: Permission) {
        guard new != permission else { return }
        permission = new
        onChange?()
    }

    private func begin() {
        let events: EKEventStore = store ?? EKEventStore()
        store = events
        set(.granted)
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: events, queue: .main) { [weak self] _ in
                self?.refresh()
            }
        }
        if timer == nil {
            // Relu toutes les cinq minutes : le rendez-vous passé laisse la place au suivant.
            let tick = Timer(timeInterval: 5 * 60, repeats: true) { [weak self] _ in self?.refresh() }
            tick.tolerance = 20
            RunLoop.main.add(tick, forMode: .common)
            timer = tick
        }
        refresh()
    }

    /// Relit le calendrier.
    func refresh() {
        guard running, permission == .granted, let events = store else { return }
        ticket += 1
        let mine: Int = ticket
        let now = Date()
        queue.async { [weak self] in
            let found: Next? = CalendarService.search(events, after: now)
            DispatchQueue.main.async {
                guard let self, self.running, mine == self.ticket else { return }
                if found != self.next {
                    self.next = found
                    self.onChange?()
                }
            }
        }
    }

    /// Le prochain rendez-vous des sept jours qui viennent. On laisse de côté les journées entières déjà commencées,
    /// les rendez-vous annulés et ceux que l'utilisateur a refusés.
    private static func search(_ events: EKEventStore, after now: Date) -> Next? {
        let end: Date = now.addingTimeInterval(7 * 24 * 3600)
        let predicate = events.predicateForEvents(withStart: now, end: end, calendars: nil)
        var best: Next?
        for event in events.events(matching: predicate) {
            guard let start: Date = event.startDate else { continue }
            if event.isAllDay {
                if start <= now { continue }
            } else if start < now.addingTimeInterval(-grace) {
                continue
            }
            if event.status == .canceled { continue }
            if declined(event) { continue }
            if let known = best, known.start <= start { continue }
            let title: String = event.title ?? ""
            best = Next(title: title.isEmpty ? T("Rendez-vous", "Event") : title, start: start, allDay: event.isAllDay)
        }
        return best
    }

    private static func declined(_ event: EKEvent) -> Bool {
        guard let people = event.attendees else { return false }
        for person in people where person.isCurrentUser {
            if person.participantStatus == .declined { return true }
        }
        return false
    }
}

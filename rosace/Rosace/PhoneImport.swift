import Foundation

// Le calendrier de l'iPhone dans Rosace : comment ce qui est lu se range dans le carnet. Rien d'autre que
// Foundation ici, ce fichier se teste aussi sur Linux ; la lecture elle-même est dans PhoneCalendar.swift.
//
// Les règles :
// - Rosace lit les calendriers de l'iPhone et ne les modifie jamais. Ce qu'elle y copie, si on le lui demande, va dans
//   un calendrier à part (PhoneCopy.swift), et n'est pas repris ici.
// - Ce qui change dans le calendrier change dans Rosace ; ce que l'on a ajouté dans Rosace (images, trajet, liste,
//   tags, titre retouché…) reste, tant que le calendrier n'a pas changé la même chose.
// - Un rendez-vous retiré de Rosace n'y revient pas à la lecture suivante.
// - Un rendez-vous supprimé du calendrier disparaît, sauf si on y avait ajouté quelque chose : il reste alors,
//   « à confirmer ».

/// Un rendez-vous tel que le calendrier de l'iPhone le donne. Une répétition en donne un par jour où elle tombe.
struct PhoneEvent: Hashable {
    /// L'identifiant du rendez-vous, suivi du jour pour une répétition (« id|20261228 »).
    var key: String
    var calendar: String
    var title: String
    var start: Date
    var end: Date
    var allDay = false
    var place: Place?
    var note = ""
    var link = ""

    var base: String { String(key.prefix { $0 != "|" }) }
}

/// Un calendrier de l'iPhone, tel qu'il s'affiche dans les réglages.
struct PhoneCalendarInfo: Identifiable, Hashable {
    var id: String
    var title: String
    var account = ""
    /// Rang dans la palette des tags, au plus près de sa couleur.
    var color = 0
    /// Affiché sans que l'on ait rien choisi. Non pour les anniversaires et les calendriers auxquels on s'abonne
    /// (jours fériés, sport) : Rosace a déjà les siens.
    var standard = true
}

enum PhonePalette {
    /// Les teintes des tags (Theme.tagColors), dans le même ordre.
    static let hex = [0x775C86, 0x9C596A, 0x3661E3, 0x3E8C86, 0x5A8F4E, 0xB5852F, 0x5D6B82, 0xC96A4B,
                      0xC2453D, 0xB8508A, 0x2F7FB0, 0x8A6244]

    /// Le tag dont la teinte ressemble le plus à une couleur (composantes de 0 à 1).
    static func nearest(_ r: Double, _ g: Double, _ b: Double) -> Int {
        let mine = hue(r, g, b)
        if mine.saturation < 0.14 { return 6 }
        var best = 0, gap = Double.infinity
        for (index, value) in hex.enumerated() where index != 6 {
            let other = hue(Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
            let turn = abs(mine.degrees - other.degrees)
            let distance = min(turn, 360 - turn)
            if distance < gap { gap = distance; best = index }
        }
        return best
    }

    private static func hue(_ r: Double, _ g: Double, _ b: Double) -> (degrees: Double, saturation: Double) {
        let high = max(r, g, b), low = min(r, g, b), range = high - low
        if high <= 0 || range <= 0 { return (0, 0) }
        var turn: Double
        if high == r { turn = (g - b) / range } else if high == g { turn = 2 + (b - r) / range } else { turn = 4 + (r - g) / range }
        if turn < 0 { turn += 6 }
        return (turn * 60, range / high)
    }
}

extension Item {
    init(phone event: PhoneEvent, tag: UUID?) {
        self.init(kind: .event, title: event.title, start: event.start, end: event.end, allDay: event.allDay, tags: tag.map { [$0] } ?? [])
        place = event.place
        note = event.note
        link = event.link
        phone = PhoneLink(event)
    }

    /// Quelque chose a été ajouté dans Rosace, que le calendrier de l'iPhone ne connaît pas.
    var enriched: Bool {
        guard let phone else { return true }
        return kind != .event || !images.isEmpty || !belongings.isEmpty || travel != nil || note != phone.note || link != phone.link
    }

    /// Reprend ce qui a changé dans le calendrier depuis la dernière lecture, et seulement cela.
    mutating func pull(_ event: PhoneEvent) {
        guard let last = phone else { return }
        if event.title != last.title { title = event.title }
        if event.start != last.start || event.end != last.end || event.allDay != last.allDay {
            start = event.start
            end = event.end
            allDay = event.allDay
        }
        if event.place != last.place { place = event.place }
        if event.note != last.note { note = event.note }
        if event.link != last.link { link = event.link }
        if last.gone { tentative = false }
        phone = PhoneLink(event)
    }
}

extension PhoneLink {
    init(_ e: PhoneEvent) {
        self.init(key: e.key, calendar: e.calendar, title: e.title, start: e.start, end: e.end, allDay: e.allDay,
                  place: e.place, note: e.note, link: e.link, gone: false)
    }
}

extension Store {
    func showsPhone(_ calendar: PhoneCalendarInfo) -> Bool {
        settings.phoneChoices[calendar.id] ?? calendar.standard
    }

    /// Range dans le carnet ce qui vient d'être lu entre `from` et `to`. `calendars` : tous ceux de l'iPhone.
    func mergePhone(_ events: [PhoneEvent], calendars: [PhoneCalendarInfo], from: Date, to: Date) {
        // Aucun calendrier : l'iPhone n'a pas fini de les charger. On ne touche à rien.
        guard settings.phoneOn, !calendars.isEmpty else { return }
        let shown = Set(calendars.filter { showsPhone($0) }.map(\.id))
        let ignored = Set(settings.phoneIgnored)
        var list = items
        var seen = Set<String>()
        // Un rendez-vous partagé entre deux calendriers porte le même identifiant : il n'est affiché qu'une fois.
        let incoming = events.filter { shown.contains($0.calendar) && !ignored.contains($0.key) && seen.insert($0.key).inserted }

        var byKey: [String: Int] = [:]
        for (index, item) in list.enumerated() { if let key = item.phone?.key { byKey[key] = index } }
        // Un rendez-vous simple devenu une répétition (ou l'inverse) change d'identifiant : on le retrouve par son jour.
        var byDay: [String: Int] = [:]
        for (key, index) in byKey where !seen.contains(key) {
            if let link = list[index].phone { byDay[PhoneLink.base(key) + "#" + String(Cal.key(link.start))] = index }
        }
        var matched = Set<Int>()
        var added: [Item] = []
        for event in incoming {
            if let index = byKey[event.key] ?? byDay[event.base + "#" + String(Cal.key(event.start))], !matched.contains(index) {
                matched.insert(index)
                if let link = list[index].phone, link != PhoneLink(event) {
                    list[index].pull(event)
                    list[index].modified = Date()
                }
            } else {
                added.append(Item(phone: event, tag: phoneTag(event.calendar, calendars)))
            }
        }

        var gone = Set<UUID>()
        for index in list.indices where !matched.contains(index) {
            guard let link = list[index].phone else { continue }
            if !shown.contains(link.calendar) {
                if !list[index].enriched { gone.insert(list[index].id) }
            } else if link.start < to, max(link.end, link.start) >= from, !link.gone {
                if list[index].enriched {
                    list[index].phone?.gone = true
                    list[index].tentative = true
                } else {
                    gone.insert(list[index].id)
                }
            }
        }
        if !gone.isEmpty { list.removeAll { gone.contains($0.id) } }
        list += added
        if list != items {
            items = list
            touch()
        }
    }

    /// Le tag d'un calendrier : créé à la première lecture, avec son nom. Supprimé depuis, il n'est pas recréé.
    private func phoneTag(_ calendar: String, _ calendars: [PhoneCalendarInfo]) -> UUID? {
        if let known = settings.phoneTags[calendar] { return tag(known)?.id }
        guard let info = calendars.first(where: { $0.id == calendar }), !info.title.isEmpty else { return nil }
        let tag = addTag(info.title, color: info.color)
        settings.phoneTags[calendar] = tag.id
        return tag.id
    }

    /// N'affiche plus le calendrier de l'iPhone : ses rendez-vous s'en vont, sauf ceux que l'on a complétés.
    func stopPhone() {
        settings.phoneOn = false
        items.removeAll { $0.phone != nil && !$0.enriched }
        let used = Set(items.flatMap(\.tagIDs))
        let mine = Set(settings.phoneTags.values)
        tags.removeAll { mine.contains($0.id) && !used.contains($0.id) }
        settings.phoneTags = settings.phoneTags.filter { used.contains($0.value) }
        touch()
    }

    /// Le carnet repart de zéro : on oublie aussi le lien avec le calendrier de l'iPhone.
    func forgetPhone() {
        settings.phoneOn = false
        settings.phoneCopy = false
        settings.phoneIgnored = []
        settings.phoneTags = [:]
    }
}

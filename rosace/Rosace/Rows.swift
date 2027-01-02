import SwiftUI
import UIKit

// Les lignes des listes : un élément avec son heure, ses tags, son lieu, et à droite ce qui s'ouvre d'un toucher
// (l'itinéraire, le lien, les images).

enum ItemText {
    static func title(_ item: Item) -> String {
        let title = item.title.isEmpty ? L("Sans titre") : item.title
        return item.emoji.isEmpty ? title : item.emoji + " " + title
    }

    /// « 09:30–12:30 », « Toute la journée ».
    static func time(_ occ: Occ) -> String {
        guard let start = occ.startMinutes else { return L("Toute la journée") }
        if let end = occ.endMinutes { return Fmt.time(start) + "–" + Fmt.time(end) }
        return Fmt.time(start)
    }

    static func travel(_ travel: Travel) -> String {
        LF("Départ %@ → arrivée %@", Fmt.looseTime(travel.depart), Fmt.looseTime(travel.arrive))
    }

    static func travelIcon(_ mode: TravelMode) -> String {
        switch mode {
        case .transit: return "tram.fill"
        case .car: return "car.fill"
        case .walk: return "figure.walk"
        case .bike: return "bicycle"
        }
    }

    static func travelName(_ mode: TravelMode) -> String {
        switch mode {
        case .transit: return L("Transports")
        case .car: return L("Voiture")
        case .walk: return L("À pied")
        case .bike: return L("Vélo")
        }
    }

    static func repeatName(_ rule: Repeat) -> String {
        switch rule {
        case .none: return L("Jamais")
        case .daily: return L("Chaque jour")
        case .weekly: return L("Chaque semaine")
        case .biweekly: return L("Une semaine sur deux")
        case .monthly: return L("Chaque mois")
        case .yearly: return L("Chaque année")
        }
    }

    static let reminders: [Int?] = [nil, 0, 10, 30, 60, 24 * 60]

    static func reminderName(_ minutes: Int?) -> String {
        guard let minutes else { return L("Aucun") }
        switch minutes {
        case 0: return L("À l’heure")
        case 10: return L("10 minutes avant")
        case 30: return L("30 minutes avant")
        case 60: return L("1 heure avant")
        default: return L("La veille")
        }
    }

    /// Pour une tâche ou une échéance : « Aujourd’hui », « En retard », « Demain »…
    static func due(_ day: Date, done: Bool) -> (text: String, color: Color)? {
        if done { return nil }
        let gap = Cal.daysBetween(Cal.today, day)
        if gap < 0 { return (L("En retard"), Theme.red) }
        if gap == 0 { return (L("Pour aujourd’hui"), Theme.orange) }
        if gap == 1 { return (L("Pour demain"), Theme.orange) }
        return nil
    }

    /// Les jours restants : « J-4 », « Aujourd’hui ».
    static func countdown(_ day: Date) -> String {
        let gap = Cal.daysBetween(Cal.today, day)
        if gap == 0 { return L("Aujourd’hui") }
        if gap < 0 { return LF("Dépassé de %d j", -gap) }
        return LF("Dans %d j", gap)
    }
}

enum External {
    /// Ouvre l'itinéraire vers le lieu dans Plans.
    static func route(_ item: Item) {
        guard let place = item.place, var parts = URLComponents(string: "https://maps.apple.com/") else { return }
        let flag: String
        switch item.travel?.mode ?? .transit {
        case .transit: flag = "r"
        case .car: flag = "d"
        case .walk, .bike: flag = "w"
        }
        var destination = place.name
        if let lat = place.lat, let lon = place.lon { destination = String(lat) + "," + String(lon) }
        parts.queryItems = [URLQueryItem(name: "daddr", value: destination), URLQueryItem(name: "dirflg", value: flag)]
        if let url = parts.url { UIApplication.shared.open(url) }
    }

    static func link(_ text: String) {
        if let url = address(text) { UIApplication.shared.open(url) }
    }

    /// « sncf.com/billet », « moi@exemple.fr », « tel:0102030405 » : l'adresse à ouvrir.
    static func address(_ text: String) -> URL? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return nil }
        let known = ["mailto:", "tel:", "sms:", "facetime:"].contains { clean.lowercased().hasPrefix($0) }
        if known || clean.contains("://") { return URL(string: clean) }
        if clean.contains("@"), !clean.contains("/"), !clean.contains(" ") { return URL(string: "mailto:" + clean) }
        return URL(string: "https://" + clean)
    }
}

/// Un petit bouton en pastille, à droite d'une ligne : « Itinéraire », « Lien ».
struct ActionPill: View {
    let icon: String
    let text: String
    var color: Color = Theme.purple
    /// L'icône seule, quand le nom ne tient pas.
    var bare = false
    let action: () -> Void

    var body: some View {
        Tap(action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                if !bare { Text(text).font(Theme.font(12, .semibold)).lineLimit(1) }
            }
            .foregroundStyle(color)
            .padding(.horizontal, bare ? 0 : 10)
            .frame(width: bare ? 38 : nil, height: 29)
            .background(Capsule().fill(color.opacity(0.13)))
            .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 1))
        }
        .accessibilityLabel(text)
    }
}

/// Ce qui s'ouvre d'un toucher depuis la liste : itinéraire, lien, images.
struct RowActions: View {
    let item: Item
    @Environment(UI.self) private var ui

    var body: some View {
        HStack(spacing: 8) {
            if item.place != nil || !item.link.isEmpty {
                // Dans une colonne étroite (la journée du grand écran), les icônes seules plutôt que des noms coupés.
                ViewThatFits(in: .horizontal) {
                    pills(bare: false)
                    pills(bare: true)
                }
            }
            if let first = item.images.first {
                Tap({ ui.viewer = Viewer(images: item.images, index: 0) }) {
                    Thumb(name: first, count: item.images.count)
                }
                .accessibilityLabel(L("Voir les images"))
            }
        }
    }

    private func pills(bare: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 5) {
            if item.place != nil {
                ActionPill(icon: ItemText.travelIcon(item.travel?.mode ?? .transit), text: L("Itinéraire"), bare: bare) {
                    External.route(item)
                }
            }
            if !item.link.isEmpty {
                ActionPill(icon: "link", text: L("Lien"), color: Theme.ink2, bare: bare) { External.link(item.link) }
            }
        }
    }
}

struct TravelLine: View {
    let travel: Travel

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: ItemText.travelIcon(travel.mode)).font(.system(size: 12, weight: .semibold))
            ViewThatFits(in: .horizontal) {
                Text(ItemText.travel(travel)).lineLimit(1)
                Text(Fmt.looseTime(travel.depart) + " → " + Fmt.looseTime(travel.arrive)).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityLabel(ItemText.travel(travel))
            }
            .font(Theme.font(13))
        }
        .foregroundStyle(Theme.purple)
    }
}

/// Une ligne de la liste du calendrier.
struct ItemRow: View {
    let occ: Occ
    var showsDay = false
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let item = occ.item
        let tags = store.tags(of: item)
        let tint = store.tint(item) ?? Theme.kindColor(item.kind)
        let active = ui.draft?.id == item.id
        let picked = ui.selection.contains(occ.pick)
        let due = item.kind == .todo || item.kind == .deadline ? ItemText.due(occ.day, done: occ.done) : nil
        let done = occ.done || ui.finishing[occ.id] != nil

        HStack(alignment: .center, spacing: 8) {
            if ui.selecting {
                Tap({ ui.toggleSelection(occ.pick) }) {
                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 21))
                        .foregroundStyle(picked ? Theme.accent : Theme.ink3)
                        .frame(width: 30, height: 40)
                }
            }
            if item.kind == .todo {
                Tap({ ui.toggleDone(occ.id, done: occ.done) { store.setDone(occ, !occ.done) } }) {
                    CheckCircle(done: done, color: item.ownTint ?? Theme.orange).frame(width: 30, height: 40)
                }
                .accessibilityLabel(occ.done ? L("Marquer comme à faire") : L("Marquer comme fait"))
            }
            Tap({ if ui.selecting { ui.toggleSelection(occ.pick) } else { ui.open(item, day: occ.day) } },
                hold: ui.selecting ? nil : { ui.popup = .actions(ItemRef(occ)) }) {
                VStack(alignment: .leading, spacing: 3) {
                    if showsDay {
                        Text(Fmt.day(occ.day)).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.ink3)
                    }
                    if let travel = item.travel, item.kind == .event { TravelLine(travel: travel) }
                    HStack(spacing: 5) {
                        if item.kind == .event && occ.allDay {
                            Image(systemName: "square.3.layers.3d").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                        }
                        if item.kind == .deadline {
                            Image(systemName: "hourglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.orange)
                        }
                        TaskTitle(text: ItemText.title(item), font: Theme.font(16, .bold), done: done)
                    }
                    if !(occ.allDay && item.kind != .event) || !item.amount.isEmpty {
                        Text(occ.allDay && item.kind != .event ? item.amount : ItemText.time(occ))
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.ink2)
                    }
                    if !tags.isEmpty || due != nil || item.tentative || item.repeatRule != .none {
                        HStack(spacing: 5) {
                            if item.tentative { Pill(text: L("Provisoire"), icon: "questionmark.circle", color: Theme.orange, size: 11) }
                            ForEach(tags) { TagPill(tag: $0) }
                            if let due { Pill(text: due.text, color: due.color, size: 11) }
                            if item.repeatRule != .none {
                                Image(systemName: "repeat").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.ink3)
                            }
                        }
                    }
                    if let place = item.place, !place.name.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin").font(.system(size: 10, weight: .semibold))
                            Text(place.name).font(Theme.font(12)).lineLimit(1)
                        }
                        .foregroundStyle(Theme.ink3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, item.kind == .todo ? 0 : 12)
                .overlay(alignment: .leading) {
                    if item.kind != .todo {
                        RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 4).padding(.vertical, 3)
                    }
                }
            }
            RowActions(item: item)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active || picked ? Theme.accentSoft : Color.clear))
        .itemMenu(ItemRef(occ))
        .opacity(done ? 0.6 : 1)
        .animation(.easeOut(duration: 0.3), value: done)
        .transition(.leavingRow)
    }
}

/// Une ligne de la journée, sur l'accueil : l'heure dans une colonne à gauche.
struct TimelineRow: View {
    let occ: Occ
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let item = occ.item
        let tags = store.tags(of: item)
        let active = ui.draft?.id == item.id
        HStack(alignment: .center, spacing: 8) {
            Tap({ ui.open(item, day: occ.day) }, hold: { ui.popup = .actions(ItemRef(occ)) }) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        if let start = occ.startMinutes {
                            Text(Fmt.time(start)).font(Theme.font(13.5, .bold)).foregroundStyle(Theme.ink)
                            if let end = occ.endMinutes {
                                Text("〜" + Fmt.time(end)).font(Theme.font(11.5)).foregroundStyle(Theme.ink3)
                            }
                        } else {
                            Text(L("Journée")).font(Theme.font(12, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .frame(width: 52, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        if let travel = item.travel { TravelLine(travel: travel) }
                        HStack(spacing: 5) {
                            if occ.allDay {
                                Image(systemName: "square.3.layers.3d").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                            }
                            Text(ItemText.title(item))
                                .font(Theme.font(15.5, .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        if !tags.isEmpty || !(item.place?.name ?? "").isEmpty {
                            HStack(spacing: 6) {
                                if let place = item.place, !place.name.isEmpty {
                                    Text(place.name).font(Theme.font(12)).foregroundStyle(Theme.ink2).lineLimit(1)
                                }
                                ForEach(tags) { TagPill(tag: $0) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(item.ownTint ?? Theme.accent).frame(width: 4).padding(.vertical, 2)
                    }
                }
            }
            RowActions(item: item)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active ? Theme.accentSoft : Color.clear))
        .itemMenu(ItemRef(occ))
    }
}

/// Une tâche, avec son rond à cocher.
struct TodoRow: View {
    let item: Item
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        let tags = store.tags(of: item)
        let finished = store.finished(item)
        let when = store.due(item) ?? item.start
        let due = when.flatMap { ItemText.due(Cal.startOfDay($0), done: finished) }
        let done = finished || ui.finishing[item.id.uuidString] != nil
        let active = ui.draft?.id == item.id
        HStack(alignment: .center, spacing: 6) {
            Tap({ ui.toggleDone(item.id.uuidString, done: finished) { store.setDone(item.id, !finished) } }) {
                CheckCircle(done: done, color: item.ownTint ?? Theme.orange).frame(width: 34, height: 40)
            }
            .accessibilityLabel(finished ? L("Marquer comme à faire") : L("Marquer comme fait"))
            Tap({ ui.open(item, day: when.map { Cal.startOfDay($0) }) }, hold: { ui.popup = .actions(ItemRef(item, day: when.map { Cal.startOfDay($0) })) }) {
                VStack(alignment: .leading, spacing: 3) {
                    TaskTitle(text: ItemText.title(item), font: Theme.font(15.5, .semibold), done: done)
                    HStack(spacing: 5) {
                        if let when {
                            Text(item.allDay ? Fmt.shortDate(when) : Fmt.shortDate(when) + " " + Fmt.time(when))
                                .font(Theme.font(12.5))
                                .foregroundStyle(Theme.ink2)
                        }
                        if item.repeatRule != .none {
                            Image(systemName: "repeat").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.ink3)
                        }
                        if let due { Pill(text: due.text, color: due.color, size: 11) }
                        ForEach(tags) { TagPill(tag: $0) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active ? Theme.accentSoft : Color.clear))
        .itemMenu(ItemRef(item, day: when.map { Cal.startOfDay($0) }))
        .opacity(done ? 0.6 : 1)
        .animation(.easeOut(duration: 0.3), value: done)
        .transition(.leavingRow)
    }
}

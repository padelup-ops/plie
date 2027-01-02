import SwiftUI

// Les rendez-vous « toute la journée » (vacances, anniversaires, déplacements…). Dès qu'un jour en a plusieurs, ils
// tiennent sur une seule ligne, que l'on touche pour les voir un par un. Dans Réglages › Calendrier, on peut aussi les
// montrer tous, ou les masquer : ils ne sont alors plus que dans la journée que l'on ouvre.

extension UI {
    /// Les lignes d'une journée. Regroupés et ouverts, les rendez-vous suivent la ligne qui les réunit.
    /// `inside` : la journée elle-même, où ceux que l'on masque ailleurs restent à portée.
    func lines(_ occs: [Occ], day: Date, _ store: Store, inside: Bool = false) -> [DayLine] {
        // Pour choisir des lignes, ou parmi ce qui est masqué, il faut les voir toutes.
        let mode = selecting || status == .hidden ? "all" : store.settings.wholeDays
        let least = mode == "group" ? 2 : (mode == "hide" && inside ? 1 : Int.max)
        let lines = Planner.lines(occs, least: least)
        guard openDays.contains(Cal.key(day)) else { return lines }
        return lines.flatMap { line -> [DayLine] in
            if case .several(let list) = line { return [line] + list.map { .one($0) } }
            return [line]
        }
    }

    func toggleWholeDays(_ day: Date) {
        let key = Cal.key(day)
        if openDays.contains(key) { openDays.remove(key) } else { openDays.insert(key) }
    }
}

/// « 4 toute la journée », leurs titres en dessous, et un chevron.
struct WholeDayRow: View {
    enum Look { case list, week, home }

    let day: Date
    let occs: [Occ]
    var look = Look.list
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let open = ui.openDays.contains(Cal.key(day))
        let active = !open && occs.contains { ui.draft?.id == $0.item.id }
        // Un seul n'est réuni que dans la journée ouverte, quand on les masque ailleurs.
        let count = occs.count == 1 ? L("Toute la journée") : LF("%d toute la journée", occs.count)
        let titles = occs.map { ItemText.title($0.item) }.joined(separator: ", ")
        Tap({
            Haptic.tick()
            withAnimation(calm ? nil : .easeOut(duration: 0.22)) { ui.toggleWholeDays(day) }
        }) {
            HStack(spacing: look == .week ? 7 : 0) {
                if look == .home {
                    Text(L("Journée")).font(Theme.font(12, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 52, alignment: .leading)
                        .padding(.trailing, 10)
                }
                if look == .week { bar.frame(height: 30) }
                VStack(alignment: .leading, spacing: look == .week ? 1 : 3) {
                    HStack(spacing: 5) {
                        if look != .week {
                            Image(systemName: "square.3.layers.3d").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                        }
                        Text(count).font(Theme.font(look == .week ? 14 : 15.5, look == .week ? .semibold : .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                    }
                    if !open {
                        Text(titles).font(Theme.font(look == .week ? 11.5 : 13)).foregroundStyle(Theme.ink2).lineLimit(1)
                    }
                }
                .padding(.leading, look == .week ? 0 : 12)
                .overlay(alignment: .leading) { if look != .week { bar.padding(.vertical, 3) } }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(width: look == .week ? 17 : 24)
            }
            .frame(minHeight: look == .week ? 30 : 40)
            .padding(.vertical, look == .week ? 0 : (look == .home ? 9 : 8))
            .padding(.horizontal, look == .week ? 0 : (look == .home ? 10 : 4))
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active ? Theme.accentSoft : Color.clear))
        }
        .accessibilityLabel(open ? count : count + " : " + titles)
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    /// Le trait de gauche prend les couleurs de ce qu'il réunit.
    private var bar: some View {
        let colors = occs.prefix(5).map { occ in
            store.tags(of: occ.item).first.map { Theme.tagColor($0.color) } ?? Theme.kindColor(occ.item.kind)
        }
        return VStack(spacing: 0) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in Rectangle().fill(color) }
        }
        .frame(width: 4)
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }
}

/// Dans une case du mois où tout ne tient pas : « 4 toute la journée », ou seulement « 4 » quand la case est étroite.
struct WholeDayChip: View {
    let count: Int

    var body: some View {
        HStack(spacing: 2.5) {
            Image(systemName: "square.3.layers.3d").font(.system(size: 7.5, weight: .bold))
            ViewThatFits(in: .horizontal) {
                Text(LF("%d toute la journée", count)).lineLimit(1)
                Text(String(count)).lineLimit(1)
            }
            .font(Theme.font(9, .bold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 12)
        .background(RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(Theme.accent.opacity(0.16)))
        .padding(.horizontal, 1.5)
    }
}

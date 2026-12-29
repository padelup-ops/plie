import SwiftUI

// Choisir un jour, choisir une heure. Dessinés ici plutôt qu'avec le sélecteur d'iOS : sur l'iPhone Duo ouvert, sa
// fenêtre se refermait aussitôt ouverte, et le pointeur du pavé virtuel ne pouvait pas y toucher.

/// Une valeur qui s'ouvre d'un toucher : un jour, une heure.
struct WhenPill: View {
    let text: String
    let label: String
    let open: Bool
    let action: () -> Void

    var body: some View {
        Tap(action) {
            Text(text)
                .font(Theme.font(15, .medium))
                .monospacedDigit()
                .foregroundStyle(open ? Color.white : Theme.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 11)
                .frame(height: 33)
                .background(Capsule().fill(open ? Theme.accent : Theme.accentSoft))
        }
        .accessibilityLabel(label + ", " + text)
    }
}

/// Un mois à la fois : on touche un jour. Les jours d'avant `from` ne se choisissent pas.
struct DayPicker: View {
    let selected: Date?
    let from: Date?
    let pick: (Date) -> Void
    @State private var month: Date

    init(selected: Date?, from: Date? = nil, pick: @escaping (Date) -> Void) {
        self.selected = selected
        self.from = from.map { Cal.startOfDay($0) }
        self.pick = pick
        _month = State(initialValue: Cal.startOfMonth(selected ?? from ?? Cal.today))
    }

    var body: some View {
        let days = Cal.monthGrid(month)
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                arrow("chevron.left.2", L("Année précédente"), -12)
                arrow("chevron.left", L("Mois précédent"), -1)
                Text(Fmt.month(month))
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                arrow("chevron.right", L("Mois suivant"), 1)
                arrow("chevron.right.2", L("Année suivante"), 12)
            }
            HStack(spacing: 0) {
                ForEach(Cal.weekdayOrder, id: \.self) { weekday in
                    Text(Fmt.weekdayLetter(weekday))
                        .font(Theme.font(11.5, .medium))
                        .foregroundStyle(weekday == 1 ? Theme.red : (weekday == 7 ? Theme.blue : Theme.ink3))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 20)
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in cell(days[row * 7 + column]) }
                }
            }
        }
    }

    private func arrow(_ icon: String, _ label: String, _ months: Int) -> some View {
        Tap({
            Haptic.tick()
            month = Cal.addMonths(month, months)
        }) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink2)
                .frame(width: 36, height: 38)
        }
        .accessibilityLabel(label)
    }

    private func cell(_ day: Date) -> some View {
        let chosen = selected.map { Cal.sameDay($0, day) } ?? false
        let isToday = Cal.sameDay(day, Clock.now)
        let inMonth = Cal.sameMonth(day, month)
        let blocked = from.map { day < $0 } ?? false
        let weekday = Cal.weekday(day)
        let color = weekday == 1 || Holidays.name(day) != nil ? Theme.red : (weekday == 7 ? Theme.blue : Theme.ink)
        return Tap({
            if blocked { return }
            Haptic.tick()
            pick(day)
        }) {
            Text(String(Cal.parts(day).d))
                .font(Theme.font(15, chosen || isToday ? .bold : .regular))
                .foregroundStyle(chosen ? Color.white : color.opacity(blocked ? 0.25 : (inMonth ? 1 : 0.4)))
                .frame(width: 34, height: 34)
                .background(Circle().fill(chosen ? Theme.accent : (isToday ? Theme.accentSoft : Color.clear)))
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
        .accessibilityLabel(Fmt.date(day))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// L'heure, puis les minutes de cinq en cinq ; « − » et « + » règlent à la minute.
struct TimePicker: View {
    let minutes: Int
    let pick: (Int) -> Void
    let done: () -> Void

    var body: some View {
        let hour = min(23, minutes / 60), rest = minutes % 60
        VStack(spacing: 5) {
            title(L("Heure"))
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { column in
                        let value = row * 6 + column
                        key(String(value), LF("%d h", value), on: value == hour) { pick(value * 60 + rest) }
                    }
                }
            }
            title(L("Minutes")).padding(.top, 4)
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { column in
                        let value = (row * 6 + column) * 5
                        key(value < 10 ? "0" + String(value) : String(value), LF("%d min", value), on: value == rest) {
                            pick(hour * 60 + value)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                step("minus", L("Une minute plus tôt")) { pick(max(0, minutes - 1)) }
                Text(Fmt.time(minutes)).font(Theme.font(16, .bold)).monospacedDigit().foregroundStyle(Theme.ink).frame(minWidth: 52)
                step("plus", L("Une minute plus tard")) { pick(min(24 * 60 - 1, minutes + 1)) }
                Spacer(minLength: 4)
                Tap(done) {
                    Text(L("OK"))
                        .font(Theme.font(14.5, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 34)
                        .background(Capsule().fill(Theme.accent))
                }
            }
            .padding(.top, 6)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.ink3).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func key(_ text: String, _ label: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Tap({ Haptic.tick(); action() }) {
            Text(text)
                .font(Theme.font(15, on ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(on ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 33)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Theme.accent : Theme.group))
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func step(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Tap({ Haptic.tick(); action() }) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink2)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.group))
        }
        .accessibilityLabel(label)
    }
}

import SwiftUI

// La journée : la semaine en anneaux, puis chaque prise, à cocher.

struct DayView: View {
    @Environment(Store.self) private var store
    @Binding var sheet: Sheet?
    /// Affichée à côté du sachet sur un écran large, ou dans un volet.
    var beside = false
    @State private var day = Day.today
    @State private var inner: Sheet?

    private var doses: [Dose] { store.doses(day) }
    private var short: [Treatment] { store.treatments.filter { ($0.stock ?? .max) <= $0.stockAlert } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(day == Day.today && beside ? L("Aujourd’hui") : Show.weekday(day))
                        .font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                        .contentTransition(.opacity)
                    Spacer()
                    RoundButton(icon: "plus", label: L("Ajouter un traitement"), size: 44) { present(.edit(nil)) }
                    RoundButton(icon: "gearshape", label: L("Réglages"), size: 44) { present(.settings) }
                }
                week.padding(.top, 26)
                VStack(spacing: 0) {
                    ForEach(doses) { d in
                        DoseRow(dose: d) { present(.edit(d.treatment.id)) }
                    }
                }
                .padding(.top, 26)
                if doses.isEmpty {
                    Text(store.treatments.isEmpty ? L("Aucun traitement pour l’instant.") : L("Rien à prendre ce jour-là."))
                        .font(.system(size: 17)).foregroundStyle(Look.grey)
                        .frame(maxWidth: .infinity).padding(.vertical, 50)
                }
                if day == Day.today && !short.isEmpty { running }
                Button { present(.treatments) } label: {
                    HStack {
                        Text(L("Traitements")).font(.system(size: 17, weight: .medium))
                        Spacer()
                        Text("\(store.treatments.count)").font(.system(size: 17)).foregroundStyle(Look.grey)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.7))
                    }
                    .foregroundStyle(Look.ink)
                    .padding(.horizontal, 20).frame(height: 58)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
                }
                .buttonStyle(Press())
                .padding(.top, 28)
            }
            .padding(.horizontal, 24)
            .padding(.top, beside ? 30 : 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .sheet(item: $inner) { Sheets(sheet: $0) }
    }

    private func present(_ s: Sheet) { if beside { sheet = s } else { inner = s } }

    private var week: some View {
        HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { n in
                let d = Day.add(Day.today, n)
                let list = store.doses(d)
                Button {
                    withAnimation(.smooth(duration: 0.25)) { day = d }
                    Feel.press(0.35)
                } label: {
                    VStack(spacing: 9) {
                        DayRing(list, size: 36, line: 3.2)
                            .background { if d == day && n != 0 { Circle().fill(Look.button).padding(-5) } }
                        Text(Show.letter(d)).font(.system(size: 14, weight: d == day ? .bold : .regular))
                            .foregroundStyle(d == day ? Look.ink : Look.grey)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityLabel(Show.weekday(d) + ", " + LF("%d sur %d", list.filter { $0.status == .taken }.count, list.count))
                .accessibilityAddTraits(d == day ? .isSelected : [])
            }
        }
        .padding(.horizontal, -8)
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Bientôt à court")).font(.system(size: 15, weight: .semibold))
            ForEach(short) { t in Text(LF("%@ : il en reste %d", t.name, t.stock ?? 0)).font(.system(size: 15)).foregroundStyle(Look.grey) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Look.hair, lineWidth: 1))
        .padding(.top, 24)
    }
}

struct DoseRow: View {
    @Environment(Store.self) private var store
    var dose: Dose
    var edit: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: edit) {
                HStack(spacing: 14) {
                    PillView(dose.treatment, height: 46).frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(dose.treatment.name).font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
                        Text(Planner.line(dose)).font(.system(size: 15)).foregroundStyle(Look.grey)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            Button(action: toggle) { tick.frame(width: 44, height: 54).contentShape(Rectangle()) }
                .buttonStyle(Press())
                .padding(.trailing, -8)
                .accessibilityLabel((dose.status == .taken ? L("Noter comme non prise") : L("Noter comme prise")) + ", " + dose.treatment.name)
        }
        .frame(height: 68)
        .opacity(dose.status == .skipped ? 0.5 : 1)
        .contextMenu {
            switch dose.status {
            case .pending: Button(L("Sauter cette prise"), systemImage: "forward.end") { store.skip(dose) }
            case .skipped: Button(L("Remettre cette prise"), systemImage: "arrow.uturn.backward") { store.unskip(dose) }
            case .taken: Button(L("Noter comme non prise"), systemImage: "arrow.uturn.backward") { store.untake(dose) }
            }
            Button(L("Modifier"), systemImage: "pencil", action: edit)
        }
    }

    private func toggle() {
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) {
            if dose.status == .taken { store.untake(dose) } else { store.take(dose) }
        }
        if dose.status == .taken { Feel.press(0.5) } else { Feel.success() }
    }

    @ViewBuilder private var tick: some View {
        ZStack {
            if dose.status == .taken {
                Circle().fill(Look.ink)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            } else {
                Circle().strokeBorder(Color(white: 0.42), lineWidth: 1.4)
                if dose.status == .skipped { Image(systemName: "minus").font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.grey) }
            }
        }
        .frame(width: 28, height: 28)
    }
}

/// Ce qui s'ouvre par-dessus.
enum Sheet: Identifiable, Equatable {
    case day, treatments, settings
    case edit(UUID?)
    var id: String {
        switch self {
        case .day: return "jour"
        case .treatments: return "traitements"
        case .settings: return "reglages"
        case .edit(let id): return "fiche" + (id?.uuidString ?? "")
        }
    }
}

struct Sheets: View {
    var sheet: Sheet
    var body: some View {
        Group {
            switch sheet {
            case .day: DayView(sheet: .constant(nil)).presentationCornerRadius(40)
            case .treatments: TreatmentsView()
            case .settings: SettingsView()
            case .edit(let id): EditorView(id: id).interactiveDismissDisabled()
            }
        }
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .light)
    }
}

/// La liste des traitements.
struct TreatmentsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var inner: Sheet?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(store.treatments) { t in
                        Button { inner = .edit(t.id) } label: {
                            HStack(spacing: 14) {
                                PillView(t, height: 46).frame(width: 54, height: 54)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.name).font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
                                    Text(TreatmentsView.summary(t)).font(.system(size: 15)).foregroundStyle(Look.grey)
                                }
                                .lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                if let stock = t.stock {
                                    Text(LF("Reste %d", stock)).font(.system(size: 14)).foregroundStyle(stock <= t.stockAlert ? Color(red: 0.85, green: 0.2, blue: 0.2) : Look.grey)
                                }
                            }
                            .frame(height: 70)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Press())
                    }
                    if store.treatments.isEmpty {
                        Text(L("Aucun traitement pour l’instant.")).font(.system(size: 17)).foregroundStyle(Look.grey).padding(.vertical, 60)
                    }
                    Button(L("Ajouter un traitement")) { inner = .edit(nil) }
                        .buttonStyle(BlackCapsule(height: 56))
                        .padding(.top, 24)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
            .background(Look.paper)
            .navigationTitle(L("Traitements"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Fermer")) { dismiss() } } }
        }
        .tint(Look.ink)
        .sheet(item: $inner) { Sheets(sheet: $0) }
    }

    static func summary(_ t: Treatment) -> String {
        if let end = t.end, end < Day.today { return L("Terminé") }
        let times = t.times.filter { $0.until == nil }.sorted { Day.order($0.minutes) < Day.order($1.minutes) }
        var s = times.count > 3 ? LF("%d fois par jour", times.count) : times.map { Show.time($0.minutes) }.joined(separator: ", ")
        switch t.rhythm.kind {
        case .daily: break
        case .weekdays: s += " · " + weekdays().filter { t.rhythm.weekdays.contains($0) }.map { short($0) }.joined(separator: " ")
        case .interval: s += " · " + LF("Tous les %d jours", t.rhythm.interval)
        }
        if let end = t.end { s += " · " + LF("Jusqu’au %@", Show.date(end)) }
        return s
    }

    /// Les jours dans l'ordre de la région : lundi ou dimanche d'abord.
    static func weekdays() -> [Int] {
        let first = Lang.locale.calendar.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
    static func short(_ weekday: Int) -> String {
        var c = Calendar(identifier: .gregorian)
        c.locale = Lang.locale
        return c.shortStandaloneWeekdaySymbols[weekday - 1].replacingOccurrences(of: ".", with: "")
    }
}

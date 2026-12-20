import Charts
import SwiftUI

/// L'historique complet et les records (Foldly+).
struct HistoryView: View {
    @Environment(ClapetModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var range = 0
    @State private var csvFile: URL?
    /// Les repères du carnet du Duo (bosse dans le pli, fissure…), montrés sous le graphique.
    @State private var marks: [DuoMark] = []

    private let mint = Color.dfAccent

    var body: some View {
        NavigationStack {
            ZStack {
                Color.dfBackground.ignoresSafeArea()
                ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        recentDays.id("recent")
                        lifetimeHours
                        WhyCard(stats: model.stats).id("why")
                        SessionCard(stats: model.stats).id("sessions")
                        chartCard.id("chart")
                        calendarCard.id("calendar")
                        records.id("records")
                        if let csvFile {
                            ShareLink(item: csvFile) {
                                Label { Text("Export as a spreadsheet (CSV)") } icon: { Image(systemName: "square.and.arrow.up") }
                                    .font(.system(.headline, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.dfCard))
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
                .task {
                    // Mode démo : défile jusqu'à une section à un instant donné.
                    guard let target = Demo.scroll else { return }
                    try? await Task.sleep(nanoseconds: UInt64((Demo.delay + target.at) * 1_000_000_000))
                    withAnimation(.easeInOut(duration: 0.9)) { proxy.scrollTo(target.id, anchor: .top) }
                }
                }
            }
            .navigationTitle(Text("History"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
            .onAppear {
                csvFile = writeCSV()
                marks = Demo.seeded ? DuoMarksView.demoMarks(model.stats) : DuoLog.load()
            }
        }
    }

    // MARK: Le graphique

    private var chartCard: some View {
        let data = range == 0 ? model.stats.lastDays(30) : model.stats.lastMonths()
        let total = data.reduce(0) { $0 + $1.closes }
        // Les repères de la période (les trois plus récents sous le graphique, un trait pour chacun dedans).
        let from = data.first?.date ?? Date()
        let noted = marks.filter { $0.date >= from }
        return VStack(alignment: .leading, spacing: 12) {
            Picker(selection: $range) {
                Text("30 days").tag(0)
                Text("12 months").tag(1)
            } label: {
                Text("Period")
            }
            .pickerStyle(.segmented)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(FoldUnit.shown(total))")
                    .font(.system(size: 34, weight: .bold))
                    .monospacedDigit()
                (range == 0 ? Text("folds in 30 days") : Text("folds in 12 months"))
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Chart {
                ForEach(0..<data.count, id: \.self) { i in
                    BarMark(x: .value("Day", data[i].date, unit: range == 0 ? .day : .month),
                            y: .value("Folds", FoldUnit.shown(data[i].closes)))
                        .foregroundStyle(i == data.count - 1 ? mint : mint.opacity(0.45))
                        .cornerRadius(3)
                }
                ForEach(noted) { m in
                    RuleMark(x: .value("Day", m.date, unit: range == 0 ? .day : .month))
                        .foregroundStyle(Color.dfWarning)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: range == 0 ? .day : .month, count: range == 0 ? 7 : 2)) { _ in
                    AxisValueLabel(format: range == 0 ? Date.FormatStyle.dateTime.day().month(.abbreviated) : Date.FormatStyle.dateTime.month(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 180)
            ForEach(noted.prefix(3)) { m in
                HStack(spacing: 8) {
                    Image(systemName: m.kind.symbol)
                        .font(.system(.caption, weight: .bold))
                        .foregroundStyle(Color.dfWarning)
                        .frame(width: 18)
                    Text(m.date, format: .dateTime.day().month(.abbreviated))
                        .font(.system(.caption, weight: .bold))
                    m.kind.title
                        .font(.system(.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.dfCard))
    }

    // MARK: Les derniers jours, en chiffres

    /// Aujourd'hui, hier, avant-hier… : le nombre exact de chaque jour, sans devoir lire le graphique.
    private var recentDays: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let values = days.map { model.stats.day($0).closes }
        let top = max(1, values.max() ?? 1)
        let limit = model.stats.activeLimit
        return VStack(alignment: .leading, spacing: 10) {
            Text("Last 7 days")
                .font(.system(.headline, weight: .bold))
            ForEach(0..<days.count, id: \.self) { i in
                let v = values[i]
                let over = limit > 0 && v > limit
                HStack(spacing: 12) {
                    Group {
                        if i == 0 { Text("Today") }
                        else if i == 1 { Text("Yesterday") }
                        else { Text(days[i], format: .dateTime.weekday(.wide).day().month(.abbreviated)) }
                    }
                    .font(.system(.subheadline, weight: i < 2 ? .semibold : .regular))
                    .frame(width: 130, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Color.dfFill)
                            .overlay(alignment: .leading) {
                                Capsule().fill(over ? Color.dfOver : mint)
                                    .frame(width: max(v == 0 ? 0 : 6, g.size.width * CGFloat(v) / CGFloat(top)))
                            }
                    }
                    .frame(height: 8)
                    Text("\(FoldUnit.shown(v))")
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(over ? Color.dfOver : Color.primary)
                        .frame(minWidth: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.dfCard))
    }

    // MARK: Le calendrier du mois

    private var calendarCard: some View {
        let cal = Calendar.current
        let now = Date()
        let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let count = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        // Décalage du premier jour selon le premier jour de la semaine du pays.
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let values = (0..<count).map { i -> Int in
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { return 0 }
            return model.stats.day(d).closes
        }
        let top = max(1, values.max() ?? 1)
        let today = cal.component(.day, from: now) - 1
        let symbols = Self.weekdaySymbols()
        return VStack(alignment: .leading, spacing: 12) {
            Text(now, format: .dateTime.month(.wide).year())
                .font(.system(.headline, weight: .bold))
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(symbols[i])
                        .font(.system(.caption2, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(0..<(lead + count), id: \.self) { cell in
                    if cell < lead {
                        Color.clear.frame(height: 34)
                    } else {
                        let i = cell - lead
                        let v = values[i]
                        let over = model.stats.activeLimit > 0 && v > model.stats.activeLimit
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(v == 0 ? Color.dfFill : (over ? Color.dfOver : mint).opacity(0.25 + 0.75 * Double(v) / Double(top)))
                            Text("\(i + 1)")
                                .font(.system(.caption, weight: i == today ? .black : .semibold))
                                .foregroundStyle(v > top / 2 ? Color.white : Color.primary.opacity(i > today ? 0.3 : 0.85))
                        }
                        .frame(height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(i == today ? Color.primary.opacity(0.7) : .clear, lineWidth: 1.5))
                    }
                }
            }
            Group {
                if model.stats.goalOn {
                    HStack(spacing: 14) {
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3).fill(mint).frame(width: 12, height: 12)
                            Text("Under the limit")
                        }
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3).fill(Color.dfOver).frame(width: 12, height: 12)
                            Text("Over the limit")
                        }
                    }
                } else {
                    Text("The darker the day, the more folds.")
                }
            }
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.dfCard))
    }

    static func weekdaySymbols() -> [String] {
        let cal = Calendar.current
        let s = cal.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { s[(cal.firstWeekday - 1 + $0) % 7] }
    }

    private var lifetimeHours: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("All time open & closed")
                .font(.system(.headline, weight: .bold))
            LifetimeHoursRow(stats: model.stats)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.dfCard))
    }

    // MARK: Les records

    private var records: some View {
        let s = model.stats
        let busiest = s.bestDay
        let calmest = s.calmestDay()
        let change = s.weekChange()
        let dateStyle = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            if s.goalOn {
                record("flame.fill", mint, "\(s.currentStreak())", Text("Days under the limit in a row"), nil)
                record("crown.fill", .dfWarning, "\(s.longestStreak())", Text("Longest streak"), nil)
            } else {
                let closedDays = s.lastDays(30).map { s.closedTime($0.date) }.filter { $0 > 0 }
                let closedAverage = closedDays.isEmpty ? 0 : closedDays.reduce(0, +) / Double(closedDays.count)
                record("moon.zzz.fill", mint, closedDays.isEmpty ? "–" : TimeFormat.short(closedAverage), Text("Closed per day (30 days)"), nil)
                record("eye.fill", .dfWarning, "\(s.lastDays(30).reduce(0) { $0 + s.peeks($1.date) })", Text("Quick checks (30 days)"), nil)
            }
            record(change.map { $0 <= 0 ? "chart.line.downtrend.xyaxis" : "chart.line.uptrend.xyaxis" } ?? "chart.line.flattrend.xyaxis",
                   change.map { $0 <= 0 || !s.goalOn ? mint : Color.dfOver } ?? .secondary,
                   change.map { $0.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false))) } ?? "–",
                   Text("This week vs last week"), nil)
            record("chart.line.flattrend.xyaxis", .dfAccent, s.dailyAverage().formatted(.number.precision(.fractionLength(0...1))), Text("Average per day"), nil)
            record("arrow.down.circle.fill", mint, "\(FoldUnit.shown(calmest?.closes ?? 0))", Text("Calmest day"), calmest.map { Text($0.date, format: dateStyle) })
            record("chart.bar.fill", .dfOver, "\(FoldUnit.shown(busiest?.closes ?? 0))", Text("Busiest day"), busiest.map { Text($0.date, format: dateStyle) })
            record("clock.fill", .dfWarning, "\(s.recordHour)", Text("Busiest hour"), nil)
            record("calendar.badge.checkmark", .secondary, "\(s.daysCounted)", Text("Days tracked"), nil)
            record("hourglass", mint, ContentView.duration(s.averageOpen(days: 30)), Text("Open per day (30 days)"), nil)
            record("hourglass.bottomhalf.filled", .dfWarning,
                   ContentView.duration(s.lastDays(30).reduce(0) { $0 + s.openTime($1.date) }), Text("Open in 30 days"), nil)
        }
    }

    private func record(_ symbol: String, _ color: Color, _ value: String, _ title: Text, _ detail: Text?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            title
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(.secondary)
            if let detail {
                detail
                    .font(.system(.caption2, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.dfCard))
        .accessibilityElement(children: .combine)
    }

    private func writeCSV() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Foldly.csv")
        do {
            try model.stats.csv().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}

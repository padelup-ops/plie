import SwiftUI
import WidgetKit

// Le dessin des widgets, commun au widget lui-même et à l'aperçu que l'appli en donne.

struct PactEntry: TimelineEntry {
    let date: Date
    let state: PactState?
}

enum WidgetInk {
    static let paper = Color(white: 0.992)
    static let ink = Color.black
    static let grey = Color(white: 0.45)
    static let track = Color(white: 0.90)
}

/// La jauge de l'objectif.
private struct GoalBar: View {
    var progress: Double
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(WidgetInk.track)
                Capsule().fill(WidgetInk.ink).frame(width: max(height, geo.size.width * progress))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct PactWidgetView: View {
    var entry: PactEntry
    var family: WidgetFamily

    var body: some View {
        if let s = entry.state {
            if family != .systemSmall, !s.has(.moreWidgets) {
                locked
            } else {
                faces(s)
            }
        } else {
            empty
        }
    }

    /// Un widget de PouchPact Premium posé sans l'abonnement : il dit pourquoi il est vide.
    private var locked: some View {
        Group {
            if family == .accessoryInline {
                Text("\(Brand.plus) widget")
            } else if family == .accessoryCircular {
                ZStack { AccessoryWidgetBackground(); Image(systemName: "lock.fill").font(.system(size: 18, weight: .semibold)) }
                    .accessibilityLabel("\(Brand.plus) widget, locked")
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Brand.plus).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text("Open the app to unlock this widget.").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func faces(_ s: PactState) -> some View {
        Group {
            switch family {
            case .systemMedium: medium(s)
            case .accessoryCircular: circular(s)
            case .accessoryRectangular: rectangular(s)
            case .accessoryInline: Text("\(PactFormat.money(s.saved(entry.date))) saved · \(percent(s))%")
            default: small(s)
            }
        }
    }

    private func percent(_ s: PactState) -> Int { Int(s.goalProgress(entry.date) * 100) }

    /// « Pouch-free 3 days » ou « 3 of 6 today ».
    private func status(_ s: PactState) -> String {
        if s.planWeek(entry.date) != nil { return "\(s.used(on: entry.date)) of \(s.limit(on: entry.date)) today" }
        return "Pouch-free \(PactFormat.span(s.pouchFreeSeconds(entry.date)))"
    }

    private var empty: some View {
        Group {
            if family == .accessoryInline {
                Text("Start your pact")
            } else if family == .accessoryCircular {
                ZStack { AccessoryWidgetBackground(); Image(systemName: "dollarsign").font(.system(size: 20, weight: .semibold)) }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Brand.name).font(.system(size: 15, weight: .semibold))
                    Text("Open the app to start your pact.").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Écran d'accueil

    private func money(_ s: PactState, size: CGFloat) -> some View {
        Text(PactFormat.money(s.saved(entry.date)))
            .font(.system(size: size, weight: .semibold)).tracking(-size * 0.03).monospacedDigit()
            .foregroundStyle(WidgetInk.ink)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText())
    }

    private func small(_ s: PactState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Saved").font(.system(size: 13, weight: .medium)).foregroundStyle(WidgetInk.grey)
            money(s, size: 32).padding(.top, 1)
            Spacer(minLength: 4)
            GoalBar(progress: s.goalProgress(entry.date))
            Text("\(s.goalName) · \(percent(s))%")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(WidgetInk.ink)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.top, 7)
            Text(status(s)).font(.system(size: 12)).foregroundStyle(WidgetInk.grey).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ s: PactState) -> some View {
        HStack(spacing: 18) {
            small(s)
            VStack(alignment: .leading, spacing: 0) {
                Text("This week").font(.system(size: 13, weight: .medium)).foregroundStyle(WidgetInk.grey)
                week(s).padding(.top, 8)
                Spacer(minLength: 4)
                Text("\(PactFormat.grouped(s.avoided(entry.date))) pouches skipped")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(WidgetInk.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(s.daysOnPlan(entry.date)) days on plan").font(.system(size: 12)).foregroundStyle(WidgetInk.grey).padding(.top, 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// Les sept derniers jours : plein quand le jour a été tenu.
    private func week(_ s: PactState) -> some View {
        let lines = s.history(entry.date, days: 7)
        let cal = Calendar.current
        return HStack(spacing: 5) {
            ForEach(-6...0, id: \.self) { n in
                let day = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: entry.date)) ?? entry.date
                let line = lines.first { cal.isDate($0.day, inSameDayAs: day) }
                ZStack {
                    if let line {
                        if line.onPlan { Circle().fill(WidgetInk.ink) } else { Circle().strokeBorder(WidgetInk.ink, lineWidth: 1.3) }
                    } else {
                        Circle().fill(WidgetInk.track)
                    }
                }
                .frame(width: 15, height: 15)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Écran verrouillé

    private func circular(_ s: PactState) -> some View {
        Gauge(value: s.goalProgress(entry.date)) {
            Image(systemName: "dollarsign")
        } currentValueLabel: {
            Text("\(percent(s))%").font(.system(size: 13, weight: .semibold))
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel("\(percent(s)) percent of your goal")
    }

    private func rectangular(_ s: PactState) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(PactFormat.money(s.saved(entry.date))) saved").font(.system(size: 16, weight: .semibold)).monospacedDigit().lineLimit(1)
            Text("\(s.goalName) · \(percent(s))%").font(.system(size: 13)).lineLimit(1)
            Gauge(value: s.goalProgress(entry.date)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

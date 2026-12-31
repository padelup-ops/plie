// Les complications de l'Apple Watch : le prochain paiement, sur le cadran et dans la pile intelligente.

import SwiftUI
import WidgetKit

struct NextEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
    let day: Int
    let month: Int
}

struct NextProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextEntry { entry(Date(), sample) }

    func getSnapshot(in context: Context, completion: @escaping (NextEntry) -> Void) {
        // En choisissant une complication, on en voit un exemple.
        completion(entry(Date(), context.isPreview ? sample : WidgetData(text: WidgetStore.load())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextEntry>) -> Void) {
        // Une image maintenant, puis une à chaque minuit de la semaine.
        let data = WidgetData(text: WidgetStore.load())
        let calendar = WidgetData.calendar
        var entries = [entry(Date(), data)]
        var midnight = calendar.startOfDay(for: Date())
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: midnight) else { break }
            midnight = next
            entries.append(entry(midnight, data))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(_ date: Date, _ data: WidgetData) -> NextEntry {
        let today = WidgetData.today(date)
        return NextEntry(date: date, data: data, day: today.day, month: today.month)
    }

    private var sample: WidgetData {
        let now = WidgetData.today(Date())
        let words = french
            ? #""left":"Reste à payer","today":"Aujourd’hui","tomorrow":"Demain","in":"dans # jours""#
            : #""left":"Left to pay","today":"Today","tomorrow":"Tomorrow","in":"in # days""#
        let price = french ? "12,99 €" : "$12.99", left = french ? "58,97 €" : "$58.97"
        return WidgetData(text: """
        {"v":1,"pro":true,"until":99999999,"t":{\(words),"zero":"\(left)"},\
        "subs":[{"n":"Spotify","p":"\(price)","s":"spotify","b":"#1ed760","o":"#111113","l":"S"}],\
        "due":[[\(now.day + 3),0,"\(left)","",\(now.month)]]}
        """)
    }
}

struct NextComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextEntry

    var body: some View {
        let view = ComplicationView(data: entry.data, today: entry.day, month: entry.month, family: family)
        Group {
            if family == .accessoryCorner {
                let next = entry.data.state(today: entry.day) == .ready ? entry.data.next(entry.day, count: 1).first : nil
                view.widgetLabel(next.map { "\($0.name) \($0.price)" } ?? "Subflip")
            } else {
                view
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

@main
struct SubflipComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SubflipComplication", provider: NextProvider()) { NextComplicationView(entry: $0) }
            .configurationDisplayName(french ? "Prochain paiement" : "Next payment")
            .description(french ? "Le prochain abonnement à payer, et quand." : "The next subscription to pay, and when.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

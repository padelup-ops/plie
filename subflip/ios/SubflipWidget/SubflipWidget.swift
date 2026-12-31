// Le widget de l'écran d'accueil : ce qui reste à payer ce mois-ci et les prochains paiements.
//
// Il fait partie de Subflip Pro : sans lui, il invite à le débloquer et ouvre l'app sur la feuille d'achat.

import SwiftUI
import WidgetKit

/// Ce que le widget montre à un moment donné : la fiche de l'app, et le jour qu'il est.
struct SubflipEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
    let day: Int
    let month: Int
}

struct SubflipProvider: TimelineProvider {
    func placeholder(in context: Context) -> SubflipEntry {
        Sample.entry
    }

    func getSnapshot(in context: Context, completion: @escaping (SubflipEntry) -> Void) {
        // Dans la galerie des widgets : un exemple, pour montrer à quoi il ressemble.
        completion(context.isPreview ? Sample.entry : entry(at: Date(), data: WidgetData(text: WidgetStore.load())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SubflipEntry>) -> Void) {
        // Une image maintenant, puis une à chaque minuit de la semaine : « demain » devient « aujourd'hui » et le
        // reste à payer baisse sans que l'app soit rouverte. Après quoi le téléphone redemande la suite.
        let data = WidgetData(text: WidgetStore.load())
        let calendar = WidgetData.calendar
        let now = Date()
        var entries = [entry(at: now, data: data)]
        var midnight = calendar.startOfDay(for: now)
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: midnight) else { break }
            midnight = next
            entries.append(entry(at: midnight, data: data))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, data: WidgetData) -> SubflipEntry {
        let today = WidgetData.today(date)
        return SubflipEntry(date: date, data: data, day: today.day, month: today.month)
    }
}

struct SubflipEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: SubflipEntry

    var body: some View {
        SubflipWidgetView(
            data: entry.data,
            today: entry.day,
            month: entry.month,
            shape: family == .systemSmall ? .small : .medium
        )
        .containerBackground(for: .widget) { widgetPaper(scheme) }
        // Verrouillé, le widget ouvre l'app sur la feuille de Subflip Pro ; sinon il ouvre simplement l'app.
        .widgetURL(URL(string: entry.data.state(today: entry.day) == .locked ? "subflip://pro" : "subflip://open"))
    }
}

@main
struct SubflipWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SubflipWidget", provider: SubflipProvider()) { entry in
            SubflipEntryView(entry: entry)
        }
        .configurationDisplayName("Subflip")
        .description(
            french
                ? "Ce qui reste à payer ce mois-ci, et vos prochains paiements."
                : "What’s left to pay this month, and your next payments."
        )
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// L'exemple montré dans la galerie des widgets : les abonnements de la vidéo du concept, le 17 décembre 2026.
enum Sample {
    static var entry: SubflipEntry {
        SubflipEntry(
            date: Date(),
            data: WidgetData(text: french ? fr : en),
            day: WidgetData.epochDay(year: 2026, month: 12, day: 17),
            month: 2026 * 12 + 11
        )
    }

    static let en = ##"{"v":1,"pro":true,"until":99999999,"t":{"left":"Left this month","zero":"$0.00","today":"Today","tomorrow":"Tomorrow","none":"No payments ahead","empty":"Add a subscription in Subflip","stale":"Open Subflip to refresh","lock":"Widgets come with Subflip Pro","unlock":"Unlock"},"subs":[{"n":"Spotify","p":"$12.99","s":"spotify","c":"#121212","f":"#1ed760","l":"S"},{"n":"Figma","p":"$16.00","s":"figma","c":"#1e1e1e","f":"#ffffff","l":"F"},{"n":"Dropbox","p":"$11.99","s":"dropbox","c":"#0061ff","f":"#ffffff","l":"D"},{"n":"Netflix","p":"$17.99","s":"netflix","c":"#000000","f":"#e50914","l":"N"}],"due":[[20805,0,"$58.97","Fri, Dec 18",24323],[20808,1,"$45.98","Mon, Dec 21",24323],[20811,2,"$29.98","Thu, Dec 24",24323],[20815,3,"$17.99","Mon, Dec 28",24323]]}"##

    static let fr = ##"{"v":1,"pro":true,"until":99999999,"t":{"left":"Reste ce mois-ci","zero":"0,00 €","today":"Aujourd’hui","tomorrow":"Demain","none":"Aucun paiement à venir","empty":"Ajoutez un abonnement dans Subflip","stale":"Ouvrez Subflip pour actualiser","lock":"Les widgets font partie de Subflip Pro","unlock":"Débloquer"},"subs":[{"n":"Spotify","p":"12,99 €","s":"spotify","c":"#121212","f":"#1ed760","l":"S"},{"n":"Figma","p":"16,00 €","s":"figma","c":"#1e1e1e","f":"#ffffff","l":"F"},{"n":"Dropbox","p":"11,99 €","s":"dropbox","c":"#0061ff","f":"#ffffff","l":"D"},{"n":"Netflix","p":"17,99 €","s":"netflix","c":"#000000","f":"#e50914","l":"N"}],"due":[[20805,0,"58,97 €","ven. 18 déc.",24323],[20808,1,"45,98 €","lun. 21 déc.",24323],[20811,2,"29,98 €","jeu. 24 déc.",24323],[20815,3,"17,99 €","lun. 28 déc.",24323]]}"##
}

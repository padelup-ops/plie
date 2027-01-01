import SwiftUI
import WidgetKit

// Les widgets : l'argent mis de côté et la jauge de l'objectif, sur l'écran d'accueil et l'écran verrouillé.
// Ils lisent le pacte dans le trousseau partagé avec l'appli ; rien ne quitte l'iPhone.
// Leur dessin est dans Shared/WidgetViews.swift : l'appli montre les mêmes dans son aperçu.

struct PactProvider: TimelineProvider {
    /// Un exemple, pour la galerie des widgets.
    static func sample(_ now: Date) -> PactState {
        var s = PactState()
        s.begin(now.addingTimeInterval(-12.4 * 86_400))
        s.log(1, now.addingTimeInterval(-3.2 * 86_400))
        return s
    }

    private func current() -> PactState? {
        guard let s = PactVault.load(), s.onboarded else { return nil }
        return s
    }

    func placeholder(in context: Context) -> PactEntry { PactEntry(date: .now, state: Self.sample(.now)) }

    func getSnapshot(in context: Context, completion: @escaping (PactEntry) -> Void) {
        completion(PactEntry(date: .now, state: current() ?? (context.isPreview ? Self.sample(.now) : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PactEntry>) -> Void) {
        let state = current(), now = Date()
        // Une image tous les quarts d'heure : l'argent monte même sans ouvrir l'appli.
        let entries = (0..<16).map { PactEntry(date: now.addingTimeInterval(Double($0) * 900), state: state) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Le widget connaît sa taille ; la vue, elle, est commune avec l'aperçu dans l'appli.
private struct Face: View {
    @Environment(\.widgetFamily) private var family
    var entry: PactEntry
    var body: some View { PactWidgetView(entry: entry, family: family) }
}

struct SavingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "savings", provider: PactProvider()) { entry in
            Face(entry: entry)
                .containerBackground(for: .widget) { WidgetInk.paper }
                .environment(\.colorScheme, .light)
        }
        .configurationDisplayName("Savings")
        .description("The money you have put aside and how close you are to your goal.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct PouchPactWidgets: WidgetBundle {
    var body: some Widget {
        SavingsWidget()
    }
}

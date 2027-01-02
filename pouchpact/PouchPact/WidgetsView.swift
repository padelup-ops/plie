import SwiftUI
import WidgetKit

// L'aperçu des widgets dans l'appli : les mêmes vues que sur l'écran d'accueil et l'écran verrouillé, et comment les ajouter.

struct WidgetsView: View {
    @Environment(PactStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var paywall = false

    /// L'aperçu montre les widgets tels qu'ils sont une fois débloqués.
    private var entry: PactEntry {
        var shown = store.state
        shown.plus = true
        return PactEntry(date: Clock.now, state: shown)
    }
    private var open: Bool { store.state.has(.moreWidgets) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Widgets").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text("Keep your savings in sight. They refresh on their own through the day.")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                if !open {
                    GreyRow(title: "\(Brand.name)+", detail: "Wide and Lock Screen widgets") { paywall = true }
                        .padding(.top, 20)
                    Text("The small Home Screen widget is free.")
                        .font(.system(size: 14)).foregroundStyle(Look.grey).padding(.top, 10)
                }
                Text("Home Screen").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey).padding(.top, 26)
                VStack(spacing: 14) {
                    home(.systemSmall, width: 158)
                    home(.systemMedium, width: 326)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Look.button))
                .padding(.top, 10)
                Text("Touch and hold the Home Screen, tap Edit, then Add Widget, and search for \(Brand.name).")
                    .font(.system(size: 14)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                Text("Lock Screen").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey).padding(.top, 26)
                VStack(alignment: .leading, spacing: 16) {
                    PactWidgetView(entry: entry, family: .accessoryInline)
                        .font(.system(size: 15, weight: .medium))
                    HStack(spacing: 16) {
                        PactWidgetView(entry: entry, family: .accessoryRectangular).frame(width: 168, height: 62)
                        PactWidgetView(entry: entry, family: .accessoryCircular).frame(width: 62, height: 62)
                    }
                }
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(white: 0.16)))
                .padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Lock Screen widgets: savings and goal progress")
                Text("Touch and hold the Lock Screen, tap Customize, then tap the area below the clock.")
                    .font(.system(size: 14)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .sheet(isPresented: $paywall) { Sheets(sheet: .plus) }
    }

    private func home(_ family: WidgetFamily, width: CGFloat) -> some View {
        PactWidgetView(entry: entry, family: family)
            .padding(16)
            .frame(width: width, height: 158)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(WidgetInk.paper))
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }
}

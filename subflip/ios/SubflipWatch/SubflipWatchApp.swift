// Subflip sur l'Apple Watch : ce qui reste à payer, le mois sur ses fils, et les prochains paiements.

import SwiftUI

@main
struct SubflipWatchApp: App {
    @StateObject private var link = PhoneLink()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(data: link.data, today: link.today.day, month: link.today.month)
                .onChange(of: phase) { _, now in
                    if now == .active { link.checkDay() }
                }
        }
    }
}

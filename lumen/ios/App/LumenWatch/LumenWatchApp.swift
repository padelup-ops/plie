import SwiftUI

// Lumen Clash sur Apple Watch : le radar du jeu au poignet. Le jeu, lui, tourne sur l'iPhone.
@main
struct LumenWatchApp: App {
    @StateObject private var link = PhoneLink()

    var body: some Scene {
        WindowGroup {
            RadarScreen()
                .environmentObject(link)
        }
    }
}

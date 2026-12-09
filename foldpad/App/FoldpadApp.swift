import SwiftUI

@main
struct FoldpadApp: App {
    @StateObject private var store = ProStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
        }
    }
}

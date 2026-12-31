import SwiftUI

@main
struct TacotApp: App {
    @State private var garage = Garage.shared
    @State private var pass = PassStore.shared

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(garage)
                .environment(pass)
                .tint(Theme.blue)
                .task { pass.start() }
        }
    }
}

/// `-shot <écran>` ouvre un écran précis avec les annonces d'exemple, pour les captures. Sans effet pour l'utilisateur.
enum Launch {
    static let screen: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }()
}

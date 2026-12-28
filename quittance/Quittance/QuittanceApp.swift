import QuittanceData
import QuittanceEngine
import SwiftData
import SwiftUI

@main
struct QuittanceApp: App {
    private let container: ModelContainer

    init() {
        do {
            #if DEBUG
            if let shot = Shot.requested {
                container = try QuittanceStore.container(inMemory: true)
                shot.prepare(container.mainContext)
                return
            }
            #endif
            container = try QuittanceStore.container()
        } catch {
            // Continuer sans stockage ferait perdre des quittances sans le dire.
            fatalError("Le stockage de l'app ne s'ouvre pas : \(error)")
        }
    }

    var body: some Scene {
        WindowGroup { RootView().environment(\.locale, Locale(identifier: "fr_FR")) }
            .modelContainer(container)
    }
}

/// Le jour d'aujourd'hui. Figé pour les captures d'écran.
enum Today {
    static var fixed: Day?
    static var day: Day { fixed ?? Day(Date()) }
}

struct RootView: View {
    @Query(sort: \Home.addedAt) private var homes: [Home]
    @State private var selected: PersistentIdentifier?

    var body: some View {
        ZStack {
            Theme.ground.ignoresSafeArea()
            if let home = homes.first(where: { $0.persistentModelID == selected }) ?? homes.first {
                HomeScreen(home: home, homes: homes) { selected = $0.persistentModelID }
                    .id(home.persistentModelID)
                    .transition(.opacity)
            } else {
                OnboardingScreen().transition(.opacity)
            }
        }
        .animation(.default, value: homes.isEmpty)
        .tint(Theme.accent)
        .fontDesign(.default)
    }
}

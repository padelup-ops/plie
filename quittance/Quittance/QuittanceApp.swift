import QuittanceData
import QuittanceEngine
import SwiftData
import SwiftUI

@main
struct QuittanceApp: App {
    private let container: ModelContainer
    @State private var pro: ProStore

    init() {
        do {
            #if DEBUG
            if let shot = Shot.requested {
                container = try QuittanceStore.container(inMemory: true)
                shot.prepare(container.mainContext)
                _pro = State(initialValue: shot.pro)
                return
            }
            #endif
            container = try QuittanceStore.container()
            let pro = ProStore()
            if !Self.isHostingTests { pro.start() }
            _pro = State(initialValue: pro)
        } catch {
            // Continuer sans stockage ferait perdre des quittances sans le dire.
            fatalError("Le stockage de l’app ne s’ouvre pas : \(error)")
        }
    }

    /// Les essais d'achat ouvrent leur propre boutique : celle de l'app ne doit pas lui répondre à leur place.
    private static var isHostingTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView().environment(\.locale, Locale(identifier: "fr_FR")).environment(pro) }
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
    @Environment(\.modelContext) private var context
    @State private var selected: PersistentIdentifier?
    /// Le logement qu'on supprime : on quitte ses écrans d'abord, on efface ensuite.
    @State private var leaving: PersistentIdentifier?

    var body: some View {
        let shown = homes.filter { $0.persistentModelID != leaving }
        ZStack {
            Theme.ground.ignoresSafeArea()
            if let home = shown.first(where: { $0.persistentModelID == selected }) ?? shown.first {
                HomeScreen(home: home, homes: shown, select: { selected = $0.persistentModelID }, delete: delete)
                    .id(home.persistentModelID)
                    .transition(.opacity)
            } else if homes.isEmpty {
                OnboardingScreen().transition(.opacity)
            }
        }
        .animation(.default, value: homes.isEmpty)
        .tint(Theme.accent)
        #if DEBUG
        .task { await Shot.requested?.report() }
        #endif
    }

    private func delete(_ home: Home) {
        leaving = home.persistentModelID
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            context.delete(home)
            try? context.save()
            leaving = nil
        }
    }
}

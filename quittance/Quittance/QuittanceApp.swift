import QuittanceData
import QuittanceEngine
import SwiftData
import SwiftUI

@main
struct QuittanceApp: App {
    private let container: ModelContainer
    @State private var pro: ProStore
    @State private var reminders: Reminders

    init() {
        do {
            #if DEBUG
            if let shot = Shot.requested {
                container = try QuittanceStore.container(inMemory: true)
                shot.prepare(container.mainContext)
                _pro = State(initialValue: shot.pro)
                let reminders = shot.reminders
                reminders.listen()
                _reminders = State(initialValue: reminders)
                return
            }
            #endif
            container = try QuittanceStore.container()
            let pro = ProStore()
            if !Self.isHostingTests { pro.start() }
            _pro = State(initialValue: pro)
            let reminders = Reminders()
            reminders.listen()
            _reminders = State(initialValue: reminders)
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
        WindowGroup { RootView().environment(\.locale, Locale(identifier: "fr_FR")).environment(pro).environment(reminders) }
            .modelContainer(container)
    }
}

/// Le jour d'aujourd'hui. Figé pour les captures d'écran.
enum Today {
    static var fixed: Day?
    static var day: Day { fixed ?? Day(Date()) }
    /// L'instant présent. Le jour figé des captures commence à minuit.
    static var now: Date { fixed.map { Calendar.current.startOfDay(for: $0.date()) } ?? Date() }
}

struct RootView: View {
    @Query(sort: \Home.addedAt) private var homes: [Home]
    @Environment(\.modelContext) private var context
    @State private var selected: PersistentIdentifier?
    /// Le logement qu'on supprime : on quitte ses écrans d'abord, on efface ensuite.
    @State private var leaving: PersistentIdentifier?
    @State private var today = Today.day
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ProStore.self) private var pro
    @Environment(Reminders.self) private var reminders

    /// Tout ce dont dépendent les rappels programmés : dès que l'un change, on les programme de nouveau.
    private struct Plan: Equatable {
        let reminders: [RentReminder]
        let minutes: Int
        let isRefused: Bool
    }

    var body: some View {
        let shown = homes.filter { $0.persistentModelID != leaving }
        let plan = Plan(
            reminders: reminders.isOn && pro.isPro ? shown.flatMap(\.leases).flatMap { $0.reminders(from: today) } : [],
            minutes: reminders.minutes, isRefused: reminders.isRefused)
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
        .task(id: plan) { await reminders.schedule(plan.reminders) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            today = Today.day
            Task { await reminders.check() }
        }
        .onChange(of: reminders.opened, initial: true) { _, id in
            // Le rappel touché parle peut-être d'un autre logement : HomeScreen choisit ensuite le mois.
            guard let id else { return }
            if let home = shown.first(where: { $0.leases.contains { $0.month(ofReminder: id) != nil } }) {
                selected = home.persistentModelID
            } else {
                reminders.opened = nil
            }
        }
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

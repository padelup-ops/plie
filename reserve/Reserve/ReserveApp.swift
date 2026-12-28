import ReserveEngine
import SwiftData
import SwiftUI

@main
struct ReserveApp: App {
    @State private var preferences: Preferences
    private let container: ModelContainer

    init() {
        #if DEBUG
        if let demo = Demo.fromLaunchArguments() {
            container = demo.container
            _preferences = State(initialValue: demo.preferences)
            return
        }
        #endif
        container = Income.container(inMemory: false)
        _preferences = State(initialValue: Preferences(defaults: .standard))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(preferences)
                .environment(\.locale, Fmt.locale)
        }
        .modelContainer(container)
    }
}

/// L'accueil la première fois, puis l'app. Tient aussi la date du jour, qui change à minuit même si l'app reste ouverte.
struct RootView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Today.current

    var body: some View {
        Group {
            if preferences.isOnboarded {
                MainView()
            } else {
                OnboardingView()
            }
        }
        .environment(\.today, today)
        .tint(Theme.accent)
        .onChange(of: scenePhase) { today = Today.current }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            today = Today.current
        }
    }
}

struct MainView: View {
    enum Tab: Hashable { case home, history, settings }
    @State private var tab = Tab.start

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Accueil", systemImage: "circle.lefthalf.filled") }
                .tag(Tab.home)
            HistoryView()
                .tabItem { Label("Historique", systemImage: "list.bullet") }
                .tag(Tab.history)
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
    }
}

extension MainView.Tab {
    /// L'onglet d'ouverture : l'accueil, sauf pour les captures d'écran.
    static var start: Self {
        switch Demo.screen {
        case "historique", "historique-vide": return .history
        case "reglages", "reglages-mixte": return .settings
        default: return .home
        }
    }
}

/// Le jour courant. Figé pour les captures et les essais.
enum Today {
    static var fixed: Day?
    static var current: Day { fixed ?? Day(Date()) }
}

private struct TodayKey: EnvironmentKey {
    static let defaultValue = Today.current
}

extension EnvironmentValues {
    var today: Day {
        get { self[TodayKey.self] }
        set { self[TodayKey.self] = newValue }
    }
}

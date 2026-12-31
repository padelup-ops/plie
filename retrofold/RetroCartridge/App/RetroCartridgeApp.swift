// RetroCartridgeApp.swift
// RetroCartridge
//
// Main entry point for the RetroFold app.
//
// The app uses a UIKit scene with a SwiftUI root instead of a SwiftUI `App`,
// so the root view controller can pick the supported orientations per
// display (see `ConsoleHostingController`).

import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        GameType.moveBuiltInToggleToShelf()
        GameType.retireGamePak()
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = ConsoleHostingController(rootView: RootView())
        // The console is designed dark; system bars and titles follow suit.
        window.overrideUserInterfaceStyle = .dark
        window.makeKeyAndVisible()
        self.window = window
        // The system's own Light or Dark, read above the window (which is always dark): in Dark the library, the
        // cover and the panels take darker tones of the equipped skin (SkinTheme.dark).
        SystemAppearance.shared.follow(windowScene)
        for context in connectionOptions.urlContexts { SwitchBridge.handle(context.url) }
    }

    /// The Switch app answers with the list of its games (see `SwitchBridge`).
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts { SwitchBridge.handle(context.url) }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        SwitchBridge.refresh()
        if let windowScene = scene as? UIWindowScene { SystemAppearance.shared.read(windowScene) }
    }
}

/// Whether the system is in Dark Mode. The app's window is always dark (the console is designed that way), so
/// SwiftUI's `colorScheme` never changes inside it: this reads the scene's own trait instead, and the menus
/// observe it.
@MainActor @Observable final class SystemAppearance {
    static let shared = SystemAppearance()
    /// « -systemDark YES » / « -systemDark NO »: fixed for a simulator test.
    private let forced: Bool? = UserDefaults.standard.object(forKey: "systemDark") == nil
        ? nil : UserDefaults.standard.bool(forKey: "systemDark")
    private(set) var isDark = false

    func read(_ scene: UIWindowScene) {
        let dark = forced ?? (scene.traitCollection.userInterfaceStyle == .dark)
        if dark != isDark { isDark = dark }
    }

    func follow(_ scene: UIWindowScene) {
        read(scene)
        scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (scene: UIWindowScene, _: UITraitCollection) in
            SystemAppearance.shared.read(scene)
        }
    }
}

/// Hosts the SwiftUI root.
///
/// The outer display honors supported orientations like any iPhone: upright, or
/// sideways either way round. The inner
/// display ignores supported orientations (Apple: "Prepare your app for
/// iPhone Duo"), so there the layout adapts to whatever orientation the
/// system picks and always splits at the fold. See DESIGN.md §4.
final class ConsoleHostingController: UIHostingController<RootView> {
    private var lastDisplay: DuoDisplay?
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        guard let screen = view.window?.windowScene?.screen else { return .all }
        // Outer display: upright like any phone, or sideways either way round (hinge on top or at the bottom).
        if DuoDisplay(size: screen.bounds.size) == .outer { return [.portrait, .landscapeLeft, .landscapeRight] }
        return ShotMode.forcedOrientation ?? .all
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Screenshot mode only: ask for a given orientation of the inner display.
        if let mask = ShotMode.forcedOrientation, let scene = view.window?.windowScene {
            setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                print("shotOrient:", error.localizedDescription)
            }
        }
    }
    
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    /// Simulator tests: what the display keeps for the camera and the bars, in each orientation.
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let i = view.safeAreaInsets
        GamePakLog.write("window: \(Int(view.bounds.width))x\(Int(view.bounds.height)) safe area top \(i.top) left \(i.left) bottom \(i.bottom) right \(i.right)")
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Re-evaluate the orientation mask when the app moves between displays.
        guard let screen = view.window?.windowScene?.screen else { return }
        let display = DuoDisplay(size: screen.bounds.size)
        if display != lastDisplay {
            lastDisplay = display
            setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

/// Owns the application-scoped managers and injects them into the environment.
struct RootView: View {

    // MARK: - Core Managers (Application-Scoped)

    /// Global application state — active game, selected skin, purchase status.
    @State private var appState = AppState()

    /// Posture manager — tracks which iPhone Duo display the app is on.
    @State private var postureManager = PostureManager()

    /// Hinge engine — provides hinge angle data for visual effects ONLY.
    /// NOT used for layout decisions (per Apple HIG).
    @State private var hingeEngine = HingeEngine()

    /// Haptic feedback manager — CoreHaptics for button presses and events.
    @State private var hapticManager = HapticManager()

    /// Audio manager — 8-bit sound effects and retro chimes.
    @State private var audioManager = AudioManager()

    /// Store manager — StoreKit 2 IAP integration.
    @State private var storeManager = StoreManager()

    // MARK: - Body

    var body: some View {
        // The navigation stack only provides the system toolbar: on iPhone Duo
        // its items move into the display's reserved side column.
        NavigationStack {
            AdaptiveConsoleLayout()
        }
            .environment(appState)
            .environment(postureManager)
            .environment(hingeEngine)
            .environment(hapticManager)
            .environment(audioManager)
            .environment(storeManager)
            .onAppear {
                setupOnLaunch()
            }
            // A Game Pak game's cheat codes, from the pause menu's GAME OPTIONS.
            .sheet(isPresented: Binding(get: { appState.cheatsGame != nil }, set: { if !$0 { appState.cheatsGame = nil } })) {
                if let game = appState.cheatsGame { GamePakCheatsView(game: game) }
            }
            // A Switch game's save from Files (another emulator's Data0, System…), from GAME OPTIONS.
            .sheet(isPresented: Binding(get: { appState.saveImportGame != nil }, set: { if !$0 { appState.saveImportGame = nil } })) {
                // The game is taken now: the picker closes itself (which clears saveImportGame) before handing over
                // what was picked.
                let target = appState.saveImportGame
                SaveFilePicker { urls in
                    guard let entry = target, let pak = appState.activeGame as? GamePakGame else { return }
                    appState.saveImportGame = nil
                    appState.pauseMenuPage = .main
                    pak.leaveForSaveImport(entry)
                    let game = RomLibrary.romURL(entry)
                    Task { @MainActor in
                        let message = await Task.detached(priority: .userInitiated) { SwitchSaves.importWhenIdle(urls, game: game) }.value
                        pak.notice = message
                    }
                }
                .ignoresSafeArea()
            }
            // Play the chosen sound pack once it's unlocked
            .onChange(of: storeManager.effectiveSoundPack(appState.soundPack), initial: true) { _, pack in
                audioManager.soundPack = pack
            }
            .onChange(of: appState.isSoundOn) { _, isOn in
                audioManager.areSoundEffectsOn = isOn
            }
    }

    // MARK: - Setup

    /// One-time initialization on app launch.
    private func setupOnLaunch() {
        // Before any sound, so a muted launch skips the startup chime
        audioManager.areSoundEffectsOn = appState.isSoundOn

        // Start haptic engine
        hapticManager.prepareEngine()

        // Chime and click when the hinge swings past 90° while unfolding
        hingeEngine.onUnfoldPast90Degrees = { [audioManager, hapticManager] in
            audioManager.playHingeSnap()
            hapticManager.playHaptic(.hingeClick)
        }

        // Start the hinge angle pipeline (onHingeChange, with a display-posture fallback)
        hingeEngine.startListening(following: postureManager)

        // Load StoreKit products
        Task {
            await storeManager.loadProducts()
        }

        // Play startup chime
        audioManager.playStartupChime()

        // Captures pour l'App Store (« -shot »)
        if let shot = ShotMode.shot { ShotMode.apply(shot, appState: appState) }
    }
}

/// Files, for a save: several files or a whole folder.
struct SaveFilePicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder, .item], asCopy: false)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    @MainActor final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onPick(urls) }
    }
}

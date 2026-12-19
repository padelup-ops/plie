//
// AdaptiveConsoleLayout.swift
// RetroCartridge
//
// Root router between the outer (cover) and inner displays.
//
// - Outer display: locked to the landscape orientation with the hinge on top
//   (see `ConsoleHostingController`); a cartridge carousel.
// - Inner display: follows the system's orientation and splits the console at
//   the fold (see `FullScreenLayout`).
//
// App controls (title, Skins, Screen, Labels, Store, Records) live in the system toolbar, which iPhone
// Duo lays out vertically in the column beside the camera and status bar, or
// as a regular top bar on the inner display in portrait. The toolbar is
// hidden over a running console, an immersive screen without bars
// (DESIGN.md §5–6).
//

import SwiftUI

public struct AdaptiveConsoleLayout: View {
    @Environment(AppState.self) private var appState
    @Environment(PostureManager.self) private var postureManager
    @Environment(HingeEngine.self) private var hingeEngine
    @Environment(AudioManager.self) private var audioManager
    @Environment(HapticManager.self) private var hapticManager
    @Environment(StoreManager.self) private var storeManager

    /// The Game Pak asked for a game file.
    @AppStorage(AppIconChoice.key) private var appIcon = AppIconChoice.yellow.rawValue
    @AppStorage(GameType.shelfViewKey) private var shelfView = GameType.shelfGrid
    @State private var importingROM = false
    @State private var lastImporterClose = Date.distantPast

    private func requestImport() {
        // One picker at a time, and not right after one closed.
        guard !importingROM, Date().timeIntervalSince(lastImporterClose) > 1 else { return }
        // Not on the cover: Files never opens by itself, unfolding only says where to tap.
        if postureManager.isCompactWidth {
            (appState.activeGame as? GamePakGame)?.notice = String(localized: "OPEN YOUR DUO, THEN TAP + TO LOAD GAMES")
            return
        }
        importingROM = true
    }

    public init() {}

    public var body: some View {
        ZStack {
            Color(red: 25/255, green: 28/255, blue: 28/255) // #191C1C
                .ignoresSafeArea()

            if postureManager.isCompactWidth {
                ZStack {
                    ConsoleBackdrop(glowColor: Color(hex: appState.selectedGameType.cartridgeColorHex))
                    if appState.playsOnCover, appState.activeGame != nil {
                        CoverConsole()
                            .transition(.opacity)
                    } else {
                        CoverScreenLayout()
                        LibraryOverlays()
                    }
                }
                .transition(.opacity)
            } else {
                FullScreenLayout()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: postureManager.isCompactWidth)
        // Simulator tests: the outer display's size (see PostureManager).
        // « -emulateCoverUpright YES » with it: the same display held upright (466 × 678).
        .frame(maxWidth: UserDefaults.standard.bool(forKey: "emulateCover")
                   ? (UserDefaults.standard.bool(forKey: "emulateCoverUpright") ? 466 : 678) : .infinity,
               maxHeight: UserDefaults.standard.bool(forKey: "emulateCover")
                   ? (UserDefaults.standard.bool(forKey: "emulateCoverUpright") ? 678 : 466) : .infinity)
        .overlay { GamePakFullScreenHost() }
        .overlay { GamePakLibraryHost() }
        .overlay { PauseMenuOverlay().animation(.easeOut(duration: 0.15), value: appState.isPauseMenuActive) }
        .overlay(alignment: .top) { demoClock }
        // Game Pak: the player picks their own games in Files (files, several at once, a whole folder, or .zip).
        // Only on the inner display: the cover is too small for Files, and presenting there loops.
        .onReceive(NotificationCenter.default.publisher(for: RomLibrary.importRequested)) { _ in
            requestImport()
        }
        .fileImporter(isPresented: $importingROM, allowedContentTypes: RomLibrary.contentTypes, allowsMultipleSelection: true) { result in
            lastImporterClose = Date()
            let pak = appState.activeGame as? GamePakGame
            switch result {
            case .success(let urls):
                // Off the main thread: a Switch game or firmware runs to gigabytes.
                pak?.notice = String(localized: "ADDING…")
                Task { @MainActor in
                    let outcome = await Task.detached(priority: .userInitiated) { () -> RomLibrary.Outcome in
                        let outcome = RomLibrary.importAll(urls)
                        RomLibrary.syncFilesApp()
                        return outcome
                    }.value
                    pak?.notice = outcome.message
                    if let first = outcome.added.first {
                        NotificationCenter.default.post(name: RomLibrary.imported, object: outcome.added.count == 1 ? first.id : nil)
                    } else {
                        pak?.reloadLibrary()
                    }
                }
            case .failure(let error):
                pak?.notice = error.localizedDescription
            }
        }
        .task { await runDemoClock() }
        // Games dropped in RetroFold's Games folder in the Files app join the library; saves changed in Saves go
        // into their games.
        .task { importFromFilesApp() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            importFromFilesApp()
        }
        // The library and cover are the equipped skin's case and the overlays
        // take its colors; a locked skin (e.g. after a refund) gives the
        // default, like the console
        .environment(\.consoleTheme, equippedTheme)
        .environment(\.menuTheme, equippedTheme.menu)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarItems }
        .toolbarVisibility(showsConsole ? .hidden : .automatic, for: .navigationBar)
        .background {
            // Measure the whole display (not the safe area) to tell which one we're on
            Color.clear
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { size in
                    postureManager.updateDisplay(fullScreenSize: size)
                }
                .ignoresSafeArea()
        }
        // Real hinge angle for the CRT curvature and the unfold chime (visuals only)
        .onHingeChange { _, context in
            hingeEngine.updateFromHardware(context.hinge)
        }
        .onChange(of: postureManager.isCompactWidth) { wasCompact, isCompact in
            if wasCompact && !isCompact {
                // Played on the cover: the same game carries on, now on the inner display.
                let fromCover = appState.playsOnCover
                appState.playsOnCover = false
                // Unfolded: the cartridges, with the one picked on the cover selected (never inserted by itself);
                // a game paused there goes if the player picked another cartridge. Files never opens by itself.
                if !fromCover { appState.selectCartridgeOnUnfold() }
            } else if isCompact {
                // Folded: Files closes with the cover
                if importingROM { importingROM = false }
                // Folded with a cartridge in: what was on screen carries on, on the outer display (the game, its
                // menu, or the grid of games). A demo stays paused (its clock only runs unfolded).
                if let game = appState.activeGame, !appState.isEjecting, storeManager.isUnlocked(game.gameType) {
                    appState.playsOnCover = true
                } else {
                    appState.playsOnCover = false
                    appState.pauseActiveGame()
                }
            }
        }
    }

    private func importFromFilesApp() {
        Task { @MainActor in
            let (outcome, deleted) = await Task.detached(priority: .utility) { () -> (RomLibrary.Outcome?, Int) in
                let outcome = RomLibrary.importDropFolder()
                // The Files app shows the games and saves (also after adding some); a game deleted there goes.
                let deleted = RomLibrary.syncFilesApp()
                return (outcome, deleted)
            }.value
            let pak = appState.activeGame as? GamePakGame
            if deleted > 0 {
                pak?.reloadLibrary()
                pak?.notice = deleted == 1 ? String(localized: "1 GAME DELETED IN FILES")
                    : String(localized: "\(deleted) GAMES DELETED IN FILES")
            }
            guard let outcome else { return }
            pak?.notice = outcome.message ?? String(localized: "1 GAME ADDED FROM FILES")
            if let first = outcome.added.first {
                NotificationCenter.default.post(name: RomLibrary.imported, object: outcome.added.count == 1 ? first.id : nil)
            } else {
                pak?.reloadLibrary()
            }
        }
    }

    /// The skin the console shows, which the library and overlays follow.
    private var equippedTheme: SkinTheme {
        SkinManager.theme(for: storeManager.effectiveSkin(appState.selectedSkin))
    }

    /// A running console on the inner display is immersive: no bars.
    // MARK: - Demo

    /// The locked cartridge being played as a demo, if any.
    private var demoGame: GameType? {
        guard let game = appState.activeGame, !storeManager.isUnlocked(game.gameType) else { return nil }
        return game.gameType
    }

    /// How much demo is left, over the running console.
    @ViewBuilder
    private var demoClock: some View {
        if let game = demoGame, !postureManager.isCompactWidth {
            let left = storeManager.demoSecondsLeft(game)
            RetroCapsuleLabel(
                title: String(localized: "DEMO \(left / 60):\(String(format: "%02d", left % 60))"),
                systemImage: "hourglass",
                tint: left <= 30 ? RetroPalette.amber : .white.opacity(0.85)
            )
            .padding(.top, 6)
            .allowsHitTesting(false)
            .accessibilityLabel("Demo, \(left) seconds left today")
        }
    }

    /// Counts demo time while a locked cartridge is being played. When today's 3 minutes are used up, the
    /// cartridge ejects and the store opens on RetroFold Pro.
    private func runDemoClock() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard let game = appState.activeGame, !storeManager.isUnlocked(game.gameType),
                  game.gameState == .playing, !appState.isEjecting, !postureManager.isCompactWidth else { continue }
            storeManager.useDemo(game.gameType, seconds: 1)
            storeManager.now = Date()
            if storeManager.demoSecondsLeft(game.gameType) == 0 {
                game.pause()
                storeManager.demoEnded = game.gameType
                hapticManager.playHaptic(.buttonPress)
                appState.ejectCartridge()
                try? await Task.sleep(for: .seconds(1.2))
                if appState.activeGame != nil { appState.endGame() }
                withAnimation(LibraryOverlays.animation) {
                    appState.openStore(highlighting: ProductIdentifiers.pro)
                }
            }
        }
    }

    /// A running console is immersive on both displays: no bars, no app icon (on the cover, PLAY HERE).
    private var showsConsole: Bool {
        if postureManager.isCompactWidth { return appState.playsOnCover && appState.activeGame != nil }
        return appState.isGameActive
    }

    // MARK: - Toolbar

    /// Symbol + title items, so the system can lay them out vertically in the
    /// side column (text-only or custom-view items would stay horizontal).
    ///
    /// Two groups, as the HIG suggests, with visibility priorities from whole
    /// groups down: customization (Skins, Screen, Labels) stays longest; then Store,
    /// with Records, the least-used, at the bottom so it overflows first.
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        // The app icon in the top-leading corner, where the title used to
        // be: decorative, so no glass capsule and hidden from VoiceOver.
        ToolbarItem(placement: .topBarLeading) {
            Image((AppIconChoice(rawValue: appIcon) ?? .yellow).preview)
                .resizable()
                .interpolation(.high)
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                .accessibilityHidden(true)
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                open(\.isSkinSelectorVisible)
            } label: {
                Label("Skins", systemImage: "paintpalette.fill")
            }
            Button {
                open(\.isScreenSettingsVisible)
            } label: {
                Label("Screen", systemImage: "tv")
            }
            Button {
                open(\.isLabelDesignerVisible)
            } label: {
                Label("Labels", systemImage: "pencil.and.scribble")
            }
        }
        .visibilityPriority(.high)

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                open(\.isStoreVisible)
            } label: {
                Label("Store", systemImage: "bag.fill")
            }
            Button {
                open(\.isRecordsVisible)
            } label: {
                Label("Records", systemImage: "trophy.fill")
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                open(\.isSettingsVisible)
            } label: {
                Label("Settings", systemImage: "gearshape.fill")
            }
            // The open display's cartridges as a grid or as a list (the outer display has its carousel).
            if !postureManager.isCompactWidth {
                Menu {
                    Picker("View", selection: $shelfView) {
                        Label("Grid", systemImage: "square.grid.2x2").tag(GameType.shelfGrid)
                        Label("List", systemImage: "list.bullet").tag(GameType.shelfList)
                    }
                } label: {
                    Label("View", systemImage: "ellipsis")
                }
            }
        }
        .visibilityPriority(.high)
    }

    private func open(_ flag: ReferenceWritableKeyPath<AppState, Bool>) {
        audioManager.playCartridgeClick()
        hapticManager.playHaptic(.buttonPress)
        withAnimation(LibraryOverlays.animation) {
            // Skins, Screen, Labels and Records replace each other; the store stacks on top.
            if flag != \AppState.isStoreVisible {
                appState.isSkinSelectorVisible = false
                appState.isScreenSettingsVisible = false
                appState.isRecordsVisible = false
                appState.isLabelDesignerVisible = false
                appState.isSettingsVisible = false
            } else {
                appState.storeHighlight = nil
            }
            appState[keyPath: flag] = true
        }
    }
}

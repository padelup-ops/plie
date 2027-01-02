// AppState.swift
// RetroCartridge
//
// Global application state managed with @Observable.
// Tracks active game, selected skin, UI preferences and player progress.

import SwiftUI

@Observable
final class AppState {

    /// High scores and achievements, persisted.
    let progress: ProgressStore

    /// The player's own cartridge labels, persisted.
    let labels: LabelStore

    init(progress: ProgressStore = ProgressStore(), labels: LabelStore = LabelStore()) {
        self.progress = progress
        self.labels = labels
    }
    
    // MARK: - Game State
    
    /// The currently selected game type (shown on cover screen carousel).
    var selectedGameType: GameType = GameType.shelf.first ?? .gbPak
    /// The game is played on the Duo's outer display, without unfolding.
    var playsOnCover = false
    
    /// The currently active game instance (nil when on menu/cover screen).
    var activeGame: (any PixelGameProtocol)? = nil

    /// Captures pour l'App Store seulement (« -shot ») : joue la partie toute seule.
    var shotPilot: AttractPilot? = nil
    
    /// Whether a game session is currently in progress.
    var isGameActive: Bool {
        activeGame != nil
    }
    
    // MARK: - Skin & Customization
    
    /// The currently applied console skin. A stored property so `@Observable`
    /// tracks it and every view reading it refreshes; persisted on change.
    var selectedSkin: ConsoleSkinType = AppState.persistedSkin() {
        didSet {
            guard selectedSkin != oldValue else { return }
            UserDefaults.standard.set(selectedSkin.rawValue, forKey: Self.selectedSkinKey)
        }
    }

    private static let selectedSkinKey = "selectedSkin"

    private static func persistedSkin() -> ConsoleSkinType {
        UserDefaults.standard.string(forKey: selectedSkinKey)
            .flatMap(ConsoleSkinType.init(rawValue:)) ?? .classicGrey
    }
    
    // MARK: - Screen

    /// The chosen screen mode and tuning, persisted. What is actually drawn
    /// also depends on purchases: see `StoreManager.effectiveScreenSettings(_:)`.
    var screenSettings: ScreenSettings = AppState.persistedScreenSettings() {
        didSet {
            guard screenSettings != oldValue,
                  let data = try? JSONEncoder().encode(screenSettings) else { return }
            UserDefaults.standard.set(data, forKey: Self.screenSettingsKey)
        }
    }

    private static let screenSettingsKey = "screenSettings"

    private static func persistedScreenSettings() -> ScreenSettings {
        UserDefaults.standard.data(forKey: screenSettingsKey)
            .flatMap { try? JSONDecoder().decode(ScreenSettings.self, from: $0) } ?? .standard
    }

    // MARK: - Palette

    /// The palette games draw with, persisted. Applied to every new game and
    /// to the running one as soon as it changes.
    var paletteChoice: PaletteChoice = AppState.persistedPaletteChoice() {
        didSet {
            guard paletteChoice != oldValue else { return }
            UserDefaults.standard.set(paletteChoice.rawValue, forKey: Self.paletteChoiceKey)
            if let activeGame {
                activeGame.palette = paletteChoice.palette(for: activeGame.gameType)
            }
        }
    }

    private static let paletteChoiceKey = "paletteChoice"

    private static func persistedPaletteChoice() -> PaletteChoice {
        UserDefaults.standard.string(forKey: paletteChoiceKey)
            .flatMap(PaletteChoice.init(rawValue:)) ?? .original
    }

    // MARK: - Sound

    /// The chosen sound pack, persisted. What plays also depends on
    /// purchases: `RootView` hands `AudioManager` the unlocked pack.
    var soundPack: SoundPack = AppState.persistedSoundPack() {
        didSet {
            guard soundPack != oldValue else { return }
            UserDefaults.standard.set(soundPack.rawValue, forKey: Self.soundPackKey)
        }
    }

    private static let soundPackKey = "soundPack"

    /// Whether cartridges play their music, persisted. On by default.
    var isMusicOn: Bool = AppState.persistedMusicOn() {
        didSet {
            guard isMusicOn != oldValue else { return }
            UserDefaults.standard.set(isMusicOn, forKey: Self.musicKey)
        }
    }

    private static let musicKey = "musicOn"

    private static func persistedMusicOn() -> Bool {
        guard UserDefaults.standard.object(forKey: musicKey) != nil else { return true }
        return UserDefaults.standard.bool(forKey: musicKey)
    }

    /// Whether games and the console play sound effects (everything but the
    /// music), persisted. On by default.
    var isSoundOn: Bool = AppState.persistedSoundOn() {
        didSet {
            guard isSoundOn != oldValue else { return }
            UserDefaults.standard.set(isSoundOn, forKey: Self.soundKey)
        }
    }

    private static let soundKey = "soundOn"

    private static func persistedSoundOn() -> Bool {
        guard UserDefaults.standard.object(forKey: soundKey) != nil else { return true }
        return UserDefaults.standard.bool(forKey: soundKey)
    }

    private static func persistedSoundPack() -> SoundPack {
        UserDefaults.standard.string(forKey: soundPackKey)
            .flatMap(SoundPack.init(rawValue:)) ?? .classic
    }

    // MARK: - UI State
    
    /// Whether the store overlay is visible (drawn in-hierarchy by the library,
    /// never as a sheet, so it follows the pinned display orientation).
    var isStoreVisible: Bool = false

    /// The product the store points out, when it was opened by tapping
    /// something locked; nil when opened from the toolbar.
    var storeHighlight: String?

    /// Opens the store over the other overlays, pointing out the product
    /// that unlocks what was tapped. Call inside `withAnimation`.
    func openStore(highlighting productID: String?, overGame: Bool = false) {
        storeHighlight = productID
        storeOverGame = overGame
        isStoreVisible = true
    }

    /// The store was asked from inside a cartridge (a Game Pak option or game of RetroFold Pro): it shows over
    /// the game and its menus, which stay where they are underneath.
    var storeOverGame: Bool = false

    /// Whether the skin picker overlay is visible. The store stacks above it.
    var isSkinSelectorVisible: Bool = false

    /// Whether the screen settings overlay is visible. The store stacks above it.
    var isScreenSettingsVisible: Bool = false

    /// Whether the records overlay is visible. The store stacks above it.
    var isRecordsVisible: Bool = false

    /// Whether the label designer overlay is visible. The store stacks above it.
    var isLabelDesignerVisible: Bool = false
    /// The Settings panel (the app's and each console's settings), from the gear in the toolbar.
    var isSettingsVisible: Bool = false
    /// The picked cartridge plays itself faintly behind the cover's cartridges (off: a still background).
    var previewsCartridge: Bool = UserDefaults.standard.object(forKey: "app.previewsCartridge") as? Bool ?? true {
        didSet { UserDefaults.standard.set(previewsCartridge, forKey: "app.previewsCartridge") }
    }

    // MARK: - Intro

    /// Whether the how-to-play intro is showing, above every other overlay.
    /// It opens by itself until the player has been through it once.
    var isIntroVisible: Bool = !AppState.persistedHasSeenIntro()

    /// Whether the player has finished or closed the intro, persisted.
    var hasSeenIntro: Bool = AppState.persistedHasSeenIntro() {
        didSet {
            guard hasSeenIntro != oldValue else { return }
            UserDefaults.standard.set(hasSeenIntro, forKey: Self.hasSeenIntroKey)
        }
    }

    private static let hasSeenIntroKey = "hasSeenIntro"

    private static func persistedHasSeenIntro() -> Bool {
        UserDefaults.standard.bool(forKey: hasSeenIntroKey)
    }

    /// Opens the intro again, in place of the other overlays. Call inside
    /// `withAnimation`.
    func showIntro() {
        isSkinSelectorVisible = false
        isScreenSettingsVisible = false
        isRecordsVisible = false
        isLabelDesignerVisible = false
        isSettingsVisible = false
        isStoreVisible = false
        isIntroVisible = true
    }

    /// Closes the intro for good. Call inside `withAnimation`.
    func finishIntro() {
        isIntroVisible = false
        hasSeenIntro = true
    }
    
    // MARK: - High Scores (Persisted)
    
    /// The high score for a game type in a mode.
    func highScore(for gameType: GameType, mode: GameMode = .standard) -> Int {
        progress.highScore(for: gameType, mode: mode)
    }
    
    /// Update the high score for a game type in a mode if the new score is higher.
    func updateHighScore(_ score: Int, for gameType: GameType, mode: GameMode = .standard) {
        progress.recordScore(score, for: gameType, mode: mode)
    }
    
    // MARK: - Game Lifecycle
    
    /// Insert a cartridge: create a fresh game of the given type and power on.
    func startGame(type: GameType, mode: GameMode = .standard) {
        selectedGameType = type
        startGame(PixelGameEngine.createGame(type: type, mode: mode))
    }
    
    /// Unfolding inserts the cartridge picked on the cover. A paused round
    /// of that same cartridge stays as it was; if the player picked another
    /// one while folded, the paused round ends (its score still counts) and
    /// the new cartridge goes in. A locked pick leaves the library showing
    /// it on the shelf, and the intro, while open, inserts nothing (its last
    /// page does).
    func selectCartridgeOnUnfold() {
        guard !isIntroVisible else { return }
        showVisibleSelection()
        if let game = activeGame, game.gameType != selectedGameType { endGame() }
    }

    /// A hidden cartridge can't stay picked: the cover shows (and unfolding inserts) the first one on the shelf.
    func showVisibleSelection() {
        let shelf = GameType.shelf
        if !shelf.contains(selectedGameType), let first = shelf.first {
            GamePakLog.write("selection: \(selectedGameType.rawValue) hidden, now \(first.rawValue)")
            selectedGameType = first
        }
    }

    /// Start a new game session with the selected game type.
    func startGame(_ game: any PixelGameProtocol) {
        game.palette = paletteChoice.palette(for: game.gameType)
        activeGame = game
        ejectStart = nil
        pauseMenuSelection = .resume
        pauseMenuPage = .main
        // Library overlays shouldn't reappear when the cartridge is ejected.
        isStoreVisible = false
        isSkinSelectorVisible = false
        isScreenSettingsVisible = false
        isRecordsVisible = false
        isLabelDesignerVisible = false
        isSettingsVisible = false
        // Hidden, not marked as seen: a game only starts under the intro
        // from its own last page, which marks it
        isIntroVisible = false
    }

    /// Bumped when a Game Pak moves between a game and its list of games from the pause menu: the views drawn
    /// over the console (which can't observe the game itself) follow in the same pass.
    var pakRevision = 0

    /// When the eject began: the tube powers off, then `GameCanvasView`
    /// calls `endGame()`. Nil while no eject is in progress.
    private(set) var ejectStart: Date?

    /// Whether the cartridge is being ejected (the tube is powering off).
    var isEjecting: Bool { ejectStart != nil }

    /// Starts ejecting the cartridge: the game freezes while the tube powers off.
    /// - Parameter showingPowerOff: False when the console isn't what the player is looking at (a Game Pak's grid
    ///   of games, a game over the whole display): the cartridges come back at once, with no fade through the
    ///   console underneath.
    func ejectCartridge(showingPowerOff: Bool = true) {
        guard activeGame != nil, ejectStart == nil else { return }
        guard showingPowerOff else {
            var now = Transaction()
            now.disablesAnimations = true
            withTransaction(now) { endGame() }
            return
        }
        ejectStart = Date()
    }
    
    /// End the current game session and return to menu.
    func endGame() {
        playsOnCover = false
        if let game = activeGame {
            updateHighScore(game.score, for: game.gameType, mode: game.mode)
        }
        activeGame = nil
        ejectStart = nil
    }

    /// Switches the active game to its next (or previous) mode and resets it
    /// to the title screen. Only on the title and game-over screens, and only
    /// for games with more than one mode.
    /// - Returns: Whether the mode changed.
    @discardableResult
    func cycleMode(by step: Int) -> Bool {
        guard let game = activeGame, !isEjecting else { return false }
        switch game.gameState {
        case .menu, .gameOver: break
        case .playing, .paused: return false
        }
        let modes = game.gameType.modes
        guard modes.count > 1 else { return false }
        let index = modes.firstIndex(of: game.mode) ?? 0
        game.mode = modes[(index + step % modes.count + modes.count) % modes.count]
        game.reset()
        return true
    }

    // MARK: - Pause Menu

    /// The highlighted row of the in-tube pause menu.
    var pauseMenuSelection: PauseMenuItem = .resume
    /// The pause menu's page: the main one, or the Game Pak's GAME OPTIONS.
    var pauseMenuPage: PauseMenuPage = .main
    /// The Game Pak game whose cheat codes are being edited (nil: the cheats sheet is closed).
    var cheatsGame: RomEntry?
    /// The Switch game whose save is being imported from Files (nil: the picker is closed).
    var saveImportGame: RomEntry?

    /// Whether controller input drives the pause menu instead of the game.
    var isPauseMenuActive: Bool {
        activeGame?.gameState == .paused && !isEjecting
    }
    
    /// Pause the active game (e.g., on fold/background).
    func pauseActiveGame() {
        activeGame?.pause()
    }
}


// MARK: - Captures pour l'App Store

/// Lancé avec « -shot jeu,coque,écran » (ex. « snake,classicgrey,lcd », « library », « store »), l'app se met
/// dans l'état voulu pour une capture : jamais dans l'usage normal, personne ne lance l'app ainsi.
enum ShotMode {
    static var shot: String? { UserDefaults.standard.string(forKey: "shot") }

    /// `-shotOrient portrait` (screenshots only): the inner display's orientation to ask for.
    static var forcedOrientation: UIInterfaceOrientationMask? {
        switch UserDefaults.standard.string(forKey: "shotOrient") {
        case "portrait": return .portrait
        case "portraitUpsideDown": return .portraitUpsideDown
        case "landscapeLeft": return .landscapeLeft
        case "landscapeRight": return .landscapeRight
        default: return nil
        }
    }

    /// « -shotPace 2 » (film only): the game the app plays by itself runs that many times slower, for a recording
    /// that is sped back up (the simulator's recording keeps few pictures a second).
    static let pace: Double = max(1, UserDefaults.standard.double(forKey: "shotPace"))

    /// Tout est débloqué pour les captures, sauf celle de la boutique (qui montre l'achat).
    /// « -shotFree YES » : rien n'est débloqué, pour voir l'app comme quelqu'un qui n'a pas RetroFold Pro.
    static var unlockAll: Bool {
        guard let shot, !UserDefaults.standard.bool(forKey: "shotFree") else { return false }
        return !shot.hasPrefix("store")
    }

    static func apply(_ shot: String, appState: AppState) {
        let parts = shot.split(separator: ",").map(String.init)
        appState.hasSeenIntro = true
        appState.isIntroVisible = false
        if parts.count > 1, let skin = ConsoleSkinType.allCases.first(where: { key($0.rawValue) == key(parts[1]) }) {
            appState.selectedSkin = skin
        }
        if parts.count > 2, let mode = ScreenMode(rawValue: parts[2]) {
            appState.screenSettings = ScreenSettings(mode: mode)
        }
        if parts.first == "store" {
            appState.isStoreVisible = true
            GamePakLog.snap("boutique", after: 6)
            return
        }
        // The Settings and Skins panels (on the outer display in the CI test: nothing cut off).
        if parts.first == "settings" {
            appState.isSettingsVisible = true
            // Essai du choix d'icône (CI) : « -shotIcon coral » pose cette icône et note ce qu'iOS répond.
            if let choice = UserDefaults.standard.string(forKey: "shotIcon").flatMap(AppIconChoice.init(rawValue:)) {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    do {
                        try await UIApplication.shared.setAlternateIconName(choice.iconName)
                        UserDefaults.standard.set(choice.rawValue, forKey: AppIconChoice.key)
                        GamePakLog.write("app icon: \(choice.rawValue) ok, alternate = \(UIApplication.shared.alternateIconName ?? "none")")
                    } catch {
                        GamePakLog.write("app icon: \(choice.rawValue) failed: \(error.localizedDescription)")
                    }
                }
            }
            GamePakLog.snap("reglages", after: 5)
            return
        }
        if parts.first == "skins" {
            appState.isSkinSelectorVisible = true
            GamePakLog.snap("coques", after: 5)
            return
        }
        // The Screen and Labels panels, and the cartridges alone (« -shot cover »), for the outer display's checks.
        if parts.first == "screen" {
            appState.isScreenSettingsVisible = true
            return
        }
        if parts.first == "labels" {
            appState.isLabelDesignerVisible = true
            return
        }
        if parts.first == "cover" { return }
        // Essai de la Game Pak (CI) : « -shot gamepak -gamepakROM chemin » importe le fichier et lance le jeu.
        if parts.first == "gamepak" || parts.first == "switchpak" || parts.first == "3dspak" {
            var pak: GameType = parts.first == "switchpak" ? .switchPak : parts.first == "3dspak" ? .threeDSPak : .gamePak
            // « -gamepakType "Game Boy Pak" »: one console's own cartridge.
            if let named = UserDefaults.standard.string(forKey: "gamepakType").flatMap(GameType.init(rawValue:)) { pak = named }
            appState.selectedGameType = pak
            appState.startGame(type: pak)
            // « -coverPlay YES »: played on the outer display (with « -emulateCover YES » in the simulator), as PLAY HERE
            // does once the app has settled on the outer display (settling there pauses the game and leaves cover play).
            if UserDefaults.standard.bool(forKey: "coverPlay") {
                nonisolated(unsafe) let app = appState
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    MainActor.assumeIsolated {
                        if let game = app.activeGame, game.gameState == .paused { game.resume() }
                        app.playsOnCover = true
                        GamePakLog.write("cover play: \(app.activeGame?.gameType.rawValue ?? "no game")")
                        GamePakLog.snap("couverture-jeu", after: 3)
                    }
                }
                // « -coverToTopLive YES »: 9 s in, OUTER SCREEN is changed as the pause menu does it, the game running.
                if UserDefaults.standard.bool(forKey: "coverToTopLive") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
                        MainActor.assumeIsolated {
                            guard let pak = app.activeGame as? GamePakGame else { return }
                            _ = pak.changeOption(.coverPicture, by: 1, confirm: false)
                            GamePakLog.write("cover to top, live: \(GamePakSettings.coverToTop)")
                        }
                    }
                }
            }
            if let path = UserDefaults.standard.string(forKey: "gamepakROM") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    let outcome = RomLibrary.importAll([URL(fileURLWithPath: path)])
                    GamePakLog.write("import \(path): added \(outcome.added.count) skipped \(outcome.skipped) \(outcome.message ?? "")")
                    if let first = outcome.added.first {
                        // The tests start the game they add; « -gamepakAddOnly YES » adds it as the player does
                        // from Files (it joins the library, selected, and doesn't start).
                        let plays = !UserDefaults.standard.bool(forKey: "gamepakAddOnly")
                        NotificationCenter.default.post(name: RomLibrary.imported, object: first.id, userInfo: ["play": plays])
                        if !plays { GamePakLog.snap("ajout-sans-jouer", after: 2) }
                    }
                }
                // « -compatTest YES » (with « -gamepakAddOnly YES »): a compatibility report sent for the first game, then
                // changed, and the counts read back from the server (the grid then opens the game's reports).
                if UserDefaults.standard.bool(forKey: "compatTest") {
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        guard let entry = (app.activeGame as? GamePakGame)?.games.first else {
                            GamePakLog.write("compat test: no game")
                            return
                        }
                        Task { @MainActor in
                            let compat = GameCompat.shared
                            GamePakLog.write("compat test: device \(GameCompat.device), game \(entry.title), server \(GameCompat.server)")
                            let first = await compat.report(.great, for: entry)
                            let second = await compat.report(.playable, for: entry)
                            await compat.refresh([entry], force: true)
                            GamePakLog.write("compat test: sent \(first) \(second), mine \(compat.myReport(for: entry)?.rawValue ?? "none"), counts \(compat.counts(for: entry) ?? [:]), verdict \(compat.verdict(for: entry).map { "\($0.status.rawValue) \($0.count)" } ?? "none"), names \(compat.deviceNames.count)")
                        }
                    }
                }
                // « -gamepakListView YES » (with « -gamepakAddOnly YES »): the cartridge's games as a list on the console,
                // with the "more" button under its name.
                if UserDefaults.standard.bool(forKey: "gamepakListView") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        GamePakSettings.libraryList = true
                        NotificationCenter.default.post(name: GamePakGame.stateChanged, object: nil)
                    }
                }
                // « -gamepakSaveTest YES » (with « -gamepakAddOnly YES »): Export Save and Import Save on the first game,
                // as from its long-press menu but without the Files screen; and the reading of a keys file's version.
                if UserDefaults.standard.bool(forKey: "gamepakSaveTest") {
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        guard let pak = app.activeGame as? GamePakGame, let entry = RomLibrary.entries().first else {
                            GamePakLog.write("save test: no game")
                            return
                        }
                        GamePakLog.write("save test: no save yet -> \(RomLibrary.exportableSave(of: entry)?.lastPathComponent ?? "nothing")")
                        try? Data(repeating: 0x11, count: 8192).write(to: RomLibrary.batteryURL(entry))
                        let copy = RomLibrary.exportableSave(of: entry)
                        let size = copy.flatMap { try? Data(contentsOf: $0) }?.count ?? -1
                        GamePakLog.write("save test: export -> \(copy?.lastPathComponent ?? "nothing"), \(size) bytes")
                        let other = FileManager.default.temporaryDirectory.appendingPathComponent("other-emulator.sav")
                        try? Data(repeating: 0x22, count: 4096).write(to: other)
                        GamePakSavePicker.testImport(other, for: entry, game: pak)
                        let keys = "master_key_00 = 11\nmaster_key_12 = 0a1b\nmaster_key_13 = 0000\ntitlekek_source = ff"
                        // A save's record in Files survives the app's folders moving (an update of the app).
                        let before = SavesSeen.place("/private/var/mobile/Containers/Data/Application/AAAA-1111/Documents/Saves/Switch/Game (NSP)/0/save.bin")
                        let after = SavesSeen.place("/private/var/mobile/Containers/Data/Application/BBBB-2222/Documents/Saves/Switch/Game (NSP)/0/save.bin")
                        GamePakLog.write("save test: record \(before), same after an update \(before == after)")
                        GamePakLog.write("save test: keys version \(SwitchSystemFiles.keysVersion(in: keys) ?? "none"), newer \(SwitchSystemFiles.keysVersion(in: "master_key_1f = 01") ?? "none"), empty \(SwitchSystemFiles.keysVersion(in: "header_key = 01") ?? "none")")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                        guard let pak = app.activeGame as? GamePakGame, let entry = RomLibrary.entries().first else { return }
                        let now = (try? Data(contentsOf: RomLibrary.batteryURL(entry))) ?? Data()
                        GamePakLog.write("save test: import -> \(now.count) bytes, first \(now.first ?? 0), notice \(pak.notice ?? "none"), state \(pak.gameState)")
                    }
                    // The names in the Files app, and a save deleted there.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8.5) {
                        Task.detached { GamePakLog.write("save test: files " + RomLibrary.filesTest()) }
                    }
                }
                // « -gamepakOptions YES » : au bout de 5 s, sauvegarde dans l'emplacement 1, avance rapide 4x 3 s, un code de
                // triche, puis pause sur la page GAME OPTIONS (photo), et enfin chargement de l'emplacement.
                if UserDefaults.standard.bool(forKey: "gamepakOptions") {
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                        guard let pak = app.activeGame as? GamePakGame, let entry = pak.current else { return }
                        GamePakLog.write("options: save slot 1 -> \(pak.saveSlot())")
                        GamePakCheats.save([GamePakCheat(name: "Test", code: "010138CD")], for: entry.id)
                        _ = pak.changeOption(.speed, by: 1, confirm: false)
                        _ = pak.changeOption(.speed, by: 1, confirm: false)
                        _ = pak.changeOption(.speed, by: 1, confirm: false)
                        GamePakLog.write("options: speed \(pak.speed) cheats \(pak.cheatsSupported) rows \(pak.optionItems.map(\.title))")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        _ = pak.changeOption(.speed, by: 1, confirm: false)
                        pak.pause()
                        app.pauseMenuPage = .main
                        app.pauseMenuSelection = .resume
                        GamePakLog.write("options: paused, menu \(PauseMenu.items(app).map(\.title))")
                        GamePakLog.snap("options-pause")
                    }
                    // Then the SETTINGS page (photo).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 16) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        app.pauseMenuPage = .game
                        app.pauseMenuSelection = PauseMenu.items(app).first ?? .back
                        GamePakLog.write("options: settings \(PauseMenu.sections(app).map { "\($0.title): \($0.items.map(\.title))" }), values \(pak.optionValues.sorted { $0.key.rawValue < $1.key.rawValue }.map(\.value))")
                        GamePakLog.snap("options-menu")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 24) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        GamePakLog.write("options: load slot 1 -> \(pak.loadSlot())")
                        GamePakLog.snap("options-charge")
                    }
                    // Puis retour à la liste : B sur le jeu (demande de confirmation, photo), et A le supprime.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        // As EJECT CARTRIDGE in the pause menu: the grid of games must be there at once (photo 50 ms later).
                        app.pauseMenuSelection = .eject
                        app.pauseMenuPage = .main
                        let outcome = PauseMenu.handle(.buttonAPressed, appState: app, screenModes: [], currentScreen: .crt)
                        GamePakLog.write("all games: \(outcome), state \(pak.gameState)")
                        GamePakLog.snap("options-retour", after: 0.05)
                        pak.handleInput(action: .buttonBPressed)
                        // Letting go of B (an on-screen tap) must keep the question.
                        pak.handleInput(action: .buttonBReleased)
                        GamePakLog.write("delete: asking for \(pak.pendingDelete?.title ?? "nothing") at row \(pak.selection)")
                        GamePakLog.snap("options-supprimer")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 38) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        pak.handleInput(action: .buttonAPressed)
                        GamePakLog.write("delete: games left \(RomLibrary.entries().count), notice \(pak.notice ?? "none")")
                        GamePakLog.snap("options-supprime")
                    }
                }
                // « -gamepakFree YES » (with « -shotFree YES »: without RetroFold Pro): the game plays without limit;
                // at 6 s its pause menu (SAVE and LOAD work in slot 1; the arrows ask for Pro), then the SETTINGS page,
                // where the rows of RetroFold Pro say so (photo), then A on REWIND: the store, over the game (photo).
                // « -gamepakFree store » stops before the store opens, to try each row first.
                if let free = UserDefaults.standard.string(forKey: "gamepakFree") {
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        // Held as from a controller's sticks: neither does anything without Pro.
                        pak.holdFastForward(true)
                        pak.holdRewinding(true)
                        GamePakLog.write("free: pro \(ProAccess.owned), game \(pak.current?.title ?? "none"), state \(pak.gameState), speed \(pak.speed), rewind \(pak.canRewind), save 1 \(pak.saveSlot())")
                        pak.holdFastForward(false)
                        pak.holdRewinding(false)
                        pak.pause()
                        app.pauseMenuPage = .game
                        app.pauseMenuSelection = .rewind
                        GamePakLog.write("free: values \(pak.optionValues.filter { [.speed, .rewind, .cheats, .saveState].contains($0.key) }.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.title)=\($0.value)" })")
                        GamePakLog.snap("libre-reglages")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
                        guard free != "store" else { return }
                        let outcome = PauseMenu.handle(.buttonAPressed, appState: app, screenModes: [], currentScreen: .crt)
                        GamePakLog.write("free: A on \(app.pauseMenuSelection.title) -> \(outcome)")
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 11) {
                        guard let pak = app.activeGame as? GamePakGame else { return }
                        GamePakLog.write("free: store \(app.isStoreVisible) over game \(app.storeOverGame), rewind \(GamePakSettings.rewind), state \(pak.gameState)")
                        GamePakLog.snap("libre-boutique")
                    }
                }
                // « -gamepakCover image » : au bout de 5 s, l'image devient la jaquette du premier jeu de la liste.
                if let picture = UserDefaults.standard.string(forKey: "gamepakCover") {
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                        MainActor.assumeIsolated {
                            guard let entry = RomLibrary.entries().first else {
                                GamePakLog.write("cover: no game")
                                return
                            }
                            guard let pak = app.activeGame as? GamePakGame else { return }
                            // As if picked in Files: the grid must redraw by itself (no notice to nudge it).
                            GamePakCoverPicker.testPick(URL(fileURLWithPath: picture), for: entry, game: pak)
                            GamePakLog.write("cover: \(entry.title) -> version \(pak.coverVersion), file \(FileManager.default.fileExists(atPath: GamePakCovers.url(entry).path))")
                        }
                    }
                }
                // « -switchSaveImport dossier » : au bout de 6 s, la sauvegarde du dossier remplace celle de « Test Game ».
                if let saves = UserDefaults.standard.string(forKey: "switchSaveImport") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                        guard let entry = RomLibrary.entries().first(where: { $0.title == "Test Game" }) else {
                            GamePakLog.write("save import: no Test Game")
                            return
                        }
                        let game = RomLibrary.romURL(entry)
                        Task.detached {
                            let message = SwitchSaves.importWhenIdle([URL(fileURLWithPath: saves)], game: game)
                            GamePakLog.write("save import: program \(SwitchAddOns.programId(game).map { String($0, radix: 16) } ?? "none") -> \(message)")
                        }
                    }
                }
                // Avec « -switchSaveImport » aussi, au bout de 9 s : le journal d'un jeu Switch inventé (il démarre,
                // tourne, s'arrête) ; l'essai lit ensuite le dossier « Switch Logs ».
                if UserDefaults.standard.string(forKey: "switchSaveImport") != nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
                        SwitchLog.begin(title: "Test: Game/1", file: "0123abcd.xci")
                        SwitchLog.running(pictures: 40, instructions: 1_000_000_000, busy: 2_000_000_000)
                        // Une seconde après : une ligne dans le journal du moteur, puis les compteurs du processeur
                        // (500 millions d'instructions de plus), que le journal du jeu doit reprendre.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            try? "00:00:01 |W| test engine warning (x3)\n".write(to: SwitchLog.engineLog, atomically: true, encoding: .utf8)
                            SwitchLog.running(pictures: 42, instructions: 1_500_000_000, busy: 2_800_000_000)
                            SwitchLog.end(result: -1, message: "[32-bit game] test stop")
                        }
                    }
                }
                // « -gamepakNext chemin » : au bout de 10 s, retour à la bibliothèque (le cœur se ferme et l'état
                // s'enregistre), puis un autre jeu démarre.
                if let next = UserDefaults.standard.string(forKey: "gamepakNext") {
                    // Essai seulement : le bloc repasse sur le fil principal, d'où vient l'état de l'app.
                    nonisolated(unsafe) let app = appState
                    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                        (app.activeGame as? GamePakGame)?.returnToLibrary()
                        GamePakLog.write("back to the library")
                        let outcome = RomLibrary.importAll([URL(fileURLWithPath: next)])
                        if let first = outcome.added.first {
                            NotificationCenter.default.post(name: RomLibrary.imported, object: first.id, userInfo: ["play": true])
                        }
                    }
                }
            }
            return
        }
        guard let first = parts.first, let game = GameType.allCases.first(where: { key($0.rawValue) == key(first) }) else { return }
        let pilot = AttractPilot(type: game)
        appState.shotPilot = pilot
        appState.selectedGameType = game
        appState.startGame(pilot.game)
    }

    private static func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter } }
}

//
// PauseMenu.swift
// RetroCartridge
//
// The pause menu: continue, save, load, back to the games, settings, eject. Drawn over the whole display
// to be touched (PauseMenuOverlay); a controller or the console's own buttons drive the same rows (D-Pad
// moves and changes, A selects, B goes back), so games stay unaware of it.
//

import SwiftUI

// MARK: - Items

/// The pause menu's pages: every cartridge has the main one; a Game Pak game adds GAME OPTIONS.
enum PauseMenuPage: Sendable {
    case main
    case game
}

/// A titled group of rows on the settings page.
struct PauseMenuSection: Sendable {
    let title: String
    let items: [PauseMenuItem]
}

/// A row of the pause menu.
enum PauseMenuItem: Int, CaseIterable, Sendable {
    case resume
    case screen
    case palette
    case music
    case sound
    case eject
    // The Game Pak's rows (SETTINGS opens the second page).
    case gameOptions
    case saveState
    case loadState
    case layout
    case speed
    case rewind
    case scale
    case size
    case screens
    case smooth
    case pad
    case opacity
    case slide
    case gyro
    case gameSound
    case fps
    case buttons
    case touchWithPad
    case cheats
    case importSave
    case vsync
    case resolution
    case cpuClock
    case graphics3DS
    case stickLayout
    case coverPicture
    case back
    // Switch: which controller each player holds.
    case player1
    case player2
    case player3
    case player4

    static let players: [PauseMenuItem] = [.player1, .player2, .player3, .player4]

    var title: String {
        switch self {
        case .resume: return String(localized: "CONTINUE", comment: "Pause menu: back to the game")
        case .saveState: return String(localized: "SAVE", comment: "Pause menu: save the game now, in the chosen slot")
        case .loadState: return String(localized: "LOAD", comment: "Pause menu: go back to the save in the chosen slot")
        case .gameOptions: return String(localized: "SETTINGS", comment: "Pause menu: opens the settings page")
        case .eject: return String(localized: "EJECT CARTRIDGE", comment: "Pause menu: out of the game (a Game Pak goes back to its games, the other cartridges to the shelf)")
        case .back: return String(localized: "BACK", comment: "Pause menu row")
        case .layout: return String(localized: "LAYOUT", comment: "Settings: console look or full screen")
        case .screen: return String(localized: "SCREEN STYLE", comment: "Settings: CRT, LCD… look of the screen")
        case .palette: return String(localized: "PALETTE", comment: "Settings row")
        case .scale: return String(localized: "PICTURE", comment: "Settings: how the picture is scaled")
        case .size: return String(localized: "SIZE", comment: "Settings: how large the picture is")
        case .smooth: return String(localized: "PIXELS", comment: "Settings: sharp or smooth pixels")
        case .screens: return String(localized: "DS SCREENS", comment: "Settings: how the DS screens share the display")
        case .pad: return String(localized: "BUTTONS", comment: "Settings: on-screen buttons over the game or beside it")
        case .opacity: return String(localized: "BUTTON OPACITY", comment: "Settings: how see-through the on-screen buttons are")
        case .slide: return String(localized: "SLIDE BETWEEN BUTTONS", comment: "Settings: a finger slid from an on-screen button onto another presses that one")
        case .gyro: return String(localized: "GYRO", comment: "Settings: the device's motion drives a Switch game's motion controls")
        case .buttons: return String(localized: "PHYSICAL CONTROLLER TYPE", comment: "Settings: Nintendo, Xbox or PlayStation controller")
        case .touchWithPad: return String(localized: "ON-SCREEN CONTROLS", comment: "Settings: the on-screen buttons stay while a controller is connected")
        case .cheats: return String(localized: "CHEATS", comment: "Settings row")
        case .gameSound: return String(localized: "GAME SOUND", comment: "Settings: the game's own sound")
        case .sound: return String(localized: "SOUND EFFECTS", comment: "Settings: the app's clicks and chimes")
        case .music: return String(localized: "MUSIC", comment: "Settings row")
        case .speed: return String(localized: "FAST FORWARD", comment: "Settings row")
        case .rewind: return String(localized: "REWIND", comment: "Settings row")
        case .fps: return String(localized: "SHOW FPS", comment: "Settings: frames per second on screen")
        case .importSave: return String(localized: "IMPORT SAVE", comment: "Settings: a Switch save from Files")
        case .vsync: return String(localized: "VSYNC", comment: "Settings: Switch game held to 60 Hz or not")
        case .resolution: return String(localized: "RESOLUTION", comment: "Settings: Switch rendering resolution")
        case .cpuClock: return String(localized: "3DS CPU SPEED", comment: "Settings: emulated 3DS processor speed")
        case .graphics3DS: return String(localized: "3DS GRAPHICS", comment: "Settings: 3DS drawn by the graphics chip (fast) or in software")
        case .stickLayout: return String(localized: "STICK & D-PAD", comment: "Settings: Switch on-screen left stick above or below the D-Pad")
        case .coverPicture: return String(localized: "OUTER SCREEN", comment: "Settings: where a Switch game's picture sits on the Duo's outer display")
        case .player1: return SwitchPlayers.title(0)
        case .player2: return SwitchPlayers.title(1)
        case .player3: return SwitchPlayers.title(2)
        case .player4: return SwitchPlayers.title(3)
        }
    }

    /// The symbol beside the row in the touch menu.
    var symbol: String {
        switch self {
        case .resume: return "play.fill"
        case .saveState: return "square.and.arrow.down.fill"
        case .loadState: return "clock.arrow.circlepath"
        case .gameOptions: return "gearshape.fill"
        case .eject: return "eject.fill"
        case .back: return "chevron.left"
        default: return "circle"
        }
    }
}

// MARK: - Input

enum PauseMenu {

    /// What pressing a button in the pause menu did, for feedback.
    enum Outcome {
        case moved
        case changed
        case confirmed
        case ignored
    }

    /// Screen modes the player can switch between from the menu.
    @MainActor
    static func availableScreenModes(store: StoreManager) -> [ScreenMode] {
        ScreenMode.allCases.filter { store.isUnlocked($0) }
    }

    /// The Game Pak game being played, if that's what is paused.
    private static func pakGame(_ appState: AppState) -> GamePakGame? {
        (appState.activeGame as? GamePakGame).flatMap { $0.current == nil ? nil : $0 }
    }

    /// The settings page, in sections: what each one is called and its rows.
    static func sections(_ appState: AppState) -> [PauseMenuSection] {
        if let pak = pakGame(appState) { return pak.optionSections }
        return [
            PauseMenuSection(title: String(localized: "DISPLAY", comment: "Settings section"), items: [.screen, .palette]),
            PauseMenuSection(title: String(localized: "SOUND", comment: "Settings section"), items: [.music, .sound]),
        ]
    }

    /// The rows on screen now, in order: the main page, or the settings page.
    static func items(_ appState: AppState) -> [PauseMenuItem] {
        if appState.pauseMenuPage == .game { return sections(appState).flatMap(\.items) + [.back] }
        guard let pak = pakGame(appState) else { return [.resume, .gameOptions, .eject] }
        return [.resume] + (pak.canSnapshot ? [.saveState, .loadState] : []) + [.gameOptions, .eject]
    }

    /// Applies a press to the pause menu: from a controller, the console's buttons or a touch on the menu.
    /// - Parameters:
    ///   - screenModes: The modes the player may switch between.
    ///   - currentScreen: The mode being drawn now.
    @discardableResult
    static func handle(
        _ action: GameInputAction,
        appState: AppState,
        screenModes: [ScreenMode],
        currentScreen: ScreenMode
    ) -> Outcome {
        // The store is over the menu (something of RetroFold Pro was asked): the menu waits.
        if appState.isStoreVisible && appState.storeOverGame { return .ignored }
        let items = Self.items(appState)
        let selection = items.contains(appState.pauseMenuSelection) ? appState.pauseMenuSelection : items[0]
        let pak = pakGame(appState)

        if case .dpadUpPressed = action {
            let current = items.firstIndex(of: selection) ?? 0
            appState.pauseMenuSelection = items[(current - 1 + items.count) % items.count]
            return .moved
        }
        if case .dpadDownPressed = action {
            let current = items.firstIndex(of: selection) ?? 0
            appState.pauseMenuSelection = items[(current + 1) % items.count]
            return .moved
        }

        // The settings page: B or BACK return to the main page.
        if appState.pauseMenuPage == .game {
            switch action {
            case .buttonBPressed:
                appState.pauseMenuPage = .main
                appState.pauseMenuSelection = .gameOptions
                return .moved
            case .buttonAPressed where selection == .back:
                appState.pauseMenuPage = .main
                appState.pauseMenuSelection = .gameOptions
                return .confirmed
            case .buttonAPressed where selection == .cheats:
                // Cheats come with RetroFold Pro: without it, the store opens over the game.
                guard ProAccess.check() else { return .confirmed }
                appState.cheatsGame = pak?.current
                return .confirmed
            case .buttonAPressed where selection == .importSave:
                appState.saveImportGame = pak?.current
                return .confirmed
            case .buttonAPressed, .dpadLeftPressed, .dpadRightPressed:
                let step = action == .dpadLeftPressed ? -1 : 1
                switch selection {
                case .screen:
                    return cycleScreen(by: step, appState: appState, modes: screenModes, current: currentScreen)
                case .palette:
                    return cyclePalette(by: step, appState: appState)
                case .music:
                    appState.isMusicOn.toggle()
                    return .changed
                case .sound:
                    appState.isSoundOn.toggle()
                    return .changed
                default:
                    guard let pak else { return .ignored }
                    return pak.changeOption(selection, by: step, confirm: action == .buttonAPressed) ? .changed : .ignored
                }
            default:
                return .ignored
            }
        }

        switch action {
        case .dpadLeftPressed, .dpadRightPressed:
            // The save slot, on SAVE and LOAD.
            guard let pak, selection == .saveState || selection == .loadState else { return .ignored }
            return pak.changeOption(selection, by: action == .dpadLeftPressed ? -1 : 1, confirm: false) ? .changed : .ignored

        case .buttonAPressed:
            switch selection {
            case .resume:
                resume(appState)
                return .confirmed
            case .saveState:
                guard let pak, pak.saveSlot() else { return .ignored }
                resume(appState)
                return .confirmed
            case .loadState:
                guard let pak, pak.loadSlot() else { return .ignored }
                resume(appState)
                return .confirmed
            case .gameOptions:
                appState.pauseMenuPage = .game
                appState.pauseMenuSelection = sections(appState).first?.items.first ?? .back
                return .confirmed
            case .eject:
                appState.pauseMenuPage = .main
                if let pak {
                    // Out of a Game Pak's game: back to that console's games (the cartridges are one more
                    // eject away, from there).
                    appState.pauseMenuSelection = .resume
                    pak.returnToLibrary()
                    // The grid of games takes over in this same pass: the console under it never shows.
                    appState.pakRevision &+= 1
                } else {
                    // The tube powers off, then the cartridges.
                    appState.ejectCartridge(showingPowerOff: true)
                }
                return .confirmed
            default:
                return .ignored
            }

        case .buttonBPressed:
            resume(appState)
            return .confirmed

        default:
            return .ignored
        }
    }

    /// What a row shows at its end, and whether left / right change it (nil: a row that does something).
    @MainActor
    static func value(of item: PauseMenuItem, appState: AppState, store: StoreManager) -> (text: String, adjustable: Bool)? {
        let on = String(localized: "ON"), off = String(localized: "OFF")
        switch item {
        case .screen:
            let mode = store.effectiveScreenSettings(appState.screenSettings).mode
            return (mode.uppercasedTitle, availableScreenModes(store: store).count > 1)
        case .palette:
            return (appState.paletteChoice.title.uppercased(), true)
        case .music:
            return (appState.isMusicOn ? on : off, true)
        case .sound:
            return (appState.isSoundOn ? on : off, true)
        case .resume, .eject, .gameOptions, .back:
            return nil
        default:
            guard let raw = pakGame(appState)?.optionValues[item] else { return nil }
            if raw.hasPrefix("< "), raw.hasSuffix(" >") {
                return (String(raw.dropFirst(2).dropLast(2)), true)
            }
            return (raw, false)
        }
    }

    private static func resume(_ appState: AppState) {
        appState.pauseMenuPage = .main
        appState.pauseMenuSelection = .resume
        appState.activeGame?.resume()
    }

    private static func cyclePalette(by step: Int, appState: AppState) -> Outcome {
        let palettes = PaletteChoice.allCases
        let index = palettes.firstIndex(of: appState.paletteChoice) ?? 0
        appState.paletteChoice = palettes[(index + step + palettes.count) % palettes.count]
        return .changed
    }

    private static func cycleScreen(by step: Int, appState: AppState, modes: [ScreenMode], current: ScreenMode) -> Outcome {
        guard modes.count > 1 else { return .ignored }
        let index = modes.firstIndex(of: current) ?? 0
        appState.screenSettings.mode = modes[(index + step + modes.count) % modes.count]
        return .changed
    }
}

// MARK: - Touch menu

/// The pause menu, over the whole display: big rows to touch, the same rows a controller moves through
/// (its selection is outlined). The main page keeps to what players look for (continue, save, load, back to
/// their games); everything else is on one SETTINGS page, in a few short sections.
struct PauseMenuOverlay: View {
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @Environment(AudioManager.self) private var audioManager
    @Environment(HapticManager.self) private var hapticManager
    @State private var tick = 0

    var body: some View {
        // The game is not observable: a Game Pak says when it pauses; for the others the pause shows up on the
        // next tick, so the check sits inside the timeline.
        let now = tick
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let _ = now
            if appState.isPauseMenuActive {
                menu
                    .transition(.opacity)
            }
        }
        .onGamePakStateChange { tick += 1 }
    }

    private var accent: Color {
        Color(hex: (appState.activeGame?.gameType ?? .gamePak).cartridgeColorHex)
    }

    private var title: String {
        if let pak = appState.activeGame as? GamePakGame, let entry = pak.current { return entry.title.uppercased() }
        return (appState.activeGame?.gameType.rawValue ?? "").uppercased()
    }

    private var menu: some View {
        let _ = tick
        let items = PauseMenu.items(appState)
        let selected = items.contains(appState.pauseMenuSelection) ? appState.pauseMenuSelection : items.first
        let settings = appState.pauseMenuPage == .game
        return ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture { act(appState.pauseMenuSelection, .buttonBPressed) }
                .accessibilityHidden(true)
            VStack(spacing: 14) {
                header(settings: settings)
                if settings {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                ForEach(PauseMenu.sections(appState), id: \.title) { section in
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(section.title)
                                            .font(.pixel(11, bold: true))
                                            .foregroundStyle(.white.opacity(0.45))
                                            .padding(.leading, 4)
                                        VStack(spacing: 0) {
                                            ForEach(section.items, id: \.self) { item in
                                                settingRow(item, selected: item == selected)
                                                    .id(item)
                                                if item != section.items.last {
                                                    Divider().overlay(Color.white.opacity(0.06))
                                                }
                                            }
                                        }
                                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
                                    }
                                }
                            }
                            .padding(.bottom, 4)
                        }
                        .onChange(of: appState.pauseMenuSelection) { _, item in
                            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(item, anchor: .center) }
                        }
                    }
                } else {
                    // A short display (the outer one held sideways): the page tightens up to show whole, and
                    // scrolls rather than lose its last rows if that is still too tall.
                    ViewThatFits(in: .vertical) {
                        mainPage(items: items, selected: selected)
                        mainPage(items: items, selected: selected, tight: true)
                        ScrollView { mainPage(items: items, selected: selected, tight: true) }
                    }
                }
            }
            .padding(appState.playsOnCover ? 16 : 20)
            .frame(maxWidth: appState.playsOnCover ? 520 : 440)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color(hex: "#15181C"))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            )
            .padding(.horizontal, appState.playsOnCover ? 10 : 16)
            .padding(.vertical, appState.playsOnCover ? 12 : 24)
            .modifier(DisplayCentered(isOn: coversDisplay, onCover: appState.playsOnCover))
        }
    }

    /// The game under the menu takes the whole display (a Game Pak game full screen, or on the outer display).
    private var coversDisplay: Bool {
        guard let pak = appState.activeGame as? GamePakGame, pak.current != nil else { return false }
        return pak.fillsDisplay || pak.controllerOnly || appState.playsOnCover
    }

    private func header(settings: Bool) -> some View {
        HStack(spacing: 10) {
            if settings {
                Button {
                    act(.back, .buttonAPressed)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .accessibilityLabel("Back")
            }
            VStack(alignment: settings ? .leading : .center, spacing: 4) {
                Text(settings ? String(localized: "SETTINGS") : String(localized: "PAUSED"))
                    .font(.pixel(18, bold: true))
                    .foregroundStyle(.white)
                Text(title)
                    .font(.pixel(11))
                    .foregroundStyle(accent)
                    .multilineTextAlignment(settings ? .leading : .center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: settings ? .leading : .center)
            if settings { Color.clear.frame(width: 40, height: 40) }
        }
    }

    private func mainPage(items: [PauseMenuItem], selected: PauseMenuItem?, tight: Bool = false) -> some View {
        VStack(spacing: tight ? 8 : 10) {
            // Continue: the big one.
            Button {
                act(.resume, .buttonAPressed)
            } label: {
                Label(PauseMenuItem.resume.title, systemImage: PauseMenuItem.resume.symbol)
                    .font(.pixel(16, bold: true))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: tight ? 46 : 58)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accent))
                    .overlay(outline(selected == .resume))
            }
            .buttonStyle(PressScale())

            if items.contains(.saveState) {
                HStack(spacing: 10) {
                    slotTile(.saveState, selected: selected == .saveState, tight: tight)
                    slotTile(.loadState, selected: selected == .loadState, tight: tight)
                }
            }
            ForEach(items.filter { $0 == .gameOptions || $0 == .eject }, id: \.self) { item in
                Button {
                    act(item, .buttonAPressed)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 22)
                        Text(item.title)
                            .font(.pixel(13, bold: true))
                        Spacer()
                        if item != .eject {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.35))
                        }
                    }
                    .foregroundStyle(item == .eject ? Color(hex: "#FF8A8A") : .white)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: tight ? 44 : 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                    .overlay(outline(selected == item))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
            }
        }
    }

    /// SAVE or LOAD, with the slot under it (the arrows change it, the tile saves or loads).
    private func slotTile(_ item: PauseMenuItem, selected: Bool, tight: Bool = false) -> some View {
        let slot = PauseMenu.value(of: item, appState: appState, store: storeManager)?.text ?? ""
        return VStack(spacing: tight ? 4 : 8) {
            Button {
                act(item, .buttonAPressed)
            } label: {
                // Side by side when the page is tight, to take one line.
                let layout = tight ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 6))
                layout {
                    Image(systemName: item.symbol)
                        .font(.system(size: tight ? 16 : 20, weight: .bold))
                    Text(item.title)
                        .font(.pixel(13, bold: true))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: tight ? 34 : 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            HStack(spacing: 2) {
                arrow("chevron.left") { act(item, .dpadLeftPressed) }
                Text(slot)
                    .font(.pixel(9))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                arrow("chevron.right") { act(item, .dpadRightPressed) }
            }
        }
        .padding(tight ? 8 : 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
        .overlay(outline(selected))
    }

    private func settingRow(_ item: PauseMenuItem, selected: Bool) -> some View {
        let value = PauseMenu.value(of: item, appState: appState, store: storeManager)
        // Nothing is cut off, however narrow the display: the value shows whole, and the name takes what is
        // left, on two lines if it has several words. A single word never breaks in two: it shrinks instead.
        let words = item.title.contains(" ")
        return HStack(spacing: 8) {
            Text(item.title)
                .font(.pixel(12, bold: true))
                .foregroundStyle(.white)
                .lineLimit(words ? 2 : 1)
                .minimumScaleFactor(words ? 0.7 : 0.5)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let value, value.adjustable {
                arrow("chevron.left") { act(item, .dpadLeftPressed) }
                Text(value.text)
                    .font(.pixel(11, bold: true))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 70)
                    .layoutPriority(1)
                arrow("chevron.right") { act(item, .dpadRightPressed) }
            } else {
                if let value {
                    // In the same column as the values that have arrows (IMPORT SAVE's « FILES » under ON / OFF):
                    // the room of the left arrow, the value centred in the same width, the chevron where the right
                    // arrow is.
                    Color.clear.frame(width: 34, height: 34)
                    Text(value.text)
                        .font(.pixel(11, bold: true))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minWidth: 70)
                        .layoutPriority(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(width: 34, height: 34)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
        .onTapGesture { act(item, .buttonAPressed) }
        .overlay(outline(selected))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            act(item, direction == .increment ? .dpadRightPressed : .dpadLeftPressed)
        }
    }

    private func arrow(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(PressScale())
    }

    /// The row a controller is on.
    private func outline(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(on ? accent.opacity(0.9) : .clear, lineWidth: 2)
    }

    private func act(_ item: PauseMenuItem, _ action: GameInputAction) {
        appState.pauseMenuSelection = item
        let outcome = PauseMenu.handle(
            action,
            appState: appState,
            screenModes: PauseMenu.availableScreenModes(store: storeManager),
            currentScreen: storeManager.effectiveScreenSettings(appState.screenSettings).mode
        )
        hapticManager.playHaptic(.buttonPress)
        switch outcome {
        case .moved, .changed: audioManager.playGameSound(.moveTick)
        case .confirmed: audioManager.playCartridgeClick()
        case .ignored: break
        }
        tick += 1
    }
}

/// In the middle of the display itself rather than of its safe area, which a camera or a bar on one side pushes
/// over: above a game drawn edge to edge, the menu sits in the middle of the picture. It keeps clear of both sides
/// by the wider of the two margins.
///
/// On the Duo's outer display the safe area keeps a whole column for the clock and the toolbar, hidden during a
/// game: there the menu takes the display's width (its rows need it: no word is cut in two) and keeps clear of
/// the camera alone, in the top right corner when the display is held upright.
private struct DisplayCentered: ViewModifier {
    let isOn: Bool
    var onCover = false

    func body(content: Content) -> some View {
        if isOn && onCover {
            GeometryReader { geo in
                let insets = geo.safeAreaInsets
                let full = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                                  height: geo.size.height + insets.top + insets.bottom)
                let upright = full.height >= full.width
                content
                    .padding(.top, upright ? CoverMargins.camera - 10 : 0)
                    .padding(.bottom, upright ? 6 : 0)
                    .frame(width: full.width, height: full.height)
                    .offset(x: -insets.leading, y: -insets.top)
            }
        } else if isOn {
            GeometryReader { geo in
                let insets = geo.safeAreaInsets
                let dx = (insets.trailing - insets.leading) / 2
                let dy = (insets.bottom - insets.top) / 2
                content
                    .padding(.horizontal, abs(dx))
                    .padding(.vertical, abs(dy))
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(x: dx, y: dy)
            }
        } else {
            content
        }
    }
}

/// A button that sinks a little under the finger.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - On-screen display

/// The pause menu as drawn inside the tube, in the phosphor style of the
/// other in-tube messages.
struct PauseMenuPanel: View {
    /// The rows on screen (see PauseMenu.items).
    let items: [PauseMenuItem]
    /// The Game Pak's values for its rows ("SLOT 2", "3X"…).
    let gameValues: [PauseMenuItem: String]
    let selection: PauseMenuItem
    let screenMode: ScreenMode
    let canChangeScreen: Bool
    let paletteTitle: String
    let isMusicOn: Bool
    let isSoundOn: Bool
    let blinkOn: Bool
    /// Base unit, 1/20 of the tube's shorter side.
    let u: CGFloat

    private let phosphor = Color(hex: "#9CFFB8")
    /// The longer GAME OPTIONS page, drawn smaller to fit the tube.
    private var compact: Bool { items.count > 7 || items.contains(.back) }

    var body: some View {
        VStack(alignment: .leading, spacing: u * (compact ? 0.3 : 0.55)) {
            Text(compact ? "GAME OPTIONS" : "PAUSED")
                .font(.pixel(u * (compact ? 1.0 : 1.4)))
                .foregroundStyle(.white)
                .shadow(color: phosphor.opacity(0.8), radius: 6)
                .frame(maxWidth: .infinity)
                .padding(.bottom, u * 0.3)

            ForEach(items, id: \.self) { item in
                row(item)
            }

            Text(compact ? "B: BACK   START RESUMES" : "START RESUMES")
                .font(.pixel(u * 0.65))
                .foregroundStyle(phosphor.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, u * 0.3)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, u * 1.3)
        .padding(.vertical, u * 1.0)
        .background(
            RoundedRectangle(cornerRadius: u * 0.5)
                .fill(Color.black.opacity(0.7))
                .overlay(RoundedRectangle(cornerRadius: u * 0.5).stroke(phosphor.opacity(0.35), lineWidth: 1))
        )
        .padding(u)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paused. \(selection.title.capitalized) selected. Screen: \(screenMode.title). Palette: \(paletteTitle). Music \(onOff(isMusicOn)), sound \(onOff(isSoundOn)).")
    }

    /// The setting shown at the end of a row, with arrows when it can change.
    private func value(of item: PauseMenuItem) -> String? {
        switch item {
        case .screen:
            return canChangeScreen ? "< \(screenMode.uppercasedTitle) >" : screenMode.uppercasedTitle
        case .palette:
            return "< \(paletteTitle.uppercased()) >"
        case .music:
            return "< \(isMusicOn ? String(localized: "ON") : String(localized: "OFF")) >"
        case .sound:
            return "< \(isSoundOn ? String(localized: "ON") : String(localized: "OFF")) >"
        case .resume, .eject:
            return nil
        default:
            return gameValues[item]
        }
    }

    private func onOff(_ isOn: Bool) -> String {
        isOn ? String(localized: "on") : String(localized: "off")
    }

    private func row(_ item: PauseMenuItem) -> some View {
        let isSelected = item == selection

        return HStack(spacing: u * 0.5) {
            Text(verbatim: ">")
                .opacity(isSelected ? (blinkOn ? 1 : 0.35) : 0)
            Text(item.title)
            if let value = value(of: item) {
                Spacer(minLength: u * 0.5)
                Text(value)
                    .foregroundStyle(phosphor.opacity(isSelected ? 1 : 0.6))
            }
        }
        .font(.pixel(u * (compact ? 0.68 : 0.85)))
        .foregroundStyle(isSelected ? Color.white : phosphor.opacity(0.75))
    }
}

//
// PauseMenu.swift
// RetroCartridge
//
// The on-screen display shown inside the tube while a game is paused, like
// a TV's settings menu: resume, screen mode, palette, eject. The controller drives it (D-Pad moves and changes,
// A selects, B resumes, Start still resumes through the game), so games
// stay unaware of it. It sits in the CRT, next to the content it affects.
//

import SwiftUI

// MARK: - Items

/// The pause menu's pages: every cartridge has the main one; a Game Pak game adds GAME OPTIONS.
enum PauseMenuPage: Sendable {
    case main
    case game
}

/// A row of the pause menu.
enum PauseMenuItem: Int, CaseIterable, Sendable {
    case resume
    case screen
    case palette
    case music
    case sound
    case eject
    // The Game Pak's GAME OPTIONS page (and the row that opens it).
    case gameOptions
    case saveState
    case loadState
    case speed
    case rewind
    case scale
    case size
    case screens
    case smooth
    case pad
    case opacity
    case gameSound
    case fps
    case buttons
    case cheats
    case importSave
    case back

    /// The main page's rows, without the Game Pak's.
    static let mainPage: [PauseMenuItem] = [.resume, .screen, .palette, .music, .sound, .eject]

    var title: String {
        switch self {
        case .gameOptions: return String(localized: "GAME OPTIONS", comment: "Pause menu row: the Game Pak's own options")
        case .saveState: return String(localized: "SAVE STATE", comment: "Pause menu row")
        case .loadState: return String(localized: "LOAD STATE", comment: "Pause menu row")
        case .speed: return String(localized: "FAST FORWARD", comment: "Pause menu row")
        case .rewind: return String(localized: "REWIND", comment: "Pause menu row")
        case .scale: return String(localized: "PICTURE", comment: "Pause menu row: how the picture is scaled")
        case .smooth: return String(localized: "PIXELS", comment: "Pause menu row: sharp or smooth pixels")
        case .size: return String(localized: "SIZE", comment: "Pause menu row: how large the picture is")
        case .screens: return String(localized: "SCREENS", comment: "Pause menu row: how the DS screens share the display")
        case .pad: return String(localized: "TOUCH PAD", comment: "Pause menu row: on-screen buttons over the game or beside it")
        case .opacity: return String(localized: "PAD OPACITY", comment: "Pause menu row: how see-through the on-screen buttons are")
        case .gameSound: return String(localized: "GAME SOUND", comment: "Pause menu row: the game's own sound, on or off")
        case .fps: return String(localized: "SHOW FPS", comment: "Pause menu row: frames per second on screen")
        case .buttons: return String(localized: "CONTROLLER", comment: "Pause menu row: controller button layout")
        case .cheats: return String(localized: "CHEATS", comment: "Pause menu row")
        case .importSave: return String(localized: "IMPORT SAVE", comment: "Pause menu row: a Switch save from files")
        case .back: return String(localized: "BACK", comment: "Pause menu row")
        case .resume: return String(localized: "RESUME", comment: "Pause menu row")
        case .screen: return String(localized: "SCREEN", comment: "Pause menu row")
        case .palette: return String(localized: "PALETTE", comment: "Pause menu row")
        case .music: return String(localized: "MUSIC", comment: "Pause menu row")
        case .sound: return String(localized: "SOUND", comment: "Pause menu row: sound effects")
        case .eject: return String(localized: "EJECT", comment: "Pause menu row")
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

    /// Applies a controller press to the pause menu.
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
        let items = Self.items(appState)
        let selection = items.contains(appState.pauseMenuSelection) ? appState.pauseMenuSelection : items[0]
        let pak = appState.activeGame as? GamePakGame

        // GAME OPTIONS page: the Game Pak handles its rows; B or BACK return to the main page.
        if appState.pauseMenuPage == .game, let pak {
            switch action {
            case .dpadUpPressed, .dpadDownPressed:
                break
            case .buttonBPressed:
                appState.pauseMenuPage = .main
                appState.pauseMenuSelection = .gameOptions
                return .moved
            case .buttonAPressed where selection == .back:
                appState.pauseMenuPage = .main
                appState.pauseMenuSelection = .gameOptions
                return .confirmed
            case .buttonAPressed where selection == .cheats:
                appState.cheatsGame = pak.current
                return .confirmed
            case .buttonAPressed where selection == .importSave:
                appState.saveImportGame = pak.current
                return .confirmed
            case .buttonAPressed where selection == .loadState:
                guard pak.loadSlot() else { return .ignored }
                appState.pauseMenuPage = .main
                resume(appState)
                return .confirmed
            case .buttonAPressed, .dpadLeftPressed, .dpadRightPressed:
                let step = action == .dpadLeftPressed ? -1 : 1
                return pak.changeOption(selection, by: step, confirm: action == .buttonAPressed) ? .changed : .ignored
            default:
                return .ignored
            }
        }

        switch action {
        case .dpadUpPressed, .dpadDownPressed:
            let step = action == .dpadUpPressed ? -1 : 1
            let current = items.firstIndex(of: selection) ?? 0
            appState.pauseMenuSelection = items[(current + step + items.count) % items.count]
            return .moved

        case .dpadLeftPressed, .dpadRightPressed:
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
                return .ignored
            }

        case .buttonAPressed:
            switch selection {
            case .gameOptions:
                guard let pak else { return .ignored }
                appState.pauseMenuPage = .game
                appState.pauseMenuSelection = pak.optionItems.first ?? .back
                return .confirmed
            case .resume:
                resume(appState)
                return .confirmed
            case .screen:
                return cycleScreen(by: 1, appState: appState, modes: screenModes, current: currentScreen)
            case .palette:
                return cyclePalette(by: 1, appState: appState)
            case .music:
                appState.isMusicOn.toggle()
                return .changed
            case .sound:
                appState.isSoundOn.toggle()
                return .changed
            case .eject:
                appState.ejectCartridge()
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

    /// The rows on screen now: the main page (with GAME OPTIONS while a Game Pak game runs), or that page.
    static func items(_ appState: AppState) -> [PauseMenuItem] {
        let pak = (appState.activeGame as? GamePakGame).flatMap { $0.current == nil ? nil : $0 }
        if appState.pauseMenuPage == .game, let pak { return pak.optionItems }
        var rows = PauseMenuItem.mainPage
        if pak != nil { rows.insert(.gameOptions, at: 1) }
        return rows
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

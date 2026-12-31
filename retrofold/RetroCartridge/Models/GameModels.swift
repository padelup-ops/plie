// GameModels.swift
// RetroCartridge
//
// Shared types used across all modules.

import SwiftUI

// MARK: - Game State

/// Represents the current state of any mini-game.
enum GameState: Equatable {
    case menu
    case playing
    case paused
    case gameOver(score: Int)
}

// MARK: - Game Input

/// All possible controller input actions from the D-Pad and buttons.
enum GameInputAction: Equatable {
    // D-Pad directions (press)
    case dpadUpPressed
    case dpadDownPressed
    case dpadLeftPressed
    case dpadRightPressed
    
    // D-Pad release
    case dpadLeftReleased
    case dpadRightReleased
    case dpadUpReleased
    case dpadDownReleased
    
    // Action buttons (press)
    case buttonAPressed
    case buttonBPressed
    
    // Action button release
    case buttonAReleased
    case buttonBReleased
    
    // System buttons
    case buttonStartPressed
    case buttonSelectPressed
}

// MARK: - Device Posture

/// Represents the physical posture of the iPhone Duo, derived by
/// PostureManager from which display the app is on (never from the hinge angle).
enum DevicePosture: Equatable, CustomStringConvertible {
    case closed
    case fullyOpen
    
    var description: String {
        switch self {
        case .closed: return "Closed"
        case .fullyOpen: return "Fully Open"
        }
    }
}

// MARK: - Console Skin

/// Available console skin themes.
enum ConsoleSkinType: String, CaseIterable, Identifiable, Codable {
    case classicGrey = "Classic Grey"
    case atomicPurple = "Atomic Purple"
    case cyberpunkNeon = "Cyberpunk Neon"
    case arcadeCabinet = "90's Arcade Cabinet"
    case clearIce = "Clear Ice"
    case crimsonCream = "Crimson & Cream"
    case electricYellow = "Electric Yellow"
    case goldEdition = "Gold Edition"
    
    var id: String { rawValue }
    
    /// Whether this skin is available in the free tier.
    var isFree: Bool {
        switch self {
        case .classicGrey: return true
        default: return false
        }
    }
    
    /// The IAP product ID required to unlock this skin (nil if free).
    /// Every skin but Classic Grey comes with RetroFold Pro.
    var requiredProductID: String? {
        self == .classicGrey ? nil : ProductIdentifiers.pro
    }
}

// MARK: - Screen

/// The display the game shows through. Every mode is drawn by the
/// `screenEffect` shader; `shaderIndex` selects its branch.
enum ScreenMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case crt
    case lcd
    case trinitron
    case arcade

    var id: String { rawValue }

    /// Name shown in the screen picker.
    var title: String {
        switch self {
        case .crt: return String(localized: "Color CRT")
        case .lcd: return String(localized: "Pocket LCD")
        case .trinitron: return String(localized: "Trinitron")
        case .arcade: return String(localized: "Arcade Monitor")
        }
    }

    /// The title in capitals, as the picker, the store and the pause menu
    /// show it.
    var uppercasedTitle: String {
        title.uppercased()
    }

    /// One-line description for the screen picker.
    var summary: String {
        switch self {
        case .crt: return String(localized: "Curved tube, soft glow")
        case .lcd: return String(localized: "Four shades of green")
        case .trinitron: return String(localized: "Flat and sharp, RGB grille")
        case .arcade: return String(localized: "Deep lines, big bloom")
        }
    }

    /// Model name printed on the bezel above the screen.
    var bezelLabel: String {
        switch self {
        case .crt: return "COLOR CRT"
        case .lcd: return "DOT MATRIX"
        case .trinitron: return "TRINITRON"
        case .arcade: return "ARCADE CRT"
        }
    }

    /// The branch of the `screenEffect` shader that draws this mode.
    var shaderIndex: Float {
        switch self {
        case .crt: return 0
        case .lcd: return 1
        case .trinitron: return 2
        case .arcade: return 3
        }
    }

    /// Whether the picture bends with the tube (an LCD panel is flat).
    var hasCurvature: Bool { self != .lcd }

    /// Name of the line-strength tuning control.
    var linesTitle: String { self == .lcd ? String(localized: "PIXEL GRID") : String(localized: "SCANLINES") }

    /// Name of the bleed tuning control.
    var bleedTitle: String { self == .lcd ? String(localized: "PIXEL SHADOW") : String(localized: "COLOR BLEED") }

    /// The IAP product that unlocks the mode, nil when it is free.
    var requiredProductID: String? {
        self == .crt ? nil : ProductIdentifiers.pro
    }
}

/// The chosen screen and its tuning. Each tuning value runs from 0 to 1,
/// where 0.5 is the mode's designed look.
struct ScreenSettings: Codable, Equatable, Sendable {
    var mode: ScreenMode = .crt
    var curvature: Double = 0.5
    var scanlines: Double = 0.5
    var bleed: Double = 0.5

    /// The free default: Color CRT as designed.
    static let standard = ScreenSettings()

    /// Whether the tuning is the designed look, whatever the mode.
    var hasStandardTuning: Bool {
        curvature == 0.5 && scanlines == 0.5 && bleed == 0.5
    }
}

// MARK: - Game Mode

/// A rule set a cartridge can be played with. Each mode keeps its own high
/// score. Every game supports `.standard`, the rules it shipped with, which
/// a game may present under its own name (e.g. "Marathon"), and `.daily`.
///
/// Two modes are the same rule set when their ids match.
struct GameMode: Hashable, Identifiable, Sendable {
    /// Stable identifier, used in persistence keys. Never rename a shipped one.
    let id: String

    /// Short name for menus, e.g. "SPRINT".
    let title: String

    /// One-line summary of the rules.
    let summary: String

    /// A daily round: standard rules, dealt from the day's shared seed, with
    /// a high score that starts over every day.
    var isDaily: Bool = false

    static let standard = GameMode(id: "standard", title: String(localized: "Standard"), summary: String(localized: "The classic rules."))

    static let daily = GameMode(id: "daily", title: String(localized: "Daily"), summary: String(localized: "Today's round, same for everyone."), isDaily: true)

    static func == (lhs: GameMode, rhs: GameMode) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Cartridge

/// The molded plastic a cartridge shell is made of.
struct CartridgeShell: Equatable, Sendable {
    /// Top of the shell's vertical gradient.
    var topColor: Color

    /// Bottom of the shell's vertical gradient.
    var bottomColor: Color

    /// See-through plastic: the circuit board inside shows through.
    var isTranslucent: Bool = false

    /// Glow-in-the-dark plastic gives off this color; nil for none.
    var glowColor: Color? = nil

    /// The standard grey shell.
    static let grey = CartridgeShell(topColor: Color(white: 0.36), bottomColor: Color(white: 0.24))

    /// Glossy black plastic.
    static let black = CartridgeShell(topColor: Color(white: 0.17), bottomColor: Color(white: 0.07))

    /// Pale glow-in-the-dark plastic.
    static let glow = CartridgeShell(
        topColor: Color(hex: "#D6EFC8"),
        bottomColor: Color(hex: "#A9D39A"),
        glowColor: Color(hex: "#9DFF7A")
    )

    /// Clear purple plastic.
    static let clearPurple = CartridgeShell(
        topColor: Color(hex: "#9B5DE5").opacity(0.55),
        bottomColor: Color(hex: "#4A0E78").opacity(0.65),
        isTranslucent: true
    )

    /// Smoky see-through black plastic.
    static let smoke = CartridgeShell(
        topColor: Color(white: 0.2).opacity(0.6),
        bottomColor: Color(white: 0.05).opacity(0.7),
        isTranslucent: true
    )

    /// Clear green plastic.
    static let clearGreen = CartridgeShell(
        topColor: Color(hex: "#52B788").opacity(0.5),
        bottomColor: Color(hex: "#1B4332").opacity(0.65),
        isTranslucent: true
    )

    /// Off-white plastic, like an old console accessory.
    static let white = CartridgeShell(topColor: Color(hex: "#E9E6DF"), bottomColor: Color(hex: "#BDB8AD"))

    /// Clear blue plastic.
    static let clearBlue = CartridgeShell(
        topColor: Color(hex: "#6D9DC5").opacity(0.5),
        bottomColor: Color(hex: "#1D3557").opacity(0.65),
        isTranslucent: true
    )

    /// Gold plastic, for special editions.
    static let gold = CartridgeShell(
        topColor: Color(hex: "#F3D98B"),
        bottomColor: Color(hex: "#B8860B"),
        glowColor: Color(hex: "#FFD166")
    )
}

/// Everything the library, cover and store know about a cartridge, kept in
/// one place so a new game is described by a single `GameType.info` case.
struct CartridgeInfo: Sendable {
    /// Short description for the game selection UI.
    let subtitle: String

    /// Genre printed on the cartridge, e.g. "PUZZLE".
    let genre: String

    /// SF Symbol artwork printed on the cartridge label.
    let symbolName: String

    /// Cartridge label color, also used to tint the backdrop.
    let labelColorHex: String

    /// The plastic of the cartridge shell.
    var shell: CartridgeShell = .grey

    /// The rule sets the game offers. The first one is the default.
    var modes: [GameMode] = [.standard]

    /// The IAP product that unlocks the cartridge (nil: free, without limit). The twelve built-in games, the
    /// Game Pak and the 8 and 16-bit consoles are free; the Switch, 3DS, DS and PlayStation cartridges come
    /// with RetroFold Pro, or with the free 1-day trial while it lasts.
    var requiredProductID: String? = nil

    /// Score for the "High Scorer" achievement.
    var scoreGoal: Int = 1000

    /// Level for the level achievement.
    var levelGoal: Int = 5
}

// MARK: - Game Type

/// Identifies each available mini-game.
enum GameType: String, CaseIterable, Identifiable, Codable {
    case brickBreaker = "Brick Breaker"
    case retroRacer = "Retro Racer"
    case snake = "Snake"
    case fallingBlocks = "Falling Blocks"
    case pixelInvaders = "Pixel Invaders"
    case mineSweep = "Mine Sweep"
    case mazeMuncher = "Maze Muncher"
    case frogHop = "Frog Hop"
    case lunarHinge = "Lunar Hinge"
    case paddleDuel = "Paddle Duel"
    case astroDrift = "Astro Drift"
    case towerStack = "Tower Stack"
    case gamePak = "Game Pak"
    case switchPak = "Switch Pak"
    case threeDSPak = "3DS Pak"
    // One cartridge per console for the player's own games (the Game Pak keeps them all).
    case gbPak = "Game Boy Pak"
    case gbcPak = "Game Boy Color Pak"
    case gbaPak = "GBA Pak"
    case dsPak = "DS Pak"
    case nesPak = "NES Pak"
    case snesPak = "SNES Pak"
    case smsPak = "Master System Pak"
    case ggPak = "Game Gear Pak"
    case mdPak = "Mega Drive Pak"
    case pcePak = "PC Engine Pak"
    case ps1Pak = "PS1 Pak"
    
    var id: String { rawValue }

    /// The order on the shelf and in the cover carousel: the cartridges for the player's own games first, so
    /// nobody has to scroll to the end to find them. `allCases` keeps its order (music, saved data).
    static var shelf: [GameType] {
        let hidden = hiddenCartridges
        return ownGamesPaks.filter { !hidden.contains($0) } + builtIn.filter { !hidden.contains($0) }
    }

    /// The cartridges for the player's own games, as the shelf and its editor list them. The Game Pak, which
    /// listed every console's games at once, left the shelf in 1.0.20: each console has its own cartridge.
    static var ownGamesPaks: [GameType] { [.switchPak, .threeDSPak] + consolePaks }

    /// The console's cartridge that lists a game.
    static func pak(listing e: RomEntry) -> GameType? { ownGamesPaks.first { $0.lists(e) } }

    /// Once, for a player who had the Game Pak on the shelf: the cartridges of the consoles they have games
    /// for come back on it if they were hidden, so no game is out of reach.
    static func retireGamePak() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "shelf.gamePakRetired") else { return }
        defaults.set(true, forKey: "shelf.gamePakRetired")
        var hidden = hiddenCartridges
        guard !hidden.isEmpty else { return }
        if !hidden.contains(.gamePak) {
            for e in RomLibrary.entries() {
                if let pak = pak(listing: e) { hidden.remove(pak) }
            }
        }
        hidden.remove(.gamePak)
        // Nothing left to show (the Game Pak was the only cartridge kept): the consoles' cartridges.
        if allCases.allSatisfy({ hidden.contains($0) || $0 == .gamePak }) { hidden.subtract(consolePaks) }
        defaults.set(storing(hidden), forKey: hiddenKey)
    }

    /// The cartridges for one console each, in the order of the consoles' release.
    static let consolePaks: [GameType] = [.gbPak, .gbcPak, .gbaPak, .dsPak, .nesPak, .snesPak, .smsPak, .ggPak,
                                          .mdPak, .pcePak, .ps1Pak]

    /// Cartridges the player took off the shelf (and out of the cover carousel).
    static let hiddenKey = "shelf.hidden"
    /// How the open display shows the cartridges: "grid" (standing on their shelves, the default), "list", or
    /// "spines" (side by side showing their edges, the picked one turned to face).
    static let shelfViewKey = "shelf.view"
    static let shelfGrid = "grid"
    static let shelfList = "list"
    static let shelfSpines = "spines"
    static var hiddenCartridges: Set<GameType> { hidden(in: UserDefaults.standard.string(forKey: hiddenKey) ?? "") }
    /// The hidden cartridges, kept as one line of names ("|" between them) so views can watch it.
    static func hidden(in stored: String) -> Set<GameType> {
        Set(stored.split(separator: "|").compactMap { GameType(rawValue: String($0)) })
    }
    static func storing(_ set: Set<GameType>) -> String { set.map(\.rawValue).sorted().joined(separator: "|") }
    static func setHidden(_ game: GameType, _ hidden: Bool) {
        var set = hiddenCartridges
        if hidden { set.insert(game) } else { set.remove(game) }
        UserDefaults.standard.set(storing(set), forKey: hiddenKey)
    }

    /// The games that come with RetroFold (not the Paks for the player's own).
    static var builtIn: [GameType] { allCases.filter { !$0.playsOwnGames } }

    /// The player chose to see only their own games on the shelf.
    /// The old "hide built-in games" switch (1.0.8 to 1.0.10), now one switch per cartridge in CARTRIDGES.
    static let hidesBuiltInKey = "shelf.hideBuiltIn"
    /// Turns the old switch into hidden cartridges, once, so they can be shown again one by one.
    static func moveBuiltInToggleToShelf() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: hidesBuiltInKey) else { return }
        UserDefaults.standard.set(storing(hiddenCartridges.union(builtIn)), forKey: hiddenKey)
        defaults.removeObject(forKey: hidesBuiltInKey)
    }

    /// The cartridges that play the player's own games (no score, no music of their own).
    var playsOwnGames: Bool { self == .gamePak || self == .switchPak || self == .threeDSPak || Self.consolePaks.contains(self) }

    /// A console's own cartridge: the consoles whose games it lists (nil: not one of them).
    var pakSystems: Set<PakSystem>? {
        switch self {
        case .gbPak, .gbcPak: return [.gb]
        case .gbaPak: return [.gba]
        case .dsPak: return [.nds]
        case .nesPak: return [.nes]
        case .snesPak: return [.snes]
        case .smsPak: return [.sms]
        case .ggPak: return [.gg]
        case .mdPak: return [.md]
        case .pcePak: return [.pce]
        case .ps1Pak: return [.psx]
        case .switchPak: return [.ns]
        case .threeDSPak: return [.n3ds]
        default: return nil
        }
    }

    /// The consoles of RetroFold Pro: the Switch, 3DS, DS and PlayStation cartridges.
    var needsPro: Bool { pakSystems?.contains(where: \.needsPro) ?? false }

    /// Whether this cartridge lists the game (the Game Pak lists all but Switch and 3DS games).
    func lists(_ e: RomEntry) -> Bool {
        let ext = (e.id as NSString).pathExtension.lowercased()
        switch self {
        case .gbPak: return e.system == .gb && ext != "gbc"
        case .gbcPak: return e.system == .gb && ext == "gbc"
        case .gamePak: return e.system != .ns && e.system != .n3ds
        default: return pakSystems?.contains(e.system) ?? false
        }
    }

    /// The console's name on its cartridge, the files it takes and its label (console paks only).
    var pakDetails: (name: String, files: String, color: String, symbol: String)? {
        switch self {
        case .gbPak: return ("Game Boy", "GB", "#8BAC0F", "gamecontroller.fill")
        case .gbcPak: return ("Game Boy Color", "GBC", "#C77DFF", "gamecontroller.fill")
        case .gbaPak: return ("Game Boy Advance", "GBA", "#5A4FCF", "gamecontroller")
        case .dsPak: return ("DS", "NDS", "#A8B2BD", "rectangle.split.1x2")
        case .nesPak: return ("NES", "NES", "#D64045", "gamecontroller")
        case .snesPak: return ("Super NES", "SFC · SMC", "#7B6CD9", "gamecontroller.fill")
        case .smsPak: return ("Master System", "SMS", "#E63946", "gamecontroller")
        case .ggPak: return ("Game Gear", "GG", "#2B2D42", "gamecontroller.fill")
        case .mdPak: return ("Mega Drive", "MD · GEN · BIN", "#1D3557", "gamecontroller.fill")
        case .pcePak: return ("PC Engine", "PCE", "#F4A261", "gamecontroller")
        case .ps1Pak: return ("PlayStation", "CHD · PBP · BIN · ISO", "#6C757D", "opticaldisc.fill")
        default: return nil
        }
    }

    /// The cartridge's metadata.
    var info: CartridgeInfo {
        switch self {
        case .brickBreaker:
            return CartridgeInfo(
                subtitle: String(localized: "Twelve walls, four power-ups"),
                genre: String(localized: "ARCADE", comment: "Genre printed on a cartridge label"),
                symbolName: "square.grid.3x2.fill",
                labelColorHex: "#FF6B6B",
                modes: [.standard, .daily],
                scoreGoal: 3000,
                levelGoal: 4
            )
        case .retroRacer:
            return CartridgeInfo(
                subtitle: String(localized: "8-bit highway dodge"),
                genre: String(localized: "RACING", comment: "Genre printed on a cartridge label"),
                symbolName: "car.fill",
                labelColorHex: "#4ECDC4",
                shell: .black,
                modes: [.racerDay, .racerNight, .daily],
                scoreGoal: 300,
                levelGoal: 5
            )
        case .snake:
            return CartridgeInfo(
                subtitle: String(localized: "Neon grid serpent"),
                genre: String(localized: "ACTION", comment: "Genre printed on a cartridge label"),
                symbolName: "scribble.variable",
                labelColorHex: "#45B7D1",
                shell: .glow,
                modes: [.snakeClassic, .snakeWrap, .snakeMaze, .daily],
                scoreGoal: 500,
                levelGoal: 5
            )
        case .fallingBlocks:
            return CartridgeInfo(
                subtitle: String(localized: "Block stacking puzzle"),
                genre: String(localized: "PUZZLE", comment: "Genre printed on a cartridge label"),
                symbolName: "square.stack.3d.down.right.fill",
                labelColorHex: "#F7DC6F",
                shell: .clearPurple,
                modes: [.blocksMarathon, .blocksSprint, .blocksUltra, .daily],
                scoreGoal: 5000,
                levelGoal: 5
            )
        case .pixelInvaders:
            return CartridgeInfo(
                subtitle: String(localized: "Hold the line"),
                genre: String(localized: "SHOOTER", comment: "Genre printed on a cartridge label"),
                symbolName: "sparkles",
                labelColorHex: "#C77DFF",
                shell: .smoke,
                modes: [.standard, .daily],
                scoreGoal: 3000,
                levelGoal: 3
            )
        case .mineSweep:
            return CartridgeInfo(
                subtitle: String(localized: "Flag every mine"),
                genre: String(localized: "PUZZLE", comment: "Genre printed on a cartridge label"),
                symbolName: "flag.fill",
                labelColorHex: "#A8DADC",
                shell: .grey,
                modes: [.standard, .daily],
                scoreGoal: 2000,
                levelGoal: 3
            )
        case .mazeMuncher:
            return CartridgeInfo(
                subtitle: String(localized: "Pellets, ghosts, tunnels"),
                genre: String(localized: "MAZE", comment: "Genre printed on a cartridge label"),
                symbolName: "circle.grid.cross.fill",
                labelColorHex: "#FFB703",
                shell: .black,
                modes: [.standard, .daily],
                scoreGoal: 5000,
                levelGoal: 3
            )
        case .frogHop:
            return CartridgeInfo(
                subtitle: String(localized: "Cross the road and river"),
                genre: String(localized: "ACTION", comment: "Genre printed on a cartridge label"),
                symbolName: "arrow.up.circle.fill",
                labelColorHex: "#80ED99",
                shell: .clearGreen,
                modes: [.standard, .daily],
                scoreGoal: 1000,
                levelGoal: 3
            )
        case .lunarHinge:
            return CartridgeInfo(
                subtitle: String(localized: "Fold to fire the thrusters"),
                genre: String(localized: "LANDER", comment: "Genre printed on a cartridge label"),
                symbolName: "moon.stars.fill",
                labelColorHex: "#E0E1DD",
                shell: .gold,
                modes: [.standard, .daily],
                scoreGoal: 1000,
                levelGoal: 4
            )
        case .paddleDuel:
            return CartridgeInfo(
                subtitle: String(localized: "Table tennis against the machine"),
                genre: String(localized: "SPORTS", comment: "Genre printed on a cartridge label"),
                symbolName: "sportscourt.fill",
                labelColorHex: "#F9844A",
                shell: .white,
                modes: [.paddleMatch, .paddleSquash, .daily],
                scoreGoal: 1500,
                levelGoal: 4
            )
        case .astroDrift:
            return CartridgeInfo(
                subtitle: String(localized: "Rocks, a ship and a lot of space"),
                genre: String(localized: "SHOOTER", comment: "Genre printed on a cartridge label"),
                symbolName: "scope",
                labelColorHex: "#6D9DC5",
                shell: .clearBlue,
                modes: [.standard, .daily],
                scoreGoal: 5000,
                levelGoal: 4
            )
        case .towerStack:
            return CartridgeInfo(
                subtitle: String(localized: "Drop it right on top"),
                genre: String(localized: "TIMING", comment: "Genre printed on a cartridge label"),
                symbolName: "square.stack.fill",
                labelColorHex: "#F15BB5",
                shell: .black,
                modes: [.standard, .daily],
                scoreGoal: 1000,
                levelGoal: 4
            )
        case .gamePak:
            // The player's own Game Boy games (RetroFold ships none).
            return CartridgeInfo(
                subtitle: String(localized: "Load your own Game Boy games"),
                genre: "",
                symbolName: "square.and.arrow.down.fill",
                labelColorHex: "#9BBC0F",
                shell: .grey,
                scoreGoal: 1_000_000,
                levelGoal: 1_000
            )
        case .switchPak:
            // The player's own Switch games, run by the built-in engine without JIT (keys, firmware and games are theirs).
            return CartridgeInfo(
                subtitle: String(localized: "Load your own Switch games"),
                genre: "",
                symbolName: "rectangle.split.3x1.fill",
                labelColorHex: "#2EC4B6",
                shell: .black,
                requiredProductID: ProductIdentifiers.pro,
                scoreGoal: 1_000_000,
                levelGoal: 1_000
            )
        case .threeDSPak:
            // The player's own 3DS games (decrypted dumps), run by the built-in Azahar core without JIT.
            return CartridgeInfo(
                subtitle: String(localized: "Load your own 3DS games"),
                genre: "",
                symbolName: "rectangle.split.1x2.fill",
                labelColorHex: "#F25F5C",
                shell: .smoke,
                requiredProductID: ProductIdentifiers.pro,
                scoreGoal: 1_000_000,
                levelGoal: 1_000
            )
        case .gbPak, .gbcPak, .gbaPak, .dsPak, .nesPak, .snesPak, .smsPak, .ggPak, .mdPak, .pcePak, .ps1Pak:
            // One console's games, from the same library as the Game Pak.
            let pak = pakDetails ?? ("", "", "#9BBC0F", "gamecontroller.fill")
            return CartridgeInfo(
                subtitle: String(localized: "Your own \(pak.name) games"),
                genre: "",
                symbolName: pak.symbol,
                labelColorHex: pak.color,
                shell: .grey,
                requiredProductID: needsPro ? ProductIdentifiers.pro : nil,
                scoreGoal: 1_000_000,
                levelGoal: 1_000
            )
        }
    }

    // MARK: Shorthands

    /// Short description for the game selection UI.
    var subtitle: String { info.subtitle }

    /// Genre printed on the cartridge.
    var genre: String { info.genre }

    /// SF Symbol artwork printed on the cartridge label.
    var symbolName: String { info.symbolName }

    /// Cartridge label color for the cover screen carousel.
    var cartridgeColorHex: String { info.labelColorHex }

    /// The rule sets the game offers. The first one is the default.
    var modes: [GameMode] { info.modes }

    /// Whether the cartridge is playable without a purchase.
    var isFree: Bool { info.requiredProductID == nil }
}

// MARK: - Haptic Event Type

/// Identifies haptic feedback patterns for different interactions.
enum HapticEventType {
    case buttonPress          // D-Pad & action buttons
    case cartridgeInsert      // Cartridge slot-in moment
    case hingeClick           // Hinge close mechanical click
    case gameEvent            // In-game collision, line clear, etc.
}

// MARK: - Game Sound

/// Sound effects a game can raise. Games queue these with
/// `PixelGameProtocol.emit(_:)`; the frame loop plays them through `AudioManager`.
enum GameSound: Equatable, Sendable {
    // Shared
    case roundStart
    case levelUp
    case gameOver
    case powerUp
    case collision

    // Brick Breaker
    case paddleBounce
    case wallBounce
    case brickBreak
    case lifeLost
    case laserShot
    case armorHit

    // Snake
    case eat
    case bonus

    // Retro Racer
    case laneChange
    case crash
    case coin

    // Falling Blocks
    case moveTick
    case rotate
    case pieceLock
    case hardDrop
    case lineClear(lines: Int)

    // Pixel Invaders
    /// One beat of the formation's four-note march, 0...3.
    case march(step: Int)
    case explosion

    // Mine Sweep
    case reveal
    case flag

    // Maze Muncher
    case chomp

    // Frog Hop
    case hop

    // Lunar Hinge
    case thrust

    /// Whether the event is big enough to also fire the `.gameEvent` haptic.
    var isImpactful: Bool {
        switch self {
        case .collision, .crash, .lifeLost, .lineClear, .gameOver, .explosion:
            return true
        default:
            return false
        }
    }
}

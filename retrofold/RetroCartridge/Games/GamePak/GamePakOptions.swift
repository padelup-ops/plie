// GamePakOptions.swift
// RetroCartridge
//
// What the player can change while a Game Pak game is paused (the pause menu's
// GAME OPTIONS page): four save slots, fast-forward, rewind, how the picture is
// scaled and smoothed, how a game controller's face buttons map, and cheat
// codes. Settings are kept for every game; save slots and cheats per game.

import CoreGraphics
import Foundation
import GameController
import UIKit

/// How the picture fills the screen.
enum GamePakScale: String, CaseIterable, Sendable {
    /// As large as fits, at the console's shape.
    case fit
    /// The largest whole multiple of the console's pixels: every pixel the same size.
    case integer
    /// The whole screen, whatever the shape.
    case stretch

    /// The choices for a console. Not PIXEL PERFECT for the Switch: its 720 lines are more than the display has
    /// points, no whole multiple fits and nothing changed.
    static func choices(for system: PakSystem?) -> [GamePakScale] {
        system == .ns ? [.fit, .stretch] : allCases
    }

    var title: String {
        switch self {
        case .fit: return String(localized: "FIT", comment: "Game Pak picture scaling")
        case .integer: return String(localized: "PIXEL PERFECT", comment: "Game Pak picture scaling: whole multiples")
        case .stretch: return String(localized: "STRETCH", comment: "Game Pak picture scaling")
        }
    }
}

/// How the DS and 3DS screens share the display.
enum GamePakScreens: String, CaseIterable, Sendable {
    case equal
    case bigTop
    case bigBottom
    case topOnly
    case bottomOnly

    var title: String {
        switch self {
        case .equal: return String(localized: "EQUAL", comment: "DS screens: same size")
        case .bigTop: return String(localized: "BIG TOP", comment: "DS screens: top one larger")
        case .bigBottom: return String(localized: "BIG BOTTOM", comment: "DS screens: touch screen larger")
        case .topOnly: return String(localized: "TOP ONLY", comment: "DS screens: only the top one")
        case .bottomOnly: return String(localized: "TOUCH ONLY", comment: "DS screens: only the touch screen")
        }
    }

    /// The top screen's share of the display when both show.
    var topShare: CGFloat {
        switch self {
        case .bigTop: return 0.64
        case .bigBottom: return 0.36
        case .topOnly: return 1
        case .bottomOnly: return 0
        case .equal: return 0.5
        }
    }
}

/// The kind of game controller in the player's hands: it says which of its face buttons is the game's A.
enum GamePakPadType: String, CaseIterable, Sendable {
    /// Told from the controller itself (each one on its own when several are connected).
    case auto
    /// A, B, X and Y where a Nintendo console has them: A is A.
    case nintendo
    /// The same letters at other places: the button marked A is A.
    case xbox
    /// Shapes instead of letters: each button is the one at the same place on a Nintendo console
    /// (circle, on the right, is A; cross, at the bottom, is B).
    case playstation

    var title: String {
        switch self {
        case .auto: return String(localized: "AUTO", comment: "A player's controller is picked automatically")
        case .nintendo: return String(localized: "NINTENDO", comment: "Controller type")
        case .xbox: return String(localized: "XBOX", comment: "Controller type")
        case .playstation: return String(localized: "PLAYSTATION", comment: "Controller type")
        }
    }

    /// What this controller is (nil: none of the three, a generic one).
    static func told(by controller: GCController?) -> GamePakPadType? {
        guard let controller else { return nil }
        let pad = controller.extendedGamepad
        let name = (controller.productCategory + " " + (controller.vendorName ?? "")).lowercased()
        if pad is GCDualSenseGamepad || pad is GCDualShockGamepad { return .playstation }
        if pad is GCXboxGamepad { return .xbox }
        if name.contains("dualsense") || name.contains("dualshock") || name.contains("playstation") { return .playstation }
        if name.contains("xbox") { return .xbox }
        if name.contains("switch") || name.contains("joy-con") || name.contains("nintendo") { return .nintendo }
        return nil
    }

    /// The setting's value: the chosen type, or AUTO with what the connected controller is.
    static var label: String {
        let chosen = GamePakSettings.padType
        guard chosen == .auto else { return chosen.title }
        let controller = GCController.current ?? GCController.controllers().first
        guard let found = told(by: controller) else { return chosen.title }
        return chosen.title + " · " + found.title
    }

    /// The controller's face buttons go to the game by their place (its right button is A, its bottom one B)
    /// instead of by their name. iOS names a controller's buttons A, B, X and Y after what is printed on them
    /// for a Nintendo or an Xbox controller, and after their place (bottom, right, left, top) for the others.
    static func byPlace(_ pad: GCExtendedGamepad) -> Bool {
        let chosen = GamePakSettings.padType
        switch chosen == .auto ? told(by: pad.controller) : chosen {
        case .nintendo?, .xbox?: return false
        default: return true
        }
    }

    /// The four face buttons held on a controller, as the game's own.
    static func faces(of pad: GCExtendedGamepad) -> (a: Bool, b: Bool, x: Bool, y: Bool) {
        if byPlace(pad) {
            return (pad.buttonB.isPressed, pad.buttonA.isPressed, pad.buttonY.isPressed, pad.buttonX.isPressed)
        }
        return (pad.buttonA.isPressed, pad.buttonB.isPressed, pad.buttonX.isPressed, pad.buttonY.isPressed)
    }
}

/// The player's settings, the same for every game.
enum GamePakSettings {
    private static var defaults: UserDefaults { .standard }

    /// Bumped when a setting changes from the pause menu (main thread only): the on-screen buttons take it as a
    /// change and redraw at once (the settings themselves aren't observed).
    nonisolated(unsafe) static var revision = 0

    static var scale: GamePakScale {
        get { GamePakScale(rawValue: defaults.string(forKey: "gamePak.scale") ?? "") ?? .fit }
        set { defaults.set(newValue.rawValue, forKey: "gamePak.scale") }
    }

    /// How large the picture is within its place: 100, 90, 80 or 70 percent.
    static var size: Int {
        get { [100, 90, 80, 70].contains(defaults.integer(forKey: "gamePak.size")) ? defaults.integer(forKey: "gamePak.size") : 100 }
        set { defaults.set(newValue, forKey: "gamePak.size") }
    }

    static var screens: GamePakScreens {
        get { GamePakScreens(rawValue: defaults.string(forKey: "gamePak.screens") ?? "") ?? .equal }
        set { defaults.set(newValue.rawValue, forKey: "gamePak.screens") }
    }

    /// Smoothed pixels instead of sharp ones.
    static var smooth: Bool {
        get { defaults.bool(forKey: "gamePak.smooth") }
        set { defaults.set(newValue, forKey: "gamePak.smooth") }
    }

    /// Held sideways, the on-screen buttons sit beside the picture instead of over it (over it, the
    /// picture takes the whole height of the display: much bigger on a regular iPhone).
    static var padBeside: Bool {
        get { defaults.bool(forKey: "gamePak.padBeside") }
        set { defaults.set(newValue, forKey: "gamePak.padBeside") }
    }

    /// Game Boy, GBA, NES… over the whole open display with the buttons on the picture, instead of the console
    /// (screen on one side, controls on the other).
    static var fullScreen: Bool {
        get { defaults.bool(forKey: "gamePak.fullScreen") }
        set { defaults.set(newValue, forKey: "gamePak.fullScreen") }
    }

    /// Frames per second in a corner of the picture.
    static var showFPS: Bool {
        get { defaults.bool(forKey: "gamePak.fps") }
        set { defaults.set(newValue, forKey: "gamePak.fps") }
    }

    /// The order of the games on a cartridge: last played first ("recent"), A to Z ("name"), or newest added ("added").
    static let librarySorts = ["recent", "name", "added"]
    static var librarySort: String {
        get { librarySorts.contains(defaults.string(forKey: "gamePak.librarySort") ?? "") ? defaults.string(forKey: "gamePak.librarySort")! : "recent" }
        set { defaults.set(newValue, forKey: "gamePak.librarySort") }
    }
    static func sorted(_ list: [RomEntry]) -> [RomEntry] {
        switch librarySort {
        case "name": return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case "added": return list.sorted { $0.added > $1.added }
        default: return list
        }
    }

    /// Switch: the on-screen D-Pad above the left stick (instead of under it).
    static var dpadOnTop: Bool {
        get { defaults.bool(forKey: "gamePak.dpadOnTop") }
        set { defaults.set(newValue, forKey: "gamePak.dpadOnTop") }
    }

    /// Switch, on the Duo's outer display: the picture goes up to the top edge, under the camera's corner (on),
    /// or sits just below the camera (off). Either way it runs from the left edge to the right one.
    static var coverToTop: Bool {
        get { defaults.bool(forKey: "gamePak.coverToTop") }
        set { defaults.set(newValue, forKey: "gamePak.coverToTop") }
    }

    /// Switch: the game waits for the console's 60 Hz (on), or runs as fast as it can (off).
    static var switchVSync: Bool {
        get { defaults.object(forKey: "gamePak.switchVSync") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "gamePak.switchVSync") }
    }
    /// Switch: the picture's resolution, from the engine's render scale (lower is faster).
    static let switchResScales = ["0.5", "0.75", "1"]
    static var switchResScale: String {
        get { switchResScales.contains(defaults.string(forKey: "gamePak.switchResScale") ?? "") ? defaults.string(forKey: "gamePak.switchResScale")! : "1" }
        set { defaults.set(newValue, forKey: "gamePak.switchResScale") }
    }

    /// The 3DS CPU's speed, in percent of the real one: lower runs heavy games faster (some may glitch).
    static var n3dsClock: Int {
        get { [50, 75, 100].contains(defaults.integer(forKey: "gamePak.n3dsClock")) ? defaults.integer(forKey: "gamePak.n3dsClock") : 100 }
        set { defaults.set(newValue, forKey: "gamePak.n3dsClock") }
    }

    /// The 3DS is drawn by the graphics chip (Vulkan through MoltenVK), many times faster than in software.
    /// Off keeps the software renderer, for a game the graphics chip draws wrong.
    static var n3dsGPU: Bool {
        get { defaults.object(forKey: "gamePak.n3dsGPU") == nil ? true : defaults.bool(forKey: "gamePak.n3dsGPU") }
        set { defaults.set(newValue, forKey: "gamePak.n3dsGPU") }
    }

    /// Set while a 3DS game starts with the graphics chip, cleared once its pictures arrive. Still set at the next
    /// start, that start never got to a picture (RetroFold closed, or the screen stayed black): the 3DS then goes
    /// back to software by itself.
    static var n3dsGPUPending: Bool {
        get { defaults.bool(forKey: "gamePak.n3dsGPUPending") }
        set { defaults.set(newValue, forKey: "gamePak.n3dsGPUPending") }
    }

    /// How solid the on-screen buttons are, in percent: 0 (invisible, still there under the finger) to 100, in
    /// steps of 10. A value kept from before the steps of 10 (45) goes to the nearest one.
    static var padOpacity: Int {
        get {
            guard defaults.object(forKey: "gamePak.padOpacity") != nil else { return 60 }
            let stored = defaults.integer(forKey: "gamePak.padOpacity")
            return (0...100).contains(stored) ? (stored + 5) / 10 * 10 : 60
        }
        set { defaults.set(min(100, max(0, newValue)), forKey: "gamePak.padOpacity") }
    }

    /// A finger put down on an on-screen button and slid onto another lets go of the first and presses the second.
    static var slideButtons: Bool {
        get { defaults.bool(forKey: "gamePak.slideButtons") }
        set { defaults.set(newValue, forKey: "gamePak.slideButtons") }
    }

    /// Switch: the device's own motion (tilting and turning it) is player 1's controller's.
    static var gyro: Bool {
        get { defaults.bool(forKey: "gamePak.gyro") }
        set { defaults.set(newValue, forKey: "gamePak.gyro") }
    }

    /// The game's own sound (the console's clicks and chimes follow SOUND in the main menu).
    static var gameSound: Bool {
        get { defaults.object(forKey: "gamePak.gameSound") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "gamePak.gameSound") }
    }

    /// The games as the console's text list instead of a grid of tiles to touch.
    static var libraryList: Bool {
        get { defaults.bool(forKey: "gamePak.libraryList") }
        set { defaults.set(newValue, forKey: "gamePak.libraryList") }
    }

    /// The kind of controller in the player's hands (PHYSICAL CONTROLLER TYPE). The setting before it was
    /// NINTENDO or XBOX: a player who had picked XBOX keeps it.
    static var padType: GamePakPadType {
        get {
            if let stored = GamePakPadType(rawValue: defaults.string(forKey: "gamePak.padType") ?? "") { return stored }
            return defaults.string(forKey: "gamePak.buttons") == "xbox" ? .xbox : .auto
        }
        set { defaults.set(newValue.rawValue, forKey: "gamePak.padType") }
    }

    /// The on-screen buttons stay while a controller is connected.
    static var touchWithPad: Bool {
        get { defaults.bool(forKey: "gamePak.touchWithPad") }
        set { defaults.set(newValue, forKey: "gamePak.touchWithPad") }
    }

    /// Fast-forward speed when it's switched on from the menu (2 to 4); holding the fast-forward button uses it too.
    static var fastSpeed: Int {
        get { min(max(defaults.integer(forKey: "gamePak.fastSpeed"), 2), 4) }
        set { defaults.set(min(max(newValue, 2), 4), forKey: "gamePak.fastSpeed") }
    }

    /// Keeps the last seconds of play so the player can rewind (on by default; off saves a little battery).
    static var rewind: Bool {
        get { defaults.object(forKey: "gamePak.rewind") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "gamePak.rewind") }
    }
}

/// The four save slots of a game: a snapshot of the console and a small picture of the moment.
enum GamePakSlots {
    static let count = 4

    static func stateURL(_ e: RomEntry, _ slot: Int) -> URL {
        RomLibrary.folder.appendingPathComponent("slots/\(e.id).\(slot).state")
    }

    static func pictureURL(_ e: RomEntry, _ slot: Int) -> URL {
        RomLibrary.folder.appendingPathComponent("slots/\(e.id).\(slot).png")
    }

    /// When the slot was saved (nil: empty).
    static func date(_ e: RomEntry, _ slot: Int) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: stateURL(e, slot).path))?[.modificationDate] as? Date
    }

    static func save(_ state: Data, picture: CGImage?, for e: RomEntry, slot: Int) throws {
        let url = stateURL(e, slot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try state.write(to: url, options: .atomic)
        if let picture, let png = UIImage(cgImage: picture).pngData() {
            try? png.write(to: pictureURL(e, slot), options: .atomic)
        }
    }

    static func load(_ e: RomEntry, _ slot: Int) -> Data? { try? Data(contentsOf: stateURL(e, slot)) }

    static func picture(_ e: RomEntry, _ slot: Int) -> CGImage? {
        guard let data = try? Data(contentsOf: pictureURL(e, slot)) else { return nil }
        return UIImage(data: data)?.cgImage
    }

    static func deleteAll(_ e: RomEntry) {
        for s in 1...count {
            try? FileManager.default.removeItem(at: stateURL(e, s))
            try? FileManager.default.removeItem(at: pictureURL(e, s))
        }
    }

    /// "SLOT 2 · 14:05" or "SLOT 2 · EMPTY".
    static func label(_ e: RomEntry?, _ slot: Int) -> String {
        let name = String(localized: "SLOT \(slot)", comment: "Game Pak save slot")
        guard let e, let date = date(e, slot) else {
            return "\(name) · " + String(localized: "EMPTY", comment: "Game Pak save slot with nothing in it")
        }
        let f = DateFormatter()
        f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "dd/MM"
        return "\(name) · \(f.string(from: date))"
    }
}

/// A cheat code the player typed (Game Genie, GameShark, Action Replay, Code Breaker…), kept per game.
struct GamePakCheat: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var code: String
    var enabled: Bool = true

    /// The code as the cores want it: one code per line, without spaces inside.
    var lines: [String] {
        code.uppercased()
            .split(whereSeparator: { $0 == "\n" || $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

enum GamePakCheats {
    /// Sent when a game's cheats changed (object: the game's id).
    static let changed = Notification.Name("RetroFold.gamePakCheatsChanged")

    private static func url(_ id: String) -> URL { RomLibrary.folder.appendingPathComponent("cheats/\(id).json") }

    static func list(_ id: String) -> [GamePakCheat] {
        guard let data = try? Data(contentsOf: url(id)) else { return [] }
        return (try? JSONDecoder().decode([GamePakCheat].self, from: data)) ?? []
    }

    static func save(_ cheats: [GamePakCheat], for id: String) {
        let u = url(id)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(cheats) { try? data.write(to: u, options: .atomic) }
        NotificationCenter.default.post(name: changed, object: id)
    }

    static func delete(_ id: String) { try? FileManager.default.removeItem(at: url(id)) }

    /// The codes that are switched on, one per line.
    static func activeLines(_ id: String) -> [String] { list(id).filter(\.enabled).flatMap(\.lines) }
}

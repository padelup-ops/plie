// GamePakGame.swift
// RetroCartridge
//
// The Game Pak cartridge: plays the player's own Game Boy, Game Boy Color,
// Game Boy Advance, Nintendo DS, NES, Super Nintendo, Master System, Game Gear,
// Mega Drive, PC Engine and PlayStation games (see GamePakMachines.swift).
// RetroFold ships no games; the title screen lists the games the player
// imported and offers to load more.
//
// Controls: the D-Pad, A, B and START go to the game. SELECT goes to the game
// too; pressing it twice quickly opens RetroFold's pause menu (with Eject).
// A game controller adds X, Y, L and R (and L2 / R2 for the PlayStation), and
// shows the game full screen. On the open Duo, consoles with more buttons
// (Super Nintendo, Mega Drive, PlayStation) get a full on-screen pad.
// Folding pauses, as with every cartridge.
//
// The same class is the Switch Pak cartridge (`GamePakGame(type: .switchPak)`):
// it lists only the player's Switch games, run by the built-in engine without
// JIT (SwitchMachine.swift), and asks for their keys and firmware first. The
// Game Pak then leaves Switch games out.

import AVFoundation
import GameController
import GBCore
import SwiftUI
import UIKit

final class GamePakGame: PixelGameProtocol {
    var gameType: GameType = .gamePak
    var gameState: GameState = .menu {
        didSet { if gameState != oldValue { NotificationCenter.default.post(name: Self.stateChanged, object: nil) } }
    }
    /// Posted when the cartridge moves between its list of games, a game and the pause: the game isn't observable,
    /// and the views drawn over the console (the grid, the full-screen game, the pause menu) follow it at once.
    static let stateChanged = Notification.Name("RetroFold.gamePakStateChanged")
    var score: Int = 0
    var level: Int = 1
    var highScore: Int = 0
    var mode: GameMode = .standard
    var palette: GamePalette = .gamePak
    var pendingSounds: [GameSound] = []

    // MARK: - Library screen

    private(set) var games: [RomEntry] = []
    /// Switch games, played in the separate Switch app; empty (and no Switch rows at all) unless that app is installed.
    private(set) var switchGames: [SwitchGame] = []
    private var switchAvailable = false
    /// 0 is "Load a game", then the games; with the Switch app, its games and "Get Switch games" follow.
    private(set) var selection = 0
    /// The copy that plays itself behind the cartridges on the outer display (attract mode): it never asks for
    /// the Files picker.
    var isPreview = false
    private var rowCount: Int { 1 + games.count + (switchAvailable ? switchGames.count + 1 : 0) + (isSwitchPak ? 1 : 0) }
    /// Switch Pak: the step-by-step guide's page on screen (nil: the list). Its row comes after the games.
    private(set) var guidePage: Int? {
        didSet { if guidePage != oldValue { NotificationCenter.default.post(name: Self.stateChanged, object: nil) } }
    }
    private var guideRow: Int { 1 + games.count }
    /// A message under the list (an import that failed).
    var notice: String?
    /// B on a game in the list: the game waiting for A to confirm its deletion.
    private(set) var pendingDelete: RomEntry?
    /// Bumped when a game's cover changes, so the grid redraws it.
    var coverVersion = 0

    // MARK: - Console

    private var machine: GamePakMachine?
    private(set) var current: RomEntry?
    private var accumulator: TimeInterval = 0
    private(set) var image: CGImage?
    /// Buttons held on the console (on screen) and on a game controller; the game gets both.
    private var consoleHeld = Set<PakButton>()
    private var padHeld = Set<PakButton>()
    /// The controller's left stick (3DS circle pad), from -1 to 1, y up.
    private var padStick = CGPoint.zero
    private var sent = Set<PakButton>()
    private var releaseAt: [PakButton: Int] = [:]
    /// The frame each on-screen button went down on: a quick tap is let go only once the game has run two frames
    /// with it down (lifted before that, it would never reach the game).
    private var pressedAt: [PakButton: Int] = [:]
    private var frameCount = 0
    private var lastSave = Date()
    private var lastSelectTap: Date?
    private var pendingSelect: Date?
    private var padMenuHeld = Set<PakButton>()
    private var loggedFrame = false
    private var loggedSpeed = false
    /// Frames per second, measured about once a second (the Switch counts its own pictures).
    private(set) var fps = 0
    private var fpsMark: (frames: Int, at: Date) = (0, .distantPast)

    private let audio = GamePakAudio()
    private var observers: [NSObjectProtocol] = []

    // MARK: - Player options (pause menu, GAME OPTIONS)

    /// Sent by a game controller's buttons while paused, for the pause menu (object: the GameInputAction).
    static let pauseMenuInput = Notification.Name("RetroFold.gamePakPauseMenuInput")
    /// Fast-forward switched on from the menu.
    private(set) var fastForward = false
    /// The fast-forward / rewind buttons held (controller sticks pressed, or the on-screen buttons).
    private var holdFast = false
    private var holdRewind = false
    /// The save slot the menu's SAVE / LOAD STATE rows use (1 to 4).
    private(set) var slot = 1
    /// The last seconds of play, a snapshot every few frames, for rewinding.
    private var rewindBuffer: [Data] = []
    private var rewindTick = 0
    private static let rewindEvery = 10
    /// The running console takes cheat codes.
    private(set) var cheatsSupported = false
    /// A short message over the picture ("SAVED TO SLOT 2"), and until when.
    private var toast: (text: String, until: Date)?

    /// Frames run per frame of real time.
    var speed: Int { ProAccess.owned && (fastForward || holdFast) ? GamePakSettings.fastSpeed : 1 }

    /// The Switch Pak: Switch games only, and their system files.
    var isSwitchPak: Bool { gameType == .switchPak }
    /// The 3DS Pak: 3DS games only.
    var is3DSPak: Bool { gameType == .threeDSPak }
    /// Switch Pak: what is still missing before a game can start (keys, firmware, the engine), checked on reload.
    private var switchHasKeys = false
    private var switchHasFirmware = false

    /// A game controller is connected: the game shows full screen.
    static var hasController: Bool {
        // Screenshots of the on-screen buttons (CI): the simulator always has a controller.
        if UserDefaults.standard.bool(forKey: "gamepakTouchPad") { return false }
        // And the other way round (« -gamepakController YES »): the layout with a controller, without one.
        if UserDefaults.standard.bool(forKey: "gamepakController") { return true }
        return !GCController.controllers().isEmpty
    }

    /// The game is played with the controller alone: nothing to touch on screen, the game full screen. Not when
    /// the player keeps the screen's buttons with a controller (ON-SCREEN CONTROLS), nor in a Switch game where
    /// a player has the screen for controller (PLAYERS).
    var controllerOnly: Bool {
        guard Self.hasController else { return false }
        if GamePakSettings.touchWithPad { return false }
        if current?.system == .ns, SwitchEngine.isInstalled, SwitchPlayers.usesScreen { return false }
        return true
    }

    init(type: GameType = .gamePak) {
        gameType = type
        palette = type == .switchPak ? .switchPak : type == .threeDSPak ? .threeDSPak : .gamePak
        reloadLibrary()
        // The first time, the Switch Pak opens on its guide.
        if type == .switchPak && !SwitchPakGuide.seen { guidePage = 0 }
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: RomLibrary.imported, object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            self.reloadLibrary()
            // One game added: it joins the library, selected (it doesn't start). Several: the list shows them.
            if let id = n.object as? String, let i = self.games.firstIndex(where: { $0.id == id }), self.gameState == .menu {
                if n.userInfo?["play"] as? Bool == true {
                    self.start(self.games[i])
                } else {
                    self.selection = i + 1
                    self.notice = String(localized: "GAME ADDED")
                }
            } else if let id = n.object as? String, let other = RomLibrary.entries().first(where: { $0.id == id }) {
                // Added, but it belongs to the other cartridge.
                self.notice = other.system == .ns
                    ? String(localized: "SWITCH GAME ADDED: PLAY IT IN THE SWITCH PAK")
                    : other.system == .n3ds
                    ? String(localized: "3DS GAME ADDED: PLAY IT IN THE 3DS PAK")
                    : String(localized: "GAME ADDED: PLAY IT IN THE \((GameType.pak(listing: other) ?? .gbPak).rawValue.uppercased())",
                             comment: "A game added from another console's cartridge: the cartridge that lists it (GBA PAK…)")
                if !self.games.isEmpty { self.selection = 1 }
            } else if !self.games.isEmpty {
                self.selection = 1
            }
        })
        // The Switch app answered with its list of games (or the app came back to the front: it may just have been installed).
        observers.append(nc.addObserver(forName: SwitchBridge.changed, object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            self.reloadLibrary()
            if let count = n.object as? Int, self.gameState == .menu {
                self.notice = count == 0 ? String(localized: "NO SWITCH GAME FOUND IN THE SWITCH APP") : nil
                if count > 0 { self.selection = 1 + self.games.count }
            }
        })
        // Cheat codes edited from the pause menu: on at once.
        observers.append(nc.addObserver(forName: GamePakCheats.changed, object: nil, queue: .main) { [weak self] n in
            guard let self, let id = n.object as? String, id == self.current?.id, let machine = self.machine else { return }
            _ = machine.setCheats(ProAccess.owned ? GamePakCheats.activeLines(id) : [])
        })
        // Leaving the app (or locking the phone) saves the game, in case iOS closes it later, and holds it still:
        // the Switch can't draw in the background. Coming back, it carries on where it was.
        observers.append(nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.persist()
            self?.holdForBackground()
        })
        observers.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.carryOnFromBackground()
        })
        // Siri or a call takes the sound while the game stays in front: the game's sound waits for it to end.
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            guard let self, self.gameState == .playing, !self.heldInBackground else { return }
            if type == .began { self.audio.pause() } else { self.audio.resume() }
        })
        GCController.startWirelessControllerDiscovery {}
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        persist()
        audio.stop()
        machine?.close()
        if RomLibrary.running == current?.id { RomLibrary.running = nil }
    }

    func reloadLibrary() {
        let all = RomLibrary.entries()
        // Switch and 3DS games have their own cartridges (the Switch Pak, the 3DS Pak); the Game Pak keeps the rest.
        // A console's own cartridge lists only that console's games.
        games = GamePakSettings.sorted(all.filter { gameType.lists($0) })
        switchHasKeys = SwitchSystemFiles.hasKeys
        switchHasFirmware = SwitchSystemFiles.hasFirmware
        // Without the engine built in, the Game Pak can still open games in the separate Switch app.
        switchAvailable = gameType == .gamePak && SwitchBridge.isInstalled && !SwitchMachine.isAvailable
        switchGames = switchAvailable ? SwitchBridge.games : []
        selection = min(selection, rowCount - 1)
        if selection == 0, !games.isEmpty, current == nil { selection = 1 }
    }

    // MARK: - Lifecycle

    func reset() {
        // A new round of the cartridge is its library screen.
        persist()
        stopMachine()
        gameState = .menu
        reloadLibrary()
    }

    /// Held while the app is in the background (the game stays on screen, still "playing").
    private var heldInBackground = false

    /// A Switch game waiting for the last one to finish closing (tried again from update, a moment later).
    private var pendingStart: (entry: RomEntry, attempt: Int, at: Date)?

    private func holdForBackground() {
        guard gameState == .playing, !heldInBackground, let machine else { return }
        heldInBackground = true
        machine.setPaused(true)
        audio.pause()
        releaseAll()
    }

    private func carryOnFromBackground() {
        guard heldInBackground else { return }
        heldInBackground = false
        guard gameState == .playing, let machine else { return }
        accumulator = 0
        machine.setPaused(false)
        audio.resume()
    }

    func pause() {
        heldInBackground = false
        guard gameState == .playing else { return }
        gameState = .paused
        holdFast = false
        holdRewind = false
        persist()
        audio.pause()
        machine?.setPaused(true)
        releaseAll()
    }

    /// Back to the list of games (the game is saved: picking it again picks up exactly there). Used when the
    /// Duo opens on a game paused by folding, so the player can change games or carry on with A.
    func returnToLibrary() {
        guard gameState == .paused || gameState == .playing else { return }
        persist()
        stopMachine()
        gameState = .menu
        selection = 0
        reloadLibrary()
    }

    // MARK: - Touch library (the grid) and on-screen sticks

    /// Starts a game from the grid.
    func play(_ entry: RomEntry) {
        guard gameState == .menu else { return }
        start(entry)
    }

    /// Puts the grid's selection on a game.
    func select(_ entry: RomEntry) {
        if gameState == .menu, let i = games.firstIndex(where: { $0.id == entry.id }) { selection = i + 1 }
    }

    /// Deletes a game with its saves, slots and cheats.
    func deleteGame(_ entry: RomEntry) {
        RomLibrary.delete(entry)
        reloadLibrary()
        notice = String(localized: "GAME DELETED")
    }

    /// The Switch Pak's setup guide, from the grid.
    func openGuide() { guidePage = 0 }

    /// What the Switch engine still needs (keys, firmware): nil when it has both, or outside the Switch Pak.
    var switchMissing: String? {
        guard isSwitchPak else { return nil }
        if !switchHasKeys { return String(localized: "KEYS MISSING") }
        if !switchHasFirmware { return String(localized: "FIRMWARE MISSING") }
        return nil
    }

    /// The running game has sticks on screen (the Switch).
    var hasTouchSticks: Bool { current?.system == .ns || UserDefaults.standard.bool(forKey: "gamepakSticks") }

    private var touchSticks = (left: CGPoint.zero, right: CGPoint.zero)

    /// An on-screen stick moved (0: left, 1: right), from -1 to 1 with y up; zero when let go.
    func setTouchStick(_ index: Int, _ point: CGPoint) {
        if index == 0 { touchSticks.left = point } else { touchSticks.right = point }
        machine?.setSticks(left: touchSticks.left, right: touchSticks.right)
        if index == 0 && current?.system == .n3ds { machine?.setStick(Double(point.x), -Double(point.y)) }
    }

    /// Before a save is imported: back to the list (the engine closes the game), on that game's row.
    func leaveForSaveImport(_ entry: RomEntry) {
        returnToLibrary()
        if let i = games.firstIndex(where: { $0.id == entry.id }) { selection = i + 1 }
        notice = String(localized: "IMPORTING SAVE…")
    }

    func resume() {
        guard gameState == .paused else { return }
        gameState = .playing
        accumulator = 0
        machine?.setPaused(false)
        audio.resume()
    }

    /// The engine's picture count at the last frame shown, and how many new pictures were shown (the Switch's FPS).
    private var lastDrawn = 0
    private var shownFrames = 0

    /// When the game now running started: the Switch save written since then is its save.
    private var startedAt = Date()

    private func start(_ entry: RomEntry, attempt: Int = 0) {
        // The copy behind the cartridges (attract mode) previews light games only. A Switch or 3DS game would run
        // its whole engine out of sight: the engine runs one game at a time, so the game the player then picks
        // had to wait for that one to close, with its memory still held. And it never asks for the store.
        if isPreview, entry.system == .ns || entry.system == .n3ds || (entry.system.needsPro && !ProAccess.owned) { return }
        // DS and PlayStation games listed in the free Game Pak are part of RetroFold Pro, like their cartridges.
        if entry.system.needsPro, !ProAccess.check() {
            notice = String(localized: "\(entry.system.badge) GAMES COME WITH RETROFOLD PRO", comment: "Game Pak: a console of RetroFold Pro (DS, PS1)")
            return
        }
        pendingStart = nil
        stopMachine()
        startedAt = Date()
        let rom = RomLibrary.romURL(entry)
        let m: GamePakMachine?
        switch entry.system {
        case .gb: m = SameBoyMachine(rom: rom)
        case .ns: m = SwitchMachine(game: rom, title: entry.title)
        default: m = RetroCoreMachine(system: entry.system, rom: rom, saveDir: RomLibrary.saveFolder(entry))
        }
        guard let m else {
            // The last Switch game is still closing (the engine takes a moment): this one starts as soon as it's done.
            if entry.system == .ns, SwitchMachine.engineClosing, attempt < 120 {
                notice = String(localized: "CLOSING THE LAST GAME…")
                pendingStart = (entry, attempt + 1, Date().addingTimeInterval(0.25))
                return
            }
            if entry.system == .ns {
                notice = (SwitchMachine.lastError ?? String(localized: "THIS GAME CAN'T BE OPENED")) + "  ·  " + String(localized: "B: DELETE")
                return
            }
            notice = String(localized: "THIS GAME CAN'T BE OPENED") + (RetroCoreMachine.lastError.map { " (\($0))" } ?? "")
            GamePakLog.write("start failed \(entry.system.rawValue): \(notice ?? "")")
            notice = (notice ?? "") + "  ·  " + String(localized: "B: DELETE")
            return
        }
        GamePakLog.write("started \(entry.system.rawValue) \(entry.title) fps \(1 / m.frameTime) rate \(m.sampleRate)")
        if RetroCoreMachine.gpuGaveUp {
            RetroCoreMachine.gpuGaveUp = false
            toast = (String(localized: "3DS GRAPHICS: BACK TO SOFTWARE (FAST DID NOT START)"), Date().addingTimeInterval(5))
        }
        machine = m
        if let save = try? Data(contentsOf: RomLibrary.batteryURL(entry)) { m.loadBattery(save) }
        // Pick up exactly where the player left off.
        if let state = try? Data(contentsOf: RomLibrary.stateURL(entry)) { m.loadState(state) }
        current = entry
        RomLibrary.running = entry.id
        rewindBuffer.removeAll()
        fastForward = false
        holdFast = false
        holdRewind = false
        // Cheats, like rewind, fast-forward and save slots 2 to 4, come with RetroFold Pro.
        cheatsSupported = m.setCheats(ProAccess.owned ? GamePakCheats.activeLines(entry.id) : [])
        RomLibrary.markPlayed(entry)
        notice = nil
        accumulator = 0
        fps = 0
        fpsMark = (0, .distantPast)
        lastDrawn = 0
        shownFrames = 0
        gameState = .playing
        // (The copy behind the cartridges plays in silence.)
        if GamePakSettings.gameSound, !isPreview { audio.start(machine: m) }
    }

    private func stopMachine() {
        audio.stop()
        machine?.close()
        // The save folder's copy in the Files app (Saves › console › game) catches up with the game just played.
        if let played = current {
            let since = startedAt
            Task.detached(priority: .utility) { RomLibrary.mirrorSaveFolder(of: played, playedSince: since) }
        }
        machine = nil
        current = nil
        RomLibrary.running = nil
        image = nil
        consoleHeld.removeAll()
        pressedAt.removeAll()
        sent.removeAll()
    }

    /// Writes the cartridge's save and a snapshot of the console.
    func persist() {
        guard let machine, let current else { return }
        if let b = machine.battery() {
            try? b.write(to: RomLibrary.batteryURL(current), options: .atomic)
            RomLibrary.backUpSave(b, for: current)
        }
        if let s = machine.state() { try? s.write(to: RomLibrary.stateURL(current), options: .atomic) }
        lastSave = Date()
    }

    // MARK: - Frame

    func update(deltaTime: TimeInterval) {
        pollController()
        if let pending = pendingStart, Date() >= pending.at {
            pendingStart = nil
            if gameState == .menu, current == nil { start(pending.entry, attempt: pending.attempt) }
        }
        guard gameState == .playing, let machine else { return }
        // A Switch game ends by itself (quit from its menu) or stops on an error: back to the list, saying why.
        if machine.finished || machine.failure != nil {
            let why = machine.failure
            returnToLibrary()
            notice = why
            return
        }
        if let at = pendingSelect, Date() >= at {
            pendingSelect = nil
            tap(.select)
        }
        if holdRewind {
            stepBack(machine)
            return
        }
        let speed = self.speed
        accumulator += deltaTime * Double(speed)
        var frames = 0
        let cap = 3 * speed
        let keepsRewind = ProAccess.owned && GamePakSettings.rewind && machine.rewindable
        while accumulator >= machine.frameTime, frames < cap {
            accumulator -= machine.frameTime
            frames += 1
            frameCount += 1
            for (key, at) in releaseAt where at <= frameCount {
                consoleHeld.remove(key)
                releaseAt[key] = nil
            }
            sync()
            machine.runFrame()
            if keepsRewind, frameCount % Self.rewindEvery == 0, let s = machine.state() {
                rewindBuffer.append(s)
                // About 30 seconds, within some 48 MB.
                let limit = max(20, min(180, (48 << 20) / max(s.count, 1)))
                if rewindBuffer.count > limit { rewindBuffer.removeFirst(rewindBuffer.count - limit) }
            }
        }
        if accumulator > machine.frameTime * Double(cap) { accumulator = 0 }
        if frames > 0 { image = machine.makeImage() }
        // The Switch: the new pictures that reached the screen (the engine can draw more than the app shows).
        if let drawn = machine.engineFrames, drawn != lastDrawn {
            lastDrawn = drawn
            shownFrames += 1
        }
        let produced = machine.engineFrames == nil ? frameCount : shownFrames
        let now = Date()
        if now.timeIntervalSince(fpsMark.at) >= 1 {
            if fpsMark.at != .distantPast {
                let shown = Double(produced - fpsMark.frames) / now.timeIntervalSince(fpsMark.at)
                // The Switch, on a picture that stands still (a menu, a text box): there are no new pictures to
                // count, and the game runs on all the same. The counter then says how fast the game itself
                // runs, as the engine counts it, not 0.
                if machine.engineFrames != nil, shown < 5, let own = machine.gameFPS, own > shown {
                    fps = Int(own.rounded())
                } else {
                    fps = Int(shown.rounded())
                }
            }
            fpsMark = (produced, now)
        }
        if !loggedFrame, frameCount > 180 {
            loggedFrame = true
            let chip = String(cString: lr_hw_device())
            GamePakLog.write("after 3 s: picture \(image?.width ?? 0)x\(image?.height ?? 0), \(chip.isEmpty ? "drawn in software" : "drawn by \(chip)")")
        }
        if !loggedSpeed, frameCount > 900 {
            loggedSpeed = true
            GamePakLog.write("after 900 frames: \(fps) fps, \(lr_hw_frames()) pictures from the graphics chip")
        }
        if Date().timeIntervalSince(lastSave) > 20 { persist() }
    }

    /// Rewinding: back one snapshot every other frame (about five times faster than play); the game stays on the
    /// oldest moment kept once the buffer runs out.
    private func stepBack(_ machine: GamePakMachine) {
        accumulator = 0
        rewindTick += 1
        guard rewindTick % 2 == 0, let s = rewindBuffer.popLast() else { return }
        machine.loadState(s)
        machine.runFrame()
        image = machine.makeImage()
    }

    // MARK: - Player options

    /// The console can take snapshots (not the Switch or the 3DS, whose games keep their own saves).
    var canSnapshot: Bool { current.map { $0.system != .ns && $0.system != .n3ds } ?? false }

    /// Whether the game is drawn over the whole open display with buttons on it (SNES, Mega Drive, PlayStation,
    /// DS, 3DS and Switch always; the other consoles when the player picks FULL SCREEN).
    var fillsDisplay: Bool { isDS || usesFullPad || GamePakSettings.fullScreen }

    /// The SETTINGS page for the running game, in short sections.
    var optionSections: [PauseMenuSection] {
        var display: [PauseMenuItem] = []
        if !isDS && !usesFullPad { display.append(.layout) }
        // Only what changes something: the DS and 3DS screens have their own setting (DS SCREENS), and a Switch
        // game's picture, larger than the display, is always smoothed.
        if !isDS { display += [.scale, .size] }
        if current?.system != .ns { display.append(.smooth) }
        if isDS { display.append(.screens) }
        if current?.system == .ns && !DeviceKind.isPad { display.append(.coverPicture) }
        if !fillsDisplay { display.append(.screen) }
        var controls: [PauseMenuItem] = []
        if fillsDisplay { controls += [.pad, .opacity] }
        controls.append(.slide)
        if current?.system == .ns { controls.append(.stickLayout) }
        // The device's own motion, where the engine takes it.
        if (machine as? SwitchMachine)?.takesMotion == true { controls.append(.gyro) }
        // What only matters with a controller in hand shows with one connected.
        if Self.hasController { controls += [.buttons, .touchWithPad] }
        if cheatsSupported { controls.append(.cheats) }
        // Switch: which controller each of the four players holds.
        let players: [PauseMenuItem] = (machine as? SwitchMachine)?.takesPlayers == true ? PauseMenuItem.players : []
        var more: [PauseMenuItem] = []
        if current?.system != .ns { more.append(.speed) }
        if machine?.rewindable ?? false { more.append(.rewind) }
        more.append(.fps)
        if current?.system == .ns { more.append(.importSave) }
        // The engine's own settings, used when the game starts.
        var engine: [PauseMenuItem] = []
        if current?.system == .ns { engine += [.vsync, .resolution] }
        if current?.system == .n3ds { engine += [.graphics3DS, .cpuClock] }
        more.insert(contentsOf: engine, at: 0)
        return [
            PauseMenuSection(title: String(localized: "DISPLAY", comment: "Settings section"), items: display),
            PauseMenuSection(title: String(localized: "CONTROLS", comment: "Settings section"), items: controls),
            PauseMenuSection(title: String(localized: "PLAYERS", comment: "Settings section: Switch players' controllers"), items: players),
            PauseMenuSection(title: String(localized: "SOUND", comment: "Settings section"), items: [.gameSound]),
            PauseMenuSection(title: String(localized: "MORE", comment: "Settings section"), items: more),
        ].filter { !$0.items.isEmpty }
    }

    /// The PICTURE setting as it applies to the running console (PIXEL PERFECT is FIT for a Switch game).
    private var pictureScale: GamePakScale {
        GamePakScale.choices(for: current?.system).contains(GamePakSettings.scale) ? GamePakSettings.scale : .fit
    }

    /// Every settings row, in order.
    var optionItems: [PauseMenuItem] { optionSections.flatMap(\.items) + [.back] }

    /// What each GAME OPTIONS row shows at its end.
    var optionValues: [PauseMenuItem: String] {
        let on = String(localized: "ON"), off = String(localized: "OFF")
        let cheats = current.map { GamePakCheats.list($0.id) } ?? []
        // Without RetroFold Pro, its rows say so; pressing one opens the store.
        let pro = ProAccess.owned ? nil : String(localized: "RETROFOLD PRO")
        return [
            .player1: "< \(SwitchPlayers.label(0)) >",
            .player2: "< \(SwitchPlayers.label(1)) >",
            .player3: "< \(SwitchPlayers.label(2)) >",
            .player4: "< \(SwitchPlayers.label(3)) >",
            .saveState: "< " + String(localized: "SLOT \(slot)", comment: "Game Pak save slot") + " >",
            .loadState: "< \(GamePakSlots.label(current, slot)) >",
            .speed: pro ?? "< \(fastForward ? "\(GamePakSettings.fastSpeed)X" : off) >",
            .rewind: pro ?? "< \(GamePakSettings.rewind ? on : off) >",
            .scale: "< \(pictureScale.title) >",
            .size: "< \(GamePakSettings.size)% >",
            .screens: "< \(GamePakSettings.screens.title) >",
            .smooth: "< \(GamePakSettings.smooth ? String(localized: "SMOOTH") : String(localized: "SHARP")) >",
            .layout: "< \(GamePakSettings.fullScreen ? String(localized: "FULL SCREEN") : String(localized: "CONSOLE")) >",
            .pad: "< \(GamePakSettings.padBeside ? String(localized: "BESIDE GAME") : String(localized: "OVER GAME")) >",
            .opacity: "< \(GamePakSettings.padOpacity)% >",
            .slide: "< \(GamePakSettings.slideButtons ? on : off) >",
            .gyro: "< \(GamePakSettings.gyro ? on : off) >",
            .gameSound: "< \(GamePakSettings.gameSound ? on : off) >",
            .fps: "< \(GamePakSettings.showFPS ? on : off) >",
            .buttons: "< \(GamePakPadType.label) >",
            .touchWithPad: "< \(GamePakSettings.touchWithPad ? on : off) >",
            .importSave: String(localized: "FILES"),
            .stickLayout: "< \(GamePakSettings.dpadOnTop ? String(localized: "D-PAD FIRST") : String(localized: "STICK FIRST")) >",
            .coverPicture: "< \(GamePakSettings.coverToTop ? String(localized: "TO THE TOP") : String(localized: "BELOW CAMERA")) >",
            .vsync: "< \(GamePakSettings.switchVSync ? on : off) >",
            .resolution: "< \(Int((Double(GamePakSettings.switchResScale) ?? 1) * 720))P >",
            .cpuClock: "< \(GamePakSettings.n3dsClock)% >",
            .graphics3DS: "< \(GamePakSettings.n3dsGPU ? String(localized: "FAST", comment: "3DS graphics drawn by the graphics chip") : String(localized: "SOFTWARE", comment: "3DS graphics drawn in software")) >",
            .cheats: pro ?? (cheats.isEmpty ? String(localized: "ADD")
                : String(localized: "\(cheats.filter(\.enabled).count)/\(cheats.count) ON", comment: "Cheats switched on out of all")),
        ]
    }

    /// Left / right (step) or A (confirm) on a GAME OPTIONS row. True when something changed.
    func changeOption(_ item: PauseMenuItem, by step: Int, confirm: Bool) -> Bool {
        switch item {
        case .saveState:
            if confirm { return saveSlot() }
            // Slot 1 is free; the other three come with RetroFold Pro.
            guard ProAccess.check() else { return false }
            slot = (slot - 1 + step + GamePakSlots.count) % GamePakSlots.count + 1
        case .loadState:
            if confirm { return loadSlot() }
            guard ProAccess.check() else { return false }
            slot = (slot - 1 + step + GamePakSlots.count) % GamePakSlots.count + 1
        case .speed:
            guard ProAccess.check() else { return false }
            // OFF, 2X, 3X, 4X.
            let steps = [1, 2, 3, 4]
            let now = fastForward ? GamePakSettings.fastSpeed : 1
            let next = steps[((steps.firstIndex(of: now) ?? 0) + (confirm ? 1 : step) + steps.count) % steps.count]
            fastForward = next > 1
            if next > 1 { GamePakSettings.fastSpeed = next }
        case .rewind:
            guard ProAccess.check() else { return false }
            GamePakSettings.rewind.toggle()
            if !GamePakSettings.rewind { rewindBuffer.removeAll() }
        case .scale:
            let all = GamePakScale.choices(for: current?.system)
            let i = all.firstIndex(of: pictureScale) ?? 0
            GamePakSettings.scale = all[(i + (confirm ? 1 : step) + all.count) % all.count]
        case .size:
            let all = [100, 90, 80, 70]
            let i = all.firstIndex(of: GamePakSettings.size) ?? 0
            GamePakSettings.size = all[(i + (confirm ? 1 : step) + all.count) % all.count]
        case .screens:
            let all = GamePakScreens.allCases
            let i = all.firstIndex(of: GamePakSettings.screens) ?? 0
            GamePakSettings.screens = all[(i + (confirm ? 1 : step) + all.count) % all.count]
        case .smooth:
            GamePakSettings.smooth.toggle()
        case .layout:
            GamePakSettings.fullScreen.toggle()
        case .pad:
            GamePakSettings.padBeside.toggle()
        case .opacity:
            // 0 to 100 in steps of 10, round and round.
            GamePakSettings.padOpacity = (GamePakSettings.padOpacity + (confirm ? 1 : step) * 10 + 110) % 110
        case .slide:
            GamePakSettings.slideButtons.toggle()
        case .gyro:
            GamePakSettings.gyro.toggle()
        case .gameSound:
            GamePakSettings.gameSound.toggle()
            machine?.setGameSound(GamePakSettings.gameSound)
            if !GamePakSettings.gameSound {
                audio.stop()
            } else if let machine {
                audio.start(machine: machine)
                if gameState == .paused { audio.pause() }
            }
        case .fps:
            GamePakSettings.showFPS.toggle()
        case .stickLayout:
            GamePakSettings.dpadOnTop.toggle()
        case .coverPicture:
            GamePakSettings.coverToTop.toggle()
        case .vsync:
            GamePakSettings.switchVSync.toggle()
            nextStartToast()
        case .resolution:
            let all = GamePakSettings.switchResScales
            let i = all.firstIndex(of: GamePakSettings.switchResScale) ?? all.count - 1
            GamePakSettings.switchResScale = all[(i + (confirm ? 1 : step) + all.count) % all.count]
            nextStartToast()
        case .graphics3DS:
            GamePakSettings.n3dsGPU.toggle()
            nextStartToast()
        case .cpuClock:
            let all = [50, 75, 100]
            let i = all.firstIndex(of: GamePakSettings.n3dsClock) ?? 2
            GamePakSettings.n3dsClock = all[(i + (confirm ? 1 : step) + all.count) % all.count]
            nextStartToast()
        case .buttons:
            let all = GamePakPadType.allCases
            let i = all.firstIndex(of: GamePakSettings.padType) ?? 0
            GamePakSettings.padType = all[(i + (confirm ? 1 : step) + all.count) % all.count]
        case .touchWithPad:
            GamePakSettings.touchWithPad.toggle()
        case .player1, .player2, .player3, .player4:
            SwitchPlayers.cycle(PauseMenuItem.players.firstIndex(of: item) ?? 0, by: confirm ? 1 : step)
        default:
            return false
        }
        GamePakSettings.revision &+= 1
        return true
    }

    /// The engine reads its settings when a game starts.
    private func nextStartToast() {
        toast = (String(localized: "APPLIES THE NEXT TIME THE GAME STARTS"), Date().addingTimeInterval(2.2))
    }

    /// Saves the console into the chosen slot, with a picture of the moment.
    @discardableResult
    func saveSlot() -> Bool {
        if !ProAccess.owned { slot = 1 }
        guard canSnapshot, let machine, let current, let s = machine.state() else { return false }
        do { try GamePakSlots.save(s, picture: image, for: current, slot: slot) } catch { return false }
        toast = (String(localized: "SAVED TO SLOT \(slot)", comment: "Game Pak save slot"), Date().addingTimeInterval(1.6))
        return true
    }

    /// Puts the console back where the chosen slot was saved.
    @discardableResult
    func loadSlot() -> Bool {
        if !ProAccess.owned { slot = 1 }
        guard canSnapshot, let machine, let current, let s = GamePakSlots.load(current, slot) else { return false }
        machine.loadState(s)
        rewindBuffer.removeAll()
        image = machine.makeImage()
        toast = (String(localized: "LOADED SLOT \(slot)", comment: "Game Pak save slot"), Date().addingTimeInterval(1.6))
        return true
    }

    /// The on-screen fast-forward and rewind buttons (held).
    func holdFastForward(_ down: Bool) { holdFast = down && gameState == .playing && current?.system != .ns && ProAccess.owned }
    func holdRewinding(_ down: Bool) {
        holdRewind = down && gameState == .playing && canRewind
    }
    /// Rewinding is possible for the running game (for the on-screen button): with RetroFold Pro.
    var canRewind: Bool { ProAccess.owned && (machine?.rewindable ?? false) && GamePakSettings.rewind }
    /// Fast-forward is possible (for the on-screen button): with RetroFold Pro.
    var canFastForward: Bool { ProAccess.owned }

    /// Sends the game the buttons held on the console and on the controller.
    private func sync() {
        guard let machine else { return }
        let held = consoleHeld.union(padHeld)
        for b in held.subtracting(sent) { machine.set(b, true) }
        for b in sent.subtracting(held) { machine.set(b, false) }
        sent = held
        // 3DS: the circle pad follows the controller's stick, or the D-Pad (most 3DS games walk with the circle pad).
        if current?.system == .n3ds {
            var x = Double(padStick.x), y = -Double(padStick.y)
            if held.contains(.left) { x = -1 } else if held.contains(.right) { x = 1 }
            if held.contains(.up) { y = -1 } else if held.contains(.down) { y = 1 }
            machine.setStick(x, y)
        }
    }

    // MARK: - Drawing

    /// The shape of the console's screen (width / height): the running game's own, or a wide list.
    var screenAspect: CGFloat {
        if gameState != .menu, let machine, machine.displayAspect > 0 { return Self.testAspect ?? machine.displayAspect }
        return 4 / 3
    }
    /// Simulator tests (« -gamepakAspect 1.7778 »): the picture drawn at a Switch game's shape, to check the wide
    /// layouts without a Switch game.
    private static let testAspect: CGFloat? = {
        let value = UserDefaults.standard.double(forKey: "gamepakAspect")
        return value > 0 ? CGFloat(value) : nil
    }()

    /// Where the picture goes in a canvas of the given size (centered, as large as fits, at the console's shape).
    func pictureRect(in size: CGSize) -> CGRect {
        let aspect = Self.testAspect ?? machine.map { $0.displayAspect > 0 ? $0.displayAspect : 160 / 144 } ?? 160 / 144
        var w = min(size.width, size.height * aspect), h = w / aspect
        switch pictureScale {
        case .stretch where gameState != .menu:
            w = size.width
            h = size.height
        case .integer where gameState != .menu:
            // The largest whole multiple of the console's lines that fits.
            let lines = machine?.pixelSize.height ?? 144
            if lines > 0 {
                let k = (min(size.height, size.width / aspect) / lines).rounded(.down)
                if k >= 1 { h = lines * k; w = h * aspect }
            }
        default:
            break
        }
        if gameState != .menu, GamePakSettings.size < 100 {
            let k = CGFloat(GamePakSettings.size) / 100
            w *= k
            h *= k
        }
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    func render(context: inout GraphicsContext, size: CGSize) {
        render(context: &context, size: size, fps: true)
    }

    /// `fps`: with the frames per second in the picture's corner (on the console's screen). A game that takes
    /// the whole display writes them over the display instead (PakFPSCorner), where nothing cuts them off.
    func render(context: inout GraphicsContext, size: CGSize, fps showsFPS: Bool) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        if gameState != .menu, let image {
            let rect = pictureRect(in: size)
            context.withCGContext { cg in
                // Switch pictures are larger than the screen: smoothed. Older consoles: sharp pixels.
                cg.interpolationQuality = current?.system == .ns || GamePakSettings.smooth ? .medium : .none
                cg.saveGState()
                cg.translateBy(x: 0, y: rect.minY * 2 + rect.height)
                cg.scaleBy(x: 1, y: -1)
                cg.draw(image, in: rect)
                cg.restoreGState()
            }
            drawOverlay(context: &context, size: size, picture: rect, fps: showsFPS)
            return
        }
        if gameState != .menu, let current {
            drawLoading(current, context: &context, size: size)
            return
        }
        if isSwitchPak, let guidePage {
            SwitchPakGuide.draw(page: guidePage, context: &context, size: size)
            return
        }
        drawLibrary(context: &context, size: size)
    }

    /// While a game starts (a Switch or 3DS game takes a few seconds before its first picture).
    private func drawLoading(_ entry: RomEntry, context: inout GraphicsContext, size: CGSize) {
        let u = min(size.width, size.height) / 20
        let dots = String(repeating: ".", count: Int(Date().timeIntervalSinceReferenceDate * 2) % 4)
        // A long title wraps (up to three lines) instead of running off the screen.
        let title = context.resolve(Text(entry.title.uppercased()).font(.pixel(u * 0.9, bold: true)).foregroundColor(.white))
        let box = CGSize(width: size.width * 0.9, height: u * 3.6)
        let fits = title.measure(in: box)
        context.draw(title, in: CGRect(x: (size.width - fits.width) / 2, y: size.height / 2 - u * 0.2 - fits.height,
                                       width: fits.width, height: fits.height))
        context.draw(Text(String(localized: "LOADING") + dots).font(.pixel(u * 0.7)).foregroundColor(.white.opacity(0.6)),
                     at: CGPoint(x: size.width / 2, y: size.height / 2 + u * 0.6))
    }

    /// Over the picture while playing: fast-forward / rewind marks, frames per second and the last save message.
    private func drawOverlay(context: inout GraphicsContext, size: CGSize, picture: CGRect, fps showsFPS: Bool) {
        guard gameState == .playing else { return }
        let u = min(size.width, size.height) / 20
        if showsFPS && GamePakSettings.showFPS {
            // In the picture's own corner (the console's screen is a plain rectangle), clear of a CRT style's
            // darkened and curved corner, with the ink of the on-screen buttons and as see-through as they are.
            let text = Text("\(fps) FPS").font(.pixel(u * 0.6, bold: true)).foregroundColor(PadInk.label)
            let box = CGRect(x: picture.minX + u * 0.8, y: picture.minY + u * 0.7, width: u * 3.6, height: u * 1.1)
            let pill = Path(roundedRect: box, cornerRadius: box.height / 2)
            var ink = context
            ink.opacity = PadInk.fade
            ink.fill(pill, with: .color(PadInk.fill(false)))
            ink.stroke(pill, with: .color(PadInk.edge), lineWidth: 1)
            ink.draw(text, at: CGPoint(x: box.midX, y: box.midY))
        }
        var mark: String?
        if holdRewind { mark = "◀◀" } else if speed > 1 { mark = "▶▶ \(speed)X" }
        if let mark {
            context.draw(Text(mark).font(.pixel(u * 0.8, bold: true)).foregroundColor(.white.opacity(0.85)),
                         at: CGPoint(x: size.width - u * 0.6, y: u * 0.9), anchor: .trailing)
        }
        if let toast, toast.until > Date() {
            let text = Text(toast.text).font(.pixel(u * 0.75, bold: true)).foregroundColor(.white)
            let box = CGRect(x: size.width * 0.15, y: size.height - u * 2.6, width: size.width * 0.7, height: u * 1.6)
            context.fill(Path(roundedRect: box, cornerRadius: u * 0.3), with: .color(.black.opacity(0.7)))
            context.draw(text, at: CGPoint(x: box.midX, y: box.midY))
        }
    }

    private func drawLibrary(context: inout GraphicsContext, size: CGSize) {
        let u = min(size.width, size.height) / 20
        let green = isSwitchPak ? Color(hex: "#9FE7FF") : is3DSPak ? Color(hex: "#FFD6DD") : Color(hex: "#9CFFB8")
        var y = u * 1.4
        let heading: String = isSwitchPak ? "SWITCH PAK" : is3DSPak ? "3DS PAK"
            : gameType.pakDetails.map { $0.name.uppercased() + " PAK" } ?? "GAME PAK"
        context.draw(Text(heading).font(.pixel(u * 1.3, bold: true)).foregroundColor(green),
                     at: CGPoint(x: size.width / 2, y: y))
        y += u * 1.6
        let subtitle: String
        if isSwitchPak {
            subtitle = String(localized: "YOUR OWN SWITCH GAMES, WITHOUT JIT")
        } else if is3DSPak {
            subtitle = String(localized: "YOUR OWN 3DS GAMES, WITHOUT JIT")
        } else if let pak = gameType.pakDetails {
            subtitle = String(localized: "YOUR OWN \(pak.name.uppercased()) GAMES") + "  ·  " + pak.files
        } else {
            subtitle = String(localized: "YOUR OWN GAMES, FROM GAME BOY TO PLAYSTATION")
        }
        context.draw(Text(subtitle).font(.pixel(u * 0.58)).foregroundColor(green.opacity(0.6)),
                     at: CGPoint(x: size.width / 2, y: y))
        if isSwitchPak {
            // What the engine needs, from the player's own console.
            y += u * 1.1
            let keys = switchHasKeys ? String(localized: "KEYS OK") : String(localized: "KEYS MISSING")
            let firmware = switchHasFirmware ? String(localized: "FIRMWARE OK") : String(localized: "FIRMWARE MISSING")
            let ready = switchHasKeys && switchHasFirmware
            context.draw(Text("\(keys)  ·  \(firmware)").font(.pixel(u * 0.55, bold: !ready))
                            .foregroundColor(ready ? green.opacity(0.6) : Color(hex: "#FFB703")),
                         at: CGPoint(x: size.width / 2, y: y))
        }
        y += u * 1.8
        let load = isSwitchPak ? String(localized: "+ ADD KEYS, FIRMWARE OR GAMES") : String(localized: "+ LOAD GAMES")
        var rows = [load] + games.map { gameType.pakSystems != nil ? $0.title.uppercased() : "\($0.system.badge)  \($0.title.uppercased())" }
        if switchAvailable {
            rows += switchGames.map { "NS  \($0.titleName.uppercased())" }
            rows.append(String(localized: "+ GET SWITCH GAMES"))
        }
        if isSwitchPak { rows.append(SwitchPakGuide.row.label) }
        let visible = max(1, Int((size.height - y - u * 3.2) / (u * 1.5)))
        let first = max(0, min(selection - visible / 2, rows.count - visible))
        for (i, row) in rows.enumerated().dropFirst(first).prefix(visible) {
            let selected = i == selection
            let label = (selected ? "▶ " : "  ") + row
            context.draw(Text(label).font(.pixel(u * 0.8, bold: selected)).foregroundColor(selected ? green : green.opacity(0.55)),
                         at: CGPoint(x: u * 1.2, y: y), anchor: .leading)
            y += u * 1.5
        }
        let deleting = pendingDelete.map { String(localized: "DELETE \($0.title.uppercased())?  A: YES   B: NO") }
        let foot = deleting ?? notice ?? (isSwitchPak && selection == guideRow
            ? SwitchPakGuide.row.hint
            : isSwitchPak && !SwitchMachine.isAvailable
            ? String(localized: "THE SWITCH ENGINE IS NOT IN THIS BUILD")
            : isSwitchPak && !switchHasKeys
            ? String(localized: "PRESS A, THEN PICK YOUR PROD.KEYS AND TITLE.KEYS")
            : isSwitchPak && !switchHasFirmware
            ? String(localized: "PRESS A, THEN PICK YOUR FIRMWARE FOLDER OR .ZIP")
            : isSwitchPak && games.isEmpty
            ? String(localized: "PRESS A, THEN PICK YOUR .NSP, .NSZ, .XCI OR .NRO FILES")
            : is3DSPak && !PakSystem.n3ds.isInstalled
            ? String(localized: "THE 3DS ENGINE IS NOT IN THIS BUILD")
            : is3DSPak && games.isEmpty
            ? String(localized: "PRESS A, THEN PICK YOUR DECRYPTED .3DS, .CXI OR .3DSX FILES")
            : selection > games.count
            ? String(localized: "A: OPEN IN THE SWITCH APP")
            : games.isEmpty
            ? String(localized: "PRESS A, THEN PICK YOUR GAME FILES IN FILES")
            : String(localized: "A: PLAY   B: DELETE   SELECT: EJECT"))
        context.draw(Text(foot.uppercased()).font(.pixel(u * 0.55, bold: deleting != nil))
                        .foregroundColor(notice == nil && deleting == nil ? green.opacity(0.5) : Color(hex: "#FFB703")),
                     at: CGPoint(x: size.width / 2, y: size.height - u * 1.2))
    }

    // MARK: - Touch (DS)

    /// A touch on the picture (canvas coordinates), for the DS touch screen.
    func touch(at point: CGPoint?, in size: CGSize) {
        guard gameState == .playing, let machine, machine.hasTouch else { return }
        guard let point else {
            machine.touch(x: 0, y: 0, pressed: false)
            return
        }
        let rect = pictureRect(in: size)
        let px = machine.pixelSize
        let x = Int(((point.x - rect.minX) / rect.width * px.width).rounded(.down))
        let y = Int(((point.y - rect.minY) / rect.height * px.height).rounded(.down))
        machine.touch(x: min(max(x, 0), Int(px.width) - 1), y: min(max(y, 0), Int(px.height) - 1), pressed: true)
    }

    var acceptsTouch: Bool { gameState == .playing && (machine?.hasTouch ?? false) }

    // MARK: - DS on the open Duo

    /// A DS game is running: the open Duo shows its two screens big, like a real DS.
    var isDS: Bool { current?.system == .nds || current?.system == .n3ds }

    /// A game whose console has more buttons than the Game Boy's: the open Duo shows it with a full pad.
    var usesFullPad: Bool { current?.system.needsFullPad ?? false }

    /// The running game's console, for the names printed on the on-screen buttons.
    var currentSystem: PakSystem? { current?.system }

    /// The DS picture split into its top screen and its touch screen.
    func dsScreens() -> (top: CGImage, bottom: CGImage)? {
        guard let image, image.height >= 2 else { return nil }
        let h = image.height / 2
        // The 3DS's touch screen (320 wide) sits in the middle under its wider top screen (400).
        let inset = current?.system == .n3ds ? image.width / 10 : 0
        guard let top = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: h)),
              let bottom = image.cropping(to: CGRect(x: inset, y: h, width: image.width - inset * 2, height: h)) else { return nil }
        return (top, bottom)
    }

    /// A touch on the DS touch screen, from 0 to 1 across and down (nil: released).
    func touchDS(_ p: CGPoint?) {
        guard gameState == .playing, let machine, machine.hasTouch else { return }
        let px = machine.pixelSize
        guard let p else {
            machine.touch(x: 0, y: 0, pressed: false)
            return
        }
        let inset = current?.system == .n3ds ? 0.1 : 0
        let x = Int((inset + min(max(p.x, 0), 0.999) * (1 - inset * 2)) * px.width)
        let y = Int(px.height / 2 + min(max(p.y, 0), 0.999) * px.height / 2)
        machine.touch(x: x, y: y, pressed: true)
    }

    /// The on-screen buttons of the big DS layout (every button, L / R / X / Y included).
    func overlayButton(_ b: PakButton, _ down: Bool) {
        guard gameState == .playing else { return }
        press(b, down)
    }

    /// A button on the console goes down or up. Down: the game gets it from the next frame. Up: right away if the
    /// game already ran two frames with it, else as soon as it has.
    private func press(_ b: PakButton, _ down: Bool) {
        if down {
            releaseAt[b] = nil
            consoleHeld.insert(b)
            pressedAt[b] = frameCount
        } else if let at = pressedAt.removeValue(forKey: b), frameCount - at < 2 {
            releaseAt[b] = at + 2
        } else {
            releaseAt[b] = nil
            consoleHeld.remove(b)
        }
    }

    // MARK: - Console input

    func handleInput(action: GameInputAction) {
        switch gameState {
        case .menu:
            menuInput(action)
        case .paused:
            if action == .buttonStartPressed { resume() }
        case .playing:
            playInput(action)
        case .gameOver:
            break
        }
    }

    private func menuInput(_ action: GameInputAction) {
        if let page = guidePage {
            guideInput(action, page: page)
            return
        }
        let count = rowCount
        // Deleting a game: A confirms, any other button cancels (letting go of a button, such as the B that
        // asked, changes nothing).
        if let e = pendingDelete {
            switch action {
            case .buttonAReleased, .buttonBReleased, .dpadUpReleased, .dpadDownReleased, .dpadLeftReleased, .dpadRightReleased:
                return
            default: break
            }
            pendingDelete = nil
            if action == .buttonAPressed { deleteGame(e) }
            return
        }
        if isSwitchPak, selection == guideRow, action == .buttonAPressed || action == .buttonStartPressed {
            guidePage = 0
            return
        }
        switch action {
        case .dpadUpPressed:
            selection = (selection - 1 + count) % count
            notice = nil
        case .dpadDownPressed:
            selection = (selection + 1) % count
            notice = nil
        case .buttonBPressed:
            if selection >= 1 && selection <= games.count {
                notice = nil
                pendingDelete = games[selection - 1]
            }
        case .buttonAPressed, .buttonStartPressed:
            // The copy behind the cartridges only starts a game of the library: nothing that leaves the app.
            guard !isPreview || (selection >= 1 && selection <= games.count) else { break }
            if selection == 0 {
                if action == .buttonAPressed && !isPreview { NotificationCenter.default.post(name: RomLibrary.importRequested, object: nil) }
            } else if selection <= games.count {
                start(games[selection - 1])
            } else if selection - games.count - 1 < switchGames.count {
                // Played in the Switch app: RetroFold only opens it on that game.
                SwitchBridge.play(switchGames[selection - games.count - 1])
            } else {
                SwitchBridge.requestGames()
            }
        default: break
        }
    }

    /// The guide: right, down or A turn the page; left or up go back; B closes it, and A on the last page.
    private func guideInput(_ action: GameInputAction, page: Int) {
        let last = SwitchPakGuide.pages.count - 1
        switch action {
        case .dpadRightPressed, .dpadDownPressed, .buttonAPressed, .buttonStartPressed:
            if page >= last { closeGuide() } else { guidePage = page + 1 }
        case .dpadLeftPressed, .dpadUpPressed:
            guidePage = max(0, page - 1)
        case .buttonBPressed:
            closeGuide()
        default: break
        }
    }

    private func closeGuide() {
        guidePage = nil
        SwitchPakGuide.seen = true
        // Back on the first thing to do: adding the files.
        selection = 0
    }

    private func playInput(_ action: GameInputAction) {
        func hold(_ b: PakButton, _ down: Bool) { press(b, down) }
        switch action {
        case .dpadUpPressed: hold(.up, true)
        case .dpadUpReleased: hold(.up, false)
        case .dpadDownPressed: hold(.down, true)
        case .dpadDownReleased: hold(.down, false)
        case .dpadLeftPressed: hold(.left, true)
        case .dpadLeftReleased: hold(.left, false)
        case .dpadRightPressed: hold(.right, true)
        case .dpadRightReleased: hold(.right, false)
        case .buttonAPressed: hold(.a, true)
        case .buttonAReleased: hold(.a, false)
        case .buttonBPressed: hold(.b, true)
        case .buttonBReleased: hold(.b, false)
        case .buttonStartPressed: tap(.start)
        case .buttonSelectPressed: selectTapped()
        default: break
        }
    }

    /// START and SELECT are pills without a release: a short press of a few frames.
    private func tap(_ b: PakButton) {
        consoleHeld.insert(b)
        releaseAt[b] = frameCount + 6
    }

    /// SELECT once: the game's Select. Twice quickly: RetroFold's pause menu.
    /// `sends`: a single tap goes to the game as SELECT / − (not when the game reads that button by itself).
    func selectTapped(sends: Bool = true) {
        let now = Date()
        if let last = lastSelectTap, now.timeIntervalSince(last) < 0.4 {
            lastSelectTap = nil
            pendingSelect = nil
            pause()
            return
        }
        lastSelectTap = now
        pendingSelect = sends ? now.addingTimeInterval(0.4) : nil
    }

    private func releaseAll() {
        consoleHeld.removeAll()
        padHeld.removeAll()
        releaseAt.removeAll()
        pressedAt.removeAll()
        sync()
    }

    // MARK: - Game controller

    /// Reads the connected controller every frame: in a game, every button goes to it (Xbox / PlayStation
    /// layouts: the bottom face button is B and the right one A, as on Nintendo hardware positions);
    /// in the library, the D-Pad and A / B pick a game. Double-tapping the Options / Select button pauses.
    private func pollController() {
        // In a Switch game the first player's own controller (the others have theirs: SwitchPlayers); anywhere
        // else, whichever controller is in use.
        let inSwitchGame = gameState == .playing && current?.system == .ns && SwitchEngine.isInstalled
        var found: GCExtendedGamepad?
        // The machine reads this controller by itself: here it only opens and drives the menus.
        var menusOnly = false
        if inSwitchGame, (machine as? SwitchMachine)?.takesPlayers == true {
            let assigned = SwitchPlayers.assigned()
            found = assigned[0]?.extendedGamepad
            // The screen's buttons are another player's: the first player's controller must not mix with them.
            if SwitchPlayers.screenPlayer != 0 { menusOnly = true }
            // The first player has the screen: any player's controller pauses the game.
            if found == nil {
                found = assigned.compactMap { $0?.extendedGamepad }.first
                menusOnly = true
            }
        } else if inSwitchGame {
            found = SwitchPlayers.first
        } else {
            found = GCController.current?.extendedGamepad ?? GCController.controllers().first?.extendedGamepad
        }
        guard let pad = found else {
            if !padHeld.isEmpty { padHeld.removeAll() }
            padStick = .zero
            return
        }
        var held = Set<PakButton>()
        // 3DS in play: the left stick is the circle pad, apart from the D-Pad. Switch: the machine takes the
        // sticks from the controller itself, and the D-Pad stays the D-Pad.
        let stickApart = gameState == .playing && current?.system == .n3ds
        let folded = !(stickApart || inSwitchGame)
        padStick = stickApart ? CGPoint(x: CGFloat(pad.leftThumbstick.xAxis.value), y: CGFloat(pad.leftThumbstick.yAxis.value)) : .zero
        let dx = pad.dpad.xAxis.value + (folded ? pad.leftThumbstick.xAxis.value : 0)
        let dy = pad.dpad.yAxis.value + (folded ? pad.leftThumbstick.yAxis.value : 0)
        if dy > 0.5 { held.insert(.up) }
        if dy < -0.5 { held.insert(.down) }
        if dx < -0.5 { held.insert(.left) }
        if dx > 0.5 { held.insert(.right) }
        // A, B, X and Y as the game's own, whatever the controller (PHYSICAL CONTROLLER TYPE).
        let faces = GamePakPadType.faces(of: pad)
        if faces.a { held.insert(.a) }
        if faces.b { held.insert(.b) }
        if faces.x { held.insert(.x) }
        if faces.y { held.insert(.y) }
        // Pressing the sticks: the right one fast-forwards, the left one rewinds, while held.
        let r3 = pad.rightThumbstickButton?.isPressed ?? false
        let l3 = pad.leftThumbstickButton?.isPressed ?? false
        // The PlayStation has its own L2 and R2: the triggers. Elsewhere, shoulders and triggers are L and R.
        let triggersAreL2R2 = current?.system == .psx || current?.system == .ns || current?.system == .n3ds
        if pad.leftShoulder.isPressed || (!triggersAreL2R2 && pad.leftTrigger.isPressed) { held.insert(.l) }
        if pad.rightShoulder.isPressed || (!triggersAreL2R2 && pad.rightTrigger.isPressed) { held.insert(.r) }
        if triggersAreL2R2 && pad.leftTrigger.isPressed { held.insert(.l2) }
        if triggersAreL2R2 && pad.rightTrigger.isPressed { held.insert(.r2) }
        if pad.buttonMenu.isPressed { held.insert(.start) }
        let options = pad.buttonOptions?.isPressed ?? false

        switch gameState {
        case .playing:
            if options && !padMenuHeld.contains(.select) { selectTapped(sends: !menusOnly) }
            padHeld = menusOnly ? [] : held
            holdFastForward(r3)
            holdRewinding(l3)
        case .paused:
            if held.contains(.start) && !padMenuHeld.contains(.start) { resume() }
            padHeld.removeAll()
            // The pause menu, from the controller.
            let pressed = held.subtracting(padMenuHeld)
            let moves: [(PakButton, GameInputAction)] = [(.up, .dpadUpPressed), (.down, .dpadDownPressed),
                                                         (.left, .dpadLeftPressed), (.right, .dpadRightPressed),
                                                         (.a, .buttonAPressed), (.b, .buttonBPressed)]
            for (b, action) in moves where pressed.contains(b) {
                NotificationCenter.default.post(name: Self.pauseMenuInput, object: action)
            }
        case .menu:
            let pressed = held.subtracting(padMenuHeld)
            if pressed.contains(.up) { menuInput(.dpadUpPressed) }
            if pressed.contains(.down) { menuInput(.dpadDownPressed) }
            if pressed.contains(.a) { menuInput(.buttonAPressed) }
            if pressed.contains(.b) { menuInput(.buttonBPressed) }
            if pressed.contains(.start) { menuInput(.buttonStartPressed) }
        case .gameOver:
            break
        }
        padMenuHeld = held
        if options { padMenuHeld.insert(.select) }
    }
}

// MARK: - Sound

/// The console's sound, pulled from the core by the audio thread.
final class GamePakAudio {
    private let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private let lock = NSLock()
    private var source: GamePakMachine?
    private let scratch = UnsafeMutablePointer<Int16>.allocate(capacity: 16384)

    deinit {
        stop()
        scratch.deallocate()
    }

    func start(machine: GamePakMachine) {
        stop()
        lock.lock(); source = machine; lock.unlock()
        guard GamePakSettings.gameSound else { return }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: machine.sampleRate, channels: 2) else { return }
        let buf = scratch
        let n = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, abl -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(abl)
            let frames = Int(frameCount)
            var got = 0
            if let self {
                self.lock.lock()
                if let m = self.source { got = m.readAudio(buf, min(frames, 8192)) }
                self.lock.unlock()
            }
            for (c, b) in list.enumerated() {
                guard let out = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
                for i in 0..<frames {
                    out[i] = i < got ? Float(buf[i * 2 + min(c, 1)]) / 32768 : 0
                }
            }
            return noErr
        }
        node = n
        engine.attach(n)
        engine.connect(n, to: engine.mainMixerNode, format: format)
        try? engine.start()
    }

    func pause() { engine.pause() }
    func resume() { if node != nil { try? engine.start() } }

    func stop() {
        engine.stop()
        if let node { engine.detach(node) }
        node = nil
        lock.lock(); source = nil; lock.unlock()
    }
}

/// A small log in Documents (gamepak-log.txt), read by the CI test of the Game Pak.
enum GamePakLog {
    static func write(_ line: String) {
        guard ShotMode.shot != nil else { return }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("gamepak-log.txt")
        let text = "\(Date()) \(line)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(text.utf8))
            try? h.close()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
        print("GAMEPAK", line)
    }

    /// Simulator tests: a picture of the app taken by the app itself, a moment after a step (simctl's own arrives
    /// seconds late). Saved as Documents/snap-<name>.png.
    static func snap(_ name: String, after delay: Double = 0.8) {
        guard ShotMode.shot != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            MainActor.assumeIsolated {
                let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                guard let window = windows.max(by: { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height })
                else { return }
                let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                    _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("snap-\(name).png")
                try? image.pngData()?.write(to: url)
                write("snap \(name)")
            }
        }
    }
}

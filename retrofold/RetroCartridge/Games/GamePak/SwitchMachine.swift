// SwitchMachine.swift
// RetroCartridge
//
// The Nintendo Switch in the Game Pak, without a JIT. The engine (RFSwitchCore.framework) is Texel's: MeloNX (a
// Ryujinx fork) compiled ahead of time, with an AArch64 interpreter in place of the JIT, so nothing is generated
// while a game runs (see retrofold/switch-core/README.md; free software, GNU GPL v3). The engine runs the game on
// its own threads, draws with Vulkan through MoltenVK, plays its own sound, and hands each finished picture back
// to us, which the Game Pak shows like any other console's.
//
// RetroFold ships no keys, firmware or games: the player adds prod.keys (and title.keys), the firmware and their
// games from their own console, through "Load a game".

import CommonCrypto
import CoreGraphics
import CoreMotion
import Darwin
import Foundation
import GameController
import Metal
import os
import QuartzCore
import UIKit

// MARK: - The engine

/// The engine's C entry points, looked up once in the embedded framework.
final class SwitchEngine: @unchecked Sendable {
    typealias ErrorHandler = @convention(c) (UnsafePointer<CChar>?) -> Void
    typealias FrameHandler = @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<UInt8>?, Int32, Int32, Int32) -> Void
    typealias Run = @convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafePointer<CChar>,
                                      UnsafeMutableRawPointer, Int32, Int32, UnsafeMutableRawPointer?, UInt64,
                                      UnsafeMutableRawPointer, FrameHandler, ErrorHandler) -> Int32

    private static var path: String { (Bundle.main.privateFrameworksPath ?? "") + "/RFSwitchCore.framework/RFSwitchCore" }
    static var isInstalled: Bool { FileManager.default.fileExists(atPath: path) }
    static let shared = Result { try SwitchEngine() }

    let prepare: @convention(c) () -> Int32
    let run: Run
    let stop: @convention(c) () -> Void
    let pause: @convention(c) (Int32) -> Void
    let frames: @convention(c) () -> Int64
    let input: @convention(c) (Int64, Int32, Int32, Int32, Int32) -> Void
    let touch: (@convention(c) (Int32, UnsafePointer<Int32>?) -> Void)?
    let volume: (@convention(c) (Float) -> Void)?
    /// The game's own frame rate, times 100 (-1 without a game); engines built before it lack it.
    let gameFps: (@convention(c) () -> Int64)?
    /// The game's text entry: the engine calls the handler registered here, RetroFold answers with the reply.
    let keyboardHandler: (@convention(c) (UnsafeMutableRawPointer?) -> Void)?
    let keyboardReply: (@convention(c) (UnsafePointer<CChar>?, Int32) -> Void)?
    /// Two to four players (engines built before them lack both): how many hold a controller, and each one's
    /// buttons and sticks (player 0 is the first, the same pad as `input`).
    let players: (@convention(c) (Int32) -> Void)?
    let inputPlayer: (@convention(c) (Int32, Int64, Int32, Int32, Int32, Int32) -> Void)?
    /// The device's motion for player 1's controller (engines built before it lack it): on or off, the
    /// acceleration in g, the rotation in degrees a second.
    let motion: (@convention(c) (Int32, Float, Float, Float, Float, Float, Float) -> Void)?
    /// The installed firmware's version, as UTF-8 text in the buffer: its length, or 0 (no firmware, keys that
    /// can't read it, or a game running). Takes the data folder and MoltenVK's path, as a game does.
    let firmwareVersion: (@convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafeMutablePointer<UInt8>, Int32) -> Int32)?
    /// A game update's version (« 1.2.0 »), the same way: the data folder, MoltenVK's path, then the update's file.
    let updateVersion: (@convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafeMutablePointer<UInt8>, Int32) -> Int32)?
    /// The interpreter's counters since the engine was loaded (engines built before them lack them): the game's
    /// instructions run so far, and the nanoseconds its threads have spent running them.
    let cpuInstructions: (@convention(c) () -> UInt64)?
    let cpuBusy: (@convention(c) () -> UInt64)?

    private init() throws {
        guard let image = dlopen(Self.path, RTLD_NOW | RTLD_LOCAL) else { throw CocoaError(.executableLoad) }
        func symbol<T>(_ name: String) throws -> T {
            guard let address = dlsym(image, name) else { throw CocoaError(.executableLink) }
            return unsafeBitCast(address, to: T.self)
        }
        func optional<T>(_ name: String) -> T? { dlsym(image, name).map { unsafeBitCast($0, to: T.self) } }
        prepare = try symbol("texel_switch_prepare")
        run = try symbol("texel_switch_run_with_display")
        stop = try symbol("texel_switch_stop")
        pause = try symbol("texel_switch_pause")
        frames = try symbol("texel_switch_frames")
        input = try symbol("texel_switch_input")
        touch = optional("texel_switch_touch")
        volume = optional("texel_switch_volume")
        gameFps = optional("texel_switch_game_fps")
        keyboardHandler = optional("texel_switch_keyboard_handler")
        keyboardReply = optional("texel_switch_keyboard_reply")
        players = optional("texel_switch_players")
        inputPlayer = optional("texel_switch_input_player")
        motion = optional("texel_switch_motion")
        firmwareVersion = optional("texel_switch_firmware_version")
        updateVersion = optional("texel_switch_update_version")
        cpuInstructions = optional("texel_switch_cpu_insns")
        cpuBusy = optional("texel_switch_cpu_busy_ns")
    }
}

// MARK: - Motion (GYRO)

/// GYRO: the device's own motion (Core Motion) is player 1's controller's, for the games that are aimed or
/// steered by moving the console. Sent a hundred times a second, in the axes of the display as it is held
/// (x to its right, y to its top, z out of it), the way MeloNX feeds its gamepads from the phone held sideways:
/// the acceleration (gravity included) with z turned round, the rotation with y and z turned round.
final class SwitchMotion: @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let send: @convention(c) (Int32, Float, Float, Float, Float, Float, Float) -> Void
    private let lock = NSLock()
    private var running = false
    /// How the display is held, looked up on the main thread five times a second.
    private var orientation = UIInterfaceOrientation.portrait
    private var samples = 0
    /// The orientation and the size of the display the game is on, as last seen: when either changes (the device
    /// turned, the iPhone Duo opened or closed), the controller's sensor starts again from rest.
    private var pose = ""
    /// Until then nothing is sent but « at rest »: the engine drops what it had worked out of the old pose.
    private var restUntil = Date.distantPast
    /// On the iPhone Duo, whose two displays don't face the same way: Core Motion is given the game's window and
    /// measures along the display in use, turned as it is held (`deviceMotionBody`). Elsewhere it measures along
    /// the device, and `orientation` turns that to the display.
    private var followsWindow = false

    init(send: @escaping @convention(c) (Int32, Float, Float, Float, Float, Float, Float) -> Void) {
        self.send = send
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
    }

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start() {
        lock.lock(); defer { lock.unlock() }
        guard !running, manager.isDeviceMotionAvailable else { return }
        running = true
        samples = 0
        pose = ""
        restUntil = .distantPast
        followsWindow = false
        beginUpdates()
    }

    private func beginUpdates() {
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.lock.lock()
            let on = self.running
            let held = self.followsWindow ? .portrait : self.orientation
            let refresh = self.samples % 20 == 0
            let resting = Date() < self.restUntil
            self.samples &+= 1
            self.lock.unlock()
            guard on else { return }
            if refresh { self.lookUpOrientation() }
            if resting {
                self.send(0, 0, 0, 0, 0, 0, 0)
                return
            }
            let a = (x: motion.gravity.x + motion.userAcceleration.x, y: motion.gravity.y + motion.userAcceleration.y,
                     z: motion.gravity.z + motion.userAcceleration.z)
            let r = motion.rotationRate
            // From the device's own axes (x to the right and y to the top of the display held upright) to the
            // display's as it is held now.
            let t: (ax: Double, ay: Double, rx: Double, ry: Double)
            switch held {
            case .landscapeRight: t = (-a.y, a.x, -r.y, r.x)
            case .landscapeLeft: t = (a.y, -a.x, r.y, -r.x)
            case .portraitUpsideDown: t = (-a.x, -a.y, -r.x, -r.y)
            default: t = (a.x, a.y, r.x, r.y)
            }
            let degrees = 180 / Double.pi
            // The display stands for the Switch's own screen: x to its right, y to its top, z out of it. The
            // engine takes a gamepad's sensor in its own axes (x to the right, y out of the pad's face, z towards
            // the player, and the acceleration as what holds the pad up): y and z change places. Up to 1.0.20
            // they didn't, and turning the phone left turned the game right whenever it was held more flat than
            // upright (and tilting it left steered right).
            self.send(1, Float(-t.ax), Float(-a.z), Float(t.ay), Float(t.rx * degrees), Float(r.z * degrees), Float(-t.ry * degrees))
        }
    }

    func stop() {
        lock.lock()
        let was = running
        running = false
        lock.unlock()
        guard was else { return }
        manager.stopDeviceMotionUpdates()
        // The controller's sensor goes back to rest.
        send(0, 0, 0, 0, 0, 0, 0)
    }

    private func lookUpOrientation() {
        DispatchQueue.main.async { [weak self] in
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            guard let self, let held = scene?.effectiveGeometry.interfaceOrientation, held != .unknown else { return }
            let view = scene?.keyWindow ?? scene?.windows.first
            let window = view?.bounds.size ?? .zero
            let pose = "\(held.rawValue) \(Int(min(window.width, window.height)))x\(Int(max(window.width, window.height)))"
            let isDuo = DeviceKind.isDuo(display: window)
            self.lock.lock()
            self.orientation = held
            // Not at the very first look (the game just started), except to give Core Motion the Duo's window.
            let moved = pose != self.pose && (!self.pose.isEmpty || isDuo)
            if moved { self.restUntil = Date().addingTimeInterval(0.25) }
            self.pose = pose
            let restarts = moved && self.running
            if restarts { self.followsWindow = isDuo }
            self.lock.unlock()
            guard restarts else { return }
            // Turned, opened or closed: Core Motion starts again too, along the display now in use.
            self.manager.stopDeviceMotionUpdates()
            self.manager.deviceMotionBody = isDuo ? view : nil
            self.beginUpdates()
        }
    }
}

// MARK: - Players (two to four controllers)

/// Which controller each player of a Switch game holds. A player is on AUTO (the connected controllers in the
/// order iOS lists them, after those picked for another player), on a controller picked from that list, or, for
/// players 2 to 4, OFF. Player 1 without a controller plays on the screen's buttons.
enum SwitchPlayers {
    static let count = 4
    static let auto = 0, off = -1, touch = -2

    /// The player's choice: `auto`, `off`, `touch` (the on-screen buttons), or n for the nth connected controller.
    static func choice(_ player: Int) -> Int {
        let value = UserDefaults.standard.integer(forKey: "switch.player\(player + 1)")
        return player == 0 && value == off ? auto : value
    }

    /// The connected controllers a Switch game can be played with.
    static func controllers() -> [GCController] { GCController.controllers().filter { $0.extendedGamepad != nil } }

    /// Each player's controller (nil: none), from the choices and what is connected now.
    static func assigned() -> [GCController?] {
        let all = controllers()
        var result = [GCController?](repeating: nil, count: count)
        var free = Array(all.indices)
        // The controllers picked for a player first.
        for player in 0..<count {
            let picked = choice(player) - 1
            if let at = free.firstIndex(of: picked) { result[player] = all[picked]; free.remove(at: at) }
        }
        // Then the players on AUTO, in order (as is a player whose controller is gone, or was picked twice).
        for player in 0..<count where result[player] == nil && choice(player) != off && choice(player) != touch {
            guard let next = free.first else { break }
            result[player] = all[next]
            free.removeFirst()
        }
        return result
    }

    /// The first player's controller in a Switch game (nil: the screen's buttons).
    static var first: GCExtendedGamepad? { assigned()[0]?.extendedGamepad }

    /// The player who picked the on-screen buttons (TOUCH), if any.
    static var touchPlayer: Int? { (0..<count).first { choice($0) == touch } }

    /// The player the on-screen buttons belong to: the one who picked them, else the first player (who plays
    /// with them alone without a controller, and with both when ON-SCREEN CONTROLS is on).
    static var screenPlayer: Int { touchPlayer ?? 0 }

    /// The on-screen buttons are a player's controller: one picked them, or the first player has no other.
    static var usesScreen: Bool { touchPlayer != nil || assigned()[0] == nil }

    /// A controller's name, short: "DUALSENSE", "XBOX", "PRO CONTROLLER"…
    static func name(_ controller: GCController) -> String {
        var name = (controller.vendorName ?? "").uppercased()
        for end in [" WIRELESS CONTROLLER", " CONTROLLER"] where name.hasSuffix(end) && name.count > end.count {
            name.removeLast(end.count)
        }
        return name.isEmpty ? String(localized: "CONTROLLER") : String(name.prefix(14))
    }

    /// What a player's row shows: "AUTO · DUALSENSE", "2 · XBOX", "AUTO · TOUCH", "OFF"…
    static func label(_ player: Int) -> String {
        let all = controllers(), picked = choice(player)
        if picked == off { return String(localized: "OFF") }
        if picked == touch { return String(localized: "TOUCH", comment: "Player 1 has no controller: the on-screen buttons") }
        if picked >= 1, picked <= all.count { return "\(picked) · \(name(all[picked - 1]))" }
        let held = assigned()[player].map(name)
            ?? (player == 0 && touchPlayer == nil ? String(localized: "TOUCH", comment: "Player 1 has no controller: the on-screen buttons")
                            : String(localized: "NONE", comment: "This player has no controller"))
        return String(localized: "AUTO", comment: "A player's controller is picked automatically") + " · " + held
    }

    /// The row's title: PLAYER 1 to PLAYER 4.
    static func title(_ player: Int) -> String {
        String(localized: "PLAYER \(player + 1)", comment: "Settings: which controller this Switch player holds")
    }

    /// The next choice (or the one before): AUTO, TOUCH, each connected controller, then OFF for players 2 to 4.
    /// The screen has one set of buttons: the player who takes it takes it from whoever had it.
    static func cycle(_ player: Int, by step: Int) {
        let connected = controllers().count
        let options = [auto, touch] + (connected > 0 ? Array(1...connected) : []) + (player > 0 ? [off] : [])
        let at = options.firstIndex(of: choice(player)) ?? 0
        let next = options[((at + step) % options.count + options.count) % options.count]
        if next == touch {
            for other in 0..<count where other != player && choice(other) == touch {
                UserDefaults.standard.set(auto, forKey: "switch.player\(other + 1)")
            }
        }
        UserDefaults.standard.set(next, forKey: "switch.player\(player + 1)")
    }
}

// MARK: - Text entry (a game's keyboard)

/// When a game asks for text (a name, a message…), the engine calls `show` from its own thread: kind 0 is the
/// full-screen keyboard (the game waits for the answer), kind 1 an inline one (the game carries on), kind 2 the
/// inline one closing by itself. RetroFold shows iOS's keyboard in an alert and answers kinds 0 and 1, once.
enum SwitchKeyboard {
    typealias Show = @convention(c) (Int32, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafePointer<CChar>?,
                                     UnsafePointer<CChar>?, Int32, Int32, Int32) -> Void

    nonisolated(unsafe) static let show: Show = { kind, header, subtitle, guide, initial, _, maxLength, mode in
        // The engine frees the strings when this returns: copied first.
        func text(_ p: UnsafePointer<CChar>?) -> String { p.map { String(cString: $0) } ?? "" }
        let request = (kind: kind, header: text(header), subtitle: text(subtitle), guide: text(guide),
                       initial: text(initial), max: Int(maxLength), mode: mode)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if request.kind == 2 {
                    open?.dismiss(animated: true)
                    open = nil
                    return
                }
                present(header: request.header, subtitle: request.subtitle, guide: request.guide,
                        initial: request.initial, max: request.max, mode: request.mode)
            }
        }
    }

    @MainActor private static weak var open: UIAlertController?

    private static func reply(_ text: String?, accepted: Bool) {
        guard let engine = try? SwitchEngine.shared.get(), let send = engine.keyboardReply else { return }
        if let text { text.withCString { send($0, accepted ? 1 : 0) } } else { send(nil, accepted ? 1 : 0) }
    }

    @MainActor private static func present(header: String, subtitle: String, guide: String, initial: String, max: Int, mode: Int32) {
        open?.dismiss(animated: false)
        let alert = UIAlertController(title: header.isEmpty ? String(localized: "ENTER TEXT") : header,
                                      message: subtitle.isEmpty ? nil : subtitle, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = initial
            field.placeholder = guide
            field.clearButtonMode = .whileEditing
            field.autocorrectionType = .no
            // The Switch keyboard's modes: 1 numbers only, 2 plain Latin letters.
            field.keyboardType = mode == 1 ? .numberPad : mode == 2 ? .asciiCapable : .default
        }
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in
            reply(initial, accepted: false)
        })
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak alert] _ in
            var text = alert?.textFields?.first?.text ?? ""
            if max > 0, text.count > max { text = String(text.prefix(max)) }
            reply(text, accepted: true)
        })
        guard let top = topController() else { reply(initial, accepted: false); return }
        open = alert
        top.present(alert, animated: true)
    }

    @MainActor private static func topController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}

// MARK: - System files (from the player's own Switch)

enum SwitchSystemFiles {
    /// The engine's data folder: keys in system/, firmware in bis/system/Contents/registered, saves and caches.
    static var dataDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Switch", isDirectory: true)
    }
    static var keysURL: URL { dataDirectory.appendingPathComponent("system/prod.keys") }
    static var titleKeysURL: URL { dataDirectory.appendingPathComponent("system/title.keys") }
    static var firmwareFolder: URL { dataDirectory.appendingPathComponent("bis/system/Contents/registered", isDirectory: true) }

    static var hasKeys: Bool { FileManager.default.fileExists(atPath: keysURL.path) }

    // MARK: Versions (shown in the Switch Pak's menu)

    /// The firmware each generation of master key came with (master_key_00 is 1.0.0's…).
    private static let keyGenerations = ["1.0.0", "3.0.0", "3.0.1", "4.0.0", "5.0.0", "6.0.0", "6.2.0", "7.0.0", "8.1.0", "9.0.0",
                                         "9.1.0", "12.1.0", "13.0.0", "14.0.0", "15.0.0", "16.0.0", "17.0.0", "18.0.0", "19.0.0",
                                         "20.0.0", "21.0.0"]

    /// The keys' version: the firmware their newest master key came with (« 19.0.0+ »: that firmware and the
    /// ones after it, up to the next key). nil: no prod.keys, or none of these keys in it.
    static var keysVersion: String? {
        guard let data = try? Data(contentsOf: keysURL), data.count <= 4 << 20, let text = String(data: data, encoding: .utf8) else { return nil }
        return keysVersion(in: text)
    }

    /// The same, from the text of a keys file.
    static func keysVersion(in text: String) -> String? {
        var newest = -1
        for line in text.split(whereSeparator: \.isNewline) {
            let pair = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            guard pair.count == 2, pair[0].hasPrefix("master_key_"), pair[1].contains(where: { $0 != "0" }),
                  let index = Int(pair[0].dropFirst("master_key_".count), radix: 16) else { continue }
            newest = max(newest, index)
        }
        guard newest >= 0 else { return nil }
        return newest < keyGenerations.count ? keyGenerations[newest] + "+"
            : String(localized: "GENERATION \(newest + 1)", comment: "Switch keys newer than the known firmware versions")
    }

    /// What tells one set of system files from another: the firmware's folder and the keys, by date.
    static var versionStamp: String {
        func date(_ url: URL) -> Int {
            Int(((try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast).timeIntervalSince1970)
        }
        return "\(date(firmwareFolder))-\(date(keysURL))"
    }

    /// The installed firmware's version as last read (see readFirmwareVersion), if the files haven't changed since.
    static var knownFirmwareVersion: String? {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: "switch.firmwareStamp") == versionStamp ? defaults.string(forKey: "switch.firmwareVersion") : nil
    }

    /// Asks the engine for the installed firmware's version (« 19.0.1 ») and remembers it. nil: no firmware, keys
    /// that can't read it, an engine built before it could tell, or a game running. Takes a second or two the
    /// first time: not for the main thread.
    static func readFirmwareVersion() -> String? {
        if let known = knownFirmwareVersion { return known }
        guard hasFirmware, hasKeys, !SwitchSaves.engineBusy, let engine = try? SwitchEngine.shared.get(),
              let read = engine.firmwareVersion else { return nil }
        let stamp = versionStamp
        let vulkan = (Bundle.main.privateFrameworksPath ?? "") + "/MoltenVK.framework/MoltenVK"
        var buffer = [UInt8](repeating: 0, count: 64)
        let count = buffer.withUnsafeMutableBufferPointer { read(dataDirectory.path, vulkan, $0.baseAddress!, Int32($0.count)) }
        guard count > 0, let version = String(bytes: buffer.prefix(Int(count)), encoding: .utf8) else { return nil }
        UserDefaults.standard.set(version, forKey: "switch.firmwareVersion")
        UserDefaults.standard.set(stamp, forKey: "switch.firmwareStamp")
        return version
    }
    static var hasFirmware: Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: firmwareFolder.path)) ?? []).contains { $0.hasSuffix(".nca") }
    }

    enum Failure: LocalizedError {
        case notKeys, notFirmware(Int), noKeysYet
        var errorDescription: String? {
            switch self {
            case .notKeys: return String(localized: "THIS ISN'T A SWITCH KEYS FILE")
            case .notFirmware: return String(localized: "THIS ISN'T SWITCH FIRMWARE")
            case .noKeysYet: return String(localized: "ADD YOUR PROD.KEYS FIRST, THEN THE FIRMWARE")
            }
        }
    }

    /// prod.keys or title.keys: a short text file of `name = hex` lines.
    static func isKeysFile(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return name == "prod.keys" || name == "title.keys"
    }

    static func installKeys(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        guard data.count <= 4 << 20, let text = String(data: data, encoding: .utf8) else { throw Failure.notKeys }
        let title = url.lastPathComponent.lowercased() == "title.keys"
        let valid = text.split(whereSeparator: \.isNewline).contains { line in
            let pair = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, pair[1].allSatisfy(\.isHexDigit) else { return false }
            return title ? pair[0].count == 32 && pair[1].count == 32 : pair[0] == "header_key" && pair[1].count == 64
        }
        guard valid else { throw Failure.notKeys }
        let destination = title ? titleKeysURL : keysURL
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var target = destination
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    /// Whether a folder holds a firmware dump (a system update has a couple of hundred .nca files), also one
    /// level down or more (a folder with the firmware's own folder inside).
    static func isFirmwareFolder(_ url: URL) -> Bool {
        let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var count = 0, seen = 0
        while let item = walker?.nextObject() as? URL, seen < 5000 {
            seen += 1
            if item.lastPathComponent.lowercased().hasSuffix(".nca") { count += 1 }
            if count >= 50 { return true }
        }
        return false
    }

    /// Whether a .zip holds a firmware dump.
    static func isFirmwareZip(_ data: Data) -> Bool {
        var count = 0
        zipEntries(data) { name, _, _, _, _ in if name.lowercased().hasSuffix(".nca") { count += 1 } }
        return count >= 50
    }

    /// Installs the way MeloNX's ContentManager.InstallFirmware does: every .nca (".cnmt" dropped from its name)
    /// becomes `registered/<name>.nca/00`. Written to a fresh folder first, so a bad source keeps the old firmware.
    static func installFirmware(folder: URL? = nil, zip: Data? = nil, files: [URL] = []) throws {
        guard hasKeys else { throw Failure.noKeysYet }
        let fm = FileManager.default
        let staging = dataDirectory.appendingPathComponent("bis/system/Contents/firmware-staging", isDirectory: true)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        func target(_ path: String) -> URL? {
            var parts = path.replacingOccurrences(of: ".cnmt", with: "").split(separator: "/").map(String.init)
            if parts.last == "00" { parts.removeLast() }
            guard let name = parts.last, name.lowercased().hasSuffix(".nca"), !name.hasPrefix("."),
                  !parts.contains("__MACOSX") else { return nil }
            return staging.appendingPathComponent(name, isDirectory: true).appendingPathComponent("00")
        }
        var count = 0
        // The .nca files picked one by one in Files (all of them selected at once).
        for item in files {
            guard let out = target(item.lastPathComponent) else { continue }
            try fm.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: item, to: out)
            count += 1
        }
        if let folder {
            let items = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
            while let item = items?.nextObject() as? URL {
                guard (try? item.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
                      let out = target(String(item.path.dropFirst(folder.path.count))) else { continue }
                try fm.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: item, to: out)
                count += 1
            }
        } else if let zip {
            var failure: Error?
            zipEntries(zip) { name, method, start, csize, _ in
                guard failure == nil, let out = target(name) else { return }
                let chunk = zip.subdata(in: start..<(start + csize))
                let bytes: Data?
                switch method {
                case 0: bytes = chunk
                case 8: bytes = try? (chunk as NSData).decompressed(using: .zlib) as Data
                default: bytes = nil
                }
                guard let bytes else { failure = Failure.notFirmware(count); return }
                do {
                    try fm.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try bytes.write(to: out)
                    count += 1
                } catch { failure = error }
            }
            if let failure { throw failure }
        }
        guard count >= 50 else { throw Failure.notFirmware(count) }
        let registered = firmwareFolder
        try? fm.removeItem(at: registered)
        try fm.createDirectory(at: registered.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: staging, to: registered)
        var folderURL = registered
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folderURL.setResourceValues(values)
    }

    /// Walks a .zip's central directory without copying it: name, method, data offset, sizes.
    private static func zipEntries(_ data: Data, _ body: (String, Int, Int, Int, Int) -> Void) {
        let n = data.count
        guard n >= 22 else { return }
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let b = raw.bindMemory(to: UInt8.self)
            func u16(_ o: Int) -> Int { o + 1 < n ? Int(b[o]) | Int(b[o + 1]) << 8 : 0 }
            func u32(_ o: Int) -> Int { o + 3 < n ? u16(o) | u16(o + 2) << 16 : 0 }
            var eocd = -1
            var i = n - 22
            while i >= max(0, n - 66_000) {
                if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 5, b[i + 3] == 6 { eocd = i; break }
                i -= 1
            }
            guard eocd >= 0 else { return }
            var p = u32(eocd + 16)
            for _ in 0..<u16(eocd + 10) {
                guard p + 46 <= n, u32(p) == 0x02014B50 else { break }
                let method = u16(p + 10), csize = u32(p + 20), usize = u32(p + 24)
                let nlen = u16(p + 28), elen = u16(p + 30), clen = u16(p + 32), local = u32(p + 42)
                let name = String(decoding: UnsafeBufferPointer(rebasing: b[(p + 46)..<min(n, p + 46 + nlen)]), as: UTF8.self)
                p += 46 + nlen + elen + clen
                guard !name.hasSuffix("/"), !name.contains(".."), local + 30 <= n, u32(local) == 0x04034B50 else { continue }
                let start = local + 30 + u16(local + 26) + u16(local + 28)
                guard start + csize <= n else { continue }
                body(name, method, start, csize, usize)
            }
        }
    }
}

// MARK: - The console

/// The latest picture from the engine's render thread (only the newest is kept).
private final class SwitchFrames: @unchecked Sendable {
    private let lock = NSLock()
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private var latest: CGImage?
    private var flip = (x: false, y: false)
    private var received = 0
    private var changed = 0
    private var lastPrint: UInt64 = 0

    /// How many pictures the game has drawn so far.
    var count: Int { lock.withLock { received } }
    /// How many of them differ from the one before: what the player actually sees move. The engine hands over a
    /// picture at every screen refresh, and counts the game's frames it dropped, so both say 60 when the game is slower.
    var distinct: Int { lock.withLock { changed } }

    /// A 64 × 64 grid of the picture's pixels, hashed (FNV-1a): enough to tell a new frame from a repeat.
    private static func fingerprint(_ pixels: UnsafePointer<UInt8>, width: Int, height: Int) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let words = UnsafeRawPointer(pixels)
        for gy in 0..<64 {
            let row = (gy * height / 64) * width
            for gx in 0..<64 {
                let value = words.loadUnaligned(fromByteOffset: (row + gx * width / 64) * 4, as: UInt32.self)
                hash = (hash ^ UInt64(value)) &* 0x100_0000_01b3
            }
        }
        return hash
    }

    func receive(_ pixels: UnsafePointer<UInt8>, width: Int32, height: Int32, flags: Int32) {
        guard width > 0, height > 0, width <= 4096, height <= 4096 else { return }
        let stride = Int(width) * 4
        let data = Data(bytes: pixels, count: stride * Int(height))
        let bgra = flags & 1 != 0
        let info = CGBitmapInfo(rawValue: (bgra ? CGBitmapInfo.byteOrder32Little : CGBitmapInfo.byteOrder32Big).rawValue
                                | (bgra ? CGImageAlphaInfo.noneSkipFirst : CGImageAlphaInfo.noneSkipLast).rawValue)
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: Int(width), height: Int(height), bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: stride, space: colorSpace, bitmapInfo: info, provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return }
        let print = Self.fingerprint(pixels, width: Int(width), height: Int(height))
        lock.withLock {
            latest = image; flip = (flags & 2 != 0, flags & 4 != 0); received += 1
            if print != lastPrint { changed += 1; lastPrint = print }
        }
    }

    var image: (CGImage, flipX: Bool, flipY: Bool)? {
        lock.withLock { latest.map { ($0, flip.x, flip.y) } }
    }
}

final class SwitchMachine: GamePakMachine, @unchecked Sendable {
    /// Why the last game couldn't start or stopped (for the Game Pak's notice).
    nonisolated(unsafe) static var lastError: String?
    /// Whether this build carries the engine.
    static var isAvailable: Bool { SwitchEngine.isInstalled }

    let frameTime: TimeInterval = 1.0 / 60
    /// The engine plays its own sound; the Game Pak's audio path gets nothing from it.
    let sampleRate: Double = 48_000
    let pixelSize = CGSize(width: 1280, height: 720)
    let displayAspect: CGFloat = 16 / 9
    let hasTouch: Bool
    /// The engine takes two to four players (one built before that has a single pad).
    var takesPlayers: Bool { engine.players != nil && engine.inputPlayer != nil }
    /// The engine takes the device's motion, and the device has it (GYRO shows then).
    var takesMotion: Bool { motion?.isAvailable == true }
    /// GYRO: started and stopped with the setting, a few times a second (see sendInput), and with the game.
    private let motion: SwitchMotion?
    private(set) var failure: String?
    private(set) var finished = false

    private let engine: SwitchEngine
    private let frames = SwitchFrames()
    private let metal = CAMetalLayer()
    private var held = Set<PakButton>()
    private var stopped = false
    private var nextLog = Date().addingTimeInterval(5)
    private var lastMask: Int64 = -1
    private var lastAxes: [Int32] = []
    private var touching = false

    /// What the engine reports, kept by its C callback (which has no context).
    nonisolated(unsafe) private static var needsFirmware = false
    nonisolated(unsafe) private static var needsUpdate = false
    nonisolated(unsafe) private static var damaged = false
    nonisolated(unsafe) private static var engineMessage: String?

    /// The last game hadn't finished closing when another was started (it can start a moment later).
    nonisolated(unsafe) static var engineClosing = false

    /// - Parameter title: the game's name in the library, for its log (the file itself has a made-up name).
    init?(game: URL, title: String? = nil) {
        Self.lastError = nil
        Self.engineClosing = false
        guard SwitchSystemFiles.hasKeys else {
            Self.lastError = String(localized: "ADD YOUR SWITCH PROD.KEYS WITH LOAD A GAME FIRST")
            return nil
        }
        guard let engine = try? SwitchEngine.shared.get() else {
            Self.lastError = String(localized: "THE SWITCH ENGINE ISN'T IN THIS BUILD")
            return nil
        }
        guard engine.prepare() != 0 else {
            Self.engineClosing = true
            Self.lastError = String(localized: "THE LAST SWITCH GAME IS STILL CLOSING. TRY AGAIN IN A MOMENT")
            return nil
        }
        self.engine = engine
        motion = engine.motion.map { SwitchMotion(send: $0) }
        hasTouch = engine.touch != nil
        engine.keyboardHandler?(unsafeBitCast(SwitchKeyboard.show, to: UnsafeMutableRawPointer.self))
        Self.needsFirmware = false; Self.needsUpdate = false; Self.damaged = false; Self.engineMessage = nil
        SwitchLog.begin(title: title ?? game.deletingPathExtension().lastPathComponent, file: game.lastPathComponent)

        // The engine renders with Vulkan into this layer and copies each finished picture back to us
        // (TEXEL_SWITCH_FRAME_IMAGES); the layer sits behind everything, out of sight.
        metal.device = MTLCreateSystemDefaultDevice()
        metal.pixelFormat = .bgra8Unorm
        metal.framebufferOnly = false
        metal.frame = CGRect(x: 0, y: 0, width: 2, height: 2)
        metal.drawableSize = CGSize(width: 1280, height: 720)
        metal.zPosition = -1000
        MainActor.assumeIsolated {
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            window?.layer.insertSublayer(metal, at: 0)
        }

        setenv("TEXEL_SWITCH_FRAME_IMAGES", "1", 1)
        setenv("TEXEL_SWITCH_RES_SCALE", GamePakSettings.switchResScale, 1)
        setenv("TEXEL_SWITCH_VSYNC", GamePakSettings.switchVSync ? "1" : "0", 1)
        setenv("TEXEL_SWITCH_PLAYER_NAME", "Player", 1)
        // The engine's own warnings and errors go to one file; each game's log quotes what was written during it.
        setenv("TEXEL_LOG_FILE", SwitchLog.engineLog.path, 1)
        unsetenv("TEXEL_SWITCH_LANGUAGE")
        unsetenv("TEXEL_SWITCH_CONTROLLER")
        engine.volume?(GamePakSettings.gameSound ? 1 : 0)

        let data = SwitchSystemFiles.dataDirectory
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        // The game's update and DLC, with today's paths.
        SwitchAddOns.writeMetadata()
        let vulkan = (Bundle.main.privateFrameworksPath ?? "") + "/MoltenVK.framework/MoltenVK"
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            #if targetEnvironment(simulator)
            setenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", "0", 1)
            setenv("MVK_SUPPORTS_EXT_DYN_STATE", "0", 1)
            #endif
            SwitchSaves.engineBusy = true
            defer { SwitchSaves.engineBusy = false }
            let result = engine.run(game.path, data.path, vulkan, Unmanaged.passUnretained(self.metal).toOpaque(), 1280, 720,
                                    nil, 0, Unmanaged.passUnretained(self.frames).toOpaque(),
                                    { context, pixels, width, height, flags in
                guard let context, let pixels else { return }
                Unmanaged<SwitchFrames>.fromOpaque(context).takeUnretainedValue()
                    .receive(pixels, width: width, height: height, flags: flags)
            }, { message in
                guard let message else { return }
                let text = String(cString: message)
                NSLog("RetroFold Switch: %@", String(text.prefix(300)))
                if text.contains("2002-4604") { SwitchMachine.needsUpdate = true }
                if text.contains("system title not found") { SwitchMachine.needsFirmware = true }
                if text.contains("SignatureVerificationFailed") || text.contains("2002-4644") { SwitchMachine.damaged = true }
                SwitchMachine.engineMessage = String(text.prefix(6000))
            })
            withExtendedLifetime((self.metal, self.frames)) {}
            DispatchQueue.main.async {
                self.metal.removeFromSuperlayer()
                guard !self.stopped else { return }
                SwitchLog.end(result: Int(result), message: SwitchMachine.engineMessage)
                if result == 0 { self.finished = true; return }
                self.failure = result == -2 ? String(localized: "NOT ENOUGH MEMORY FOR THIS SWITCH GAME")
                    : SwitchMachine.damaged ? String(localized: "THIS SWITCH GAME FILE IS DAMAGED OR INCOMPLETE")
                    : SwitchMachine.needsFirmware ? String(localized: "THIS GAME NEEDS THE SWITCH FIRMWARE: TAP + AND ADD YOUR FIRMWARE (FOLDER OR .ZIP), AFTER YOUR PROD.KEYS")
                    : SwitchMachine.needsUpdate ? String(localized: "THIS GAME NEEDS ITS UPDATE TO START")
                    : String(localized: "THE SWITCH GAME STOPPED. CHECK YOUR KEYS ARE AS RECENT AS THE GAME")
                SwitchMachine.lastError = self.failure
            }
        }
    }

    deinit { close() }

    /// The engine runs the game by itself; each tick only sends the controls.
    func runFrame() {
        sendInput()
        // The game's log, every few seconds: how long it has run and the memory left.
        let now = Date()
        if now >= nextLog {
            nextLog = now.addingTimeInterval(5)
            SwitchLog.running(pictures: frames.distinct, instructions: engine.cpuInstructions?() ?? 0, busy: engine.cpuBusy?() ?? 0)
        }
    }

    func makeImage() -> CGImage? {
        guard let (image, flipX, flipY) = frames.image else { return nil }
        guard flipX || flipY else { return image }
        // Rare (some games' frame copies come upside down): turned upright once here.
        let w = image.width, h = image.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        ctx.translateBy(x: flipX ? CGFloat(w) : 0, y: flipY ? CGFloat(h) : 0)
        ctx.scaleBy(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
    }

    func set(_ button: PakButton, _ down: Bool) {
        if down {
            held.insert(button)
            tapped[button] = (frames.distinct, Date())
        } else {
            held.remove(button)
        }
    }

    /// When each button was last pressed, in the game's pictures and in time. Without JIT a game can draw
    /// as few as 10 pictures a second and only looks at the buttons once per picture: a quick tap on the
    /// screen would come and go in between, unseen. A pressed button stays down until the game has drawn
    /// two new pictures since (it has read it; the engine repeats the last one at every screen refresh, so
    /// repeats don't count), at least 0.12 s and at most 0.5 s (a still menu draws nothing new).
    private var tapped: [PakButton: (frame: Int, at: Date)] = [:]

    /// New pictures (what the counter shows): the engine's own frame rate counts the frames it dropped too.
    var engineFrames: Int? { frames.distinct }

    /// The frames the game finished in the last second, as the engine counts them: what the counter shows while
    /// the picture stands still (a still picture gives no new pictures to count, and the game still runs).
    var gameFPS: Double? { engine.gameFps.map { Double($0()) / 100 } }

    func setGameSound(_ on: Bool) { engine.volume?(on ? 1 : 0) }

    /// The buttons down for the game: those held, and those tapped that it hasn't seen yet.
    private func down() -> Set<PakButton> {
        guard !tapped.isEmpty else { return held }
        let drawn = frames.distinct, now = Date()
        var result = held
        for (b, t) in tapped {
            let age = now.timeIntervalSince(t.at)
            if drawn - t.frame < 2 && age < 0.5 || age < 0.12 {
                result.insert(b)
            } else {
                tapped[b] = nil
            }
        }
        return result
    }

    /// The on-screen sticks.
    private var touchLeft = CGPoint.zero
    private var touchRight = CGPoint.zero

    func setSticks(left: CGPoint, right: CGPoint) {
        touchLeft = left
        touchRight = right
    }

    /// The engine's button order: A B X Y LS RS L R ZL ZR + − Left Up Right Down.
    private static let order: [PakButton?] = [.a, .b, .x, .y, .l3, .r3, .l, .r, .l2, .r2, .start, .select,
                                              .left, .up, .right, .down]

    /// Who holds which controller, looked up again a few times a second (a controller connects, a choice changes
    /// in the menu), and what players 2 to 4 last sent.
    private var playerPads = [GCExtendedGamepad?](repeating: nil, count: SwitchPlayers.count)
    private var playerTick = 0
    /// The player the on-screen buttons and sticks belong to.
    private var screenPlayer = 0
    private var toldPlayers: Int32 = -1
    private var lastExtra = [[Int64]](repeating: [], count: SwitchPlayers.count)

    private func refreshPlayers() {
        guard let tell = engine.players, engine.inputPlayer != nil else {
            // An engine with one player: the controller in use.
            playerPads[0] = GCController.current?.extendedGamepad ?? GCController.controllers().first?.extendedGamepad
            screenPlayer = 0
            return
        }
        let assigned = SwitchPlayers.assigned()
        screenPlayer = SwitchPlayers.screenPlayer
        for (player, controller) in assigned.enumerated() {
            playerPads[player] = controller?.extendedGamepad
            // The controller's own player light.
            let index = GCControllerPlayerIndex(rawValue: player) ?? .indexUnset
            if let controller, controller.playerIndex != index { controller.playerIndex = index }
        }
        // As many players as the last one who holds a controller or the screen (« -switchPlayersTest 2 »: at
        // least that many, for the simulator tests, which have no controller).
        let last = max(assigned.lastIndex { $0 != nil } ?? 0, screenPlayer)
        let count = Int32(min(SwitchPlayers.count, max(last + 1, UserDefaults.standard.integer(forKey: "switchPlayersTest"))))
        if count != toldPlayers {
            toldPlayers = count
            tell(count)
            lastExtra = [[Int64]](repeating: [], count: SwitchPlayers.count)
            GamePakLog.write("switch players: \(count)")
        }
    }

    /// A controller's buttons and sticks, as the engine takes them (players 2 to 4: straight from the controller).
    private static func state(of pad: GCExtendedGamepad) -> [Int64] {
        var mask: Int64 = 0
        func bit(_ index: Int, _ on: Bool) { if on { mask |= 1 << index } }
        func axis(_ v: Float) -> Int64 { Int64(max(-1, min(1, v)) * 32767) }
        // A, B, X and Y as the game's own, whatever the controller (PHYSICAL CONTROLLER TYPE).
        let faces = GamePakPadType.faces(of: pad)
        bit(0, faces.a)
        bit(1, faces.b)
        bit(2, faces.x)
        bit(3, faces.y)
        bit(4, pad.leftThumbstickButton?.isPressed == true)
        bit(5, pad.rightThumbstickButton?.isPressed == true)
        bit(6, pad.leftShoulder.isPressed)
        bit(7, pad.rightShoulder.isPressed)
        bit(8, pad.leftTrigger.isPressed)
        bit(9, pad.rightTrigger.isPressed)
        bit(10, pad.buttonMenu.isPressed)
        bit(11, pad.buttonOptions?.isPressed == true)
        bit(12, pad.dpad.left.isPressed)
        bit(13, pad.dpad.up.isPressed)
        bit(14, pad.dpad.right.isPressed)
        bit(15, pad.dpad.down.isPressed)
        return [mask, axis(pad.leftThumbstick.xAxis.value), axis(pad.leftThumbstick.yAxis.value),
                axis(pad.rightThumbstick.xAxis.value), axis(pad.rightThumbstick.yAxis.value)]
    }

    /// What is held on screen, as the engine takes it: every button as printed, the two sticks as drawn.
    private func screenState() -> [Int64] {
        var mask: Int64 = 0
        let held = down()
        for (i, b) in Self.order.enumerated() { if let b, held.contains(b) { mask |= 1 << i } }
        func axis(_ v: CGFloat) -> Int64 { Int64(max(-1, min(1, Float(v))) * 32767) }
        return [mask, axis(touchLeft.x), axis(touchLeft.y), axis(touchRight.x), axis(touchRight.y)]
    }

    private func sendInput() {
        guard !stopped else { return }
        if playerTick % 20 == 0 {
            refreshPlayers()
            if GamePakSettings.gyro { motion?.start() } else { motion?.stop() }
        }
        playerTick &+= 1
        let screen = screenState()
        // Players 2 to 4, each from their own controller, or from the screen for the one who picked it (nothing
        // held for a player without either).
        if let send = engine.inputPlayer, toldPlayers > 1 {
            for player in 1..<Int(toldPlayers) {
                let state = player == screenPlayer ? screen : playerPads[player].map(Self.state(of:)) ?? [0, 0, 0, 0, 0]
                guard state != lastExtra[player] else { continue }
                lastExtra[player] = state
                send(Int32(player), state[0], Int32(state[1]), Int32(state[2]), Int32(state[3]), Int32(state[4]))
            }
        }
        var first = screen
        if screenPlayer != 0 {
            // The screen is another player's: the first one plays from the controller alone.
            first = playerPads[0].map(Self.state(of:)) ?? [0, 0, 0, 0, 0]
        } else if let pad = playerPads[0] {
            // A controller, and the screen with it when its buttons are shown: the Game Pak sends the buttons
            // of both (A B X Y, the D-Pad, L R ZL ZR, + and −); the sticks and their clicks are read here.
            if pad.leftTrigger.isPressed { first[0] |= 1 << 8 }
            if pad.rightTrigger.isPressed { first[0] |= 1 << 9 }
            if pad.leftThumbstickButton?.isPressed == true { first[0] |= 1 << 4 }
            if pad.rightThumbstickButton?.isPressed == true { first[0] |= 1 << 5 }
            // A stick held on screen wins over the controller's.
            let own = Self.state(of: pad)
            if touchLeft == .zero { first[1] = own[1]; first[2] = own[2] }
            if touchRight == .zero { first[3] = own[3]; first[4] = own[4] }
        }
        let mask = first[0]
        let axes = first[1...].map { Int32($0) }
        guard mask != lastMask || axes != lastAxes else { return }
        lastMask = mask; lastAxes = axes
        engine.input(mask, axes[0], axes[1], axes[2], axes[3])
    }

    func touch(x: Int, y: Int, pressed: Bool) {
        guard let touch = engine.touch, !stopped else { return }
        if pressed {
            let point: [Int32] = [Int32(x), Int32(y)]
            point.withUnsafeBufferPointer { touch(1, $0.baseAddress) }
            touching = true
        } else if touching {
            touch(0, nil)
            touching = false
        }
    }

    func setPaused(_ paused: Bool) {
        guard !stopped else { return }
        engine.pause(paused ? 1 : 0)
        if paused {
            engine.input(0, 0, 0, 0, 0); lastMask = -1
            releaseExtraPlayers()
            // Starts again with the game (sendInput).
            motion?.stop()
            playerTick = 0
        }
    }

    /// Players 2 to 4 let go of everything (the game is paused or closes).
    private func releaseExtraPlayers() {
        guard let send = engine.inputPlayer, toldPlayers > 1 else { return }
        for player in 1..<Int(toldPlayers) { send(Int32(player), 0, 0, 0, 0, 0) }
        lastExtra = [[Int64]](repeating: [], count: SwitchPlayers.count)
    }

    func readAudio(_ out: UnsafeMutablePointer<Int16>, _ maxFrames: Int) -> Int { 0 }
    /// The engine keeps Switch saves itself, in its data folder.
    func battery() -> Data? { nil }
    func loadBattery(_ data: Data) {}
    func state() -> Data? { nil }
    func loadState(_ data: Data) {}

    func close() {
        guard !stopped else { return }
        stopped = true
        SwitchLog.closedByPlayer()
        engine.input(0, 0, 0, 0, 0)
        releaseExtraPlayers()
        motion?.stop()
        engine.stop()
    }
}

// MARK: - The games' logs

/// A Switch game's log, where the player finds it and can send it: Files > RetroFold > Switch Logs, one file a game
/// (its latest run). It says what stopped the game: the engine's own words, and the interpreter's report when the
/// game's code is what stopped. While the game runs it is rewritten every few seconds with how long the game has
/// run and the memory left, so a game that iOS closes RetroFold on (the engine says nothing then) or that stays on
/// a black screen still leaves its trace. It stays on the device.
enum SwitchLog {
    private static let queue = DispatchQueue(label: "RetroFold.SwitchLog", qos: .utility)
    nonisolated(unsafe) private static var file: URL?
    nonisolated(unsafe) private static var head = ""
    nonisolated(unsafe) private static var started = Date()
    nonisolated(unsafe) private static var faultOffset = 0
    nonisolated(unsafe) private static var lowestMemory = Int.max
    nonisolated(unsafe) private static var lastPictures = 0
    nonisolated(unsafe) private static var engineOffset = 0
    nonisolated(unsafe) private static var engineLogCleared = false
    nonisolated(unsafe) private static var lastCPU: (instructions: UInt64, busy: UInt64, at: Date)?
    nonisolated(unsafe) private static var speed = ""

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Switch Logs", isDirectory: true)
    }

    private static var faultReport: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Application Support/Switch/Logs/a64-fault.txt")
    }

    /// Where the engine writes its warnings and errors (TEXEL_LOG_FILE), for every game of this launch.
    static var engineLog: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Application Support/Switch/Logs/engine-log.txt")
    }

    private static func megabytes(_ bytes: Int) -> String { "\(bytes / 1_048_576) MB" }

    /// On the queue: what the engine logged during this game (its latest lines).
    private static func engineLines() -> String {
        guard let log = try? Data(contentsOf: engineLog), log.count > engineOffset else { return "" }
        return "\n--- Engine log (latest lines)\n" + String(decoding: log.dropFirst(engineOffset).suffix(8000), as: UTF8.self) + "\n"
    }

    /// A game starts: its file is made (or started again), named after the game.
    static func begin(title: String, file name: String) {
        let info = Bundle.main.infoDictionary
        let version = "RetroFold \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let system = "\(GameCompat.device) · iOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        let memory = megabytes(Int(ProcessInfo.processInfo.physicalMemory))
        let now = Date()
        queue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            // 1.0.20 kept one log for all the games, beside this folder.
            let old = folder.deletingLastPathComponent().appendingPathComponent("Switch log.txt")
            if fm.fileExists(atPath: old.path) {
                let kept = folder.appendingPathComponent("Switch log (1.0.20).txt")
                try? fm.removeItem(at: kept)
                try? fm.moveItem(at: old, to: kept)
            }
            // No more than thirty games' logs: the oldest go.
            let logs = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
                .sorted { $0.1 > $1.1 }
            for (url, _) in logs.dropFirst(29) { try? fm.removeItem(at: url) }

            let safe = String(title.map { "/\\:?*\"<>|\n".contains($0) ? "-" : $0 }.prefix(80)).trimmingCharacters(in: .whitespaces)
            file = folder.appendingPathComponent((safe.isEmpty ? "Switch game" : safe) + ".txt")
            head = "\(version) · \(system) · \(memory) of memory\nGame: \(title) (\(name))\nStarted: \(now)\n"
            started = now
            faultOffset = ((try? fm.attributesOfItem(atPath: faultReport.path)[.size]) as? Int) ?? 0
            // The engine opens its log at the first game of a launch: the file of earlier launches goes then.
            try? fm.createDirectory(at: engineLog.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !engineLogCleared {
                engineLogCleared = true
                try? fm.removeItem(at: engineLog)
            }
            engineOffset = ((try? fm.attributesOfItem(atPath: engineLog.path)[.size]) as? Int) ?? 0
            lastCPU = nil
            speed = ""
            lowestMemory = Int.max
            lastPictures = 0
            write("State: starting.\n")
        }
    }

    /// Every few seconds while the game runs. If the file still says « running » once the game is gone, nothing
    /// got the time to write its end: iOS closed RetroFold (nearly always for the memory the game took).
    static func running(pictures: Int, instructions: UInt64 = 0, busy: UInt64 = 0) {
        let left = Int(os_proc_available_memory())
        let now = Date()
        queue.async {
            lowestMemory = min(lowestMemory, left)
            lastPictures = pictures
            // How fast the game's own code runs: the interpreter's counters since the last note.
            if instructions > 0 {
                if let last = lastCPU, instructions >= last.instructions, busy >= last.busy {
                    let seconds = max(now.timeIntervalSince(last.at), 0.001)
                    let millions = Double(instructions - last.instructions) / seconds / 1_000_000
                    let cores = Double(busy - last.busy) / 1_000_000_000 / seconds
                    speed = String(format: "Game code: %.0f million instructions a second, on %.1f processor cores.\n", millions, cores)
                }
                lastCPU = (instructions, busy, now)
            }
            write("State: running for \(Int(now.timeIntervalSince(started))) s. Pictures shown: \(pictures). "
                  + "Memory left: \(megabytes(left)) (lowest \(megabytes(lowestMemory))).\n" + speed
                  + "If this file still says « running » after the game closed by itself, iOS closed RetroFold "
                  + "(usually for memory). If the game stays on a black screen or on « loading », « pictures shown » "
                  + "and « game code » tell whether it was still drawing and still running.\n" + engineLines())
        }
    }

    /// The engine gave the game up (result other than 0), or the game ended by itself (0).
    static func end(result: Int, message: String?) {
        let now = Date()
        queue.async {
            var text = result == 0 ? "State: the game ended by itself" : "State: stopped by the engine, result \(result)"
            text += ", after \(Int(now.timeIntervalSince(started))) s. Pictures shown: \(lastPictures)."
            if lowestMemory != Int.max { text += " Lowest memory left: \(megabytes(lowestMemory))." }
            text += "\n"
            if result != 0 { text += "\n" + (message ?? "The engine gave no message.") + "\n" }
            // What the interpreter wrote during this game only (the file keeps every game's).
            if let report = try? Data(contentsOf: faultReport), report.count > faultOffset {
                text += "\n--- CPU report\n" + String(decoding: report.dropFirst(faultOffset).suffix(16000), as: UTF8.self) + "\n"
            }
            write(text + speed + engineLines())
            file = nil
        }
    }

    /// The player left the game (Eject, another game).
    static func closedByPlayer() {
        let now = Date()
        queue.async {
            guard file != nil else { return }
            var text = "State: closed by the player after \(Int(now.timeIntervalSince(started))) s. Pictures shown: \(lastPictures)."
            if lowestMemory != Int.max { text += " Lowest memory left: \(megabytes(lowestMemory))." }
            text += "\n"
            if let report = try? Data(contentsOf: faultReport), report.count > faultOffset {
                text += "\n--- CPU report\n" + String(decoding: report.dropFirst(faultOffset).suffix(16000), as: UTF8.self) + "\n"
            }
            write(text + speed + engineLines())
            file = nil
        }
    }

    /// On the queue.
    private static func write(_ state: String) {
        guard let file else { return }
        try? (head + state).write(to: file, atomically: true, encoding: .utf8)
    }
}

// MARK: - Updates and DLC (from the player's own Switch)

/// A game's update or DLC, picked like a game (.nsp). It isn't a game of its own: it's kept in `addons/`, and
/// before each start the engine (MeloNX / Ryujinx) is told about it the way it expects, in
/// `games/<title id>/updates.json` and `dlc.json` of its data folder. Which game each file belongs to comes from
/// its NCA headers, read with the header key of the player's prod.keys (the ticket or file name otherwise).
enum SwitchAddOns {
    enum Kind { case update, dlc }

    struct Info {
        let kind: Kind
        /// The game's title id (its updates and DLC are filed under it).
        let base: UInt64
        /// DLC contents in the file: their path inside it and their title id.
        let contents: [(path: String, titleId: UInt64)]
    }

    static var folder: URL { SwitchSystemFiles.dataDirectory.appendingPathComponent("addons", isDirectory: true) }

    /// An update or DLC added (nil when the file is a game, or not a Switch file): its message.
    static func install(_ url: URL) -> String? {
        guard SwitchMachine.isAvailable, url.pathExtension.lowercased() == "nsp", let info = classify(url) else { return nil }
        let fm = FileManager.default
        let dest = folder.appendingPathComponent(url.lastPathComponent)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let size = { (u: URL) in (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1 }
            if size(dest) != size(url) {
                try? fm.removeItem(at: dest)
                try fm.copyItem(at: url, to: dest)
                var target = dest
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? target.setResourceValues(values)
            }
        } catch {
            return error.localizedDescription
        }
        writeMetadata()
        let name = (url.lastPathComponent as NSString).deletingPathExtension
            .replacingOccurrences(of: "\\s*[\\[(][^\\])]*[\\])]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces).uppercased()
        return info.kind == .update ? String(localized: "SWITCH UPDATE ADDED: \(name)") : String(localized: "SWITCH DLC ADDED: \(name)")
    }

    /// Tells the engine about every update and DLC in `addons/`, with today's paths (the app's folder moves when
    /// it's updated). For each game, the newest update is the one used.
    static func writeMetadata() {
        let fm = FileManager.default
        let files = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension.lowercased() == "nsp" }
        var updates: [UInt64: [URL]] = [:]
        var dlc: [UInt64: [(URL, [(path: String, titleId: UInt64)])]] = [:]
        for file in files {
            guard let info = classify(file) else { continue }
            switch info.kind {
            case .update: updates[info.base, default: []].append(file)
            case .dlc: if !info.contents.isEmpty { dlc[info.base, default: []].append((file, info.contents)) }
            }
        }
        func quoted(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        func write(_ text: String, _ base: UInt64, _ name: String) {
            let dir = SwitchSystemFiles.dataDirectory.appendingPathComponent("games/" + String(format: "%016llx", base), isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? Data(text.utf8).write(to: dir.appendingPathComponent(name), options: .atomic)
        }
        for (base, list) in updates {
            let sorted = list.sorted { order($0) < order($1) }
            guard let newest = sorted.last else { continue }
            write("{\"selected\": \(quoted(newest.path)), \"paths\": [\(sorted.map { quoted($0.path) }.joined(separator: ", "))]}", base, "updates.json")
        }
        for (base, list) in dlc {
            let containers = list.map { file, contents in
                let ncas = contents.map { "{\"path\": \(quoted($0.path)), \"title_id\": \($0.titleId), \"is_enabled\": true}" }
                return "{\"path\": \(quoted(file.path)), \"dlc_nca_list\": [\(ncas.joined(separator: ", "))]}"
            }
            write("[\(containers.joined(separator: ", "))]", base, "dlc.json")
        }
    }

    /// Which of a game's updates is the newest: the number in the file's name (« [v131072] »), then its date.
    private static func order(_ u: URL) -> (Int, Date) {
        let date = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        return (number(u) ?? 0, date)
    }

    private static func number(_ u: URL) -> Int? {
        let name = u.lastPathComponent
        return name.range(of: "\\[v(\\d+)\\]", options: .regularExpression).flatMap { Int(name[$0].dropFirst(2).dropLast()) }
    }

    /// An update's version as the console shows it (« 1.2.0 »). The engine reads it in the file; it is remembered
    /// (by the file's name and size), as no file can be read while a game runs. Else what the file's name says
    /// of it. nil: neither.
    static func updateVersion(_ file: URL) -> String? { versionInFile(file) ?? versionInName(file) }

    /// A DLC's version. It has no name of its own for it as an update has: the number of its content
    /// (« v65536 »), read in the file by the engine, else the one in the file's name.
    static func dlcVersion(_ file: URL) -> String? { versionInFile(file) ?? number(file).map { "v\($0)" } }

    /// The version the engine reads in an update or a DLC, remembered by the file's name and size.
    private static func versionInFile(_ file: URL) -> String? {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let key = "\(file.lastPathComponent)|\(size)"
        var known = UserDefaults.standard.dictionary(forKey: "switch.updateVersions") as? [String: String] ?? [:]
        if let version = known[key] { return version }
        if SwitchSystemFiles.hasKeys, !SwitchSaves.engineBusy, let read = (try? SwitchEngine.shared.get())?.updateVersion {
            let vulkan = (Bundle.main.privateFrameworksPath ?? "") + "/MoltenVK.framework/MoltenVK"
            var buffer = [UInt8](repeating: 0, count: 64)
            let count = buffer.withUnsafeMutableBufferPointer {
                read(SwitchSystemFiles.dataDirectory.path, vulkan, file.path, $0.baseAddress!, Int32($0.count))
            }
            if count > 0, let version = String(bytes: buffer.prefix(Int(count)), encoding: .utf8) {
                known[key] = version
                GamePakLog.write("switch update: \(file.lastPathComponent) is \(version)")
                UserDefaults.standard.set(known, forKey: "switch.updateVersions")
                return version
            }
        }
        return nil
    }

    /// The version a file's name gives: « Game [1.2.0][0100…][v131072].nsp » is 1.2.0; with only the number, v131072.
    static func versionInName(_ file: URL) -> String? {
        let name = file.deletingPathExtension().lastPathComponent
        if let r = name.range(of: "(?<![0-9.])\\d{1,3}(\\.\\d{1,3}){1,3}(?![0-9.])", options: .regularExpression) { return String(name[r]) }
        return number(file).map { "v\($0)" }
    }

    /// What is installed for a game: its newest update's version (« 1.2.0 »), how many DLC files, and the
    /// versions of those (« v65536 », each once, the oldest first).
    struct Installed: Sendable, Equatable {
        var update: String?
        var dlc = 0
        var dlcVersions: [String] = []

        /// « 2 · v65536, v131072 »: how many DLC, then their versions when they are known.
        var dlcLine: String {
            guard !dlcVersions.isEmpty else { return "\(dlc)" }
            return "\(dlc) · " + dlcVersions.prefix(3).joined(separator: ", ") + (dlcVersions.count > 3 ? "…" : "")
        }
    }

    /// The updates and DLC installed, by game (program id). Reads each file's headers: not for the main thread.
    static func installed() -> [UInt64: Installed] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "nsp" }
        var out: [UInt64: Installed] = [:]
        var newest: [UInt64: URL] = [:]
        for file in files {
            guard let info = classify(file) else { continue }
            switch info.kind {
            case .dlc:
                out[info.base, default: Installed()].dlc += 1
                // A file holding several DLC gives their versions in one line (« v0, v65536 »).
                for version in (dlcVersion(file) ?? "").components(separatedBy: ", ") where !version.isEmpty {
                    if out[info.base]?.dlcVersions.contains(version) == false { out[info.base]?.dlcVersions.append(version) }
                }
            case .update:
                // The one the engine uses (see writeMetadata).
                if let other = newest[info.base], order(file) < order(other) { continue }
                newest[info.base] = file
            }
        }
        for base in Array(out.keys) {
            out[base]?.dlcVersions.sort { (Int($0.dropFirst()) ?? 0) < (Int($1.dropFirst()) ?? 0) }
        }
        for (base, file) in newest {
            out[base, default: Installed()].update = updateVersion(file)
                ?? String(localized: "INSTALLED", comment: "A Switch game's update whose version can't be read")
        }
        return out
    }

    /// A game's program id (its saves are filed under it): from an .nsp's NCA headers, its tickets, or the
    /// file name's [0100…] (an .xci only by its name).
    static func programId(_ url: URL) -> UInt64? {
        var ids: [UInt64] = []
        if url.pathExtension.lowercased() == "nsp", let handle = try? FileHandle(forReadingFrom: url) {
            defer { try? handle.close() }
            if let (entries, dataStart) = pfs0(handle) {
                if let key = headerKey() {
                    for e in entries where e.name.lowercased().hasSuffix(".cnmt.nca") {
                        guard (try? handle.seek(toOffset: dataStart + e.offset)) != nil,
                              let raw = try? handle.read(upToCount: 0x400), raw.count == 0x400,
                              let header = ncaHeader([UInt8](raw), key: key) else { continue }
                        ids.append(header.titleId)
                    }
                }
                if ids.isEmpty {
                    ids = entries.compactMap { e -> UInt64? in
                        guard e.name.lowercased().hasSuffix(".tik"), e.name.count >= 16 else { return nil }
                        return UInt64(e.name.prefix(16), radix: 16)
                    }
                }
            }
        }
        // A cartridge dump: the metadata NCA in its secure partition.
        if url.pathExtension.lowercased() == "xci", let handle = try? FileHandle(forReadingFrom: url), let key = headerKey() {
            defer { try? handle.close() }
            for (name, at) in xciSecureFiles(handle) where name.lowercased().hasSuffix(".cnmt.nca") {
                guard (try? handle.seek(toOffset: at)) != nil,
                      let raw = try? handle.read(upToCount: 0x400), raw.count == 0x400,
                      let header = ncaHeader([UInt8](raw), key: key) else { continue }
                ids.append(header.titleId)
            }
        }
        let name = url.lastPathComponent
        if ids.isEmpty, let r = name.range(of: "\\[0100[0-9A-Fa-f]{12}\\]", options: .regularExpression) {
            ids = UInt64(name[r].dropFirst().dropLast(), radix: 16).map { [$0] } ?? []
        }
        // The game itself, not an update (…800) or a DLC (…1xxx); a game in several programs ends in its index.
        return ids.first { $0 & 0x1FFF < 0x10 }.map { $0 & ~0xF }
    }

    /// Whether an .nsp is an update or DLC, and for which game (nil: a game, or unreadable).
    static func classify(_ url: URL) -> Info? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let (entries, dataStart) = pfs0(handle) else { return nil }
        // Best: the NCA headers (their content type and title id).
        var metaIds: [UInt64] = []
        var contents: [(path: String, titleId: UInt64)] = []
        if let key = headerKey() {
            for e in entries where e.name.lowercased().hasSuffix(".nca") {
                guard (try? handle.seek(toOffset: dataStart + e.offset)) != nil,
                      let raw = try? handle.read(upToCount: 0x400), raw.count == 0x400,
                      let header = ncaHeader([UInt8](raw), key: key) else { continue }
                if header.type == 1 { metaIds.append(header.titleId) } else { contents.append(("/" + e.name, header.titleId)) }
            }
        }
        // Otherwise: the tickets' rights ids (title id first), or the file name's [0100…].
        if metaIds.isEmpty {
            metaIds = entries.compactMap { e -> UInt64? in
                guard e.name.lowercased().hasSuffix(".tik"), e.name.count >= 16 else { return nil }
                return UInt64(e.name.prefix(16), radix: 16)
            }
        }
        if metaIds.isEmpty, let r = url.lastPathComponent.range(of: "\\[0100[0-9A-Fa-f]{12}\\]", options: .regularExpression) {
            metaIds = UInt64(url.lastPathComponent[r].dropFirst().dropLast(), radix: 16).map { [$0] } ?? []
        }
        if let id = metaIds.first(where: { $0 & 0x1FFF == 0x800 }) {
            return Info(kind: .update, base: id & ~0xFFF, contents: [])
        }
        if let id = metaIds.first(where: { $0 & 0x1000 != 0 }) {
            let base = (id & ~0xFFF) - 0x1000
            return Info(kind: .dlc, base: base, contents: contents.filter { ($0.titleId & ~0xFFF) &- 0x1000 == base })
        }
        return nil
    }

    // MARK: Reading

    private struct Entry { let name: String; let offset: UInt64 }

    /// The files of a PFS0 partition (an .nsp) and where their data starts.
    private static func pfs0(_ handle: FileHandle) -> ([Entry], UInt64)? {
        guard let head = try? handle.read(upToCount: 16), head.count == 16 else { return nil }
        let h = [UInt8](head)
        guard h[0..<4] == [0x50, 0x46, 0x53, 0x30] else { return nil } // "PFS0"
        let count = Int(le(h, 4, 4)), strings = Int(le(h, 8, 4))
        guard count > 0, count < 4096, strings < 1 << 20,
              let rest = try? handle.read(upToCount: count * 0x18 + strings), rest.count == count * 0x18 + strings else { return nil }
        let t = [UInt8](rest)
        let names = Array(t[(count * 0x18)...])
        var out: [Entry] = []
        for i in 0..<count {
            let b = i * 0x18
            let at = Int(le(t, b + 16, 4))
            guard at < names.count else { continue }
            let bytes = names[at...].prefix { $0 != 0 }
            out.append(Entry(name: String(decoding: bytes, as: UTF8.self), offset: le(t, b, 8)))
        }
        return (out, UInt64(16 + count * 0x18 + strings))
    }

    /// An .xci's secure partition: its files' names and where each starts in the file. The cartridge header
    /// ("HEAD" at 0x100) points at the root HFS0, whose "secure" entry is itself an HFS0.
    private static func xciSecureFiles(_ handle: FileHandle) -> [(String, UInt64)] {
        guard (try? handle.seek(toOffset: 0x100)) != nil, let head = try? handle.read(upToCount: 0x40), head.count == 0x40 else { return [] }
        let h = [UInt8](head)
        guard h[0..<4] == [0x48, 0x45, 0x41, 0x44] else { return [] } // "HEAD"
        let root = le(h, 0x30, 8)
        func hfs0(at start: UInt64) -> [(String, UInt64)]? {
            guard (try? handle.seek(toOffset: start)) != nil, let top = try? handle.read(upToCount: 16), top.count == 16 else { return nil }
            let t = [UInt8](top)
            guard t[0..<4] == [0x48, 0x46, 0x53, 0x30] else { return nil } // "HFS0"
            let count = Int(le(t, 4, 4)), strings = Int(le(t, 8, 4))
            guard count > 0, count < 4096, strings < 1 << 20,
                  let rest = try? handle.read(upToCount: count * 0x40 + strings), rest.count == count * 0x40 + strings else { return nil }
            let r = [UInt8](rest)
            let names = Array(r[(count * 0x40)...])
            let data = start + UInt64(16 + count * 0x40 + strings)
            return (0..<count).compactMap { i in
                let b = i * 0x40
                let at = Int(le(r, b + 16, 4))
                guard at < names.count else { return nil }
                return (String(decoding: names[at...].prefix { $0 != 0 }, as: UTF8.self), data + le(r, b, 8))
            }
        }
        guard let partitions = hfs0(at: root), let secure = partitions.first(where: { $0.0 == "secure" }) else { return [] }
        return hfs0(at: secure.1) ?? []
    }

    private static func le(_ b: [UInt8], _ at: Int, _ n: Int) -> UInt64 {
        (0..<n).reduce(UInt64(0)) { $0 | UInt64(b[at + $1]) << (8 * UInt64($1)) }
    }

    /// The header key from prod.keys (32 bytes).
    private static func headerKey() -> [UInt8]? {
        guard let text = try? String(contentsOf: SwitchSystemFiles.keysURL, encoding: .utf8) else { return nil }
        for line in text.split(whereSeparator: \.isNewline) {
            let pair = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, pair[0] == "header_key", pair[1].count == 64 else { continue }
            let hex = Array(pair[1].utf8)
            let bytes = stride(from: 0, to: 64, by: 2).compactMap { UInt8(String(decoding: hex[$0..<$0 + 2], as: UTF8.self), radix: 16) }
            return bytes.count == 32 ? bytes : nil
        }
        return nil
    }

    /// An NCA's content type (1: meta) and title id, from its first two header sectors (AES-128-XTS, the
    /// sector number as a big-endian tweak).
    private static func ncaHeader(_ raw: [UInt8], key: [UInt8]) -> (type: UInt8, titleId: UInt64)? {
        guard let s1 = xtsDecrypt(Array(raw[0x200..<0x400]), key: key, sector: 1),
              s1[0] == 0x4E, s1[1] == 0x43, s1[2] == 0x41 else { return nil } // "NCA"
        return (s1[5], le(s1, 0x10, 8))
    }

    private static func xtsDecrypt(_ data: [UInt8], key: [UInt8], sector: UInt64) -> [UInt8]? {
        var tweak = [UInt8](repeating: 0, count: 16)
        var s = sector
        for i in stride(from: 15, through: 0, by: -1) { tweak[i] = UInt8(s & 0xFF); s >>= 8 }
        guard var t = ecb(encrypt: true, key: Array(key[16..<32]), tweak) else { return nil }
        let k1 = Array(key[0..<16])
        var out: [UInt8] = []
        out.reserveCapacity(data.count)
        for start in stride(from: 0, to: data.count, by: 16) {
            let x = (0..<16).map { data[start + $0] ^ t[$0] }
            guard let d = ecb(encrypt: false, key: k1, x) else { return nil }
            out += (0..<16).map { d[$0] ^ t[$0] }
            var carry: UInt8 = 0
            for i in 0..<16 {
                let next = t[i] >> 7
                t[i] = t[i] << 1 | carry
                carry = next
            }
            if carry != 0 { t[0] ^= 0x87 }
        }
        return out
    }

    private static func ecb(encrypt: Bool, key: [UInt8], _ input: [UInt8]) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        var moved = 0
        let status = CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                             key, key.count, nil, input, input.count, &out, out.count, &moved)
        return status == kCCSuccess ? Array(out.prefix(moved)) : nil
    }
}

// MARK: - Saves brought from elsewhere (another emulator on the same engine, a PC)

/// A Switch game's save, replaced with files the player picks (Data0, Data1, System… as another emulator on the
/// MeloNX / Ryujinx engine keeps them). The engine files each game's save in `bis/user/save/<save id>/0` (and
/// `/1`, its working copy), the id being found in its save index (`imkvdb.arc`) under the game's program id. The
/// save being replaced is kept first in `save-backups/`.
enum SwitchSaves {
    /// The engine is running a game: its save can't be touched until it has closed.
    nonisolated(unsafe) static var engineBusy = false

    enum Failure: LocalizedError {
        case noSave, nothing, busy
        var errorDescription: String? {
            switch self {
            case .noSave: return String(localized: "START THE GAME ONCE IN RETROFOLD, THEN IMPORT ITS SAVE")
            case .nothing: return String(localized: "NO SAVE FILES IN WHAT YOU PICKED")
            case .busy: return String(localized: "THE SWITCH GAME IS STILL CLOSING. TRY AGAIN IN A MOMENT")
            }
        }
    }

    static var userSaves: URL { SwitchSystemFiles.dataDirectory.appendingPathComponent("bis/user/save", isDirectory: true) }

    /// Waits for the engine to close the game (up to 20 s), then imports: the message to show.
    static func importWhenIdle(_ urls: [URL], game: URL) -> String {
        var waited = 0
        while engineBusy && waited < 200 {
            usleep(100_000)
            waited += 1
        }
        do {
            guard !engineBusy else { throw Failure.busy }
            let count = try importSave(urls, game: game)
            return String(localized: "SAVE IMPORTED (\(count) FILES). PRESS A TO PLAY")
        } catch {
            return error.localizedDescription
        }
    }

    /// Replaces the game's save with the files picked (files, or a folder: its own "0" inside if it's a whole
    /// save folder). The number of files copied.
    static func importSave(_ urls: [URL], game: URL) throws -> Int {
        let fm = FileManager.default
        // What was picked: (path inside the save, file).
        var files: [(String, URL)] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                if !url.lastPathComponent.hasPrefix("."), let data = try? Data(contentsOf: url) {
                    let copy = fm.temporaryDirectory.appendingPathComponent("save-import-" + UUID().uuidString)
                    try data.write(to: copy)
                    files.append((url.lastPathComponent, copy))
                }
                continue
            }
            var root = url
            let committed = url.appendingPathComponent("0", isDirectory: true)
            if fm.fileExists(atPath: committed.path) { root = committed }
            let rootPath = root.standardizedFileURL.path
            let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
            while let f = walker?.nextObject() as? URL {
                guard (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      let data = try? Data(contentsOf: f) else { continue }
                let relative = String(f.standardizedFileURL.path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let copy = fm.temporaryDirectory.appendingPathComponent("save-import-" + UUID().uuidString)
                try data.write(to: copy)
                files.append((relative, copy))
            }
        }
        defer { for (_, copy) in files { try? fm.removeItem(at: copy) } }
        guard !files.isEmpty else { throw Failure.nothing }
        guard let folder = saveFolder(game: game) else { throw Failure.noSave }

        // The save being replaced, kept aside.
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = SwitchSystemFiles.dataDirectory.appendingPathComponent("save-backups/\(folder.lastPathComponent)-\(stamp)", isDirectory: true)
        try? fm.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.copyItem(at: folder, to: backup)

        // Both copies of the save (the committed one and the working one) get the files.
        for side in ["0", "1"] {
            let dir = folder.appendingPathComponent(side, isDirectory: true)
            try? fm.removeItem(at: dir)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            for (relative, source) in files {
                let dest = dir.appendingPathComponent(relative)
                try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: source, to: dest)
            }
        }
        return files.count
    }

    /// A game's own save folder: by its program id in the engine's save index; otherwise (an .xci without its id in
    /// its name) the one written while it last ran, remembered by game.
    static func folder(of e: RomEntry, playedSince: Date? = nil) -> URL? {
        let fm = FileManager.default
        if let id = SwitchAddOns.programId(RomLibrary.romURL(e)), let saveId = indexedSave(programId: id) {
            let folder = userSaves.appendingPathComponent(String(format: "%016llx", saveId), isDirectory: true)
            if fm.fileExists(atPath: folder.path) { return folder }
        }
        let key = "switch.saveFolder." + e.id
        if let since = playedSince, let written = lastWritten(since: since) {
            UserDefaults.standard.set(written.lastPathComponent, forKey: key)
            return written
        }
        guard let name = UserDefaults.standard.string(forKey: key) else { return nil }
        let folder = userSaves.appendingPathComponent(name, isDirectory: true)
        return fm.fileExists(atPath: folder.path) ? folder : nil
    }

    /// The save folder with a file written most recently, if after `since`.
    static func lastWritten(since: Date) -> URL? {
        let fm = FileManager.default
        var best: (URL, Date)?
        for folder in (try? fm.contentsOfDirectory(at: userSaves, includingPropertiesForKeys: nil)) ?? [] {
            let walker = fm.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
            while let f = walker?.nextObject() as? URL {
                guard let date = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      date > since, date > (best?.1 ?? .distantPast) else { continue }
                best = (folder, date)
            }
        }
        return best?.0
    }

    /// The game's save folder: by its program id in the engine's save index; otherwise (an .xci without its id in
    /// its name) the save used last, which is the game's: the import starts from the game itself.
    static func saveFolder(game: URL) -> URL? {
        let fm = FileManager.default
        if let id = SwitchAddOns.programId(game), let saveId = indexedSave(programId: id) {
            let folder = userSaves.appendingPathComponent(String(format: "%016llx", saveId), isDirectory: true)
            if fm.fileExists(atPath: folder.path) { return folder }
        }
        // The one written while it last ran (the library file's name is the game's id).
        if let name = UserDefaults.standard.string(forKey: "switch.saveFolder." + game.lastPathComponent) {
            let folder = userSaves.appendingPathComponent(name, isDirectory: true)
            if fm.fileExists(atPath: folder.path) { return folder }
        }
        let folders = (try? fm.contentsOfDirectory(at: userSaves, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return folders.max {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a < b
        }
    }

    /// The save id of a game's save in the engine's index (LibHac's KeyValueArchive: "IMKV", then "IMEN"
    /// entries, a SaveDataAttribute key and a SaveDataIndexerValue). A player's save first, else a device save.
    static func indexedSave(programId: UInt64) -> UInt64? {
        let base = SwitchSystemFiles.dataDirectory.appendingPathComponent("bis/system/save/8000000000000000", isDirectory: true)
        for side in ["0", "1"] {
            guard let data = try? Data(contentsOf: base.appendingPathComponent("\(side)/imkvdb.arc")) else { continue }
            let b = [UInt8](data)
            func u32(_ at: Int) -> Int { at + 4 <= b.count ? Int(b[at]) | Int(b[at + 1]) << 8 | Int(b[at + 2]) << 16 | Int(b[at + 3]) << 24 : -1 }
            func u64(_ at: Int) -> UInt64 { (0..<8).reduce(UInt64(0)) { $0 | UInt64(b[at + $1]) << (8 * UInt64($1)) } }
            guard b.count >= 12, b[0..<4] == [0x49, 0x4D, 0x4B, 0x56] else { continue } // "IMKV"
            var at = 12
            var device: UInt64?
            for _ in 0..<u32(8) {
                let keySize = u32(at + 4), valueSize = u32(at + 8)
                guard b.count >= at + 12, b[at..<(at + 4)] == [0x49, 0x4D, 0x45, 0x4E], keySize >= 0x21, valueSize >= 8,
                      at + 12 + keySize + valueSize <= b.count else { break } // "IMEN"
                let key = at + 12, value = key + keySize
                if u64(key) == programId {
                    if b[key + 0x20] == 1 { return u64(value) }
                    if b[key + 0x20] == 3 { device = device ?? u64(value) }
                }
                at = value + valueSize
            }
            if let device { return device }
        }
        return nil
    }
}

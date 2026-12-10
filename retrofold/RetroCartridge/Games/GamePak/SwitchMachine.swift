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

import CoreGraphics
import Darwin
import Foundation
import GameController
import Metal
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

    /// Whether a folder holds a firmware dump (a system update has a couple of hundred .nca files).
    static func isFirmwareFolder(_ url: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return names.filter { $0.lowercased().hasSuffix(".nca") }.count >= 50
    }

    /// Whether a .zip holds a firmware dump.
    static func isFirmwareZip(_ data: Data) -> Bool {
        var count = 0
        zipEntries(data) { name, _, _, _, _ in if name.lowercased().hasSuffix(".nca") { count += 1 } }
        return count >= 50
    }

    /// Installs the way MeloNX's ContentManager.InstallFirmware does: every .nca (".cnmt" dropped from its name)
    /// becomes `registered/<name>.nca/00`. Written to a fresh folder first, so a bad source keeps the old firmware.
    static func installFirmware(folder: URL? = nil, zip: Data? = nil) throws {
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
        lock.withLock { latest = image; flip = (flags & 2 != 0, flags & 4 != 0) }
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
    private(set) var failure: String?
    private(set) var finished = false

    private let engine: SwitchEngine
    private let frames = SwitchFrames()
    private let metal = CAMetalLayer()
    private var held = Set<PakButton>()
    private var stopped = false
    private var lastMask: Int64 = -1
    private var lastAxes: [Int32] = []
    private var touching = false

    /// What the engine reports, kept by its C callback (which has no context).
    nonisolated(unsafe) private static var needsFirmware = false
    nonisolated(unsafe) private static var needsUpdate = false
    nonisolated(unsafe) private static var damaged = false
    nonisolated(unsafe) private static var engineMessage: String?

    init?(game: URL) {
        Self.lastError = nil
        guard SwitchSystemFiles.hasKeys else {
            Self.lastError = String(localized: "ADD YOUR SWITCH PROD.KEYS WITH LOAD A GAME FIRST")
            return nil
        }
        guard let engine = try? SwitchEngine.shared.get() else {
            Self.lastError = String(localized: "THE SWITCH ENGINE ISN'T IN THIS BUILD")
            return nil
        }
        guard engine.prepare() != 0 else {
            Self.lastError = String(localized: "THE LAST SWITCH GAME IS STILL CLOSING. TRY AGAIN IN A MOMENT")
            return nil
        }
        self.engine = engine
        hasTouch = engine.touch != nil
        Self.needsFirmware = false; Self.needsUpdate = false; Self.damaged = false; Self.engineMessage = nil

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
        setenv("TEXEL_SWITCH_RES_SCALE", "1", 1)
        setenv("TEXEL_SWITCH_PLAYER_NAME", "Player", 1)
        unsetenv("TEXEL_SWITCH_LANGUAGE")
        unsetenv("TEXEL_SWITCH_CONTROLLER")
        engine.volume?(UserDefaults.standard.object(forKey: "soundOn") == nil || UserDefaults.standard.bool(forKey: "soundOn") ? 1 : 0)

        let data = SwitchSystemFiles.dataDirectory
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let vulkan = (Bundle.main.privateFrameworksPath ?? "") + "/MoltenVK.framework/MoltenVK"
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            #if targetEnvironment(simulator)
            setenv("MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS", "0", 1)
            setenv("MVK_SUPPORTS_EXT_DYN_STATE", "0", 1)
            #endif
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
                SwitchMachine.engineMessage = String(text.prefix(2000))
            })
            withExtendedLifetime((self.metal, self.frames)) {}
            DispatchQueue.main.async {
                self.metal.removeFromSuperlayer()
                guard !self.stopped else { return }
                if result == 0 { self.finished = true; return }
                self.failure = result == -2 ? String(localized: "NOT ENOUGH MEMORY FOR THIS SWITCH GAME")
                    : SwitchMachine.damaged ? String(localized: "THIS SWITCH GAME FILE IS DAMAGED OR INCOMPLETE")
                    : SwitchMachine.needsFirmware ? String(localized: "THIS GAME NEEDS THE SWITCH FIRMWARE: ADD IT WITH LOAD A GAME")
                    : SwitchMachine.needsUpdate ? String(localized: "THIS GAME NEEDS ITS UPDATE TO START")
                    : String(localized: "THE SWITCH GAME STOPPED. CHECK YOUR KEYS ARE AS RECENT AS THE GAME")
                SwitchMachine.lastError = self.failure
            }
        }
    }

    deinit { close() }

    /// The engine runs the game by itself; each tick only sends the controls.
    func runFrame() { sendInput() }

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
        if down { held.insert(button) } else { held.remove(button) }
    }

    /// The engine's button order: A B X Y LS RS L R ZL ZR + − Left Up Right Down.
    private static let order: [PakButton?] = [.a, .b, .x, .y, nil, nil, .l, .r, .l2, .r2, .start, .select,
                                              .left, .up, .right, .down]

    private func sendInput() {
        guard !stopped else { return }
        let pad = GCController.current?.extendedGamepad ?? GCController.controllers().first?.extendedGamepad
        var mask: Int64 = 0
        var axes: [Int32] = [0, 0, 0, 0]
        func axis(_ v: Float) -> Int32 { Int32(max(-1, min(1, v)) * 32767) }
        if let pad {
            // A real controller: its sticks are the Switch's sticks, its D-Pad the D-Pad, the triggers ZL and ZR,
            // the stick clicks LS and RS.
            for (i, b) in Self.order.enumerated() { if let b, held.contains(b) { mask |= 1 << i } }
            if pad.leftTrigger.isPressed { mask |= 1 << 8 }
            if pad.rightTrigger.isPressed { mask |= 1 << 9 }
            if pad.leftThumbstickButton?.isPressed == true { mask |= 1 << 4 }
            if pad.rightThumbstickButton?.isPressed == true { mask |= 1 << 5 }
            // The Game Pak folds the left stick into the D-Pad: the D-Pad bits come from the pad's own D-Pad here.
            mask &= ~(0b1111 << 12)
            if pad.dpad.left.isPressed { mask |= 1 << 12 }
            if pad.dpad.up.isPressed { mask |= 1 << 13 }
            if pad.dpad.right.isPressed { mask |= 1 << 14 }
            if pad.dpad.down.isPressed { mask |= 1 << 15 }
            axes = [axis(pad.leftThumbstick.xAxis.value), axis(pad.leftThumbstick.yAxis.value),
                    axis(pad.rightThumbstick.xAxis.value), axis(pad.rightThumbstick.yAxis.value)]
        } else {
            // On screen: the D-Pad is the left stick (what Switch games move with), the other buttons as printed.
            for (i, b) in Self.order.enumerated() where i < 12 { if let b, held.contains(b) { mask |= 1 << i } }
            let x = (held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0)
            let y = (held.contains(.up) ? 1 : 0) - (held.contains(.down) ? 1 : 0)
            let scale: Float = x != 0 && y != 0 ? 0.7071 : 1
            axes = [axis(Float(x) * scale), axis(Float(y) * scale), 0, 0]
        }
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
        if paused { engine.input(0, 0, 0, 0, 0); lastMask = -1 }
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
        engine.input(0, 0, 0, 0, 0)
        engine.stop()
    }
}

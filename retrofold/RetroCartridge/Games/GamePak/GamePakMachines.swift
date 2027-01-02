// GamePakMachines.swift
// RetroCartridge
//
// The consoles behind the Game Pak: Game Boy / Color (SameBoy, linked in), and
// the others through libretro cores loaded from frameworks inside the app by a
// small libretro host (GBCore): Game Boy Advance (mGBA), Nintendo DS (melonDS DS),
// NES (FCEUmm), Super Nintendo (bsnes), Master System / Game Gear (Gearsystem),
// Mega Drive (clownmdemu), PC Engine (Beetle PCE Fast) and PlayStation (PCSX
// ReARMed). None of them needs a JIT.

import CoreGraphics
import Foundation
import GBCore

/// A button of any of the consoles, by its SNES position. GBA adds L and R; SNES and DS add X and Y; the
/// PlayStation adds L2 and R2. PakSystem.label gives each console's own names.
enum PakButton: CaseIterable {
    case up, down, left, right, a, b, x, y, l, r, l2, r2, start, select
    /// Stick clicks (the Switch's LS and RS).
    case l3, r3
}

protocol GamePakMachine: AnyObject {
    var frameTime: TimeInterval { get }
    var sampleRate: Double { get }
    /// The picture's size in pixels (for the layout and touch).
    var pixelSize: CGSize { get }
    /// The shape the picture is shown at (width / height): the core's own when it gives one (NES and SNES
    /// pixels aren't square), else the pixels'.
    var displayAspect: CGFloat { get }
    var hasTouch: Bool { get }
    func runFrame()
    func makeImage() -> CGImage?
    func set(_ button: PakButton, _ down: Bool)
    func touch(x: Int, y: Int, pressed: Bool)
    func readAudio(_ out: UnsafeMutablePointer<Int16>, _ maxFrames: Int) -> Int
    func battery() -> Data?
    func loadBattery(_ data: Data)
    func state() -> Data?
    func loadState(_ data: Data)
    func close()
    /// Consoles that run on their own threads (the Switch) stop and go on with the Game Pak's pause.
    func setPaused(_ paused: Bool)
    /// The 3DS circle pad, from -1 to 1 (y down).
    func setStick(_ x: Double, _ y: Double)
    /// The on-screen sticks (the Switch's), from -1 to 1 (y up); zero when let go.
    func setSticks(left: CGPoint, right: CGPoint)
    /// The player's cheat codes, one per line (replaces the previous ones). False: this console takes none.
    func setCheats(_ lines: [String]) -> Bool
    /// Snapshots are small and quick enough to take every few frames, for rewinding.
    var rewindable: Bool { get }
    /// Set when the game stopped by itself: why (nil while it runs, or when it ended normally).
    var failure: String? { get }
    /// The game ended by itself.
    var finished: Bool { get }
    /// Engines that run by themselves (the Switch): how many different pictures the game has drawn so far (nil:
    /// one picture per frame run). A requirement, not only a default: the Game Pak holds its machine as
    /// "any GamePakMachine", and a default alone would always answer for it.
    var engineFrames: Int? { get }
    /// The game's own frame rate when the engine measures it, for a picture that stands still (nil: none).
    var gameFPS: Double? { get }
    /// Engines that play their own sound (the Switch): on or off.
    func setGameSound(_ on: Bool)
}

extension GamePakMachine {
    var engineFrames: Int? { nil }
    var gameFPS: Double? { nil }
    func setGameSound(_ on: Bool) {}
    func setPaused(_ paused: Bool) {}
    func setStick(_ x: Double, _ y: Double) {}
    func setSticks(left: CGPoint, right: CGPoint) {}
    func setCheats(_ lines: [String]) -> Bool { false }
    var rewindable: Bool { false }
    var failure: String? { nil }
    var finished: Bool { false }
}

private func rgbxImage(_ px: UnsafePointer<UInt32>, width: Int, height: Int) -> CGImage? {
    let data = Data(bytes: px, count: width * height * 4)
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                   space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
}

// MARK: - Game Boy / Game Boy Color

final class SameBoyMachine: GamePakMachine {
    private var core: OpaquePointer?
    let sampleRate: Double = 48_000
    let frameTime: TimeInterval = 70224.0 / 4194304.0
    let pixelSize = CGSize(width: 160, height: 144)
    let displayAspect: CGFloat = 160 / 144
    let hasTouch = false

    init?(rom: URL) {
        guard let data = try? Data(contentsOf: rom), let k = gbk_create(1, 48_000) else { return nil }
        core = k
        data.withUnsafeBytes { gbk_load_rom(k, $0.bindMemory(to: UInt8.self).baseAddress, data.count) }
    }

    deinit { close() }

    func runFrame() { if let core { gbk_run_frame(core) } }

    func makeImage() -> CGImage? {
        guard let core, let px = gbk_pixels(core) else { return nil }
        return rgbxImage(px, width: 160, height: 144)
    }

    func set(_ button: PakButton, _ down: Bool) {
        guard let core else { return }
        let key: Int
        switch button {
        case .up: key = Int(GBK_UP)
        case .down: key = Int(GBK_DOWN)
        case .left: key = Int(GBK_LEFT)
        case .right: key = Int(GBK_RIGHT)
        case .a: key = Int(GBK_A)
        case .b: key = Int(GBK_B)
        case .start: key = Int(GBK_START)
        case .select: key = Int(GBK_SELECT)
        default: return
        }
        gbk_set_key(core, Int32(key), down ? 1 : 0)
    }

    func touch(x: Int, y: Int, pressed: Bool) {}

    var rewindable: Bool { core != nil }

    func setCheats(_ lines: [String]) -> Bool {
        guard let core else { return false }
        _ = gbk_set_cheats(core, lines.joined(separator: "\n"))
        return true
    }

    func readAudio(_ out: UnsafeMutablePointer<Int16>, _ maxFrames: Int) -> Int {
        guard let core else { return 0 }
        return Int(gbk_read_audio(core, out, maxFrames))
    }

    func battery() -> Data? {
        guard let core else { return nil }
        let n = gbk_battery_size(core)
        guard n > 0 else { return nil }
        var buf = Data(count: n)
        let written = buf.withUnsafeMutableBytes { gbk_battery_save(core, $0.bindMemory(to: UInt8.self).baseAddress, n) }
        return written > 0 ? buf.prefix(written) : nil
    }

    func loadBattery(_ data: Data) {
        guard let core else { return }
        data.withUnsafeBytes { gbk_battery_load(core, $0.bindMemory(to: UInt8.self).baseAddress, data.count) }
    }

    func state() -> Data? {
        guard let core else { return nil }
        let n = gbk_state_size(core)
        guard n > 0 else { return nil }
        var buf = Data(count: n)
        buf.withUnsafeMutableBytes { gbk_state_save(core, $0.bindMemory(to: UInt8.self).baseAddress) }
        return buf
    }

    func loadState(_ data: Data) {
        guard let core else { return }
        _ = data.withUnsafeBytes { gbk_state_load(core, $0.bindMemory(to: UInt8.self).baseAddress, data.count) }
    }

    func close() {
        if let core { gbk_destroy(core) }
        core = nil
    }
}

// MARK: - The other consoles (libretro cores in frameworks)

final class RetroCoreMachine: GamePakMachine {
    let frameTime: TimeInterval
    let sampleRate: Double
    let hasTouch: Bool
    private var openFlag = false
    /// Only one libretro core runs at a time (GBCore keeps it in one place). A machine replaced by a newer one
    /// must not touch the newer one's core: each has a token, and only the current one acts.
    nonisolated(unsafe) private static var currentToken = 0
    nonisolated(unsafe) private static var lastToken = 0
    private let token: Int
    private var open: Bool { openFlag && Self.currentToken == token }
    private(set) var pixelSize: CGSize
    /// The core's shape, kept for consoles whose pixels aren't square; GBA and DS keep their pixels' shape.
    private let usesCoreAspect: Bool
    /// The 3DS's snapshot runs to well over a hundred megabytes: its games keep their own saves instead.
    private let keepsSnapshots: Bool
    var displayAspect: CGFloat {
        let own = pixelSize.height > 0 ? pixelSize.width / pixelSize.height : 4 / 3
        guard usesCoreAspect, open else { return own }
        let core = lr_aspect()
        return core > 0.2 && core < 5 ? CGFloat(core) : own
    }

    /// Why the last start failed, for the library screen.
    nonisolated(unsafe) static var lastError: String?
    /// The 3DS went back to software by itself (the start before, with the graphics chip, never got to a picture):
    /// the game says so once.
    nonisolated(unsafe) static var gpuGaveUp = false
    /// This game started with the graphics chip, and no picture of it has come yet.
    private var gpuTrial = false
    private var runs = 0

    init?(system: PakSystem, rom: URL, saveDir: URL) {
        guard let name = system.coreName else { return nil }
        guard let fw = Bundle.main.privateFrameworksURL?.appendingPathComponent("\(name).framework/\(name)"),
              FileManager.default.fileExists(atPath: fw.path) else {
            Self.lastError = "\(name) missing"
            return nil
        }
        let sys = saveDir.appendingPathComponent("system", isDirectory: true)
        try? FileManager.default.createDirectory(at: sys, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: saveDir, withIntermediateDirectories: true)
        Self.lastToken += 1
        token = Self.lastToken
        // The 3DS core (Azahar): drawn by the graphics chip (Vulkan through MoltenVK; the host copies each picture
        // back) unless the player chose software, the CPU interpreted (no JIT on iOS), the two screens stacked,
        // the touch screen under the finger. Without a working Vulkan the host starts the game again in software.
        // The 3DS is emulated as the original model first (2 CPU cores, 268 MHz: much lighter than the New 3DS's
        // 4 cores at 804 MHz); a game made only for the New 3DS is opened again as one.
        var models = system == .n3ds ? ["Old 3DS", "New 3DS"] : [""]
        var gpu = system == .n3ds && GamePakSettings.n3dsGPU
        #if targetEnvironment(simulator)
        // The simulator's Metal stops the app on what the core's Vulkan renderer asks of it: software there
        // (« -n3dsGPUInSimulator YES » tries all the same: the test of the start that fails, then goes to software).
        gpu = gpu && UserDefaults.standard.bool(forKey: "n3dsGPUInSimulator")
        #endif
        if gpu, GamePakSettings.n3dsGPUPending {
            // The start before, with the graphics chip, never got to a picture: software from now on (the player
            // can choose FAST again in the settings).
            GamePakSettings.n3dsGPU = false
            Self.gpuGaveUp = true
            gpu = false
            GamePakLog.write("3DS: the start with the graphics chip never got to a picture; back to software")
        }
        GamePakSettings.n3dsGPUPending = gpu
        while true {
            let model = models.removeFirst()
            lr_clear_options()
            if system == .n3ds {
                for (key, value) in [("citra_graphics_api", gpu ? "Vulkan" : "Software"), ("citra_use_fastinterp", "enabled"),
                                     ("citra_use_hw_shader", gpu ? "enabled" : "disabled"), ("citra_resolution_factor", "1"),
                                     ("citra_shaders_accurate_mul", "disabled"), ("citra_audio_emulation", "hle"),
                                     ("citra_is_new_3ds", model),
                                     ("citra_cpu_clock_percentage", String(GamePakSettings.n3dsClock)),
                                     ("citra_layout_option", "default"), ("citra_swap_screen", "disabled"),
                                     ("citra_enable_touch_touchscreen", "enabled"), ("citra_enable_mouse_touchscreen", "disabled"),
                                     ("citra_analog_function", "c_stick")] {
                    lr_set_option(key, value)
                }
                lr_set_hw_fallback("citra_graphics_api", "Software")
                lr_set_hw_fallback("citra_use_hw_shader", "disabled")
                if gpu {
                    lr_set_vulkan_driver((Bundle.main.privateFrameworksPath ?? "") + "/MoltenVK.framework/MoltenVK")
                } else {
                    lr_set_vulkan_driver(nil)
                }
            } else {
                lr_set_vulkan_driver(nil)
            }
            guard lr_open(fw.path, sys.path, saveDir.path) == 0 else {
                Self.lastError = String(cString: lr_error())
                GamePakSettings.n3dsGPUPending = false
                return nil
            }
            if lr_load(rom.path) == 0 { break }
            Self.lastError = String(cString: lr_error())
            lr_close()
            if models.isEmpty {
                // A game the core refuses is no fault of the graphics chip.
                GamePakSettings.n3dsGPUPending = false
                return nil
            }
        }
        gpuTrial = gpu
        Self.currentToken = token
        openFlag = true
        hasTouch = system == .nds || system == .n3ds
        usesCoreAspect = system != .nds && system != .gba && system != .n3ds
        keepsSnapshots = system != .n3ds
        frameTime = 1 / lr_fps()
        sampleRate = lr_sample_rate()
        pixelSize = system.startSize
    }

    deinit { close() }

    func runFrame() {
        guard open else { return }
        lr_run_frame()
        guard gpuTrial else { return }
        runs += 1
        // The graphics chip's pictures arrive (or the host went to software by itself): the start is a good one.
        if lr_hw_frames() >= 30 || lr_hw_device().pointee == 0 {
            gpuTrial = false
            GamePakSettings.n3dsGPUPending = false
        }
    }

    func makeImage() -> CGImage? {
        guard open else { return nil }
        var w: Int32 = 0, h: Int32 = 0
        guard let px = lr_pixels(&w, &h), w > 0, h > 0 else { return nil }
        pixelSize = CGSize(width: Int(w), height: Int(h))
        return rgbxImage(px, width: Int(w), height: Int(h))
    }

    func set(_ button: PakButton, _ down: Bool) {
        let id: Int
        switch button {
        case .up: id = Int(LR_UP)
        case .down: id = Int(LR_DOWN)
        case .left: id = Int(LR_LEFT)
        case .right: id = Int(LR_RIGHT)
        case .a: id = Int(LR_A)
        case .b: id = Int(LR_B)
        case .x: id = Int(LR_X)
        case .y: id = Int(LR_Y)
        case .l: id = Int(LR_L)
        case .r: id = Int(LR_R)
        case .l2: id = Int(LR_L2)
        case .r2: id = Int(LR_R2)
        case .start: id = Int(LR_START)
        case .select: id = Int(LR_SELECT)
        case .l3, .r3: return
        }
        lr_set_button(Int32(id), down ? 1 : 0)
    }

    func touch(x: Int, y: Int, pressed: Bool) { lr_set_pointer(Int32(x), Int32(y), pressed ? 1 : 0) }

    /// Consoles whose snapshot is a few megabytes at most (not the DS, PlayStation or 3DS).
    var rewindable: Bool { open && keepsSnapshots && (1...(3 << 20)).contains(lr_state_size()) }

    func setCheats(_ lines: [String]) -> Bool {
        guard open else { return false }
        return lr_set_cheats(lines.joined(separator: "\n")) >= 0
    }

    func setStick(_ x: Double, _ y: Double) {
        guard open else { return }
        lr_set_analog(0, Int32(max(-1, min(1, x)) * 32767), Int32(max(-1, min(1, y)) * 32767))
    }

    func readAudio(_ out: UnsafeMutablePointer<Int16>, _ maxFrames: Int) -> Int {
        open ? Int(lr_read_audio(out, maxFrames)) : 0
    }

    func battery() -> Data? {
        guard open, let p = lr_sram() else { return nil }
        let n = lr_sram_size()
        return n > 0 ? Data(bytes: p, count: n) : nil
    }

    func loadBattery(_ data: Data) {
        guard open, let p = lr_sram() else { return }
        let n = min(lr_sram_size(), data.count)
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress { p.update(from: base.assumingMemoryBound(to: UInt8.self), count: n) }
        }
    }

    func state() -> Data? {
        guard open, keepsSnapshots else { return nil }
        let n = lr_state_size()
        guard n > 0 else { return nil }
        var buf = Data(count: n)
        let ok = buf.withUnsafeMutableBytes { lr_state_save($0.bindMemory(to: UInt8.self).baseAddress, n) }
        return ok == 0 ? buf : nil
    }

    func loadState(_ data: Data) {
        guard open, keepsSnapshots else { return }
        _ = data.withUnsafeBytes { lr_state_load($0.bindMemory(to: UInt8.self).baseAddress, data.count) }
    }

    func close() {
        if open {
            // Left before thirty pictures: a good start all the same, unless none came at all.
            if gpuTrial, runs == 0 || lr_hw_frames() > 0 { GamePakSettings.n3dsGPUPending = false }
            gpuTrial = false
            lr_close()
            Self.currentToken = 0
        }
        openFlag = false
    }
}

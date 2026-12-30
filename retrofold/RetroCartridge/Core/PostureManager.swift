//
//  PostureManager.swift
//  RetroCartridge
//

import SwiftUI
import Observation

@Observable
final class PostureManager {
    
    /// The device posture, derived from which display the app is on.
    private(set) var currentPosture: DevicePosture = .closed
    
    /// True on the outer (cover) display, false on the inner display.
    private(set) var isCompactWidth: Bool = false
    
    init() {}
    
    /// Updates the posture from the display the app is on, measured by its full
    /// screen size. Unlike size classes this stays stable whatever orientation
    /// the scene is locked in.
    ///
    /// The first measurement at launch is 0×0, before the window has a
    /// size. It's ignored: read as the outer display, it made a launch on
    /// the inner display look like an unfold, which inserted the cartridge
    /// instead of showing the shelf.
    func updateDisplay(fullScreenSize: CGSize) {
        guard fullScreenSize.width > 0, fullScreenSize.height > 0 else { return }
        // Simulator tests (« -emulateCover YES »): the outer display's layout, in a 678 × 466 frame.
        let display = UserDefaults.standard.bool(forKey: "emulateCover") ? .outer : DuoDisplay(size: fullScreenSize)
        isCompactWidth = display == .outer
        currentPosture = display == .inner ? .fullyOpen : .closed
    }
}

/// Identifies the iPhone Duo display from its full-screen size in points,
/// which works in any orientation: the outer display is ≈466×678 pt and the
/// inner display ≈669×871 pt. Any other iPhone, and an iPad, counts as the inner display.
enum DuoDisplay: Equatable {
    case outer
    case inner
    
    init(size: CGSize) {
        // L'écran extérieur du Duo est petit et presque carré (≈ 466 × 678 pt, rapport 1,45). Un iPhone
        // classique est long et fin (rapport ≈ 2,2) : il prend la console entière, jouable sans charnière.
        // An iPad has no cover display: whatever size its window is, it takes the whole console.
        let short = min(size.width, size.height), long = max(size.width, size.height)
        self = !DeviceKind.isPad && short < 600 && long / max(short, 1) < 1.75 ? .outer : .inner
    }
}

/// What kind of device this is, from the hardware's model name: it can be asked from any thread.
enum DeviceKind {
    /// An iPhone Duo, from the size of whichever display it is using: both of them are near square, no other
    /// iPhone is.
    static func isDuo(display size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return !isPad && short > 0 && long / short < 1.75
    }

    static let isPad: Bool = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated.hasPrefix("iPad")
        }
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        guard size > 0 else { return false }
        var name = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &name, &size, nil, 0)
        return String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self).hasPrefix("iPad")
    }()
}

//
// ControllerView.swift
// RetroCartridge
//
// Handheld-style control deck: D-Pad, staggered A/B buttons, Select/Start
// pills and a speaker grille, filling the lower half of the unfolded display.
// Sizes scale with the available space.
//

import SwiftUI

public struct ControllerView: View {
    @Environment(AppState.self) private var appState
    @Environment(HapticManager.self) private var hapticManager
    @Environment(AudioManager.self) private var audioManager
    @Environment(StoreManager.self) private var storeManager
    /// SLIDE BETWEEN BUTTONS: A and B pass the finger on to each other.
    @State private var actionSlide = ConsoleSlide()
    /// Bumped when a cartridge's games change view (grid or list): the "more" button under the name follows.
    @State private var pakTick = 0

    public init() {}

    public var body: some View {
        let theme = SkinManager.theme(for: storeManager.effectiveSkin(appState.selectedSkin))

        GeometryReader { geo in
            let unit = min(geo.size.width / 5.2, geo.size.height / 4.2, 110)

            ZStack {
                VStack(spacing: 0) {
                    Spacer(minLength: unit * 0.2)

                    brandLabel(theme: theme, unit: unit)
                        .accessibilityHidden(true)
                        // A cartridge's games shown as a list on the console's screen: their "more" menu (order,
                        // grid, the Switch's guide…) right under the name, in the print of the case.
                        .overlay(alignment: .top) {
                            let _ = pakTick
                            if let pak = appState.activeGame as? GamePakGame, pak.gameState == .menu, pak.guidePage == nil,
                               GamePakSettings.libraryList, !appState.isEjecting {
                                let size = max(30, unit * 0.42)
                                GamePakLibraryMenu(game: pak, sort: GamePakSettings.librarySort) {
                                    Image(systemName: "ellipsis")
                                        .font(.system(size: size * 0.42, weight: .bold))
                                        .foregroundStyle(theme.textColor.opacity(0.8))
                                        .frame(width: size, height: size)
                                        .background(Circle().stroke(theme.textColor.opacity(0.4), lineWidth: 1.5))
                                        .contentShape(Circle().inset(by: -6))
                                }
                                .offset(y: unit * 0.17 + 8)
                            }
                        }
                        .zIndex(1)

                    Spacer(minLength: unit * 0.3)

                    HStack(alignment: .center) {
                        DPadView(size: unit * 1.75, theme: theme) { action in
                            press(action)
                        } onRelease: { action in
                            appState.activeGame?.handleInput(action: action)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Directional pad")
                        .accessibilityHint("Touch and drag to steer, or use the actions for a single step.")
                        .accessibilityAddTraits(.allowsDirectInteraction)
                        .accessibilityActions {
                            Button("Up") { tapDirection(.dpadUpPressed, release: .dpadUpReleased) }
                            Button("Down") { tapDirection(.dpadDownPressed, release: .dpadDownReleased) }
                            Button("Left") { tapDirection(.dpadLeftPressed, release: .dpadLeftReleased) }
                            Button("Right") { tapDirection(.dpadRightPressed, release: .dpadRightReleased) }
                        }

                        Spacer(minLength: unit * 0.3)

                        actionButtons(theme: theme, unit: unit)
                    }
                    .padding(.horizontal, unit * 0.35)

                    Spacer(minLength: unit * 0.3)

                    startSelectButtons(theme: theme, unit: unit)

                    Spacer(minLength: unit * 0.35)
                }

                SpeakerGrille(unit: unit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(unit * 0.3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                // The menu, always in sight while playing (also two quick SELECTs, or START in the built-in games).
                if appState.activeGame?.gameState == .playing {
                    Button {
                        hapticManager.playHaptic(.buttonPress)
                        audioManager.playCartridgeClick()
                        appState.pauseMenuPage = .main
                        appState.pauseMenuSelection = .resume
                        appState.activeGame?.pause()
                    } label: {
                        HStack(spacing: unit * 0.06) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: unit * 0.13, weight: .bold))
                            Text("MENU")
                                .font(.pixel(unit * 0.12, bold: true))
                        }
                        .foregroundStyle(theme.textColor.opacity(0.75))
                        .padding(.horizontal, unit * 0.14)
                        .padding(.vertical, unit * 0.08)
                        .background(Capsule().stroke(theme.textColor.opacity(0.35), lineWidth: 1.5))
                        .contentShape(Capsule())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(unit * 0.25)
                    .accessibilityLabel("Menu")
                }
            }
        }
        .onGamePakStateChange { pakTick += 1 }
        // A game controller drives the pause menu too, while a Game Pak game is paused.
        .onReceive(NotificationCenter.default.publisher(for: GamePakGame.pauseMenuInput)) { note in
            if let action = note.object as? GameInputAction, appState.isPauseMenuActive { press(action) }
        }
    }

    // MARK: - Input

    private func press(_ action: GameInputAction) {
        // The console ignores input while the tube powers off
        guard !appState.isEjecting else { return }
        hapticManager.playHaptic(.buttonPress)

        // While paused, the D-Pad and A / B drive the pause menu. Start
        // still reaches the game, which resumes itself.
        if appState.isPauseMenuActive {
            guard action != .buttonStartPressed else {
                appState.pauseMenuSelection = .resume
                appState.activeGame?.handleInput(action: action)
                return
            }
            let outcome = PauseMenu.handle(
                action,
                appState: appState,
                screenModes: PauseMenu.availableScreenModes(store: storeManager),
                currentScreen: storeManager.effectiveScreenSettings(appState.screenSettings).mode
            )
            switch outcome {
            case .moved, .changed:
                audioManager.playGameSound(.moveTick)
            case .confirmed:
                audioManager.playCartridgeClick()
            case .ignored:
                break
            }
            return
        }

        // On the title and game-over screens, left / right switch modes
        if action == .dpadLeftPressed || action == .dpadRightPressed,
           appState.cycleMode(by: action == .dpadLeftPressed ? -1 : 1) {
            audioManager.playGameSound(.moveTick)
            return
        }

        appState.activeGame?.handleInput(action: action)
    }

    /// One D-Pad step for VoiceOver actions: a press, then the release a
    /// moment later, as a quick tap would send.
    private func tapDirection(_ action: GameInputAction, release: GameInputAction) {
        press(action)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            appState.activeGame?.handleInput(action: release)
        }
    }

    // MARK: - Pieces

    private func brandLabel(theme: SkinTheme, unit: CGFloat) -> some View {
        HStack(spacing: unit * 0.08) {
            Circle()
                .fill(theme.actionButtonColor)
                .frame(width: unit * 0.09, height: unit * 0.09)
            // One word in two weights, so no gap between the halves.
            HStack(spacing: 0) {
                Text("RETRO")
                    .font(.pixel(unit * 0.17, bold: true))
                Text("FOLD")
                    .font(.pixel(unit * 0.17))
                    .tracking(unit * 0.02)
            }
        }
        .foregroundStyle(theme.textColor.opacity(0.7))
        .shadow(color: .white.opacity(0.15), radius: 0, y: 1)
    }

    private func actionButtons(theme: SkinTheme, unit: CGFloat) -> some View {
        HStack(alignment: .top, spacing: unit * 0.22) {
            ConsoleButton(slide: actionSlide, slideID: "B") {
                press(.buttonBPressed)
            } onRelease: {
                appState.activeGame?.handleInput(action: .buttonBReleased)
            } label: { isPressed in
                RoundActionButton(letter: "B", size: unit * 0.78, theme: theme, isPressed: isPressed)
            }
            .consoleControl("B button") {
                press(.buttonBPressed)
            } release: {
                appState.activeGame?.handleInput(action: .buttonBReleased)
            }
            .offset(y: unit * 0.3)

            ConsoleButton(slide: actionSlide, slideID: "A") {
                press(.buttonAPressed)
            } onRelease: {
                appState.activeGame?.handleInput(action: .buttonAReleased)
            } label: { isPressed in
                RoundActionButton(letter: "A", size: unit * 0.78, theme: theme, isPressed: isPressed)
            }
            .consoleControl("A button") {
                press(.buttonAPressed)
            } release: {
                appState.activeGame?.handleInput(action: .buttonAReleased)
            }
            .offset(y: -unit * 0.15)
        }
        .rotationEffect(.degrees(-8))
    }

    private func startSelectButtons(theme: SkinTheme, unit: CGFloat) -> some View {
        HStack(spacing: unit * 0.45) {
            ConsoleButton {
                select()
            } label: { isPressed in
                PillButton(title: "SELECT", unit: unit, theme: theme, isPressed: isPressed)
            }
            .consoleControl("Select", hint: "Ejects the cartridge.") {
                eject()
            }

            ConsoleButton {
                press(.buttonStartPressed)
            } label: { isPressed in
                PillButton(title: "START", unit: unit, theme: theme, isPressed: isPressed)
            }
            .consoleControl("Start", hint: "Pauses or resumes the game.") {
                press(.buttonStartPressed)
            }
        }
    }

    /// Select ejects the cartridge: the tube powers off, then the library returns.
    /// SELECT ejects, except in a Game Pak game, where it is the game's Select (twice quickly: pause menu).
    private func select() {
        if let pak = appState.activeGame as? GamePakGame, pak.gameState == .playing, !appState.isEjecting {
            hapticManager.playHaptic(.buttonPress)
            pak.selectTapped()
            return
        }
        eject()
    }

    private func eject() {
        guard !appState.isEjecting else { return }
        hapticManager.playHaptic(.buttonPress)
        audioManager.playCartridgeClick()
        appState.ejectCartridge()
    }
}

// MARK: - Accessibility

extension View {
    /// Exposes a console control to VoiceOver as a named button. It can be
    /// played directly (touches pass straight through for real-time play) or
    /// activated with a double tap, which presses and releases it.
    func consoleControl(
        _ name: LocalizedStringKey,
        hint: LocalizedStringKey = "",
        press: @escaping () -> Void,
        release: @escaping () -> Void = {}
    ) -> some View {
        self
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityHint(hint)
            .accessibilityAddTraits([.isButton, .allowsDirectInteraction])
            .accessibilityAction {
                press()
                release()
            }
    }
}

// MARK: - Press-driven button

/// Fires `onPress` the moment a finger touches down (not on lift, like a
/// SwiftUI `Button`), which keeps game input latency as low as possible.
///
/// With SLIDE BETWEEN BUTTONS, the buttons of one group (A and B) pass the finger on: slid from one onto the
/// other, the first lets go and the second is pressed.
struct ConsoleButton<Label: View>: View {
    /// The group this button slides within, and its name there (none: a button on its own).
    var slide: ConsoleSlide? = nil
    var slideID = ""
    let onPress: () -> Void
    var onRelease: () -> Void = {}
    @ViewBuilder let label: (_ isPressed: Bool) -> Label

    @State private var isPressed = false
    /// The button of the group this finger holds now.
    @State private var held: String?

    var body: some View {
        label((isPressed && held == slideID) || (slide != nil && slide?.down == slideID))
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                guard let slide else { return }
                slide.frames[slideID] = frame
                slide.actions[slideID] = (onPress, onRelease)
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        guard isPressed else {
                            isPressed = true
                            held = slideID
                            onPress()
                            return
                        }
                        guard let slide, GamePakSettings.slideButtons, let now = held,
                              let over = slide.button(at: value.location), over != now else { return }
                        slide.actions[now]?.release()
                        slide.actions[over]?.press()
                        held = over
                        slide.down = over == slideID ? nil : over
                    }
                    .onEnded { _ in
                        isPressed = false
                        if let slide, let now = held, now != slideID {
                            slide.actions[now]?.release()
                            slide.down = nil
                        } else {
                            onRelease()
                        }
                        held = nil
                    }
            )
    }
}

/// Where the buttons of a group are on the display, what each one does, and the one a finger slid onto.
@MainActor @Observable final class ConsoleSlide {
    @ObservationIgnored var frames: [String: CGRect] = [:]
    @ObservationIgnored var actions: [String: (press: () -> Void, release: () -> Void)] = [:]
    var down: String?

    func button(at point: CGPoint) -> String? { frames.first { $0.value.contains(point) }?.key }
}

// MARK: - D-Pad

struct DPadView: View {
    let size: CGFloat
    let theme: SkinTheme
    let onPress: (GameInputAction) -> Void
    let onRelease: (GameInputAction) -> Void

    @State private var activeDirection: GameInputAction?

    var body: some View {
        let arm = size / 3

        ZStack {
            // Recessed well molded into the shell
            Circle()
                .fill(Color.black.opacity(0.12))
                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1).offset(y: 1))
                .frame(width: size * 1.14, height: size * 1.14)

            ZStack {
                cross(arm: arm)
                    .fill(theme.buttonColor)
                    .overlay(
                        cross(arm: arm).fill(
                            LinearGradient(
                                colors: [.white.opacity(0.14), .clear, .black.opacity(0.3)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    )
                    .shadow(color: .black.opacity(0.45), radius: 3, y: 3)

                // Direction arrows
                ForEach(Array(arrows.enumerated()), id: \.offset) { _, item in
                    Image(systemName: "arrowtriangle.\(item.symbol).fill")
                        .font(.system(size: arm * 0.26))
                        .foregroundStyle(Color.white.opacity(activeDirection == item.action ? 0.4 : 0.16))
                        .offset(x: item.offset.x * arm, y: item.offset.y * arm)
                }

                // Center dimple
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.black.opacity(0.35), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: arm * 0.35
                        )
                    )
                    .frame(width: arm * 0.7, height: arm * 0.7)
            }
            .rotation3DEffect(tilt.angle, axis: tilt.axis, perspective: 0.6)
            .animation(.spring(response: 0.15, dampingFraction: 0.7), value: activeDirection)
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.location.x - size / 2
                    let dy = value.location.y - size / 2
                    let deadzone = arm * 0.3

                    var newDirection: GameInputAction?
                    if abs(dx) > abs(dy) {
                        if dx > deadzone { newDirection = .dpadRightPressed }
                        else if dx < -deadzone { newDirection = .dpadLeftPressed }
                    } else {
                        if dy > deadzone { newDirection = .dpadDownPressed }
                        else if dy < -deadzone { newDirection = .dpadUpPressed }
                    }

                    if newDirection != activeDirection {
                        releaseActiveDirection()
                        activeDirection = newDirection
                        if let newDirection { onPress(newDirection) }
                    }
                }
                .onEnded { _ in
                    releaseActiveDirection()
                    activeDirection = nil
                }
        )
    }

    /// Sends the matching release event for the held direction, so games that
    /// track held state (e.g. the Brick Breaker paddle) stop moving.
    private func releaseActiveDirection() {
        switch activeDirection {
        case .dpadUpPressed: onRelease(.dpadUpReleased)
        case .dpadDownPressed: onRelease(.dpadDownReleased)
        case .dpadLeftPressed: onRelease(.dpadLeftReleased)
        case .dpadRightPressed: onRelease(.dpadRightReleased)
        default: break
        }
    }

    private func cross(arm: CGFloat) -> some Shape {
        CrossShape(armWidth: arm, cornerRadius: arm * 0.18)
    }

    private var arrows: [(symbol: String, action: GameInputAction, offset: CGPoint)] {
        [
            ("up", .dpadUpPressed, CGPoint(x: 0, y: -1.05)),
            ("down", .dpadDownPressed, CGPoint(x: 0, y: 1.05)),
            ("left", .dpadLeftPressed, CGPoint(x: -1.05, y: 0)),
            ("right", .dpadRightPressed, CGPoint(x: 1.05, y: 0))
        ]
    }

    /// The cross rocks toward the pressed direction, like a real pivoting D-Pad.
    private var tilt: (angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat)) {
        let degrees = 12.0
        switch activeDirection {
        case .dpadUpPressed: return (.degrees(degrees), (1, 0, 0))
        case .dpadDownPressed: return (.degrees(-degrees), (1, 0, 0))
        case .dpadLeftPressed: return (.degrees(-degrees), (0, 1, 0))
        case .dpadRightPressed: return (.degrees(degrees), (0, 1, 0))
        default: return (.zero, (1, 0, 0))
        }
    }
}

/// A plus-shaped D-Pad outline with rounded arm tips.
struct CrossShape: Shape {
    var armWidth: CGFloat
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let vertical = CGRect(x: rect.midX - armWidth / 2, y: rect.minY, width: armWidth, height: rect.height)
        let horizontal = CGRect(x: rect.minX, y: rect.midY - armWidth / 2, width: rect.width, height: armWidth)
        return Path(roundedRect: vertical, cornerRadius: cornerRadius)
            .union(Path(roundedRect: horizontal, cornerRadius: cornerRadius))
    }
}

// MARK: - Buttons

struct RoundActionButton: View {
    let letter: String
    let size: CGFloat
    let theme: SkinTheme
    let isPressed: Bool

    var body: some View {
        VStack(spacing: size * 0.14) {
            ZStack {
                // Molded well
                Circle()
                    .fill(Color.black.opacity(0.14))
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1).offset(y: 1))
                    .frame(width: size * 1.16, height: size * 1.16)

                Circle()
                    .fill(theme.actionButtonColor)
                    .overlay(
                        Circle().fill(
                            RadialGradient(
                                colors: [.white.opacity(0.35), .clear],
                                center: UnitPoint(x: 0.35, y: 0.28),
                                startRadius: 0,
                                endRadius: size * 0.55
                            )
                        )
                    )
                    .overlay(
                        Circle().fill(
                            LinearGradient(colors: [.clear, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom)
                        )
                    )
                    .overlay(Circle().stroke(Color.black.opacity(0.3), lineWidth: 1))
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(isPressed ? 0.2 : 0.45), radius: isPressed ? 1 : 4, y: isPressed ? 1 : 4)
                    .scaleEffect(isPressed ? 0.93 : 1)
                    .offset(y: isPressed ? 2 : 0)
            }

            Text(letter)
                .font(.pixel(size * 0.26, bold: true))
                .foregroundStyle(theme.textColor.opacity(0.7))
        }
        .animation(.spring(response: 0.12, dampingFraction: 0.6), value: isPressed)
    }
}

struct PillButton: View {
    let title: String
    let unit: CGFloat
    let theme: SkinTheme
    let isPressed: Bool

    var body: some View {
        VStack(spacing: unit * 0.14) {
            Capsule()
                .fill(theme.buttonColor.opacity(0.85))
                .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom)))
                .frame(width: unit * 0.58, height: unit * 0.17)
                .shadow(color: .black.opacity(isPressed ? 0.1 : 0.35), radius: isPressed ? 0.5 : 2, y: isPressed ? 0.5 : 2)
                .offset(y: isPressed ? 1.5 : 0)
                .rotationEffect(.degrees(-25))

            Text(title)
                .font(.pixel(unit * 0.12))
                .tracking(unit * 0.015)
                .foregroundStyle(theme.textColor.opacity(0.6))
        }
        .padding(unit * 0.08)
        .animation(.spring(response: 0.12, dampingFraction: 0.6), value: isPressed)
    }
}

/// Diagonal speaker slots in the corner of the shell.
struct SpeakerGrille: View {
    let unit: CGFloat

    var body: some View {
        HStack(spacing: unit * 0.1) {
            ForEach(0..<6, id: \.self) { _ in
                Capsule()
                    .fill(Color.black.opacity(0.22))
                    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.5).offset(y: 0.75))
                    .frame(width: unit * 0.07, height: unit * 0.75)
            }
        }
        .rotationEffect(.degrees(-30))
    }
}

// Helper extension for Color from hex
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

/// A console pill held while the finger stays on it (the Game Pak's rewind and fast-forward).
private struct HoldPill: View {
    let title: String
    let unit: CGFloat
    let theme: SkinTheme
    let onChange: (Bool) -> Void
    @State private var down = false

    var body: some View {
        PillButton(title: title, unit: unit, theme: theme, isPressed: down)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down else { return }
                        down = true
                        onChange(true)
                    }
                    .onEnded { _ in
                        down = false
                        onChange(false)
                    }
            )
            .accessibilityAddTraits(.isButton)
    }
}

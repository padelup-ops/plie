// GamePakDSScreen.swift
// RetroCartridge
//
// A DS game on the open iPhone Duo: the two screens spread over the whole
// inner display, like a real DS. Held sideways (fold up and down the middle),
// the top screen is on the left half and the touch screen on the right half,
// each with its buttons under it. Held upright, the screens stack. With a game
// controller, the on-screen buttons go away.
//
// The same pad serves the consoles with more buttons than the Game Boy (Super
// Nintendo, Mega Drive, PlayStation): one screen in the middle, the D-Pad and
// shoulder buttons on one side, the face buttons on the other, each printed
// with the console's own names.

import SwiftUI
import UIKit

struct GamePakDSScreen: View {
    let game: GamePakGame
    let showsButtons: Bool
    /// GamePakSettings.revision when this was made: a setting changed in the pause menu (buttons over or beside
    /// the game, their opacity, the D-Pad above the stick…) counts as a change, and the buttons redraw at once.
    var revision = 0
    /// Over the whole display, under the camera and the bars. Off where the caller has already placed the game
    /// clear of the camera (the outer display).
    var edgeToEdge = true
    /// On the Duo's outer display: what to keep clear of, measured on the display itself.
    var cover: CoverMargins?
    /// Where the finger is on the touch screen (0 to 1), for the visual feedback.
    @State private var touchPoint: CGPoint?
    /// The last release, which leaves a fading ring.
    @State private var releasePoint: CGPoint?
    @State private var releaseFade = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                let upright = geo.size.height >= geo.size.width
                if let cover, !game.isDS, upright {
                    coverUpright(size: geo.size, cover: cover)
                } else if let cover, !game.isDS, !(showsButtons && GamePakSettings.padBeside) {
                    coverSingle(size: geo.size, cover: cover)
                } else {
                    // On the outer display, everything else keeps clear of the camera and the corners.
                    let keep = cover?.keep(upright: upright) ?? EdgeInsets()
                    let size = CGSize(width: max(0, geo.size.width - keep.leading - keep.trailing),
                                      height: max(0, geo.size.height - keep.top - keep.bottom))
                    screens(size: size)
                        .frame(width: size.width, height: size.height)
                        .padding(keep)
                }
                // With a controller there are no buttons on screen: the menu keeps one, in the top right corner.
                if !showsButtons {
                    let corner = cover?.menuCorner(upright: upright)
                    PakMenuCorner(game: game, top: corner?.top, trailing: corner?.trailing)
                }
            }
            // A Switch game's on-screen buttons: the menu button midway between − and +, wherever the layout
            // puts those two.
            .overlayPreferenceValue(PakPillPlaces.self) { places in
                GeometryReader { proxy in
                    if showsButtons, menuBetween, let minus = places[.select], let plus = places[.start] {
                        let a = proxy[minus], b = proxy[plus]
                        menuButton(size: a.height * 1.3)
                            .position(x: (a.midX + b.midX) / 2, y: (a.midY + b.midY) / 2)
                    }
                }
            }
        }
        .ignoresSafeArea(.all, edges: edgeToEdge ? .all : [])
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    @ViewBuilder
    private func screens(size: CGSize) -> some View {
        let wide = size.width > size.height
        // How the player shares the display between the two screens (pause menu, GAME OPTIONS, SCREENS).
        let layout = GamePakSettings.screens
        let share = layout.topShare
        if !game.isDS {
            single(size: size, wide: wide)
        } else if layout == .topOnly || layout == .bottomOnly {
            oneScreen(top: layout == .topOnly, size: size, wide: wide)
        } else if wide {
            HStack(spacing: 0) {
                half(top: true, size: CGSize(width: size.width * share, height: size.height))
                half(top: false, size: CGSize(width: size.width * (1 - share), height: size.height))
            }
        } else {
            VStack(spacing: 0) {
                screen(top: true)
                    .frame(maxHeight: layout == .equal ? .infinity : size.height * share)
                screen(top: false)
                    .frame(maxHeight: layout == .equal ? .infinity : size.height * (1 - share))
            }
            .overlay(alignment: .bottom) {
                if showsButtons {
                    HStack(alignment: .bottom) {
                        leftButtons(unit: size.width / 9)
                        Spacer()
                        rightButtons(unit: size.width / 9)
                    }
                    .padding(16)
                    .opacity(0.55)
                }
            }
        }
    }

    /// The Duo's outer display held upright, one screen: the picture runs from the left edge to the right one,
    /// past the safe area (the bars it is kept for are hidden during a game), just below the camera's hole or,
    /// when the player asks for it, right up to the top edge. The buttons take all the room under it, in the
    /// same two columns as on a larger display, at the display's edges and as large as that room allows.
    private func coverUpright(size: CGSize, cover: CoverMargins) -> some View {
        let aspect = max(game.screenAspect, 0.1)
        let stretched = GamePakSettings.scale == .stretch
        let top = cover.toTop ? 0 : CoverMargins.camera
        let bottom = CoverMargins.uprightBottom
        let room = max(0, size.height - top - bottom)
        // With the buttons under it, the picture never takes more than 55 % of the display's height.
        let most = showsButtons ? min(room, size.height * 0.55) : room
        let height = stretched ? (showsButtons ? min(most, size.height * 0.45) : most) : min(most, size.width / aspect)
        let width = stretched ? size.width : min(size.width, height * aspect)
        // The columns are 7.8 units tall with the sticks, 5 without.
        let unit = max(0, min(size.width / 9.4, (room - height) / (game.hasTouchSticks ? 8.3 : 5.6)))
        // Right up to the top edge, the picture's top left corner is the display's rounded one.
        let corner = cover.toTop && size.width - width < 48 ? CGSize(width: 20, height: 20) : CGSize.zero
        return VStack(spacing: 0) {
            gameScreen(corner: corner)
                .frame(width: width, height: height)
            if showsButtons {
                HStack(alignment: .bottom) {
                    leftButtons(unit: unit)
                    Spacer(minLength: 0)
                    rightButtons(unit: unit)
                }
                .padding(.horizontal, max(14, unit * 0.4))
                .frame(maxHeight: .infinity)
            }
        }
        // Without buttons (a controller), the picture sits in the middle of what is left under the camera.
        .frame(maxHeight: .infinity, alignment: showsButtons || cover.toTop ? .top : .center)
        .padding(.top, top)
        .padding(.bottom, bottom)
        .frame(width: size.width, height: size.height)
    }

    /// The Duo's outer display held sideways, one screen with the buttons over it: the picture runs from the
    /// left edge to the right one. Hinge on top, the camera's hole is in the bottom right corner: the picture
    /// starts at the top edge and stops above it. The other way round (hinge at the bottom) the hole is in the
    /// top left corner: the picture sits at the bottom edge, under it. Either way it takes the whole height
    /// when the player asks for it. The buttons are larger than on the open display and keep to the middle of
    /// the height, clear of the corners.
    private func coverSingle(size: CGSize, cover: CoverMargins) -> some View {
        let aspect = max(game.screenAspect, 0.1)
        let low = cover.cameraIsLow
        let high = cover.flipped
        // What the picture keeps clear of, above and below.
        let clearTop = cover.toTop || low ? 0 : (high ? CoverMargins.camera : max(cover.top, 30))
        let clearBottom = cover.toTop || high ? 0 : (low ? CoverMargins.camera : cover.bottom)
        let room = max(0, size.height - clearTop - clearBottom)
        let stretched = GamePakSettings.scale == .stretch
        let height = stretched ? room : min(size.width / aspect, room)
        let width = stretched ? size.width : min(size.width, height * aspect)
        // Camera at the top: the picture as low as it goes (down to the bottom edge when the display is held
        // the other way round, to the bottom margin when the system keeps one).
        let y = cover.toTop || low ? 0
            : (high ? size.height - height : max(clearTop, size.height - max(cover.bottom, 12) - height))
        // The buttons: clear of the rounded corners; a column never reaches the camera's corner at the bottom
        // (its last button, START, is in the middle of the column's width). At the top the first row (L) would:
        // there the buttons start under the camera.
        // Held the other way round, − and + (and the menu button between them) go in the strip the picture leaves
        // at the top, beside the camera; the rest of each column starts under the camera.
        let padTop = high ? 26 : (low ? 14 : max(cover.top, 30))
        let padBottom = low || high ? 14 : cover.bottom
        let unit = min(size.width / 14, max(0, size.height - padTop - padBottom) / tallness)
        // The picture's top left corner is the display's: what is written there (the frames per second) keeps
        // clear of the rounded corner, and of the camera when the display is held the other way round.
        let inCorner = y < 24 && size.width - width < 48
        let corner = !inCorner ? CGSize.zero : (high ? CGSize(width: CoverMargins.camera + 4, height: 14) : CGSize(width: 22, height: 20))
        return ZStack(alignment: .top) {
            gameScreen(corner: corner)
                .frame(width: width, height: height)
                .padding(.top, y)
            if showsButtons {
                HStack(alignment: .center) {
                    leftButtons(unit: unit, pillOnTop: high).frame(width: unit * 4.4)
                    Spacer(minLength: 0)
                    rightButtons(unit: unit, pillOnTop: high).frame(width: unit * 4.4)
                }
                .padding(.horizontal, low || high ? unit * 0.5 : max(cover.side, unit * 0.5))
                .padding(.top, padTop)
                .padding(.bottom, padBottom)
                .frame(maxHeight: .infinity)
                .opacity(PadInk.overall)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    /// One screen (every console but the DS): in the middle when held sideways, the buttons on both sides;
    /// on top when held upright, the buttons under it.
    @ViewBuilder
    private func single(size: CGSize, wide: Bool) -> some View {
        if wide && showsButtons && !GamePakSettings.padBeside {
            overGame(size: size) { gameScreen }
        } else if wide {
            let unit = min(size.width / 17, size.height / tallness)
            HStack(spacing: unit * 0.4) {
                if showsButtons { leftButtons(unit: unit).frame(width: unit * 4.4) }
                gameScreen
                if showsButtons { rightButtons(unit: unit).frame(width: unit * 4.4) }
            }
            .padding(.horizontal, unit * 0.4)
        } else {
            // Held upright, the picture takes the top (never more than 55 % of the height) and the buttons the
            // rest: all of it, so they are as large as the room left allows (the sticks need more of it).
            let picture = GamePakSettings.scale == .stretch ? size.height * 0.55
                : min(size.height * 0.55, size.width / max(game.screenAspect, 0.1))
            let unit = game.hasTouchSticks ? min(size.width / 9, (size.height - picture - 32) / 8.6) : size.width / 9
            VStack(spacing: 0) {
                gameScreen
                    .frame(maxHeight: showsButtons ? picture : .infinity)
                if showsButtons {
                    Spacer(minLength: unit * 0.3)
                    HStack(alignment: .bottom) {
                        leftButtons(unit: unit)
                        Spacer()
                        rightButtons(unit: unit)
                    }
                    .padding(16)
                    Spacer(minLength: unit * 0.3)
                }
            }
        }
    }

    /// One DS screen alone (the player chose TOP ONLY or TOUCH ONLY), with every button around it.
    @ViewBuilder
    private func oneScreen(top: Bool, size: CGSize, wide: Bool) -> some View {
        if wide && showsButtons && !GamePakSettings.padBeside {
            overGame(size: size) { screen(top: top).frame(maxWidth: .infinity, maxHeight: .infinity) }
        } else if wide {
            let unit = min(size.width / 17, size.height / 6.8)
            HStack(spacing: unit * 0.4) {
                if showsButtons { leftButtons(unit: unit).frame(width: unit * 4.4) }
                screen(top: top).frame(maxWidth: .infinity, maxHeight: .infinity)
                if showsButtons { rightButtons(unit: unit).frame(width: unit * 4.4) }
            }
            .padding(.horizontal, unit * 0.4)
        } else {
            let unit = size.width / 9
            VStack(spacing: 0) {
                screen(top: top)
                    .frame(maxHeight: showsButtons ? size.height * 0.55 : .infinity)
                if showsButtons {
                    Spacer(minLength: unit * 0.3)
                    HStack(alignment: .bottom) {
                        leftButtons(unit: unit)
                        Spacer()
                        rightButtons(unit: unit)
                    }
                    .padding(16)
                    Spacer(minLength: unit * 0.3)
                }
            }
        }
    }

    /// Held sideways, buttons over the game: the picture takes the whole display (on a regular iPhone, a
    /// Switch game is twice as wide as between two columns of buttons), the buttons see-through at its edges.
    private func overGame<Screen: View>(size: CGSize, @ViewBuilder screen: () -> Screen) -> some View {
        let unit = min(size.width / 17, size.height / tallness)
        return ZStack {
            screen()
            HStack(alignment: .center) {
                leftButtons(unit: unit).frame(width: unit * 4.4)
                Spacer(minLength: 0)
                rightButtons(unit: unit).frame(width: unit * 4.4)
            }
            .padding(.horizontal, unit * 0.6)
            .opacity(PadInk.overall)
        }
    }

    /// How many button units the side columns are tall (more with the sticks).
    private var tallness: CGFloat { showsButtons && game.hasTouchSticks ? 8.6 : 6.8 }

    /// A stick click: pressed for a moment.
    private func click(_ b: PakButton) {
        game.overlayButton(b, true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { game.overlayButton(b, false) }
    }

    /// The running game, at its console's shape, without smoothing.
    private var gameScreen: some View { gameScreen(corner: .zero) }

    /// `corner`: what the frames per second keep clear of, from the picture's top left corner.
    private func gameScreen(corner: CGSize) -> some View {
        TimelineView(.animation) { timeline in
            Canvas { [date = timeline.date, corner] context, size in
                _ = date
                game.render(context: &context, size: size, corner: corner)
            }
        }
        // The Switch's touch screen: fingers on the picture.
        .overlay { if game.acceptsTouch && !game.isDS { GamePakTouchLayer(game: game) } }
        .accessibilityLabel("Game Pak screen")
    }

    /// The name of a button on the running console (nil: that console doesn't have it).
    private func name(_ b: PakButton) -> String? {
        guard let system = game.currentSystem else { return b.defaultLabel }
        return system.label(b)
    }

    /// One half of the open Duo: a DS screen near the fold's top, its buttons below.
    private func half(top: Bool, size: CGSize) -> some View {
        let unit = min(size.width / 5.5, size.height / 9)
        return VStack(spacing: unit * 0.3) {
            screen(top: top)
                .padding(.horizontal, unit * 0.35)
                .padding(.top, unit * 0.5)
            if showsButtons {
                Spacer(minLength: 0)
                if top { leftButtons(unit: unit) } else { rightButtons(unit: unit) }
                Spacer(minLength: unit * 0.4)
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// One DS screen, 4:3, drawn without smoothing. The bottom one is the touch screen.
    private func screen(top: Bool) -> some View {
        TimelineView(.animation) { timeline in
            Canvas { [date = timeline.date] context, size in
                _ = date
                guard let screens = game.dsScreens() else { return }
                let image = top ? screens.top : screens.bottom
                context.withCGContext { cg in
                    cg.interpolationQuality = GamePakSettings.smooth ? .medium : .none
                    cg.translateBy(x: 0, y: size.height)
                    cg.scaleBy(x: 1, y: -1)
                    cg.draw(image, in: CGRect(origin: .zero, size: size))
                }
            }
        }
        // The 3DS top screen is wider (400 x 240) than its touch screen and the DS screens (4:3).
        .aspectRatio(top && game.currentSystem == .n3ds ? 5 / 3 : 4 / 3, contentMode: .fit)
        .overlay {
            if !top {
                GeometryReader { g in
                    let r = max(14, g.size.width * 0.045)
                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                        // Visual feedback: a dot under the finger, then a ring that fades where it let go.
                        if let p = touchPoint {
                            Circle()
                                .fill(Color.white.opacity(0.35))
                                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 2))
                                .frame(width: r * 2, height: r * 2)
                                .position(x: p.x * g.size.width, y: p.y * g.size.height)
                                .allowsHitTesting(false)
                        }
                        if let p = releasePoint {
                            Circle()
                                .stroke(Color.white.opacity(releaseFade ? 0 : 0.8), lineWidth: 2)
                                .frame(width: r * (releaseFade ? 4 : 2), height: r * (releaseFade ? 4 : 2))
                                .position(x: p.x * g.size.width, y: p.y * g.size.height)
                                .allowsHitTesting(false)
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let p = CGPoint(x: min(max(v.location.x / g.size.width, 0), 1),
                                                y: min(max(v.location.y / g.size.height, 0), 1))
                                if touchPoint == nil { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6) }
                                touchPoint = p
                                game.touchDS(p)
                            }
                            .onEnded { _ in
                                releasePoint = touchPoint
                                touchPoint = nil
                                game.touchDS(nil)
                                releaseFade = false
                                withAnimation(.easeOut(duration: 0.35)) { releaseFade = true }
                            }
                    )
                }
            }
        }
        .accessibilityLabel(top ? "DS top screen" : "DS touch screen")
    }

    // MARK: - Buttons

    /// Under the top screen: L (and L2), the D-Pad, SELECT and pause.
    private func leftButtons(unit: CGFloat, pillOnTop: Bool = false) -> some View {
        VStack(spacing: unit * 0.35) {
            if pillOnTop { pill(name(.select), .select, unit: unit) }
            HStack {
                if game.currentSystem != .md {
                    pill(name(.l), .l, unit: unit)
                    pill(name(.l2), .l2, unit: unit)
                }
                Spacer()
                if game.canRewind {
                    PakHoldIcon(symbol: "backward.fill", unit: unit) { game.holdRewinding($0) }
                        .accessibilityLabel("Rewind")
                }
                // The Switch's menu button is midway between − and + instead (see the body).
                if !menuBetween { menuButton(size: unit * 0.7) }
            }
            // The Switch: the left stick over the D-Pad, or the other way round (GAME OPTIONS).
            if game.hasTouchSticks && GamePakSettings.dpadOnTop { dpad(unit: unit) }
            if game.hasTouchSticks {
                PakStick(label: "L", unit: unit, onMove: { game.setTouchStick(0, $0) }, onClick: { click(.l3) })
                    .accessibilityLabel("Left stick")
            }
            if !(game.hasTouchSticks && GamePakSettings.dpadOnTop) { dpad(unit: unit) }
            if !pillOnTop { pill(name(.select), .select, unit: unit) }
        }
        .frame(maxWidth: unit * 4.2)
    }

    /// Under the touch screen: R (and R2), the face buttons and START.
    private func rightButtons(unit: CGFloat, pillOnTop: Bool = false) -> some View {
        VStack(spacing: unit * 0.35) {
            if pillOnTop { pill(name(.start), .start, unit: unit) }
            HStack {
                if game.currentSystem != .ns {
                    PakHoldIcon(symbol: "forward.fill", unit: unit) { game.holdFastForward($0) }
                        .accessibilityLabel("Fast forward")
                }
                Spacer()
                if game.currentSystem != .md {
                    pill(name(.r2), .r2, unit: unit)
                    pill(name(.r), .r, unit: unit)
                }
            }
            if game.currentSystem == .md {
                // The Mega Drive's six buttons: X Y Z over A B C.
                VStack(spacing: unit * 0.25) {
                    HStack(spacing: unit * 0.2) { round(name(.l), .l, unit: unit); round(name(.x), .x, unit: unit); round(name(.r), .r, unit: unit) }
                    HStack(spacing: unit * 0.2) { round(name(.y), .y, unit: unit); round(name(.b), .b, unit: unit); round(name(.a), .a, unit: unit) }
                }
                .frame(width: unit * 3.4, height: unit * 3)
            } else {
                ZStack {
                    round(name(.x), .x, unit: unit).offset(y: -unit * 0.95)
                    round(name(.y), .y, unit: unit).offset(x: -unit * 0.95)
                    round(name(.a), .a, unit: unit).offset(x: unit * 0.95)
                    round(name(.b), .b, unit: unit).offset(y: unit * 0.95)
                }
                .frame(width: unit * 3, height: unit * 3)
            }
            if game.hasTouchSticks {
                PakStick(label: "R", unit: unit, onMove: { game.setTouchStick(1, $0) }, onClick: { click(.r3) })
                    .accessibilityLabel("Right stick")
            }
            if !pillOnTop { pill(name(.start), .start, unit: unit) }
        }
        .frame(maxWidth: unit * 4.2)
    }

    /// A Switch game: the menu button sits midway between the − and + buttons, not in the left column.
    private var menuBetween: Bool { game.hasTouchSticks }

    /// The on-screen menu button: opens the pause menu.
    private func menuButton(size: CGFloat) -> some View {
        Button {
            game.pause()
        } label: {
            // The symbol alone, centered in its bubble.
            Image(systemName: "line.3.horizontal")
                .font(.system(size: size * 0.37, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(0.14)))
                .contentShape(Circle())
        }
        .accessibilityLabel("Menu")
    }

    private func dpad(unit: CGFloat) -> some View {
        ZStack {
            key("chevron.up", .up, unit: unit).offset(y: -unit * 0.95)
            key("chevron.down", .down, unit: unit).offset(y: unit * 0.95)
            key("chevron.left", .left, unit: unit).offset(x: -unit * 0.95)
            key("chevron.right", .right, unit: unit).offset(x: unit * 0.95)
        }
        .frame(width: unit * 3, height: unit * 3)
    }

    private func key(_ symbol: String, _ b: PakButton, unit: CGFloat) -> some View {
        PakHoldButton(game: game, button: b) { down in
            RoundedRectangle(cornerRadius: unit * 0.18, style: .continuous)
                .fill(PadInk.fill(down))
                .overlay(RoundedRectangle(cornerRadius: unit * 0.18, style: .continuous).stroke(PadInk.edge, lineWidth: 1.5))
                .frame(width: unit * 0.95, height: unit * 0.95)
                .overlay(Image(systemName: symbol).font(.system(size: unit * 0.38, weight: .bold)).foregroundStyle(PadInk.label))
        }
    }

    /// A face button; nothing when the console doesn't have it (an empty place keeps the others where they are).
    @ViewBuilder
    private func round(_ title: String?, _ b: PakButton, unit: CGFloat) -> some View {
        if let title {
            PakHoldButton(game: game, button: b) { down in
                Circle()
                    .fill(Color(hex: "#F15BB5").opacity(down ? 1 : 0.55 + 0.45 * PadInk.strength))
                    .overlay(Circle().stroke(PadInk.edge, lineWidth: 1.5))
                    .frame(width: unit * 0.95, height: unit * 0.95)
                    .overlay(Text(title).font(Self.symbols.contains(title) ? .system(size: unit * 0.42, weight: .heavy) : .pixel(unit * 0.36, bold: true))
                        .foregroundStyle(.white))
            }
            .accessibilityLabel(title)
        } else {
            Color.clear.frame(width: unit * 0.95, height: unit * 0.95)
        }
    }

    /// The PlayStation's face buttons are shapes, drawn with the system font (the pixel font has none).
    private static let symbols: Set<String> = ["○", "✕", "△", "□"]

    /// A shoulder, START or SELECT button; nothing when the console doesn't have it.
    @ViewBuilder
    private func pill(_ title: String?, _ b: PakButton, unit: CGFloat) -> some View {
        if let title {
            PakHoldButton(game: game, button: b) { down in
                Capsule()
                    .fill(PadInk.fill(down))
                    .overlay(Capsule().stroke(PadInk.edge, lineWidth: 1.5))
                    .frame(width: unit * 1.6, height: unit * 0.55)
                    .overlay(Text(title).font(.pixel(unit * 0.22, bold: true)).foregroundStyle(PadInk.label))
            }
            .accessibilityLabel(title)
            // Where − and + are: the Switch's menu button goes midway between them.
            .anchorPreference(key: PakPillPlaces.self, value: .bounds) { b == .select || b == .start ? [b: $0] : [:] }
        }
    }
}

/// Where the SELECT (−) and START (+) buttons are on screen.
private struct PakPillPlaces: PreferenceKey {
    static var defaultValue: [PakButton: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [PakButton: Anchor<CGRect>], nextValue: () -> [PakButton: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// What a game on the Duo's outer display keeps clear of. The display's safe area keeps a whole column on the
/// right for the clock and the toolbar; during a game those are hidden, so the game is laid out on the display
/// itself and keeps clear of the camera alone: a round hole in the top right corner of the display held upright,
/// 29 to 67 points from the top edge and from the right one (measured on the folded simulator). Held sideways,
/// hinge on top, that corner is the bottom right one; the other way round (`flipped`, hinge at the bottom) it is
/// the top left one. `toTop`: the player asked for the picture right up to the top edge, camera or not.
struct CoverMargins: Equatable {
    /// The display's safe area, as the system gives it.
    var top: CGFloat
    var bottom: CGFloat
    var leading: CGFloat
    var trailing: CGFloat
    var toTop: Bool
    /// Held sideways with the hinge at the bottom: the camera is in the top left corner.
    var flipped = false

    /// The outer display is held sideways the other way round (« -coverFlipped YES » in the simulator tests).
    @MainActor static var displayIsFlipped: Bool {
        if UserDefaults.standard.bool(forKey: "coverFlipped") { return true }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.effectiveGeometry.interfaceOrientation == .landscapeRight
    }

    /// How far from its edge the camera's hole reaches, with a little air.
    static let camera: CGFloat = 72
    /// Held upright, what the buttons leave at the bottom (the rounded corners).
    static let uprightBottom: CGFloat = 20

    var side: CGFloat { max(leading, trailing) }

    /// Held sideways: the camera is in the bottom corner, unless the system keeps the top for it.
    var cameraIsLow: Bool { !flipped && top <= bottom + 20 }

    /// What the layouts that are not made for this display (two screens, buttons beside the picture) stay inside.
    func keep(upright: Bool) -> EdgeInsets {
        if upright { return EdgeInsets(top: Self.camera, leading: 0, bottom: Self.uprightBottom, trailing: 0) }
        if cameraIsLow { return EdgeInsets(top: 12, leading: 12, bottom: Self.camera, trailing: 12) }
        if flipped { return EdgeInsets(top: Self.camera, leading: 12, bottom: 12, trailing: 12) }
        return EdgeInsets(top: max(top, 30), leading: side, bottom: bottom, trailing: side)
    }

    /// Where the menu button of a game played with a controller goes, from the top edge and the right one:
    /// upright, just under the camera; sideways, in the free top corner.
    func menuCorner(upright: Bool) -> (top: CGFloat, trailing: CGFloat) {
        if upright { return (Self.camera + 4, 29) }
        if cameraIsLow || flipped { return (14, 14) }
        return (max(top, 30) + 8, max(side, 6) + 8)
    }
}

/// The menu button of a game played with a controller, where no other button is on screen: small, in the top
/// right corner of the display, clear of the camera and the rounded corner. It opens the pause menu.
struct PakMenuCorner: View {
    let game: GamePakGame
    /// How far from the top edge and the right one; nil: just inside the display's own safe area.
    var top: CGFloat?
    var trailing: CGFloat?

    var body: some View {
        GeometryReader { geo in
            Button {
                game.pause()
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.black.opacity(0.45)))
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .contentShape(Circle().inset(by: -6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu")
            .padding(.top, top ?? max(geo.safeAreaInsets.top, 6) + 8)
            .padding(.trailing, trailing ?? max(geo.safeAreaInsets.trailing, 6) + 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }
}

/// A small round button held while the finger stays on it (rewind, fast-forward).
private struct PakHoldIcon: View {
    let symbol: String
    let unit: CGFloat
    let onChange: (Bool) -> Void
    @State private var down = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: unit * 0.3, weight: .bold))
            .foregroundStyle(.white.opacity(down ? 1 : 0.7))
            .frame(width: unit * 0.8, height: unit * 0.8)
            .background(Circle().fill(PadInk.fill(down)).overlay(Circle().stroke(PadInk.edge, lineWidth: 1.5)))
            .scaleEffect(down ? 0.9 : 1)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down else { return }
                        down = true
                        onChange(true)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    .onEnded { _ in
                        down = false
                        onChange(false)
                    }
            )
            .accessibilityAddTraits(.isButton)
    }
}

/// A button held while the finger stays on it.
private struct PakHoldButton<Label: View>: View {
    let game: GamePakGame
    let button: PakButton
    @ViewBuilder let label: (Bool) -> Label
    @State private var down = false

    var body: some View {
        label(down)
            .scaleEffect(down ? 0.88 : 1)
            .shadow(color: .white.opacity(down ? 0.45 : 0), radius: down ? 8 : 0)
            .animation(.easeOut(duration: 0.08), value: down)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down else { return }
                        down = true
                        game.overlayButton(button, true)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    .onEnded { _ in
                        down = false
                        game.overlayButton(button, false)
                    }
            )
            .accessibilityAddTraits(.isButton)
    }
}

/// An on-screen stick: the knob follows the finger within its ring (x right, y up, -1 to 1). A short tap without
/// moving clicks it (L3 / R3).
private struct PakStick: View {
    let label: String
    let unit: CGFloat
    let onMove: (CGPoint) -> Void
    let onClick: () -> Void
    @State private var knob = CGPoint.zero
    @State private var began: Date?
    @State private var moving = false

    var body: some View {
        let radius = unit * 1.25
        ZStack {
            Circle()
                .fill(PadInk.fill(false).opacity(0.6))
                .overlay(Circle().stroke(PadInk.edge, lineWidth: 2))
            Circle()
                .fill(PadInk.fill(moving))
                .overlay(Circle().stroke(PadInk.edge, lineWidth: 1.5))
                .frame(width: unit * 1.15, height: unit * 1.15)
                .overlay(Text(label).font(.pixel(unit * 0.26, bold: true)).foregroundStyle(.white.opacity(0.8)))
                .offset(x: knob.x * radius * 0.75, y: -knob.y * radius * 0.75)
        }
        .frame(width: radius * 2, height: radius * 2)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    var p = CGPoint(x: (v.location.x - radius) / (radius * 0.75), y: (radius - v.location.y) / (radius * 0.75))
                    let length = hypot(p.x, p.y)
                    if began == nil {
                        began = Date()
                        // Put down away from the middle: a push, not a click.
                        moving = length > 0.6
                        if moving { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    }
                    if !moving && hypot(v.translation.width, v.translation.height) > unit * 0.25 { moving = true }
                    guard moving else { return }
                    if length > 1 { p = CGPoint(x: p.x / length, y: p.y / length) }
                    knob = p
                    onMove(p)
                }
                .onEnded { _ in
                    if !moving, let began, Date().timeIntervalSince(began) < 0.35 {
                        onClick()
                        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                    }
                    began = nil
                    moving = false
                    knob = .zero
                    onMove(.zero)
                }
        )
        .accessibilityAddTraits(.isButton)
    }
}


/// The on-screen buttons' ink, from the BUTTON OPACITY setting: faint and see-through at 30 %, solid dark keys with
/// white edges at 100 % (readable over a white game as well as a black one).
enum PadInk {
    /// 0 at the lowest setting (30 %), 1 at 100 %.
    static var strength: Double { min(1, max(0, Double(GamePakSettings.padOpacity - 30) / 70)) }
    static var overall: Double { 0.55 + 0.45 * strength }
    static func fill(_ down: Bool) -> Color {
        down ? Color(white: 0.42).opacity(0.6 + 0.4 * strength) : Color(white: 0.13).opacity(0.3 + 0.7 * strength)
    }
    static var edge: Color { Color.white.opacity(0.3 + 0.55 * strength) }
    static var label: Color { Color.white.opacity(0.8 + 0.2 * strength) }
}

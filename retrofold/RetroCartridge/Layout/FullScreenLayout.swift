//
// FullScreenLayout.swift
// RetroCartridge
//
// 7.6" inner display. Without a game it shows the cartridge library; with a
// game it becomes a handheld console split exactly at the fold, using the
// fold's reserved region: CRT above and controls below in portrait (the
// clamshell / laptop pose), CRT on the leading side in landscape (book pose).
// The inner display doesn't honor orientation locks, so the layout adapts to
// whatever orientation the system uses (DESIGN.md §4).
//

import SwiftUI

public struct FullScreenLayout: View {
    @Environment(AppState.self) private var appState
    @Environment(HapticManager.self) private var hapticManager
    @Environment(AudioManager.self) private var audioManager
    @Environment(StoreManager.self) private var storeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.consoleTheme) private var consoleTheme

    /// The cartridge sliding into the slot, just before the console powers on.
    @State private var insertingGame: GameType?

    /// Bumped when a cartridge goes in, jolting the console once.
    @State private var consoleThunk = 0
    /// Only the player's own games on the shelf, without the built-in cartridges.
    /// Cartridges the player took off the shelf.
    @AppStorage(GameType.hiddenKey) private var hiddenStored = ""
    /// The cartridges as a grid (standing on their shelves), as a list or as a row of spines, chosen in Settings.
    @AppStorage(GameType.shelfViewKey) private var storedShelfView = GameType.shelfGrid
    private var shelfView: String { SpineShelf.view(storedShelfView) }

    public init() {}

    public var body: some View {
        ZStack {
            if appState.isGameActive {
                console
                    .transition(.opacity)
            } else {
                library
                    .transition(.opacity)
            }

            // Overlays belong to the library, so they never cover a running console.
            LibraryOverlays(isEnabled: !appState.isGameActive)
        }
        .animation(.easeInOut(duration: 0.3), value: appState.isGameActive)
    }
    
    // MARK: - Console

    private var console: some View {
        let theme = SkinManager.theme(for: storeManager.effectiveSkin(appState.selectedSkin))
        
        return GeometryReader { geo in
            let split = FoldSplit(
                size: geo.size,
                fold: geo.reservedRegions(kind: .division, options: .includeInactive).first?.frame
            )
            let insets = geo.safeAreaInsets
            
            ZStack(alignment: .topLeading) {
                ConsoleShell(theme: theme)
                
                // Halves are measured on the full display so the split lands on
                // the fold; each half then keeps clear of its own screen edges
                // and of an active camera.
                ZStack(alignment: .topLeading) {
                    GameCanvasView()
                        .avoidingOcclusion()
                        .padding(split.firstHalfInsets(from: insets))
                        .frame(width: split.first.width, height: split.first.height)
                        .offset(x: split.first.minX, y: split.first.minY)

                    ControllerView()
                        .avoidingOcclusion()
                        .padding(split.secondHalfInsets(from: insets))
                        .frame(width: split.second.width, height: split.second.height)
                        .offset(x: split.second.minX, y: split.second.minY)
                }
                // The cartridge seating: the parts jolt down and settle back
                .keyframeAnimator(initialValue: 0.0, trigger: consoleThunk) { content, drop in
                    content.offset(y: drop)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(5, duration: 0.07)
                        SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                    }
                }
                
                HingeGroove(isVertical: split.isSideBySide)
                    .frame(
                        width: split.isSideBySide ? 2 : geo.size.width,
                        height: split.isSideBySide ? geo.size.height : 2
                    )
                    .offset(
                        x: split.isSideBySide ? split.foldPosition - 1 : 0,
                        y: split.isSideBySide ? 0 : split.foldPosition - 1
                    )
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if !reduceMotion {
                consoleThunk += 1
            }
        }
    }
    
    // MARK: - Library

    /// Margin around the library content.
    private static let libraryPadding: CGFloat = 32

    private var library: some View {
        GeometryReader { geo in
            // Decided once per display, not per pose: `.includeInactive` also
            // returns the fold while flat, so folding never reflows the grid.
            let hasFold = !geo.reservedRegions(kind: .division, options: .includeInactive).isEmpty
            let metrics = LibraryGridMetrics(
                itemCount: GameType.allCases.count,
                availableWidth: geo.size.width - Self.libraryPadding * 2,
                hasFold: hasFold
            )

            ScrollView {
                libraryContent(metrics: metrics, size: geo.size)
                    .padding(Self.libraryPadding)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(ConsoleBackdrop(glowColor: Color(hex: appState.selectedGameType.cartridgeColorHex)))
    }

    private func libraryContent(metrics: LibraryGridMetrics, size: CGSize) -> some View {
        VStack(spacing: 36) {
            // Which cartridges are on the shelf is in Settings (CARTRIDGES), and held down on a cartridge.
            ShelfHeading()

            // One view of the cartridges at a time: the grid, or the list.
            let shelf = GameType.shelf.filter { !GameType.hidden(in: hiddenStored).contains($0) }
            if shelfView == GameType.shelfList {
                VStack(spacing: 14) {
                    ForEach(shelf) { game in CartridgeRow(game: game) { insert(game) } }
                }
            } else if shelfView == GameType.shelfSpines {
                SpineShelf(games: shelf, width: max(1, size.width - Self.libraryPadding * 2),
                           height: min(300, max(180, size.height * 0.4)), inserting: insertingGame) { insert($0) }
            } else {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(metrics.itemWidth), spacing: LibraryGridMetrics.spacing, alignment: .top),
                        count: metrics.columns
                    ),
                    spacing: LibraryGridMetrics.spacing
                ) {
                    ForEach(shelf) { game in
                        cartridgeSlot(game, width: metrics.itemWidth)
                    }
                }
            }
        }
    }

    /// A cartridge standing on its stretch of shelf, with its subtitle.
    private func cartridgeSlot(_ game: GameType, width: CGFloat) -> some View {
        let isLocked = !storeManager.isUnlocked(game)
        let isInserting = insertingGame == game

        return VStack(spacing: 0) {
            Button {
                insert(game)
            } label: {
                CartridgeView(
                    game: game,
                    isSelected: game == appState.selectedGameType,
                    isLocked: isLocked,
                    haloed: false,
                    // PLAY inside the cartridge, as on the outer display (a locked one says under it which pack it
                    // comes in).
                    playTitle: isLocked ? nil : String(localized: "PLAY"),
                    showsBrand: false
                )
                // Sliding down into the slot, behind the shelf
                .offset(y: isInserting ? width * 0.35 : 0)
                .scaleEffect(isInserting ? 0.92 : 1)
                .opacity(isInserting ? 0 : 1)
            }
            .buttonStyle(CartridgePressStyle())
            .opacity(insertingGame != nil && !isInserting ? 0.35 : 1)
            .contextMenu {
                if !isLocked {
                    Button("Design Label", systemImage: "pencil.and.scribble") {
                        designLabel(for: game)
                    }
                }
                Button("Hide Cartridge", systemImage: "eye.slash") {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        var set = GameType.hidden(in: hiddenStored)
                        set.insert(game)
                        hiddenStored = GameType.storing(set)
                    }
                }
            }
            .accessibilityLabel(game.rawValue)
            .accessibilityValue(isLocked ? String(localized: "Locked, part of \(ProductIdentifiers.fallbackDisplayName(for: game.info.requiredProductID ?? ""))") : game.subtitle)

            // Neighboring planks meet across the grid spacing into one shelf
            ShelfLedge()
                .frame(width: width + LibraryGridMetrics.spacing, height: 12)

            // Locked cartridges say which pack they come in
            Group {
                if isLocked, let productID = game.info.requiredProductID {
                    Label(ProductIdentifiers.shortName(for: productID), systemImage: "lock.fill")
                        .foregroundStyle(consoleTheme.textColor)
                } else {
                    Text(game.subtitle)
                        .foregroundStyle(consoleTheme.textColor.opacity(0.9))
                }
            }
            .retroFont(12, weight: .medium)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.top, 10)
            .accessibilityHidden(true)

            // The best score and the stars earned: PLAY took their place on the cartridge.
            let best = appState.highScore(for: game)
            let earned = AchievementTracker.tally(for: game, progress: appState.progress)
            if !isLocked, best > 0 || earned.earned > 0 {
                HStack(spacing: 8) {
                    if best > 0 { Text(verbatim: "HI \(best)").foregroundStyle(consoleTheme.textColor.opacity(0.9)) }
                    if earned.earned > 0 {
                        Text(verbatim: String(repeating: "★", count: earned.earned)
                             + String(repeating: "☆", count: max(0, earned.total - earned.earned)))
                            .foregroundStyle(consoleTheme.textColor)
                            .accessibilityLabel("\(earned.earned) of \(earned.total) achievements")
                    }
                }
                .retroFont(11, weight: .medium)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 5)
            }
        }
        .frame(width: width)
    }

    /// Opens the label designer on a cartridge.
    private func designLabel(for game: GameType) {
        hapticManager.playHaptic(.buttonPress)
        appState.designLabel(for: game)
    }

    private func insert(_ game: GameType) {
        guard insertingGame == nil else { return }
        guard storeManager.isUnlocked(game) else {
            hapticManager.playHaptic(.buttonPress)
            withAnimation(LibraryOverlays.animation) {
                appState.openStore(highlighting: game.info.requiredProductID)
            }
            return
        }
        audioManager.playCartridgeClick()

        guard !reduceMotion else {
            hapticManager.playHaptic(.cartridgeInsert)
            appState.startGame(type: game)
            return
        }

        // Slide the cartridge into the slot, then power on
        withAnimation(.easeIn(duration: 0.25)) {
            insertingGame = game
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            hapticManager.playHaptic(.cartridgeInsert)
            appState.startGame(type: game)
            insertingGame = nil
        }
    }
}

extension AppState {
    /// Opens the label designer on a cartridge.
    @MainActor func designLabel(for game: GameType) {
        selectedGameType = game
        withAnimation(LibraryOverlays.animation) {
            isSkinSelectorVisible = false
            isScreenSettingsVisible = false
            isRecordsVisible = false
            isSettingsVisible = false
            isLabelDesignerVisible = true
        }
    }
}

/// The app's name and « choose a cartridge », printed on the case in the skin's own print color: above the
/// cartridges of the open display, and above the list of the outer one.
struct ShelfHeading: View {
    /// The outer display: smaller, as it is narrower.
    var compact = false
    @Environment(\.consoleTheme) private var consoleTheme

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            Text("RETROFOLD")
                .retroFont(compact ? 28 : 34, weight: .black, maxScale: 1.35, wraps: false)
                .tracking(4)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(consoleTheme.textColor)
            Text("CHOOSE A CARTRIDGE")
                .retroFont(compact ? 12 : 13, weight: .semibold)
                .tracking(compact ? 3 : 4)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(consoleTheme.textColor.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
    }
}

/// A cartridge in the list, on either display: the Switch and 3DS Paks say what they play, the others their name
/// and what they are.
struct CartridgeRow: View {
    let game: GameType
    let onOpen: () -> Void
    @Environment(StoreManager.self) private var storeManager

    var body: some View {
        switch game {
        case .switchPak: switchGamesButton
        case .threeDSPak: threeDSGamesButton
        default:
            let productID = storeManager.isUnlocked(game) ? nil : game.info.requiredProductID
            ownGamesButton(
                game,
                title: Text(verbatim: game.rawValue.uppercased()),
                systems: Text(verbatim: productID.map { ProductIdentifiers.shortName(for: $0) } ?? game.subtitle.uppercased()),
                symbol: productID == nil ? game.symbolName : "lock.fill",
                ink: Color.black.opacity(0.8),
                accessibility: Text(verbatim: game.rawValue)
            )
        }
    }
    
    /// The Switch Pak: the player's own Switch games.
    private var switchGamesButton: some View {
        ownGamesButton(
            .switchPak,
            title: Text("PLAY YOUR SWITCH GAMES"),
            systems: Text("NSP · NSZ · XCI · NRO · NO JIT"),
            symbol: "rectangle.split.3x1.fill",
            ink: Color(hex: "#0B2A27"),
            accessibility: Text("Play your own Switch games")
        )
    }

    /// The 3DS Pak, under it: the player's own 3DS games.
    private var threeDSGamesButton: some View {
        ownGamesButton(
            .threeDSPak,
            title: Text("PLAY YOUR 3DS GAMES"),
            systems: Text("3DS · CXI · 3DSX · NO JIT"),
            symbol: "rectangle.split.1x2.fill",
            ink: Color(hex: "#2A0E0E"),
            accessibility: Text("Play your own 3DS games")
        )
    }

    private func ownGamesButton(_ pak: GameType, title: Text, systems: Text, symbol: String,
                                ink: Color, accessibility: Text) -> some View {
        Button {
            onOpen()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .bold))
                VStack(alignment: .leading, spacing: 4) {
                    title
                        .retroFont(17, weight: .black, maxScale: 1.35, wraps: false)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    systems
                        .retroFont(11, weight: .semibold, maxScale: 1.35, wraps: false)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .opacity(0.85)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .heavy))
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 520)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: pak.cartridgeColorHex).gradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
            )
            .shadow(color: Color(hex: pak.cartridgeColorHex).opacity(0.45), radius: 14, y: 6)
        }
        .buttonStyle(CartridgePressStyle())
        .accessibilityLabel(accessibility)
    }
}

/// The cartridges as a row of spines, the picked one facing, PLAY inside it; under the shelf, its name. On either
/// display.
struct SpineShelf: View {
    let games: [GameType]
    let width: CGFloat
    let height: CGFloat
    /// Where the height is short (the outer display held sideways): the name at the shelf's left end, and what
    /// unlocks a cartridge that can't be played yet at its right end rather than under the name.
    var beside = false
    /// The cartridge on its way into the slot.
    var inserting: GameType?
    let onPlay: (GameType) -> Void

    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @Environment(HapticManager.self) private var hapticManager
    @Environment(\.consoleTheme) private var consoleTheme
    @AppStorage(GameType.hiddenKey) private var hiddenStored = ""

    /// The main view to show: the one picked in Settings, or the spines for the simulator's « -shotSpines … ».
    static func view(_ stored: String) -> String { SpineRack.test == nil ? stored : GameType.shelfSpines }

    var body: some View {
        let picked = games.contains(appState.selectedGameType) ? appState.selectedGameType : games.first
        return VStack(spacing: 0) {
            SpineRack(
                games: games,
                width: width,
                height: height,
                selection: Binding(get: { appState.selectedGameType }, set: { appState.selectedGameType = $0 }),
                inserting: inserting,
                isLocked: { !storeManager.isUnlocked($0) },
                onPlay: onPlay,
                onTick: { hapticManager.playHaptic(.buttonPress) },
                onDesign: { game in
                    hapticManager.playHaptic(.buttonPress)
                    appState.designLabel(for: game)
                },
                onHide: { game in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        var set = GameType.hidden(in: hiddenStored)
                        set.insert(game)
                        hiddenStored = GameType.storing(set)
                    }
                }
            )

            ShelfLedge()
                .frame(width: width, height: 12)

            if let picked {
                // Under the shelf: the cartridge's name (PLAY is inside the cartridge). One that can't be played
                // yet says which pack unlocks it, under the name or beside it.
                let layout = beside ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
                let locked = !storeManager.isUnlocked(picked)
                let best = appState.highScore(for: picked)
                let earned = AchievementTracker.tally(for: picked, progress: appState.progress)
                layout {
                    VStack(alignment: beside ? .leading : .center, spacing: 10) {
                        Text(verbatim: picked.rawValue.uppercased())
                            .retroFont(22, weight: .black, maxScale: 1.3, wraps: false)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(consoleTheme.textColor)
                        Text(picked.subtitle)
                            .retroFont(12, weight: .medium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(consoleTheme.textColor.opacity(0.9))
                        // The best score and the stars earned: PLAY took their place on the cartridge.
                        if !locked, best > 0 || earned.earned > 0 {
                            HStack(spacing: 8) {
                                if best > 0 { Text(verbatim: "HI \(best)").foregroundStyle(consoleTheme.textColor.opacity(0.9)) }
                                if earned.earned > 0 {
                                    Text(verbatim: String(repeating: "★", count: earned.earned)
                                         + String(repeating: "☆", count: max(0, earned.total - earned.earned)))
                                        .foregroundStyle(consoleTheme.textColor)
                                        .accessibilityLabel("\(earned.earned) of \(earned.total) achievements")
                                }
                            }
                            .retroFont(11, weight: .medium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: beside ? .infinity : nil, alignment: .leading)
                    if locked { unlockButton(picked) }
                }
                .padding(.top, beside ? 18 : 24)
                // Side by side, the name and the pack line up with the two ends of the shelf.
                .frame(maxWidth: beside ? width : .infinity)
            }
        }
    }

    /// A cartridge that can't be played yet: the pack that unlocks it (the store opens on it).
    private func unlockButton(_ picked: GameType) -> some View {
        Button {
            onPlay(picked)
        } label: {
            Label(ProductIdentifiers.shortName(for: picked.info.requiredProductID ?? ""), systemImage: "lock.fill")
                .retroFont(15, weight: .black, maxScale: 1.3, wraps: false)
                .lineLimit(1)
                .foregroundStyle(SpineRack.ink(on: picked.cartridgeColorHex))
                .padding(.horizontal, 30)
                .padding(.vertical, 13)
                .background(Capsule().fill(Color(hex: picked.cartridgeColorHex).gradient))
                .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(CartridgePressStyle())
    }
}

/// A shelf plank for cartridges to stand on: a lit top surface and a
/// darker front edge.
private struct ShelfLedge: View {
    var body: some View {
        // Shades over the case rather than fixed greys, so the ledge reads
        // as molded into whichever case the skin has
        VStack(spacing: 0) {
            Rectangle()
                .fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                .frame(height: 4)
            Rectangle()
                .fill(LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.5)], startPoint: .top, endPoint: .bottom))
        }
        .shadow(color: .black.opacity(0.4), radius: 8, y: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Spines

/// The cartridges side by side showing their edges, like games on a shelf; the picked one turns to face.
/// Sliding a finger along the row or tapping an edge picks another cartridge, tapping the one facing plays it.
private struct SpineRack: View {
    let games: [GameType]
    let width: CGFloat
    let height: CGFloat
    @Binding var selection: GameType
    let inserting: GameType?
    let isLocked: (GameType) -> Bool
    let onPlay: (GameType) -> Void
    let onTick: () -> Void
    let onDesign: (GameType) -> Void
    let onHide: (GameType) -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the row is, counted in cartridges (2.5: halfway between the third and the fourth): it goes from
    /// `from` to `target`, starting at `started`. A finger on the row sets both.
    @State private var from: CGFloat = 0
    @State private var target: CGFloat = 0
    @State private var started = Date.distantPast
    @State private var moving = false
    @State private var run = 0
    @State private var dragOrigin: CGFloat?
    @State private var dragIgnored = false

    /// How long a move lasts, at most.
    private static let settle = 0.65
    /// How far past its own width the row shows, fading out.
    private static let fade: CGFloat = 28
    /// How strongly the far side of a turning cartridge shrinks.
    private static let perspective: CGFloat = 0.5

    /// How wide the edge and the face of a cartridge look, turned by `angle` (0: edge on, a quarter turn: facing).
    /// The far side of each is further away, so it looks nearer the hinge than a flat drawing would put it.
    private func seen(angle: CGFloat, cover: CGFloat, spine: CGFloat) -> (spine: CGFloat, cover: CGFloat) {
        let depth = Self.perspective / max(height, 1)
        return (spine * cos(angle) / (1 + spine * sin(angle) * depth),
                cover * sin(angle) / (1 + cover * cos(angle) * depth))
    }

    /// Simulator test, « -shotSpines 2.5 »: the row held at that place; « -shotSpines auto »: it walks by itself;
    /// « -shotSpines slow »: it walks eight times slower, for a film that is sped back up (the simulator's
    /// recording keeps few pictures a second).
    static let test = UserDefaults.standard.string(forKey: "shotSpines")
    /// How many times slower than normal the row moves.
    private static let pace: Double = test == "slow" ? 8 : 1
    /// The slow walk, « -shotSpinesWalk 5,0,1,2 »: where the row starts, then each cartridge it goes to.
    private static let walk: [Int] = (UserDefaults.standard.string(forKey: "shotSpinesWalk") ?? "4,14,15,16,17,16,15,14")
        .split(separator: ",").compactMap { Int($0) }

    /// Letters on a label's colour: black on a light one, white on a dark one.
    static func ink(on hex: String) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.45 ? Color.black.opacity(0.85) : .white
    }

    private struct Slot: Identifiable {
        let game: GameType
        let index: Int
        let x: CGFloat
        let width: CGFloat
        /// 0: only the edge shows; 1: the cartridge faces.
        let open: CGFloat
        let angle: CGFloat
        var id: String { game.id }
        var mid: CGFloat { x + width / 2 }
    }

    private var cover: CGFloat { height * CartridgeView.aspectRatio }
    /// An edge's width: all of them in view when they fit, never thinner than a finger can pick.
    private var spine: CGFloat { min(46, max(30, (width - cover) / CGFloat(max(1, games.count - 1)))) }
    /// How far a finger slides to pass one cartridge.
    private var step: CGFloat { max(spine, 40) }

    var body: some View {
        TimelineView(.animation(paused: !moving)) { timeline in
            row(at: moving ? position(at: timeline.date) : target)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        // A row longer than the display fades out at both ends, short of the toolbar.
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: Self.fade)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: Self.fade)
            }
            .padding(.horizontal, -Self.fade)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(drag)
        .onAppear {
            let place = Self.test == "slow" ? CGFloat(Self.walk.first ?? 0) : Self.test.flatMap { Double($0) }.map { CGFloat($0) }
                ?? CGFloat(games.firstIndex(of: selection) ?? 0)
            from = place
            target = place
            pick(Int(place.rounded()))
        }
        .onChange(of: selection) { _, picked in
            guard dragOrigin == nil, let index = games.firstIndex(of: picked), index != Int(target.rounded()) else { return }
            go(to: index)
        }
        .onChange(of: games) { _, shown in
            let place = CGFloat(shown.firstIndex(of: selection) ?? 0)
            from = place
            target = place
            moving = false
        }
        // The clock stops once the row has settled.
        .task(id: run) {
            guard moving else { return }
            try? await Task.sleep(for: .milliseconds(Int(Self.settle * Self.pace * 1000) + 50))
            if !Task.isCancelled { moving = false }
        }
        .task {
            if Self.test == "slow" {
                try? await Task.sleep(for: .seconds(4))
                for index in Self.walk.dropFirst() where index < games.count {
                    go(to: index)
                    try? await Task.sleep(for: .milliseconds(Int(1000 * Self.pace)))
                }
                return
            }
            guard Self.test == "auto" else { return }
            try? await Task.sleep(for: .seconds(3))
            for index in [1, 2, 3, 4, 14, 15, 16, 17, 16, 15] where index < games.count {
                go(to: index)
                try? await Task.sleep(for: .milliseconds(index == 14 ? 1500 : 1000))
            }
            try? await Task.sleep(for: .milliseconds(600))
            if games.indices.contains(Int(target)) { onPlay(games[Int(target)]) }
        }
    }

    /// The row's place at a moment of its move: a spring without bounce.
    private func position(at date: Date) -> CGFloat {
        let t = date.timeIntervalSince(started) / Self.pace
        guard t < Self.settle, !reduceMotion else { return target }
        guard t > 0 else { return from }
        let w = 15.0
        return from + (target - from) * CGFloat(1 - (1 + w * t) * exp(-w * t))
    }

    private func row(at position: CGFloat) -> some View {
        let cover = self.cover, spine = self.spine
        var slots: [Slot] = []
        var x: CGFloat = 0
        for (index, game) in games.enumerated() {
            let near = max(0, 1 - abs(CGFloat(index) - position))
            let open = near * near * (3 - 2 * near)
            let angle = open * .pi / 2
            // A box turning on itself: its edge narrows as its face widens.
            let sides = seen(angle: angle, cover: cover, spine: spine)
            let w = sides.spine + sides.cover
            slots.append(Slot(game: game, index: index, x: x, width: w, open: open, angle: angle))
            x += w
        }
        let total = x
        var shift: CGFloat = 0
        if !slots.isEmpty {
            let k = min(max(Int(position.rounded(.down)), 0), slots.count - 1)
            let next = min(k + 1, slots.count - 1)
            let part = min(max(position - CGFloat(k), 0), 1)
            let focus = slots[k].mid + (slots[next].mid - slots[k].mid) * part
            // Everything in view when it fits; else the picked cartridge in the middle, the ends never past the edges.
            shift = total <= width ? (width - total) / 2 : min(0, max(width - total, width / 2 - focus))
        }
        return ZStack(alignment: .topLeading) {
            ForEach(slots) { slot in
                item(slot, cover: cover, spine: spine)
                    .offset(x: shift + slot.x)
                    .zIndex(Double(slot.open))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    private func item(_ slot: Slot, cover: CGFloat, spine: CGFloat) -> some View {
        let game = slot.game
        let locked = isLocked(game)
        let hinge = seen(angle: slot.angle, cover: cover, spine: spine).spine
        let leaving = inserting == game

        return ZStack(alignment: .topLeading) {
            if slot.open < 0.995 {
                CartridgeSpine(game: game, number: slot.index + 1, isLocked: locked)
                    .frame(width: spine, height: height)
                    .brightness(-0.45 * Double(slot.open))
                    .rotation3DEffect(.radians(-Double(slot.angle)), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: Self.perspective)
                    .offset(x: hinge - spine)
            }
            if slot.open > 0.005 {
                CartridgeView(
                    game: game,
                    isSelected: true,
                    isLocked: locked,
                    haloed: false,
                    // PLAY inside the cartridge, under its label, as in the grid (a locked one says under the
                    // shelf which pack it comes in).
                    playTitle: locked ? nil
                        : appState.activeGame?.gameType == game ? String(localized: "CONTINUE") : String(localized: "PLAY"),
                    showsBrand: false
                )
                .frame(width: cover, height: height)
                .brightness(-0.4 * Double(1 - slot.open))
                .rotation3DEffect(.radians(.pi / 2 - Double(slot.angle)), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: Self.perspective)
                // Sliding down into the slot, behind the shelf
                .offset(x: hinge, y: leaving ? height * 0.3 : 0)
                .opacity(leaving ? 0 : 1)
            }
        }
        .frame(width: slot.width, height: height, alignment: .topLeading)
        .opacity(inserting != nil && !leaving ? 0.35 : 1)
        .contentShape(Rectangle())
        .onTapGesture { tap(slot.index) }
        .contextMenu {
            if !locked {
                Button("Design Label", systemImage: "pencil.and.scribble") { onDesign(game) }
            }
            Button("Hide Cartridge", systemImage: "eye.slash") { onHide(game) }
        }
        .accessibilityElement()
        .accessibilityLabel(game.rawValue)
        .accessibilityValue(locked ? String(localized: "Locked, part of \(ProductIdentifiers.fallbackDisplayName(for: game.info.requiredProductID ?? ""))") : game.subtitle)
        .accessibilityAddTraits(.isButton)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !dragIgnored, inserting == nil else { return }
                if dragOrigin == nil {
                    // An up or down slide is the page scrolling, not the row.
                    guard abs(value.translation.width) > abs(value.translation.height) else {
                        dragIgnored = true
                        return
                    }
                    dragOrigin = moving ? position(at: Date()) : target
                    moving = false
                }
                let place = clamped((dragOrigin ?? 0) - value.translation.width / step)
                from = place
                target = place
                started = .distantPast
                pick(Int(place.rounded()))
            }
            .onEnded { value in
                defer {
                    dragOrigin = nil
                    dragIgnored = false
                }
                guard let origin = dragOrigin else { return }
                let here = clamped(origin - value.translation.width / step)
                let thrown = origin - value.predictedEndTranslation.width / step
                go(to: Int(min(max(thrown, here - 5), here + 5).rounded()))
            }
    }

    /// A little past either end while the finger pulls, as a list does.
    private func clamped(_ place: CGFloat) -> CGFloat {
        min(max(place, -0.35), CGFloat(max(0, games.count - 1)) + 0.35)
    }

    private func tap(_ index: Int) {
        guard inserting == nil, games.indices.contains(index) else { return }
        if index == Int(target.rounded()) {
            onPlay(games[index])
        } else {
            go(to: index)
        }
    }

    private func pick(_ index: Int) {
        let index = min(max(index, 0), games.count - 1)
        guard games.indices.contains(index), games[index] != selection else { return }
        selection = games[index]
        onTick()
    }

    private func go(to index: Int) {
        guard !games.isEmpty else { return }
        let index = min(max(index, 0), games.count - 1)
        let now = Date()
        from = moving ? position(at: now) : target
        target = CGFloat(index)
        started = now
        moving = !reduceMotion
        run += 1
        pick(index)
    }
}

/// A cartridge seen from its edge: the shell, and a strip of its label with its name running down it.
private struct CartridgeSpine: View {
    let game: GameType
    let number: Int
    let isLocked: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let shell = game.info.shell
            let color = Color(hex: game.cartridgeColorHex)
            let edge = RoundedRectangle(cornerRadius: w * 0.14, style: .continuous)

            ZStack {
                edge.fill(Color.black)
                edge.fill(LinearGradient(colors: [shell.topColor, shell.bottomColor], startPoint: .top, endPoint: .bottom))
                // Lit on one side, in shade on the other
                edge.fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.3)],
                                         startPoint: .leading, endPoint: .trailing))

                VStack(spacing: h * 0.02) {
                    Text(verbatim: String(format: "%02d", number))
                        .font(.pixel(w * 0.3))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)

                    ZStack {
                        RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                            .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
                        VStack(spacing: h * 0.025) {
                            Image(systemName: isLocked ? "lock.fill" : game.symbolName)
                                .font(.system(size: w * 0.34, weight: .bold))
                            Text(verbatim: game.rawValue.uppercased())
                                .font(.pixel(w * 0.34))
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .frame(width: h * 0.56, height: w * 0.6)
                                .rotationEffect(.degrees(90))
                                .frame(width: w * 0.6, height: h * 0.56)
                        }
                        .foregroundStyle(SpineRack.ink(on: game.cartridgeColorHex))
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
                    )
                    .padding(.horizontal, w * 0.13)

                    Capsule()
                        .fill(Color.black.opacity(0.3))
                        .frame(width: w * 0.5, height: max(1.5, h * 0.012))
                }
                .padding(.vertical, h * 0.035)

                edge.strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            }
            .saturation(isLocked ? 0.3 : 1)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Library grid

/// Column count and cartridge width for the library grid.
///
/// Rows are balanced, so four cartridges become 2×2 rather than 3 + 1. On a
/// display with a fold the column count is even, following the HIG ("In a
/// grid-style layout, prefer an even number of columns so content divides
/// cleanly"). Cartridges are sized from the container, not fixed dimensions.
struct LibraryGridMetrics: Equatable {
    /// Space between cartridges, in both directions.
    static let spacing: CGFloat = 28

    /// Narrowest a cartridge may get before a column is dropped.
    static let minItemWidth: CGFloat = 150

    /// Widest a cartridge may grow.
    static let maxItemWidth: CGFloat = 190

    let columns: Int
    let itemWidth: CGFloat

    init(itemCount: Int, availableWidth: CGFloat, hasFold: Bool) {
        let spacing = Self.spacing
        let fitting = max(1, Int((availableWidth + spacing) / (Self.minItemWidth + spacing)))

        // As few rows as fit, with the cartridges spread evenly over them
        let items = max(1, itemCount)
        let rows = (items + fitting - 1) / fitting
        var columns = (items + rows - 1) / rows

        if hasFold && columns % 2 == 1 {
            columns = columns + 1 <= fitting ? columns + 1 : max(1, columns - 1)
        }

        self.columns = columns
        let widthPerColumn = (availableWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        self.itemWidth = max(1, min(Self.maxItemWidth, widthPerColumn))
    }
}

// MARK: - Shell

/// The molded body of the console in the current skin, edge to edge.
private struct ConsoleShell: View {
    let theme: SkinTheme

    var body: some View {
        ShellSurface(theme: theme)
            .ignoresSafeArea()
    }
}

/// A subtle groove marking where the device folds.
private struct HingeGroove: View {
    let isVertical: Bool
    
    var body: some View {
        Rectangle().fill(
            LinearGradient(
                colors: [.black.opacity(0.25), .white.opacity(0.12)],
                startPoint: isVertical ? .leading : .top,
                endPoint: isVertical ? .trailing : .bottom
            )
        )
    }
}

// MARK: - Fold split

/// Splits the display into two halves at the fold. The fold comes from the
/// `.division` reserved region, queried with `.includeInactive` so it is
/// known even when the device is flat; without one, the display is split in
/// the middle across its longer side (an iPad always keeps the screen on top).
struct FoldSplit {
    /// The CRT half: top in portrait, leading in landscape.
    let first: CGRect
    /// The controller half: bottom in portrait, trailing in landscape.
    let second: CGRect
    /// True when the fold runs vertically, so the halves sit side by side.
    let isSideBySide: Bool
    /// The fold's center along the split axis.
    let foldPosition: CGFloat
    
    init(size: CGSize, fold: CGRect?, alwaysStacked: Bool = DeviceKind.isPad) {
        if let fold, fold.width != fold.height {
            isSideBySide = fold.height > fold.width
        } else if alwaysStacked {
            // An iPad held sideways is held by its short edges: the screen stays on top and the controls
            // under the thumbs, in the bottom corners.
            isSideBySide = false
        } else {
            isSideBySide = size.width > size.height
        }
        
        if isSideBySide {
            let center = fold.map { $0.midX } ?? size.width / 2
            let halfGap = (fold?.width ?? 0) / 2
            foldPosition = center
            first = CGRect(x: 0, y: 0, width: center - halfGap, height: size.height)
            second = CGRect(x: center + halfGap, y: 0, width: size.width - center - halfGap, height: size.height)
        } else {
            // Without a fold, a display wider than tall (an iPad held sideways) gives the screen the larger share.
            let center = fold.map { $0.midY } ?? size.height * (size.width > size.height ? 0.58 : 0.5)
            let halfGap = (fold?.height ?? 0) / 2
            foldPosition = center
            first = CGRect(x: 0, y: 0, width: size.width, height: center - halfGap)
            second = CGRect(x: 0, y: center + halfGap, width: size.width, height: size.height - center - halfGap)
        }
    }
    
    /// Safe area insets on the first half's outer edges.
    func firstHalfInsets(from insets: EdgeInsets) -> EdgeInsets {
        isSideBySide
            ? EdgeInsets(top: insets.top, leading: insets.leading, bottom: insets.bottom, trailing: 0)
            : EdgeInsets(top: insets.top, leading: insets.leading, bottom: 0, trailing: insets.trailing)
    }
    
    /// Safe area insets on the second half's outer edges.
    func secondHalfInsets(from insets: EdgeInsets) -> EdgeInsets {
        isSideBySide
            ? EdgeInsets(top: insets.top, leading: 0, bottom: insets.bottom, trailing: insets.trailing)
            : EdgeInsets(top: 0, leading: insets.leading, bottom: insets.bottom, trailing: insets.trailing)
    }
}


// MARK: - Choosing the cartridges on the shelf

/// Every cartridge with a switch: off takes it off the shelf and out of the cover carousel.
struct ShelfEditor: View {
    @Binding var hiddenStored: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Section("YOUR GAMES") {
                        ForEach(GameType.ownGamesPaks) { row($0) }
                    }
                    Section("BUILT-IN GAMES") {
                        ForEach(GameType.builtIn) { row($0) }
                    }
                }
                // Simulator test (« -shotShelfEditor YES »): the consoles' rows in view, the Game Gear's among them.
                .task {
                    guard UserDefaults.standard.bool(forKey: "shotShelfEditor") else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    proxy.scrollTo(GameType.pcePak.id, anchor: .bottom)
                }
            }
            .navigationTitle("CARTRIDGES")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Show All") { hiddenStored = "" }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func row(_ game: GameType) -> some View {
        Toggle(isOn: Binding(
            get: { !GameType.hidden(in: hiddenStored).contains(game) },
            set: { shown in
                var set = GameType.hidden(in: hiddenStored)
                if shown { set.remove(game) } else { set.insert(game) }
                hiddenStored = GameType.storing(set)
            }
        )) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(game.rawValue)
                    Text(game.subtitle).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                if game == .ggPak {
                    // The Game Gear is black: its controller too, with a light edge to stand out on the dark list.
                    ZStack {
                        Image(systemName: "gamecontroller.fill").foregroundStyle(.black)
                        Image(systemName: "gamecontroller").foregroundStyle(.white.opacity(0.75))
                    }
                } else {
                    Image(systemName: game.symbolName)
                        .foregroundStyle(Self.symbolColor(game.cartridgeColorHex))
                }
            }
        }
    }

    /// A cartridge's colour for its symbol in the list, which is dark: a dark colour (the Game Gear's, the Mega
    /// Drive's) is lightened, or its symbol can't be seen.
    private static func symbolColor(_ hex: String) -> Color {
        var value: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        guard 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.3 else { return Color(hex: hex) }
        let mix = 0.6
        return Color(red: r + (1 - r) * mix, green: g + (1 - g) * mix, blue: b + (1 - b) * mix)
    }
}

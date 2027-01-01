//
// CoverScreenLayout.swift
// RetroCartridge
//
// 5.4" outer display: a swipeable cartridge case, upright or in the landscape
// orientation that puts the hinge on top (ConsoleHostingController).
// The app name and the Skins / Screen / Store buttons live in the system
// toolbar. Behind the details, the selected cartridge plays itself faintly
// (attract mode). The chosen cartridge is inserted automatically when the
// device is unfolded.
//

import SwiftUI

public struct CoverScreenLayout: View {
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @Environment(HapticManager.self) private var hapticManager
    /// The cover is the case: its text is the skin's print color.
    @Environment(\.consoleTheme) private var consoleTheme
    @State private var blink: Bool = false
    /// MAIN VIEW, in Settings: the cartridges one at a time (the grid of this display), as a list or as spines.
    @AppStorage(GameType.shelfViewKey) private var storedShelfView = GameType.shelfGrid
    private var shelfView: String { SpineShelf.view(storedShelfView) }
    /// Hidden cartridges leave the carousel too.
    @AppStorage(GameType.hiddenKey) private var hiddenStored = ""
    private var shelf: [GameType] { GameType.shelf.filter { !GameType.hidden(in: hiddenStored).contains($0) } }

    /// The room above the page pill and below it (between the details and PLAY).
    private static let pillGap: CGFloat = 16
    /// About what the heading takes above the grid and the spines (what is under it is sized on the rest).
    private static let headingHeight: CGFloat = 70

    /// The app's name and what to do, above the cartridge in the grid and the spines as above the list.
    private var heading: some View {
        ShelfHeading(compact: true)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            if shelfView == GameType.shelfList {
                list
            } else if shelfView == GameType.shelfSpines {
                VStack(spacing: 0) {
                    heading
                    spines(in: CGSize(width: geo.size.width, height: geo.size.height - Self.headingHeight))
                }
            } else if geo.size.height > geo.size.width {
                // Upright: the heading, the cartridge, the details under it.
                VStack(spacing: 0) {
                    heading
                    carousel(cartridgeWidth: min(geo.size.width * 0.62, geo.size.height * 0.46 * CartridgeView.aspectRatio))
                        .frame(height: geo.size.height * 0.56)
                    details(alignment: .center)
                    // The page pill (PLAY is inside the cartridge).
                    pageIndicator
                        .padding(.vertical, Self.pillGap)
                    unfoldPrompt
                    Spacer(minLength: 12)
                }
                .frame(maxWidth: .infinity)
            } else {
            // Hinge-on-top pose: the heading, then the cartridge on the left and the details on the right
            VStack(spacing: 0) {
            heading
            HStack(spacing: 0) {
                carousel(cartridgeWidth: min((geo.size.height - Self.headingHeight) * 0.72 * CartridgeView.aspectRatio, geo.size.width * 0.4))
                    .frame(width: geo.size.width * 0.48)
                
                VStack(alignment: .leading, spacing: 0) {
                    Spacer()
                    // A width of its own: the page pill beside it is wider than the room, and the column would
                    // take that width (a long subtitle then runs under the toolbar instead of taking two lines).
                    details(alignment: .leading, wraps: true)
                        .frame(width: max(120, geo.size.width * 0.52 - 26 - 12), alignment: .leading)
                    pageIndicator
                        .padding(.vertical, Self.pillGap)
                    unfoldPrompt
                    Spacer()
                }
                .padding(.vertical, 24)
                // A little away from the cartridge.
                .padding(.leading, 26)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            }
            }
        }
        .background { attractMode }
        // Every other cartridge hidden: the one left is the one picked (not the hidden Game Pak behind it).
        .onAppear { appState.showVisibleSelection() }
        .onChange(of: hiddenStored) { appState.showVisibleSelection() }
    }

    /// The selected game playing itself behind the details. It spans the
    /// display edge to edge like a background, faded toward the cartridge
    /// and toward the toolbar column so neither loses contrast.
    @ViewBuilder
    private var attractMode: some View {
        // Off in Settings: nothing runs behind the cartridges.
        if appState.previewsCartridge, shelfView != GameType.shelfList { attractPreview }
    }

    private var attractPreview: some View {
        AttractScreen(gameType: appState.selectedGameType)
            .aspectRatio(10 / 9, contentMode: .fill)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .opacity(0.2)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.45),
                        .init(color: .black, location: 0.8),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .ignoresSafeArea()
    }
    
    // MARK: - List and spines

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    // As on the open display: the app's name and what to do, above the cartridges.
                    ShelfHeading(compact: true)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                    ForEach(shelf) { game in
                        CartridgeRow(game: game) {
                            appState.selectedGameType = game
                            open(game)
                        }
                        .id(game)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .onAppear { proxy.scrollTo(appState.selectedGameType, anchor: .center) }
        }
    }

    private func spines(in size: CGSize) -> some View {
        let upright = size.height > size.width
        return SpineShelf(
            games: shelf,
            width: max(1, size.width - 56),
            height: upright ? min(300, size.height * 0.5) : min(300, size.height * 0.56),
            beside: !upright
        ) { game in
            appState.selectedGameType = game
            open(game)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Pieces

    private func carousel(cartridgeWidth: CGFloat) -> some View {
        @Bindable var appState = appState

        return TabView(selection: $appState.selectedGameType) {
            ForEach(shelf) { game in
                CartridgeView(
                    game: game,
                    highScore: appState.highScore(for: game),
                    isSelected: game == appState.selectedGameType,
                    isLocked: !storeManager.isUnlocked(game),
                    achievements: AchievementTracker.tally(for: game, progress: appState.progress),
                    haloed: false,
                    // PLAY is inside the cartridge, under its label (one that can't be played yet says which
                    // pack unlocks it, under the page pill).
                    playTitle: storeManager.isUnlocked(game)
                        ? (appState.activeGame?.gameType == game ? String(localized: "CONTINUE") : String(localized: "PLAY")) : nil,
                    showsBrand: false
                )
                .frame(width: cartridgeWidth)
                .padding(.vertical, 20)
                // A tap on the cartridge opens it, as PLAY does (a locked one opens the store on its pack).
                .contentShape(Rectangle())
                .onTapGesture { open(game) }
                // Held down: the same choices as on the open display's cartridges.
                .contextMenu {
                    if storeManager.isUnlocked(game) {
                        Button("Design Label", systemImage: "pencil.and.scribble") {
                            hapticManager.playHaptic(.buttonPress)
                            appState.designLabel(for: game)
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
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Plays on this screen, without unfolding")
                .tag(game)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    /// - Parameter wraps: the subtitle takes two lines when one is too long (sideways, beside the cartridge).
    private func details(alignment: HorizontalAlignment, wraps: Bool = false) -> some View {
        let selected = appState.selectedGameType

        return VStack(alignment: alignment, spacing: 8) {
            Text(selected.rawValue.uppercased())
                .retroFont(24, weight: .black, maxScale: 1.35, wraps: false)
                .foregroundStyle(consoleTheme.textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(selected.subtitle)
                .retroFont(14, weight: .medium, maxScale: 1.35, wraps: false)
                .foregroundStyle(consoleTheme.textColor.opacity(0.9))
                .lineLimit(wraps ? 2 : nil)
                .multilineTextAlignment(alignment == .leading ? .leading : .center)
                .fixedSize(horizontal: false, vertical: wraps)

            let best = appState.highScore(for: selected)
            if best > 0 {
                Text("HI \(best)")
                    .retroFont(13, weight: .bold, maxScale: 1.35, wraps: false)
                    .foregroundStyle(consoleTheme.textColor)
                    .padding(.top, 2)
            }
        }
        .contentTransition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: selected)
    }

    private var pageIndicator: some View {
        let selected = appState.selectedGameType

        return HStack(spacing: 8) {
            ForEach(shelf) { game in
                Capsule()
                    .fill(game == selected ? Color(hex: game.cartridgeColorHex) : consoleTheme.textColor.opacity(0.25))
                    .frame(width: game == selected ? 22 : 7, height: 7)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: selected)
    }

    /// Plays a cartridge right here, on the outer display (a paused round of it carries on). One that can't be
    /// played yet opens the store on the pack that unlocks it.
    private func open(_ game: GameType) {
        guard storeManager.isUnlocked(game) else {
            withAnimation(LibraryOverlays.animation) {
                appState.openStore(highlighting: game.info.requiredProductID)
            }
            return
        }
        if let active = appState.activeGame, active.gameType == game {
            if active.gameState == .paused { active.resume() }
        } else {
            if appState.activeGame != nil { appState.endGame() }
            appState.startGame(type: game)
        }
        withAnimation(.easeInOut(duration: 0.25)) { appState.playsOnCover = true }
    }

    /// Only for a cartridge that can't be played yet (which pack unlocks it), in PLAY's place.
    @ViewBuilder private var unfoldPrompt: some View {
        if !storeManager.isUnlocked(appState.selectedGameType) { lockedPrompt }
    }

    private var lockedPrompt: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 14, weight: .bold))
            Text(ProductIdentifiers.shortName(for: appState.selectedGameType.info.requiredProductID ?? ""))
                .retroFont(15, weight: .heavy, maxScale: 1.35, wraps: false)
                .tracking(3)
        }
        .foregroundStyle(consoleTheme.textColor)
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(
            Capsule()
                .fill(consoleTheme.textColor.opacity(0.08))
                .overlay(Capsule().stroke(Color(hex: appState.selectedGameType.cartridgeColorHex).opacity(0.6), lineWidth: 1))
        )
        .opacity(blink ? 1.0 : 0.35)
        .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: blink)
        .onAppear { blink = true }
    }
}


// MARK: - Playing on the outer display

/// A game on the Duo's outer display: Game Pak games full screen with their buttons on the picture, the rest as a
/// small console (screen beside its controls). Nothing else on screen (no bars, no app icon): the MENU button
/// pauses, and the pause menu's EJECT goes back to the cartridges.
struct CoverConsole: View {
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @State private var stateTick = 0

    var body: some View {
        let tick = stateTick
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let _ = (tick, appState.pakRevision)
            ZStack(alignment: .topTrailing) {
                if let pak = appState.activeGame as? GamePakGame, pak.gameState == .playing || pak.gameState == .paused,
                   pak.current != nil, !appState.isEjecting {
                    // The canvas underneath runs the game's clock (as on the inner display, under the full-screen
                    // host): without it the game never gets past its loading screen.
                    GameCanvasView()
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    // Laid out on the outer display itself, not its safe area (a whole column kept for the clock
                    // and the toolbar, which are hidden during a game): a game with one screen runs from the left
                    // edge to the right one, clear of the camera or, for a Switch game when the player asks,
                    // right up to the top edge (OUTER SCREEN, read again at each pass: it applies at once, from
                    // the pause menu as from Settings). The black runs to every edge.
                    // Read here, at each pass of the timeline, not inside the closure below: a closure that
                    // holds nothing but the game is the same closure at every pass, and is not run again, so a
                    // setting changed from the pause menu would wait for the next game to apply.
                    let toTop = (pak.current?.system == .ns || pak.hasTouchSticks) && GamePakSettings.coverToTop
                    let buttons = !pak.controllerOnly
                    let revision = GamePakSettings.revision
                    let flipped = CoverMargins.displayIsFlipped
                    GeometryReader { geo in
                        let insets = geo.safeAreaInsets
                        let full = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                                          height: geo.size.height + insets.top + insets.bottom)
                        let margins = CoverMargins(top: insets.top, bottom: insets.bottom,
                                                   leading: insets.leading, trailing: insets.trailing, toTop: toTop,
                                                   flipped: flipped)
                        GamePakDSScreen(game: pak, showsButtons: buttons, revision: revision, edgeToEdge: false, cover: margins)
                            .frame(width: full.width, height: full.height)
                            .offset(x: -insets.leading, y: -insets.top)
                    }
                } else {
                    GeometryReader { geo in
                        let wide = geo.size.width > geo.size.height
                        let layout = wide ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
                        layout {
                            GameCanvasView()
                                .frame(width: wide ? geo.size.width * 0.58 : nil, height: wide ? nil : geo.size.height * 0.55)
                            ControllerView()
                        }
                        .padding(8)
                    }
                    // The console's own case, as on the open display: without it the backdrop of the cartridges
                    // showed through (darker in Dark Mode, and tinted by the cartridge).
                    .background {
                        ShellSurface(theme: SkinManager.theme(for: storeManager.effectiveSkin(appState.selectedSkin)))
                            .ignoresSafeArea()
                    }
                }
            }
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
        }
        .onGamePakStateChange { stateTick += 1 }
    }
}

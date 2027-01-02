//
// RecordsView.swift
// RetroCartridge
//
// In-hierarchy overlay with the player's records: overall achievement
// progress, then for every cartridge its high score in each mode (the
// daily one counts today only) and its five achievements. Locked
// cartridges open the store on the product that unlocks them. Hosted by
// `LibraryOverlays` on both displays (never as a sheet).
//

import GameController
import SwiftUI

struct RecordsView: View {
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @Environment(HapticManager.self) private var hapticManager
    @Environment(\.menuTheme) private var menuTheme

    /// Narrowest column of mode scores. It grows with the text, so at large
    /// sizes the modes stack instead of breaking "STANDARD" mid-word.
    @ScaledMetric(relativeTo: .body) private var modeColumnWidth: CGFloat = 120

    var body: some View {
        OverlayPanel(
            title: "RECORDS",
            subtitle: "HIGH SCORES AND ACHIEVEMENTS",
            onClose: close
        ) {
            VStack(spacing: 16) {
                overallProgress

                ForEach(GameType.allCases) { game in
                    cartridgeRow(game)
                }

                Button {
                    hapticManager.playHaptic(.buttonPress)
                    withAnimation(LibraryOverlays.animation) {
                        appState.showIntro()
                    }
                } label: {
                    RetroCapsuleLabel(title: String(localized: "HOW TO PLAY"), systemImage: "questionmark.circle.fill", tint: menuTheme.accent)
                }
                .buttonStyle(CartridgePressStyle())
                .padding(.top, 4)
            }
        }
    }

    private func close() {
        withAnimation(LibraryOverlays.animation) {
            appState.isRecordsVisible = false
        }
    }

    // MARK: - Overall

    private var overallProgress: some View {
        let tallies = GameType.allCases.map { AchievementTracker.tally(for: $0, progress: appState.progress) }
        let earned = tallies.reduce(0) { $0 + $1.earned }
        let total = tallies.reduce(0) { $0 + $1.total }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ACHIEVEMENTS")
                    .retroFont(12, weight: .heavy)
                    .tracking(2.5)
                    .foregroundStyle(menuTheme.accent.opacity(0.85))
                Spacer(minLength: 8)
                Text("\(earned)/\(total)")
                    .retroFont(14, weight: .black)
                    .foregroundStyle(Self.gold)
            }
            ProgressView(value: Double(earned), total: Double(max(total, 1)))
                .tint(Self.gold)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(earned) of \(total) achievements earned")
    }

    private static let gold = Color(hex: "#FFD166")

    // MARK: - Cartridges

    @ViewBuilder
    private func cartridgeRow(_ game: GameType) -> some View {
        let isLocked = !storeManager.isUnlocked(game)

        if isLocked, let productID = game.info.requiredProductID {
            Button {
                hapticManager.playHaptic(.buttonPress)
                withAnimation(LibraryOverlays.animation) {
                    appState.openStore(highlighting: productID)
                }
            } label: {
                rowContent(game, lockedBy: productID)
            }
            .buttonStyle(CartridgePressStyle())
        } else {
            rowContent(game, lockedBy: nil)
        }
    }

    private func rowContent(_ game: GameType, lockedBy productID: String?) -> some View {
        let tally = AchievementTracker.tally(for: game, progress: appState.progress)

        return HStack(alignment: .top, spacing: 14) {
            CartridgeView(game: game, isLocked: productID != nil)
                .frame(width: 48)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(game.rawValue.uppercased())
                        .retroFont(14, weight: .heavy)
                        .tracking(1.2)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    if let productID {
                        Label(ProductIdentifiers.shortName(for: productID), systemImage: "lock.fill")
                            .retroFont(10, weight: .bold)
                            .foregroundStyle(RetroPalette.amber)
                            .labelStyle(.titleAndIcon)
                            .lineLimit(1)
                    } else {
                        Text("\(tally.earned)/\(tally.total) ★")
                            .retroFont(12, weight: .bold)
                            .foregroundStyle(tally.earned > 0 ? Self.gold : Color.white.opacity(0.35))
                    }
                }

                modeScores(game)

                achievementChips(game)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1))
        .opacity(productID == nil ? 1 : 0.6)
        .accessibilityElement(children: .combine)
    }

    /// Each mode's best score; the daily one is today's.
    private func modeScores(_ game: GameType) -> some View {
        let columns = [GridItem(.adaptive(minimum: modeColumnWidth), spacing: 8, alignment: .leading)]

        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(game.modes) { mode in
                let best = appState.progress.highScore(for: game, mode: mode)
                HStack(spacing: 6) {
                    Text((mode.isDaily ? String(localized: "TODAY") : mode.title).uppercased())
                        .foregroundStyle(.white.opacity(0.45))
                    Text(best > 0 ? "\(best)" : "—")
                        .foregroundStyle(best > 0 ? menuTheme.accent : Color.white.opacity(0.3))
                }
                .retroFont(11, weight: .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
        }
    }

    /// Earned achievements in gold, the rest dimmed, with what each asks for.
    private func achievementChips(_ game: GameType) -> some View {
        let columns = [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)]

        return LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(Achievement.all(for: game)) { achievement in
                let isEarned = appState.progress.hasEarned(achievement.id)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(isEarned ? "★" : "☆") \(achievement.title)")
                        .retroFont(11, weight: .heavy)
                        .foregroundStyle(isEarned ? Self.gold : Color.white.opacity(0.5))
                    Text(achievement.detail)
                        .retroFont(10, weight: .medium)
                        .foregroundStyle(.white.opacity(isEarned ? 0.6 : 0.35))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .combine)
                .accessibilityValue(isEarned ? String(localized: "Earned") : String(localized: "Not earned"))
            }
        }
    }
}

// MARK: - Settings

/// The icons the app comes with, picked in Settings. Each is an icon set of the asset catalog (drawn by
/// `tools/icon_gen.py`, with its dark and tinted looks) and a `BrandIcon…` image of it to show in the app.
enum AppIconChoice: String, CaseIterable, Identifiable {
    /// `dmg`: the app's own icon since 1.0.18, the off-white of the first Game Boy. `yellow` was it before.
    case dmg, yellow, coral, cartridge, classic, night

    /// Where the choice is kept, for the views that show the icon.
    static let key = "app.icon"

    var id: String { rawValue }

    /// The icon set's name for `setAlternateIconName`; nil is the app's own icon.
    var iconName: String? {
        switch self {
        case .dmg: return nil
        case .yellow: return "AppIconYellow"
        case .coral: return "AppIconCoral"
        case .cartridge: return "AppIconCartridge"
        case .classic: return "AppIconClassic"
        case .night: return "AppIconNight"
        }
    }

    var preview: String {
        switch self {
        case .dmg: return "BrandIcon"
        case .yellow: return "BrandIconYellow"
        case .coral: return "BrandIconCoral"
        case .cartridge: return "BrandIconCartridge"
        case .classic: return "BrandIconClassic"
        case .night: return "BrandIconNight"
        }
    }

    var title: String {
        switch self {
        case .dmg: return String(localized: "ORIGINAL", comment: "App icon choice: the off-white of the first Game Boy")
        case .yellow: return String(localized: "YELLOW", comment: "App icon choice")
        case .coral: return String(localized: "CORAL", comment: "App icon choice")
        case .cartridge: return String(localized: "CARTRIDGE", comment: "App icon choice")
        case .classic: return String(localized: "CLASSIC", comment: "App icon choice")
        case .night: return String(localized: "NIGHT", comment: "App icon choice")
        }
    }
}

/// The app's settings and each console's, from the gear in the toolbar (the same as GAME OPTIONS in a game,
/// set here before playing). Hosted by `LibraryOverlays`, like the other panels.
struct AppSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(HapticManager.self) private var hapticManager
    @Environment(\.menuTheme) private var menuTheme
    /// The Game Pak's settings aren't observed: bumped on each change so the values redraw.
    @State private var tick = 0
    /// Kept so the choices redraw when one is picked; which one is picked is asked of the system (the app's own
    /// icon changed in 1.0.18, and a choice stored before would name the wrong one).
    @AppStorage(AppIconChoice.key) private var appIcon = AppIconChoice.dmg.rawValue
    /// Which cartridges are on the shelf: the same editor as the CARTRIDGES button of the open display.
    @AppStorage(GameType.hiddenKey) private var hiddenStored = ""
    /// « -shotShelfEditor YES » (simulator test): the list of cartridges to show or hide, open at once.
    @State private var editingShelf = UserDefaults.standard.bool(forKey: "shotShelfEditor")
    /// The main view's cartridges as a grid or as a list (set here on either display).
    @AppStorage(GameType.shelfViewKey) private var shelfView = GameType.shelfGrid

    var body: some View {
        let _ = tick
        let on = String(localized: "ON"), off = String(localized: "OFF")
        let hidden = GameType.hidden(in: hiddenStored).count
        OverlayPanel(title: "SETTINGS", subtitle: "THE APP AND EACH CONSOLE", onClose: close) {
            VStack(alignment: .leading, spacing: 18) {
                section(String(localized: "APP")) {
                    row(String(localized: "CARTRIDGE PREVIEW"), appState.previewsCartridge ? on : off,
                        note: String(localized: "The picked cartridge plays itself behind the cartridges")) {
                        appState.previewsCartridge.toggle()
                    }
                    row(String(localized: "SOUND EFFECTS"), appState.isSoundOn ? on : off) { appState.isSoundOn.toggle() }
                    row(String(localized: "MAIN VIEW", comment: "Settings: the main view's cartridges as a grid or as a list"),
                        shelfView == GameType.shelfList ? String(localized: "LIST", comment: "Settings: cartridges as a list")
                        : shelfView == GameType.shelfSpines ? String(localized: "SPINES", comment: "Settings: cartridges side by side showing their edges")
                                                            : String(localized: "GRID", comment: "Settings: cartridges as a grid"),
                        note: String(localized: "The cartridges on the main view: a grid, a list, or a row of spines")) {
                        shelfView = shelfView == GameType.shelfGrid ? GameType.shelfList
                                  : shelfView == GameType.shelfList ? GameType.shelfSpines : GameType.shelfGrid
                    }
                    row(String(localized: "FONTS", comment: "Settings: the app's lettering"),
                        AppFont.shared.usesSystem ? String(localized: "APPLE", comment: "Settings, FONTS: Apple's own font")
                                                  : String(localized: "RETRO", comment: "Settings, FONTS: the pixel font"),
                        note: String(localized: "The app's own pixel letters, or Apple's font")) {
                        AppFont.shared.usesSystem.toggle()
                    }
                    row(String(localized: "CARTRIDGES"),
                        hidden == 0 ? String(localized: "ALL SHOWN", comment: "Settings: no cartridge is hidden")
                                    : String(localized: "\(hidden) HIDDEN", comment: "Settings: how many cartridges are hidden"),
                        note: String(localized: "Hide the cartridges you don't play, or bring them back")) {
                        editingShelf = true
                    }
                }
                if UIApplication.shared.supportsAlternateIcons {
                    section(String(localized: "APP ICON")) { iconChoices }
                }
                section(String(localized: "ALL CONSOLES")) {
                    row(String(localized: "SHOW FPS"), GamePakSettings.showFPS ? on : off) { GamePakSettings.showFPS.toggle() }
                    row(String(localized: "GAME SOUND"), GamePakSettings.gameSound ? on : off) { GamePakSettings.gameSound.toggle() }
                    row(String(localized: "BUTTONS"), GamePakSettings.padBeside ? String(localized: "BESIDE GAME") : String(localized: "OVER GAME")) {
                        GamePakSettings.padBeside.toggle()
                    }
                    stepRow(String(localized: "BUTTON OPACITY"), "\(GamePakSettings.padOpacity)%",
                            note: String(localized: "The buttons on screen, the menu button and the FPS. At 0% they are invisible and still work")) { step in
                        // 0 to 100 in steps of 10.
                        GamePakSettings.padOpacity = min(100, max(0, GamePakSettings.padOpacity + step * 10))
                    }
                    row(String(localized: "SLIDE BETWEEN BUTTONS"), GamePakSettings.slideButtons ? on : off,
                        note: String(localized: "Slide a finger from a button on screen to another without lifting it")) {
                        GamePakSettings.slideButtons.toggle()
                    }
                    row(String(localized: "FAST FORWARD"), "\(GamePakSettings.fastSpeed)X") {
                        let all = [2, 3, 4]
                        let i = all.firstIndex(of: GamePakSettings.fastSpeed) ?? 0
                        GamePakSettings.fastSpeed = all[(i + 1) % all.count]
                    }
                    row(String(localized: "REWIND"), GamePakSettings.rewind ? on : off) { GamePakSettings.rewind.toggle() }
                    // What only matters with a controller in hand shows with one connected.
                    if GamePakGame.hasController {
                        row(String(localized: "PHYSICAL CONTROLLER TYPE"), GamePakPadType.label,
                            note: String(localized: "Nintendo, Xbox or PlayStation: A, B, X and Y on the controller are the game's own")) {
                            let all = GamePakPadType.allCases
                            let i = all.firstIndex(of: GamePakSettings.padType) ?? 0
                            GamePakSettings.padType = all[(i + 1) % all.count]
                        }
                        row(String(localized: "ON-SCREEN CONTROLS"), GamePakSettings.touchWithPad ? on : off,
                            note: String(localized: "Keep the buttons on screen while a controller is connected")) {
                            GamePakSettings.touchWithPad.toggle()
                        }
                    }
                }
                section("SWITCH") {
                    row(String(localized: "VSYNC"), GamePakSettings.switchVSync ? on : off) { GamePakSettings.switchVSync.toggle() }
                    row(String(localized: "RESOLUTION"), "\(Int((Double(GamePakSettings.switchResScale) ?? 1) * 720))P") {
                        let all = GamePakSettings.switchResScales
                        let i = all.firstIndex(of: GamePakSettings.switchResScale) ?? all.count - 1
                        GamePakSettings.switchResScale = all[(i + 1) % all.count]
                    }
                    if SwitchEngine.isInstalled {
                        row(String(localized: "GYRO"), GamePakSettings.gyro ? on : off,
                            note: String(localized: "Tilt and turn the iPhone for the games that use motion controls (player 1)")) {
                            GamePakSettings.gyro.toggle()
                        }
                    }
                    row(String(localized: "STICK & D-PAD"), GamePakSettings.dpadOnTop ? String(localized: "D-PAD FIRST") : String(localized: "STICK FIRST")) {
                        GamePakSettings.dpadOnTop.toggle()
                    }
                    if !DeviceKind.isPad {
                        row(String(localized: "OUTER SCREEN"),
                            GamePakSettings.coverToTop ? String(localized: "TO THE TOP") : String(localized: "BELOW CAMERA"),
                            note: String(localized: "Playing with the Duo closed: the picture up to the top edge, or just below the camera")) {
                            GamePakSettings.coverToTop.toggle()
                        }
                    }
                }
                if SwitchEngine.isInstalled {
                    // Two to four players: one controller each.
                    section(String(localized: "SWITCH PLAYERS")) {
                        ForEach(0..<SwitchPlayers.count, id: \.self) { player in
                            row(SwitchPlayers.title(player), SwitchPlayers.label(player),
                                note: player == 0 ? String(localized: "One controller for each player. TOUCH gives a player the buttons on screen") : nil) {
                                SwitchPlayers.cycle(player, by: 1)
                            }
                        }
                    }
                }
                section("3DS") {
                    row(String(localized: "3DS GRAPHICS"), GamePakSettings.n3dsGPU ? String(localized: "FAST") : String(localized: "SOFTWARE"),
                        note: String(localized: "FAST draws with the graphics chip. SOFTWARE is much slower: only for a game that looks wrong")) {
                        GamePakSettings.n3dsGPU.toggle()
                    }
                    row(String(localized: "3DS CPU SPEED"), "\(GamePakSettings.n3dsClock)%") {
                        let all = [50, 75, 100]
                        let i = all.firstIndex(of: GamePakSettings.n3dsClock) ?? 2
                        GamePakSettings.n3dsClock = all[(i + 1) % all.count]
                    }
                }
                section("DS") {
                    row(String(localized: "DS SCREENS"), GamePakSettings.screens.title) {
                        let all = GamePakScreens.allCases
                        let i = all.firstIndex(of: GamePakSettings.screens) ?? 0
                        GamePakSettings.screens = all[(i + 1) % all.count]
                    }
                }
                Text("Switch and 3DS settings apply when a game starts.")
                    .retroFont(11, weight: .medium)
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .sheet(isPresented: $editingShelf) {
            ShelfEditor(hiddenStored: $hiddenStored)
        }
        // A controller connects or goes: its settings come and go with it.
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in tick += 1 }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in tick += 1 }
    }

    private func close() {
        withAnimation(LibraryOverlays.animation) { appState.isSettingsVisible = false }
    }

    /// The app's icons, side by side: a tap puts that one on the Home Screen (iOS confirms with its own alert).
    private var iconChoices: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], spacing: 12) {
            ForEach(AppIconChoice.allCases) { choice in
                let _ = appIcon
                let isPicked = choice.iconName == UIApplication.shared.alternateIconName
                Button {
                    // The panel is closing: a tap where it was changes nothing.
                    guard appState.isSettingsVisible else { return }
                    hapticManager.playHaptic(.buttonPress)
                    Task { @MainActor in
                        guard choice.iconName != UIApplication.shared.alternateIconName else { return }
                        do {
                            try await UIApplication.shared.setAlternateIconName(choice.iconName)
                            appIcon = choice.rawValue
                        } catch {
                            NSLog("[RetroFold] app icon: %@", error.localizedDescription)
                        }
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(choice.preview)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 54, height: 54)
                            .clipShape(RoundedRectangle(cornerRadius: 12.5, style: .continuous))
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 15.5, style: .continuous)
                                    .strokeBorder(isPicked ? menuTheme.accent : Color.clear, lineWidth: 2.5)
                            )
                        Text(choice.title)
                            .retroFont(9, weight: .heavy)
                            .foregroundStyle(isPicked ? menuTheme.accent : .white.opacity(0.6))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .retroFont(12, weight: .heavy)
                .tracking(2.5)
                .foregroundStyle(menuTheme.accent.opacity(0.85))
            VStack(spacing: 0) { rows() }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A setting: its name, its value; a tap moves to the next value.
    private func row(_ title: String, _ value: String, note: String? = nil, change: @escaping () -> Void) -> some View {
        Button {
            // The panel is closing: a tap where it was changes nothing.
            guard appState.isSettingsVisible else { return }
            hapticManager.playHaptic(.buttonPress)
            change()
            tick += 1
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .retroFont(13, weight: .bold)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note {
                        Text(note)
                            .retroFont(10, weight: .medium)
                            .foregroundStyle(.white.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                // The value shows whole, however narrow the display (the outer one): the name and its note
                // take what is left, on more lines if they have to.
                Text(value)
                    .retroFont(12, weight: .heavy)
                    .foregroundStyle(menuTheme.accent)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(value)
    }

    /// A setting that goes down or up a step: its name, then − and + around its value.
    private func stepRow(_ title: String, _ value: String, note: String? = nil, change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .retroFont(13, weight: .bold)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note)
                        .retroFont(10, weight: .medium)
                        .foregroundStyle(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                stepButton("minus", String(localized: "Less")) { change(-1) }
                Text(value)
                    .retroFont(12, weight: .heavy)
                    .foregroundStyle(menuTheme.accent)
                    .lineLimit(1)
                    .frame(minWidth: 44)
                    .fixedSize()
                stepButton("plus", String(localized: "More")) { change(1) }
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityValue(value)
    }

    private func stepButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            // The panel is closing: a tap where it was changes nothing.
            guard appState.isSettingsVisible else { return }
            hapticManager.playHaptic(.buttonPress)
            action()
            tick += 1
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.1)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

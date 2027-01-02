// GamePakScreens.swift
// RetroCartridge
//
// The Game Pak's touch screen (DS) on the console, and the full-screen view
// used while a game controller is connected.

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

/// Over the console's screen: touches go to the DS touch screen.
struct GamePakTouchLayer: View {
    let game: GamePakGame

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { game.touch(at: $0.location, in: geo.size) }
                        .onEnded { _ in game.touch(at: nil, in: geo.size) }
                )
        }
    }
}

/// The Game Pak's game isn't observable: the views drawn over the console redraw when it says its state changed
/// (a moment later on the main actor, never in the middle of a drawing pass), so the console underneath doesn't
/// show through between a game and the grid. The pause menu's own moves (ALL GAMES) also bump
/// `AppState.pakRevision`, which these views read: they follow in the very same pass.
extension View {
    func onGamePakStateChange(_ bump: @escaping @MainActor () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: GamePakGame.stateChanged)) { _ in
            Task { @MainActor in bump() }
        }
    }
}

/// With a game controller, the game fills the display (no console around it). The console underneath keeps
/// running the game; this only draws it bigger.
struct GamePakFullScreenHost: View {
    @Environment(AppState.self) private var appState
    @Environment(PostureManager.self) private var postureManager
    @State private var stateTick = 0

    var body: some View {
        let tick = stateTick
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            let _ = (tick, appState.pakRevision)
            // Paused too: the menu opens over the game and its buttons, which stay as they are.
            if let pak = appState.activeGame as? GamePakGame, pak.gameState == .playing || pak.gameState == .paused,
               pak.current != nil, !postureManager.isCompactWidth, !appState.isEjecting {
                if pak.fillsDisplay {
                    // DS: both screens over the whole open Duo. Super Nintendo, Mega Drive, PlayStation: one screen
                    // with a full pad. On-screen buttons unless the game is played with a controller alone.
                    GamePakDSScreen(game: pak, showsButtons: !pak.controllerOnly, revision: GamePakSettings.revision)
                        .transition(.opacity)
                } else if pak.controllerOnly {
                    GamePakFullScreen(game: pak, showsFPS: GamePakSettings.showFPS)
                        .transition(.opacity)
                }
            }
        }
        .onGamePakStateChange { stateTick += 1 }
    }
}

private struct GamePakFullScreen: View {
    let game: GamePakGame
    /// Read where the view is made (a setting changed in the pause menu remakes it).
    var showsFPS = GamePakSettings.showFPS

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { [date = timeline.date] context, size in
                _ = date
                game.render(context: &context, size: size, fps: false)
            }
        }
        .overlay {
            if game.acceptsTouch { GamePakTouchLayer(game: game) }
        }
        // No button on screen with a controller, but the menu's, in the top right corner; the frames per second
        // in the top left one.
        .overlay { PakMenuCorner(game: game) }
        .overlay { if showsFPS { PakFPSCorner(game: game) } }
        .background(Color.black)
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .accessibilityLabel("Game Pak screen")
    }
}

// MARK: - The games as a grid to touch

/// Over the console while a Game Pak lists its games (inner display): a grid of tiles, one per game, touched to
/// play; held for more (delete). The button at the top goes back to the console's own text list, played with the
/// D-Pad, and a small one there brings the grid back.
struct GamePakLibraryHost: View {
    @Environment(AppState.self) private var appState
    @Environment(PostureManager.self) private var postureManager

    /// The system's appearance: the app's window is always dark (the console is designed that way), so the
    /// grid, which follows Light and Dark, asks the scene instead.
    private var systemIsLight: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?
            .traitCollection.userInterfaceStyle == .light
    }

    @State private var stateTick = 0

    var body: some View {
        let tick = stateTick
        TimelineView(.periodic(from: .now, by: 0.4)) { _ in
            let _ = (tick, appState.pakRevision)
            // The games as a grid of covers, open or on the outer display (when playing there).
            if let pak = appState.activeGame as? GamePakGame, pak.gameState == .menu, pak.guidePage == nil,
               appState.isGameActive, !postureManager.isCompactWidth || appState.playsOnCover, !appState.isEjecting {
                // As a list, the console itself shows the games (its "more" button is under the RETROFOLD name).
                if !GamePakSettings.libraryList {
                    GamePakLibraryGrid(game: pak, coverVersion: pak.coverVersion, notice: pak.notice ?? pak.switchMissing,
                                       light: systemIsLight, sort: GamePakSettings.librarySort)
                        .transition(.opacity)
                }
            }
        }
        .onGamePakStateChange { stateTick += 1 }
    }
}

private struct GamePakLibraryGrid: View {
    let game: GamePakGame
    @Environment(AppState.self) private var appState
    @State private var deleting: RomEntry?
    /// The game whose compatibility reports are open.
    @State private var compatFor: RomEntry?
    /// Switch Pak: each game's update and DLC, by the game's id in the library.
    @State private var addOns: [String: SwitchAddOns.Installed] = [:]
    /// Bumped when a cover changes, so the tiles redraw (the game isn't observed: passed in, they count as a change).
    let coverVersion: Int
    let notice: String?
    /// The system is in Light mode: a light page, dark text.
    let light: Bool
    /// The order of the games (passed in so the menu's tick follows a change).
    let sort: String

    private var accent: Color { Color(hex: game.gameType.cartridgeColorHex) }
    private var page: Color { light ? Color(hex: "#F2F2F7") : Color(hex: "#0B0D10") }
    private var ink: Color { light ? Color(hex: "#1C1C1E") : .white }
    private var faint: Color { ink.opacity(light ? 0.55 : 0.65) }
    /// The cartridge's colour for text: as it is on the dark page, the ink on the light one (many are pale).
    private var accentInk: Color { light ? ink : accent }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Adding games: above them, under the cartridge's name.
                addPill
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14, alignment: .top)], spacing: 16) {
                    ForEach(game.games) { entry in tile(entry) }
                    ForEach(game.switchGames, id: \.titleId) { g in
                        Button { SwitchBridge.play(g) } label: {
                            cover(badge: "NS", title: g.titleName, color: Self.color(.ns), note: String(localized: "SWITCH APP"))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        // The buttons are Liquid Glass: the games slide under them.
        .safeAreaBar(edge: .top, spacing: 0) {
          VStack(spacing: 0) {
            header
                // Box art for the games without a cover (each game looked up once).
                .task(id: game.games.map(\.id).joined(separator: ",")) {
                    let pak = game
                    await AutoCovers.fetchMissing(pak.games) { pak.coverVersion += 1 }
                }
                // A Switch game's update and DLC, for its menu (read off the main thread; again after a file is
                // added: the notice changes then).
                .task(id: game.games.map(\.id).joined(separator: ",") + (notice ?? "")) {
                    let entries = game.games.filter { $0.system == .ns }
                    guard !entries.isEmpty else { return }
                    addOns = await Task.detached(priority: .utility) { () -> [String: SwitchAddOns.Installed] in
                        let installed = SwitchAddOns.installed()
                        guard !installed.isEmpty else { return [:] }
                        var byGame: [String: SwitchAddOns.Installed] = [:]
                        for e in entries {
                            if let id = SwitchAddOns.programId(RomLibrary.romURL(e)), let found = installed[id] { byGame[e.id] = found }
                        }
                        return byGame
                    }.value
                }
                // What players report about these games (Switch and 3DS).
                .task(id: game.games.map(\.id).joined(separator: ",")) {
                    let entries = game.games
                    await GameCompat.shared.refresh(entries)
                    // Simulator test (« -compatTest YES »): the first game's reports open by themselves.
                    if UserDefaults.standard.bool(forKey: "compatTest") {
                        try? await Task.sleep(for: .seconds(11))
                        compatFor = entries.first
                    }
                }
            if let line = notice {
                Text(line.uppercased())
                    .font(.pixel(12, bold: true))
                    .foregroundStyle(Color(hex: light ? "#9A5B00" : "#FFB703"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
          }
        }
        .background(page.ignoresSafeArea())
        .confirmationDialog(
            deleting.map { String(localized: "Delete \($0.title)?") } ?? "",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let entry = deleting { game.deleteGame(entry) }
                deleting = nil
            }
        } message: {
            Text("Its saves and save slots go too.")
        }
        .sheet(item: $compatFor) { GameCompatSheet(entry: $0) }
    }

    /// The symbol of one of the header's two buttons; the glass around it is the system's.
    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: 24, height: 24)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                // Straight back to the cartridges: the console under the grid never shows.
                appState.ejectCartridge(showingPowerOff: false)
            } label: {
                symbol("eject.fill")
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel("Eject")
            Spacer()
            Text(game.gameType.rawValue.uppercased())
                .font(.pixel(20, bold: true))
                .foregroundStyle(accentInk)
            Spacer()
            // One "more" button: the order of the games, the list, and the Switch's setup guide.
            GamePakLibraryMenu(game: game, sort: sort) { symbol("ellipsis") }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
        }
        // The page follows the system's look; the window itself stays dark.
        .environment(\.colorScheme, light ? .light : .dark)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// Adding games (and, for the Switch Pak, keys and firmware): a Liquid Glass pill as wide as the page, the
    /// plus on its left and what it adds beside it.
    private var addPill: some View {
        Button {
            NotificationCenter.default.post(name: RomLibrary.importRequested, object: nil)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .bold))
                Text(game.isSwitchPak ? String(localized: "ADD KEYS, FIRMWARE OR GAMES") : String(localized: "LOAD GAMES"))
                    .font(.pixel(12, bold: true))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .foregroundStyle(accentInk)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        // The page follows the system's look; the window itself stays dark.
        .environment(\.colorScheme, light ? .light : .dark)
    }

    private func tile(_ entry: RomEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            playTile(entry)
            // Under the game's name and when it was last played: how it runs for the players who tried it.
            if GameCompat.supports(entry) { compatButton(entry) }
        }
    }

    /// What players report about a game, under its tile: a dot in the colour of the most common answer, how many
    /// reports, and that answer; touched, it opens the reports (and the player's own answer).
    private func compatButton(_ entry: RomEntry) -> some View {
        let verdict = GameCompat.shared.verdict(for: entry)
        return Button {
            compatFor = entry
        } label: {
            HStack(spacing: 5) {
                if let verdict {
                    Circle().fill(verdict.status.color).frame(width: 9, height: 9)
                    Text(verbatim: "\(verdict.count) · \(verdict.status.title.uppercased())")
                } else {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 10, weight: .bold))
                    Text("COMPATIBILITY")
                }
            }
            .font(.pixel(9, bold: true))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(ink.opacity(0.85))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Capsule().fill(ink.opacity(light ? 0.07 : 0.1)))
            .overlay(Capsule().stroke(ink.opacity(0.16), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(verdict.map { "\(String(localized: "Compatibility")): \($0.status.title)" } ?? String(localized: "Compatibility"))
    }

    private func playTile(_ entry: RomEntry) -> some View {
        Button {
            game.play(entry)
        } label: {
            cover(badge: entry.system.badge, title: entry.title, color: Self.color(entry.system),
                  note: entry.lastPlayed.map { $0.formatted(.relative(presentation: .named)).uppercased() },
                  art: GamePakCovers.image(for: entry, version: coverVersion))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Play", systemImage: "play.fill") { game.play(entry) }
            // How the game runs for the players who tried it, and the player's own report.
            if GameCompat.supports(entry) {
                Button("Compatibility", systemImage: "checkmark.seal") { compatFor = entry }
            }
            Menu {
                Button("From Photos", systemImage: "photo.on.rectangle") { GamePakCoverPicker.pick(.photos, for: entry, game: game) }
                Button("From Files", systemImage: "folder") { GamePakCoverPicker.pick(.files, for: entry, game: game) }
                if GamePakCovers.image(for: entry, version: coverVersion) != nil {
                    Button("Remove Cover", systemImage: "xmark.square", role: .destructive) {
                        GamePakCovers.set(nil, for: entry)
                        AutoCovers.markTried(entry.id)
                        game.coverVersion += 1
                    }
                }
            } label: {
                Label("Change Cover", systemImage: "photo")
            }
            // A Switch game's update and DLC: picked in Files like a game (RetroFold tells which game a file is
            // for), and what is installed for this one.
            if entry.system == .ns {
                Button("Add Update", systemImage: "arrow.up.circle") {
                    NotificationCenter.default.post(name: RomLibrary.importRequested, object: nil)
                }
                Button("Add DLC", systemImage: "plus.rectangle.on.rectangle") {
                    NotificationCenter.default.post(name: RomLibrary.importRequested, object: nil)
                }
                if let installed = addOns[entry.id] {
                    Section("Installed") {
                        if let update = installed.update {
                            Button(String(localized: "Update: \(update)"), systemImage: "arrow.up.circle.fill") {}.disabled(true)
                        }
                        if installed.dlc > 0 {
                            // How many, and their versions (« DLC: 2 · v65536, v131072 »).
                            Button(String(localized: "DLC: \(installed.dlcLine)"), systemImage: "puzzlepiece.extension.fill") {}.disabled(true)
                        }
                    }
                }
            }
            // The game's save, to keep a copy in Files or to bring one in (from another device or emulator).
            Button("Export Save", systemImage: "square.and.arrow.up") { GamePakSavePicker.export(entry, game: game) }
            Button("Import Save", systemImage: "square.and.arrow.down") { GamePakSavePicker.importSave(for: entry, game: game) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
        }
        .accessibilityLabel("\(entry.title), \(entry.system.badge)")
    }

    /// Under a tile: the game's title, then when it was last played. Both keep their room when empty, so the rows
    /// of the grid stay level.
    private func captions(title: String, note: String?, color: Color? = nil) -> some View {
        // The room of a two-line title and its note, whatever the title: the rows of the grid stay level. The
        // note sits right under the title, also when the title takes one line.
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: " ")
                .font(.pixel(12, bold: true))
                .lineLimit(2, reservesSpace: true)
            Text(verbatim: " ")
                .font(.pixel(9))
                .lineLimit(1)
        }
        .hidden()
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased())
                    .font(.pixel(12, bold: true))
                    .foregroundStyle(color ?? ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                if let note {
                    Text(note)
                        .font(.pixel(9))
                        .foregroundStyle(faint)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 2)
    }

    /// A tile: the game's cover art (or the console's colour and name), with the title and when it was last
    /// played under it.
    private func cover(badge: String, title: String, color: Color, note: String?, art: UIImage? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let art {
                        // Covers close to square fill the tile; wide or tall ones show whole.
                        let shape = art.size.width / max(art.size.height, 1)
                        Image(uiImage: art)
                            .resizable()
                            .aspectRatio(contentMode: shape > 0.75 && shape < 1.34 ? .fill : .fit)
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    } else {
                        Text(badge)
                            .font(.pixel(30, bold: true))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(12)
                    }
                }
                .background {
                    if art != nil {
                        light ? Color.black.opacity(0.06) : Color.white.opacity(0.06)
                    } else {
                        LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ink.opacity(0.12), lineWidth: 1))
            captions(title: title, note: note)
        }
        .contentShape(Rectangle())
    }

    /// Each console's colour on its tiles.
    static func color(_ system: PakSystem) -> Color {
        switch system {
        case .gb: return Color(hex: "#6B8E23")
        case .gba: return Color(hex: "#5B4FCF")
        case .nds: return Color(hex: "#4A6A8A")
        case .nes: return Color(hex: "#B0303A")
        case .snes: return Color(hex: "#6C5B9E")
        case .sms: return Color(hex: "#2F5DA8")
        case .gg: return Color(hex: "#2E2E3A")
        case .md: return Color(hex: "#1F1F24")
        case .pce: return Color(hex: "#C2702A")
        case .psx: return Color(hex: "#5A6270")
        case .ns: return Color(hex: "#D8343F")
        case .n3ds: return Color(hex: "#A83236")
        }
    }
}

// MARK: - A cartridge's "more" menu

/// The "more" menu of a cartridge's games: their order, grid or list, and for the Switch the setup guide and what
/// is installed. The same on the grid of covers and, as a list, on the console (under its RETROFOLD name).
struct GamePakLibraryMenu<Mark: View>: View {
    @Environment(AppState.self) private var appState
    let game: GamePakGame
    /// The order of the games (passed in so the menu's tick follows a change).
    let sort: String
    @ViewBuilder var mark: () -> Mark
    /// Switch Pak: the installed firmware's version, once the engine has read it.
    @State private var firmware: String?

    var body: some View {
        Menu {
            Picker("Sort", selection: Binding(
                get: { sort },
                set: { value in
                    GamePakSettings.librarySort = value
                    game.reloadLibrary()
                    game.coverVersion += 1
                    NotificationCenter.default.post(name: GamePakGame.stateChanged, object: nil)
                }
            )) {
                Label("Last Played", systemImage: "clock").tag("recent")
                Label("A to Z", systemImage: "textformat").tag("name")
                Label("Last Added", systemImage: "calendar.badge.plus").tag("added")
            }
            Section {
                if GamePakSettings.libraryList {
                    Button("Show as a grid", systemImage: "square.grid.2x2") {
                        GamePakSettings.libraryList = false
                        NotificationCenter.default.post(name: GamePakGame.stateChanged, object: nil)
                    }
                } else {
                    Button("Show as a list", systemImage: "list.bullet") {
                        GamePakSettings.libraryList = true
                        NotificationCenter.default.post(name: GamePakGame.stateChanged, object: nil)
                    }
                }
                if game.isSwitchPak {
                    Button("How to Set Up", systemImage: "questionmark.circle") { game.openGuide() }
                }
            }
            if game.isSwitchPak {
                // What is installed for the Switch: the firmware's version and the keys' (rows to read).
                Section("Installed") {
                    Button(firmwareLine, systemImage: "cpu") {}.disabled(true)
                    Button {} label: {
                        // Two lines when the keys only tell their generation: the word whole, on the second one.
                        Label(keysLine.title, systemImage: "key")
                        if let more = keysLine.more { Text(more) }
                    }
                    .disabled(true)
                }
            }
            // As a list, the games are on the console's screen, with no button of their own to leave: back to
            // the cartridges from here (the grid has its eject button beside this menu).
            if GamePakSettings.libraryList {
                Section {
                    Button("Eject Cartridge", systemImage: "eject.fill") { appState.ejectCartridge() }
                }
            }
        } label: {
            mark()
        }
        .accessibilityLabel("More")
        // Read once per set of system files (a second or two, off the main thread); a game still closing
        // keeps the engine busy: tried again a little later.
        .task(id: game.isSwitchPak ? SwitchSystemFiles.versionStamp : "") {
            guard game.isSwitchPak else { return }
            firmware = SwitchSystemFiles.knownFirmwareVersion
            guard firmware == nil, SwitchSystemFiles.hasFirmware else { return }
            for _ in 0..<4 {
                firmware = await Task.detached(priority: .utility) { SwitchSystemFiles.readFirmwareVersion() }.value
                if firmware != nil || Task.isCancelled { return }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private var firmwareLine: String {
        guard SwitchSystemFiles.hasFirmware else { return String(localized: "Firmware: not installed") }
        guard let firmware else { return String(localized: "Firmware: installed") }
        return String(localized: "Firmware: \(firmware)")
    }

    /// « Keys: 19.0.0+ » on one line; keys newer than the versions RetroFold knows say « Keys: » then, on a line
    /// of its own, their generation.
    private var keysLine: (title: String, more: String?) {
        guard SwitchSystemFiles.hasKeys else { return (String(localized: "Keys: not installed"), nil) }
        guard let version = SwitchSystemFiles.keysVersion else { return (String(localized: "Keys: installed"), nil) }
        if version.first?.isNumber == true { return (String(localized: "Keys: \(version)"), nil) }
        return (String(localized: "Keys:", comment: "Switch keys, their version on the next line"), version)
    }
}

// MARK: - Players' compatibility reports

/// How a game runs, as the players who tried it say.
enum CompatStatus: String, CaseIterable, Sendable {
    case great, playable, broken

    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    var title: String {
        switch self {
        case .great: return String(localized: "Runs well", comment: "Compatibility report: the game runs well")
        case .playable: return String(localized: "Playable, with issues", comment: "Compatibility report")
        case .broken: return String(localized: "Doesn't run", comment: "Compatibility report: the game doesn't start or can't be played")
        }
    }

    var color: Color {
        switch self {
        case .great: return Color(hex: "#34C759")
        case .playable: return Color(hex: "#FFB703")
        case .broken: return Color(hex: "#FF453A")
        }
    }
}

/// What players report about their games (Switch and 3DS, where it changes from game to game and from iPhone
/// to iPhone), shared through RetroFold's server: a count by game and by device model. A game is known there by
/// a hash, never by its name; a report says nothing about who sent it, and is only sent when the player picks
/// an answer.
@MainActor @Observable
final class GameCompat {
    static let shared = GameCompat()

    /// By game key, then by device model: how many « runs well », « playable », « doesn't run ».
    private(set) var reports: [String: [String: [Int]]] = [:]
    /// Device models' names (« iPhone18,3 »: « iPhone 17 »), as the server gives them.
    private(set) var deviceNames: [String: String] = [:]
    /// Each game's key, by game id (worked out once, off the main thread).
    private(set) var keys: [String: String] = [:]
    /// The player's own reports, by game key.
    private(set) var sent: [String: String] = [:]
    @ObservationIgnored private var asked: (list: [String], at: Date)?

    private init() {
        sent = UserDefaults.standard.dictionary(forKey: "compat.mine") as? [String: String] ?? [:]
    }

    nonisolated static var server: String {
        UserDefaults.standard.string(forKey: "compatServer") ?? "https://api.padel-up.io/api/retrofold/compat/"
    }

    /// Apple's identifier of this device's model (« iPhone18,3 »).
    nonisolated static let device: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }()

    /// The consoles whose games don't all run (« -compatTest YES »: every console, for the simulator test).
    nonisolated static func supports(_ e: RomEntry) -> Bool {
        e.system == .ns || e.system == .n3ds || UserDefaults.standard.bool(forKey: "compatTest")
    }

    /// What the server knows the game by: a hash of the Switch game's id, or of the console and the title
    /// without what's in brackets (region, version). Reads the game file's header: not for the main thread.
    nonisolated static func key(of e: RomEntry) -> String {
        var name: String
        if e.system == .ns, let id = SwitchAddOns.programId(RomLibrary.romURL(e)) {
            name = "ns|" + String(format: "%016llx", id)
        } else {
            var title = e.title.lowercased()
            for pattern in ["\\([^)]*\\)", "\\[[^\\]]*\\]"] {
                title = title.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
            name = e.system.badge.lowercased() + "|" + String(title.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        }
        return SHA256.hash(data: Data(("retrofold-compat|" + name).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func myReport(for e: RomEntry) -> CompatStatus? {
        keys[e.id].flatMap { sent[$0] }.flatMap(CompatStatus.init(rawValue:))
    }

    /// A model's name: the server's, else the app's own for the models it knows, else Apple's identifier.
    func deviceName(_ id: String) -> String { deviceNames[id] ?? Self.knownNames[id] ?? id }
    private static let knownNames = ["iPhone19,4": "iPhone Duo"]

    /// The counts for a game, by device model. nil: no report yet (or not asked yet).
    func counts(for e: RomEntry) -> [String: [Int]]? { keys[e.id].flatMap { reports[$0] } }

    /// The most common answer and the number of reports: from this device's model when it has some, from
    /// every model otherwise. A tie goes to the less favourable answer.
    func verdict(for e: RomEntry) -> (status: CompatStatus, count: Int)? {
        guard let byDevice = counts(for: e) else { return nil }
        let rows = byDevice[Self.device].map { [$0] } ?? Array(byDevice.values)
        var totals = [0, 0, 0]
        for row in rows where row.count == 3 {
            for i in 0..<3 { totals[i] += row[i] }
        }
        let count = totals.reduce(0, +)
        guard count > 0, let most = totals.max(), let index = totals.lastIndex(of: most) else { return nil }
        return (CompatStatus.allCases[index], count)
    }

    /// Asks the server for these games' reports (at most every ten minutes for the same games, unless forced).
    func refresh(_ entries: [RomEntry], force: Bool = false) async {
        let wanted = entries.filter(Self.supports)
        guard !wanted.isEmpty else { return }
        await makeKeys(wanted)
        let list = wanted.compactMap { keys[$0.id] }.sorted()
        if !force, let asked, asked.list == list, Date().timeIntervalSince(asked.at) < 600 { return }
        guard let body = try? JSONSerialization.data(withJSONObject: ["games": list]),
              let answer = await Self.post("games/", body) else { return }
        asked = (list, Date())
        for key in list { reports[key] = answer.games[key] }
        if let names = answer.devices, !names.isEmpty { deviceNames = names }
    }

    /// Sends the player's answer for a game (in place of their earlier one). False: it couldn't be sent.
    func report(_ status: CompatStatus, for e: RomEntry) async -> Bool {
        await makeKeys([e])
        guard let key = keys[e.id] else { return false }
        var fields = ["game": key, "device": Self.device, "status": status.rawValue,
                      "app": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""]
        if let was = sent[key] { fields["was"] = was }
        guard let body = try? JSONSerialization.data(withJSONObject: fields),
              let answer = await Self.post("report/", body) else { return false }
        sent[key] = status.rawValue
        UserDefaults.standard.set(sent, forKey: "compat.mine")
        reports[key] = answer.games[key]
        if let names = answer.devices, !names.isEmpty { deviceNames = names }
        return true
    }

    private func makeKeys(_ entries: [RomEntry]) async {
        let missing = entries.filter { keys[$0.id] == nil }
        guard !missing.isEmpty else { return }
        let made = await Task.detached(priority: .utility) { missing.map { ($0.id, GameCompat.key(of: $0)) } }.value
        for (id, key) in made { keys[id] = key }
    }

    struct Answer: Decodable, Sendable {
        let games: [String: [String: [Int]]]
        let devices: [String: String]?
    }

    nonisolated private static func post(_ path: String, _ body: Data) async -> Answer? {
        guard let url = URL(string: server + path) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Answer.self, from: data)
    }
}

/// A game's compatibility: the player's own answer (three choices, one tap sends it) and what the other players
/// answered, by device model.
struct GameCompatSheet: View {
    let entry: RomEntry
    @Environment(\.dismiss) private var dismiss
    @State private var sending: CompatStatus?
    @State private var failed = false

    private var compat: GameCompat { GameCompat.shared }

    private struct Row: Identifiable {
        let id: String
        let name: String
        let counts: [Int]
        var total: Int { counts.reduce(0, +) }
    }

    private var rows: [Row] {
        let mine = GameCompat.device
        var list = (compat.counts(for: entry) ?? [:]).filter { $0.value.count == 3 }.map { device, counts in
            Row(id: device,
                name: device == "other" ? String(localized: "Other devices")
                    : device == mine ? String(localized: "\(compat.deviceName(device)) (yours)", comment: "Compatibility: the player's own device model")
                    : compat.deviceName(device),
                counts: counts)
        }
        list.sort { a, b in
            if (a.id == mine) != (b.id == mine) { return a.id == mine }
            return a.total != b.total ? a.total > b.total : a.name < b.name
        }
        if list.count > 1 {
            let all = (0..<3).map { i in list.reduce(0) { $0 + $1.counts[i] } }
            list.insert(Row(id: "all", name: String(localized: "All devices"), counts: all), at: 0)
        }
        return list
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(CompatStatus.allCases, id: \.self) { status in
                        Button {
                            send(status)
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(status.color).frame(width: 12, height: 12)
                                Text(status.title).foregroundStyle(Color.primary)
                                Spacer()
                                if sending == status {
                                    ProgressView()
                                } else if compat.myReport(for: entry) == status {
                                    Image(systemName: "checkmark").fontWeight(.semibold)
                                }
                            }
                        }
                        .disabled(sending != nil)
                    }
                } header: {
                    Text("HOW DOES IT RUN FOR YOU?")
                } footer: {
                    if failed {
                        Text("Couldn't send your report. Check your connection and try again.")
                    } else {
                        Text("Your report is anonymous. It is sent with your device model (\(compat.deviceName(GameCompat.device))) and the app's version, nothing else.")
                    }
                }
                Section("PLAYERS' REPORTS") {
                    if rows.isEmpty {
                        Text("No reports yet for this game. Be the first.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(row.name)
                            HStack(spacing: 16) {
                                ForEach(CompatStatus.allCases, id: \.self) { status in
                                    HStack(spacing: 5) {
                                        Circle().fill(status.color).frame(width: 9, height: 9)
                                        Text(verbatim: "\(row.counts[status.index])")
                                            .font(.subheadline)
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel("\(status.title): \(row.counts[status.index])")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await compat.refresh([entry], force: true) }
    }

    private func send(_ status: CompatStatus) {
        sending = status
        failed = false
        Task {
            let ok = await compat.report(status, for: entry)
            failed = !ok
            sending = nil
        }
    }
}

// MARK: - Covers from the libretro thumbnails (the cover art other emulators use)

/// Finds box art for games without a cover: the game is recognized by its CRC32 in the No-Intro lists of the
/// libretro database (else by its file name), and its box art comes from thumbnails.libretro.com. Each game is
/// looked up once; a cover the player removes doesn't come back.
enum AutoCovers {
    /// The libretro name of the console's lists and thumbnails.
    static func libretroSystem(_ e: RomEntry) -> String? {
        let gbc = (e.id as NSString).pathExtension.lowercased() == "gbc"
        switch e.system {
        case .gb: return gbc ? "Nintendo - Game Boy Color" : "Nintendo - Game Boy"
        case .gba: return "Nintendo - Game Boy Advance"
        case .nds: return "Nintendo - Nintendo DS"
        case .nes: return "Nintendo - Nintendo Entertainment System"
        case .snes: return "Nintendo - Super Nintendo Entertainment System"
        case .sms: return "Sega - Master System - Mark III"
        case .gg: return "Sega - Game Gear"
        case .md: return "Sega - Mega Drive - Genesis"
        case .pce: return "NEC - PC Engine - TurboGrafx 16"
        case .psx: return "Sony - PlayStation"
        case .n3ds: return "Nintendo - Nintendo 3DS"
        case .ns: return nil
        }
    }

    /// When each game was last looked up without a cover found (id → seconds since 1970). A game is looked up
    /// again after a week (the thumbnails keep growing), and never marked while offline. A new key in 1.0.11 (Switch covers), so
    /// the games looked up before (when a network hiccup counted as "no cover") get another go.
    private static let triedKey = "gamePak.coversTried.3"
    private static let retryAfter: TimeInterval = 7 * 24 * 3600
    static var tried: [String: Double] { UserDefaults.standard.dictionary(forKey: triedKey) as? [String: Double] ?? [:] }
    static func markTried(_ id: String) {
        var map = tried
        map[id] = Date().timeIntervalSince1970
        UserDefaults.standard.set(map, forKey: triedKey)
    }

    enum Lookup: Sendable { case found(Data), notFound, offline }

    /// Looks up covers for every game without one (the ones already in the library too); `found` runs for each one
    /// added. A cover the player picked is never replaced.
    @MainActor
    static func fetchMissing(_ games: [RomEntry], found: @escaping @MainActor () -> Void) async {
        let done = tried
        let now = Date().timeIntervalSince1970
        for e in games where GamePakCovers.image(for: e) == nil && now - (done[e.id] ?? 0) > retryAfter {
            let rom = RomLibrary.romURL(e)
            let title = e.title
            let result: Lookup
            if e.system == .ns {
                // The Switch: the game's eShop icon, found by its title id.
                result = await Task.detached(priority: .utility) { await switchIcon(rom: rom) }.value
            } else if let system = libretroSystem(e) {
                result = await Task.detached(priority: .utility) { await coverData(rom: rom, title: title, system: system) }.value
            } else {
                markTried(e.id)
                continue
            }
            switch result {
            case .found(let data):
                if GamePakCovers.image(for: e) == nil, GamePakCovers.set(data, for: e) { found() }
            case .notFound:
                markTried(e.id)
            case .offline:
                return // No network: the next visit tries again, for every game.
            }
        }
    }

    /// A Switch game's icon: its title id (from the game file, or its name) in the bundled list of eShop icons.
    private static func switchIcon(rom: URL) async -> Lookup {
        guard let id = SwitchAddOns.programId(rom), let hash = SwitchIcons.hash(for: id),
              let url = URL(string: "https://img-eshop.cdn.nintendo.net/i/\(hash).jpg") else { return .notFound }
        guard let (data, response) = try? await URLSession.shared.data(from: url) else { return .offline }
        return (response as? HTTPURLResponse)?.statusCode == 200 && data.count > 100 ? .found(data) : .notFound
    }

    /// A title boiled down for matching: "Pokemon - Emerald Version (USA, Europe)" and "pokemon emerald" agree.
    static func plainName(_ name: String) -> String {
        var t = name.lowercased()
            .replacingOccurrences(of: "\\s*[\\[(][^\\])]*[\\])]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "_", with: " ")
        for word in ["the ", ", the", " version"] { t = t.replacingOccurrences(of: word, with: " ") }
        return String(t.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// The box art's PNG: by the file's checksum in the console's list, by its name, then by the list's game with
    /// the same plain name (a USA, World or Europe release first).
    private static func coverData(rom: URL, title: String, system: String) async -> Lookup {
        var names: [String] = []
        let list = await noIntroNames(system)
        if let crc = crc32(of: rom), let name = list[crc] { names.append(name) }
        names.append(title)
        let plain = plainName(title)
        if !plain.isEmpty {
            let rank = { (n: String) -> Int in n.contains("(USA") ? 0 : n.contains("(World") ? 1 : n.contains("(Europe") ? 2 : 3 }
            let matches = Set(list.values.filter { plainName($0) == plain })
            names += matches.sorted { (rank($0), $0) < (rank($1), $1) }.prefix(3)
        }
        var reached = false
        var seen = Set<String>()
        for name in names {
            guard seen.insert(name).inserted else { continue }
            // libretro writes these characters as "_" in file names.
            let file = String(name.map { "&*/:`<>?\\|\"".contains($0) ? "_" : $0 })
            // The thumbnails' GitHub copy first (quick and always up), then libretro's own server.
            let repo = system.replacingOccurrences(of: " ", with: "_")
            for address in ["https://raw.githubusercontent.com/libretro-thumbnails/\(repo)/master/Named_Boxarts/",
                            "https://thumbnails.libretro.com/\(system)/Named_Boxarts/"] {
                guard let path = String(address.dropFirst(8) + file + ".png").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                      let url = URL(string: "https://" + path) else { continue }
                guard let (data, response) = try? await URLSession.shared.data(from: url) else { continue }
                reached = true
                if (response as? HTTPURLResponse)?.statusCode == 200, data.count > 100 { return .found(data) }
            }
        }
        return reached ? .notFound : .offline
    }

    /// CRC32 → game name, from the console's No-Intro list (downloaded once, then kept).
    private static func noIntroNames(_ system: String) async -> [String: String] {
        let cache = RomLibrary.folder.appendingPathComponent("covers/\(system).crc.json")
        if let data = try? Data(contentsOf: cache), let map = try? JSONDecoder().decode([String: String].self, from: data) {
            return map
        }
        let folder = system.hasPrefix("Sony") ? "redump" : "no-intro"
        guard let path = "libretro/libretro-database/master/metadat/\(folder)/\(system).dat"
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://raw.githubusercontent.com/" + path),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else { return [:] }
        var map: [String: String] = [:]
        var game: String?
        for line in text.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("name \""), let end = t.dropFirst(6).firstIndex(of: "\"") {
                game = String(t[t.index(t.startIndex, offsetBy: 6)..<end])
            } else if t.hasPrefix("rom ("), let game, let r = t.range(of: " crc ") {
                let crc = t[r.upperBound...].prefix(8).uppercased()
                if crc.count == 8 { map[crc] = game }
            }
        }
        try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let out = try? JSONEncoder().encode(map) { try? out.write(to: cache, options: .atomic) }
        return map
    }

    /// The file's CRC32 (NES: without its 16-byte iNES header, as No-Intro lists it), in hex; nil past 1 GB (read straight from the file, not loaded).
    private static func crc32(of url: URL) -> String? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count <= 1 << 30 else { return nil }
        var body = data[...]
        if data.count > 16, data.prefix(4) == Data([0x4E, 0x45, 0x53, 0x1A]) { body = data[16...] }
        var crc: UInt32 = 0xFFFF_FFFF
        body.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for byte in raw { crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        }
        return String(format: "%08X", crc ^ 0xFFFF_FFFF)
    }

    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }
}

/// The players' own cover art for their games: a picture per game, scaled down, kept next to the library.
@MainActor
enum GamePakCovers {
    private static var cache: [String: UIImage] = [:]
    private static var missing: Set<String> = []

    static func url(_ e: RomEntry) -> URL {
        RomLibrary.folder.appendingPathComponent("covers/" + e.id + ".jpg")
    }

    /// The game's cover, or nil; `version` only makes SwiftUI read it again after a change.
    static func image(for e: RomEntry, version: Int = 0) -> UIImage? {
        if let img = cache[e.id] { return img }
        if missing.contains(e.id) { return nil }
        guard let img = UIImage(contentsOfFile: url(e).path) else {
            missing.insert(e.id)
            return nil
        }
        cache[e.id] = img
        return img
    }

    /// Saves a new cover from the picture's data (nil removes it). False when the data isn't a picture.
    @discardableResult
    static func set(_ data: Data?, for e: RomEntry) -> Bool {
        let file = url(e)
        cache[e.id] = nil
        missing.remove(e.id)
        guard let data else {
            try? FileManager.default.removeItem(at: file)
            return true
        }
        guard let picture = UIImage(data: data) else { return false }
        // At most 600 points on the long side: sharp on a tile, small on disk.
        let scale = min(1, 600 / max(picture.size.width, picture.size.height, 1))
        let size = CGSize(width: max(1, (picture.size.width * scale).rounded()),
                          height: max(1, (picture.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            picture.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = small.jpegData(compressionQuality: 0.85) else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try jpeg.write(to: file, options: .atomic) } catch { return false }
        cache[e.id] = small
        return true
    }
}

/// Export Save and Import Save, from a game held down in the grid: Files opens to save a copy of the game's save
/// (a file or a folder, named after the game), or to pick the save that takes its place. Presented by UIKit and
/// kept alive here until Files closes, like the cover's picker.
@MainActor
final class GamePakSavePicker: NSObject, UIDocumentPickerDelegate {
    private static var current: GamePakSavePicker?
    private let entry: RomEntry
    private weak var game: GamePakGame?
    /// The copy handed to Files (nil when importing), removed once Files has closed.
    private var exported: URL?

    private init(entry: RomEntry, game: GamePakGame) {
        self.entry = entry
        self.game = game
    }

    static func export(_ entry: RomEntry, game: GamePakGame) {
        let picker = GamePakSavePicker(entry: entry, game: game)
        current = picker
        Task { @MainActor in
            // Copied off the main thread (a Switch save can be large).
            let copy = await Task.detached(priority: .userInitiated) { RomLibrary.exportableSave(of: entry) }.value
            guard let copy else {
                picker.game?.notice = String(localized: "THIS GAME HAS NO SAVE YET: PLAY IT AND SAVE FIRST")
                current = nil
                return
            }
            picker.exported = copy
            let controller = UIDocumentPickerViewController(forExporting: [copy], asCopy: true)
            controller.delegate = picker
            picker.present(controller)
        }
    }

    static func importSave(for entry: RomEntry, game: GamePakGame) {
        let picker = GamePakSavePicker(entry: entry, game: game)
        current = picker
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: [.item, .folder], asCopy: false)
        controller.allowsMultipleSelection = true
        controller.delegate = picker
        picker.present(controller)
    }

    /// Simulator test: the same path as picking a save in Files, without the Files screen.
    static func testImport(_ url: URL, for entry: RomEntry, game: GamePakGame) {
        let picker = GamePakSavePicker(entry: entry, game: game)
        current = picker
        picker.take([url])
    }

    private func present(_ controller: UIViewController) {
        // Once the long-press menu has closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            var top = window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            guard let top else { self.finish(nil); return }
            top.present(controller, animated: true)
        }
    }

    private func finish(_ message: String?) {
        if let message { game?.notice = message }
        if let exported { try? FileManager.default.removeItem(at: exported.deletingLastPathComponent()) }
        Self.current = nil
    }

    private func take(_ urls: [URL]) {
        if exported != nil {
            finish(urls.isEmpty ? nil : String(localized: "SAVE EXPORTED"))
            return
        }
        guard !urls.isEmpty else { finish(nil); return }
        game?.notice = String(localized: "IMPORTING SAVE…")
        // The game the save is for is the one picked in the grid (A plays it).
        game?.select(entry)
        let target = entry
        Task { @MainActor in
            let message = await Task.detached(priority: .userInitiated) { RomLibrary.importSave(urls, for: target) }.value
            self.finish(message)
        }
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        MainActor.assumeIsolated { take(urls) }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        MainActor.assumeIsolated { finish(nil) }
    }
}

/// Photos or Files for a game's cover, presented by UIKit and kept alive here until the picture arrives:
/// the grid can redraw or go away meanwhile without losing which game the cover is for.
@MainActor
final class GamePakCoverPicker: NSObject, PHPickerViewControllerDelegate, UIDocumentPickerDelegate {
    enum Source { case photos, files }

    private static var current: GamePakCoverPicker?
    private let entry: RomEntry
    private weak var game: GamePakGame?

    private init(entry: RomEntry, game: GamePakGame) {
        self.entry = entry
        self.game = game
    }

    static func pick(_ source: Source, for entry: RomEntry, game: GamePakGame) {
        let picker = GamePakCoverPicker(entry: entry, game: game)
        current = picker
        let controller: UIViewController
        switch source {
        case .photos:
            var config = PHPickerConfiguration()
            config.filter = .images
            config.selectionLimit = 1
            let p = PHPickerViewController(configuration: config)
            p.delegate = picker
            controller = p
        case .files:
            let p = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
            p.delegate = picker
            controller = p
        }
        // Once the long-press menu has closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard let top = topController() else { current = nil; return }
            top.present(controller, animated: true)
        }
    }

    /// Simulator test: the same path as picking a picture in Files, without the Files screen.
    static func testPick(_ url: URL, for entry: RomEntry, game: GamePakGame) {
        let picker = GamePakCoverPicker(entry: entry, game: game)
        current = picker
        picker.documentPicker(UIDocumentPickerViewController(forOpeningContentTypes: [.image]), didPickDocumentsAt: [url])
    }

    private static func topController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    private func finish(_ data: Data?) {
        if let data {
            if GamePakCovers.set(data, for: entry) {
                game?.coverVersion += 1
            } else {
                game?.notice = String(localized: "THIS IMAGE CAN'T BE USED AS A COVER")
            }
        }
        Self.current = nil
    }

    nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        // Handed to the main thread, which is where this is called and the only place it's used.
        nonisolated(unsafe) let chosen = results.first?.itemProvider
        MainActor.assumeIsolated {
            picker.dismiss(animated: true)
            guard let provider = chosen else { finish(nil); return }
            // Any picture format the phone reads (HEIC, PNG, JPEG…), as an image, then saved as a JPEG.
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let data = (object as? UIImage)?.jpegData(compressionQuality: 0.9)
                DispatchQueue.main.async { MainActor.assumeIsolated { self.finish(data) } }
            }
        }
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        MainActor.assumeIsolated {
            guard let url = urls.first else { finish(nil); return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            finish(try? Data(contentsOf: url))
        }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        MainActor.assumeIsolated { finish(nil) }
    }
}

/// Switch title ids and their eShop icons (SwitchIcons.bin: sorted 40-byte records, a little-endian title id then
/// the icon's 32-byte name), made from the public titledb list.
enum SwitchIcons {
    private static let table: Data = {
        guard let url = Bundle.main.url(forResource: "SwitchIcons", withExtension: "bin") else { return Data() }
        return (try? Data(contentsOf: url, options: .mappedIfSafe)) ?? Data()
    }()

    /// The icon's name (64 hex digits) for a game's title id.
    static func hash(for titleId: UInt64) -> String? {
        let table = table
        var low = 0, high = table.count / 40 - 1
        while low <= high {
            let mid = (low + high) / 2
            let at = table.startIndex + mid * 40
            let id = (0..<8).reduce(UInt64(0)) { $0 | UInt64(table[at + $1]) << (8 * UInt64($1)) }
            if id == titleId {
                return table[(at + 8)..<(at + 40)].map { String(format: "%02x", $0) }.joined()
            }
            if id < titleId { low = mid + 1 } else { high = mid - 1 }
        }
        return nil
    }
}

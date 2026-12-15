// GamePakScreens.swift
// RetroCartridge
//
// The Game Pak's touch screen (DS) on the console, and the full-screen view
// used while a game controller is connected.

import SwiftUI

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

/// With a game controller, the game fills the display (no console around it). The console underneath keeps
/// running the game; this only draws it bigger.
struct GamePakFullScreenHost: View {
    @Environment(AppState.self) private var appState
    @Environment(PostureManager.self) private var postureManager

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            if let pak = appState.activeGame as? GamePakGame, pak.gameState == .playing,
               !postureManager.isCompactWidth, !appState.isEjecting {
                if pak.isDS || pak.usesFullPad {
                    // DS: both screens over the whole open Duo. Super Nintendo, Mega Drive, PlayStation: one screen
                    // with a full pad. On-screen buttons unless a controller is connected.
                    GamePakDSScreen(game: pak, showsButtons: !GamePakGame.hasController)
                        .transition(.opacity)
                } else if GamePakGame.hasController {
                    GamePakFullScreen(game: pak)
                        .transition(.opacity)
                }
            }
        }
    }
}

private struct GamePakFullScreen: View {
    let game: GamePakGame

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { [date = timeline.date] context, size in
                _ = date
                game.render(context: &context, size: size)
            }
        }
        .overlay {
            if game.acceptsTouch { GamePakTouchLayer(game: game) }
        }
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

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.4)) { _ in
            if let pak = appState.activeGame as? GamePakGame, pak.gameState == .menu, pak.guidePage == nil,
               appState.isGameActive, !postureManager.isCompactWidth, !appState.isEjecting {
                if GamePakSettings.libraryList {
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                GamePakSettings.libraryList = false
                            } label: {
                                Label("GRID", systemImage: "square.grid.2x2.fill")
                                    .font(.pixel(12, bold: true))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(Capsule().fill(Color.black.opacity(0.55)))
                            }
                        }
                        Spacer()
                    }
                    .padding(.top, 12)
                    .padding(.horizontal, 16)
                } else {
                    GamePakLibraryGrid(game: pak)
                        .transition(.opacity)
                }
            }
        }
    }
}

private struct GamePakLibraryGrid: View {
    let game: GamePakGame
    @Environment(AppState.self) private var appState
    @State private var deleting: RomEntry?

    private var accent: Color { Color(hex: game.gameType.cartridgeColorHex) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let line = game.notice ?? game.switchMissing {
                Text(line.uppercased())
                    .font(.pixel(12, bold: true))
                    .foregroundStyle(Color(hex: "#FFB703"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)], spacing: 14) {
                    addTile
                    ForEach(game.games) { entry in tile(entry) }
                    ForEach(game.switchGames, id: \.titleId) { g in
                        Button { SwitchBridge.play(g) } label: {
                            cover(badge: "NS", title: g.titleName, color: Self.color(.ns), note: String(localized: "SWITCH APP"))
                        }
                        .buttonStyle(.plain)
                    }
                    if game.isSwitchPak {
                        Button { game.openGuide() } label: {
                            cover(badge: "?", title: String(localized: "HOW TO SET UP"), color: accent.opacity(0.5), note: nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
        .background(Color(hex: "#0B0D10").ignoresSafeArea())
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
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                appState.ejectCartridge()
            } label: {
                Image(systemName: "eject.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .accessibilityLabel("Eject")
            Spacer()
            Text(game.gameType.rawValue.uppercased())
                .font(.pixel(20, bold: true))
                .foregroundStyle(accent)
            Spacer()
            Button {
                GamePakSettings.libraryList = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .accessibilityLabel("Show as a list")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var addTile: some View {
        Button {
            NotificationCenter.default.post(name: RomLibrary.importRequested, object: nil)
        } label: {
            Color.clear
            .aspectRatio(0.8, contentMode: .fit)
            .overlay {
                VStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.system(size: 30, weight: .bold))
                    Text(game.isSwitchPak ? String(localized: "ADD KEYS, FIRMWARE OR GAMES") : String(localized: "LOAD GAMES"))
                        .font(.pixel(11, bold: true))
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(accent)
                .padding(14)
            }
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(accent.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
            )
        }
        .buttonStyle(.plain)
    }

    private func tile(_ entry: RomEntry) -> some View {
        Button {
            game.play(entry)
        } label: {
            cover(badge: entry.system.badge, title: entry.title, color: Self.color(entry.system),
                  note: entry.lastPlayed.map { $0.formatted(.relative(presentation: .named)).uppercased() })
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Play", systemImage: "play.fill") { game.play(entry) }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
        }
        .accessibilityLabel("\(entry.title), \(entry.system.badge)")
    }

    /// A tile: the console's colour, its name big, the game's title under it.
    private func cover(badge: String, title: String, color: Color, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            Text(badge)
                .font(.pixel(30, bold: true))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Spacer(minLength: 0)
            Text(title.uppercased())
                .font(.pixel(12, bold: true))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if let note {
                Text(note)
                    .font(.pixel(9))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aspectRatio(0.8, contentMode: .fit)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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

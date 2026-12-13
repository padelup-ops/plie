// GamePakCheatsView.swift
// RetroCartridge
//
// The cheat codes of a Game Pak game, opened from the pause menu (GAME OPTIONS,
// CHEATS): the player types their own codes (Game Genie, GameShark, Action
// Replay, Code Breaker…), switches each on or off, and deletes them. They
// apply as soon as the game resumes, and are kept with the game.

import SwiftUI

struct GamePakCheatsView: View {
    let game: RomEntry
    @Environment(\.dismiss) private var dismiss
    @State private var cheats: [GamePakCheat] = []
    @State private var name = ""
    @State private var code = ""

    private let phosphor = Color(hex: "#9CFFB8")

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField(String(localized: "Name (optional)"), text: $name)
                        .textInputAutocapitalization(.words)
                    TextField(String(localized: "Code, e.g. 010138CD or 00A-17B-C49"), text: $code, axis: .vertical)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .lineLimit(1...4)
                    Button {
                        add()
                    } label: {
                        Label(String(localized: "Add code"), systemImage: "plus.circle.fill")
                    }
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("New code")
                } footer: {
                    Text("Game Genie, GameShark, Action Replay or Code Breaker codes for this game's console. Several codes for one cheat: one per line.")
                }

                if !cheats.isEmpty {
                    Section("Codes") {
                        ForEach($cheats) { $cheat in
                            Toggle(isOn: $cheat.enabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cheat.name.isEmpty ? String(localized: "Cheat") : cheat.name)
                                    Text(cheat.lines.joined(separator: " "))
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .tint(phosphor)
                        }
                        .onDelete { cheats.remove(atOffsets: $0) }
                    }
                }
            }
            .navigationTitle(String(localized: "Cheats"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text(game.title).font(.headline).lineLimit(1)
                }
            }
        }
        .onAppear { cheats = GamePakCheats.list(game.id) }
        .onChange(of: cheats) { _, new in GamePakCheats.save(new, for: game.id) }
        .preferredColorScheme(.dark)
    }

    private func add() {
        let cheat = GamePakCheat(name: name.trimmingCharacters(in: .whitespaces), code: code)
        guard !cheat.lines.isEmpty else { return }
        cheats.append(cheat)
        name = ""
        code = ""
    }
}

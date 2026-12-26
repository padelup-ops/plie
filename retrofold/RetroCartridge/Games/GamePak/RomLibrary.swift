// RomLibrary.swift
// RetroCartridge
//
// The player's own games (Game Boy to PlayStation), imported from Files.
// RetroFold ships no games: each file is copied into the app's private
// storage, with the cartridge's battery save and a snapshot to pick up where
// the player left off.

import Foundation
import UIKit
import UniformTypeIdentifiers
import GBCore

struct RomEntry: Codable, Identifiable, Equatable, Sendable {
    /// The file name in the library folder.
    let id: String
    /// The title from the cartridge header, or the file name.
    var title: String
    var added: Date
    var lastPlayed: Date?

    /// Which console the game is for (from the file's extension in the library).
    var system: PakSystem {
        switch (id as NSString).pathExtension {
        case "gba": return .gba
        case "nds": return .nds
        case "nes": return .nes
        case "sfc": return .snes
        case "sms", "sg": return .sms
        case "gg": return .gg
        case "md": return .md
        case "pce": return .pce
        case "chd", "pbp", "bin", "iso", "img": return .psx
        case "nsp", "xci", "nro": return .ns
        case "3ds", "cci", "cxi", "3dsx": return .n3ds
        default: return .gb
        }
    }
}

enum PakSystem: String {
    case gb, gba, nds, nes, snes, sms, gg, md, pce, psx, ns, n3ds

    /// A console of RetroFold Pro (the others play free, without limit).
    var needsPro: Bool { self == .nds || self == .psx || self == .ns || self == .n3ds }

    /// The short name shown in the library.
    var badge: String {
        switch self {
        case .gb: return "GB"
        case .gba: return "GBA"
        case .nds: return "DS"
        case .nes: return "NES"
        case .snes: return "SNES"
        case .sms: return "SMS"
        case .gg: return "GG"
        case .md: return "MD"
        case .pce: return "PCE"
        case .psx: return "PS1"
        case .ns: return "SWITCH"
        case .n3ds: return "3DS"
        }
    }

    /// The libretro core's framework inside the app (Game Boy runs on SameBoy, linked in).
    var coreName: String? {
        switch self {
        case .gb: return nil
        case .gba: return "MGBACore"
        case .nds: return "MelonDSCore"
        case .nes: return "FCEUmmCore"
        case .snes: return "BsnesCore"
        case .sms, .gg: return "GearsystemCore"
        case .md: return "ClownMDCore"
        case .pce: return "PCEFastCore"
        case .psx: return "PCSXCore"
        case .ns: return nil
        case .n3ds: return "AzaharCore"
        }
    }

    /// The core is inside this build of the app.
    var isInstalled: Bool {
        guard let name = coreName else { return self == .gb }
        guard let dir = Bundle.main.privateFrameworksURL else { return false }
        return FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(name).framework/\(name)").path)
    }

    /// The console's folder in the Files app (Game Boy Color games by their .gbc files).
    func folderName(ext: String) -> String {
        switch self {
        case .gb: return ext.lowercased() == "gbc" ? "Game Boy Color" : "Game Boy"
        case .gba: return "Game Boy Advance"
        case .nds: return "DS"
        case .nes: return "NES"
        case .snes: return "Super NES"
        case .sms: return "Master System"
        case .gg: return "Game Gear"
        case .md: return "Mega Drive"
        case .pce: return "PC Engine"
        case .psx: return "PlayStation"
        case .ns: return "Switch"
        case .n3ds: return "3DS"
        }
    }

    /// Consoles whose games use more than A, B, START and SELECT: on the open Duo they get the full pad.
    var needsFullPad: Bool { self == .snes || self == .md || self == .psx || self == .ns || self == .n3ds }

    /// The picture's usual size before the first frame (the core gives the real one).
    var startSize: CGSize {
        switch self {
        case .gb: return CGSize(width: 160, height: 144)
        case .gba: return CGSize(width: 240, height: 160)
        case .nds: return CGSize(width: 256, height: 384)
        case .gg: return CGSize(width: 160, height: 144)
        case .nes, .snes, .sms, .md, .pce: return CGSize(width: 256, height: 224)
        case .psx: return CGSize(width: 320, height: 240)
        case .ns: return CGSize(width: 1280, height: 720)
        case .n3ds: return CGSize(width: 400, height: 480)
        }
    }

    /// The label printed on each button, in the console's own names (nil: the console doesn't have it).
    func label(_ b: PakButton) -> String? {
        switch (self, b) {
        case (_, .up), (_, .down), (_, .left), (_, .right): return ""
        case (.psx, .a): return "○"
        case (.psx, .b): return "✕"
        case (.psx, .x): return "△"
        case (.psx, .y): return "□"
        case (.psx, .l): return "L1"
        case (.psx, .r): return "R1"
        case (.psx, .l2): return "L2"
        case (.psx, .r2): return "R2"
        case (.psx, .select): return "SELECT"
        case (.ns, .l2): return "ZL"
        case (.ns, .r2): return "ZR"
        case (.ns, .start): return "+"
        case (.ns, .select): return "−"
        case (.ns, _): return b.defaultLabel
        case (.n3ds, .l2): return "ZL"
        case (.n3ds, .r2): return "ZR"
        case (.n3ds, _): return b.defaultLabel
        case (.psx, .start), (.md, .start): return "START"
        case (.md, .y): return "A"
        case (.md, .b): return "B"
        case (.md, .a): return "C"
        case (.md, .l): return "X"
        case (.md, .x): return "Y"
        case (.md, .r): return "Z"
        case (.md, .select): return "MODE"
        case (.pce, .a): return "I"
        case (.pce, .b): return "II"
        case (.pce, .select): return "SELECT"
        case (.pce, .start): return "RUN"
        case (.sms, .b), (.gg, .b): return "1"
        case (.sms, .a), (.gg, .a): return "2"
        case (.sms, .start): return "PAUSE"
        case (.gg, .start): return "START"
        case (.nes, .a): return "A"
        case (.nes, .b): return "B"
        case (.nes, .select): return "SELECT"
        case (.nes, .start): return "START"
        case (.snes, .l2), (.snes, .r2), (.nds, .l2), (.nds, .r2), (.gba, .l2), (.gba, .r2): return nil
        case (.snes, _), (.nds, _): return b.defaultLabel
        case (.gba, .x), (.gba, .y): return nil
        case (.gba, _), (.gb, .a), (.gb, .b), (.gb, .start), (.gb, .select): return b.defaultLabel
        default: return nil
        }
    }
}

extension PakButton {
    /// The SNES / DS name of the button.
    var defaultLabel: String {
        switch self {
        case .up, .down, .left, .right: return ""
        case .a: return "A"
        case .b: return "B"
        case .x: return "X"
        case .y: return "Y"
        case .l: return "L"
        case .r: return "R"
        case .l2: return "L2"
        case .r2: return "R2"
        case .start: return "START"
        case .select: return "SELECT"
        case .l3: return "L3"
        case .r3: return "R3"
        }
    }
}

enum RomLibrary {
    /// Asked by the Game Pak when the player picks "Load a game".
    static let importRequested = Notification.Name("RetroFold.importROM")
    /// Sent after a file was added, with the entry's id as the object when it is the only one: the game joins the
    /// library, selected. It doesn't start (the tests start theirs: "play" in the user info).
    static let imported = Notification.Name("RetroFold.romImported")

    /// Any file or folder: Files greys out what it doesn't know, and game files often have no registered type.
    /// The import itself checks each file.
    static var contentTypes: [UTType] { [.item, .folder] }

    static let romExtensions: Set<String> = ["gb", "gbc", "cgb", "sgb", "dmg", "gba", "agb", "nds", "nes", "sfc", "smc", "swc", "fig",
                                             "sms", "gg", "sg", "md", "gen", "bin", "pce", "chd", "pbp", "iso", "img", "3dsx"]

    /// What an import did, for the Game Pak screen.
    struct Outcome: Sendable {
        var added: [RomEntry] = []
        var skipped = 0
        /// Switch system files added (keys, firmware), or why they weren't.
        var notes: [String] = []
        var message: String? {
            if added.isEmpty, !notes.isEmpty { return notes.joined(separator: " · ") }
            if added.isEmpty {
                return String(localized: "NO GAME FOUND IN THESE FILES")
            }
            if added.count == 1 && skipped == 0 { return nil }
            return String(localized: "\(added.count) GAMES ADDED")
        }
    }

    // MARK: - RetroFold in the Files app

    private static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    /// Before 1.0.12, games were dropped here. What's still in it is taken in, then the folder goes: games are
    /// dropped in Games (or in a console's folder there), saves in Saves.
    static var dropFolder: URL { documents.appendingPathComponent("Add Games", isDirectory: true) }
    /// A copy of each game's save, kept up to date; a save the player puts there becomes the game's.
    static var savesFolder: URL { documents.appendingPathComponent("Saves", isDirectory: true) }

    /// The game being played (its save can't be replaced under it). Main thread writes, any thread reads.
    nonisolated(unsafe) static var running: String?

    private static func inode(_ url: URL) -> UInt64? {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    /// Not a file still being copied in.
    private static func settled(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            .map { Date().timeIntervalSince($0) > 3 } ?? true
    }

    /// Files dropped in Games that didn't turn out to be games ("path|size"): not read again at every launch.
    private static let dropsTriedKey = "gamePak.dropsTried"

    /// Takes in the games the player put in Games (or in a console's folder there, like Games › Switch) in the Files
    /// app, then removes the dropped files: each game shows up again under its console, by its name. Nil when
    /// there's nothing new.
    static func importDropFolder() -> Outcome? {
        let fm = FileManager.default
        for dir in [gamesFolder, savesFolder] where !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        func contents(_ dir: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                         options: [.skipsHiddenFiles])) ?? []
        }
        func isFolder(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        // The old Add Games folder: whatever is in it (files or folders).
        var items = contents(dropFolder).filter(settled)
        // Games and its console folders: the files that aren't the library's own (RetroFold's links share their
        // file with the library, whatever the player renamed them to).
        let own = Set(entries().compactMap { inode(romURL($0)) })
        var tried = Set(UserDefaults.standard.stringArray(forKey: dropsTriedKey) ?? [])
        func mark(_ url: URL) -> String {
            "\(url.lastPathComponent)|\((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)"
        }
        for dir in [gamesFolder] + contents(gamesFolder).filter(isFolder) {
            for f in contents(dir) where !isFolder(f) && settled(f) {
                guard let number = inode(f), !own.contains(number), !tried.contains(mark(f)) else { continue }
                items.append(f)
            }
        }
        defer {
            // Add Games, once empty, goes for good.
            if fm.fileExists(atPath: dropFolder.path), contents(dropFolder).isEmpty { try? fm.removeItem(at: dropFolder) }
        }
        guard !items.isEmpty else { return nil }
        var out = Outcome()
        var saves = 0
        for url in items.filter({ ["sav", "srm"].contains($0.pathExtension.lowercased()) }) {
            if restoreSave(url) { saves += 1; try? fm.removeItem(at: url) } else { tried.insert(mark(url)) }
        }
        for url in items where !["sav", "srm"].contains(url.pathExtension.lowercased()) {
            let before = (out.added.count, out.notes.count)
            out = merge(out, importAll([url]))
            if (out.added.count, out.notes.count) != before { try? fm.removeItem(at: url) } else { tried.insert(mark(url)) }
        }
        UserDefaults.standard.set(Array(tried.suffix(300)), forKey: dropsTriedKey)
        if saves > 0 { out.notes.append(String(localized: "\(saves) SAVES ADDED FROM FILES")) }
        guard !out.added.isEmpty || !out.notes.isEmpty else { return nil }
        return out
    }

    private static func merge(_ a: Outcome, _ b: Outcome) -> Outcome {
        var o = a
        o.added += b.added
        o.skipped += b.skipped
        o.notes += b.notes
        return o
    }

    /// A save file named after one of the games (its file name, its title, or the name RetroFold backs it up
    /// under): it becomes that game's save. The game picks it up the next time it starts.
    private static func restoreSave(_ url: URL) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent.lowercased()
        guard let entry = entries().first(where: {
            ($0.id as NSString).deletingPathExtension.lowercased() == name
                || $0.title.lowercased() == name
                || backupName($0).lowercased() == name || oldBackupName($0).lowercased() == name
        }), entry.id != running, let data = try? Data(contentsOf: url), !data.isEmpty else { return false }
        try? FileManager.default.removeItem(at: stateURL(entry))
        return (try? data.write(to: batteryURL(entry), options: .atomic)) != nil
    }

    /// A game's name in the Files app (its file in Games, its save in Saves): its title, nothing added. The
    /// console is the folder it is in.
    private static func backupName(_ e: RomEntry) -> String {
        e.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: " ")
    }

    /// The name used up to 1.0.17, with the console's short name after the title (« Game (SWITCH) »).
    private static func oldBackupName(_ e: RomEntry) -> String { "\(backupName(e)) (\(e.system.badge))" }

    /// A save still under its old name in Saves takes the game's plain name (once), and the record of what
    /// RetroFold wrote there follows it: the copy is still RetroFold's own, not a save put there by the player.
    private static func renameOldSave(of e: RomEntry) {
        let fm = FileManager.default
        let dir = savesFolder(for: e)
        for ext in [".sav", ""] {
            let from = dir.appendingPathComponent(oldBackupName(e) + ext), to = dir.appendingPathComponent(backupName(e) + ext)
            guard fm.fileExists(atPath: from.path) else { continue }
            // A Switch game's folder made empty under the new name before this ran gives way.
            if ext.isEmpty, let inside = try? fm.contentsOfDirectory(atPath: to.path), inside.allSatisfy({ $0.hasPrefix(".") }) {
                try? fm.removeItem(at: to)
            }
            guard !fm.fileExists(atPath: to.path), (try? fm.moveItem(at: from, to: to)) != nil else { continue }
            SavesSeen.moved(from: from, to: to)
        }
    }

    /// The consoles' folders that were in Saves when the pass over the library began (nil outside a pass). A save
    /// missing from a folder that is still there was deleted by the player; a whole console's folder gone (or
    /// Saves itself) is not taken as that many saves to delete: its copies come back.
    nonisolated(unsafe) private static var consolesInSaves: Set<String>?

    /// The player's games as the Files app shows them: On My iPhone › RetroFold › Games › (console) › (game).
    static var gamesFolder: URL { documents.appendingPathComponent("Games", isDirectory: true) }
    /// The links made there, so the ones for deleted games go too (and nothing the player put there).
    private static var filesAppManifest: URL { folder.appendingPathComponent("files-app.json") }

    /// The games that have had their link in Games (by id): one whose link is gone was deleted there by the player.
    private static var filesAppLinked: URL { folder.appendingPathComponent("files-app-linked.json") }
    /// One pass at a time (RetroFold opening, games added, a game deleted).
    private static let filesAppLock = NSLock()

    /// Shows every game in Games (a hard link to the library's own file: no second copy, no extra space) and
    /// every game's save in Saves; a save the player changed there goes into its game. A game the player deleted
    /// from Games in the Files app leaves the library too (its saves stay: adding the game again finds them).
    /// Run when RetroFold opens and after games are added or deleted.
    /// - Returns: How many games left the library because the player deleted them in the Files app.
    @discardableResult
    static func syncFilesApp() -> Int {
        filesAppLock.lock()
        defer { filesAppLock.unlock() }
        let fm = FileManager.default
        let made = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: filesAppManifest))) ?? [])
        let linkedBefore = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: filesAppLinked))) ?? [])
        // Every file in Games by the file it really is: a link the player renamed or moved there is still the game.
        var inGames: [UInt64: String] = [:]
        if let walker = fm.enumerator(at: gamesFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for case let file as URL in walker { if let number = inode(file) { inGames[number] = file.path } }
        }
        var wanted: [String] = []
        var linked: [String] = []
        var deleted = 0
        consolesInSaves = Set((try? fm.contentsOfDirectory(atPath: savesFolder.path)) ?? [])
        defer { consolesInSaves = nil }
        for e in entries() {
            let ext = (e.id as NSString).pathExtension
            let dir = gamesFolder.appendingPathComponent(e.system.folderName(ext: ext), isDirectory: true)
            var link = dir.appendingPathComponent(backupName(e) + "." + ext)
            // Two games with one title keep apart.
            if wanted.contains(link.path) { link = dir.appendingPathComponent(backupName(e) + " " + String(e.id.prefix(6)) + "." + ext) }
            if !fm.fileExists(atPath: link.path) {
                // Only a link seen in place before counts as deleted (never one that couldn't be made).
                let hadLink = linkedBefore.contains(e.id)
                if let number = inode(romURL(e)), let moved = inGames[number] {
                    // Renamed or moved inside Games: that file is the game's place there now. One still under the
                    // name RetroFold gave it up to 1.0.17 (« Game (SWITCH).nsp ») takes its plain name.
                    let was = URL(fileURLWithPath: moved)
                    let oldNames = [oldBackupName(e) + "." + ext, oldBackupName(e) + " " + String(e.id.prefix(6)) + "." + ext]
                    if !oldNames.contains(was.lastPathComponent) || (try? fm.moveItem(at: was, to: link)) == nil { link = was }
                } else if hadLink {
                    // Its link is gone: the player deleted the game in the Files app. Not under a running game.
                    if running == e.id {
                        linked.append(e.id)
                    } else {
                        forget(e, keepingSaves: true)
                        deleted += 1
                        GamePakLog.write("deleted in Files: \(e.title)")
                    }
                    continue
                } else {
                    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    try? fm.linkItem(at: romURL(e), to: link)
                }
            }
            wanted.append(link.path)
            if fm.fileExists(atPath: link.path) { linked.append(e.id) }
            takeInBatterySave(for: e)
            if let data = try? Data(contentsOf: batteryURL(e)), !data.isEmpty { backUpSave(data, for: e) }
            mirrorSaveFolder(of: e)
        }
        for path in made.subtracting(wanted) { try? fm.removeItem(atPath: path) }
        // No empty folder stays in Games (a console whose last game went): games are dropped in Games itself, or in
        // a console's folder made by hand.
        for dir in (try? fm.contentsOfDirectory(at: gamesFolder, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            where (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                && ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? ["x"]).filter({ $0 != ".DS_Store" }).isEmpty {
            try? fm.removeItem(at: dir)
        }
        if let data = try? JSONEncoder().encode(wanted) { try? data.write(to: filesAppManifest, options: .atomic) }
        if let data = try? JSONEncoder().encode(linked) { try? data.write(to: filesAppLinked, options: .atomic) }
        SavesSeen.finishPass()
        return deleted
    }

    /// Simulator test (« -gamepakSaveTest YES »): the first game's names in the Files app, the names of 1.0.17 put
    /// back and renamed, a whole console's folder deleted in Saves (the save stays), then the save alone (it goes).
    static func filesTest() -> String {
        guard let e = entries().first else { return "no game" }
        let fm = FileManager.default
        func names(_ dir: URL) -> [String] {
            ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        }
        func kept() -> Int { (try? Data(contentsOf: batteryURL(e)))?.count ?? -1 }
        let ext = (e.id as NSString).pathExtension
        let gamesDir = gamesFolder.appendingPathComponent(e.system.folderName(ext: ext), isDirectory: true)
        let savesDir = savesFolder(for: e)
        try? Data(repeating: 0x33, count: 2048).write(to: batteryURL(e))
        syncFilesApp()
        var out = ["games \(names(gamesDir)) saves \(names(savesDir))"]
        let sav = savesDir.appendingPathComponent(backupName(e) + ".sav")
        let oldSav = savesDir.appendingPathComponent(oldBackupName(e) + ".sav")
        let link = gamesDir.appendingPathComponent(backupName(e) + "." + ext)
        try? fm.moveItem(at: sav, to: oldSav)
        SavesSeen.moved(from: sav, to: oldSav)
        try? fm.moveItem(at: link, to: gamesDir.appendingPathComponent(oldBackupName(e) + "." + ext))
        let old = "\(names(gamesDir)) \(names(savesDir))"
        syncFilesApp()
        out.append("old names \(old) -> \(names(gamesDir)) \(names(savesDir)), save kept \(kept())")
        try? fm.removeItem(at: savesDir)
        syncFilesApp()
        out.append("console folder deleted -> save kept \(kept()), back in Files \(names(savesDir))")
        try? fm.removeItem(at: sav)
        syncFilesApp()
        out.append("save deleted in Files -> in the app \(kept()), in Files \(names(savesDir))")
        return out.joined(separator: " | ")
    }

    /// A console's folder in Saves (Saves › Game Boy, Saves › Switch…), as in Games.
    private static func savesFolder(for e: RomEntry) -> URL {
        savesFolder.appendingPathComponent(e.system.folderName(ext: (e.id as NSString).pathExtension), isDirectory: true)
    }

    /// The save being replaced by one from Files, kept aside (the last five per game).
    private static func keepAside(_ url: URL, name: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        let dir = folder.appendingPathComponent("save-backups", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        try? fm.copyItem(at: url, to: dir.appendingPathComponent("\(name)-\(stamp)"))
        let mine = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix(name + "-") }.sorted()
        for old in mine.dropLast(5) { try? fm.removeItem(at: dir.appendingPathComponent(old)) }
    }

    /// Saves › (console) › (game).sav changed by the player in the Files app (their own save put in its place): it
    /// becomes the game's save, which starts from it the next time (not while that game is being played).
    private static func takeInBatterySave(for e: RomEntry) {
        renameOldSave(of: e)
        let url = savesFolder(for: e).appendingPathComponent(backupName(e) + ".sav")
        // Deleted by the player in the Files app: the game's save goes too (kept aside, like one replaced), and
        // the snapshot of where they left off with it. Not under a running game.
        if SavesSeen.deletedByPlayer(url), running != e.id,
           consolesInSaves?.contains(e.system.folderName(ext: (e.id as NSString).pathExtension)) == true {
            if FileManager.default.fileExists(atPath: batteryURL(e).path) {
                keepAside(batteryURL(e), name: e.id)
                try? FileManager.default.removeItem(at: batteryURL(e))
                try? FileManager.default.removeItem(at: stateURL(e))
                GamePakLog.write("save deleted in Files: \(e.title)")
            }
            SavesSeen.forget(url)
            return
        }
        guard SavesSeen.changedByPlayer(url), settled(url), running != e.id,
              let data = try? Data(contentsOf: url), !data.isEmpty else { return }
        if (try? Data(contentsOf: batteryURL(e))) != data {
            keepAside(batteryURL(e), name: e.id)
            guard (try? data.write(to: batteryURL(e), options: .atomic)) != nil else { return }
            // The snapshot of where the player left off belongs to the old save.
            try? FileManager.default.removeItem(at: stateURL(e))
            GamePakLog.write("save from Files: \(e.title)")
        }
        SavesSeen.note(url)
    }

    /// Keeps the copy in the Saves folder (seen in the Files app) the same as the game's save.
    static func backUpSave(_ data: Data, for e: RomEntry) {
        let fm = FileManager.default
        renameOldSave(of: e)
        let dir = savesFolder(for: e)
        let url = dir.appendingPathComponent(backupName(e) + ".sav")
        // Before 1.0.11 the copies sat loose in Saves: each one moves into its console's folder.
        try? fm.removeItem(at: savesFolder.appendingPathComponent(oldBackupName(e) + ".sav"))
        // A save the player just put there waits for its turn (taken in when RetroFold next opens).
        if SavesSeen.changedByPlayer(url) { return }
        if (try? Data(contentsOf: url)) == data { return }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if (try? data.write(to: url, options: .atomic)) != nil { SavesSeen.note(url, save: true) }
    }

    /// Consoles whose engine keeps a folder of save files (DS, PlayStation memory cards, 3DS, Switch): a copy of
    /// it in Saves › (console) › (game), refreshed when a file changed. The Switch's is the game's save as the
    /// console last committed it. The other way round too: files the player puts (or replaces) in that folder in
    /// the Files app go into the game's save, when the game isn't running.
    static func mirrorSaveFolder(of e: RomEntry, playedSince: Date? = nil) {
        let fm = FileManager.default
        renameOldSave(of: e)
        let target = savesFolder(for: e).appendingPathComponent(backupName(e), isDirectory: true)
        // Every Switch game has its folder in Saves › Switch, even before its first save: that's where a save from
        // another emulator is dropped (taken in once the game has been started once).
        if e.system == .ns { try? fm.createDirectory(at: target, withIntermediateDirectories: true) }
        let source: URL
        // Where a save from Files is written: the Switch keeps two copies of a save (committed and working).
        let sides: [URL]
        var switchFolder: URL?
        if e.system == .ns {
            // The engine writes the save while the game closes: copied once it's done (only off the main thread,
            // from the game just closed).
            var waited = 0
            while playedSince != nil && SwitchSaves.engineBusy && waited < 200 {
                usleep(100_000)
                waited += 1
            }
            // Only the game's own save (never the "last used" guess, which could be another game's).
            guard let folder = SwitchSaves.folder(of: e, playedSince: playedSince) else { return }
            source = folder.appendingPathComponent("0", isDirectory: true)
            sides = [source, folder.appendingPathComponent("1", isDirectory: true)]
            switchFolder = folder
        } else {
            source = saveFolder(e)
            sides = [source]
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        func relative(_ f: URL, under root: URL) -> String {
            String(f.resolvingSymlinksInPath().path.dropFirst(root.resolvingSymlinksInPath().path.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        func files(in root: URL) -> [(URL, URLResourceValues)] {
            var list: [(URL, URLResourceValues)] = []
            let walker = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
            while let f = walker?.nextObject() as? URL, list.count < 500 {
                // A save is small; a whole system image or a cache isn't one.
                guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, (v.fileSize ?? 0) <= 64 << 20 else { continue }
                list.append((f, v))
            }
            return list
        }

        // 1. From Files into the game: what the player changed in the game's folder there.
        let dropped = files(in: target).filter { SavesSeen.changedByPlayer($0.0) }
        let busy = running == e.id || playedSince != nil || (e.system == .ns && SwitchSaves.engineBusy)
        if !dropped.isEmpty, !busy, dropped.allSatisfy({ settled($0.0) }), fm.fileExists(atPath: source.path) || e.system != .ns {
            keepAside(switchFolder ?? source, name: e.id)
            for (f, v) in dropped {
                let path = relative(f, under: target)
                for side in sides {
                    let dest = side.appendingPathComponent(path)
                    try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? fm.removeItem(at: dest)
                    try? fm.copyItem(at: f, to: dest)
                    // Same date as the file in Files: the copy back (below) sees nothing to do.
                    if let date = v.contentModificationDate {
                        try? fm.setAttributes([.modificationDate: date], ofItemAtPath: dest.path)
                    }
                }
                SavesSeen.note(f)
            }
            GamePakLog.write("save from Files: \(e.title), \(dropped.count) files")
        }

        // 2. Deleted in Files, deleted in the game: a file RetroFold had put in the game's folder there, gone
        // now (the whole folder too). What the game had is kept aside first, like a save that is replaced.
        guard fm.fileExists(atPath: source.path) else { return }
        if !busy, consolesInSaves?.contains(e.system.folderName(ext: (e.id as NSString).pathExtension)) == true {
            let gone = files(in: source).map { relative($0.0, under: source) }
                .filter { SavesSeen.deletedByPlayer(target.appendingPathComponent($0)) }
            if !gone.isEmpty {
                keepAside(switchFolder ?? source, name: e.id)
                for path in gone {
                    for side in sides { try? fm.removeItem(at: side.appendingPathComponent(path)) }
                    SavesSeen.forget(target.appendingPathComponent(path))
                }
                GamePakLog.write("save deleted in Files: \(e.title), \(gone.count) files")
            }
        }

        // 3. From the game into Files.
        for (f, v) in files(in: source) {
            let path = relative(f, under: source)
            let dest = target.appendingPathComponent(path)
            // The player's own file, not taken in yet (its game is running): left as it is.
            if SavesSeen.changedByPlayer(dest) { continue }
            if let d = try? dest.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
               d.fileSize == v.fileSize, let a = d.contentModificationDate, let b = v.contentModificationDate, a >= b {
                SavesSeen.note(dest)
                continue
            }
            try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: dest)
            // A copy that failed leaves no record: a file missing there is then not taken for one the player deleted.
            if (try? fm.copyItem(at: f, to: dest)) != nil { SavesSeen.note(dest) } else { SavesSeen.forget(dest) }
        }
        if playedSince != nil { SavesSeen.save() }
    }

    // MARK: - A game's save, exported or imported by hand (held down on the game)

    /// The files in a game's own folder of saves (a DS save, PlayStation memory cards, a 3DS game's data).
    private static func saveFiles(_ e: RomEntry) -> [URL] {
        var list: [URL] = []
        let walker = FileManager.default.enumerator(at: saveFolder(e), includingPropertiesForKeys: [.isRegularFileKey],
                                                    options: [.skipsHiddenFiles])
        while let f = walker?.nextObject() as? URL {
            if (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { list.append(f) }
        }
        return list
    }

    /// A copy of the game's save to hand to Files, named after the game: its save file (« Title.sav »), or
    /// its folder of save files (a Switch game's, memory cards…), with the save file inside when the game has
    /// both. nil: the game has no save yet (or it is a Switch game still closing).
    static func exportableSave(of e: RomEntry) -> URL? {
        let fm = FileManager.default
        let out = fm.temporaryDirectory.appendingPathComponent("save-export-" + UUID().uuidString, isDirectory: true)
        guard (try? fm.createDirectory(at: out, withIntermediateDirectories: true)) != nil else { return nil }
        let name = backupName(e)
        let folderCopy = out.appendingPathComponent(name, isDirectory: true)
        if e.system == .ns {
            // The save as the console last committed it.
            guard !SwitchSaves.engineBusy, let folder = SwitchSaves.folder(of: e) else { return nil }
            let committed = folder.appendingPathComponent("0", isDirectory: true)
            guard !((try? fm.contentsOfDirectory(atPath: committed.path)) ?? []).isEmpty else { return nil }
            return (try? fm.copyItem(at: committed, to: folderCopy)) != nil ? folderCopy : nil
        }
        let battery = (try? Data(contentsOf: batteryURL(e))).flatMap { $0.isEmpty ? nil : $0 }
        if !saveFiles(e).isEmpty {
            guard (try? fm.copyItem(at: saveFolder(e), to: folderCopy)) != nil else { return nil }
            try? battery?.write(to: folderCopy.appendingPathComponent(name + ".sav"))
            return folderCopy
        }
        guard let battery else { return nil }
        let file = out.appendingPathComponent(name + ".sav")
        return (try? battery.write(to: file)) != nil ? file : nil
    }

    /// Replaces the game's save with what the player picked in Files: a save file, several, or a folder of them
    /// (what Export Save gives, or a save from another emulator). The save it replaces is kept aside. The
    /// message to show. Not for the main thread (a Switch game may still be closing).
    static func importSave(_ urls: [URL], for e: RomEntry) -> String {
        if e.system == .ns { return SwitchSaves.importWhenIdle(urls, game: romURL(e)) }
        guard running != e.id else { return String(localized: "CLOSE THE GAME FIRST, THEN IMPORT ITS SAVE") }
        let fm = FileManager.default
        // What was picked: (path inside the save, contents).
        var picked: [(String, Data)] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                if !url.lastPathComponent.hasPrefix("."), let data = try? Data(contentsOf: url), !data.isEmpty {
                    picked.append((url.lastPathComponent, data))
                }
                continue
            }
            let root = url.standardizedFileURL.path
            let walker = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
            while let f = walker?.nextObject() as? URL, picked.count < 500 {
                guard (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      let data = try? Data(contentsOf: f), !data.isEmpty else { continue }
                picked.append((String(f.standardizedFileURL.path.dropFirst(root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")), data))
            }
        }
        guard !picked.isEmpty else { return String(localized: "NO SAVE FILES IN WHAT YOU PICKED") }
        let existing = saveFiles(e)
        let hasBattery = fm.fileExists(atPath: batteryURL(e).path)
        keepAside(batteryURL(e), name: e.id)
        keepAside(saveFolder(e), name: e.id + "-saves")
        func write(_ data: Data, to url: URL) -> Bool {
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            return (try? data.write(to: url, options: .atomic)) != nil
        }
        var count = 0
        if picked.count == 1, e.system != .n3ds, existing.count <= 1 {
            // One save file. A console that keeps its one save in its folder (under a name of its own) takes it
            // there, under that name; the others take it as their save file.
            let (name, data) = picked[0]
            if let only = existing.first, !hasBattery || only.pathExtension.lowercased() == (name as NSString).pathExtension.lowercased() {
                if write(data, to: only) { count = 1 }
            } else if write(data, to: batteryURL(e)) {
                count = 1
            }
        } else if picked.count == 1 {
            // One file for a game that keeps several (memory cards…): the one of that name, or the only one of
            // that kind.
            let (name, data) = picked[0]
            let kind = (name as NSString).pathExtension.lowercased()
            let sameKind = existing.filter { $0.pathExtension.lowercased() == kind }
            if let twin = existing.first(where: { $0.lastPathComponent.lowercased() == name.lowercased() }) ?? (sameKind.count == 1 ? sameKind.first : nil) {
                if write(data, to: twin) { count = 1 }
            } else if e.system == .n3ds, write(data, to: saveFolder(e).appendingPathComponent(name)) {
                count = 1
            }
        } else {
            // A folder of saves, as Export Save gives it: each file back in its place.
            let battery = [backupName(e) + ".sav", oldBackupName(e) + ".sav"]
            for (path, data) in picked where write(data, to: battery.contains(path) ? batteryURL(e) : saveFolder(e).appendingPathComponent(path)) {
                count += 1
            }
        }
        guard count > 0 else { return String(localized: "THE SAVE COULDN'T BE IMPORTED") }
        // The snapshot of where the player left off belongs to the old save.
        try? fm.removeItem(at: stateURL(e))
        GamePakLog.write("save imported by hand: \(e.title), \(count) files")
        return count == 1 ? String(localized: "SAVE IMPORTED") : String(localized: "SAVE IMPORTED (\(count) FILES)")
    }

    /// Imports everything picked: game files, .zip archives and whole folders (searched inside).
    static func importAll(_ urls: [URL]) -> Outcome {
        var out = Outcome()
        // Switch keys first: the firmware can only go in once they're there, and both are often picked together.
        var keysFirst = urls.filter(SwitchSystemFiles.isKeysFile) + urls.filter { !SwitchSystemFiles.isKeysFile($0) }
        // A firmware's .nca files picked one by one (all selected at once) go in together as the firmware.
        let ncas = keysFirst.filter { $0.pathExtension.lowercased() == "nca" }
        if ncas.count >= 50 {
            for url in keysFirst where SwitchSystemFiles.isKeysFile(url) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                importOne(url, into: &out)
            }
            let scoped = ncas.map { $0.startAccessingSecurityScopedResource() }
            defer { for (url, s) in zip(ncas, scoped) where s { url.stopAccessingSecurityScopedResource() } }
            do {
                try SwitchSystemFiles.installFirmware(files: ncas)
                out.notes.append(String(localized: "SWITCH FIRMWARE ADDED"))
            } catch { out.notes.append(error.localizedDescription) }
            keysFirst.removeAll { $0.pathExtension.lowercased() == "nca" || SwitchSystemFiles.isKeysFile($0) }
        }
        for url in keysFirst {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                // A Switch firmware dump (a folder of .nca files) goes in whole.
                if SwitchSystemFiles.isFirmwareFolder(url) {
                    do {
                        try SwitchSystemFiles.installFirmware(folder: url)
                        out.notes.append(String(localized: "SWITCH FIRMWARE ADDED"))
                    } catch { out.notes.append(error.localizedDescription) }
                    continue
                }
                let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                           options: [.skipsHiddenFiles])
                var seen = 0
                while let f = files?.nextObject() as? URL, seen < 2000 {
                    seen += 1
                    importOne(f, into: &out)
                }
            } else {
                importOne(url, into: &out)
            }
        }
        return out
    }

    private static func importOne(_ url: URL, into out: inout Outcome) {
        let ext = url.pathExtension.lowercased()
        // Switch: the keys and firmware from the player's own console, and their games.
        if SwitchSystemFiles.isKeysFile(url) {
            do {
                try SwitchSystemFiles.installKeys(url)
                out.notes.append(String(localized: "SWITCH KEYS ADDED"))
            } catch { out.notes.append(error.localizedDescription) }
            return
        }
        if ext == "nsz" {
            importCompressedSwitchGame(url, into: &out)
            return
        }
        if ["nsp", "xci", "nro"].contains(ext) {
            // A game's update or DLC: filed with the engine, not listed as a game.
            if let note = SwitchAddOns.install(url) {
                out.notes.append(note)
                return
            }
            if let e = try? addSwitchGame(url) { out.added.append(e) } else { out.skipped += 1 }
            return
        }
        if ["3ds", "cci", "cxi", "3dsx"].contains(ext) {
            do { out.added.append(try add3DSGame(url)) } catch ImportError.encrypted3DS {
                out.notes.append(ImportError.encrypted3DS.localizedDescription)
            } catch { out.skipped += 1 }
            return
        }
        if ext == "zip" {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { out.skipped += 1; return }
            if SwitchSystemFiles.isFirmwareZip(data) {
                do {
                    try SwitchSystemFiles.installFirmware(zip: data)
                    out.notes.append(String(localized: "SWITCH FIRMWARE ADDED"))
                } catch { out.notes.append(error.localizedDescription) }
                return
            }
            let games = ZipReader.files(in: data) { romExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
            if games.isEmpty { out.skipped += 1 }
            for (name, bytes) in games {
                if let e = try? add(bytes, name: name) { out.added.append(e) } else { out.skipped += 1 }
            }
            return
        }
        guard romExtensions.contains(ext) || ext.isEmpty || ext == "bin" else { return }
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { out.skipped += 1; return }
        if let e = try? add(data, name: url.lastPathComponent) { out.added.append(e) } else { out.skipped += 1 }
    }

    /// A compressed Switch game (.nsz): unpacked into the .nsp it was made from (the engine reads those), which
    /// then goes in like any other: a game, an update or DLC. The .nsz carries what it takes; the unpacked game
    /// needs its full size in free space.
    private static func importCompressedSwitchGame(_ url: URL, into out: inout Outcome) {
        guard SwitchMachine.isAvailable else { out.skipped += 1; return }
        let fm = FileManager.default
        let work = folder.appendingPathComponent("nsz-unpack", isDirectory: true)
        try? fm.removeItem(at: work)
        try? fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let name = (url.lastPathComponent as NSString).deletingPathExtension
        let nsp = work.appendingPathComponent(name + ".nsp")
        let code = rf_nsz_to_nsp(url.path, nsp.path)
        GamePakLog.write("nsz \(url.lastPathComponent): \(code), \((try? nsp.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) bytes")
        guard code == 0 else {
            out.notes.append(code == -4 ? String(localized: "NOT ENOUGH FREE SPACE TO UNPACK THIS NSZ GAME")
                             : String(localized: "THIS NSZ FILE CAN'T BE READ"))
            return
        }
        importOne(nsp, into: &out)
    }

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("GamePak", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static var indexURL: URL { folder.appendingPathComponent("library.json") }

    static func entries() -> [RomEntry] {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([RomEntry].self, from: data) else { return [] }
        return list
            .filter { FileManager.default.fileExists(atPath: romURL($0).path) }
            .sorted { ($0.lastPlayed ?? $0.added) > ($1.lastPlayed ?? $1.added) }
    }

    private static func save(_ list: [RomEntry]) {
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: indexURL, options: .atomic) }
    }

    static func romURL(_ e: RomEntry) -> URL { folder.appendingPathComponent(e.id) }
    static func batteryURL(_ e: RomEntry) -> URL { folder.appendingPathComponent(e.id + ".sav") }
    static func stateURL(_ e: RomEntry) -> URL { folder.appendingPathComponent(e.id + ".state") }
    /// Where a GBA or DS core keeps its own files for a game.
    static func saveFolder(_ e: RomEntry) -> URL { folder.appendingPathComponent("saves/" + e.id, isDirectory: true) }

    enum ImportError: LocalizedError {
        case notAGame
        case encrypted3DS
        var errorDescription: String? {
            switch self {
            case .notAGame: return String(localized: "This file isn't a game RetroFold can play.")
            case .encrypted3DS: return String(localized: "THIS 3DS GAME IS ENCRYPTED: USE A DECRYPTED DUMP OF YOUR CARTRIDGE")
            }
        }
    }

    /// Adds a game to the library. Checks the cartridge or disc header (a console's own signature and a sane
    /// size), so random files are refused. Consoles without a signature (SNES, PC Engine, SG-1000) go by the
    /// file's extension.
    @discardableResult
    static func add(_ data: Data, name: String) throws -> RomEntry {
        let base = (name as NSString).deletingPathExtension
        // Each console's header carries the start of the boot logo at a known place.
        let gbLogo: [UInt8] = [0xCE, 0xED, 0x66, 0x66, 0xCC, 0x0D, 0x00, 0x0B]
        let advLogo: [UInt8] = [0x24, 0xFF, 0xAE, 0x51, 0x69, 0x9A, 0xA2, 0x21]
        func has(_ logo: [UInt8], at o: Int) -> Bool { data.count >= o + 8 && Array(data[o..<(o + 8)]) == logo }
        let ext: String
        var title: String?
        if data.count >= 0x8000, data.count <= 8 << 20, has(gbLogo, at: 0x104) {
            ext = (name as NSString).pathExtension.lowercased() == "gbc" || data[0x143] & 0x80 != 0 ? "gbc" : "gb"
            title = headerTitle(data)
        } else if data.count >= 0x200, data.count <= 512 << 20, has(advLogo, at: 0xC0) {
            ext = "nds"
            title = asciiTitle(data, 0..<12)
        } else if data.count >= 0x200, data.count <= 32 << 20, has(advLogo, at: 0x04) {
            ext = "gba"
            title = asciiTitle(data, 0xA0..<0xAC)
        } else if let other = otherConsole(data, name: name) {
            ext = other.ext
            title = other.title
        } else {
            throw ImportError.notAGame
        }
        let title2 = title ?? base
        let id = "\(stableHash(data)).\(ext)"
        let dest = folder.appendingPathComponent(id)
        if !FileManager.default.fileExists(atPath: dest.path) {
            try data.write(to: dest, options: .atomic)
        }
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        if let existing = list.first(where: { $0.id == id }) { return existing }
        // A file name usually says more than the 11-16 letters of the header.
        let entry = RomEntry(id: id, title: base.count > 2 ? base : title2, added: Date())
        list.append(entry)
        save(list)
        return entry
    }

    /// A Switch game (NSP, XCI or homebrew NRO): copied as is (they run to gigabytes, so without reading them
    /// into memory), checked only by its first bytes, filed under its name and size.
    static func addSwitchGame(_ url: URL) throws -> RomEntry {
        guard SwitchMachine.isAvailable else { throw ImportError.notAGame }
        let ext = url.pathExtension.lowercased()
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw ImportError.notAGame }
        let head = (try? handle.read(upToCount: 0x200)) ?? Data()
        try? handle.close()
        func tag(_ o: Int, _ t: String) -> Bool {
            let b = Array(t.utf8)
            return head.count >= o + b.count && head[o..<(o + b.count)].elementsEqual(b)
        }
        // NSP: a "PFS0" partition. XCI: "HEAD" at 0x100. NRO: "NRO0" at 0x10.
        let ok = ext == "nsp" ? tag(0, "PFS0") : ext == "xci" ? tag(0x100, "HEAD") : tag(0x10, "NRO0")
        guard ok, size > 0x200 else { throw ImportError.notAGame }
        let base = (url.lastPathComponent as NSString).deletingPathExtension
        let id = "\(stableHash(Data("\(url.lastPathComponent)|\(size)".utf8))).\(ext)"
        let dest = folder.appendingPathComponent(id)
        if !FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.copyItem(at: url, to: dest)
            var target = dest
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? target.setResourceValues(values)
        }
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        if let existing = list.first(where: { $0.id == id }) { return existing }
        // "Title [0100…][v0].nsp": the name without the bracketed ids.
        let title = base.replacingOccurrences(of: "\\s*\\[[^\\]]*\\]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let entry = RomEntry(id: id, title: title.isEmpty ? base : title, added: Date())
        list.append(entry)
        save(list)
        return entry
    }

    /// A 3DS game: a cartridge dump (.3ds / .cci, an NCSD image), an executable (.cxi, an NCCH) or homebrew
    /// (.3dsx). Copied as is, like Switch games (they run to gigabytes). The core can't read encrypted dumps: those
    /// are refused with a message, by the NCCH's "no crypto" flag.
    static func add3DSGame(_ url: URL) throws -> RomEntry {
        guard PakSystem.n3ds.isInstalled else { throw ImportError.notAGame }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0x200, let handle = try? FileHandle(forReadingFrom: url) else { throw ImportError.notAGame }
        defer { try? handle.close() }
        func read(_ offset: UInt64, _ count: Int) -> Data {
            guard (try? handle.seek(toOffset: offset)) != nil else { return Data() }
            return (try? handle.read(upToCount: count)) ?? Data()
        }
        func tag(_ d: Data, _ o: Int, _ t: String) -> Bool {
            let b = Array(t.utf8)
            return d.count >= o + b.count && d[d.startIndex + o ..< d.startIndex + o + b.count].elementsEqual(b)
        }
        func u32(_ d: Data, _ o: Int) -> UInt64 {
            guard d.count >= o + 4 else { return 0 }
            let i = d.startIndex + o
            return UInt64(d[i]) | UInt64(d[i + 1]) << 8 | UInt64(d[i + 2]) << 16 | UInt64(d[i + 3]) << 24
        }
        /// An NCCH header (0x200 bytes): flags[7] (0x18F) bit 2 is "no crypto".
        func plain(_ ncch: Data) -> Bool { tag(ncch, 0x100, "NCCH") && ncch.count > 0x18F && ncch[ncch.startIndex + 0x18F] & 0x4 != 0 }
        let head = read(0, 0x200)
        let ext: String
        if tag(head, 0, "3DSX") {
            ext = "3dsx"
        } else if tag(head, 0x100, "NCSD") {
            // The first partition (the game itself), in media units of 0x200 bytes.
            let first = read(u32(head, 0x120) * 0x200, 0x200)
            guard tag(first, 0x100, "NCCH") else { throw ImportError.notAGame }
            guard plain(first) else { throw ImportError.encrypted3DS }
            ext = "3ds"
        } else if tag(head, 0x100, "NCCH") {
            guard plain(head) else { throw ImportError.encrypted3DS }
            ext = "cxi"
        } else {
            throw ImportError.notAGame
        }
        let base = (url.lastPathComponent as NSString).deletingPathExtension
        let id = "\(stableHash(Data("\(url.lastPathComponent)|\(size)".utf8))).\(ext)"
        let dest = folder.appendingPathComponent(id)
        if !FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.copyItem(at: url, to: dest)
            var target = dest
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? target.setResourceValues(values)
        }
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        if let existing = list.first(where: { $0.id == id }) { return existing }
        let title = base.replacingOccurrences(of: "\\s*[\\[(][^\\])]*[\\])]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let entry = RomEntry(id: id, title: title.isEmpty ? base : title, added: Date())
        list.append(entry)
        save(list)
        return entry
    }

    /// NES, Super Nintendo, Sega, PC Engine and PlayStation files: the extension to store the game under, and
    /// its title when the header has one.
    static func otherConsole(_ data: Data, name: String) -> (ext: String, title: String?)? {
        let given = (name as NSString).pathExtension.lowercased()
        let n = data.count
        func bytes(_ o: Int, _ s: String) -> Bool {
            let b = Array(s.utf8)
            return n >= o + b.count && data[o..<(o + b.count)].elementsEqual(b)
        }
        func find(_ s: String, in r: Range<Int>) -> Bool {
            let b = Array(s.utf8)
            guard n >= r.lowerBound + b.count else { return false }
            return data[r.clamped(to: 0..<n)].withUnsafeBytes { raw in
                let p = raw.bindMemory(to: UInt8.self)
                guard p.count >= b.count else { return false }
                for i in 0...(p.count - b.count) where p[i] == b[0] && Array(p[i..<(i + b.count)]) == b { return true }
                return false
            }
        }
        // 3DS homebrew.
        if n >= 0x20, n <= 64 << 20, bytes(0, "3DSX"), PakSystem.n3ds.isInstalled { return ("3dsx", nil) }
        // NES: the iNES header.
        if n >= 16 + 8192, n <= 8 << 20, bytes(0, "NES\u{1A}") { return ("nes", nil) }
        // PlayStation: a compressed disc (CHD), a PSP-style package (PBP), or a raw disc whose first data
        // sectors name the console.
        if n >= 1 << 20, bytes(0, "MComprHD") { return ("chd", nil) }
        if n >= 1 << 20, bytes(0, "\u{0}PBP") { return ("pbp", nil) }
        if n >= 1 << 20, n <= 1 << 30, find("PLAYSTATION", in: 0x8000..<0x9400) {
            return (["bin", "iso", "img"].contains(given) ? given : "bin", nil)
        }
        // Mega Drive: "SEGA" at the start of the header.
        if n >= 0x200, n <= 10 << 20, bytes(0x100, "SEGA") || bytes(0x101, "SEGA") {
            let t = asciiTitle(data, 0x150..<0x180)?.split(separator: " ").joined(separator: " ")
            return ("md", t)
        }
        // Master System and Game Gear: "TMR SEGA"; the region code tells the two apart.
        for o in [0x7FF0, 0x3FF0, 0x1FF0] where n <= 4 << 20 && bytes(o, "TMR SEGA") {
            let region = n > o + 15 ? data[o + 15] >> 4 : 0
            if given == "gg" || (given != "sms" && (5...7).contains(region)) { return ("gg", nil) }
            return ("sms", nil)
        }
        switch given {
        case "sms", "gg": return n >= 8192 && n <= 4 << 20 ? (given, nil) : nil
        case "sg": return n >= 8192 && n <= 1 << 20 ? ("sg", nil) : nil
        case "pce": return n >= 8192 && n <= 3 << 20 ? ("pce", nil) : nil
        case "sfc", "smc", "swc", "fig":
            // Homebrew can be as small as 32 KB (one LoROM bank); commercial games start at 256 KB.
            guard n >= 32 << 10, n <= (12 << 20) + 512 else { return nil }
            // The internal header (LoROM or HiROM), after a copier's 512 bytes if there are any.
            let skip = n % 1024 == 512 ? 512 : 0
            for base in [0x7FC0, 0xFFC0] where n >= skip + base + 0x20 {
                let o = skip + base
                let sum = Int(data[o + 0x1E]) | Int(data[o + 0x1F]) << 8
                let comp = Int(data[o + 0x1C]) | Int(data[o + 0x1D]) << 8
                if sum ^ comp == 0xFFFF { return ("sfc", asciiTitle(data, o..<(o + 21))) }
            }
            return ("sfc", nil)
        default: return nil
        }
    }

    static func markPlayed(_ e: RomEntry) {
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        if let i = list.firstIndex(where: { $0.id == e.id }) {
            list[i].lastPlayed = Date()
            save(list)
        }
    }

    static func delete(_ e: RomEntry) {
        forget(e, keepingSaves: false)
        syncFilesApp()
    }

    /// Takes a game out of the library. Deleted in RetroFold, its saves, save slots and cheats go with it (the
    /// player is told so); deleted in the Files app, they stay, and adding the same game again finds them.
    private static func forget(_ e: RomEntry, keepingSaves: Bool) {
        let fm = FileManager.default
        try? fm.removeItem(at: romURL(e))
        try? fm.removeItem(at: folder.appendingPathComponent("covers/" + e.id + ".jpg"))
        if !keepingSaves {
            for u in [batteryURL(e), stateURL(e), saveFolder(e)] { try? fm.removeItem(at: u) }
            GamePakSlots.deleteAll(e)
            GamePakCheats.delete(e.id)
        }
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        list.removeAll { $0.id == e.id }
        save(list)
    }

    /// The title in the cartridge header (0x134–0x143), printable characters only.
    static func headerTitle(_ data: Data) -> String? {
        guard data.count > 0x143 else { return nil }
        let bytes = data[0x134...0x143].prefix { $0 != 0 }
        let s = String(bytes: bytes.filter { $0 >= 0x20 && $0 < 0x7F }, encoding: .ascii)?
            .trimmingCharacters(in: .whitespaces)
        return (s?.isEmpty ?? true) ? nil : s
    }

    private static func asciiTitle(_ data: Data, _ r: Range<Int>) -> String? {
        guard data.count >= r.upperBound else { return nil }
        let t = String(bytes: data[r].filter { $0 >= 0x20 && $0 < 0x7F }, encoding: .ascii)?.trimmingCharacters(in: .whitespaces)
        return (t?.isEmpty ?? true) ? nil : t
    }

    private static func stableHash(_ data: Data) -> String {
        // FNV-1a 64 bits over the size and the first 4 MB (DS games are large): a stable file name per game.
        var h: UInt64 = 0xcbf29ce484222325 ^ UInt64(data.count)
        data.prefix(4 << 20).withUnsafeBytes { raw in
            for b in raw.bindMemory(to: UInt8.self) { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        }
        return String(h, radix: 16)
    }
}

/// Reads the files of a .zip archive (stored or deflated), enough for game archives.
enum ZipReader {
    static func files(in data: Data, where keep: (String) -> Bool) -> [(String, Data)] {
        let b = [UInt8](data)
        func u16(_ o: Int) -> Int { o + 1 < b.count ? Int(b[o]) | Int(b[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { o + 3 < b.count ? u16(o) | u16(o + 2) << 16 : 0 }
        // End of central directory: the last "PK\u{5}\u{6}".
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 66_000) {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 5, b[i + 3] == 6 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return [] }
        var p = u32(eocd + 16)
        let count = u16(eocd + 10)
        var out: [(String, Data)] = []
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x02014B50 else { break }
            let method = u16(p + 10)
            let csize = u32(p + 20), usize = u32(p + 24)
            let nlen = u16(p + 28), elen = u16(p + 30), clen = u16(p + 32)
            let local = u32(p + 42)
            let name = String(decoding: b[(p + 46)..<min(b.count, p + 46 + nlen)], as: UTF8.self)
            p += 46 + nlen + elen + clen
            guard keep(name), !name.hasPrefix("__MACOSX"), usize <= 256 * 1024 * 1024, local + 30 <= b.count,
                  u32(local) == 0x04034B50 else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + csize <= b.count else { continue }
            let chunk = Data(b[start..<(start + csize)])
            switch method {
            case 0: out.append((name, chunk))
            case 8:
                if let d = try? (chunk as NSData).decompressed(using: .zlib) as Data { out.append((name, d)) }
            default: continue
            }
        }
        return out
    }
}

/// What RetroFold itself last wrote (or took in) at each place in the Files app's Saves folder: the file's size and
/// date. A file there that no longer matches was put or changed by the player: it's a save to take in, and never
/// overwritten before that. The first time (an update from a version without this record), the copies already
/// there count as RetroFold's own.
enum SavesSeen {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var map: [String: String] = [:]
    nonisolated(unsafe) private static var loaded = false
    /// No record yet: everything in Saves was written by RetroFold.
    nonisolated(unsafe) private static var firstPass = false

    private static var file: URL { RomLibrary.folder.appendingPathComponent("files-saves.json") }

    private static func loadLocked() {
        guard !loaded else { return }
        loaded = true
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            // Records kept under whole paths (versions up to 1.0.16) are filed again by their place in Documents.
            map = Dictionary(saved.map { (place($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        } else {
            firstPass = true
        }
    }

    /// Where the file is inside the app's Documents (« Saves/Switch/Game/file »), not its whole path: iOS moves
    /// the app's folders when the app is updated, and a record kept by whole path then matched nothing, so every
    /// copy in Saves looked like a save the player had put there, and went back over the game's own, newer save.
    static func place(_ path: String) -> String {
        guard let marker = path.range(of: "/Documents/") else { return path }
        return String(path[marker.upperBound...])
    }

    private static func key(_ url: URL) -> String { place(url.resolvingSymlinksInPath().path) }

    private static func signature(_ url: URL) -> String? {
        guard let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = v.fileSize, let date = v.contentModificationDate else { return nil }
        return "\(size):\(Int(date.timeIntervalSince1970))"
    }

    /// The file exists and isn't as RetroFold left it.
    static func changedByPlayer(_ url: URL) -> Bool {
        guard let now = signature(url) else { return false }
        return lock.withLock {
            loadLocked()
            if firstPass { return false }
            return map[key(url)] != now
        }
    }

    /// RetroFold wrote (or took in) a file at this place, and it is no longer there: the player deleted it in the
    /// Files app. Never on the first pass (no record yet).
    static func deletedByPlayer(_ url: URL) -> Bool {
        guard !FileManager.default.fileExists(atPath: url.path) else { return false }
        return lock.withLock {
            loadLocked()
            return !firstPass && map[key(url)] != nil
        }
    }

    /// Nothing is known of this place any more (its file was deleted, or couldn't be written).
    static func forget(_ url: URL) {
        lock.withLock {
            loadLocked()
            map[key(url)] = nil
        }
    }

    /// A file or a folder RetroFold renamed in Saves: what was recorded under the old name is under the new one.
    static func moved(from old: URL, to new: URL) {
        let was = place(old.standardizedFileURL.path), now = place(new.standardizedFileURL.path)
        lock.withLock {
            loadLocked()
            for (k, v) in map where k == was || k.hasPrefix(was + "/") {
                map[k] = nil
                map[now + k.dropFirst(was.count)] = v
            }
        }
        save()
    }

    /// The file as it is now is RetroFold's doing.
    static func note(_ url: URL, save: Bool = false) {
        guard let now = signature(url) else { return }
        lock.withLock {
            loadLocked()
            map[key(url)] = now
        }
        if save { self.save() }
    }

    static func save() {
        let snapshot = lock.withLock { () -> [String: String] in
            loadLocked()
            return map
        }
        if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: file, options: .atomic) }
    }

    /// After a whole pass over the library: the record is kept, and from now on a difference is the player's.
    static func finishPass() {
        let first = lock.withLock { () -> Bool in
            loadLocked()
            return firstPass
        }
        if first {
            // Everything already in Saves came from RetroFold (older versions kept no record).
            let walker = FileManager.default.enumerator(at: RomLibrary.savesFolder, includingPropertiesForKeys: [.isRegularFileKey],
                                                        options: [.skipsHiddenFiles])
            while let f = walker?.nextObject() as? URL {
                if (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { note(f) }
            }
            lock.withLock { firstPass = false }
        }
        save()
    }
}

// MARK: - Switch

/// A game of the separate Switch app.
struct SwitchGame: Codable, Equatable {
    var titleName: String
    var titleId: String
}

/// The Switch side of the Game Pak. RetroFold doesn't emulate the Switch: that takes a JIT, which iOS only gives an
/// app installed outside the App Store. When the separate, open-source Switch app (MeloNX) is on the device, the
/// Game Pak lists its games and opens it to play one. Without that app, nothing about the Switch shows.
enum SwitchBridge {
    /// The Switch app's URL scheme, and ours for its answer.
    static let scheme = "melonx"
    static let returnScheme = "retrofold"
    /// Sent when the list of Switch games changed (object: how many came back) or the app's presence was rechecked.
    static let changed = Notification.Name("RetroFold.switchChanged")
    private static let gamesKey = "switchGames"

    /// Whether the Switch app is installed, as last checked by `refresh()`.
    nonisolated(unsafe) private(set) static var isInstalled = false

    /// Rechecks whether the Switch app is installed (when RetroFold comes to the front).
    @MainActor static func refresh() {
        let now = URL(string: "\(scheme)://").map { UIApplication.shared.canOpenURL($0) } ?? false
        guard now != isInstalled else { return }
        isInstalled = now
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// The games the Switch app last told us about.
    static var games: [SwitchGame] {
        guard let data = UserDefaults.standard.data(forKey: gamesKey),
              let list = try? JSONDecoder().decode([SwitchGame].self, from: data) else { return [] }
        return list
    }

    /// Asks the Switch app for its games: it opens, then comes back to RetroFold with the list.
    static func requestGames() {
        open("\(scheme)://gameInfo?scheme=\(returnScheme)")
    }

    /// Opens the Switch app on a game.
    static func play(_ game: SwitchGame) {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = "game"
        parts.queryItems = [URLQueryItem(name: "id", value: game.titleId)]
        if let url = parts.url { open(url.absoluteString) }
    }

    private static func open(_ text: String) {
        guard let url = URL(string: text) else { return }
        Task { @MainActor in UIApplication.shared.open(url, options: [:], completionHandler: nil) }
    }

    /// The Switch app's answer (`retrofold://melonx?games=<base64url JSON>`). True if the URL was for us.
    @discardableResult
    static func handle(_ url: URL) -> Bool {
        guard let list = decodeGames(from: url) else { return false }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: gamesKey) }
        NotificationCenter.default.post(name: changed, object: list.count)
        return true
    }

    /// The games in an answer URL, sorted by name; nil if the URL isn't an answer from the Switch app.
    static func decodeGames(from url: URL) -> [SwitchGame]? {
        guard url.scheme == returnScheme,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.host == scheme,
              let text = parts.queryItems?.first(where: { $0.name == "games" })?.value else { return nil }
        var b64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let list = try? JSONDecoder().decode([SwitchGame].self, from: data) else { return nil }
        return list.filter { !$0.titleId.isEmpty }.sorted { $0.titleName.localizedCaseInsensitiveCompare($1.titleName) == .orderedAscending }
    }
}

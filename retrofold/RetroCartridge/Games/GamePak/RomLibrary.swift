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
    /// Sent after a file was added, with the entry's id as the object.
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
    /// Games (and .sav saves) the player drops here in the Files app join the library when RetroFold opens.
    static var dropFolder: URL { documents.appendingPathComponent("Add Games", isDirectory: true) }
    /// A copy of each game's save, kept up to date, for the player's own backups.
    static var savesFolder: URL { documents.appendingPathComponent("Saves", isDirectory: true) }

    /// Imports what's waiting in the Add Games folder, then removes what was taken in. Nil when it's empty.
    static func importDropFolder() -> Outcome? {
        let fm = FileManager.default
        for dir in [dropFolder, savesFolder] where !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let items = ((try? fm.contentsOfDirectory(at: dropFolder, includingPropertiesForKeys: [.contentModificationDateKey],
                                                  options: [.skipsHiddenFiles])) ?? [])
            // Not a file still being copied in.
            .filter { (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                .map { Date().timeIntervalSince($0) > 3 } ?? true }
        guard !items.isEmpty else { return nil }
        var out = Outcome()
        var saves = 0
        for url in items.filter({ ["sav", "srm"].contains($0.pathExtension.lowercased()) }) {
            if restoreSave(url) { saves += 1; try? fm.removeItem(at: url) }
        }
        for url in items where !["sav", "srm"].contains(url.pathExtension.lowercased()) {
            let before = (out.added.count, out.notes.count)
            out = merge(out, importAll([url]))
            if (out.added.count, out.notes.count) != before { try? fm.removeItem(at: url) }
        }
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
                || backupName($0).lowercased() == name
        }), let data = try? Data(contentsOf: url), !data.isEmpty else { return false }
        try? FileManager.default.removeItem(at: stateURL(entry))
        return (try? data.write(to: batteryURL(entry), options: .atomic)) != nil
    }

    private static func backupName(_ e: RomEntry) -> String {
        let title = e.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: " ")
        return "\(title) (\(e.system.badge))"
    }

    /// The player's games as the Files app shows them: On My iPhone › RetroFold › Games › (console) › (game).
    static var gamesFolder: URL { documents.appendingPathComponent("Games", isDirectory: true) }
    /// The links made there, so the ones for deleted games go too (and nothing the player put there).
    private static var filesAppManifest: URL { folder.appendingPathComponent("files-app.json") }

    /// Shows every game in Games (a hard link to the library's own file: no second copy, no extra space) and
    /// every game's save in Saves. Run when RetroFold opens and after games are added or deleted.
    static func syncFilesApp() {
        let fm = FileManager.default
        let made = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: filesAppManifest))) ?? [])
        var wanted: [String] = []
        for e in entries() {
            let ext = (e.id as NSString).pathExtension
            let dir = gamesFolder.appendingPathComponent(e.system.folderName(ext: ext), isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var link = dir.appendingPathComponent(backupName(e) + "." + ext)
            // Two games with one title keep apart.
            if wanted.contains(link.path) { link = dir.appendingPathComponent(backupName(e) + " " + String(e.id.prefix(6)) + "." + ext) }
            wanted.append(link.path)
            if !fm.fileExists(atPath: link.path) { try? fm.linkItem(at: romURL(e), to: link) }
            if let data = try? Data(contentsOf: batteryURL(e)), !data.isEmpty { backUpSave(data, for: e) }
            mirrorSaveFolder(of: e)
        }
        for path in made.subtracting(wanted) { try? fm.removeItem(atPath: path) }
        // Console folders left empty go.
        for dir in (try? fm.contentsOfDirectory(at: gamesFolder, includingPropertiesForKeys: nil)) ?? []
            where ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? ["x"]).isEmpty {
            try? fm.removeItem(at: dir)
        }
        if let data = try? JSONEncoder().encode(wanted) { try? data.write(to: filesAppManifest, options: .atomic) }
    }

    /// A console's folder in Saves (Saves › Game Boy, Saves › Switch…), as in Games.
    private static func savesFolder(for e: RomEntry) -> URL {
        savesFolder.appendingPathComponent(e.system.folderName(ext: (e.id as NSString).pathExtension), isDirectory: true)
    }

    /// Keeps the copy in the Saves folder (seen in the Files app) the same as the game's save.
    static func backUpSave(_ data: Data, for e: RomEntry) {
        let fm = FileManager.default
        let dir = savesFolder(for: e)
        let url = dir.appendingPathComponent(backupName(e) + ".sav")
        // Before 1.0.11 the copies sat loose in Saves: each one moves into its console's folder.
        try? fm.removeItem(at: savesFolder.appendingPathComponent(backupName(e) + ".sav"))
        if (try? Data(contentsOf: url)) == data { return }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Consoles whose engine keeps a folder of save files (DS, PlayStation memory cards, 3DS, Switch): a copy of
    /// it in Saves › (console) › (game), refreshed when a file changed. The Switch's is the game's save as the
    /// console last committed it.
    static func mirrorSaveFolder(of e: RomEntry, playedSince: Date? = nil) {
        let fm = FileManager.default
        let source: URL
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
        } else {
            source = saveFolder(e)
        }
        guard fm.fileExists(atPath: source.path) else { return }
        let target = savesFolder(for: e).appendingPathComponent(backupName(e), isDirectory: true)
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let rootPath = source.standardizedFileURL.path
        var copied = 0
        let walker = fm.enumerator(at: source, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
        while let f = walker?.nextObject() as? URL {
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true,
                  // A save is small; a whole system image or a cache isn't one.
                  (v.fileSize ?? 0) <= 64 << 20, copied < 500 else { continue }
            copied += 1
            let relative = String(f.standardizedFileURL.path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let dest = target.appendingPathComponent(relative)
            if let d = try? dest.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
               d.fileSize == v.fileSize, let a = d.contentModificationDate, let b = v.contentModificationDate, a >= b { continue }
            try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: dest)
            try? fm.copyItem(at: f, to: dest)
        }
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
        for u in [romURL(e), batteryURL(e), stateURL(e), saveFolder(e)] { try? FileManager.default.removeItem(at: u) }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("covers/" + e.id + ".jpg"))
        GamePakSlots.deleteAll(e)
        GamePakCheats.delete(e.id)
        var list = (try? JSONDecoder().decode([RomEntry].self, from: Data(contentsOf: indexURL))) ?? []
        list.removeAll { $0.id == e.id }
        save(list)
        syncFilesApp()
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

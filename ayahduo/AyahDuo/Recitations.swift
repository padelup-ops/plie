import Foundation
import SwiftUI

// Les récitations ne sont pas dans l'appli : aucune ne peut être incluse dans une appli payante sans l'accord de son
// détenteur (SOURCES.md). L'appli les demande à Quran Foundation au moment où un morceau s'ouvre, comme ses conditions
// le permettent : une copie reste au plus sept jours dans l'espace privé de l'appli, puis elle est effacée et redemandée.
// La demande ne porte rien sur la famille : ni compte, ni identifiant, ni cookie. Seule l'adresse du fichier part.

@Observable
final class Recitations {
    enum Status: Equatable {
        case idle
        case loading(done: Int, total: Int)
        case ready
        /// Pas de réseau, ou le serveur ne répond pas : le texte reste lisible, l'écoute manque.
        case failed
    }

    private(set) var status = Status.idle

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.httpAdditionalHeaders = ["User-Agent": "AyahDuo"]
        return URLSession(configuration: config)
    }()

    private static var folder: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Recitations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func local(_ file: String) -> URL { folder.appendingPathComponent(file) }

    private static func age(_ url: URL) -> TimeInterval? {
        guard let made = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date else { return nil }
        return Date().timeIntervalSince(made)
    }

    /// La copie est là, et elle a moins de sept jours.
    static func fresh(_ file: String) -> Bool {
        guard let age = age(local(file)) else { return false }
        return age < Recitation.cacheLife
    }

    /// Rend la copie d'un audio, en la demandant si elle manque ou si elle est trop ancienne.
    static func fetch(_ address: String, _ file: String) async -> URL? {
        // Pendant les captures d'écran, rien n'est demandé au réseau.
        guard Launch.shot == nil else { return nil }
        let target = local(file)
        if fresh(file) { return target }
        try? FileManager.default.removeItem(at: target)
        guard address.hasPrefix("https://"), let url = URL(string: address) else { return nil }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count > 200 else { return nil }
        do {
            try data.write(to: target, options: .atomic)
            return target
        } catch {
            return nil
        }
    }

    /// Prépare tout ce qu'un morceau fait entendre. Vrai si tout est là.
    @MainActor
    @discardableResult
    func prepare(_ items: [(url: String, file: String)]) async -> Bool {
        // Pendant les captures d'écran, rien n'est demandé au réseau.
        guard Launch.shot == nil else {
            status = .ready
            return true
        }
        let missing = items.filter { !Self.fresh($0.file) }
        guard !missing.isEmpty else {
            status = .ready
            return true
        }
        var done = items.count - missing.count, failed = 0, index = 0
        status = .loading(done: done, total: items.count)
        while index < missing.count, !Task.isCancelled {
            let chunk = Array(missing[index..<min(index + 6, missing.count)])
            index += chunk.count
            let results = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
                for item in chunk {
                    let address = item.url, file = item.file
                    group.addTask { await Self.fetch(address, file) != nil }
                }
                var out: [Bool] = []
                for await ok in group { out.append(ok) }
                return out
            }
            done += results.filter { $0 }.count
            failed += results.filter { !$0 }.count
            // Le réseau ne répond pas : inutile d'insister sur tout le reste.
            if failed >= 6 && done == items.count - missing.count { break }
            status = .loading(done: done, total: items.count)
        }
        let ok = failed == 0 && index >= missing.count
        status = ok ? .ready : .failed
        return ok
    }

    func reset() { status = .idle }

    /// Au lancement : les copies de plus de sept jours sont effacées.
    static func sweep() {
        let dir = folder
        for file in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] {
            let url = dir.appendingPathComponent(file)
            if let age = age(url), age >= Recitation.cacheLife { try? FileManager.default.removeItem(at: url) }
        }
    }

    static func erase() { try? FileManager.default.removeItem(at: folder) }
}

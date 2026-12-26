// SAVEGIF : trouve les vidéos d'un post X à partir de son lien.
// Le site passait par son propre serveur ; l'app interroge directement trois sources, dans l'ordre,
// et garde la première qui répond : l'adresse d'intégration de X, puis FxTwitter, puis VxTwitter.
// Ce fichier n'utilise que Foundation : il se teste aussi hors d'un iPhone.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum XResolver {
    static let browserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 180
        return URLSession(configuration: c)
    }()

    struct Source {
        var name: String
        var url: (String) -> URL?
        var agent: String
        var parse: (Data, String) throws -> XPost
    }

    static let sources: [Source] = [
        Source(name: "x", url: { id in
            URL(string: "https://cdn.syndication.twimg.com/tweet-result?id=\(id)&token=\(XToken.token(for: id))&lang=en")
        }, agent: browserAgent, parse: parseSyndication),
        Source(name: "fxtwitter", url: { URL(string: "https://api.fxtwitter.com/i/status/\($0)") },
               agent: "SaveGIF/1.0", parse: parseFx),
        Source(name: "vxtwitter", url: { URL(string: "https://api.vxtwitter.com/Twitter/status/\($0)") },
               agent: "SaveGIF/1.0", parse: parseVx),
    ]

    /// Ce que chaque source a répondu au dernier appel (pour l'auto-test).
    private(set) static var lastReport: [String] = []

    static func resolve(_ text: String) async throws -> XPost {
        var link = XLink.clean(text)
        if XLink.postID(in: link) == nil, XLink.isShortLink(link) { link = try await expand(link) }
        guard let id = XLink.postID(in: link) else { throw XError.badLink }
        var report: [String] = []
        var sawNoMedia = false
        var sawNotFound = false
        defer { lastReport = report }
        for source in sources {
            guard let url = source.url(id) else { continue }
            do {
                let (data, http) = try await get(url, agent: source.agent)
                if http.statusCode == 404 { sawNotFound = true; report.append("\(source.name): 404"); continue }
                guard (200..<300).contains(http.statusCode) else { report.append("\(source.name): HTTP \(http.statusCode)"); continue }
                let post = try source.parse(data, id)
                if post.videos.isEmpty { sawNoMedia = true; report.append("\(source.name): no video"); continue }
                report.append("\(source.name): ok (\(post.videos.count))")
                return post
            } catch XError.notFound {
                sawNotFound = true
                report.append("\(source.name): not found")
            } catch XError.noMedia {
                sawNoMedia = true
                report.append("\(source.name): no video")
            } catch {
                report.append("\(source.name): \(error.localizedDescription)")
            }
        }
        if sawNoMedia { throw XError.noMedia }
        if sawNotFound { throw XError.notFound }
        throw XError.network(report.joined(separator: " · "))
    }

    // MARK: Réseau

    static func get(_ url: URL, agent: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await withCheckedThrowingContinuation { cont in
            session.dataTask(with: request) { data, response, error in
                if let error { cont.resume(throwing: XError.network(error.localizedDescription)); return }
                guard let http = response as? HTTPURLResponse, let data else {
                    cont.resume(throwing: XError.network("no response")); return
                }
                cont.resume(returning: (data, http))
            }.resume()
        }
    }

    /// Télécharge un fichier (la vidéo, ou sa vignette) à l'endroit demandé.
    static func download(_ url: URL, to destination: URL) async throws {
        var request = URLRequest(url: url)
        request.setValue(browserAgent, forHTTPHeaderField: "User-Agent")
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            session.downloadTask(with: request) { temp, response, error in
                if let error { cont.resume(throwing: XError.network(error.localizedDescription)); return }
                guard let temp, let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    cont.resume(throwing: XError.network("download failed")); return
                }
                do {
                    let fm = FileManager.default
                    if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                    try fm.moveItem(at: temp, to: destination)
                    cont.resume()
                } catch {
                    cont.resume(throwing: error)
                }
            }.resume()
        }
    }

    /// Suit un lien court t.co jusqu'au post.
    static func expand(_ link: String) async throws -> String {
        let full = link.lowercased().hasPrefix("http") ? link : "https://" + link
        guard let url = URL(string: full) else { throw XError.badLink }
        // Avec un navigateur, t.co renvoie une page ; avec un outil, une vraie redirection.
        let (data, http) = try await get(url, agent: "curl/8.4.0")
        if let final = http.url?.absoluteString, XLink.postID(in: final) != nil { return final }
        let html = String(decoding: data.prefix(4000), as: UTF8.self)
        if let r = html.range(of: #"https?://(x|twitter)\.com/[^"'\s<>]+/status/\d+"#, options: .regularExpression) {
            return String(html[r])
        }
        throw XError.badLink
    }

    // MARK: Lecture des réponses

    private static func json(_ data: Data) throws -> [String: Any] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw XError.notFound }
        return obj
    }

    private static func int(_ any: Any?) -> Int {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String, let n = Double(s) { return Int(n) }
        return 0
    }

    private static func double(_ any: Any?) -> Double {
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String, let n = Double(s) { return n }
        return 0
    }

    /// Parmi les versions d'une vidéo, le MP4 de meilleure qualité.
    static func bestMP4(_ variants: [[String: Any]]) -> String? {
        let mp4 = variants.filter { v in
            let type = (v["content_type"] as? String) ?? (v["container"] as? String) ?? ""
            let url = (v["url"] as? String) ?? ""
            return type.contains("mp4") || url.contains(".mp4")
        }
        return mp4.max { int($0["bitrate"]) < int($1["bitrate"]) }?["url"] as? String
    }

    /// L'adresse d'intégration de X (celle des posts intégrés dans les sites).
    static func parseSyndication(_ data: Data, _ id: String) throws -> XPost {
        let obj = try json(data)
        if (obj["__typename"] as? String) == "TweetTombstone" { throw XError.notFound }
        guard obj["id_str"] != nil || obj["text"] != nil else { throw XError.notFound }
        let user = obj["user"] as? [String: Any] ?? [:]
        let author = user["screen_name"] as? String ?? "i"
        var videos: [XVideo] = []
        for media in obj["mediaDetails"] as? [[String: Any]] ?? [] {
            let type = media["type"] as? String ?? ""
            guard type == "video" || type == "animated_gif" else { continue }
            let info = media["video_info"] as? [String: Any] ?? [:]
            guard let url = bestMP4(info["variants"] as? [[String: Any]] ?? []) else { continue }
            let size = media["original_info"] as? [String: Any] ?? [:]
            videos.append(XVideo(url: url, thumb: media["media_url_https"] as? String ?? "",
                                 width: int(size["width"]), height: int(size["height"]),
                                 duration: double(info["duration_millis"]) / 1000, isGIF: type == "animated_gif"))
        }
        return XPost(id: id, url: "https://x.com/\(author)/status/\(id)", author: author,
                     text: obj["text"] as? String ?? "", videos: videos, source: "x")
    }

    static func parseFx(_ data: Data, _ id: String) throws -> XPost {
        let obj = try json(data)
        guard let tweet = obj["tweet"] as? [String: Any] else { throw XError.notFound }
        let author = (tweet["author"] as? [String: Any])?["screen_name"] as? String ?? "i"
        let media = tweet["media"] as? [String: Any] ?? [:]
        var videos: [XVideo] = []
        for v in media["videos"] as? [[String: Any]] ?? [] {
            let best = bestMP4(v["variants"] as? [[String: Any]] ?? []) ?? bestMP4(v["formats"] as? [[String: Any]] ?? [])
            guard let url = best ?? (v["url"] as? String) else { continue }
            videos.append(XVideo(url: url, thumb: v["thumbnail_url"] as? String ?? "",
                                 width: int(v["width"]), height: int(v["height"]),
                                 duration: double(v["duration"]), isGIF: (v["type"] as? String) == "gif"))
        }
        return XPost(id: id, url: tweet["url"] as? String ?? "https://x.com/\(author)/status/\(id)", author: author,
                     text: tweet["text"] as? String ?? "", videos: videos, source: "fxtwitter")
    }

    static func parseVx(_ data: Data, _ id: String) throws -> XPost {
        let obj = try json(data)
        guard obj["tweetID"] != nil || obj["media_extended"] != nil else { throw XError.notFound }
        let author = obj["user_screen_name"] as? String ?? "i"
        var videos: [XVideo] = []
        for m in obj["media_extended"] as? [[String: Any]] ?? [] {
            let type = m["type"] as? String ?? ""
            guard type == "video" || type == "gif", let url = m["url"] as? String else { continue }
            let size = m["size"] as? [String: Any] ?? [:]
            videos.append(XVideo(url: url, thumb: m["thumbnail_url"] as? String ?? "",
                                 width: int(size["width"]), height: int(size["height"]),
                                 duration: double(m["duration_millis"]) / 1000, isGIF: type == "gif"))
        }
        return XPost(id: id, url: "https://x.com/\(author)/status/\(id)", author: author,
                     text: obj["text"] as? String ?? "", videos: videos, source: "vxtwitter")
    }
}

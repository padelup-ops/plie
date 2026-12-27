// Essais du cœur de SaveGIF (liens, jeton, lecture des réponses, plan des images, recherche, iCloud, fichiers).
// `swift run coretest` ; ajouter `live` pour interroger aussi les vrais services.
import Foundation

var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1; print("ÉCHEC  \(what)") }
}
func equal<T: Equatable>(_ a: T, _ b: T, _ what: String) {
    checks += 1
    if a != b { failures += 1; print("ÉCHEC  \(what) : obtenu \(a), attendu \(b)") }
}

// MARK: Liens
equal(XLink.clean("regarde https://x.com/a/status/123456789012?s=46). ok"), "https://x.com/a/status/123456789012?s=46", "lien extrait d'une phrase")
equal(XLink.postID(in: "https://x.com/ASHxy240113/status/2130368465982964207"), "2130368465982964207", "identifiant x.com")
equal(XLink.postID(in: "https://twitter.com/i/web/status/1349129669258448897?s=20"), "1349129669258448897", "identifiant twitter.com")
equal(XLink.postID(in: "https://mobile.twitter.com/u/statuses/1349129669258448897"), "1349129669258448897", "identifiant statuses")
equal(XLink.postID(in: "2130368465982964207"), "2130368465982964207", "identifiant seul")
equal(XLink.postID(in: "https://x.com/home"), nil, "pas d'identifiant")
equal(XLink.postID(in: "12345"), nil, "nombre trop court")
check(XLink.isShortLink("https://t.co/RgZOigHLlf"), "lien court")
check(XLink.isShortLink("t.co/RgZOigHLlf"), "lien court sans https")
check(!XLink.isShortLink("https://not.co/abc"), "pas un lien court")
check(XLink.looksValid("https://t.co/RgZOigHLlf"), "valide : lien court")
check(!XLink.looksValid("bonjour"), "invalide : texte")

// MARK: Jeton (comparé à JavaScript)
let known: [String: String] = [
    "2130368465982964207": "55wqzwda5q",
]
for (id, token) in known { equal(XToken.token(for: id), token, "jeton \(id)") }
if let path = ProcessInfo.processInfo.environment["TOKENS"],
   let data = FileManager.default.contents(atPath: path),
   let all = try? JSONDecoder().decode([String: String].self, from: data) {
    var bad = 0
    for (id, token) in all where XToken.token(for: id) != token {
        bad += 1
        if bad <= 5 { print("ÉCHEC  jeton \(id) : obtenu \(XToken.token(for: id)), attendu \(token)") }
    }
    checks += all.count; failures += bad
    print("jetons comparés à JavaScript : \(all.count), différents : \(bad)")
}
equal(XToken.radix36(35), "z", "radix 35")
equal(XToken.radix36(36), "10", "radix 36")
equal(XToken.radix36(0.5), "0.i", "radix 0.5")

// MARK: Lecture des réponses
let fx = #"{"code":200,"message":"OK","tweet":{"url":"https://x.com/u/status/1","id":"1","text":"hello","author":{"screen_name":"u"},"media":{"videos":[{"url":"https://video.twimg.com/a.mp4","thumbnail_url":"https://pbs.twimg.com/a.jpg","duration":12.5,"width":1280,"height":720,"type":"video","variants":[{"url":"https://video.twimg.com/a.m3u8","content_type":"application/x-mpegURL"},{"url":"https://video.twimg.com/low.mp4","bitrate":256000,"content_type":"video/mp4"},{"url":"https://video.twimg.com/high.mp4","bitrate":2176000,"content_type":"video/mp4"}]},{"url":"https://video.twimg.com/tweet_video/g.mp4","thumbnail_url":"t","duration":0,"width":214,"height":278,"type":"gif","variants":[{"url":"https://video.twimg.com/tweet_video/g.mp4","bitrate":0,"content_type":"video/mp4"}]}]}}}"#
do {
    let post = try XResolver.parseFx(Data(fx.utf8), "1")
    equal(post.videos.count, 2, "fx : deux vidéos")
    equal(post.videos.first?.url, "https://video.twimg.com/high.mp4", "fx : meilleure qualité")
    equal(post.videos.first?.isGIF, false, "fx : vidéo")
    equal(post.videos.last?.isGIF, true, "fx : GIF")
    equal(post.author, "u", "fx : auteur")
    equal(post.videos.first?.duration, 12.5, "fx : durée")
} catch { check(false, "fx : \(error)") }
do {
    _ = try XResolver.parseFx(Data(#"{"code":404,"message":"NOT_FOUND"}"#.utf8), "1")
    check(false, "fx 404 devrait échouer")
} catch { equal(error as? XError, XError.notFound, "fx : post introuvable") }

let vx = #"{"tweetID":"1","user_screen_name":"u","text":"yo","media_extended":[{"type":"image","url":"https://pbs.twimg.com/p.jpg"},{"type":"gif","url":"https://video.twimg.com/tweet_video/g.mp4","thumbnail_url":"t","size":{"width":214,"height":278},"duration_millis":0},{"type":"video","url":"https://video.twimg.com/v.mp4","thumbnail_url":"t","size":{"width":720,"height":1280},"duration_millis":8300}]}"#
do {
    let post = try XResolver.parseVx(Data(vx.utf8), "1")
    equal(post.videos.count, 2, "vx : les images sont ignorées")
    equal(post.videos.last?.duration, 8.3, "vx : durée")
    equal(post.videos.last?.height, 1280, "vx : hauteur")
} catch { check(false, "vx : \(error)") }

let synd = #"{"__typename":"Tweet","id_str":"1","text":"t","user":{"screen_name":"u"},"mediaDetails":[{"type":"photo","media_url_https":"p"},{"type":"animated_gif","media_url_https":"thumb","original_info":{"width":214,"height":278},"video_info":{"aspect_ratio":[107,139],"variants":[{"bitrate":0,"content_type":"video/mp4","url":"https://video.twimg.com/tweet_video/g.mp4"}]}},{"type":"video","media_url_https":"thumb2","original_info":{"width":1920,"height":1080},"video_info":{"duration_millis":30000,"variants":[{"content_type":"application/x-mpegURL","url":"m3u8"},{"bitrate":832000,"content_type":"video/mp4","url":"mid.mp4"},{"bitrate":2176000,"content_type":"video/mp4","url":"high.mp4"}]}}]}"#
do {
    let post = try XResolver.parseSyndication(Data(synd.utf8), "1")
    equal(post.videos.count, 2, "x : deux vidéos")
    equal(post.videos[0].isGIF, true, "x : GIF")
    equal(post.videos[1].url, "high.mp4", "x : meilleure qualité")
    equal(post.videos[1].duration, 30, "x : durée")
    equal(post.url, "https://x.com/u/status/1", "x : adresse du post")
} catch { check(false, "x : \(error)") }
do {
    _ = try XResolver.parseSyndication(Data(#"{"__typename":"TweetTombstone","tombstone":{}}"#.utf8), "1")
    check(false, "x : un post supprimé devrait échouer")
} catch { equal(error as? XError, XError.notFound, "x : post supprimé") }

// MARK: Géométrie
equal(Geometry.cropRect(width: 1280, height: 720, crop: .square), PixelRect(x: 280, y: 0, w: 720, h: 720), "carré dans un paysage")
equal(Geometry.cropRect(width: 720, height: 1280, crop: .square), PixelRect(x: 0, y: 280, w: 720, h: 720), "carré dans un portrait")
equal(Geometry.cropRect(width: 214, height: 278, crop: .original), PixelRect(x: 0, y: 0, w: 214, h: 278), "original")
equal(Geometry.cropRect(width: 1000, height: 1000, crop: .landscape).h, 563, "16:9 dans un carré")
let out1 = Geometry.outputSize(width: 1280, height: 720, maxWidth: 720)
equal(out1.w, 720, "largeur plafonnée"); equal(out1.h, 406, "hauteur paire")
let out2 = Geometry.outputSize(width: 214, height: 278, maxWidth: 720)
equal(out2.w, 214, "jamais agrandi"); equal(out2.h, 278, "jamais agrandi (hauteur)")
let out3 = Geometry.outputSize(width: 720, height: 2560, maxWidth: 720)
equal(out3.h, 1080, "hauteur plafonnée à 1080")
equal(Geometry.fit(width: 214, height: 278, inSquare: 512), PixelRect(x: 59, y: 0, w: 394, h: 512), "sticker centré")

// MARK: Plan des images
let p1 = FramePlan.make(duration: 2.25, edit: EditSettings())
equal(p1.sourceTimes.count, 33, "2,25 s à 15 images/s"); equal(p1.order, Array(0..<33), "ordre normal")
check(abs(p1.delay - 1.0 / 15) < 1e-9, "délai à 15 images/s")
let p2 = FramePlan.make(duration: 60, edit: EditSettings())
check(abs(p2.duration - 15) < 0.11, "plafonné à 15 s (obtenu \(p2.duration))")
equal(p2.sourceTimes.count, 150, "15 s à 10 images/s")
var e = EditSettings(); e.loop = .reverse
let p3 = FramePlan.make(duration: 2, edit: e, fps: 10)
equal(p3.order, Array((0..<20).reversed()), "inversé")
e.loop = .boomerang
let p4 = FramePlan.make(duration: 1, edit: e, fps: 10)
equal(p4.order, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 8, 7, 6, 5, 4, 3, 2, 1], "boomerang")
e = EditSettings(); e.speed = 2; e.start = 1; e.end = 3
let p5 = FramePlan.make(duration: 10, edit: e, fps: 10)
equal(p5.sourceTimes.count, 10, "2 s en vitesse double = 1 s"); check(abs(p5.sourceTimes[1] - 1.2) < 1e-9, "pas de 0,2 s")
e.speed = 0.5
let p6 = FramePlan.make(duration: 10, edit: e, fps: 10)
equal(p6.sourceTimes.count, 40, "2 s au ralenti = 4 s")
check(p6.sourceTimes.allSatisfy { $0 >= 1 && $0 < 3 }, "reste dans la coupe")
let p7 = FramePlan.make(duration: 0.03, edit: EditSettings())
equal(p7.sourceTimes.count, 1, "vidéo minuscule : au moins une image")
e = EditSettings(); e.loop = .boomerang
check(FramePlan.make(duration: 60, edit: e).duration <= 15.01, "boomerang plafonné à 15 s")
equal(FramePlan.fps(forDuration: 5, maxWidth: 480), 12, "480 : 12 images/s au plus")

// MARK: Taille cible
equal(SizeFit.nextWidth(current: 720, bytes: 5_000_000, budget: 0), 720, "sans limite : rien ne change")
equal(SizeFit.nextWidth(current: 720, bytes: 1_000_000, budget: 2_000_000), 720, "déjà sous la limite")
let nw = SizeFit.nextWidth(current: 720, bytes: 8_000_000, budget: 2_000_000)
check(nw < 360 && nw >= 300 && nw % 2 == 0, "quatre fois trop lourd : largeur à peu près divisée par deux (\(nw))")
equal(SizeFit.nextWidth(current: 130, bytes: 9_000_000, budget: 100_000), 120, "largeur minimale")
equal(SizeFit.nextFPS(current: 15, bytes: 9_000_000, budget: 2_000_000), 12, "moins d'images si très lourd")
equal(SizeFit.nextFPS(current: 15, bytes: 3_000_000, budget: 2_000_000), 15, "fluidité gardée si proche")
equal(sizeText(85_937), "84 KB", "taille en Ko"); equal(sizeText(3_500_000), "3.3 MB", "taille en Mo")
equal(ExportOptions(format: .gif, width: 720, target: "discord").budget, 9_800_000, "budget Discord")

// MARK: Recherche
var item = LibraryItem(id: "1-1", postURL: "https://x.com/u/status/1", author: "CatLover", text: "Drop your best reaction",
                       videoURL: "v", width: 214, height: 278, duration: 2.25, createdAt: Date(timeIntervalSince1970: 1000))
item.tags = ["cat", "night_sky"]; item.ocr = "Élégant"; item.collections = ["Réactions"]
check(Search.matches(item, query: ""), "recherche vide")
check(Search.matches(item, query: "chat"), "mot français pour une étiquette anglaise")
check(Search.matches(item, query: "CAT reaction"), "deux mots")
check(Search.matches(item, query: "elegant"), "sans accent")
check(Search.matches(item, query: "reactions"), "collection")
check(Search.matches(item, query: "night sky"), "étiquette en deux mots")
check(!Search.matches(item, query: "chien"), "absent")
check(Search.matches(item, query: "catlover"), "auteur")

// MARK: iCloud
func make(_ id: String, _ t: Double) -> LibraryItem {
    LibraryItem(id: id, postURL: "p", author: "a", text: "t", videoURL: "v", width: 1, height: 1, duration: 1,
                createdAt: Date(timeIntervalSince1970: t))
}
let remote = SyncState(items: [Sync.record(from: make("b", 2)), Sync.record(from: make("c", 3)), Sync.record(from: make("d", 4))], deleted: ["a"])
let merged = Sync.merge(local: [make("a", 1), make("b", 2)], localDeleted: ["d"], remote: remote)
equal(merged.toRemove, ["a"], "supprimé ailleurs : supprimé ici")
equal(merged.toAdd.map(\.id), ["c"], "ajouté ailleurs : ajouté ici (sauf s'il a été supprimé ici)")
equal(merged.state.items.map(\.id), ["c", "b"], "état fusionné, du plus récent au plus ancien")
equal(Set(merged.state.deleted), Set(["a", "d"]), "suppressions réunies")
let again = Sync.merge(local: [make("b", 2), make("c", 3)], localDeleted: ["d", "a"], remote: merged.state)
check(again.toAdd.isEmpty && again.toRemove.isEmpty, "deuxième passe : plus rien à faire")
let big = SyncState(items: (0..<5000).map { Sync.record(from: make("id\($0)", Double($0))) }, deleted: [])
check(Sync.encode(big).count <= 900_000, "tient dans la limite d'iCloud")
equal(Sync.decode(Sync.encode(remote)), remote, "aller-retour")
equal(Sync.decode(nil), SyncState(), "rien dans iCloud")

// MARK: Fichiers
let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("savegif-test-\(UUID().uuidString)")
let files = LibraryFiles(root: tmp)
files.save(make("x-1", 10)); files.save(make("x-2", 20))
equal(files.loadItems().map(\.id), ["x-2", "x-1"], "fiches relues, de la plus récente à la plus ancienne")
try? Data("v".utf8).write(to: files.mediaURL("x-1"))
check(files.exists(files.mediaURL("x-1")), "vidéo écrite"); equal(files.size(files.mediaURL("x-1")), 1, "taille")
files.delete("x-1")
equal(files.loadItems().map(\.id), ["x-2"], "fiche supprimée")
check(!files.exists(files.mediaURL("x-1")), "vidéo supprimée")
equal(files.deletedIDs, ["x-1"], "suppression mémorisée")
equal(files.item("x-2")?.id, "x-2", "fiche lue seule")
try? Data("g".utf8).write(to: files.newStickerURL("gif"))
equal(files.stickerFiles().count, 1, "sticker listé")
try? FileManager.default.removeItem(at: tmp)

// MARK: Vrais services
if CommandLine.arguments.contains("live") {
    let sem = DispatchSemaphore(value: 0)
    Task {
        do {
            let post = try await XResolver.resolve("https://x.com/ASHxy240113/status/2130368465982964207")
            print("réseau : \(XResolver.lastReport.joined(separator: " | "))")
            print("post \(post.id) de @\(post.author) via \(post.source) : \(post.videos.count) vidéo(s), \(post.videos.first?.url ?? "-")")
            check(post.videos.first?.url.contains("video.twimg.com") == true, "vidéo trouvée chez X")
            let dest = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("savegif-live.mp4")
            try await XResolver.download(URL(string: post.videos[0].url)!, to: dest)
            let size = (try? Data(contentsOf: dest).count) ?? 0
            check(size > 10_000, "vidéo téléchargée (\(size) octets)")
        } catch { check(false, "résolution réelle : \(error)") }
        do {
            _ = try await XResolver.resolve("https://x.com/i/status/1349129669258448897")
            check(false, "un post sans vidéo devrait échouer")
        } catch { equal(error as? XError, XError.noMedia, "post sans vidéo (\(XResolver.lastReport.joined(separator: " | ")))") }
        do {
            _ = try await XResolver.resolve("bonjour")
            check(false, "un texte quelconque devrait échouer")
        } catch { equal(error as? XError, XError.badLink, "mauvais lien") }
        sem.signal()
    }
    sem.wait()
}

print(failures == 0 ? "OK  \(checks) vérifications" : "\(failures) ÉCHEC(S) sur \(checks) vérifications")
exit(failures == 0 ? 0 : 1)

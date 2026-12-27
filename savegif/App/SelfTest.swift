// SAVEGIF : l'auto-test. Lancée avec « -shot selftest », l'app essaie pour de vrai tout ce qu'elle sait faire
// (trouver un post X, exporter, monter, faire un sticker, une Live Photo…) et écrit le résultat dans
// Documents/selftest. Le Mac du dépôt lit ce dossier. Les vidéos de démonstration sont dessinées par le code.
import AppIntents
import AVFoundation
import ImageIO
import Messages
import Observation
import Photos
import SwiftUI
import UIKit

// MARK: - Vidéos de démonstration

enum Demo {
    struct Clip {
        var id: String
        var title: String
        var width: Int
        var height: Int
        var seconds: Double
        /// Dessine l'image à l'instant t (de 0 à 1, la boucle se referme).
        var draw: (CGContext, CGSize, Double) -> Void
    }

    static let forest = UIColor(red: 0x16 / 255, green: 0x33 / 255, blue: 0, alpha: 1)
    static let lime = UIColor(red: 0x9f / 255, green: 0xe8 / 255, blue: 0x70 / 255, alpha: 1)

    static func text(_ string: String, size: CGFloat, color: UIColor, center: CGPoint) {
        let drawn = NSAttributedString(string: string, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .black),
            .foregroundColor: color,
        ])
        let box = drawn.size()
        drawn.draw(at: CGPoint(x: center.x - box.width / 2, y: center.y - box.height / 2))
    }

    static let clips: [Clip] = [
        Clip(id: "demo-1", title: "Bravo", width: 480, height: 480, seconds: 2) { ctx, size, t in
            forest.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            text("BRAVO", size: 104, color: .white, center: CGPoint(x: size.width / 2, y: size.height * 0.3))
            let x = size.width / 2 + size.width * 0.3 * CGFloat(sin(2 * Double.pi * t))
            let y = size.height * 0.82 - size.height * 0.25 * CGFloat(abs(sin(2 * Double.pi * t)))
            lime.setFill()
            ctx.fillEllipse(in: CGRect(x: x - 44, y: y - 44, width: 88, height: 88))
        },
        Clip(id: "demo-2", title: "Lol", width: 640, height: 360, seconds: 3) { ctx, size, t in
            lime.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            // Une étoile qui tourne.
            ctx.saveGState()
            ctx.translateBy(x: size.width * 0.27, y: size.height / 2)
            ctx.rotate(by: CGFloat(2 * Double.pi * t))
            let star = UIBezierPath()
            for i in 0..<10 {
                let radius: CGFloat = i % 2 == 0 ? 110 : 48
                let angle = CGFloat(i) * .pi / 5
                let point = CGPoint(x: radius * cos(angle), y: radius * sin(angle))
                if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.close()
            forest.setFill()
            star.fill()
            ctx.restoreGState()
            let pulse = 1 + 0.12 * CGFloat(sin(4 * Double.pi * t))
            text("LOL", size: 120 * pulse, color: forest, center: CGPoint(x: size.width * 0.7, y: size.height / 2))
        },
        Clip(id: "demo-3", title: "Smile", width: 360, height: 640, seconds: 2) { ctx, size, t in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let bob = 26 * CGFloat(sin(2 * Double.pi * t))
            let center = CGPoint(x: size.width / 2, y: size.height / 2 + bob)
            lime.setFill()
            ctx.fillEllipse(in: CGRect(x: center.x - 130, y: center.y - 130, width: 260, height: 260))
            forest.setFill()
            // Les yeux se ferment un instant à chaque boucle.
            let eye: CGFloat = t > 0.45 && t < 0.55 ? 6 : 38
            ctx.fillEllipse(in: CGRect(x: center.x - 62, y: center.y - 40 - eye / 2, width: 30, height: eye))
            ctx.fillEllipse(in: CGRect(x: center.x + 32, y: center.y - 40 - eye / 2, width: 30, height: eye))
            let smile = UIBezierPath()
            smile.move(to: CGPoint(x: center.x - 66, y: center.y + 34))
            smile.addQuadCurve(to: CGPoint(x: center.x + 66, y: center.y + 34), controlPoint: CGPoint(x: center.x, y: center.y + 104))
            smile.lineWidth = 14
            smile.lineCapStyle = .round
            forest.setStroke()
            smile.stroke()
        },
        Clip(id: "demo-4", title: "Yes", width: 480, height: 360, seconds: 2.4) { ctx, size, t in
            forest.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            // Des confettis qui tombent ; les mêmes à chaque image, grâce à un tirage qui repart du même point.
            var seed: UInt64 = 42
            func next() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            let colors: [UIColor] = [lime, .white, UIColor(red: 1, green: 0.82, blue: 0.3, alpha: 1), UIColor(red: 1, green: 0.5, blue: 0.6, alpha: 1)]
            for i in 0..<60 {
                let x = next() * size.width, start = next(), tilt = next() * .pi
                let y = ((start + CGFloat(t)).truncatingRemainder(dividingBy: 1)) * (size.height + 40) - 20
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: tilt + CGFloat(2 * Double.pi * t))
                colors[i % colors.count].setFill()
                ctx.fill(CGRect(x: -7, y: -4, width: 14, height: 8))
                ctx.restoreGState()
            }
            text("YES", size: 110, color: .white, center: CGPoint(x: size.width / 2, y: size.height / 2))
        },
    ]

    static func frames(_ clip: Clip, fps: Int = 20) -> RenderedFrames {
        let count = Int((clip.seconds * Double(fps)).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: clip.width, height: clip.height)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let images = (0..<count).compactMap { i -> CGImage? in
            renderer.image { clip.draw($0.cgContext, size, Double(i) / Double(count)) }.cgImage
        }
        return RenderedFrames(images: images, delay: 1 / Double(fps), width: clip.width, height: clip.height)
    }
}

// MARK: - Auto-test

/// Garantit qu'une réponse n'est donnée qu'une fois.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false

    func first() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}

@MainActor @Observable
final class SelfTest {
    var lines: [String] = []
    var finished = false
    private var failures = 0
    private var liveID: String?
    private let files = LibraryFiles.shared
    private let out: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        out = documents.appendingPathComponent("selftest", isDirectory: true)
    }

    private func ok(_ name: String, _ pass: Bool, _ detail: String = "") {
        lines.append((pass ? "OK    " : "ECHEC ") + name + (detail.isEmpty ? "" : " : " + detail))
        if !pass { failures += 1 }
        write()
    }

    private func info(_ name: String, _ detail: String) {
        lines.append("INFO  " + name + " : " + detail)
        write()
    }

    private func write() {
        try? lines.joined(separator: "\n").write(to: out.appendingPathComponent("selftest.txt"), atomically: true, encoding: .utf8)
    }

    /// Une étape qui échoue est notée, et les suivantes sont quand même essayées.
    private func step(_ name: String, _ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            ok(name, false, (error as? LocalizedError)?.errorDescription ?? "\(error)")
        }
    }

    private func keep(_ url: URL, as name: String) {
        let copy = out.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: copy)
        try? FileManager.default.copyItem(at: url, to: copy)
    }

    private func unwrap<T>(_ value: T?) -> T? { value }

    func run() async {
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        info("stockage", files.isShared ? "dossier partagé avec le clavier et les extensions"
                                        : "dossier de l'app seule (pas de groupe d'apps dans ce build non signé)")
        info("iCloud", CloudSync.available ? "compte connecté" : "aucun compte iCloud sur ce simulateur")

        await step("vidéos de démonstration") {
            for (i, clip) in Demo.clips.enumerated() where files.item(clip.id) == nil || !files.exists(files.mediaURL(clip.id)) {
                let frames = try await offMain { Demo.frames(clip) }
                try await Encode.movie(frames, to: files.mediaURL(clip.id))
                let item = LibraryItem(id: clip.id, postURL: "", author: "savegif", text: clip.title, videoURL: "",
                                       width: clip.width, height: clip.height, duration: clip.seconds,
                                       createdAt: Date(timeIntervalSinceNow: -Double(i + 1) * 3600))
                _ = try await Importer.register(item, files: files)
            }
            let made = Demo.clips.filter { files.exists(files.mediaURL($0.id)) && files.exists(files.thumbURL($0.id)) }.count
            ok("vidéos de démonstration", made == Demo.clips.count, "\(made)/\(Demo.clips.count) écrites en H.264")
        }

        if Shot.demoOnly {
            // Captures de la fiche App Store : rien d'autre que les GIFs de démonstration dans la bibliothèque.
            info("post X réel", "pas demandé : GIFs de démonstration seulement")
        } else {
            await step("post X réel") {
                let post = try await XResolver.resolve(Shot.example)
                let added = try await Importer.add(post, files: files)
                liveID = added.first?.id
                let size = added.first.map { sizeText(files.size(files.mediaURL($0.id))) } ?? "?"
                ok("post X réel", !added.isEmpty, "@\(post.author), \(added.count) vidéo(s), \(size), source : \(post.source)")
            }
            info("sources interrogées", XResolver.lastReport.joined(separator: " | "))
        }

        await step("lien sans rapport") {
            do {
                _ = try await XResolver.resolve("bonjour")
                ok("lien sans rapport", false, "accepté à tort")
            } catch let error as XError {
                ok("lien sans rapport", error == .badLink, "refusé : " + (error.errorDescription ?? ""))
            }
        }

        let main = liveID ?? "demo-1"

        await step("export GIF 720") {
            let made = try await Exporter.gif(video: files.mediaURL(main), edit: EditSettings(), width: 720, budget: 0, name: "test-720")
            let count = Encode.frameCount(of: made.url)
            keep(made.url, as: "export-720.gif")
            ok("export GIF 720", count > 1 && made.bytes > 0, "\(made.width)×\(made.height), \(count) images, \(sizeText(made.bytes))")
        }

        await step("taille cible") {
            let video = files.mediaURL("demo-4")
            let full = try await Exporter.gif(video: video, edit: EditSettings(), width: 720, budget: 0, name: "test-full")
            let budget = full.bytes / 3
            let made = try await Exporter.gif(video: video, edit: EditSettings(), width: 720, budget: budget, name: "test-budget")
            keep(made.url, as: "export-cible.gif")
            ok("taille cible", made.bytes <= budget && !made.overBudget,
               "sans limite : \(sizeText(full.bytes)) en \(full.width) px ; limite \(sizeText(budget)) : \(sizeText(made.bytes)) en \(made.width) px, \(made.frames) images")
        }

        await step("montage GIF") {
            var edit = EditSettings()
            edit.start = 0.5
            edit.end = 2.5
            edit.crop = .square
            edit.speed = 2
            edit.loop = .reverse
            edit.caption = "test"
            let made = try await Exporter.gif(video: files.mediaURL("demo-2"), edit: edit, width: 480, budget: 0, name: "test-montage")
            let seconds = Self.gifSeconds(made.url)
            keep(made.url, as: "export-montage.gif")
            ok("montage GIF (carré, coupé à 2 s, vitesse 2, inversé, texte)", made.width == made.height && abs(seconds - 1) < 0.25,
               "\(made.width)×\(made.height), \(made.frames) images, " + String(format: "%.2f s", seconds))
        }

        await step("montage MP4") {
            var edit = EditSettings()
            edit.crop = .portrait
            edit.loop = .boomerang
            let made = try await Exporter.mp4(video: files.mediaURL("demo-2"), edit: edit, name: "test-montage")
            let info = try await FrameRenderer.info(made.url)
            keep(made.url, as: "export-montage.mp4")
            let ratio = Double(info.width) / Double(max(info.height, 1))
            ok("montage MP4 (4:5, boomerang)", abs(ratio - 0.8) < 0.03 && info.duration > 5,
               "\(info.width)×\(info.height), " + String(format: "%.1f s", info.duration) + " pour une vidéo de 3 s")
        }

        await step("MP4 d'origine") {
            let made = try await Exporter.mp4(video: files.mediaURL(main), edit: EditSettings(), name: "test-origine")
            ok("MP4 d'origine", made.bytes > 0 && made.bytes == files.size(files.mediaURL(main)), "copie exacte, \(sizeText(made.bytes))")
        }

        await stickers(main)
        await livePhoto(main)
        await photos(main)
        await prepareLibrary()

        let found = Library.shared.filtered(query: "bravo", favoritesOnly: false, collection: nil).map(\.id)
        ok("recherche par le texte lu dans le GIF", found.contains("demo-1"), "« bravo » trouve \(found)")
        let tagged = Library.shared.items.filter { !$0.tags.isEmpty }.count
        let distinct = Set(Library.shared.items.map { $0.tags.sorted().joined(separator: ",") }).count
        info("reconnaissance d'images", "\(tagged)/\(Library.shared.items.count) GIFs ont reçu des étiquettes"
             + (distinct <= 1 && Library.shared.items.count > 1 ? " ; toutes identiques : pas fiable sur cet appareil" : ""))

        await pro()

        if !Shot.demoOnly {
            await step("raccourci « Enregistrer un GIF de X »") {
                let intent = SaveGIFIntent()
                intent.link = Shot.example
                intent.saveToPhotos = false
                let result = try await intent.perform()
                let file: IntentFile? = unwrap(result.value)
                ok("raccourci « Enregistrer un GIF de X »", file?.filename.hasSuffix(".gif") == true,
                   "rend le fichier " + (file?.filename ?? "aucun"))
            }
        }

        await step("raccourci « Obtenir mon dernier GIF »") {
            let result = try await LatestGIFIntent().perform()
            let file: IntentFile? = unwrap(result.value)
            ok("raccourci « Obtenir mon dernier GIF »", file?.filename.hasSuffix(".gif") == true, "rend le fichier " + (file?.filename ?? "aucun"))
        }

        leaveFree()
        lines.append("")
        lines.append(failures == 0 ? "TOUT EST BON" : "\(failures) ECHEC(S)")
        write()
        try? "fini".write(to: out.appendingPathComponent("fini.txt"), atomically: true, encoding: .utf8)
        finished = true
    }

    private func stickers(_ main: String) async {
        for old in files.stickerFiles() { files.deleteSticker(old) }
        await step("détourage") {
            let cut = try await StickerMaker.render(video: files.mediaURL(main), animated: true, cutout: true)
            let done = cut.images.count - cut.filterFailures
            if done > 0 {
                let url = try await StickerMaker.save(cut)
                keep(url, as: "sticker-detoure.gif")
                info("détourage", "\(done)/\(cut.images.count) images détourées")
            } else {
                info("détourage", "indisponible ici (" + Cutout.lastError + ") : l'app garde alors l'image entière et le dit")
            }
        }
        await step("sticker animé") {
            var heavy = 0, webpBad = 0, made = 0
            var first: URL?
            for id in [main, "demo-1", "demo-3", "demo-4"] where files.exists(files.mediaURL(id)) {
                let frames = try await StickerMaker.render(video: files.mediaURL(id), animated: true, cutout: false)
                let url = try await StickerMaker.save(frames)
                made += 1
                if first == nil { first = url }
                if files.size(url) > StickerMaker.maxBytes || Encode.frameCount(of: url) < 2 { heavy += 1 }
                let webp = files.webpURL(forSticker: url)
                let shape = Self.webpShape(webp)
                if shape.width != 512 || shape.height != 512 || shape.frames < 2 || files.size(webp) > WhatsApp.maxBytes(animated: true) { webpBad += 1 }
                // Deux stickers ne doivent pas porter le même nom (le nom vient de l'heure).
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            if let first {
                keep(first, as: "sticker.gif")
                keep(files.webpURL(forSticker: first), as: "sticker.webp")
                let shape = Self.webpShape(files.webpURL(forSticker: first))
                info("premier sticker", "GIF \(sizeText(files.size(first))), \(Encode.frameCount(of: first)) images ; WebP \(shape.width)×\(shape.height), \(shape.frames) images, \(sizeText(files.size(files.webpURL(forSticker: first))))")
            }
            ok("stickers animés pour iMessage (500 Ko au plus)", made >= 3 && heavy == 0, "\(made) créés, \(heavy) hors limite")
            ok("stickers animés pour WhatsApp (WebP 512 × 512, 500 Ko au plus)", made >= 3 && webpBad == 0, "\(made) créés, \(webpBad) hors limite")
        }
        await step("sticker fixe") {
            let frames = try await StickerMaker.render(video: files.mediaURL("demo-3"), animated: false, cutout: false)
            let url = try await StickerMaker.save(frames)
            let webp = files.webpURL(forSticker: url)
            keep(url, as: "sticker-fixe.png")
            let tray = StickerMaker.tray(from: url)
            ok("sticker fixe", url.pathExtension == "png" && files.size(url) <= StickerMaker.maxBytes && files.exists(webp)
               && files.size(webp) <= WhatsApp.maxBytes(animated: false) && tray != nil,
               "PNG \(sizeText(files.size(url))), WebP \(sizeText(files.size(webp))), icône de paquet \(tray?.count ?? 0) octets")
        }
        // Le tiroir iMessage ne montre que les fichiers que Messages accepte.
        let all = files.stickerFiles()
        let accepted = all.filter { (try? MSSticker(contentsOfFileURL: $0, localizedDescription: "Sticker")) != nil }.count
        ok("stickers acceptés par Messages", accepted == all.count && !all.isEmpty, "\(accepted)/\(all.count)")
        Library.shared.reload()
    }

    /// La version gratuite (trois essais, puis l'écran d'achat ; clavier et raccourcis fermés), puis Pro.
    private func pro() async {
        let store = ProStore.shared
        #if targetEnvironment(simulator)
        store.simulatorPro(false)
        store.resetTries()
        var granted = 0
        for _ in 0..<ProAccess.freeTries where store.allow(.editor) {
            granted += 1
            _ = store.used()
        }
        let extra = store.allow(.sticker)
        ok("version gratuite : \(ProAccess.freeTries) essais, puis l'écran d'achat", granted == ProAccess.freeTries && !extra && store.paywall,
           "\(granted) créations accordées ; la suivante est " + (extra ? "acceptée" : "refusée") + ", écran d'achat " + (store.paywall ? "ouvert" : "fermé"))
        store.paywall = false
        ok("version gratuite : le clavier lit « pas débloqué »", !ProAccess.unlocked)
        var refusal = "aucun refus"
        do {
            _ = try await LatestGIFIntent().perform()
        } catch let failure as IntentFailure {
            refusal = failure.text
        } catch {
            refusal = error.localizedDescription
        }
        ok("version gratuite : le raccourci « Obtenir mon dernier GIF » demande Pro", refusal == ProAccess.lockedText, refusal)
        store.simulatorPro(true)
        ok("Pro : tout est ouvert, le clavier le sait", store.isPro && store.allow(.livePhoto) && !store.paywall && ProAccess.unlocked)
        #else
        info("SaveGIF Pro", "les deux modes ne se simulent que sur le simulateur")
        #endif
    }

    /// Après l'auto-test : la version gratuite, essais intacts (c'est elle que les captures montrent).
    private func leaveFree() {
        #if targetEnvironment(simulator)
        ProStore.shared.simulatorPro(false)
        #endif
        ProStore.shared.resetTries()
    }

    private func livePhoto(_ main: String) async {
        await step("Live Photo") {
            let made = try await LivePhoto.make(video: files.mediaURL(main), edit: EditSettings(), name: "test")
            keep(made.photo, as: "live.jpg")
            keep(made.movie, as: "live.mov")
            let paired = await Self.isLivePhoto(photo: made.photo, movie: made.movie)
            ok("Live Photo : la photo et la vidéo forment une paire pour iOS", paired,
               "photo \(sizeText(files.size(made.photo))), vidéo \(sizeText(files.size(made.movie))), \(made.frames) images")
            guard PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized else {
                ok("Live Photo : enregistrement dans Photos", false, "l'accès à Photos n'a pas été donné à ce simulateur")
                return
            }
            try await PhotoSaver.saveLivePhoto(photo: made.photo, video: made.movie)
            ok("Live Photo : enregistrement dans Photos", true)
        }
    }

    private func photos(_ main: String) async {
        await step("enregistrement dans Photos") {
            guard PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized else {
                ok("enregistrement dans Photos", false, "l'accès à Photos n'a pas été donné à ce simulateur")
                return
            }
            let made = try await Exporter.gif(video: files.mediaURL(main), edit: EditSettings(), width: 480, budget: 0, name: "test-photos")
            try await PhotoSaver.save(made.url, isVideo: false)
            ok("enregistrement d'un GIF dans Photos", true, sizeText(made.bytes))
            try await PhotoSaver.save(files.mediaURL(main), isVideo: true)
            ok("enregistrement d'un MP4 dans Photos", true)
        }
    }

    /// Ce que l'app fait en arrière-plan après chaque ajout : le GIF du clavier et l'analyse du contenu.
    private func prepareLibrary() async {
        let items = files.loadItems()
        var ready = 0
        for item in items {
            await Importer.ensureKeyboardGIF(item, files: files)
            let found = await Analysis.analyze(files.mediaURL(item.id))
            var fresh = item
            // Le simulateur donne les mêmes étiquettes à toutes les images : on ne les montre pas sur la fiche.
            fresh.tags = Shot.demoOnly ? [] : found.tags
            fresh.ocr = found.ocr
            fresh.analyzed = true
            if item.id == "demo-1" { fresh.favorite = true }
            if item.id == "demo-1" || item.id == "demo-4" { fresh.collections = [tr("Reactions", "Réactions")] }
            files.save(fresh)
            let gif = files.gifURL(item.id)
            if files.exists(gif), files.size(gif) <= 3_000_000, Encode.frameCount(of: gif) > 1 { ready += 1 }
            info("contenu de \(item.id)", "étiquettes : " + (found.tags.isEmpty ? "aucune" : found.tags.joined(separator: ", "))
                 + " ; texte lu : " + (found.ocr.isEmpty ? "aucun" : found.ocr))
        }
        Library.shared.reload()
        ok("GIFs prêts pour le clavier (3 Mo au plus)", ready == items.count && !items.isEmpty, "\(ready)/\(items.count)")
    }

    // MARK: Relectures

    /// Durée d'un GIF, relue dans le fichier.
    static func gifSeconds(_ url: URL) -> Double {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return 0 }
        var total = 0.0
        for i in 0..<CGImageSourceGetCount(source) {
            let all = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let gif = all?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            total += (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0
        }
        return total
    }

    /// Taille et nombre d'images d'un WebP animé, relus dans le fichier.
    static func webpShape(_ url: URL) -> (width: Int, height: Int, frames: Int) {
        guard let data = try? Data(contentsOf: url), data.count > 30 else { return (0, 0, 0) }
        let bytes = [UInt8](data)
        guard bytes[0...3].elementsEqual("RIFF".utf8), bytes[8...11].elementsEqual("WEBP".utf8) else { return (0, 0, 0) }
        var width = 0, height = 0, frames = 0
        var i = 12
        while i + 8 <= bytes.count {
            let tag = String(decoding: bytes[i..<(i + 4)], as: UTF8.self)
            let size = Int(bytes[i + 4]) | Int(bytes[i + 5]) << 8 | Int(bytes[i + 6]) << 16 | Int(bytes[i + 7]) << 24
            if tag == "VP8X", i + 18 <= bytes.count {
                width = 1 + (Int(bytes[i + 12]) | Int(bytes[i + 13]) << 8 | Int(bytes[i + 14]) << 16)
                height = 1 + (Int(bytes[i + 15]) | Int(bytes[i + 16]) << 8 | Int(bytes[i + 17]) << 16)
            }
            if tag == "ANMF" { frames += 1 }
            i += 8 + size + (size & 1)
        }
        return (width, height, frames)
    }

    /// Demande à iOS si la photo et la vidéo forment bien une Live Photo.
    static func isLivePhoto(photo: URL, movie: URL) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let once = Once()
            _ = PHLivePhoto.request(withResourceFileURLs: [photo, movie], placeholderImage: nil, targetSize: .zero,
                                    contentMode: .aspectFit) { live, info in
                if info[PHLivePhotoInfoErrorKey] != nil {
                    if once.first() { continuation.resume(returning: false) }
                } else if (info[PHLivePhotoInfoIsDegradedKey] as? Bool) != true {
                    if once.first() { continuation.resume(returning: live != nil) }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                if once.first() { continuation.resume(returning: false) }
            }
        }
    }
}

struct SelfTestView: View {
    @State private var test = SelfTest()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Logo(size: 18)
                    Text("auto-test")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Theme.forest)
                    Spacer()
                    if !test.finished { ProgressView().tint(Theme.forest) }
                }
                .padding(.bottom, 6)
                ForEach(test.lines.indices, id: \.self) { i in
                    Text(test.lines[i])
                        .font(.system(size: 9.5, weight: test.lines[i].hasPrefix("ECHEC") ? .bold : .regular, design: .monospaced))
                        .foregroundStyle(test.lines[i].hasPrefix("ECHEC") ? Theme.red : test.lines[i].hasPrefix("INFO") ? Theme.gray : Theme.forest)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .background(Color.white)
        .task { await test.run() }
    }
}

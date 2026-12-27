import AVFoundation
import CoreGraphics
import Metal
import Photos
import UIKit
import Vision

// L'autotest : l'appli rend elle-même des images d'essai et les écrit dans ses documents, sans attendre l'horloge.
// Les captures automatiques (GitHub Actions) le lancent dans le simulateur avec `-selftest`, puis récupèrent le
// dossier. Rien de ceci ne tourne chez les utilisateurs.

enum SelfTest {
    /// Les instants de la démonstration à rendre : (instant en secondes, nom du fichier).
    private static let moments: [(Double, String)] = [
        (3.2, "vague-charge"), (4.3, "vague-tir"), (9.4, "orbe"), (10.45, "orbe-lance"),
        (13.3, "poing"), (14.05, "poing-frappe"), (17.2, "rayon"), (22.5, "aura"),
        (27.6, "astre"), (29.0, "astre-eclat"), (32.6, "fusion-orbes"), (34.8, "fusion-charge"), (36.1, "fusion-tir"),
        (43.2, "souffle"), (47.8, "bouclier"), (51.8, "lame"), (52.65, "croissant"), (59.0, "ailes"),
        (63.2, "nuit-sceau"), (65.0, "nuit-ouverture"), (69.0, "nuit"), (76.0, "braises-ouverture"), (80.0, "braises"),
        (87.0, "abysse-ouverture"), (91.0, "abysse"), (97.0, "doubles"), (100.0, "doubles-tenus"),
    ]

    static func run(_ names: String, dojo: Dojo) -> String {
        let wanted = names.lowercased().split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
        func wants(_ name: String) -> Bool { wanted.isEmpty || wanted.contains("tout") || wanted.contains(name) }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("selftest")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var lines: [String] = []
        // Le compte rendu est réécrit après chaque partie : si l'appli s'arrête en route, ce qui précède reste.
        func note(_ more: [String]) {
            lines.append(contentsOf: more)
            try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("rapport.txt"), atomically: true, encoding: .utf8)
        }
        if wants("sonde") { note(probe()) }
        if dojo.renderer == nil { note(["rendu : Metal n'a pas démarré (programmes refusés ?)"]) }
        if wants("demo") { note(demo(dojo, dir)) }
        if wants("mains") { note(hands(dojo, dir)) }
        if wants("film") { note(film(dojo, dir)) }
        try? "ok".write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
        return lines.joined(separator: "\n")
    }

    /// Un tirage au hasard reproductible : les mêmes images à chaque essai.
    private static func dice(_ seed: UInt64) -> () -> Double {
        var state = seed
        return {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(UInt64(1) << 53)
        }
    }

    private static func save(_ dojo: Dojo, _ dir: URL, _ name: String) -> Bool {
        guard let renderer = dojo.renderer, renderer.commit(drawable: nil, wait: true), let shot = renderer.read(),
              let image = Recorder.image(bytes: shot.bytes, width: shot.width, height: shot.height),
              let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.86) else { return false }
        return (try? data.write(to: dir.appendingPathComponent(name + ".jpg"))) != nil
    }

    // MARK: La démonstration, image par image

    private static func demo(_ dojo: Dojo, _ dir: URL) -> [String] {
        guard dojo.renderer != nil else { return ["démo : pas de rendu"] }
        var out: [String] = []
        let start = CFAbsoluteTimeGetCurrent()
        // La taille de l'écran intérieur de l'iPhone Duo, déplié.
        dojo.offscreen(width: 1600, height: 1126, points: CGSize(width: 951, height: 669))
        dojo.setMode(.demo)
        dojo.demo.seek(0)
        dojo.engine.reset()
        dojo.engine.rand = dice(7)
        dojo.fx.rand = dice(11)
        var next = 0, steps = 0, seen: [String] = []
        while next < moments.count, steps < 4000 {
            let (at, name) = moments[next]
            let last = dojo.demo.t + 1.0 / 30 >= at
            dojo.advance(1.0 / 30, Double(steps) / 30, draws: last)
            steps += 1
            if let label = dojo.engine.label, seen.last != label { seen.append(label) }
            if last {
                let ok = save(dojo, dir, String(format: "demo-%02d-%@", next + 1, name))
                out.append(String(format: "démo %05.2f s %@ : %@, technique %@", at, name, ok ? "ok" : "ÉCHEC", dojo.engine.label ?? "-"))
                next += 1
            }
        }
        out.append("démo : \(steps) pas, \(Int((CFAbsoluteTimeGetCurrent() - start) * 1000)) ms ; techniques vues : \(seen.joined(separator: " "))")
        return out
    }

    // MARK: Un film

    /// Ce que l'on a pu lire d'un film une fois écrit.
    private final class FilmFacts { var text = "illisible"; var photo = 0; var library = "pas de réponse (demande d'autorisation à l'écran ?)" }

    /// Trois secondes de démonstration passent par l'enregistreur, comme quand on touche « Filmer », avec le son si
    /// le moteur audio démarre ici. Le film n'est pas rangé dans Photos : il est gardé dans le dossier de l'autotest
    /// (film.mp4), et l'on note sa durée, sa taille et ses pistes.
    private static func film(_ dojo: Dojo, _ dir: URL) -> [String] {
        guard let renderer = dojo.renderer else { return ["film : pas de rendu"] }
        // Chaque étape franchie est notée aussitôt : si l'appli s'arrête, on sait où.
        var steps: [String] = []
        func mark(_ step: String) {
            steps.append(step)
            try? steps.joined(separator: "\n").write(to: dir.appendingPathComponent("film-etapes.txt"), atomically: true, encoding: .utf8)
        }
        let W = 1280, H = 900
        dojo.offscreen(width: W, height: H, points: CGSize(width: 951, height: 669))
        dojo.setMode(.demo)
        // La vague d'énergie : la charge, puis le tir.
        dojo.demo.seek(DEMO_STARTS["wave"] ?? 1.6)
        dojo.engine.reset()
        mark("démonstration placée")
        dojo.sound.start()
        let sound = dojo.sound.format
        mark("moteur audio demandé : \(sound.map { "\($0.sampleRate) Hz, \($0.channelCount) canaux" } ?? "à l'arrêt")")
        guard dojo.recorder.start(width: W, height: H, sound: sound) else { return ["film : l'enregistreur n'a pas démarré"] }
        mark("enregistreur démarré")
        dojo.sound.onBuffer = { buffer, when in dojo.recorder.add(buffer, when) }
        mark("écoute du son posée")
        let facts = FilmFacts()
        let begin = CACurrentMediaTime()
        var last = begin, frames = 0
        while CACurrentMediaTime() - begin < 3 {
            let now = CACurrentMediaTime()
            dojo.advance(min(0.1, max(0.001, now - last)), now, draws: true)
            last = now
            let index = frames
            renderer.commit(drawable: nil, wait: true) { texture in
                dojo.recorder.add(texture)
                // « Photo » prend le même chemin dans l'appli : une copie de l'image finie, puis un PNG.
                if index == 20, let shot = renderer.read(texture),
                   let png = Recorder.png(bytes: shot.bytes, width: shot.width, height: shot.height) {
                    try? png.write(to: dir.appendingPathComponent("photo.png"))
                    facts.photo = png.count
                }
            }
            frames += 1
            if frames <= 3 || frames % 30 == 0 { mark("image \(frames)") }
            Thread.sleep(forTimeInterval: 0.012)
        }
        dojo.sound.onBuffer = nil
        mark("\(frames) images, fermeture demandée")
        let done = DispatchSemaphore(value: 0)
        let kept = dir.appendingPathComponent("film.mp4")
        dojo.recorder.close { url in
            guard let url = url else { facts.text = "l'écriture a échoué"; done.signal(); return }
            try? FileManager.default.moveItem(at: url, to: kept)
            Task.detached {
                let asset = AVURLAsset(url: kept)
                let seconds = (try? await asset.load(.duration).seconds) ?? 0
                let pictures = (try? await asset.loadTracks(withMediaType: .video)) ?? []
                let sounds = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
                var size = CGSize.zero
                if let track = pictures.first { size = (try? await track.load(.naturalSize)) ?? .zero }
                let bytes = ((try? FileManager.default.attributesOfItem(atPath: kept.path))?[.size] as? NSNumber)?.intValue ?? 0
                facts.text = String(format: "%.2f s, %d x %d, %d Ko, image : %@, son : %@", seconds, Int(size.width), Int(size.height),
                                    bytes / 1024, pictures.isEmpty ? "non" : "oui", sounds.isEmpty ? "non" : "oui")
                done.signal()
            }
        }
        let waited = done.wait(timeout: .now() + 20)
        dojo.sound.stop()
        mark("film fermé")
        // Le rangement dans Photos, en ajout seul comme dans l'appli. Les réponses n'arrivent pas sur le fil principal,
        // qui attend ici.
        if waited == .success, FileManager.default.fileExists(atPath: kept.path) {
            let stored = DispatchSemaphore(value: 0)
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    facts.library = "ajout non autorisé (état \(status.rawValue))"
                    stored.signal()
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: kept, options: nil)
                }, completionHandler: { ok, error in
                    facts.library = ok ? "film rangé" : "refus : \(error?.localizedDescription ?? "sans raison donnée")"
                    stored.signal()
                })
            }
            _ = stored.wait(timeout: .now() + 12)
        } else {
            facts.library = "rien à ranger"
        }
        return ["film : \(frames) images rendues en 3 s, moteur audio \(sound != nil ? "en marche" : "à l'arrêt") ; "
                + (waited == .success ? facts.text : "pas de réponse de l'enregistreur"),
                "photo : " + (facts.photo > 0 ? "\(facts.photo / 1024) Ko" : "ÉCHEC"),
                "Photos : " + facts.library]
    }

    // MARK: Des photos de mains

    /// Chaque photo du dossier Documents/mains est donnée à l'appli à la place de la caméra et suit le même chemin
    /// qu'une image filmée : recadrage à l'écran, miroir, moteur de gestes, effets. Le suivi (mains, corps, silhouette)
    /// est celui que le Mac a calculé avec le code de l'appli quand il est fourni à côté de la photo (photo.jpg.suivi),
    /// car le simulateur ne fait pas tourner Vision ; sinon il est calculé ici.
    private static func hands(_ dojo: Dojo, _ dir: URL) -> [String] {
        guard dojo.renderer != nil else { return ["mains : pas de rendu"] }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("mains")
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() != "suivi" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { return ["mains : aucune photo fournie"] }
        var out: [String] = []
        let skeleton = dojo.skeleton
        for (n, file) in files.enumerated() {
            guard let loaded = UIImage(contentsOfFile: file.path), let picture = upright(loaded, longSide: 1280),
                  let buffer = cameraFrame(picture.bytes, picture.width, picture.height) else {
                out.append("mains \(file.lastPathComponent) : illisible")
                continue
            }
            let given = detection(file.appendingPathExtension("suivi"))
            let found = given ?? dojo.tracker.read(image: picture.image)
            // La scène a la forme d'un écran, pas celle de la photo : l'image y est recadrée comme celle de la caméra.
            let wide = picture.width >= picture.height
            dojo.offscreen(width: wide ? 1600 : 900, height: wide ? 1126 : 1950,
                           points: wide ? CGSize(width: 951, height: 669) : CGSize(width: 440, height: 956))
            dojo.setMode(.live)
            dojo.skeleton = true
            dojo.engine.rand = dice(3)
            dojo.fx.rand = dice(5)
            // Deux photos sur trois comme la caméra de face (en miroir), la troisième comme la caméra de dos.
            let side: AVCaptureDevice.Position = n % 3 == 2 ? .back : .front
            let start = CACurrentMediaTime()
            var labels: [String] = []
            for k in 0..<60 {
                let t = start + Double(k) / 30
                dojo.camera.inject(buffer, position: side)
                // Le suivi rend un résultat une image sur deux, comme sur un appareil.
                if k % 2 == 0 { dojo.tracker.place(found, at: t) }
                dojo.advance(1.0 / 30, t, draws: true)
                if let label = dojo.engine.label, labels.last != label { labels.append(label) }
            }
            let ok = save(dojo, dir, String(format: "mains-%02d", n + 1))
            let shapes = dojo.engine.slots.filter { $0.present }.map { $0.shape }.joined(separator: "+")
            out.append("mains \(file.lastPathComponent) \(picture.width)x\(picture.height), caméra de \(side == .front ? "face" : "dos"), "
                       + "suivi \(given != nil ? "du Mac" : "d'ici") : \(found.hands.count) main(s) [\(shapes)], corps \(found.pose != nil ? "vu" : "non vu"), "
                       + "silhouette \(found.mask != nil ? "oui" : "non"), techniques \(labels.isEmpty ? "-" : labels.joined(separator: " ")), image \(ok ? "ok" : "ÉCHEC")")
        }
        dojo.skeleton = skeleton
        dojo.tracker.reset()
        dojo.setMode(.home)
        if let why = dojo.tracker.handError { out.append("mains : Vision refuse les mains ici : \(why)") }
        if let why = dojo.tracker.bodyError { out.append("mains : Vision refuse le corps ici : \(why)") }
        if let why = dojo.tracker.maskError { out.append("mains : Vision refuse la silhouette ici : \(why)") }
        return out
    }

    /// Une photo (octets BGRA) dans une mémoire d'image comme celles que donne la caméra.
    private static func cameraFrame(_ bytes: [UInt8], _ width: Int, _ height: Int) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        let wanted: [CFString: Any] = [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]()]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, wanted as CFDictionary, &made)
        guard let buffer = made else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(buffer)
        bytes.withUnsafeBytes { source in
            guard let from = source.baseAddress else { return }
            for y in 0..<height { memcpy(base + y * row, from + y * width * 4, width * 4) }
        }
        return buffer
    }

    /// Le suivi d'une photo, tel que l'écrit tools/suivi sur le Mac : positions en fractions de l'image.
    private static func detection(_ file: URL) -> Detection? {
        guard let data = try? Data(contentsOf: file),
              let doc = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var found = Detection()
        for flat in doc["hands"] as? [[Double]] ?? [] where flat.count == 42 {
            found.hands.append((0..<21).map { Vec(x: flat[$0 * 2], y: flat[$0 * 2 + 1]) })
        }
        if let flat = doc["pose"] as? [Double], flat.count == 99 {
            found.pose = (0..<33).map { PosePoint(x: flat[$0 * 3], y: flat[$0 * 3 + 1], v: flat[$0 * 3 + 2]) }
        }
        if let mask = doc["mask"] as? [String: Any], let w = mask["w"] as? Int, let h = mask["h"] as? Int,
           let text = mask["b64"] as? String, let bytes = Data(base64Encoded: text), bytes.count == w * h {
            found.mask = MaskImage(w: w, h: h, bytes: [UInt8](bytes))
        }
        return found
    }

    /// La photo remise droite et réduite, en octets BGRA.
    private static func upright(_ image: UIImage, longSide: CGFloat) -> (image: CGImage, bytes: [UInt8], width: Int, height: Int)? {
        // Ni trop grande (le suivi n'y gagne rien), ni trop petite (les effets y seraient grossiers).
        let long = max(image.size.width, image.size.height)
        let k = min(max(long, 960), longSide) / long
        let w = max(2, Int((image.size.width * k).rounded())), h = max(2, Int((image.size.height * k).rounded()))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let made: CGImage? = bytes.withUnsafeMutableBytes { raw in
            guard let g = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            UIGraphicsPushContext(g)
            // UIKit dessine y vers le bas : on retourne le repère pour que la photo arrive à l'endroit dans la mémoire.
            g.translateBy(x: 0, y: CGFloat(h))
            g.scaleBy(x: 1, y: -1)
            image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            UIGraphicsPopContext()
            return g.makeImage()
        }
        guard let cg = made else { return nil }
        return (cg, bytes, w, h)
    }

    // MARK: La sonde : ce que sait faire l'appareil

    private static func probe() -> [String] {
        var lines: [String] = []
        let screen = UIScreen.main
        lines.append("écran \(Int(screen.bounds.width))x\(Int(screen.bounds.height)) @\(screen.scale) natif \(Int(screen.nativeBounds.width))x\(Int(screen.nativeBounds.height)) \(screen.maximumFramesPerSecond) Hz")
        lines.append("appareil \(UIDevice.current.model) iOS \(UIDevice.current.systemVersion)")
        lines.append("Metal : \(MTLCreateSystemDefaultDevice()?.name ?? "absent")")
        lines.append("police : \(UIFont(name: KiaiFont.name, size: 12) != nil ? "Dela Gothic One chargée" : "ABSENTE")")
        #if DUO_SDK
        if #available(iOS 27.1, *) { lines.append("Duo : SDK présent, iOS 27.1 ou plus") } else { lines.append("Duo : SDK présent, système plus ancien") }
        #else
        lines.append("Duo : compilé sans le SDK Duo")
        #endif
        return lines
    }
}

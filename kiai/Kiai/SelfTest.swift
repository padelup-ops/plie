import CoreGraphics
import Metal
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
        if wants("sonde") { lines.append(contentsOf: probe()) }
        if dojo.renderer == nil { lines.append("rendu : Metal n'a pas démarré (programmes refusés ?)") }
        if wants("demo") { lines.append(contentsOf: demo(dojo, dir)) }
        if wants("mains") { lines.append(contentsOf: hands(dojo, dir)) }
        let text = lines.joined(separator: "\n")
        try? text.write(to: dir.appendingPathComponent("rapport.txt"), atomically: true, encoding: .utf8)
        try? "ok".write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
        return text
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

    // MARK: Des photos de mains

    /// Chaque photo du dossier Documents/mains passe par le suivi, puis par le moteur de gestes pendant une seconde
    /// et demie : on vérifie ainsi, sans caméra, que les points tombent au bon endroit et que les gestes sont lus.
    private static func hands(_ dojo: Dojo, _ dir: URL) -> [String] {
        guard let renderer = dojo.renderer else { return ["mains : pas de rendu"] }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("mains")
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { return ["mains : aucune photo fournie"] }
        var out: [String] = []
        for (n, file) in files.enumerated() {
            guard let loaded = UIImage(contentsOfFile: file.path), let picture = upright(loaded, longSide: 1280) else {
                out.append("mains \(file.lastPathComponent) : illisible")
                continue
            }
            let W = picture.width, H = picture.height
            let found = dojo.tracker.read(image: picture.image)
            renderer.resize(width: W, height: H)
            let texture = picture.bytes.withUnsafeBytes { renderer.texture(bgra: $0.baseAddress!, width: W, height: H, bytesPerRow: W * 4) }
            if let m = found.mask {
                m.bytes.withUnsafeBytes { renderer.setMask(bytes: $0.baseAddress, width: m.w, height: m.h, bytesPerRow: m.w) }
            } else {
                renderer.setMask(bytes: nil, width: 0, height: 0, bytesPerRow: 0)
            }
            let view = Framing(W: Double(W), H: Double(H), sw: Double(W), sh: Double(H), mirror: false)
            let engine = Engine(), fx = Effects()
            engine.rand = dice(3); fx.rand = dice(5)
            var frame = FrameInput(W: Double(W), H: Double(H), fresh: true, dtDet: 1.0 / 30, hands: [], pose: nil, mask: nil)
            frame.hands = found.hands.map { hand in HandInput(pts: hand.map { view.map($0.x, $0.y) }, world: nil, sign: nil) }
            frame.pose = found.pose.map { pts in
                PoseInput(pts: pts.map { p in
                    let at = view.map(p.x, p.y)
                    return PosePoint(x: at.x, y: at.y, v: p.v)
                })
            }
            frame.mask = found.mask.map { MaskInput(w: $0.w, h: $0.h) }
            var opt = Effects.Options()
            opt.skeleton = true
            var labels: [String] = []
            for _ in 0..<45 {
                engine.update(frame, 1.0 / 30)
                if let label = engine.label, labels.last != label { labels.append(label) }
                fx.render(renderer, source: texture, st: engine, pose: frame.pose, mask: found.mask, view: view, dt: 1.0 / 30, opt: opt)
            }
            let ok = save(dojo, dir, String(format: "mains-%02d", n + 1))
            let shapes = engine.slots.filter { $0.present }.map { $0.shape }.joined(separator: "+")
            out.append("mains \(file.lastPathComponent) \(W)x\(H) : \(found.hands.count) main(s) [\(shapes)], corps \(found.pose != nil ? "vu" : "non vu"), "
                       + "silhouette \(found.mask != nil ? "oui" : "non"), techniques \(labels.isEmpty ? "-" : labels.joined(separator: " ")), image \(ok ? "ok" : "ÉCHEC")")
        }
        if let why = dojo.tracker.handError { out.append("mains : Vision refuse les mains ici : \(why)") }
        if let why = dojo.tracker.bodyError { out.append("mains : Vision refuse le corps ici : \(why)") }
        if let why = dojo.tracker.maskError { out.append("mains : Vision refuse la silhouette ici : \(why)") }
        return out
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

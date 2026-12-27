import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

// Essai du suivi sur le Mac : chaque photo passe par Vision avec le code de l'appli (Tracker.swift), puis par le
// moteur de gestes (Gestures.swift). Le simulateur d'iPhone ne sait pas faire tourner Vision en entier ; le Mac, si.
// Compilé et lancé par le workflow « Kiai - captures » :
//   swiftc -O -o suivi Kiai/Gestures.swift Kiai/Tracker.swift tools/suivi/main.swift
//   suivi dossier-de-sortie photo…
// Pour chaque photo : une ligne de compte rendu, la photo annotée (suivi-NN.jpg) pour voir où tombent les points, et
// le suivi écrit à côté de la photo (photo.jpg.suivi) : l'autotest de l'appli le reprend dans le simulateur pour
// faire passer la photo par le chemin de la caméra. La photo passe aussi par l'entrée du direct (Tracker.feed), celle
// qui reçoit les images de la caméra.

/// La silhouette, comme dans l'appli (où elle est déclarée avec les effets).
final class MaskImage {
    let w: Int
    let h: Int
    var bytes: [UInt8]
    init(w: Int, h: Int, bytes: [UInt8]) { self.w = w; self.h = h; self.bytes = bytes }
}

let chains = [[0, 1, 2, 3, 4], [0, 5, 6, 7, 8], [0, 9, 10, 11, 12], [0, 13, 14, 15, 16], [0, 17, 18, 19, 20]]
let bones = [(11, 12), (11, 13), (13, 15), (12, 14), (14, 16), (11, 23), (12, 24), (23, 24), (0, 9), (0, 10)]

func annotate(_ image: CGImage, _ found: Detection, to url: URL) {
    let w = image.width, h = image.height
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
    g.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let W = Double(w), H = Double(h), unit = max(1.5, Double(max(w, h)) / 300)
    func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * W, y: (1 - y) * H) }
    // La silhouette, en voile bleu.
    if let m = found.mask {
        g.setFillColor(CGColor(srgbRed: 0.2, green: 0.6, blue: 1, alpha: 0.28))
        let sx = W / Double(m.w), sy = H / Double(m.h), step = max(1, m.w / 160)
        var y = 0
        while y < m.h {
            var x = 0
            while x < m.w {
                if m.bytes[y * m.w + x] > 128 {
                    g.fill(CGRect(x: Double(x) * sx, y: H - Double(y + step) * sy, width: Double(step) * sx, height: Double(step) * sy))
                }
                x += step
            }
            y += step
        }
    }
    g.setLineCap(.round)
    if let pose = found.pose {
        g.setStrokeColor(CGColor(srgbRed: 1, green: 0.85, blue: 0.2, alpha: 1))
        g.setLineWidth(CGFloat(unit))
        for (a, b) in bones where pose[a].v > 0.5 && pose[b].v > 0.5 {
            g.move(to: at(pose[a].x, pose[a].y)); g.addLine(to: at(pose[b].x, pose[b].y))
        }
        g.strokePath()
    }
    for hand in found.hands {
        g.setStrokeColor(CGColor(srgbRed: 0.2, green: 1, blue: 0.5, alpha: 1))
        g.setLineWidth(CGFloat(unit))
        for chain in chains {
            g.move(to: at(hand[chain[0]].x, hand[chain[0]].y))
            for i in chain.dropFirst() { g.addLine(to: at(hand[i].x, hand[i].y)) }
        }
        g.strokePath()
        // Le bout des doigts en rouge, le pouce en blanc : on voit ainsi si les doigts sont bien dans l'ordre.
        for (n, tip) in [4, 8, 12, 16, 20].enumerated() {
            let p = at(hand[tip].x, hand[tip].y), r = CGFloat(unit * (n == 1 ? 2.6 : 1.8))
            g.setFillColor(n == 0 ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : CGColor(srgbRed: 1, green: 0.25, blue: 0.2, alpha: 1))
            g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        }
    }
    guard let made = g.makeImage(), let out = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(out, made, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    CGImageDestinationFinalize(out)
}

/// La photo dans une mémoire d'image, comme celles que donne la caméra.
func cameraFrame(_ image: CGImage) -> CVPixelBuffer? {
    var made: CVPixelBuffer?
    let wanted: [CFString: Any] = [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
    CVPixelBufferCreate(kCFAllocatorDefault, image.width, image.height, kCVPixelFormatType_32BGRA, wanted as CFDictionary, &made)
    guard let buffer = made else { return nil }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let g = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: image.width, height: image.height, bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
    g.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return buffer
}

/// Le suivi d'une photo, pour l'autotest de l'appli : positions en fractions de l'image, silhouette en base 64.
func sidecar(_ found: Detection) -> Data? {
    var doc: [String: Any] = [:]
    doc["hands"] = found.hands.map { hand -> [Double] in
        var flat: [Double] = []
        for p in hand { flat.append(p.x); flat.append(p.y) }
        return flat
    }
    if let pose = found.pose {
        var flat: [Double] = []
        for p in pose { flat.append(p.x); flat.append(p.y); flat.append(p.v) }
        doc["pose"] = flat
    }
    if let m = found.mask {
        doc["mask"] = ["w": m.w, "h": m.h, "b64": Data(m.bytes).base64EncodedString()] as [String: Any]
    }
    return try? JSONSerialization.data(withJSONObject: doc)
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    print("usage : suivi dossier-de-sortie photo…")
    exit(2)
}
let outDir = URL(fileURLWithPath: args[0])
let tracker = Tracker()
for (n, path) in args.dropFirst().enumerated() {
    let url = URL(fileURLWithPath: path)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        print("\(url.lastPathComponent) : illisible")
        continue
    }
    let W = Double(image.width), H = Double(image.height)
    let start = Date()
    let found = tracker.read(image: image)
    let ms = Int(Date().timeIntervalSince(start) * 1000)
    // Comme dans l'appli : les positions en pixels de l'image, puis une seconde et demie de moteur de gestes.
    let engine = Engine()
    var frame = FrameInput(W: W, H: H, fresh: true, dtDet: 1.0 / 30, hands: [], pose: nil, mask: nil)
    frame.hands = found.hands.map { hand in HandInput(pts: hand.map { Vec(x: $0.x * W, y: $0.y * H) }, world: nil, sign: nil) }
    frame.pose = found.pose.map { pts in PoseInput(pts: pts.map { PosePoint(x: $0.x * W, y: $0.y * H, v: $0.v) }) }
    frame.mask = found.mask.map { MaskInput(w: $0.w, h: $0.h) }
    var labels: [String] = [], events: [String] = []
    for _ in 0..<45 {
        engine.update(frame, 1.0 / 30)
        if let label = engine.label, labels.last != label { labels.append(label) }
        for ev in engine.events where !events.contains(ev.type) { events.append(ev.type) }
    }
    let shapes = engine.slots.filter { $0.present }.map { $0.shape }.joined(separator: "+")
    var cover = 0.0
    if let m = found.mask { cover = Double(m.bytes.filter { $0 > 128 }.count) / Double(max(1, m.bytes.count)) }
    print("\(url.lastPathComponent) \(image.width)x\(image.height) : \(found.hands.count) main(s) [\(shapes)], "
          + "corps \(found.pose != nil ? "vu" : "non vu"), silhouette \(found.mask != nil ? "\(Int(cover * 100)) %" : "non"), "
          + "techniques \(labels.isEmpty ? "-" : labels.joined(separator: " ")), événements \(events.isEmpty ? "-" : events.joined(separator: " ")), \(ms) ms")
    annotate(image, found, to: outDir.appendingPathComponent(String(format: "suivi-%02d.jpg", n + 1)))
    try? sidecar(found)?.write(to: URL(fileURLWithPath: path + ".suivi"))
    // L'entrée du direct : la même photo donnée plusieurs fois de suite, comme les images d'une caméra.
    if let buffer = cameraFrame(image) {
        tracker.reset()
        let before = tracker.latest().count
        let limit = Date().addingTimeInterval(15)
        var reads = 0, same = 0, last = before
        // Sept lectures : le corps n'est lu qu'une fois sur plusieurs, il faut lui laisser le temps de passer.
        while reads < 7, Date() < limit {
            tracker.feed(buffer)
            usleep(10_000)
            let now = tracker.latest()
            if now.count != last {
                last = now.count
                reads += 1
                if now.hands.count == found.hands.count { same += 1 }
            }
        }
        let end = tracker.latest()
        print("   en direct : \(reads) lectures, \(same) avec autant de mains que la photo ; à la fin corps \(end.pose != nil ? "vu" : "non vu"), "
              + "silhouette \(end.mask != nil ? "oui" : "non")")
    } else {
        print("   en direct : image impossible à préparer")
    }
}
if let why = tracker.handError { print("Vision refuse les mains : \(why)") }
if let why = tracker.bodyError { print("Vision refuse le corps : \(why)") }
if let why = tracker.maskError { print("Vision refuse la silhouette : \(why)") }

import Metal
import SwiftUI
import UIKit
import Vision

// Première version : une simple sonde, pour vérifier la chaîne de compilation et ce que savent faire les simulateurs
// (tailles d'écran, Metal, Vision, police). L'appli elle-même arrive dans les fichiers suivants.

@main
struct KiaiApp: App {
    var body: some Scene {
        WindowGroup { ProbeView() }
    }
}

struct ProbeView: View {
    @State private var report = ""

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color(red: 0.039, green: 0.043, blue: 0.063).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 10) {
                    Text("KIAI").font(.custom("DelaGothicOne-Regular", size: 64)).foregroundStyle(.white)
                    Text("気合 夜 炎 淵 影 ドオオオン!!").font(.custom("DelaGothicOne-Regular", size: 24)).foregroundStyle(.red)
                    Text(report).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white)
                }
                .padding(16)
            }
            .onAppear { report = Probe.run(size: geo.size, insets: geo.safeAreaInsets) }
            .onChange(of: geo.size) { _, size in report = Probe.run(size: size, insets: geo.safeAreaInsets) }
        }
    }
}

enum Probe {
    static func run(size: CGSize, insets: EdgeInsets) -> String {
        var lines: [String] = []
        let screen = UIScreen.main
        lines.append("vue \(Int(size.width))x\(Int(size.height)) marges h\(Int(insets.top)) b\(Int(insets.bottom)) g\(Int(insets.leading)) d\(Int(insets.trailing))")
        lines.append("écran \(Int(screen.bounds.width))x\(Int(screen.bounds.height)) @\(screen.scale) natif \(Int(screen.nativeBounds.width))x\(Int(screen.nativeBounds.height)) \(screen.maximumFramesPerSecond) Hz")
        lines.append("appareil \(UIDevice.current.model) iOS \(UIDevice.current.systemVersion) idiome \(UIDevice.current.userInterfaceIdiom.rawValue)")
        lines.append("scènes \(UIApplication.shared.connectedScenes.count), écrans \(UIScreen.screens.count)")
        lines.append("Metal : \(MTLCreateSystemDefaultDevice()?.name ?? "absent")")
        lines.append("police : \(UIFont(name: "DelaGothicOne-Regular", size: 12) != nil ? "Dela Gothic One chargée" : "ABSENTE")")
        lines.append("Duo : \(duoNote())")
        lines.append(contentsOf: vision())
        let text = lines.joined(separator: "\n")
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("selftest")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? text.write(to: dir.appendingPathComponent("sonde.txt"), atomically: true, encoding: .utf8)
        try? "ok".write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
        return text
    }

    static func duoNote() -> String {
        #if DUO_SDK
        if #available(iOS 27.1, *) { return "SDK présent, iOS 27.1 ou plus" }
        return "SDK présent, système plus ancien"
        #else
        return "compilé sans le SDK Duo"
        #endif
    }

    /// Vision répond-il dans ce simulateur ? On lui donne une image unie : aucune main n'y est, mais la requête doit aboutir.
    static func vision() -> [String] {
        let w = 256, h = 256
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return ["Vision : pas d'image"] }
        ctx.setFillColor(UIColor.darkGray.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        guard let image = ctx.makeImage() else { return ["Vision : pas d'image"] }
        var out: [String] = []
        func attempt(_ name: String, _ request: VNRequest) {
            let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
            let start = CFAbsoluteTimeGetCurrent()
            do {
                try handler.perform([request])
                let ms = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
                out.append("Vision \(name) : ok, \(request.results?.count ?? 0) résultat(s), \(ms) ms, révision \(request.revision)")
            } catch {
                out.append("Vision \(name) : ERREUR \(error.localizedDescription)")
            }
        }
        let hands = VNDetectHumanHandPoseRequest()
        hands.maximumHandCount = 2
        attempt("mains", hands)
        attempt("corps", VNDetectHumanBodyPoseRequest())
        let seg = VNGeneratePersonSegmentationRequest()
        seg.qualityLevel = .balanced
        seg.outputPixelFormat = kCVPixelFormatType_OneComponent8
        attempt("silhouette", seg)
        return out
    }
}

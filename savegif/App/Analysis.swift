// SAVEGIF : la recherche par contenu. L'iPhone regarde trois images de la vidéo et note ce qu'il y voit
// (étiquettes) et ce qui y est écrit. Tout se fait sur l'appareil.
import AVFoundation
import CoreML
import Vision

enum VisionSetup {
    /// Sur le simulateur, Vision ne calcule juste qu'avec le processeur. Sur un iPhone, rien ne change.
    static func prepare(_ request: VNRequest) {
        #if targetEnvironment(simulator)
        let cpu = MLComputeDevice.allComputeDevices.first { device in
            if case .cpu = device { return true }
            return false
        }
        if let cpu { request.setComputeDevice(cpu, for: .main) }
        #endif
    }
}

enum Analysis {
    static func analyze(_ url: URL) async -> (tags: [String], ocr: String) {
        guard let info = try? await FrameRenderer.info(url) else { return ([], "") }
        var images: [CGImage] = []
        for part in [0.15, 0.5, 0.85] {
            if let image = await FrameRenderer.thumbnail(url: url, at: info.duration * part, maxSide: 640) {
                images.append(image)
            }
        }
        let frames = images
        let found = try? await offMain { () -> (tags: [String], ocr: String) in
            var scores: [String: Float] = [:]
            var lines: [String] = []
            for image in frames {
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                let classify = VNClassifyImageRequest()
                VisionSetup.prepare(classify)
                try? handler.perform([classify])
                for seen in classify.results ?? [] where seen.confidence >= 0.3 {
                    scores[seen.identifier] = max(scores[seen.identifier] ?? 0, seen.confidence)
                }
                let read = VNRecognizeTextRequest()
                read.recognitionLevel = .accurate
                read.usesLanguageCorrection = true
                try? handler.perform([read])
                for line in read.results ?? [] {
                    if let best = line.topCandidates(1).first, best.confidence >= 0.4, !lines.contains(best.string) {
                        lines.append(best.string)
                    }
                }
            }
            let tags = scores.sorted { $0.value > $1.value }.prefix(8).map(\.key)
            return (tags, String(lines.joined(separator: " ").prefix(300)))
        }
        return found ?? ([], "")
    }
}

import CoreGraphics
import CoreML
import Foundation
import ImageIO
import Vision

// Reconnaît le texte d'une image, sur l'iPhone, avec l'outil d'Apple (Vision). L'image n'est envoyée nulle part.

enum TextReading {
    enum Failure: Error { case unreadable }

    static func lines(in data: Data) throws -> [String] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let turned = (properties?[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init) ?? .up
        // Du réglage le plus précis au plus simple : si l'outil d'Apple en refuse un, le suivant prend le relais.
        var refused: Error = Failure.unreadable
        for way in Way.allCases {
            do { return rows(try found(in: image, turned, way)) } catch { refused = error }
        }
        throw refused
    }

    enum Way: CaseIterable { case full, plain, processor }

    static func found(in image: CGImage, _ turned: CGImagePropertyOrientation, _ way: Way) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["fr-FR", "en-US"]
        request.usesLanguageCorrection = way == .full
        if way == .full { request.customWords = ["km", "CT", "BVA", "BVM", "PureTech", "BlueHDi", "HistoVec", "SIRET", "Qashqai", "acompte"] }
        if way == .processor {
            // Sans la puce graphique ni la puce neuronale.
            for (stage, devices) in try request.supportedComputeStageDevices {
                if let cpu = devices.first(where: { if case .cpu = $0 { return true } else { return false } }) { request.setComputeDevice(cpu, for: stage) }
            }
        }
        try VNImageRequestHandler(cgImage: image, orientation: turned).perform([request])
        return request.results ?? []
    }

    /// Remet les morceaux dans l'ordre de lecture. Deux morceaux à la même hauteur font une seule ligne, séparés par « | »
    /// pour que « 8 500 » et un compteur voisin ne forment jamais un seul nombre.
    private static func rows(_ found: [VNRecognizedTextObservation]) -> [String] {
        var out: [(box: CGRect, parts: [(x: CGFloat, text: String)])] = []
        for o in found.sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
            guard let text = o.topCandidates(1).first?.string else { continue }
            let box = o.boundingBox
            if let last = out.last, abs(last.box.midY - box.midY) < min(last.box.height, box.height) * 0.4 {
                out[out.count - 1].parts.append((box.minX, text))
            } else {
                out.append((box, [(box.minX, text)]))
            }
        }
        return out.map { $0.parts.sorted { $0.x < $1.x }.map(\.text).joined(separator: " | ") }
    }
}

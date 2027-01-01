import CoreGraphics
import CoreML
import Foundation
import ImageIO
import Vision

// Reconnaît le texte d'une image, sur l'iPhone, avec l'outil d'Apple (Vision). L'image n'est envoyée nulle part.

enum TextReading {
    enum Failure: Error { case unreadable }

    /// Une ligne lue, et sa place sur l'image : de 0 à 1, à partir du coin en haut à gauche.
    struct Line: Sendable { let text: String; let box: CGRect }

    static func lines(in data: Data, _ land: Land = .home) throws -> [String] { try page(data, land).map(\.text) }

    static func page(_ data: Data, _ land: Land) throws -> [Line] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let turned = (properties?[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init) ?? .up
        // Du réglage le plus précis au plus simple : si l'outil d'Apple en refuse un, le suivant prend le relais.
        var refused: Error = Failure.unreadable
        for way in Way.allCases {
            do { return rows(try found(in: image, turned, way, land)) } catch { refused = error }
        }
        throw refused
    }

    enum Way: CaseIterable { case full, plain, processor }

    static func found(in image: CGImage, _ turned: CGImagePropertyOrientation, _ way: Way, _ land: Land) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Les langues du pays d'abord, puis celle de l'appli, puis l'anglais. L'outil refuse une langue qu'il ne connaît pas.
        let wanted = (land.tongues + [Lang.app, .en]).map { [Lang.fr: "fr-FR", .en: "en-US", .de: "de-DE", .nl: "nl-NL"][$0]! }
        let known = (try? request.supportedRecognitionLanguages()) ?? ["fr-FR", "en-US"]
        request.recognitionLanguages = wanted.enumerated().filter { known.contains($0.element) && !wanted.prefix($0.offset).contains($0.element) }.map(\.element)
        request.usesLanguageCorrection = way == .full
        if way == .full { request.customWords = ["km", "CT", "BVA", "BVM", "PureTech", "BlueHDi", "HistoVec", "SIRET", "Qashqai", "acompte", "MOT", "V5C", "TÜV", "HU", "Car-Pass"] }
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
    private static func rows(_ found: [VNRecognizedTextObservation]) -> [Line] {
        var out: [(box: CGRect, all: CGRect, parts: [(x: CGFloat, text: String)])] = []
        for o in found.sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
            guard let text = o.topCandidates(1).first?.string else { continue }
            let box = o.boundingBox
            if let last = out.last, abs(last.box.midY - box.midY) < min(last.box.height, box.height) * 0.4 {
                out[out.count - 1].parts.append((box.minX, text))
                out[out.count - 1].all = last.all.union(box)
            } else {
                out.append((box, box, [(box.minX, text)]))
            }
        }
        return out.map { row in
            Line(text: row.parts.sorted { $0.x < $1.x }.map(\.text).joined(separator: " | "), box: CGRect(x: row.all.minX, y: 1 - row.all.maxY, width: row.all.width, height: row.all.height))
        }
    }
}

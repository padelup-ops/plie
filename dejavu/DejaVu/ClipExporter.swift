import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import Photos

// MARK: - Garder un clip

/// Écrit des images gardées en mémoire dans une vidéo, puis la range dans la photothèque.
enum ClipExporter {
    enum ExportError: Error {
        case notEnoughFrames
        case denied
        case failed
    }

    static func save(_ frames: [StoredFrame]) async throws {
        guard frames.count >= 2, let first = frames.first, let firstImage = decodeJPEG(first.jpeg) else {
            throw ExportError.notEnoughFrames
        }
        // L'encodeur veut des dimensions paires.
        let width = firstImage.width - firstImage.width % 2
        let height = firstImage.height - firstImage.height % 2
        guard width > 0, height > 0 else { throw ExportError.failed }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dejavu-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attributes)
        guard writer.canAdd(input) else { throw ExportError.failed }
        writer.add(input)
        guard writer.startWriting() else { throw ExportError.failed }
        writer.startSession(atSourceTime: .zero)

        var lastTime = CMTime.invalid
        for frame in frames {
            var waits = 0
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
                waits += 1
                if waits > 2000 { throw ExportError.failed }
            }
            guard let image = decodeJPEG(frame.jpeg),
                  let pool = adaptor.pixelBufferPool,
                  let buffer = pixelBuffer(from: image, pool: pool, width: width, height: height) else { continue }
            let time = CMTime(seconds: frame.time - first.time, preferredTimescale: 600)
            if lastTime.isValid && time <= lastTime { continue }
            guard adaptor.append(buffer, withPresentationTime: time) else { throw ExportError.failed }
            lastTime = time
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw ExportError.failed }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
        }
    }

    /// Dessine l'image dans un tampon vidéo pris dans la réserve de l'encodeur.
    private static func pixelBuffer(from image: CGImage, pool: CVPixelBufferPool, width: Int, height: Int) -> CVPixelBuffer? {
        var created: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created)
        guard let buffer = created else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return nil
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}

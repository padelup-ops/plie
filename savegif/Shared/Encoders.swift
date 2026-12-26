// SAVEGIF : écrit les images dans un fichier. GIF et PNG animé par ImageIO, MP4 et MOV par AVAssetWriter.
import AVFoundation
import CoreVideo
import ImageIO
import UniformTypeIdentifiers

enum EncodeError: Error, LocalizedError {
    case cannotWrite

    var errorDescription: String? {
        tr("The file could not be written. Free some space and try again.",
           "Le fichier n'a pas pu être écrit. Libère un peu d'espace et réessaie.")
    }
}

enum Encode {
    static func gif(_ frames: RenderedFrames, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.images.count, nil) else {
            throw EncodeError.cannotWrite
        }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let each = [kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: frames.delay,
            kCGImagePropertyGIFUnclampedDelayTime: frames.delay,
        ]] as CFDictionary
        for image in frames.images { CGImageDestinationAddImage(dest, image, each) }
        guard CGImageDestinationFinalize(dest) else { throw EncodeError.cannotWrite }
    }

    static func png(_ image: CGImage, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw EncodeError.cannotWrite
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw EncodeError.cannotWrite }
    }

    /// `livePhotoID` : l'identifiant qui relie la photo à sa vidéo dans une Live Photo.
    static func jpeg(_ image: CGImage, to url: URL, quality: Double = 0.85, livePhotoID: String? = nil) throws {
        try? FileManager.default.removeItem(at: url)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw EncodeError.cannotWrite
        }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let livePhotoID { properties[kCGImagePropertyMakerAppleDictionary] = ["17": livePhotoID] }
        CGImageDestinationAddImage(dest, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw EncodeError.cannotWrite }
    }

    /// Nombre d'images d'un fichier animé (relecture, pour vérifier ce qu'on a écrit).
    static func frameCount(of url: URL) -> Int {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return 0 }
        return CGImageSourceGetCount(source)
    }

    /// Film H.264. Avec `livePhotoID`, le film porte ce qu'il faut pour devenir la moitié « vidéo » d'une Live Photo.
    static func movie(_ frames: RenderedFrames, to url: URL, fileType: AVFileType = .mp4, livePhotoID: String? = nil) async throws {
        try? FileManager.default.removeItem(at: url)
        let w = frames.width, h = frames.height
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h,
        ])
        guard writer.canAdd(input) else { throw EncodeError.cannotWrite }
        writer.add(input)

        var stillTime: AVAssetWriterInputMetadataAdaptor?
        if let livePhotoID {
            writer.metadata = [LivePhotoTags.contentIdentifier(livePhotoID)]
            if let tagInput = LivePhotoTags.stillImageTimeInput(), writer.canAdd(tagInput.assetWriterInput) {
                writer.add(tagInput.assetWriterInput)
                stillTime = tagInput
            }
        }

        guard writer.startWriting() else { throw writer.error ?? EncodeError.cannotWrite }
        writer.startSession(atSourceTime: .zero)
        let tick = max(1, Int64((frames.delay * 600).rounded()))
        if let stillTime {
            let middle = CMTime(value: tick * Int64(frames.images.count / 2), timescale: 600)
            _ = stillTime.append(AVTimedMetadataGroup(items: [LivePhotoTags.stillImageTime()],
                                                  timeRange: CMTimeRange(start: middle, duration: CMTime(value: tick, timescale: 600))))
            stillTime.assetWriterInput.markAsFinished()
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        for (i, image) in frames.images.enumerated() {
            try Task.checkCancellation()
            var waited = 0
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
                waited += 1
                if waited > 10_000 || writer.status == .failed { throw writer.error ?? EncodeError.cannotWrite }
            }
            guard let pool = adaptor.pixelBufferPool else { throw EncodeError.cannotWrite }
            var made: CVPixelBuffer?
            _ = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let buffer = made else { throw EncodeError.cannotWrite }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                                   bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: tick * Int64(i), timescale: 600)) else {
                throw writer.error ?? EncodeError.cannotWrite
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: tick * Int64(frames.images.count), timescale: 600))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? EncodeError.cannotWrite }
    }
}

/// Les étiquettes qu'Apple attend dans la vidéo d'une Live Photo.
enum LivePhotoTags {
    private static let space = AVMetadataKeySpace(rawValue: "mdta")

    static func contentIdentifier(_ id: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.key = "com.apple.quicktime.content.identifier" as NSString
        item.keySpace = space
        item.value = id as NSString
        item.dataType = "com.apple.metadata.datatype.UTF-8"
        return item
    }

    static func stillImageTime() -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.key = "com.apple.quicktime.still-image-time" as NSString
        item.keySpace = space
        item.value = 0 as NSNumber
        item.dataType = "com.apple.metadata.datatype.int8"
        return item
    }

    /// La piste qui dit à quel instant du film correspond la photo.
    static func stillImageTimeInput() -> AVAssetWriterInputMetadataAdaptor? {
        let spec: [String: Any] = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: "com.apple.metadata.datatype.int8",
        ]
        var description: CMFormatDescription?
        _ = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: kCFAllocatorDefault,
                                                                        metadataType: kCMMetadataFormatType_Boxed,
                                                                        metadataSpecifications: [spec] as CFArray,
                                                                        formatDescriptionOut: &description)
        guard let description else { return nil }
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
        return AVAssetWriterInputMetadataAdaptor(assetWriterInput: input)
    }
}

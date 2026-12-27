// SAVEGIF : lit les images d'une vidéo et les prépare (recadrage, taille, texte, ordre de lecture).
// Le même chemin sert à l'aperçu de l'éditeur et à l'export : ce qu'on voit est ce qu'on enregistre.
import AVFoundation
import CoreImage
import UIKit

struct RenderSpec {
    var edit = EditSettings()
    var maxWidth = 720
    /// nil = fluidité choisie d'après la durée, comme sur le site.
    var fps: Int? = nil
    var maxSeconds = FramePlan.maxSeconds
    /// Pour un sticker : toile carrée transparente de ce côté, l'image centrée dedans.
    var square: Int? = nil
    /// Traitement de chaque image avant de la poser (détourage du sujet). Nil = image non traitée.
    var filter: ((CGImage) -> CGImage?)? = nil
}

struct RenderedFrames {
    var images: [CGImage]
    var delay: Double
    var width: Int
    var height: Int
    /// Images que le traitement n'a pas su faire (0 si tout s'est bien passé).
    var filterFailures = 0

    var duration: Double { Double(images.count) * delay }

    /// Les mêmes images dans un carré plus petit (stickers : pour passer sous 500 Ko).
    func scaled(toSquare side: Int) -> RenderedFrames {
        guard side < width || side < height else { return self }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let small = images.compactMap { image -> CGImage? in
            guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return ctx.makeImage()
        }
        return RenderedFrames(images: small, delay: delay, width: side, height: side, filterFailures: filterFailures)
    }

    /// Une image sur deux, affichée deux fois plus longtemps.
    func thinned() -> RenderedFrames {
        guard images.count > 2 else { return self }
        let kept = stride(from: 0, to: images.count, by: 2).map { images[$0] }
        return RenderedFrames(images: kept, delay: delay * 2, width: width, height: height, filterFailures: filterFailures)
    }
}

struct VideoInfo {
    var width: Int
    var height: Int
    var duration: Double
    var fps: Double
}

enum RenderError: Error, LocalizedError {
    case unreadable

    var errorDescription: String? {
        tr("That video could not be read.", "Cette vidéo n'a pas pu être lue.")
    }
}

enum FrameRenderer {
    static let context = CIContext(options: [.cacheIntermediates: false])

    private struct Source {
        var asset: AVURLAsset
        var track: AVAssetTrack
        var orientation: CGImagePropertyOrientation
        var info: VideoInfo
    }

    private static func open(_ url: URL) async throws -> Source {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw RenderError.unreadable }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let duration = try await asset.load(.duration).seconds
        let rate = Double(try await track.load(.nominalFrameRate))
        let box = CGRect(origin: .zero, size: size).applying(transform)
        let w = Int(abs(box.width).rounded()), h = Int(abs(box.height).rounded())
        guard w > 0, h > 0, duration.isFinite, duration > 0 else { throw RenderError.unreadable }
        return Source(asset: asset, track: track, orientation: orientation(transform),
                      info: VideoInfo(width: w, height: h, duration: duration, fps: rate > 0 ? rate : 30))
    }

    /// Sens de la vidéo (un film tourné en portrait est stocké couché).
    private static func orientation(_ t: CGAffineTransform) -> CGImagePropertyOrientation {
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }
        if near(t.a, 0), near(t.b, 1), near(t.c, -1), near(t.d, 0) { return .right }
        if near(t.a, 0), near(t.b, -1), near(t.c, 1), near(t.d, 0) { return .left }
        if near(t.a, -1), near(t.d, -1) { return .down }
        return .up
    }

    static func info(_ url: URL) async throws -> VideoInfo {
        try await open(url).info
    }

    /// Les images prêtes à encoder, dans l'ordre de lecture.
    static func render(url: URL, spec: RenderSpec, progress: (@Sendable (Double) -> Void)? = nil) async throws -> RenderedFrames {
        let source = try await open(url)
        let info = source.info
        let crop = Geometry.cropRect(width: info.width, height: info.height, crop: spec.edit.crop)
        let plan = FramePlan.make(duration: info.duration, edit: spec.edit, fps: spec.fps,
                                  maxWidth: spec.maxWidth, maxSeconds: spec.maxSeconds)

        // Où l'image se pose : toute la sortie, ou centrée dans le carré d'un sticker.
        let canvas: (w: Int, h: Int)
        let place: PixelRect
        if let side = spec.square {
            canvas = (side, side)
            place = Geometry.fit(width: crop.w, height: crop.h, inSquare: side)
        } else {
            canvas = Geometry.outputSize(width: crop.w, height: crop.h, maxWidth: spec.maxWidth)
            place = PixelRect(x: 0, y: 0, w: canvas.w, h: canvas.h)
        }
        let overlay = captionOverlay(text: spec.edit.caption, top: spec.edit.captionTop, width: canvas.w, height: canvas.h)
        let needsCanvas = spec.square != nil || overlay != nil || spec.filter != nil
        let filter = spec.filter

        return try await offMain {
            let reader = try AVAssetReader(asset: source.asset)
            let output = AVAssetReaderTrackOutput(track: source.track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            ])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw RenderError.unreadable }
            reader.add(output)
            let times = plan.sourceTimes
            let first = times.first ?? 0, last = times.last ?? 0
            reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, first - 1), preferredTimescale: 600),
                                           end: CMTime(seconds: last + 1, preferredTimescale: 600))
            guard reader.startReading() else { throw reader.error ?? RenderError.unreadable }

            var failures = 0
            var tried = 0
            var lastGood: CGImage?
            let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

            func make(_ buffer: CVPixelBuffer) throws -> CGImage {
                var ci = CIImage(cvPixelBuffer: buffer).oriented(source.orientation)
                // Core Image compte les lignes depuis le bas.
                let rect = CGRect(x: CGFloat(crop.x), y: CGFloat(info.height - crop.y - crop.h),
                                  width: CGFloat(crop.w), height: CGFloat(crop.h))
                ci = ci.cropped(to: rect).transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
                let sx = CGFloat(place.w) / CGFloat(crop.w), sy = CGFloat(place.h) / CGFloat(crop.h)
                if abs(sx - 1) > 0.001 || abs(sy - 1) > 0.001 {
                    ci = ci.clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: [
                        kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy,
                    ])
                }
                guard var image = context.createCGImage(ci, from: CGRect(x: 0, y: 0, width: place.w, height: place.h)) else {
                    throw RenderError.unreadable
                }
                guard needsCanvas else { return image }
                if let filter {
                    // Deux échecs d'entrée : pas de sujet, ou détourage indisponible. Inutile d'insister sur chaque image.
                    let givenUp = tried >= 2 && failures == tried
                    tried += 1
                    if !givenUp, let cut = filter(image) {
                        image = cut
                        lastGood = cut
                    } else {
                        failures += 1
                        if let lastGood { image = lastGood }
                    }
                }
                guard let ctx = CGContext(data: nil, width: canvas.w, height: canvas.h, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    throw RenderError.unreadable
                }
                ctx.interpolationQuality = .high
                ctx.draw(image, in: CGRect(x: place.x, y: canvas.h - place.y - place.h, width: place.w, height: place.h))
                if let overlay { ctx.draw(overlay, in: CGRect(x: 0, y: 0, width: canvas.w, height: canvas.h)) }
                guard let done = ctx.makeImage() else { throw RenderError.unreadable }
                return done
            }

            // Une seule passe sur la vidéo : chaque instant demandé reçoit la première image qui l'atteint.
            var images = [CGImage?](repeating: nil, count: times.count)
            var next = 0
            var lastBuffer: CVPixelBuffer?
            while next < times.count {
                if Task.isCancelled { reader.cancelReading(); throw CancellationError() }
                let more: Bool = try autoreleasepool {
                    guard let sample = output.copyNextSampleBuffer() else { return false }
                    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return true }
                    lastBuffer = buffer
                    let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                    guard pts + 0.0005 >= times[next] else { return true }
                    let image = try make(buffer)
                    while next < times.count, times[next] <= pts + 0.0005 { images[next] = image; next += 1 }
                    progress?(Double(next) / Double(times.count))
                    return true
                }
                if !more { break }
            }
            if reader.status == .failed { throw reader.error ?? RenderError.unreadable }
            reader.cancelReading()
            if next < times.count {
                // La vidéo finit avant le dernier instant demandé : sa dernière image le remplace.
                guard let buffer = lastBuffer else { throw RenderError.unreadable }
                let image = try make(buffer)
                while next < times.count { images[next] = image; next += 1 }
            }
            let decoded = images.compactMap { $0 }
            guard decoded.count == times.count else { throw RenderError.unreadable }
            return RenderedFrames(images: plan.order.map { decoded[$0] }, delay: plan.delay,
                                  width: canvas.w, height: canvas.h, filterFailures: failures)
        }
    }

    /// Le texte façon mème, dessiné une fois puis posé sur chaque image.
    static func captionOverlay(text: String, top: Bool, width: Int, height: Int) -> CGImage? {
        let caption = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !caption.isEmpty, width > 0, height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: width, height: height)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            renderer.cgContext.setLineJoin(.round)
            let fontSize = max(12, CGFloat(width) * 0.1)
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byWordWrapping
            let font = UIFont.systemFont(ofSize: fontSize, weight: .black, width: .condensed)
            // Le contour noir d'abord, le blanc par-dessus : les traits qui se croisent dans les lettres sont recouverts.
            let outline = NSAttributedString(string: caption.uppercased(), attributes: [
                .font: font, .strokeColor: UIColor.black, .strokeWidth: 12.0, .paragraphStyle: style,
            ])
            let fill = NSAttributedString(string: caption.uppercased(), attributes: [
                .font: font, .foregroundColor: UIColor.white, .paragraphStyle: style,
            ])
            let margin = CGFloat(width) * 0.05
            let box = CGSize(width: CGFloat(width) - 2 * margin, height: CGFloat(height) * 0.5)
            let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
            let needed = ceil(fill.boundingRect(with: box, options: options, context: nil).height)
            let y = top ? margin : CGFloat(height) - margin - needed
            let rect = CGRect(x: margin, y: y, width: box.width, height: needed)
            outline.draw(with: rect, options: options, context: nil)
            fill.draw(with: rect, options: options, context: nil)
        }
        return image.cgImage
    }

    /// Une image de la vidéo, pour la vignette.
    static func thumbnail(url: URL, at seconds: Double = 0, maxSide: CGFloat = 400) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxSide, height: maxSide)
        return try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }

    /// Quelques images réparties sur toute la vidéo, pour la bande de découpe.
    static func strip(url: URL, count: Int, maxSide: CGFloat = 120) async -> [CGImage] {
        guard let info = try? await info(url) else { return [] }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxSide, height: maxSide)
        var images: [CGImage] = []
        for i in 0..<count {
            let t = info.duration * (Double(i) + 0.5) / Double(count)
            if let image = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image {
                images.append(image)
            }
        }
        return images
    }
}

// SAVEGIF : écrit des images WebP, le format que WhatsApp demande pour ses stickers (libwebp).
// La partie qui parle à libwebp ne reçoit que des octets : elle se teste aussi hors d'un iPhone (tools/webptest).
import Foundation
import libwebp
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum WebPError: Error { case failed }

enum WebP {
    /// WebP animé à partir d'images RGBA (non prémultipliées), toutes de la même taille.
    static func animated(rgba frames: [[UInt8]], width: Int, height: Int, delayMS: Int, quality: Float) throws -> Data {
        var options = WebPAnimEncoderOptions()
        guard WebPAnimEncoderOptionsInit(&options) != 0 else { throw WebPError.failed }
        options.anim_params.loop_count = 0
        guard let encoder = WebPAnimEncoderNew(Int32(width), Int32(height), &options) else { throw WebPError.failed }
        defer { WebPAnimEncoderDelete(encoder) }
        var config = WebPConfig()
        guard WebPConfigInit(&config) != 0 else { throw WebPError.failed }
        config.quality = quality
        config.method = 3
        let step = Int32(max(8, delayMS))
        var time: Int32 = 0
        for frame in frames {
            guard frame.count == width * height * 4 else { throw WebPError.failed }
            var picture = WebPPicture()
            guard WebPPictureInit(&picture) != 0 else { throw WebPError.failed }
            picture.use_argb = 1
            picture.width = Int32(width)
            picture.height = Int32(height)
            let imported = frame.withUnsafeBufferPointer { WebPPictureImportRGBA(&picture, $0.baseAddress, Int32(width * 4)) }
            let added = imported != 0 && WebPAnimEncoderAdd(encoder, &picture, time, &config) != 0
            WebPPictureFree(&picture)
            guard added else { throw WebPError.failed }
            time += step
        }
        guard WebPAnimEncoderAdd(encoder, nil, time, nil) != 0 else { throw WebPError.failed }
        var out = WebPData()
        WebPDataInit(&out)
        defer { WebPDataClear(&out) }
        guard WebPAnimEncoderAssemble(encoder, &out) != 0, let bytes = out.bytes, out.size > 0 else { throw WebPError.failed }
        return Data(bytes: bytes, count: out.size)
    }

    /// WebP fixe à partir d'une image RGBA (non prémultipliée).
    static func still(rgba: [UInt8], width: Int, height: Int, quality: Float) throws -> Data {
        guard rgba.count == width * height * 4 else { throw WebPError.failed }
        var output: UnsafeMutablePointer<UInt8>?
        let size = rgba.withUnsafeBufferPointer {
            WebPEncodeRGBA($0.baseAddress, Int32(width), Int32(height), Int32(width * 4), quality, &output)
        }
        guard size > 0, let output else { throw WebPError.failed }
        defer { WebPFree(output) }
        return Data(bytes: output, count: size)
    }
}

#if canImport(CoreGraphics)
extension WebP {
    /// Les octets RGBA d'une image, couleurs non prémultipliées (ce que libwebp attend).
    static func pixels(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let drawn = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var i = 0
        while i < data.count {
            let alpha = Int(data[i + 3])
            if alpha > 0, alpha < 255 {
                data[i] = UInt8(min(255, Int(data[i]) * 255 / alpha))
                data[i + 1] = UInt8(min(255, Int(data[i + 1]) * 255 / alpha))
                data[i + 2] = UInt8(min(255, Int(data[i + 2]) * 255 / alpha))
            }
            i += 4
        }
        return data
    }

    /// Le sticker au format WhatsApp : 512 × 512, le plus beau possible sous la limite de poids.
    static func sticker(_ frames: RenderedFrames, maxBytes: Int) throws -> Data {
        var current = frames
        for _ in 0..<3 {
            let rgba = current.images.compactMap { pixels($0, width: current.width, height: current.height) }
            guard rgba.count == current.images.count, !rgba.isEmpty else { throw WebPError.failed }
            for quality in [70, 50, 35, 20, 10] as [Float] {
                let data = rgba.count == 1
                    ? try still(rgba: rgba[0], width: current.width, height: current.height, quality: quality)
                    : try animated(rgba: rgba, width: current.width, height: current.height,
                                   delayMS: Int((current.delay * 1000).rounded()), quality: quality)
                if data.count <= maxBytes { return data }
            }
            if current.images.count <= 2 { break }
            current = current.thinned()
        }
        throw WebPError.failed
    }
}
#endif

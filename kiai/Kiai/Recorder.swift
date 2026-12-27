import AVFoundation
import CoreVideo
import Metal
import Photos
import QuartzCore
import UIKit

// Garder une image ou un film de ce qu'on voit à l'écran, effets compris, dans la photothèque.
// Le film prend l'image finie (pas la caméra seule) et le son de l'appli ; le micro n'est jamais utilisé.

final class Recorder {
    enum Outcome { case saved, denied, failed }

    private let queue = DispatchQueue(label: "com.padelup.kiai.recorder")
    private var writer: AVAssetWriter?
    private var video: AVAssetWriterInput?
    private var audio: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var url: URL?
    private var startHost = 0.0
    private var lastVideo = -1.0
    private var audioFormat: CMAudioFormatDescription?
    /// Vrai entre `start` et `stop` : lu depuis le fil principal et celui du rendu.
    private(set) var recording = false

    // MARK: Photo

    /// Enregistre une image BGRA (celle que rend `Renderer.read`) dans la photothèque.
    func photo(bytes: [UInt8], width: Int, height: Int, done: @escaping (Outcome) -> Void) {
        // Hors de la file du film : préparer la photo ne doit pas retarder les images d'un film en cours.
        DispatchQueue.global(qos: .userInitiated).async {
            guard let png = Recorder.png(bytes: bytes, width: width, height: height) else { return Recorder.finish(.failed, done) }
            Recorder.save(done) { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil) }
        }
    }

    /// L'image au format PNG.
    static func png(bytes: [UInt8], width: Int, height: Int) -> Data? {
        image(bytes: bytes, width: width, height: height).flatMap { UIImage(cgImage: $0).pngData() }
    }

    /// Une image à partir des octets BGRA du rendu. Sert aussi aux essais automatiques.
    static func image(bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        guard bytes.count >= width * height * 4, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: Film

    /// Commence un film de `width` × `height` pixels. `sound` : le format du son de l'appli, s'il y en a.
    func start(width: Int, height: Int, sound: AVAudioFormat?) -> Bool {
        guard !recording else { return false }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kiai-\(UUID().uuidString).mp4")
        guard let writer = try? AVAssetWriter(outputURL: file, fileType: .mp4) else { return false }
        let w = width - width % 2, h = height - height % 2
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 9_000_000, AVVideoExpectedSourceFrameRateKey: 30],
        ])
        video.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { return false }
        writer.add(video)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        ])
        var audio: AVAssetWriterInput?
        if let sound = sound {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sound.sampleRate,
                AVNumberOfChannelsKey: Int(sound.channelCount), AVEncoderBitRateKey: 128_000,
            ])
            input.expectsMediaDataInRealTime = true
            if writer.canAdd(input) { writer.add(input); audio = input; audioFormat = sound.formatDescription }
        }
        guard writer.startWriting() else { return false }
        startHost = CACurrentMediaTime()
        writer.startSession(atSourceTime: .zero)
        queue.sync {
            self.writer = writer; self.video = video; self.audio = audio; self.adaptor = adaptor; self.url = file
            self.lastVideo = -1
        }
        recording = true
        return true
    }

    /// Une image finie du rendu. Appelé hors du fil principal ; au plus trente images par seconde sont gardées.
    func add(_ texture: MTLTexture) {
        guard recording else { return }
        let at = CACurrentMediaTime() - startHost
        queue.async {
            guard self.recording, let video = self.video, let adaptor = self.adaptor, video.isReadyForMoreMediaData,
                  at - self.lastVideo >= 1.0 / 31, let pool = adaptor.pixelBufferPool else { return }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &made)
            guard let buffer = made else { return }
            Renderer.copy(texture, into: buffer)
            if adaptor.append(buffer, withPresentationTime: CMTime(seconds: at, preferredTimescale: 600)) { self.lastVideo = at }
        }
    }

    /// Un morceau du son de l'appli.
    func add(_ buffer: AVAudioPCMBuffer, _ when: AVAudioTime) {
        guard recording else { return }
        let host = when.isHostTimeValid ? AVAudioTime.seconds(forHostTime: when.hostTime) : CACurrentMediaTime()
        let at = host - startHost
        queue.async {
            guard self.recording, at >= 0, let audio = self.audio, audio.isReadyForMoreMediaData, let format = self.audioFormat else { return }
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: CMTimeScale(buffer.format.sampleRate)),
                                            presentationTimeStamp: CMTime(seconds: at, preferredTimescale: 48000), decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            CMSampleBufferCreate(allocator: kCFAllocatorDefault, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
                                 formatDescription: format, sampleCount: CMItemCount(buffer.frameLength), sampleTimingEntryCount: 1,
                                 sampleTimingArray: &timing, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample)
            guard let sample = sample,
                  CMSampleBufferSetDataBufferFromAudioBufferList(sample, blockBufferAllocator: kCFAllocatorDefault,
                                                                 blockBufferMemoryAllocator: kCFAllocatorDefault, flags: 0,
                                                                 bufferList: buffer.audioBufferList) == noErr else { return }
            _ = audio.append(sample)
        }
    }

    /// Termine le film et le range dans la photothèque. `done` sur le fil principal.
    func stop(done: @escaping (Outcome) -> Void) {
        guard recording else { return }
        close { url in
            guard let url = url else { return Recorder.finish(.failed, done) }
            Recorder.save({ outcome in
                try? FileManager.default.removeItem(at: url)
                done(outcome)
            }) { PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil) }
        }
    }

    /// Termine le film sans le ranger : `done` reçoit le fichier, hors du fil principal, et se charge de l'effacer.
    /// nil si le film est vide ou raté.
    func close(_ done: @escaping (URL?) -> Void) {
        guard recording else { return done(nil) }
        recording = false
        queue.async {
            guard let writer = self.writer, let url = self.url else { return done(nil) }
            let video = self.video, audio = self.audio
            self.writer = nil; self.video = nil; self.audio = nil; self.adaptor = nil; self.url = nil
            // Un film qui a échoué en route (plus de place, encodeur refusé) ne peut pas être terminé : on le jette.
            guard writer.status == .writing else {
                try? FileManager.default.removeItem(at: url)
                return done(nil)
            }
            video?.markAsFinished()
            audio?.markAsFinished()
            let empty = self.lastVideo < 0
            writer.finishWriting {
                guard writer.status == .completed, !empty else {
                    try? FileManager.default.removeItem(at: url)
                    return done(nil)
                }
                done(url)
            }
        }
    }

    // MARK: Photothèque

    private static func finish(_ outcome: Outcome, _ done: @escaping (Outcome) -> Void) {
        DispatchQueue.main.async { done(outcome) }
    }

    /// Demande le droit d'ajouter (jamais de lire), puis ajoute.
    private static func save(_ done: @escaping (Outcome) -> Void, _ change: @escaping () -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return finish(.denied, done) }
            PHPhotoLibrary.shared().performChanges(change) { ok, _ in finish(ok ? .saved : .failed, done) }
        }
    }
}

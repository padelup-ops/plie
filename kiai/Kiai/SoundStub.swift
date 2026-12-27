import AVFoundation

// Provisoire : le son de l'appli arrive dans Sound.swift. En attendant, tout est muet.
final class Sound {
    static let shared = Sound()
    var muted = false
    var active = false
    var onBuffer: ((AVAudioPCMBuffer, AVAudioTime) -> Void)?
    var format: AVAudioFormat? { nil }
    func start() {}
    func pause() {}
    func resume() {}
    func sync(_ st: Engine) {}
    func event(_ ev: GestureEvent) {}
}

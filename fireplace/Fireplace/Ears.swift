import AVFoundation

// MARK: - Les claquements de doigts
//
// Une option, éteinte tant qu'on ne l'a pas demandée : deux claquements de doigts éteignent le feu, un seul le
// rallume. Le micro n'est écouté que pour ça, sur l'appareil ; rien n'est enregistré, rien ne sort du téléphone.
//
// Le calcul a été mis au point sur de vrais claquements (tools/snap.py fait le même, case par case). Un doigt qui
// claque, c'est un son très bref, qui arrive d'un coup et retombe aussitôt, et dont presque toute l'énergie tient
// entre 1,2 et 3,8 kHz. Les craquements du feu de l'app lui ressembleraient : tools/sounds.py ne les laisse donc
// jamais seuls (un plus petit les précède ou les suit de trois centièmes de seconde), si bien qu'aucun n'a à la fois
// l'attaque et la retombée d'un doigt, et l'app n'écoute pas pendant la gerbe qu'elle joue quand on attise le feu.

/// Écoute le micro et signale chaque claquement de doigts.
final class Ears {
    /// Un claquement, avec son heure sur l'horloge du micro (en secondes) : c'est elle qui dit si deux se suivent.
    var onSnap: ((Double) -> Void)?
    /// La façon dont l'app joue ses sons vient de changer (micro ouvert ou refermé) : au feu de vérifier qu'il joue encore.
    var onSessionChange: (() -> Void)?

    private let engine = AVAudioEngine()
    private var wanted = false
    private var running = false
    private var watches: [NSObjectProtocol] = []

    /// A-t-on le droit d'écouter ?
    static var allowed: Bool { AVAudioApplication.shared.recordPermission == .granted }

    /// Demande le micro (le système ne pose la question qu'une fois) et répond sur le fil principal.
    static func ask(_ done: @escaping (Bool) -> Void) {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            done(true)
        case .denied:
            done(false)
        default:
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async { done(granted) }
            }
        }
    }

    init() {
        let center = NotificationCenter.default
        // Un appel, Siri, un casque qu'on branche : le moteur s'arrête, on le relance s'il est toujours voulu.
        watches.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        })
        watches.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.restart()
        })
    }

    deinit {
        watches.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// Ouvre ou referme le micro.
    func listen(_ on: Bool) {
        wanted = on
        if on { start() } else { stop() }
    }

    private func restart() {
        guard wanted else { return }
        halt()
        start()
    }

    private func start() {
        guard !running, Ears.allowed else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // Jouer et écouter à la fois, toujours mêlé à la musique des autres apps, et par le haut-parleur.
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            // Micro ouvert, le système couperait les vibrations : le coup de tisonnier et le ronronnement doivent rester.
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
        } catch {
            ambient()
            return
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            ambient()
            return
        }
        let detector = SnapDetector(rate: format.sampleRate)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let channels = buffer.floatChannelData else { return }
            let hits = detector.feed(channels[0], count: Int(buffer.frameLength))
            guard !hits.isEmpty else { return }
            DispatchQueue.main.async {
                for time in hits { self?.onSnap?(time) }
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            ambient()
            return
        }
        running = true
        onSessionChange?()
    }

    private func stop() {
        guard running else { return }
        halt()
        ambient()
    }

    private func halt() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
    }

    /// Micro refermé : le feu se mêle de nouveau à la musique et se tait avec le bouton silence.
    private func ambient() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        onSessionChange?()
    }
}

// MARK: - Le détecteur

/// Reconnaît un claquement de doigts dans le son du micro. Le son est découpé en cases de 2 ms ; un sommet est jugé
/// 44 ms plus tard, une fois sa retombée connue.
final class SnapDetector {
    /// Un filtre du second ordre (les formules de R. Bristow-Johnson), passe-haut ou passe-bas.
    private struct Biquad {
        var b0: Float = 0, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
        var z1: Float = 0, z2: Float = 0

        init(high: Bool, at frequency: Double, rate: Double) {
            let w = 2 * Double.pi * frequency / rate
            let c = cos(w)
            let alpha = sin(w) / (2 * 0.7071)
            let a0 = 1 + alpha
            if high {
                b0 = Float((1 + c) / 2 / a0)
                b1 = Float(-(1 + c) / a0)
            } else {
                b0 = Float((1 - c) / 2 / a0)
                b1 = Float((1 - c) / a0)
            }
            b2 = b0
            a1 = Float(-2 * c / a0)
            a2 = Float((1 - alpha) / a0)
        }

        mutating func run(_ x: Float) -> Float {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

    private static let size = 1024          // cases gardées : deux secondes
    private static let wait = 22            // cases d'attente avant de juger un sommet : 44 ms

    private let rate: Double
    private let hop: Int
    // La bande où claque un doigt (1,2 à 3,8 kHz), et tout ce qui s'entend au-dessus de 250 Hz.
    private var high1: Biquad, high2: Biquad, low1: Biquad, low2: Biquad, body: Biquad
    private var peak = [Float](repeating: 0, count: SnapDetector.size)      // le sommet de la bande, par case
    private var inBand = [Float](repeating: 0, count: SnapDetector.size)    // son énergie
    private var overall = [Float](repeating: 0, count: SnapDetector.size)   // l'énergie de tout le son
    private var top: Float = 0, sumBand: Float = 0, sumAll: Float = 0
    private var filled = 0
    private var frame = 0
    private var last = -1_000_000

    init(rate: Double) {
        self.rate = rate
        hop = max(1, Int((rate * 0.002).rounded()))
        high1 = Biquad(high: true, at: 1200, rate: rate)
        high2 = Biquad(high: true, at: 1200, rate: rate)
        low1 = Biquad(high: false, at: 3800, rate: rate)
        low2 = Biquad(high: false, at: 3800, rate: rate)
        body = Biquad(high: true, at: 250, rate: rate)
    }

    /// Donne la suite du son ; rend l'heure (en secondes depuis le début de l'écoute) de chaque claquement reconnu.
    func feed(_ samples: UnsafePointer<Float>, count: Int) -> [Double] {
        var hits: [Double] = []
        for i in 0..<count {
            let s = samples[i]
            let m = low2.run(low1.run(high2.run(high1.run(s))))
            let a = body.run(s)
            top = max(top, abs(m))
            sumBand += m * m
            sumAll += a * a
            filled += 1
            if filled == hop {
                let slot = frame & (SnapDetector.size - 1)
                peak[slot] = top
                inBand[slot] = sumBand
                overall[slot] = sumAll
                top = 0
                sumBand = 0
                sumAll = 0
                filled = 0
                frame += 1
                if let time = judge() { hits.append(time) }
            }
        }
        return hits
    }

    private func at(_ values: [Float], _ n: Int) -> Float { values[n & (SnapDetector.size - 1)] }

    private func most(_ from: Int, _ to: Int) -> Float {
        var value: Float = 0
        for k in from...to { value = max(value, at(peak, k)) }
        return value
    }

    /// Le sommet d'il y a 44 ms est-il un claquement de doigts ?
    private func judge() -> Double? {
        let n = frame - 1 - SnapDetector.wait
        guard n >= 640 else { return nil }                       // il faut une seconde de fond derrière soi
        let p = at(peak, n)
        guard p >= 0.008 else { return nil }
        guard n - last >= 60 else { return nil }                 // 120 ms de repos après un claquement
        guard p >= most(n - 10, n + 10) else { return nil }      // le sommet, à 20 ms près (un doigt fait souvent deux bruits)
        let before = most(n - 22, n - 11)                        // de 44 à 22 ms avant
        let after = most(n + 11, n + 22)                         // de 22 à 44 ms après
        guard before * 8 <= p else { return nil }                // il arrive d'un coup
        guard after * 3.5 <= p else { return nil }               // et il retombe aussitôt
        var sum: Float = 0
        for k in (n - 600)..<(n - 22) { sum += at(peak, k) }     // la seconde d'avant
        let mean = sum / 578
        guard p >= 10 * mean else { return nil }                 // bien plus fort que ce qu'on entendait
        var band: Float = 0, all: Float = 0
        for k in (n - 1)...(n + 4) {
            band += at(inBand, k)
            all += at(overall, k)
        }
        guard band >= 0.25 * all else { return nil }             // et il sonne dans la bande d'un doigt
        last = n
        // Un claquement reconnu ne compte pas dans le fond des suivants.
        for k in (n - 12)...(n + 22) {
            let slot = k & (SnapDetector.size - 1)
            peak[slot] = min(peak[slot], mean)
        }
        return Double(n * hop) / rate
    }
}

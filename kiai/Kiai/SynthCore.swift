import Foundation

// Le son de Kiai, calculé échantillon par échantillon comme le fait le graphe Web Audio de la version web :
// des voix continues qui suivent l'état du moteur, des coups brefs par événement, un gain général,
// puis le compresseur que le navigateur pose par défaut. Mono. Rien n'est alloué pendant le rendu.

/// Ce que le son lit du moteur à chaque image.
struct SynthInput {
    enum WavePhase { case idle, charge, fire }
    enum DomainPhase { case idle, charge, on }

    var wavePhase = WavePhase.idle
    var waveCharge = 0.0
    var waveDecided = false
    var waveEnv = 0.0
    var orbA = 0.0, orbB = 0.0
    /// Un orbe lancé vole encore.
    var shots = false
    var rayA = 0.0, rayB = 0.0
    var bladeA = 0.0, bladeB = 0.0
    var fistA = 0.0, fistB = 0.0
    var aura = 0.0
    var sunIdle = true
    var sun = 0.0
    var breath = 0.0
    var shield = 0.0
    var wings = 0.0
    var domainPhase = DomainPhase.idle
    var domainLevel = 0.0
    var domainCharge = 0.0
}

/// Les propriétés et `trigger` s'appellent depuis le fil principal, `render` depuis le fil audio.
final class SynthCore: @unchecked Sendable {
    let sampleRate: Double

    /// L'interrupteur « Son ».
    var muted = false { didSet { lock.lock(); shared.pointee.muted = muted; lock.unlock() } }
    /// Faux sur l'accueil : le son se tait sans toucher au réglage.
    var active = true { didSet { lock.lock(); shared.pointee.active = active; lock.unlock() } }
    var input = SynthInput() { didSet { lock.lock(); shared.pointee.input = input; lock.unlock() } }

    private let lock = NSLock()
    private let shared: UnsafeMutablePointer<Shared>
    private let state: UnsafeMutablePointer<State>
    private var dice = Dice(seed: 0x9E37_79B9_7F4A_7C15)

    init(sampleRate: Double) {
        let sr = sampleRate.isFinite && sampleRate >= 8000 ? sampleRate : 48_000
        self.sampleRate = sr
        shared = .allocate(capacity: 1)
        shared.initialize(to: Shared())
        state = .allocate(capacity: 1)
        state.initialize(to: State(sr: sr))
    }

    /// Le rendu doit être arrêté avant de lâcher l'objet.
    deinit {
        state.pointee.release()
        state.deinitialize(count: 1)
        state.deallocate()
        shared.pointee.orders.deallocate()
        shared.deinitialize(count: 1)
        shared.deallocate()
    }

    /// Les sons d'un événement du moteur. `fusion` ne compte que pour « wave-fire ».
    func trigger(_ type: String, fusion: Bool = false) {
        lock.lock()
        defer { lock.unlock() }
        switch type {
        case "wave-charge", "orb", "fist", "ray", "sun": tone(.triangle, 520, 1040, 0.14, 0.1)
        case "fusion-charge": tone(.triangle, 330, 990, 0.3, 0.16); sweep(.bandpass, 300, 2600, 0.45, 0.35, 2)
        case "wave-release": tone(.sine, 220, 1200, 0.16, 0.22)
        case "wave-fire": boom(fusion ? 1.2 : 0.9, fusion ? 1.4 : 1.0); sweep(.bandpass, 2600, 300, 0.6, 0.5, 0.8)
        case "fizzle": sweep(.lowpass, 1400, 120, 0.3, 0.15)
        case "orb-throw": sweep(.bandpass, 500, 3200, 0.22, 0.4, 2)
        case "boom": boom(0.6, 0.55)
        case "punch": tone(.sine, 175, 42, 0.2, 0.8); sweep(.highpass, 900, 3000, 0.07, 0.4)
        case "aura": sweep(.bandpass, 300, 2400, 0.5, 0.45, 1.5); boom(0.5, 0.7)
        case "sun-throw": sweep(.bandpass, 400, 2000, 0.45, 0.4, 1.2)
        case "sun-boom": boom(1.2, 1.7); sweep(.bandpass, 3000, 200, 1.1, 0.5, 0.7)
        case "breath": sweep(.bandpass, 200, 1500, 0.4, 0.5, 0.8); tone(.sine, 140, 60, 0.4, 0.4)
        case "shield": tone(.triangle, 880, 1760, 0.22, 0.14); tone(.sine, 1320, 1318, 0.6, 0.07)
        case "shield-hit":
            tone(.sine, 1900, 1500, 0.22, 0.12); tone(.sine, 2850, 2300, 0.14, 0.06)
            sweep(.highpass, 3000, 5000, 0.05, 0.2)
        case "shield-off": tone(.triangle, 1200, 300, 0.25, 0.1)
        case "blade": tone(.sine, 900, 2700, 0.12, 0.1); sweep(.highpass, 4000, 7000, 0.12, 0.12)
        case "slash": sweep(.bandpass, 700, 5200, 0.2, 0.55, 2); tone(.sine, 2400, 3600, 0.15, 0.06)
        case "slash-end": sweep(.highpass, 2500, 600, 0.18, 0.3); boom(0.35, 0.3)
        case "wings": sweep(.bandpass, 180, 1900, 0.7, 0.45, 0.9); tone(.triangle, 523, 1046, 0.5, 0.12)
        case "domain-charge": tone(.sine, 700, 110, 0.9, 0.14); sweep(.bandpass, 2600, 300, 0.9, 0.2, 2)
        case "domain":
            boom(1.1, 1.8); tone(.sine, 1320, 1316, 1.4, 0.1); tone(.sine, 1976, 1970, 1.1, 0.05)
            sweep(.bandpass, 300, 3200, 0.8, 0.4, 1)
        case "domain-end": sweep(.lowpass, 900, 90, 0.7, 0.2)
        case "clones": sweep(.lowpass, 2400, 200, 0.3, 0.6); tone(.sine, 300, 90, 0.2, 0.4)
        case "clones-end": sweep(.lowpass, 1800, 200, 0.25, 0.4)
        default: break
        }
    }

    /// Remplit `frames` échantillons mono. Rend vrai quand tout le bloc est du silence.
    @discardableResult
    func render(into buffer: UnsafeMutablePointer<Float>, frames: Int) -> Bool {
        guard frames > 0 else { return true }
        // Le fil audio n'attend jamais : si le fil principal tient le verrou, on garde les valeurs d'avant
        // et les demandes en attente passeront au bloc suivant.
        if lock.try() {
            state.pointee.take(shared)
            lock.unlock()
        }
        return state.pointee.render(buffer, frames)
    }

    // MARK: - Demandes de coups (verrou tenu)

    /// Une note qui glisse de f0 à f1 en s'éteignant.
    private func tone(_ wave: Wave, _ f0: Double, _ f1: Double, _ dur: Double, _ g: Double) {
        push(Order(noise: false, wave: wave, filter: .lowpass, f0: f0, f1: max(f1, 1), dur: dur, g: g, q: 1,
                   offset: 0, tail: 0.05))
    }

    /// Du bruit dont le filtre glisse de f0 à f1.
    private func sweep(_ filter: Filter, _ f0: Double, _ f1: Double, _ dur: Double, _ g: Double, _ q: Double = 1) {
        push(Order(noise: true, wave: .sine, filter: filter, f0: f0, f1: max(f1, 20), dur: dur, g: g, q: q,
                   offset: dice.next(0, 1.5), tail: 0.05))
    }

    private func boom(_ g: Double, _ dur: Double) {
        sweep(.lowpass, 1100, 45, dur, g)
        tone(.sine, 115, 26, dur * 0.7, g * 0.9)
    }

    private func push(_ order: Order) {
        let n = shared.pointee.count
        guard n < SynthCore.maxOrders else { return }
        shared.pointee.orders[n] = order
        shared.pointee.count = n + 1
    }

    // MARK: - Pièces

    // Des constantes calculées plutôt que stockées : rien à initialiser à la première lecture sur le fil audio.
    private static var maxOrders: Int { 64 }
    private static var maxVoices: Int { 48 }
    private static var chunk: Int { 128 }
    private static var tau: Double { 2 * Double.pi }
    /// Le navigateur ramène à 1 la crête de sa dent de scie à bande limitée, dépassement de Gibbs compris :
    /// la rampe elle-même n'atteint que 1 / 1,1785.
    private static var sawScale: Double { 0.848542 }

    private enum Wave { case sine, triangle, sawtooth }
    private enum Filter { case lowpass, highpass, bandpass }

    /// Un coup à lancer, déposé par le fil principal.
    private struct Order {
        var noise: Bool
        var wave: Wave
        var filter: Filter
        var f0: Double
        var f1: Double
        var dur: Double
        var g: Double
        var q: Double
        /// Point de départ dans la boucle de bruit, en secondes.
        var offset: Double
        /// Ce qui reste à jouer une fois les rampes arrivées.
        var tail: Double
    }

    private struct Shared {
        var input = SynthInput()
        var muted = false
        var active = true
        var count = 0
        let orders = UnsafeMutablePointer<Order>.allocate(capacity: SynthCore.maxOrders)
    }

    private struct Dice {
        var s: UInt64
        init(seed: UInt64) { s = seed }
        /// Entre 0 et 1.
        mutating func next() -> Double {
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27
            return Double((s &* 0x2545_F491_4F6C_DD1D) >> 11) * (1.0 / 9_007_199_254_740_992.0)
        }
        mutating func next(_ a: Double, _ b: Double) -> Double { a + next() * (b - a) }
    }

    /// setTargetAtTime : la valeur rejoint sa cible en exponentielle.
    private struct Smooth {
        var v: Double
        var target: Double
        let k: Double
        let keep: Double

        init(_ value: Double, tau: Double, sr: Double) {
            v = value; target = value
            k = 1 - exp(-1 / (tau * sr)); keep = 1 - k
        }

        @inline(__always) mutating func next() -> Double {
            let now = v
            v += (target - v) * k
            return now
        }

        /// En début de bloc : arrivée à e⁻¹⁰ près, la valeur se pose sur sa cible, comme dans le navigateur.
        /// Sans quoi une voix éteinte ne s'arrêterait jamais et finirait en nombres dénormalisés.
        mutating func settle() {
            if target == 0 { if abs(v) < 4.539992976248485e-05 { v = 0 } }
            else if abs(target - v) < 4.539992976248485e-05 * abs(v) { v = target }
        }

        var idle: Bool { v == 0 && target == 0 }

        /// Avance de n échantillons sans produire les valeurs.
        mutating func skip(_ n: Int) {
            if v != target { v = target + (v - target) * pow(keep, Double(n)) }
        }
    }

    /// Filtre du second ordre de Web Audio, forme directe I. Pour le passe-bas et le passe-haut, Q est en décibels.
    private struct Biquad {
        var type = Filter.lowpass
        var q = 1.0
        var resonance = 1.0
        var invNyquist = 0.0
        var last = -1.0
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        init() {}

        init(_ type: Filter, _ f: Double, q: Double = 1, sr: Double) {
            self.type = type
            self.q = max(0, q)
            resonance = pow(10, q / 20)
            invNyquist = 2 / sr
            tune(f)
        }

        @inline(__always) mutating func tune(_ f: Double) {
            if f != last { retune(f) }
        }

        private mutating func retune(_ f: Double) {
            last = f
            let c = min(1, max(0, f * invNyquist))
            let w = Double.pi * c, cs = cos(w), sn = sin(w)
            switch type {
            case .lowpass:
                if c >= 1 { set(1, 0, 0, 1, 0, 0) } else if c > 0 {
                    let alpha = sn / (2 * resonance), beta = (1 - cs) / 2
                    set(beta, 2 * beta, beta, 1 + alpha, -2 * cs, 1 - alpha)
                } else { set(0, 0, 0, 1, 0, 0) }
            case .highpass:
                if c >= 1 { set(0, 0, 0, 1, 0, 0) } else if c > 0 {
                    let alpha = sn / (2 * resonance), beta = (1 + cs) / 2
                    set(beta, -2 * beta, beta, 1 + alpha, -2 * cs, 1 - alpha)
                } else { set(1, 0, 0, 1, 0, 0) }
            case .bandpass:
                if c > 0 && c < 1 {
                    if q > 0 {
                        let alpha = sn / (2 * q)
                        set(alpha, 0, -alpha, 1 + alpha, -2 * cs, 1 - alpha)
                    } else { set(1, 0, 0, 1, 0, 0) }
                } else { set(0, 0, 0, 1, 0, 0) }
            }
        }

        private mutating func set(_ n0: Double, _ n1: Double, _ n2: Double, _ d0: Double, _ d1: Double, _ d2: Double) {
            let inv = 1 / d0
            b0 = n0 * inv; b1 = n1 * inv; b2 = n2 * inv; a1 = d1 * inv; a2 = d2 * inv
        }

        @inline(__always) mutating func tick(_ x: Double) -> Double {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }

    // Les formes d'onde partent de zéro en montant, comme celles du navigateur. La scie et le triangle sont
    // adoucis près de leurs cassures pour ne pas replier d'harmoniques au-dessus de la demi-fréquence.

    @inline(__always) private static func sine(_ p: Double) -> Double { sin(tau * p) }

    @inline(__always) private static func saw(_ p: Double, _ dt: Double) -> Double {
        var t = p + 0.5
        if t >= 1 { t -= 1 }
        var y = 2 * t - 1
        if t < dt { let x = t / dt; y -= x + x - x * x - 1 }
        else if t > 1 - dt { let x = (t - 1) / dt; y -= x * x + x + x + 1 }
        return y * sawScale
    }

    @inline(__always) private static func blamp(_ t: Double, _ dt: Double) -> Double {
        if t < dt { let x = t / dt - 1; return -x * x * x / 3 }
        if t > 1 - dt { let x = (t - 1) / dt + 1; return x * x * x / 3 }
        return 0
    }

    @inline(__always) private static func triangle(_ p: Double, _ dt: Double) -> Double {
        var y = 4 * p
        if y >= 3 { y -= 4 } else if y > 1 { y = 2 - y }
        var t1 = p + 0.25
        if t1 >= 1 { t1 -= 1 }
        var t2 = p + 0.75
        if t2 >= 1 { t2 -= 1 }
        return y + 4 * dt * (blamp(t1, dt) - blamp(t2, dt))
    }

    /// Le compresseur n'est pas un mur : quand tout tonne à la fois, la sortie du navigateur bute sur ±1 et écrête.
    /// Ici le haut s'arrondit à partir de 0,9 ; en dessous, rien ne change.
    @inline(__always) private static func limit(_ y: Double) -> Double {
        let a = abs(y)
        if a <= 0.9 { return y }
        let s = 0.9 + 0.1 * tanh((a - 0.9) * 10)
        return y < 0 ? -s : s
    }

    @inline(__always) private static func turn(_ p: inout Double, _ dt: Double) {
        p += dt
        if p >= 1 { p -= 1 }
    }

    /// n pas d'un coup. Une voix éteinte ne calcule rien, mais ses oscillateurs continuent de tourner,
    /// comme ceux du navigateur qui ne s'arrêtent jamais.
    @inline(__always) private static func turn(_ p: inout Double, _ dt: Double, times n: Int) {
        p += dt * Double(n)
        p -= p.rounded(.down)
    }

    /// Somme de sin(2π(p + i·d)) pour i de 0 à n − 1 : ce qu'un vibrato ajoute à une phase en n échantillons.
    private static func sineSum(_ p: Double, _ d: Double, _ n: Int) -> Double {
        let h = Double.pi * d
        return sin(h * Double(n)) / sin(h) * sin(tau * p + h * Double(n - 1))
    }

    /// Un coup : une note ou du bruit filtré, avec ses rampes exponentielles de fréquence et de gain.
    private struct Voice {
        var live = false
        var noise = false
        var wave = Wave.sine
        var age = 0
        var ramp = 0.0
        var total = 0
        var g = 0.0, gMul = 1.0
        var f = 0.0, fMul = 1.0, fEnd = 0.0
        var phase = 0.0
        var pos = 0
        var bq = Biquad()

        mutating func start(_ o: Order, sr: Double, noiseLen: Int) {
            live = true; noise = o.noise; wave = o.wave
            age = 0
            ramp = o.dur * sr
            total = Int(((o.dur + o.tail) * sr).rounded())
            g = o.g; gMul = pow(0.001 / o.g, 1 / ramp)
            f = o.f0; fEnd = o.f1; fMul = pow(o.f1 / o.f0, 1 / ramp)
            phase = 0
            pos = Int((o.offset * sr).rounded()) % noiseLen
            bq = Biquad(o.filter, o.f0, q: o.q, sr: sr)
        }

        mutating func render(_ mix: UnsafeMutablePointer<Double>, _ n: Int,
                             _ noiseBuf: UnsafeMutablePointer<Float>, _ noiseLen: Int, _ invSr: Double) {
            var i = 0
            while i < n && age < total {
                // Les rampes arrivées, le gain reste à 0,001 jusqu'à l'arrêt.
                let ramping = Double(age) < ramp
                let gain = ramping ? g : 0.001
                let freq = ramping ? f : fEnd
                if noise {
                    bq.tune(freq)
                    mix[i] += gain * bq.tick(Double(noiseBuf[pos]))
                    pos += 1
                    if pos == noiseLen { pos = 0 }
                } else {
                    let dt = freq * invSr
                    switch wave {
                    case .sine: mix[i] += gain * SynthCore.sine(phase)
                    case .triangle: mix[i] += gain * SynthCore.triangle(phase, dt)
                    case .sawtooth: mix[i] += gain * SynthCore.saw(phase, dt)
                    }
                    SynthCore.turn(&phase, dt)
                }
                if ramping { g *= gMul; f *= fMul }
                age += 1
                i += 1
            }
            if age >= total { live = false }
        }
    }

    /// Le DynamicsCompressorNode du navigateur avec ses réglages par défaut (seuil −24 dB, genou 30 dB, rapport 12,
    /// attaque 3 ms, relâchement 250 ms) : même courbe, même détecteur, même avance de 6 ms, même gain de rattrapage.
    private struct Compressor {
        let threshold: Double
        let kneeEnd: Double
        let kneeEndDb: Double
        let yKneeEndDb: Double
        let slope: Double
        let k: Double
        let makeup: Double
        let attackFrames: Double
        let satFrames: Double
        let satRate2: Double
        let kA: Double, kB: Double, kC: Double, kD: Double, kE: Double
        let delay: UnsafeMutablePointer<Double>
        let mask: Int
        var r = 0
        var w: Int
        // Au repos dès le départ : le navigateur, lui, ouvre sur un court fondu.
        var detector = 1.0
        var gain = 1.0
        var maxAttackDb = -1.0
        var rate = 0.0
        var wanted = 1.0
        var division = 0

        init(sr: Double) {
            let dbThreshold = -24.0, dbKnee = 30.0, ratio = 12.0, attack = 0.003, release = 0.25
            let thr = pow(10, dbThreshold / 20)
            func knee(_ x: Double, _ k: Double) -> Double { x < thr ? x : thr + (1 - exp(-k * (x - thr))) / k }
            func db(_ x: Double) -> Double { 20 * log10(x) }

            // k : la raideur du genou pour qu'à sa sortie la pente vaille 1/rapport.
            let x = pow(10, (dbThreshold + dbKnee) / 20), x2 = x * 1.001
            var minK = 0.1, maxK = 10_000.0, kk = 5.0
            for _ in 0..<15 {
                let s = (db(knee(x2, kk)) - db(knee(x, kk))) / (db(x2) - db(x))
                if s < 1 / ratio { maxK = kk } else { minK = kk }
                kk = (minK * maxK).squareRoot()
            }
            threshold = thr
            slope = 1 / ratio
            k = kk
            kneeEndDb = dbThreshold + dbKnee
            kneeEnd = x
            yKneeEndDb = db(knee(x, kk))
            // Gain de rattrapage : l'inverse de ce que la courbe fait d'un signal plein (encore dans le genou,
            // qui finit à +6 dB), adouci à la puissance 0,6.
            makeup = pow(1 / knee(1, kk), 0.6)

            attackFrames = max(0.001, attack) * sr
            satFrames = 0.0025 * sr
            satRate2 = pow(10, 2 / satFrames / 20) - 1

            // Relâchement adaptatif : un polynôme passant par quatre durées, plus court quand la compression est forte.
            let frames = release * sr
            let z1 = 0.09, z2 = 0.16, z3 = 0.42, z4 = 0.98
            kA = frames * (0.9999999999999998 * z1 + 1.8432219684323923e-16 * z2 - 1.9373394351676423e-16 * z3 + 8.824516011816245e-18 * z4)
            kB = frames * (-1.5788320352845888 * z1 + 2.3305837032074286 * z2 - 0.9141194204840429 * z3 + 0.1623677525612032 * z4)
            kC = frames * (0.5334142869106424 * z1 - 1.272736789213631 * z2 + 0.9258856042207512 * z3 - 0.18656310191776226 * z4)
            kD = frames * (0.08783463138207234 * z1 - 0.1694162967925622 * z2 + 0.08588057951595272 * z3 - 0.00429891410546283 * z4)
            kE = frames * (-0.042416883008123074 * z1 + 0.1115693827987602 * z2 - 0.09764676325265872 * z3 + 0.028494263462021576 * z4)

            let ahead = max(1, Int(0.006 * sr))
            var size = 1024
            while size <= ahead { size *= 2 }
            delay = .allocate(capacity: size)
            delay.initialize(repeating: 0, count: size)
            mask = size - 1
            w = ahead
        }

        /// Retour à l'état de repos, ligne à retard vidée.
        mutating func rest() {
            delay.update(repeating: 0, count: mask + 1)
            detector = 1; gain = 1; maxAttackDb = -1; division = 0
        }

        @inline(__always) func saturate(_ x: Double) -> Double {
            if x < kneeEnd { return x < threshold ? x : threshold + (1 - exp(-k * (x - threshold))) / k }
            return pow(10, (yKneeEndDb + slope * (20 * log10(x) - kneeEndDb)) / 20)
        }

        /// Toutes les 32 trames : vers quel gain aller, et à quelle vitesse.
        private mutating func aim() {
            let desired = detector.isFinite ? min(1, max(0, detector)) : 1
            let scaled = asin(desired) / (0.5 * Double.pi)
            let releasing = scaled > gain
            var diff = scaled == 0 ? (releasing ? -1 : 1) : 20 * log10(gain / scaled)
            if releasing {
                maxAttackDb = -1
                if !diff.isFinite { diff = -1 }
                let x = 0.25 * (min(0, max(-12, diff)) + 12)
                let x2 = x * x
                let frames = kA + kB * x + kC * x2 + kD * x2 * x + kE * x2 * x2
                rate = pow(10, 5 / frames / 20)
            } else {
                if !diff.isFinite { diff = 1 }
                if maxAttackDb == -1 || maxAttackDb < diff { maxAttackDb = diff }
                rate = 1 - pow(0.25 / max(0.5, maxAttackDb), 1 / attackFrames)
            }
            wanted = scaled
        }

        @inline(__always) mutating func tick(_ x: Double) -> Double {
            if division == 0 { aim() }
            division = (division + 1) & 31
            delay[w] = x

            // Le détecteur tombe d'un coup et remonte d'autant plus vite que l'atténuation est forte.
            let a = abs(x)
            if a > threshold {
                let attenuation = saturate(a) / a
                if attenuation > detector {
                    let dbs = max(2, -20 * log10(attenuation))
                    detector += (attenuation - detector) * (pow(10, dbs / satFrames / 20) - 1)
                } else {
                    detector = attenuation
                }
            } else if detector < 1 {
                detector = min(1, detector + (1 - detector) * satRate2)
            }

            if rate < 1 { gain += (wanted - gain) * rate } else { gain = min(1, gain * rate) }
            let warped = gain >= 1 ? 1 : sin(0.5 * Double.pi * gain)
            let y = delay[r] * makeup * warped
            r = (r + 1) & mask
            w = (w + 1) & mask
            return y
        }
    }

    // MARK: - Le graphe

    private struct State {
        let sr: Double
        let invSr: Double
        let noise: UnsafeMutablePointer<Float>
        let noiseLen: Int
        var noisePos = 0
        let mix: UnsafeMutablePointer<Double>
        let voices: UnsafeMutablePointer<Voice>
        let orders: UnsafeMutablePointer<Order>
        var orderCount = 0
        var dice = Dice(seed: 0xD1B5_4A32_D192_ED03)
        let crackleEvery: Int
        var crackleIn: Int
        var input = SynthInput()
        var muted = false
        var active = true
        var first = true
        var resting = false

        var master: Smooth
        var comp: Compressor

        // charge : deux dents de scie désaccordées qui montent
        var chargeG: Smooth, chargeFa: Smooth, chargeFb: Smooth, chargeCut: Smooth
        var chargePa = 0.0, chargePb = 0.0
        var chargeLP: Biquad
        // rayon de la vague : un bruit qui gronde et un bourdon grave
        var beamG: Smooth
        var beamBP: Biquad, beamLP: Biquad
        var beamP = 0.0
        // orbe : une bande de bruit qui vrombit
        var orbG: Smooth
        var orbBP: Biquad
        var orbLfo = 0.0
        // rayon : une note de laser, fine
        var rayG: Smooth
        var rayP1 = 0.0, rayP2 = 0.0, rayVib = 0.0
        // aura : un grondement qui palpite
        var auraG: Smooth
        var auraNoiseLP: Biquad, auraSawLP: Biquad
        var auraP = 0.0, auraLfo = 0.0
        // astre : un accord qui enfle
        var sunG: Smooth, sunDetune: Smooth
        var sunP0 = 0.0, sunP1 = 0.0, sunP2 = 0.0, sunP3 = 0.0
        var sunCents = 0.0, sunRatio = 1.0
        // souffle : un rugissement de feu
        var breathG: Smooth
        var breathBP: Biquad, breathLP: Biquad
        var breathLfo = 0.0
        // bouclier : un bourdon de verre
        var shieldG: Smooth
        var shieldP0 = 0.0, shieldP1 = 0.0, shieldP2 = 0.0
        // lame : un tranchant qui tinte
        var bladeG: Smooth
        var bladeP1 = 0.0, bladeP2 = 0.0, bladeVib = 0.0
        // ailes : un accord doux qui respire
        var wingsG: Smooth
        var wingsP0 = 0.0, wingsP1 = 0.0, wingsP2 = 0.0, wingsP3 = 0.0, wingsP4 = 0.0, wingsLfo = 0.0
        var wingsLP: Biquad
        // territoire : un bourdon profond et un scintillement lointain
        var domainG: Smooth
        var domainP1 = 0.0, domainP2 = 0.0
        var domainBP: Biquad

        init(sr: Double) {
            self.sr = sr
            invSr = 1 / sr

            // Deux secondes de bruit blanc en boucle, les mêmes pour toutes les voix, comme le tampon partagé du web.
            noiseLen = Int(sr * 2)
            noise = .allocate(capacity: noiseLen)
            var seed = Dice(seed: 0x2545_F491_4F6C_DD1D)
            for i in 0..<noiseLen { noise[i] = Float(seed.next() * 2 - 1) }

            mix = .allocate(capacity: SynthCore.chunk)
            mix.initialize(repeating: 0, count: SynthCore.chunk)
            voices = .allocate(capacity: SynthCore.maxVoices)
            voices.initialize(repeating: Voice(), count: SynthCore.maxVoices)
            orders = .allocate(capacity: SynthCore.maxOrders)
            crackleEvery = max(1, Int((sr / 60).rounded()))
            crackleIn = crackleEvery

            master = Smooth(0.85, tau: 0.05, sr: sr)
            comp = Compressor(sr: sr)

            chargeG = Smooth(0, tau: 0.05, sr: sr)
            chargeFa = Smooth(70, tau: 0.05, sr: sr)
            chargeFb = Smooth(70.6, tau: 0.05, sr: sr)
            chargeCut = Smooth(400, tau: 0.05, sr: sr)
            chargeLP = Biquad(.lowpass, 400, sr: sr)
            beamG = Smooth(0, tau: 0.05, sr: sr)
            beamBP = Biquad(.bandpass, 520, q: 0.6, sr: sr)
            beamLP = Biquad(.lowpass, 260, sr: sr)
            orbG = Smooth(0, tau: 0.05, sr: sr)
            orbBP = Biquad(.bandpass, 1600, q: 5, sr: sr)
            rayG = Smooth(0, tau: 0.05, sr: sr)
            auraG = Smooth(0, tau: 0.12, sr: sr)
            auraNoiseLP = Biquad(.lowpass, 520, sr: sr)
            auraSawLP = Biquad(.lowpass, 210, sr: sr)
            sunG = Smooth(0, tau: 0.1, sr: sr)
            sunDetune = Smooth(0, tau: 0.1, sr: sr)
            breathG = Smooth(0, tau: 0.08, sr: sr)
            breathBP = Biquad(.bandpass, 340, q: 0.5, sr: sr)
            breathLP = Biquad(.lowpass, 150, sr: sr)
            shieldG = Smooth(0, tau: 0.1, sr: sr)
            bladeG = Smooth(0, tau: 0.05, sr: sr)
            wingsG = Smooth(0, tau: 0.25, sr: sr)
            wingsLP = Biquad(.lowpass, 1800, sr: sr)
            domainG = Smooth(0, tau: 0.15, sr: sr)
            domainBP = Biquad(.bandpass, 2400, q: 6, sr: sr)
        }

        func release() {
            noise.deallocate()
            mix.deallocate()
            voices.deallocate()
            orders.deallocate()
            comp.delay.deallocate()
        }

        /// Recopie ce que le fil principal a laissé (verrou tenu).
        mutating func take(_ sh: UnsafeMutablePointer<Shared>) {
            input = sh.pointee.input
            muted = sh.pointee.muted
            active = sh.pointee.active
            let n = min(sh.pointee.count, SynthCore.maxOrders - orderCount)
            for i in 0..<n { orders[orderCount + i] = sh.pointee.orders[i] }
            orderCount += n
            sh.pointee.count = 0
        }

        /// Les cibles de chaque voix, d'après l'état du moteur. Un nombre qui n'en est pas un compte pour zéro.
        private mutating func aim() {
            @inline(__always) func num(_ x: Double) -> Double { x.isFinite ? x : 0 }
            let s = input
            master.target = muted || !active ? 0 : 0.85
            let charging = s.wavePhase == .charge
            let c = charging ? num(s.waveCharge) : 0
            chargeG.target = charging ? 0.07 + 0.11 * c : 0
            let f = 70 + 190 * c * c
            chargeFa.target = f
            chargeFb.target = f * 1.012
            chargeCut.target = 350 + 2400 * c
            beamG.target = s.wavePhase == .fire && s.waveDecided ? 0.55 * num(s.waveEnv) : 0
            orbG.target = 0.2 * max(num(s.orbA), num(s.orbB), s.shots ? 0.8 : 0)
            rayG.target = 0.045 * max(num(s.rayA), num(s.rayB))
            auraG.target = 0.5 * num(s.aura)
            let sl = s.sunIdle ? 0 : num(s.sun)
            sunG.target = s.sunIdle ? 0 : 0.05 + 0.1 * sl
            sunDetune.target = 700 * sl
            breathG.target = 0.6 * num(s.breath)
            shieldG.target = 0.06 * num(s.shield)
            bladeG.target = 0.022 * max(num(s.bladeA), num(s.bladeB))
            wingsG.target = 0.07 * num(s.wings)
            switch s.domainPhase {
            case .on: domainG.target = 0.22 * num(s.domainLevel)
            case .charge: domainG.target = 0.1 * num(s.domainCharge)
            case .idle: domainG.target = 0
            }
        }

        mutating func render(_ out: UnsafeMutablePointer<Float>, _ frames: Int) -> Bool {
            aim()
            if first { first = false; master.v = master.target }
            master.settle()

            // Coupé et retombé : rien à calculer. Les coups en cours sont perdus, les voix rejoignent leurs cibles d'un coup.
            if master.idle {
                if !resting { resting = true; hush() }
                rest()
                out.update(repeating: 0, count: frames)
                return true
            }
            resting = false

            for i in 0..<orderCount { spawn(orders[i]) }
            orderCount = 0

            var done = 0
            while done < frames {
                let n = min(frames - done, SynthCore.chunk, crackleIn)
                block(out + done, n)
                done += n
                crackleIn -= n
                if crackleIn == 0 {
                    crackleIn = crackleEvery
                    crackle()
                }
            }
            return false
        }

        private mutating func hush() {
            for i in 0..<SynthCore.maxVoices { voices[i].live = false }
            comp.rest()
        }

        private mutating func rest() {
            orderCount = 0
            chargeG.v = chargeG.target; chargeFa.v = chargeFa.target; chargeFb.v = chargeFb.target
            chargeCut.v = chargeCut.target
            beamG.v = beamG.target; orbG.v = orbG.target; rayG.v = rayG.target; auraG.v = auraG.target
            sunG.v = sunG.target; sunDetune.v = sunDetune.target; breathG.v = breathG.target
            shieldG.v = shieldG.target; bladeG.v = bladeG.target; wingsG.v = wingsG.target
            domainG.v = domainG.target
        }

        private mutating func spawn(_ o: Order) {
            // Une place libre, sinon celle du coup le plus près de sa fin.
            var pick = 0
            var least = Int.max
            for i in 0..<SynthCore.maxVoices {
                if !voices[i].live { pick = i; break }
                let left = voices[i].total - voices[i].age
                if left < least { least = left; pick = i }
            }
            voices[pick].start(o, sr: sr, noiseLen: noiseLen)
        }

        /// Les étincelles du poing : un tirage soixante fois par seconde, comme à chaque image de la version web.
        private mutating func crackle() {
            let z = max(input.fistA.isFinite ? input.fistA : 0, input.fistB.isFinite ? input.fistB : 0)
            guard z > 0.2, dice.next() < 24 * z / 60 else { return }
            let d = dice.next(0.02, 0.07), f = dice.next(2200, 6000)
            spawn(Order(noise: true, wave: .sine, filter: .highpass, f0: f, f1: f, dur: d, g: 0.1 + 0.2 * z, q: 1,
                        offset: dice.next(0, 1.5), tail: 0.02))
        }

        private mutating func block(_ out: UnsafeMutablePointer<Float>, _ n: Int) {
            mix.update(repeating: 0, count: n)
            charge(n); beam(n); orb(n); ray(n); aura(n); sun(n); breath(n); shield(n); blade(n); wings(n); domain(n)
            noisePos = (noisePos + n) % noiseLen
            for i in 0..<SynthCore.maxVoices where voices[i].live {
                voices[i].render(mix, n, noise, noiseLen, invSr)
            }
            master.settle()
            for i in 0..<n { out[i] = Float(SynthCore.limit(comp.tick(mix[i] * master.next()))) }
        }

        // MARK: Voix continues

        private mutating func charge(_ n: Int) {
            chargeG.settle(); chargeFa.settle(); chargeFb.settle(); chargeCut.settle()
            if chargeG.idle {
                chargeFa.skip(n); chargeFb.skip(n); chargeCut.skip(n)
                SynthCore.turn(&chargePa, chargeFa.v * invSr, times: n); SynthCore.turn(&chargePb, chargeFb.v * invSr, times: n)
                return
            }
            for i in 0..<n {
                let da = chargeFa.next() * invSr, db = chargeFb.next() * invSr
                chargeLP.tune(chargeCut.next())
                let s = SynthCore.saw(chargePa, da) + SynthCore.saw(chargePb, db)
                SynthCore.turn(&chargePa, da); SynthCore.turn(&chargePb, db)
                mix[i] += chargeG.next() * chargeLP.tick(s)
            }
        }

        private mutating func beam(_ n: Int) {
            beamG.settle()
            let d = 48 * invSr
            if beamG.idle { SynthCore.turn(&beamP, d, times: n); return }
            var p = noisePos
            for i in 0..<n {
                let s = beamBP.tick(Double(noise[p])) + beamLP.tick(SynthCore.saw(beamP, d))
                SynthCore.turn(&beamP, d)
                p += 1; if p == noiseLen { p = 0 }
                mix[i] += beamG.next() * s
            }
        }

        private mutating func orb(_ n: Int) {
            orbG.settle()
            let d = 13 * invSr
            if orbG.idle { SynthCore.turn(&orbLfo, d, times: n); return }
            var p = noisePos
            for i in 0..<n {
                orbBP.tune(1600 + 520 * SynthCore.sine(orbLfo))
                SynthCore.turn(&orbLfo, d)
                mix[i] += orbG.next() * orbBP.tick(Double(noise[p]))
                p += 1; if p == noiseLen { p = 0 }
            }
        }

        private mutating func ray(_ n: Int) {
            rayG.settle()
            let d = 31 * invSr
            if rayG.idle {
                let drift = 18 * invSr * SynthCore.sineSum(rayVib, d, n)
                SynthCore.turn(&rayP1, 1250 * invSr, times: n); SynthCore.turn(&rayP1, drift, times: 1)
                SynthCore.turn(&rayP2, 1880 * invSr, times: n); SynthCore.turn(&rayP2, drift, times: 1)
                SynthCore.turn(&rayVib, d, times: n)
                return
            }
            for i in 0..<n {
                let vib = 18 * SynthCore.sine(rayVib)
                SynthCore.turn(&rayVib, d)
                let s = SynthCore.sine(rayP1) + 0.5 * SynthCore.sine(rayP2)
                SynthCore.turn(&rayP1, (1250 + vib) * invSr); SynthCore.turn(&rayP2, (1880 + vib) * invSr)
                mix[i] += rayG.next() * s
            }
        }

        private mutating func aura(_ n: Int) {
            auraG.settle()
            let d = 62 * invSr, dl = 7 * invSr
            if auraG.idle { SynthCore.turn(&auraP, d, times: n); SynthCore.turn(&auraLfo, dl, times: n); return }
            var p = noisePos
            for i in 0..<n {
                let trem = 0.7 + 0.3 * SynthCore.sine(auraLfo)
                SynthCore.turn(&auraLfo, dl)
                let s = auraNoiseLP.tick(Double(noise[p])) + auraSawLP.tick(SynthCore.saw(auraP, d))
                SynthCore.turn(&auraP, d)
                p += 1; if p == noiseLen { p = 0 }
                mix[i] += auraG.next() * trem * s
            }
        }

        private mutating func sun(_ n: Int) {
            sunG.settle(); sunDetune.settle()
            if sunG.idle {
                sunDetune.skip(n)
                let k = exp2(sunDetune.v / 1200) * invSr
                SynthCore.turn(&sunP0, 98 * k, times: n); SynthCore.turn(&sunP1, 147 * k, times: n)
                SynthCore.turn(&sunP2, 196 * k, times: n); SynthCore.turn(&sunP3, 247 * k, times: n)
                return
            }
            for i in 0..<n {
                let cents = sunDetune.next()
                if cents != sunCents { sunCents = cents; sunRatio = exp2(cents / 1200) }
                let k = sunRatio * invSr
                let s = SynthCore.sine(sunP0) + SynthCore.sine(sunP1) + SynthCore.sine(sunP2) + SynthCore.sine(sunP3)
                SynthCore.turn(&sunP0, 98 * k); SynthCore.turn(&sunP1, 147 * k)
                SynthCore.turn(&sunP2, 196 * k); SynthCore.turn(&sunP3, 247 * k)
                mix[i] += sunG.next() * s
            }
        }

        private mutating func breath(_ n: Int) {
            breathG.settle()
            let dl = 11 * invSr
            if breathG.idle { SynthCore.turn(&breathLfo, dl, times: n); return }
            var p = noisePos
            for i in 0..<n {
                let flutter = 0.75 + 0.25 * SynthCore.sine(breathLfo)
                SynthCore.turn(&breathLfo, dl)
                let x = Double(noise[p])
                p += 1; if p == noiseLen { p = 0 }
                mix[i] += breathG.next() * flutter * (breathBP.tick(x) + breathLP.tick(x))
            }
        }

        private mutating func shield(_ n: Int) {
            shieldG.settle()
            let d0 = 196 * invSr, d1 = 294.6 * invSr, d2 = 1176 * invSr
            if shieldG.idle {
                SynthCore.turn(&shieldP0, d0, times: n); SynthCore.turn(&shieldP1, d1, times: n); SynthCore.turn(&shieldP2, d2, times: n)
                return
            }
            for i in 0..<n {
                let s = SynthCore.sine(shieldP0) + 0.6 * SynthCore.sine(shieldP1) + 0.12 * SynthCore.sine(shieldP2)
                SynthCore.turn(&shieldP0, d0); SynthCore.turn(&shieldP1, d1); SynthCore.turn(&shieldP2, d2)
                mix[i] += shieldG.next() * s
            }
        }

        private mutating func blade(_ n: Int) {
            bladeG.settle()
            let d = 9 * invSr
            if bladeG.idle {
                let drift = 22 * invSr * SynthCore.sineSum(bladeVib, d, n)
                SynthCore.turn(&bladeP1, 2350 * invSr, times: n); SynthCore.turn(&bladeP1, drift, times: 1)
                SynthCore.turn(&bladeP2, 3530 * invSr, times: n); SynthCore.turn(&bladeP2, drift, times: 1)
                SynthCore.turn(&bladeVib, d, times: n)
                return
            }
            for i in 0..<n {
                let vib = 22 * SynthCore.sine(bladeVib)
                SynthCore.turn(&bladeVib, d)
                let s = SynthCore.sine(bladeP1) + 0.4 * SynthCore.sine(bladeP2)
                SynthCore.turn(&bladeP1, (2350 + vib) * invSr); SynthCore.turn(&bladeP2, (3530 + vib) * invSr)
                mix[i] += bladeG.next() * s
            }
        }

        private mutating func wings(_ n: Int) {
            wingsG.settle()
            let d0 = 261.6 * invSr, d1 = 329.6 * invSr, d2 = 392 * invSr, d3 = 523.3 * invSr, d4 = 784 * invSr
            let dl = 0.7 * invSr
            if wingsG.idle {
                SynthCore.turn(&wingsP0, d0, times: n); SynthCore.turn(&wingsP1, d1, times: n); SynthCore.turn(&wingsP2, d2, times: n)
                SynthCore.turn(&wingsP3, d3, times: n); SynthCore.turn(&wingsP4, d4, times: n); SynthCore.turn(&wingsLfo, dl, times: n)
                return
            }
            for i in 0..<n {
                let swell = 0.8 + 0.2 * SynthCore.sine(wingsLfo)
                SynthCore.turn(&wingsLfo, dl)
                let s = 0.5 * (SynthCore.triangle(wingsP0, d0) + SynthCore.triangle(wingsP1, d1) + SynthCore.triangle(wingsP2, d2))
                    + 0.25 * (SynthCore.sine(wingsP3) + SynthCore.sine(wingsP4))
                SynthCore.turn(&wingsP0, d0); SynthCore.turn(&wingsP1, d1); SynthCore.turn(&wingsP2, d2)
                SynthCore.turn(&wingsP3, d3); SynthCore.turn(&wingsP4, d4)
                mix[i] += wingsG.next() * wingsLP.tick(swell * s)
            }
        }

        private mutating func domain(_ n: Int) {
            domainG.settle()
            let d1 = 55 * invSr, d2 = 82.6 * invSr
            if domainG.idle { SynthCore.turn(&domainP1, d1, times: n); SynthCore.turn(&domainP2, d2, times: n); return }
            var p = noisePos
            for i in 0..<n {
                let s = SynthCore.sine(domainP1) + 0.6 * SynthCore.sine(domainP2) + 0.05 * domainBP.tick(Double(noise[p]))
                SynthCore.turn(&domainP1, d1); SynthCore.turn(&domainP2, d2)
                p += 1; if p == noiseLen { p = 0 }
                mix[i] += domainG.next() * s
            }
        }
    }
}

import CoreMotion
import Foundation

// MARK: - La mesure du choc
//
// Un coup de doigt sur l'écran pousse le téléphone d'un coup sec : l'accéléromètre voit un pic très bref.
// On lit l'accélération de l'utilisateur (la pesanteur déjà retirée par iOS) cent fois par seconde et on
// garde les deux dernières secondes. Quand l'écran est touché, on cherche le pic dans une courte fenêtre
// autour de l'instant du toucher : 50 ms avant (le choc arrive un rien avant que l'écran ne signale le
// doigt) et 120 ms après.
//
// Pour que secouer le téléphone ne rapporte rien, on regarde aussi le quart de seconde d'avant : s'il
// bougeait déjà fort, la mesure est refusée ; sinon son agitation moyenne est retirée du pic.

struct Reading {
    /// Le pic du choc, en g, agitation d'avant retirée.
    var peak: Double
    /// Le téléphone bougeait déjà trop avant le coup : la mesure ne compte pas.
    var shaken: Bool
}

final class ImpactMeter {
    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "pichenette.motion"
        q.maxConcurrentOperationCount = 1
        return q
    }()
    private let lock = NSLock()
    private var samples: [(t: TimeInterval, a: Double)] = []
    /// L'écart entre l'horloge du capteur et celle des touchers. Les deux comptent en principe depuis le
    /// démarrage de l'appareil ; on le mesure quand même, pour ne pas en dépendre : c'est le plus petit retard
    /// vu entre l'heure d'une mesure et son arrivée ici.
    private var lag = Double.infinity

    /// Faux sur le simulateur (pas de capteur) : le jeu tire alors un choc au hasard.
    var available: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard available, !manager.isDeviceMotionActive else { return }
        lock.lock(); samples.removeAll(); lag = .infinity; lock.unlock()
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let u = motion.userAcceleration
            let a = (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot()
            let late = ProcessInfo.processInfo.systemUptime - motion.timestamp
            self.lock.lock()
            self.lag = min(self.lag, late)
            self.samples.append((motion.timestamp, a))
            if self.samples.count > 200 { self.samples.removeFirst(self.samples.count - 200) }
            self.lock.unlock()
        }
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }

    /// Le choc autour de l'instant `touch` (l'horloge des touchers, la même que celle du capteur).
    /// À appeler au moins 130 ms après le toucher, pour que la fenêtre soit complète.
    func read(touch: TimeInterval) -> Reading {
        guard available else {
            #if targetEnvironment(simulator)
            return Reading(peak: Double.random(in: 0.6...6.5), shaken: false)
            #else
            return Reading(peak: 0, shaken: false)
            #endif
        }
        let all = timed()
        let before = all.filter { $0.t >= touch - 0.32 && $0.t < touch - 0.07 }.map(\.a)
        let window = all.filter { $0.t >= touch - 0.05 && $0.t <= touch + 0.12 }.map(\.a)
        let calm = before.isEmpty ? 0 : before.reduce(0, +) / Double(before.count)
        let peak = window.max() ?? 0
        return Reading(peak: max(0, peak - calm), shaken: calm > 0.45)
    }

    /// La courbe du choc, de 100 ms avant le toucher à 300 ms après, pour la dessiner sur le résultat.
    /// À appeler au moins 310 ms après le toucher.
    func trace(touch: TimeInterval, peak: Double) -> [Double] {
        guard available else {
            // Sans capteur : une courbe plausible, un pic puis des rebonds qui s'éteignent.
            return (0..<40).map { i in
                let t = Double(i - 10) / 100
                if t < 0 { return 0.02 }
                return peak * exp(-t * 28) * abs(cos(t * 95)) + 0.02
            }
        }
        return timed().filter { $0.t >= touch - 0.10 && $0.t <= touch + 0.30 }.map(\.a)
    }

    /// Les mesures gardées, datées sur l'horloge des touchers.
    private func timed() -> [(t: TimeInterval, a: Double)] {
        lock.lock(); let all = samples; let late = lag; lock.unlock()
        // Moins d'un dixième de seconde d'écart : c'est la même horloge, et l'écart n'est que le temps de trajet.
        let shift = late.isFinite && abs(late) > 0.1 ? late : 0
        return all.map { ($0.t + shift, $0.a) }
    }
}

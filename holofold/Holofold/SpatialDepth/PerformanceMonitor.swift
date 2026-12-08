import Foundation
import QuartzCore

// MARK: - Les mesures de performance

/// Ce qui a été mesuré sur les dernières images. Rien n'est supposé : une valeur qu'on n'a pas pu mesurer est absente.
struct PerformanceSnapshot {
    /// Images par seconde, sur les 120 dernières images.
    var fps: Float = 0
    /// Le temps moyen entre deux images, et le pire, en millisecondes.
    var frameTime: Float = 0
    var worst: Float = 0
    /// Le temps passé à préparer une image sur le processeur, en millisecondes (rendu en deux images seulement).
    var encodeTime: Float?
    /// Le temps passé par la carte graphique sur une image, en millisecondes (rendu en deux images seulement).
    var gpuTime: Float?
    /// Les images arrivées en retard depuis la dernière remise à zéro, et le nombre d'images dessinées.
    var dropped = 0
    var frames = 0
    /// La cadence visée.
    var target = 60
    /// La part d'un cœur de processeur utilisée par l'app, en pour cent.
    var cpuLoad: Float = 0
    /// La mémoire occupée par l'app, en mégaoctets.
    var memory: Float = 0
}

/// Compte les images au moment où elles sont dessinées. Tout tient dans un tampon de taille fixe : compter ne
/// réserve jamais de mémoire. Utilisable depuis n'importe quel fil.
final class PerformanceMonitor {
    private let lock = NSLock()
    private var intervals = [Float](repeating: 0, count: 120)
    private var index = 0
    private var filled = 0
    private var last: TimeInterval = 0
    private var dropped = 0
    private var frames = 0
    private var encode: Float = -1
    private var gpu: Float = -1
    private var target = 60
    private var cpuMark: (at: TimeInterval, used: Double)?

    func set(target new: Int) {
        lock.lock()
        target = max(1, new)
        lock.unlock()
    }

    /// Repart de zéro : quand le mode de rendu change, les anciennes mesures ne veulent plus rien dire.
    func reset() {
        lock.lock()
        index = 0
        filled = 0
        last = 0
        dropped = 0
        frames = 0
        encode = -1
        gpu = -1
        lock.unlock()
    }

    /// Une image vient d'être dessinée. `encode` : le temps que sa préparation a pris, si on l'a mesuré.
    func frame(at now: TimeInterval, encode seconds: TimeInterval? = nil) {
        lock.lock()
        if last > 0 {
            let gap = Float(now - last)
            if gap > 0, gap < 2 {
                intervals[index] = gap
                index = (index + 1) % intervals.count
                filled = min(filled + 1, intervals.count)
                if gap > 1.5 / Float(target) { dropped += 1 }
            }
        }
        last = now
        frames += 1
        if let seconds {
            let ms = Float(seconds * 1000)
            encode = encode < 0 ? ms : encode + (ms - encode) * 0.1
        }
        lock.unlock()
    }

    /// Le temps que la carte graphique a mis pour une image.
    func gpu(_ seconds: TimeInterval) {
        guard seconds > 0, seconds < 1 else { return }
        lock.lock()
        let ms = Float(seconds * 1000)
        gpu = gpu < 0 ? ms : gpu + (ms - gpu) * 0.1
        lock.unlock()
    }

    func snapshot() -> PerformanceSnapshot {
        var s = PerformanceSnapshot()
        let now = CACurrentMediaTime()
        let used = PerformanceMonitor.processorSeconds()
        lock.lock()
        if filled > 0 {
            var sum: Float = 0, worst: Float = 0
            for i in 0..<filled {
                sum += intervals[i]
                worst = max(worst, intervals[i])
            }
            let mean = sum / Float(filled)
            s.fps = mean > 0 ? 1 / mean : 0
            s.frameTime = mean * 1000
            s.worst = worst * 1000
        }
        s.encodeTime = encode < 0 ? nil : encode
        s.gpuTime = gpu < 0 ? nil : gpu
        s.dropped = dropped
        s.frames = frames
        s.target = target
        if let mark = cpuMark, now - mark.at > 0.05 {
            s.cpuLoad = Float((used - mark.used) / (now - mark.at) * 100)
        }
        cpuMark = (now, used)
        lock.unlock()
        s.memory = PerformanceMonitor.footprint()
        return s
    }

    /// Le temps de processeur consommé par l'app depuis son lancement, en secondes.
    private static func processorSeconds() -> Double {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
            + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
    }

    /// La mémoire occupée par l'app, en mégaoctets.
    private static func footprint() -> Float {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Float(info.phys_footprint) / 1_048_576
    }
}

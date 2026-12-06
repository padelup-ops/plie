import Foundation
import ImageIO

// MARK: - Les images gardées en mémoire

/// Une image de la caméra, compressée en JPEG, avec l'instant où elle est arrivée (horloge `CACurrentMediaTime`).
struct StoredFrame {
    let time: CFTimeInterval
    let jpeg: Data
}

/// Décompresse une image gardée en mémoire. Peut être appelé depuis n'importe quel fil.
func decodeJPEG(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
}

/// Les dernières secondes filmées, rangées de la plus ancienne à la plus récente.
/// La caméra y écrit depuis son fil, l'affichage y lit depuis le fil principal : tout passe par un verrou.
final class FrameStore {
    private var frames: [StoredFrame] = []
    private var keep: CFTimeInterval = 12
    private let lock = NSLock()

    /// La durée d'historique gardée, en secondes. Tout ce qui est plus vieux est effacé.
    var horizon: CFTimeInterval {
        get {
            lock.lock()
            defer { lock.unlock() }
            return keep
        }
        set {
            lock.lock()
            keep = newValue
            dropOld()
            lock.unlock()
        }
    }

    func append(_ frame: StoredFrame) {
        lock.lock()
        // Un trou dans la capture (app mise de côté, caméra interrompue) : ce qui précède ne se raccorde plus au présent,
        // le différé repart de zéro au lieu de rester figé sur la dernière image d'avant.
        if let last = frames.last, frame.time - last.time > 1 { frames.removeAll(keepingCapacity: true) }
        frames.append(frame)
        dropOld()
        lock.unlock()
    }

    /// L'image la plus récente parmi celles arrivées à `time` ou avant ; nil s'il n'y en a pas encore d'aussi vieille.
    func frame(atOrBefore time: CFTimeInterval) -> StoredFrame? {
        lock.lock()
        defer { lock.unlock() }
        return FrameStore.last(in: frames, atOrBefore: time)
    }

    /// Les images arrivées entre `from` et `to`, bornes comprises.
    func frames(from: CFTimeInterval, to: CFTimeInterval) -> [StoredFrame] {
        lock.lock()
        defer { lock.unlock() }
        return frames.filter { $0.time >= from && $0.time <= to }
    }

    var oldestTime: CFTimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        return frames.first?.time
    }

    /// Ne garde que les `seconds` dernières secondes (quand la mémoire vient à manquer).
    func trim(keeping seconds: CFTimeInterval) {
        lock.lock()
        if let newest = frames.last?.time {
            let cutoff = newest - seconds
            frames.removeAll { $0.time < cutoff }
        }
        lock.unlock()
    }

    func removeAll() {
        lock.lock()
        frames.removeAll()
        lock.unlock()
    }

    /// À appeler verrou pris.
    private func dropOld() {
        guard let newest = frames.last?.time else { return }
        let cutoff = newest - keep
        var count = 0
        while count < frames.count && frames[count].time < cutoff { count += 1 }
        if count > 0 { frames.removeFirst(count) }
    }

    /// Recherche par dichotomie dans une liste rangée par instant croissant.
    static func last(in frames: [StoredFrame], atOrBefore time: CFTimeInterval) -> StoredFrame? {
        var low = 0
        var high = frames.count - 1
        var found: StoredFrame?
        while low <= high {
            let middle = (low + high) / 2
            if frames[middle].time <= time {
                found = frames[middle]
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        return found
    }
}

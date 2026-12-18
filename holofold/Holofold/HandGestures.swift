import CoreVideo
import Foundation
import Vision
import simd

// MARK: - Les gestes de la main, sans toucher l'écran
//
// La caméra avant qui suit le visage voit aussi la main qui passe devant l'écran plié. Vision y repère les
// articulations de la main (`VNDetectHumanHandPoseRequest`) ; on n'en garde que le centre, et l'on regarde
// comment il bouge de gauche à droite :
// - un balayage rapide change d'hologramme (vers la gauche : le suivant, vers la droite : le précédent),
//   comme on tourne une carte ;
// - un mouvement lent fait tourner l'objet avec la main.
// Les images sont analysées sur l'appareil, puis oubliées : rien n'est enregistré ni envoyé.

/// Ce que la main demande.
enum HandGesture: Equatable {
    /// Un balayage : +1 vers la droite du spectateur, -1 vers la gauche.
    case swipe(Int)
    /// Tourner l'objet de cet angle, en radians (positif : vers la droite du spectateur, comme le doigt).
    case turn(Float)
}

/// Reconnaît les deux gestes à partir de la place de la main, de gauche à droite, image après image. Logique pure,
/// sans caméra : les essais la nourrissent de positions écrites à la main.
struct HandSwipeDetector {
    /// Un balayage parcourt au moins `reach` (en largeurs d'image) en moins de `window` secondes.
    var window: TimeInterval = 0.35
    var reach: Float = 0.25
    /// Après un balayage, la main revient : rien n'est compté pendant ce temps.
    var cooldown: TimeInterval = 0.8
    /// Plus vite que cela (largeurs d'image par seconde), la main balaie : elle ne fait plus tourner l'objet.
    var turnSpeed: Float = 0.6
    /// L'angle dont l'objet tourne pour toute la largeur de l'image (trois quarts de tour) : la main ne
    /// parcourt jamais toute l'image.
    var turnGain: Float = .pi * 1.5
    /// En dessous, le mouvement est du bruit de mesure.
    var jitter: Float = 0.006
    /// La place qui fait tourner l'objet est lissée : une main immobile ne le fait pas trembler.
    var calm: Float = 0.5

    private var trail: [(t: TimeInterval, x: Float)] = []
    private var last: (t: TimeInterval, x: Float)?
    private var smooth: Float?
    private var quietUntil: TimeInterval = -.infinity

    /// La main est vue en `x` (de -0,5 à 0,5 : de la gauche à la droite du spectateur), ou n'est pas vue (`nil`).
    mutating func feed(x: Float?, at t: TimeInterval) -> [HandGesture] {
        guard let x, x.isFinite else {
            reset()
            return []
        }
        var out: [HandGesture] = []
        let quiet = t < quietUntil
        if let last, let before = smooth, t > last.t, t - last.t < 0.25 {
            let speed = abs(x - last.x) / Float(t - last.t)
            let now = before + (x - before) * calm
            smooth = now
            let dx = now - before
            if !quiet, speed < turnSpeed, abs(dx) > jitter { out.append(.turn(dx * turnGain)) }
        } else {
            smooth = x
        }
        last = (t, x)
        trail.append((t, x))
        trail.removeAll { t - $0.t > window }
        if !quiet, let first = trail.first {
            let span = x - first.x
            // Le mouvement doit aller dans un seul sens : une main qui hésite ne balaie pas.
            let steady = zip(trail, trail.dropFirst()).allSatisfy { ($1.x - $0.x) * span >= -jitter * 2 }
            if abs(span) >= reach, steady {
                out = [.swipe(span > 0 ? 1 : -1)]
                quietUntil = t + cooldown
                trail.removeAll()
            }
        }
        return out
    }

    mutating func reset() {
        trail.removeAll()
        last = nil
        smooth = nil
    }
}

/// Une main vue par la caméra : son centre, dans le repère du capteur, de -0,5 à 0,5 le long du grand côté de
/// l'image (x vers la droite de l'image, y vers le haut), ou rien.
struct HandSighting {
    var center: SIMD2<Float>?
    var timestamp: TimeInterval
}

/// Cherche une main dans les images que lui confie la source du visage, sur son propre fil : le suivi du visage
/// n'attend jamais la main. Une seule image à la fois ; celles qui arrivent pendant l'analyse sont ignorées.
final class HandWatcher {
    /// Appelé sur le fil de la main.
    var sink: ((HandSighting) -> Void)?

    private let queue = DispatchQueue(label: "holofold.tracking.hand", qos: .userInitiated)
    private let lock = NSLock()
    private var wanted = false
    private var busy = false
    private var lastStamp: TimeInterval = -.infinity
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()

    /// Vingt images par seconde suffisent pour suivre un balayage.
    static let interval: TimeInterval = 1.0 / 20

    var enabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return wanted }
        set { lock.lock(); wanted = newValue; lock.unlock() }
    }

    /// Une image de la caméra, telle que le capteur la voit. Appelé sur le fil de la source.
    func offer(_ pixels: CVPixelBuffer, at stamp: TimeInterval) {
        lock.lock()
        guard wanted, !busy, stamp - lastStamp >= HandWatcher.interval * 0.9 else {
            lock.unlock()
            return
        }
        busy = true
        lastStamp = stamp
        lock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            let center = self.look(at: pixels)
            self.lock.lock()
            self.busy = false
            let still = self.wanted
            self.lock.unlock()
            if still { self.sink?(HandSighting(center: center, timestamp: stamp)) }
        }
    }

    /// Sur le fil de la main.
    private func look(at pixels: CVPixelBuffer) -> SIMD2<Float>? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:])
        guard (try? handler.perform([request])) != nil,
              let hand = request.results?.first, hand.confidence > 0.5,
              let joints = try? hand.recognizedPoints(.all) else { return nil }
        let size = SIMD2<Float>(Float(CVPixelBufferGetWidth(pixels)), Float(CVPixelBufferGetHeight(pixels)))
        let sure = joints.values.filter { $0.confidence > 0.3 }.map { SIMD2<Float>(Float($0.location.x), Float($0.location.y)) }
        return HandWatcher.center(of: sure, imageSize: size)
    }

    /// Le centre des articulations sûres (coordonnées de Vision : de 0 à 1, origine en bas à gauche), ramené au
    /// grand côté de l'image et centré. Il faut assez d'articulations pour croire que c'est une main.
    static func center(of points: [SIMD2<Float>], imageSize: SIMD2<Float>) -> SIMD2<Float>? {
        guard points.count >= 6, imageSize.x > 0, imageSize.y > 0 else { return nil }
        var sum = SIMD2<Float>(0, 0)
        for p in points { sum += p }
        let mean = sum / Float(points.count)
        return (mean - 0.5) * imageSize / max(imageSize.x, imageSize.y)
    }
}

extension Gallery {
    /// L'objet suivant (`by` = 1) ou précédent (-1) dans la galerie, parmi ceux que le spectateur peut montrer.
    /// La galerie fait une boucle.
    static func step(from id: String, by: Int, allows: (String) -> Bool) -> String {
        let ids = all.map(\.id).filter(allows)
        guard !ids.isEmpty else { return id }
        guard let at = ids.firstIndex(of: id) else { return ids[0] }
        let next = ((at + by) % ids.count + ids.count) % ids.count
        return ids[next]
    }
}

import CoreVideo
import SwiftUI
import Foundation
import ImageIO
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
    /// Un balayage parcourt au moins `reach` (en grands côtés d'image), dans un seul sens, à `swipeSpeed` au moins,
    /// le tout en moins de `window` secondes.
    var window: TimeInterval = 0.5
    var reach: Float = 0.2
    var swipeSpeed: Float = 0.7
    /// Après un balayage, la main revient : rien n'est compté pendant ce temps.
    var cooldown: TimeInterval = 0.7
    /// Plus vite que cela (grands côtés d'image par seconde), la main balaie : elle ne fait plus tourner l'objet.
    var turnSpeed: Float = 0.6
    /// L'angle dont l'objet tourne pour tout le grand côté de l'image (trois quarts de tour) : la main ne le
    /// parcourt jamais en entier.
    var turnGain: Float = .pi * 1.5
    /// En dessous, le mouvement est du bruit de mesure.
    var jitter: Float = 0.006
    /// La place qui fait tourner l'objet est lissée : une main immobile ne le fait pas trembler.
    var calm: Float = 0.5
    /// Une main qui va vite est floue : la caméra la perd souvent une image ou deux. Tant qu'elle ne disparaît pas
    /// plus longtemps que cela, le geste continue.
    var gap: TimeInterval = 0.3

    private var trail: [(t: TimeInterval, x: Float)] = []
    private var last: (t: TimeInterval, x: Float)?
    private var smooth: Float?
    private var lostSince: TimeInterval?
    private var quietUntil: TimeInterval = -.infinity

    /// La main est vue en `x` (de -0,5 à 0,5 : de la gauche à la droite du spectateur), ou n'est pas vue (`nil`).
    mutating func feed(x: Float?, at t: TimeInterval) -> [HandGesture] {
        guard let x, x.isFinite else {
            let since = lostSince ?? t
            lostSince = since
            smooth = nil
            if t - since > gap { reset() }
            return []
        }
        lostSince = nil
        var out: [HandGesture] = []
        let quiet = t < quietUntil
        // Tourner : seulement d'une image à la suivante, jamais par-dessus une image perdue.
        if let last, let before = smooth, t > last.t, t - last.t < 0.15 {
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
        if !quiet, let direction = sweep(to: x, at: t) {
            out = [.swipe(direction)]
            quietUntil = t + cooldown
            trail.removeAll()
            smooth = nil
        }
        return out
    }

    /// Remonte la trace depuis la place actuelle, tant que la main allait dans le même sens : si, depuis un de ces
    /// points, elle a parcouru assez de chemin assez vite, c'est un balayage. Le point de départ n'est pas
    /// forcément le plus ancien : une main qui attendait puis balaie compte aussi.
    private func sweep(to x: Float, at t: TimeInterval) -> Int? {
        guard trail.count >= 2 else { return nil }
        var sign: Float = 0
        var newer = x
        for point in trail.dropLast().reversed() {
            let step = newer - point.x
            if abs(step) > jitter {
                let s: Float = step > 0 ? 1 : -1
                if sign == 0 { sign = s } else if s != sign { break }
            }
            newer = point.x
            let span = x - point.x
            let elapsed = Float(max(t - point.t, 0.03))
            if abs(span) >= reach, abs(span) / elapsed >= swipeSpeed, span * sign > 0 {
                return span > 0 ? 1 : -1
            }
        }
        return nil
    }

    mutating func reset() {
        trail.removeAll()
        last = nil
        smooth = nil
        lostSince = nil
    }
}

/// Une main vue par la caméra : son centre dans l'image remise droite (le haut du visage en haut), de -0,5 à 0,5
/// le long du grand côté de l'image (x vers la droite de l'image droite, y vers le haut), ou rien.
struct HandSighting {
    var center: SIMD2<Float>?
    var timestamp: TimeInterval
}

/// Cherche une main dans les images que lui confie la source du visage, sur son propre fil : le suivi du visage
/// n'attend jamais la main. Une seule image à la fois ; celles qui arrivent pendant l'analyse sont ignorées.
///
/// Le téléphone plié en L est couché : l'image du capteur est alors tournée d'un quart de tour par rapport au
/// spectateur, et Vision reconnaît bien moins les mains de travers. On lui donne donc l'image remise droite,
/// d'après le quart de tour que le suivi du visage a relevé (`quarter`, comme `CoordinateConverter`).
final class HandWatcher {
    /// Appelé sur le fil de la main.
    var sink: ((HandSighting) -> Void)?

    private let queue = DispatchQueue(label: "holofold.tracking.hand", qos: .userInitiated)
    private let lock = NSLock()
    private var wanted = false
    private var busy = false
    private var turn = 0
    private var lastStamp: TimeInterval = -.infinity
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()

    /// Trente images par seconde au plus : un balayage rapide dure à peine un tiers de seconde.
    static let interval: TimeInterval = 1.0 / 30

    var enabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return wanted }
        set { lock.lock(); wanted = newValue; lock.unlock() }
    }

    /// Vers où pointe le haut du visage dans l'image du capteur : 0 vers le haut, 1 vers la droite, 2 vers le
    /// bas, 3 vers la gauche.
    var quarter: Int {
        get { lock.lock(); defer { lock.unlock() }; return turn }
        set { lock.lock(); turn = ((newValue % 4) + 4) % 4; lock.unlock() }
    }

    /// Comment dire à Vision de lire l'image du capteur pour qu'elle soit droite : le haut affiché est celui du
    /// visage. `.left` : le haut affiché est la droite du capteur ; `.right` : sa gauche.
    static func orientation(quarter: Int) -> CGImagePropertyOrientation {
        switch ((quarter % 4) + 4) % 4 {
        case 1: return .left
        case 2: return .down
        case 3: return .right
        default: return .up
        }
    }

    /// Une image de la caméra, telle que le capteur la voit. Appelé sur le fil de la source.
    func offer(_ pixels: CVPixelBuffer, at stamp: TimeInterval) {
        lock.lock()
        guard wanted, !busy, stamp - lastStamp >= HandWatcher.interval * 0.8 else {
            lock.unlock()
            return
        }
        busy = true
        lastStamp = stamp
        let quarter = turn
        lock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            let center = self.look(at: pixels, quarter: quarter)
            self.lock.lock()
            self.busy = false
            let still = self.wanted
            self.lock.unlock()
            if still { self.sink?(HandSighting(center: center, timestamp: stamp)) }
        }
    }

    /// Sur le fil de la main.
    private func look(at pixels: CVPixelBuffer, quarter: Int) -> SIMD2<Float>? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: HandWatcher.orientation(quarter: quarter), options: [:])
        guard (try? handler.perform([request])) != nil,
              let hand = request.results?.first, hand.confidence > 0.3,
              let joints = try? hand.recognizedPoints(.all) else { return nil }
        // Les points de Vision sont donnés dans l'image remise droite : ses côtés sont échangés d'un quart de tour.
        let width = Float(CVPixelBufferGetWidth(pixels))
        let height = Float(CVPixelBufferGetHeight(pixels))
        let size = quarter % 2 == 1 ? SIMD2<Float>(height, width) : SIMD2<Float>(width, height)
        let sure = joints.values.filter { $0.confidence > 0.25 }.map { SIMD2<Float>(Float($0.location.x), Float($0.location.y)) }
        return HandWatcher.center(of: sure, imageSize: size)
    }

    /// Le centre des articulations sûres (coordonnées de Vision : de 0 à 1, origine en bas à gauche), ramené au
    /// grand côté de l'image et centré. Il faut assez d'articulations pour croire que c'est une main.
    static func center(of points: [SIMD2<Float>], imageSize: SIMD2<Float>) -> SIMD2<Float>? {
        guard points.count >= 5, imageSize.x > 0, imageSize.y > 0 else { return nil }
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

/// Le signe de la main, en haut de la scène : il s'allume quand la caméra voit une main, et montre un instant le
/// nom de l'hologramme qu'un balayage vient d'appeler.
struct HandBadge: View {
    let near: Bool
    let name: String?

    var body: some View {
        VStack {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(near ? Holo.blue : Color.white.opacity(0.4))
                if let name {
                    Text(name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().stroke(Holo.blue.opacity(near ? 0.7 : 0.2), lineWidth: 1))
            .shadow(color: Holo.blue.opacity(near ? 0.6 : 0), radius: 8)
            .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name ?? T("Main vue", "Hand seen"))
    }
}

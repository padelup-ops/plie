import CoreImage
import CoreVideo
import SwiftUI
import Foundation
import ImageIO
import QuartzCore
import Vision
import simd

// MARK: - Les gestes de la main, sans toucher l'écran
//
// La caméra avant qui suit le visage voit aussi la main qui passe devant l'écran plié. Vision y repère les
// articulations de la main (`VNDetectHumanHandPoseRequest`). Trois gestes, qui ne se mélangent pas :
// - pincer dans l'air (pouce et index joints) attrape l'objet : main pincée, un déplacement de côté le fait
//   tourner, vers le haut ou le bas l'agrandit ou le réduit. Tant que la main pince, rien d'autre ne compte ;
// - dessiner des ronds avec l'index fait tourner l'objet, d'un tour par rond ;
// - un balayage franc, rapide et bien horizontal, main ouverte, change d'hologramme (vers la gauche : le
//   suivant, vers la droite : le précédent), comme on tourne une carte.
// Les images sont analysées sur l'appareil, puis oubliées : rien n'est enregistré ni envoyé.

/// Ce que la main demande.
enum HandGesture: Equatable {
    /// Un balayage : +1 vers la droite du spectateur, -1 vers la gauche.
    case swipe(Int)
    /// Tourner l'objet de cet angle, en radians (positif : vers la droite du spectateur, comme le doigt).
    case turn(Float)
    /// Multiplier la taille de l'objet par ce facteur.
    case zoom(Float)
    /// La main pince (l'objet est tenu) ou relâche.
    case grab(Bool)
}

/// Une main, ramenée au repère de l'écran : x vers la droite du spectateur, y vers le haut, en grands côtés
/// d'image (de -0,5 à 0,5).
struct HandFrame {
    /// Le centre de la main.
    var palm: SIMD2<Float>
    /// Entre le bout du pouce et le bout de l'index : le point que l'on tient quand on pince.
    var grip: SIMD2<Float>?
    /// L'écart du pouce et de l'index, rapporté à la taille de la main (0 : joints).
    var pinch: Float?
    /// Le bout de l'index.
    var tip: SIMD2<Float>?
}

/// Reconnaît les gestes à partir de la main, image après image. Logique pure, sans caméra : les essais la
/// nourrissent de mains écrites à la main.
struct HandGestureReader {
    // Pincer
    /// En dessous, le pouce et l'index sont joints : la main pince. Au-dessus de `pinchOff`, elle relâche.
    /// L'écart entre les deux évite que la prise clignote.
    var pinchOn: Float = 0.3
    var pinchOff: Float = 0.5
    /// Main pincée : l'angle dont l'objet tourne pour tout le grand côté de l'image (un tour).
    var grabTurnGain: Float = .pi * 2
    /// Main pincée : monter d'un grand côté d'image multiplie la taille par e^zoomGain.
    var zoomGain: Float = 2.5
    /// Main pincée, le geste choisit un seul axe : une fois la main partie de `lockDistance`, c'est de côté (tourner)
    /// ou en hauteur (grossir) qu'elle va, et l'autre direction ne compte plus. Une main qui tourne l'objet en
    /// montant ou descendant un peu ne le grossit donc pas. Il faut aller nettement plus en hauteur que de côté
    /// (`zoomBias`) pour grossir. Après une pause de `unlockPause`, main toujours pincée, le geste peut repartir
    /// dans l'autre direction.
    var lockDistance: Float = 0.025
    var zoomBias: Float = 1.3
    var unlockPause: TimeInterval = 0.35

    // Les ronds de l'index
    /// Un rond se reconnaît quand l'index a tourné d'au moins un demi-tour autour du même centre…
    var circleStart: Float = .pi
    /// … sur un cercle d'au moins ce rayon, assez régulier.
    var circleRadius: Float = 0.025
    var circleSpread: Float = 0.35
    /// L'objet fait un tour par rond de l'index.
    var circleGain: Float = 1

    // Le balayage
    /// Un balayage parcourt au moins `reach` de côté, à `swipeSpeed` au moins, dans un seul sens, en montant ou
    /// descendant moins que `slant` fois ce qu'il avance de côté, le tout en moins de `window` secondes.
    var window: TimeInterval = 0.5
    var reach: Float = 0.3
    var swipeSpeed: Float = 1.1
    var slant: Float = 0.6
    /// Après un balayage, la main revient : rien n'est compté pendant ce temps. Après une prise ou des ronds,
    /// la main qui s'en va ne balaie pas non plus.
    var cooldown: TimeInterval = 0.8
    var settle: TimeInterval = 0.6

    /// En dessous, le mouvement est du bruit de mesure.
    var jitter: Float = 0.004
    /// La prise est lissée : une main immobile ne fait pas trembler l'objet.
    var calm: Float = 0.5
    /// Une main qui va vite est floue : la caméra la perd souvent une image ou deux. Tant qu'elle ne disparaît pas
    /// plus longtemps que cela, le geste continue.
    var gap: TimeInterval = 0.3

    private(set) var holding = false
    private(set) var circling = false
    private var heldAt: SIMD2<Float>?
    private var heldTime: TimeInterval = 0
    /// L'axe choisi par la main pincée : 0 de côté, 1 en hauteur, `nil` pas encore choisi.
    private var axis: Int?
    private var travel = SIMD2<Float>(0, 0)
    private var stillSince: TimeInterval?
    private var trail: [(t: TimeInterval, p: SIMD2<Float>)] = []
    private var tips: [(t: TimeInterval, p: SIMD2<Float>)] = []
    private var lostSince: TimeInterval?
    private var quietUntil: TimeInterval = -.infinity

    /// Une image : la main vue, ou aucune (`nil`) à l'instant `t`.
    mutating func feed(_ hand: HandFrame?, at t: TimeInterval) -> [HandGesture] {
        guard let hand else {
            let since = lostSince ?? t
            lostSince = since
            heldAt = nil
            guard t - since > gap else { return [] }
            let wasHolding = holding
            reset()
            return wasHolding ? [.grab(false)] : []
        }
        lostSince = nil
        var out: [HandGesture] = []

        // 1. Pincer : prendre ou relâcher.
        if let pinch = hand.pinch {
            if !holding, pinch < pinchOn {
                holding = true
                heldAt = nil
                unlock()
                circling = false
                trail.removeAll()
                tips.removeAll()
                out.append(.grab(true))
            } else if holding, pinch > pinchOff {
                holding = false
                heldAt = nil
                quietUntil = max(quietUntil, t + settle)
                trail.removeAll()
                out.append(.grab(false))
            }
        }
        if holding {
            if let grip = hand.grip {
                if let before = heldAt, t - heldTime < 0.15 {
                    let now = before + (grip - before) * calm
                    out += hold(now - before, at: t)
                    heldAt = now
                } else {
                    heldAt = grip
                }
                heldTime = t
            }
            return out
        }

        // 2. Les ronds de l'index.
        if let tip = hand.tip, let angle = circle(tip, at: t) {
            out.append(.turn(angle))
            quietUntil = max(quietUntil, t + settle)
            trail.removeAll()
            return out
        }

        // 3. Le balayage, main ouverte.
        trail.append((t, hand.palm))
        trail.removeAll { t - $0.t > window }
        if t >= quietUntil, let direction = sweep(at: t) {
            out.append(.swipe(direction))
            quietUntil = t + cooldown
            trail.removeAll()
            tips.removeAll()
        }
        return out
    }

    /// Un pas de la main pincée : il va sur l'axe choisi, ou attend qu'un axe le soit.
    private mutating func hold(_ d: SIMD2<Float>, at t: TimeInterval) -> [HandGesture] {
        // Une main immobile un moment libère l'axe : le geste suivant peut aller dans l'autre direction.
        if simd_length(d) < jitter {
            let since = stillSince ?? t
            stillSince = since
            if t - since >= unlockPause { unlock() }
            return []
        }
        stillSince = nil
        var step = d
        if axis == nil {
            travel += d
            guard simd_length(travel) >= lockDistance else { return [] }
            axis = abs(travel.y) > abs(travel.x) * zoomBias ? 1 : 0
            // Le chemin fait avant le choix n'est pas perdu : il compte sur l'axe choisi.
            step = travel
        }
        if axis == 1 {
            return abs(step.y) > jitter ? [.zoom(exp(step.y * zoomGain))] : []
        }
        return abs(step.x) > jitter ? [.turn(step.x * grabTurnGain)] : []
    }

    private mutating func unlock() {
        axis = nil
        travel = SIMD2<Float>(0, 0)
        stillSince = nil
    }

    /// Le bout de l'index tourne-t-il en rond ? Si oui, l'angle dont il vient de tourner, déjà converti en
    /// rotation de l'objet (sens des aiguilles d'une montre, vu par le spectateur : vers la droite).
    private mutating func circle(_ tip: SIMD2<Float>, at t: TimeInterval) -> Float? {
        tips.append((t, tip))
        tips.removeAll { t - $0.t > 1.2 }
        guard tips.count >= 8 else {
            circling = false
            return nil
        }
        var sum = SIMD2<Float>(0, 0)
        for point in tips { sum += point.p }
        let center = sum / Float(tips.count)
        let radii: [Float] = tips.map { simd_distance($0.p, center) }
        let mean: Float = radii.reduce(0, +) / Float(radii.count)
        var variance: Float = 0
        for r in radii { variance += (r - mean) * (r - mean) }
        variance /= Float(radii.count)
        guard mean >= circleRadius, variance.squareRoot() / mean <= circleSpread else {
            circling = false
            return nil
        }
        // L'angle parcouru autour du centre, d'image en image.
        var swept: Float = 0
        var last: Float = 0
        for (a, b) in zip(tips, tips.dropFirst()) {
            let from = atan2(a.p.y - center.y, a.p.x - center.x)
            let to = atan2(b.p.y - center.y, b.p.x - center.x)
            var step = to - from
            if step > .pi { step -= 2 * .pi }
            if step < -.pi { step += 2 * .pi }
            swept += step
            last = step
        }
        guard abs(swept) >= circleStart, last * swept > 0 else {
            circling = false
            return nil
        }
        circling = true
        // Dans le sens des aiguilles d'une montre (angle qui décroît, y vers le haut) : l'objet tourne à droite.
        return -last * circleGain
    }

    /// Remonte la trace depuis la place actuelle de la main, tant qu'elle allait dans le même sens de côté : si,
    /// depuis un de ces points, elle a parcouru assez de chemin, assez vite et assez droit, c'est un balayage. Le
    /// point de départ n'est pas forcément le plus ancien : une main qui attendait puis balaie compte aussi.
    private func sweep(at t: TimeInterval) -> Int? {
        guard let now = trail.last, trail.count >= 3 else { return nil }
        var sign: Float = 0
        var newer = now.p.x
        var low = now.p.y
        var high = now.p.y
        for point in trail.dropLast().reversed() {
            let step = newer - point.p.x
            if abs(step) > jitter {
                let s: Float = step > 0 ? 1 : -1
                if sign == 0 { sign = s } else if s != sign { break }
            }
            newer = point.p.x
            low = min(low, point.p.y)
            high = max(high, point.p.y)
            let span = now.p.x - point.p.x
            let elapsed = Float(max(t - point.t, 0.03))
            if abs(span) >= reach, abs(span) / elapsed >= swipeSpeed, span * sign > 0, high - low <= slant * abs(span) {
                return span > 0 ? 1 : -1
            }
        }
        return nil
    }

    mutating func reset() {
        unlock()
        holding = false
        circling = false
        heldAt = nil
        trail.removeAll()
        tips.removeAll()
        lostSince = nil
    }
}

/// Une main vue par la caméra, dans l'image remise droite (le haut du visage en haut), en grands côtés d'image
/// (de -0,5 à 0,5, x vers la droite de l'image droite, y vers le haut). `palm` vide : pas de main.
struct HandSighting {
    var palm: SIMD2<Float>?
    var grip: SIMD2<Float>?
    var pinch: Float?
    var tip: SIMD2<Float>?
    var timestamp: TimeInterval

    init(palm: SIMD2<Float>?, grip: SIMD2<Float>? = nil, pinch: Float? = nil, tip: SIMD2<Float>? = nil, timestamp: TimeInterval) {
        self.palm = palm
        self.grip = grip
        self.pinch = pinch
        self.tip = tip
        self.timestamp = timestamp
    }
}

/// Ce que l'analyse de la main coûte, mesuré sur l'appareil pendant qu'elle tourne. Rien n'y est estimé.
struct HandMeasure: Equatable {
    /// Le détecteur qui a réellement fait ces analyses : 0 Vision, 1 les modèles de MediaPipe.
    var engine: Int
    /// La durée d'une analyse, en millisecondes : moyenne glissante sur une vingtaine d'analyses.
    var milliseconds: Double
    /// Les analyses terminées pendant la dernière seconde entière ; 0 tant qu'une seconde n'est pas passée.
    var rate: Double
    /// Une main était-elle vue à la dernière analyse ?
    var seen: Bool
    /// Le nombre d'analyses depuis le choix de ce détecteur.
    var count: Int
}

/// Tient la mesure à jour, analyse après analyse.
struct HandMeter {
    private(set) var measure: HandMeasure?
    private var secondStart: TimeInterval = 0
    private var secondCount = 0

    /// Une analyse de plus : sa durée entre dans la moyenne glissante, et le compte de la seconde en cours
    /// devient le rythme quand la seconde est finie. Après un arrêt, le compte repart sans rien publier.
    mutating func note(engine: Int, spent: TimeInterval, seen: Bool, now: TimeInterval) {
        let ms = spent * 1000
        guard var next = measure, next.engine == engine else {
            measure = HandMeasure(engine: engine, milliseconds: ms, rate: 0, seen: seen, count: 1)
            secondStart = now
            secondCount = 0
            return
        }
        next.milliseconds += (ms - next.milliseconds) * 0.1
        next.seen = seen
        next.count += 1
        secondCount += 1
        let elapsed = now - secondStart
        if elapsed > 2 {
            secondStart = now
            secondCount = 0
        } else if elapsed >= 1 {
            next.rate = Double(secondCount) / elapsed
            secondStart = now
            secondCount = 0
        }
        measure = next
    }
}

/// Cherche une main dans les images que lui confie la source du visage, sur son propre fil : le suivi du visage
/// n'attend jamais la main. Une seule image à la fois ; celles qui arrivent pendant l'analyse sont ignorées.
///
/// Le téléphone plié en L est couché : l'image du capteur est alors tournée d'un quart de tour par rapport au
/// spectateur, et Vision reconnaît bien moins les mains de travers. On lui donne donc l'image remise droite,
/// d'après le quart de tour que le suivi du visage a relevé (`quarter`, comme `CoordinateConverter`).
///
/// Deux détecteurs au choix (`engine`) : Vision (0), ou les modèles de MediaPipe passés par Core ML (1, voir
/// HandLandmarks.swift). Si les modèles ne se chargent pas, Vision fait le travail, et la mesure le dit.
final class HandWatcher {
    /// Appelé sur le fil de la main.
    var sink: ((HandSighting) -> Void)?

    private let queue = DispatchQueue(label: "holofold.tracking.hand", qos: .userInitiated)
    private let lock = NSLock()
    private var wanted = false
    private var busy = false
    private var turn = 0
    private var choice = 0
    private var meter = HandMeter()
    private var lastStamp: TimeInterval = -.infinity
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()
    // Sur le fil de la main seulement.
    private var landmarker: HandLandmarker?
    private var landmarkerMissing = false
    private var lastLandmarks: TimeInterval = -.infinity

    /// Trente images par seconde au plus : un balayage rapide dure à peine un tiers de seconde.
    static let interval: TimeInterval = 1.0 / 30

    var enabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return wanted }
        set { lock.lock(); wanted = newValue; lock.unlock() }
    }

    /// Le détecteur voulu : 0 Vision, 1 les modèles de MediaPipe. En changer remet la mesure à zéro.
    var engine: Int {
        get { lock.lock(); defer { lock.unlock() }; return choice }
        set {
            lock.lock()
            if choice != newValue {
                choice = newValue
                meter = HandMeter()
            }
            lock.unlock()
        }
    }

    /// La dernière mesure, ou rien tant qu'aucune image n'a été analysée avec ce détecteur.
    var measure: HandMeasure? {
        lock.lock(); defer { lock.unlock() }
        return meter.measure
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
        let engine = choice
        lock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            let begin = CACurrentMediaTime()
            let (sighting, used) = self.look(at: pixels, quarter: quarter, stamp: stamp, engine: engine)
            let end = CACurrentMediaTime()
            self.lock.lock()
            self.busy = false
            let still = self.wanted
            if self.choice == engine {
                self.meter.note(engine: used, spent: end - begin, seen: sighting.palm != nil, now: end)
            }
            self.lock.unlock()
            if still { self.sink?(sighting) }
        }
    }

    /// Sur le fil de la main. Rend aussi le détecteur qui a vraiment servi.
    private func look(at pixels: CVPixelBuffer, quarter: Int, stamp: TimeInterval, engine: Int) -> (HandSighting, Int) {
        if engine == 1, let landmarker = models() {
            // Après une pause, la main n'est plus là où on l'a laissée : on repart de la recherche de la paume.
            if stamp - lastLandmarks > 0.5 { landmarker.reset() }
            lastLandmarks = stamp
            let image = CIImage(cvPixelBuffer: pixels).oriented(HandWatcher.orientation(quarter: quarter))
            guard let hand = landmarker.track(image) else { return (HandSighting(palm: nil, timestamp: stamp), 1) }
            return (HandWatcher.sighting(hand, at: stamp), 1)
        }
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: HandWatcher.orientation(quarter: quarter), options: [:])
        guard (try? handler.perform([request])) != nil,
              let hand = request.results?.first, hand.confidence > 0.3,
              let joints = try? hand.recognizedPoints(.all) else { return (HandSighting(palm: nil, timestamp: stamp), 0) }
        // Les points de Vision sont donnés dans l'image remise droite : ses côtés sont échangés d'un quart de tour.
        let width = Float(CVPixelBufferGetWidth(pixels))
        let height = Float(CVPixelBufferGetHeight(pixels))
        let size = quarter % 2 == 1 ? SIMD2<Float>(height, width) : SIMD2<Float>(width, height)
        var points: [VNHumanHandPoseObservation.JointName: SIMD2<Float>] = [:]
        for (name, point) in joints where point.confidence > 0.25 {
            points[name] = HandWatcher.place(SIMD2<Float>(Float(point.location.x), Float(point.location.y)), imageSize: size)
        }
        return (HandWatcher.sighting(points, at: stamp), 0)
    }

    /// Les modèles, chargés la première fois qu'on en a besoin. Rien s'ils manquent : on ne réessaie pas.
    private func models() -> HandLandmarker? {
        if landmarker == nil, !landmarkerMissing {
            landmarker = HandLandmarker()
            landmarkerMissing = landmarker == nil
        }
        return landmarker
    }

    /// La même main, d'après les 21 points des modèles de MediaPipe. Le centre est la moyenne des points, comme
    /// avec Vision. L'écart du pouce et de l'index se compte dans l'espace, sur les points « monde » : la main
    /// peut donc pincer en pointant vers la caméra. Leur profondeur est une estimation du modèle, pas une mesure.
    static func sighting(_ hand: HandLandmarks, at stamp: TimeInterval) -> HandSighting {
        guard hand.points.count == 21, hand.world.count == 21, hand.imageSize.x > 0, hand.imageSize.y > 0 else {
            return HandSighting(palm: nil, timestamp: stamp)
        }
        // Les points ont leur origine en haut à gauche ; `place` attend celle de Vision, en bas à gauche.
        let placed = hand.points.map { p in
            place(SIMD2<Float>(p.x / hand.imageSize.x, 1 - p.y / hand.imageSize.y), imageSize: hand.imageSize)
        }
        var sum = SIMD2<Float>(0, 0)
        for p in placed { sum += p }
        var pinch: Float?
        let size = simd_distance(hand.world[0], hand.world[9])
        if size > 0.005 { pinch = simd_distance(hand.world[4], hand.world[8]) / size }
        return HandSighting(palm: sum / Float(placed.count), grip: (placed[4] + placed[8]) / 2, pinch: pinch, tip: placed[8], timestamp: stamp)
    }

    /// Un point de Vision (de 0 à 1, origine en bas à gauche) ramené au grand côté de l'image et centré.
    static func place(_ p: SIMD2<Float>, imageSize: SIMD2<Float>) -> SIMD2<Float> {
        (p - 0.5) * imageSize / max(imageSize.x, imageSize.y, 1)
    }

    /// Ce qu'on retient d'une main : son centre (s'il y a assez d'articulations pour croire que c'en est une), la
    /// prise entre le pouce et l'index et leur écart rapporté à la taille de la main, le bout de l'index.
    static func sighting(_ points: [VNHumanHandPoseObservation.JointName: SIMD2<Float>], at stamp: TimeInterval) -> HandSighting {
        guard points.count >= 5 else { return HandSighting(palm: nil, timestamp: stamp) }
        var sum = SIMD2<Float>(0, 0)
        for p in points.values { sum += p }
        let palm = sum / Float(points.count)
        var grip: SIMD2<Float>?
        var pinch: Float?
        if let thumb = points[.thumbTip], let index = points[.indexTip] {
            grip = (thumb + index) / 2
            // La taille de la main : du poignet à la base du majeur, sinon l'étendue des articulations vues.
            var size: Float = 0
            if let wrist = points[.wrist], let base = points[.middleMCP] {
                size = simd_distance(wrist, base)
            } else {
                var low = palm
                var high = palm
                for p in points.values {
                    low = simd_min(low, p)
                    high = simd_max(high, p)
                }
                size = max(high.x - low.x, high.y - low.y) * 0.5
            }
            if size > 0.005 { pinch = simd_distance(thumb, index) / size }
        }
        return HandSighting(palm: palm, grip: grip, pinch: pinch, tip: points[.indexTip], timestamp: stamp)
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

/// Ce que la main fait devant l'écran, pour le signe affiché en haut de la scène.
enum HandPresence: Equatable {
    case away, near, holding
}

/// Le signe de la main, en haut de la scène : il s'allume quand la caméra voit une main, montre la pince quand
/// elle tient l'objet, et un instant le nom de l'hologramme qu'un balayage vient d'appeler.
struct HandBadge: View {
    let presence: HandPresence
    let name: String?

    var body: some View {
        VStack {
            HStack(spacing: 8) {
                Image(systemName: presence == .holding ? "hand.pinch.fill" : "hand.raised.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(presence == .away ? Color.white.opacity(0.4) : Holo.blue)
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
            .overlay(Capsule().stroke(Holo.blue.opacity(presence == .away ? 0.2 : 0.7), lineWidth: presence == .holding ? 2 : 1))
            .shadow(color: Holo.blue.opacity(presence == .away ? 0 : 0.6), radius: presence == .holding ? 12 : 8)
            .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name ?? (presence == .holding ? T("Objet tenu", "Object held") : T("Main vue", "Hand seen")))
    }
}

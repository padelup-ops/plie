import Foundation
import simd

// MARK: - La position des deux yeux

/// Les deux yeux du spectateur, en mètres.
struct EyeGeometry: Equatable {
    var left: SIMD3<Float>
    var right: SIMD3<Float>
    /// C = (L + R) / 2
    var center: SIMD3<Float>
    /// IPD = ‖R − L‖
    var interocularDistance: Float

    init(left: SIMD3<Float>, right: SIMD3<Float>) {
        self.left = left
        self.right = right
        center = (left + right) * 0.5
        interocularDistance = simd_distance(left, right)
    }

    init(center: SIMD3<Float>, half: SIMD3<Float>) {
        self.init(left: center - half, right: center + half)
    }

    /// La moitié du chemin de l'œil gauche à l'œil droit.
    var half: SIMD3<Float> { (right - left) * 0.5 }
}

/// D'où vient une position d'yeux. Une valeur estimée n'est jamais présentée comme une mesure.
enum EyeSource: String {
    /// Les deux yeux sont mesurés en 3D par le capteur de profondeur.
    case measured
    /// Les yeux sont vus dans l'image, mais leur distance (ou leur écart) est déduite d'un écart supposé.
    case estimated
    case simulated
    /// Pas de visage : l'inclinaison de l'appareil tient lieu de regard.
    case tilt
}

/// Une mesure des yeux, lissée, dans le repère de l'écran centré sur l'objectif de la caméra avant.
struct TrackingSample {
    var eyes: EyeGeometry
    /// La vitesse du milieu des yeux, en mètres par seconde : elle sert à anticiper.
    var velocity: SIMD3<Float>
    /// L'écart du milieu des yeux au point neutre « bien en face », vers la droite et vers le haut.
    var offset: SIMD2<Float>
    /// Faux quand on n'a que l'inclinaison de l'appareil : la distance n'est pas connue.
    var hasDistance: Bool
    var source: EyeSource
    /// De 0 à 1.
    var confidence: Float
    /// L'instant de la prise de vue, sur l'horloge de l'appareil.
    var timestamp: TimeInterval
    /// La tête : piqué, lacet, roulis, en radians. `nil` si la source ne les donne pas.
    var angles: SIMD3<Float>?
    var faces: Int
    var lowLight: Bool
    /// L'écart des yeux tel que la source l'a donné, avant toute correction.
    var rawInterocular: Float
}

struct EyePositionEstimator {
    var converter = CoordinateConverter()
    var filter = HeadPoseFilter()
    /// L'écart des yeux du spectateur, réglable : il remplace un écart mesuré invraisemblable.
    var calibratedInterocular: Float = 0.063

    /// Un écart des yeux d'adulte ou d'enfant : en dehors, la mesure est fausse.
    static let plausible: ClosedRange<Float> = 0.045...0.08

    private var neutral: SIMD2<Float>?
    private var gathered = SIMD2<Float>(0, 0)
    private var count = 0
    private var lastStamp: TimeInterval = 0
    /// Le milieu des yeux de la dernière mesure retenue, avant lissage.
    private var anchor: SIMD3<Float>?
    /// Les mesures qui viennent de s'écarter d'un bond de `anchor`, en attente de confirmation.
    private var jumps: [SIMD3<Float>] = []

    /// D'une image à la suivante (moins d'un quart de seconde), une tête ne se déplace pas de 14 cm : un tel bond
    /// vient d'un autre visage pris un instant pour le bon, ou d'un repère mal placé. Il n'est cru que s'il se
    /// confirme sur `confirmations` images de suite au même endroit ; alors la tête est vraiment là, et le filtre
    /// repart de cette position au lieu de glisser lentement depuis l'ancienne.
    static let jump: Float = 0.14
    static let confirmations = 3

    var neutralReady: Bool { neutral != nil }

    /// La position actuelle de la tête redevient « bien en face ».
    mutating func recenter() {
        neutral = nil
        gathered = SIMD2<Float>(0, 0)
        count = 0
        filter.reset()
        anchor = nil
        jumps.removeAll()
    }

    /// Le visage a disparu : le filtre repartira de la prochaine mesure, sans traîner l'ancienne.
    mutating func drop() {
        filter.reset()
        anchor = nil
        jumps.removeAll()
    }

    /// À la dernière mesure, l'œil que la source nommait « gauche » était-il à droite de l'écran ?
    private(set) var swapped = false

    /// Les yeux d'après un visage vu par une source. `nil` : la mesure est hors de toute vraisemblance.
    mutating func estimate(_ face: FaceObservation) -> TrackingSample? {
        let aligned = converter.align(face)
        swapped = aligned.swapped
        let center = (aligned.left + aligned.right) * 0.5
        guard center.x.isFinite, center.y.isFinite, center.z > 0.1, center.z < 1.5 else { return nil }
        if let previous = anchor, face.timestamp - lastStamp < 0.25, simd_distance(center, previous) > Self.jump {
            if let first = jumps.first, simd_distance(center, first) > Self.jump { jumps.removeAll() }
            jumps.append(center)
            // Un bond isolé est écarté : la vue reste où elle était.
            if jumps.count < Self.confirmations { return nil }
            filter.reset()
        }
        jumps.removeAll()
        anchor = center
        var half = (aligned.right - aligned.left) * 0.5
        let raw = simd_length(half) * 2
        var source: EyeSource = face.upright ? .simulated : (face.measuredDepth ? .measured : .estimated)
        if !EyePositionEstimator.plausible.contains(raw) {
            // L'écart mesuré n'est pas croyable : on garde la direction qui va d'un œil à l'autre et on prend
            // l'écart réglé. Ce n'est plus une mesure, et la source le dit.
            let length = simd_length(half)
            half = length > 0.0001 ? half / length * (calibratedInterocular / 2) : SIMD3<Float>(calibratedInterocular / 2, 0, 0)
            if source == .measured { source = .estimated }
        }

        let dt = Float(min(0.1, max(0.004, face.timestamp - lastStamp)))
        lastStamp = face.timestamp
        let smooth = filter.step(center: center, half: half, dt: dt)
        let eyes = EyeGeometry(center: smooth.center, half: smooth.half)

        // Le point neutre : la moyenne des dix premières mesures. Tant qu'il n'est pas connu, l'écart est nul.
        var offset = SIMD2<Float>(0, 0)
        if let zero = neutral {
            offset = SIMD2<Float>(smooth.center.x - zero.x, smooth.center.y - zero.y)
        } else {
            gathered += SIMD2<Float>(smooth.center.x, smooth.center.y)
            count += 1
            if count >= 10 { neutral = gathered / Float(count) }
        }

        var angles: SIMD3<Float>?
        if let f = aligned.forward, simd_length(f) > 0.0001 {
            let n = simd_normalize(f)
            angles = SIMD3<Float>(asin(max(-1, min(1, n.y))), atan2(n.x, n.z), atan2(smooth.half.y, smooth.half.x))
        }
        return TrackingSample(eyes: eyes, velocity: smooth.velocity, offset: offset, hasDistance: true, source: source,
                              confidence: face.confidence, timestamp: face.timestamp, angles: angles,
                              faces: face.faces, lowLight: face.lowLight, rawInterocular: raw)
    }

    /// Sans caméra : l'inclinaison de l'appareil déplace un regard supposé, sans distance connue.
    func tilted(_ shift: SIMD2<Float>, at stamp: TimeInterval) -> TrackingSample {
        let eyes = EyeGeometry(center: SIMD3<Float>(shift.x, shift.y, 0), half: SIMD3<Float>(calibratedInterocular / 2, 0, 0))
        return TrackingSample(eyes: eyes, velocity: SIMD3<Float>(0, 0, 0), offset: shift, hasDistance: false, source: .tilt,
                              confidence: 0.3, timestamp: stamp, angles: nil, faces: 0, lowLight: false,
                              rawInterocular: calibratedInterocular)
    }
}

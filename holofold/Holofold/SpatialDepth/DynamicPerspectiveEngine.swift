import Foundation
import simd

// MARK: - La perspective dynamique
//
// L'écran est une fenêtre ouverte sur une scène qui ne bouge pas. Quand la tête du spectateur se déplace, c'est le
// point de vue qui change, pas les objets : on dessine à chaque image ce qu'on verrait de cet endroit à travers la
// vitre. C'est un effet pour UN point de vue : sur un écran ordinaire, les deux yeux reçoivent la même image.
// Ce n'est donc pas de la stéréoscopie, et on ne le présente pas comme telle.

/// D'où l'on regarde quand le point de vue est fixé à la main (pour filmer) : un tour autour de l'objet, en radians,
/// une hauteur, et une distance en mètres.
struct Viewpoint: Equatable {
    var turn: Float = 0
    var rise: Float = 0.8
    var distance: Float = 0.42
}

struct PerspectiveSettings: Equatable {
    /// Faux : la vue ne suit plus la tête, elle reste au point de vue par défaut.
    var enabled = true
    /// 1 : la perspective suit la tête exactement. Moins : effet plus doux. Plus : effet exagéré.
    var sensitivity: Float = 1
    /// Correction de la hauteur du regard dans le coin, en degrés.
    var tiltTrim: Float = 0
    /// Sur l'iPhone Duo plié : la caméra avant est-elle sur la moitié relevée ?
    var cameraOnWall = false
    /// L'œil qui porte la vue unique : 0 le milieu des deux, 1 le gauche, 2 le droit.
    var dominant = 0
    /// Vrai : on se fie à la position nominale de l'objectif. Faux (par défaut) : la position de la tête au premier
    /// regard, ou au dernier « Recentrer », est prise pour « bien en face ».
    var anchored = false
    /// L'écart des yeux quand on ne le mesure pas.
    var interocular: Float = 0.063
    /// La distance des yeux à l'écran quand on ne la mesure pas.
    var viewDistance: Float = 0.4
    /// Où est l'objectif par rapport au centre de l'écran (position nominale).
    var mount = SIMD2<Float>(0, 0)
    /// Appareil à moitié plié : l'objectif est sur l'autre moitié que celle qui montre la scène.
    var relay: CameraRelay?
}

/// Les yeux du spectateur dans le monde de la scène, pour l'image en cours.
struct PerspectiveResult {
    var eyes: EyeGeometry
    /// L'œil de la vue unique (mode Perspective dynamique).
    var mono: SIMD3<Float>
    /// Vrai si la vue suit un visage (ou l'inclinaison) ; faux au point de vue par défaut ou fixé à la main.
    var tracked: Bool
    var source: EyeSource?
    /// De combien on a anticipé le mouvement, en secondes.
    var lead: Float
}

struct DynamicPerspectiveEngine {
    private var center: SIMD3<Float>?
    private var half: SIMD3<Float>?

    mutating func reset() {
        center = nil
        half = nil
    }

    /// Une direction : `turn` radians autour de la verticale (0 : droit devant), `rise` radians au-dessus de l'horizon.
    static func direction(turn: Float, rise: Float) -> SIMD3<Float> {
        SIMD3<Float>(sin(turn) * cos(rise), sin(rise), cos(turn) * cos(rise))
    }

    /// De combien anticiper, en secondes. L'image de la caméra a déjà quelques centièmes de seconde quand on s'en
    /// sert, et l'écran en mettra encore un à s'allumer : on place l'œil là où il sera à ce moment-là.
    /// Une mesure trop vieille n'est pas prolongée : la tête a pu s'arrêter.
    static func lead(age: TimeInterval) -> Float {
        if age > 0, age < 0.25 { return Float(min(0.06, max(0.02, age + 0.012))) }
        return age <= 0 ? 0.03 : 0
    }

    /// Dans le coin : à quelle vitesse la vue rejoint la tête (l'inverse d'un temps, en 1/s), et jusqu'où le
    /// spectateur peut tourner autour de l'objet, en radians de chaque côté.
    static let cornerPace: Float = 12
    static let cornerTurn: Float = 0.9

    /// L'œil d'un spectateur qui n'a pas de visage mesuré : deux yeux à l'horizontale, face à ce qu'il regarde.
    static func synthetic(center: SIMD3<Float>, lookAt: SIMD3<Float>, interocular: Float) -> SIMD3<Float> {
        let across = simd_cross(SIMD3<Float>(0, 1, 0), center - lookAt)
        let length = simd_length(across)
        return (length > 0.0001 ? across / length : SIMD3<Float>(1, 0, 0)) * (interocular / 2)
    }

    /// Les yeux pour l'image qui commence.
    /// - `pivot` : le point autour duquel on regarde l'objet, dans le monde.
    /// - `now` : l'heure de l'appareil, pour savoir de quand date la mesure ; `dt` : le temps écoulé depuis l'image précédente.
    /// - `calm` : les écrans viennent de changer ; la vue rejoint sa cible en douceur, sans saut.
    mutating func step(layout: Layout, lift: Float, pivot: SIMD3<Float>, settings: PerspectiveSettings,
                       viewpoint: Viewpoint?, sample: TrackingSample?, now: TimeInterval, dt: Float,
                       calm: Bool = false) -> PerspectiveResult {
        let live = settings.enabled && viewpoint == nil ? sample : nil
        // Dans le coin, on n'anticipe rien : une avance calculée sur une mesure qui tremble fait trembler la vue.
        var lead: Float = 0
        if !layout.corner, let live, live.source != .tilt { lead = DynamicPerspectiveEngine.lead(age: now - live.timestamp) }
        let goal = target(layout: layout, lift: lift, pivot: pivot, settings: settings, viewpoint: viewpoint, sample: live, lead: lead)

        // 1. Le milieu des yeux rejoint sa cible plus ou moins vite : le capteur 3D donne 60 mesures par seconde,
        // la caméra ordinaire 30, et il faut rester fluide entre deux mesures. Dans le coin, la vue suit la tête
        // comme une caméra tenue par un bras souple : elle arrive sans à-coup, un dixième de seconde après.
        var speed: Float
        if viewpoint != nil {
            speed = 12
        } else if let live {
            let sharp = live.source == .measured || live.source == .simulated
            if layout.corner {
                speed = DynamicPerspectiveEngine.cornerPace * (sharp ? 1 : 0.75)
            } else {
                speed = sharp ? 45 : 28
            }
        } else {
            speed = 1.6
        }
        if calm { speed = min(speed, 6) }
        var here = center ?? goal.center
        here += (goal.center - here) * (1 - exp(-dt * speed))

        // 2. Garde-fou : l'œil reste devant les écrans.
        if layout.corner {
            let rig = Rig.corner(width: layout.width, floorDepth: layout.floorDepth, wallHeight: layout.wallHeight, lift: lift)
            here.y = max(here.y, 0.05)
            let behind = 0.05 - rig.wall.distance(to: here)
            if behind > 0 { here += rig.wall.normal * behind }
        } else {
            here.z = max(here.z, 0.12)
        }
        center = here

        // 3. Le demi-écart des yeux : mesuré s'il y a un visage, sinon deux yeux à l'horizontale.
        let lookAt = layout.corner ? pivot : SIMD3<Float>(0, layout.wallHeight / 2, 0)
        let wanted = goal.half ?? DynamicPerspectiveEngine.synthetic(center: here, lookAt: lookAt, interocular: settings.interocular)
        var across = half ?? wanted
        across += (wanted - across) * (1 - exp(-dt * 10))
        half = across

        let eyes = EyeGeometry(center: here, half: across)
        var mono = here
        if goal.half != nil {
            if settings.dominant == 1 { mono = eyes.left }
            if settings.dominant == 2 { mono = eyes.right }
        }
        return PerspectiveResult(eyes: eyes, mono: mono, tracked: live != nil, source: live?.source, lead: lead)
    }

    /// Où le milieu des yeux devrait être, dans le monde, et le demi-écart mesuré s'il y en a un.
    private func target(layout: Layout, lift: Float, pivot: SIMD3<Float>, settings: PerspectiveSettings,
                        viewpoint: Viewpoint?, sample: TrackingSample?, lead: Float) -> (center: SIMD3<Float>, half: SIMD3<Float>?) {
        let gain = settings.sensitivity
        // L'avance : position + vitesse × retard, bornée à deux centimètres. Tête immobile, on n'anticipe rien.
        var ahead = SIMD2<Float>(0, 0)
        if let s = sample, lead > 0 {
            ahead = SIMD2<Float>(max(-0.02, min(0.02, HeadPoseFilter.eased(s.velocity.x) * lead)),
                                 max(-0.02, min(0.02, HeadPoseFilter.eased(s.velocity.y) * lead)))
        }

        if !layout.corner {
            // Une vitre seule : le zéro du suivi est « bien en face du milieu de l'écran ».
            let middle = SIMD3<Float>(0, layout.wallHeight / 2, 0)
            if let v = viewpoint {
                return (middle + DynamicPerspectiveEngine.direction(turn: v.turn, rise: v.rise) * v.distance, nil)
            }
            guard let s = sample else { return (middle + SIMD3<Float>(0, 0, settings.viewDistance), nil) }
            guard s.hasDistance else {
                return (middle + SIMD3<Float>(s.offset.x * gain, s.offset.y * gain, settings.viewDistance), nil)
            }
            if let relay = settings.relay {
                // L'objectif est sur l'autre moitié, repliée vers le spectateur. Le long du pli, la mesure se lit
                // telle quelle ; en travers, elle tourne autour du pli avec cette moitié.
                let pose = FoldGeometryEngine.pose(relay, stage: SIMD2<Float>(layout.width, layout.wallHeight))
                var seen: SIMD3<Float>
                switch relay.edge {
                case .bottom:
                    seen = pose.point(SIMD3<Float>(0, s.eyes.center.y + ahead.y, s.eyes.center.z))
                    seen.x = (settings.anchored ? s.eyes.center.x : s.offset.x) + ahead.x
                case .left, .right:
                    seen = pose.point(SIMD3<Float>(s.eyes.center.x + ahead.x, 0, s.eyes.center.z))
                    seen.y = (settings.anchored ? s.eyes.center.y : s.offset.y) + ahead.y
                }
                // La sensibilité joue autour de la place de repos, bien en face.
                let rest = SIMD3<Float>(0, 0, settings.viewDistance)
                var arm = rest + (seen - rest) * SIMD3<Float>(gain, gain, 1)
                arm.z = max(0.15, min(1.2, arm.z))
                return (middle + arm, pose.vector(s.eyes.half))
            }
            // Du repère de l'écran centré sur l'objectif au monde : l'objectif est soit là où la calibration d'un
            // toucher l'a placé (le point neutre), soit à sa position nominale sur l'appareil.
            let seen = SIMD2<Float>(s.eyes.center.x, s.eyes.center.y)
            let lateral = (settings.anchored ? settings.mount + seen : s.offset) + ahead
            let distance = max(0.15, min(1.2, s.eyes.center.z))
            return (middle + SIMD3<Float>(lateral.x * gain, lateral.y * gain, distance), s.eyes.half)
        }

        // Le coin de l'iPhone Duo : on regarde l'objet d'en haut et de devant.
        let trim = settings.tiltTrim * Float.pi / 180
        let usual = pivot + DynamicPerspectiveEngine.direction(turn: 0, rise: 0.87 + trim) * 0.42
        if let v = viewpoint {
            return (pivot + DynamicPerspectiveEngine.direction(turn: v.turn, rise: v.rise) * v.distance, nil)
        }
        guard let s = sample, s.hasDistance else { return (usual, nil) }
        let pose = CameraPose.corner(layout: layout, lift: lift, onWall: settings.cameraOnWall)
        var seen = pose.point(SIMD3<Float>(0, s.eyes.center.y + ahead.y, s.eyes.center.z))
        seen.x = (settings.anchored ? settings.mount.x + s.eyes.center.x : s.offset.x) + ahead.x
        // Le réglage « hauteur du regard » fait tourner cette mesure autour de l'objet.
        func tilted(_ v: SIMD3<Float>) -> SIMD3<Float> {
            SIMD3<Float>(v.x, v.y * cos(trim) + v.z * sin(trim), -v.y * sin(trim) + v.z * cos(trim))
        }
        var arm = tilted(seen - pivot)
        arm = (usual - pivot) + (arm - (usual - pivot)) * gain
        // Garde-fou : l'œil reste dans une zone plausible, devant et au-dessus de l'objet.
        let length = max(0.18, min(1.2, simd_length(arm)))
        let rise = max(0.2, min(1.48, asin(max(-1, min(1, arm.y / max(0.0001, simd_length(arm)))))))
        // Un œil mesuré à l'aplomb de l'objet, ou derrière lui, n'a pas de direction horizontale fiable : le
        // moindre écart de côté l'enverrait d'un bord à l'autre. On lui garde une part « vers l'avant ».
        let forward = max(arm.z, simd_length(arm) * 0.2)
        let widest = DynamicPerspectiveEngine.cornerTurn
        let turn = max(-widest, min(widest, atan2(arm.x, max(0.0001, forward))))
        return (pivot + DynamicPerspectiveEngine.direction(turn: turn, rise: rise) * length, tilted(pose.vector(s.eyes.half)))
    }
}

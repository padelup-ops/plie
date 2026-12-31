import Foundation

// Le corps de Sisyphe : une quinzaine de points (hanche, épaule, tête, coudes, mains, genoux, chevilles, orteils).
// Chaque attitude donne ces points ; passer de l'une à l'autre, c'est glisser d'un jeu de points au suivant.
// Unité : la taille de Sisyphe debout (1 = des pieds au sommet du crâne). Origine : le sol, sous ses hanches.
// x vers le sommet, y vers le haut.

struct Figure {
    static let height = 0.21           // sa taille, en petits côtés d'écran
    static let thigh = 0.235
    static let shin = 0.225
    static let torso = 0.31
    static let upperArm = 0.17
    static let foreArm = 0.165
    static let headRadius = 0.118

    var hip = Vec(0, 0.46)
    var chest = Vec(0, 0.77)
    var head = Vec(0, 0.9)
    var face = 0.0                     // direction du regard (0 = vers le sommet, positif = vers le haut)
    var elbowA = Vec.zero, handA = Vec.zero     // bras du côté du spectateur
    var elbowB = Vec.zero, handB = Vec.zero     // bras de l'autre côté
    var kneeA = Vec.zero, ankleA = Vec.zero, toeA = Vec.zero
    var kneeB = Vec.zero, ankleB = Vec.zero, toeB = Vec.zero
    /// 0 : visage calme ; 1 : il force ; 2 : sonné ; 3 : furieux ; 4 : ravi.
    var mood = 0
    /// Bouche ouverte, de 0 à 1.
    var shout = 0.0

    /// L'articulation entre deux os (genou, coude), et le bout du membre s'il ne peut pas atteindre sa cible.
    static func bend(_ from: Vec, _ to: Vec, _ l1: Double, _ l2: Double, side: Double) -> (joint: Vec, end: Vec) {
        let d = to - from
        let dist = clamp(d.length, abs(l1 - l2) + 1e-4, l1 + l2 - 1e-4)
        let u = d.unit
        let along = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        let off = max(0, l1 * l1 - along * along).squareRoot()
        return (from + u * along + u.normal * (off * side), from + u * dist)
    }

    private mutating func leg(near: Bool, ankle: Vec, pitch: Double) {
        let r = Figure.bend(hip, ankle, Figure.thigh, Figure.shin, side: 1)
        let toe = r.end + Vec(0.125, -0.03).rotated(pitch)
        if near {
            kneeA = r.joint
            ankleA = r.end
            toeA = toe
        } else {
            kneeB = r.joint
            ankleB = r.end
            toeB = toe
        }
    }

    private mutating func arm(near: Bool, hand: Vec, side: Double = -1) {
        let r = Figure.bend(chest, hand, Figure.upperArm, Figure.foreArm, side: side)
        if near {
            elbowA = r.joint
            handA = r.end
        } else {
            elbowB = r.joint
            handB = r.end
        }
    }

    private mutating func spine(hip: Vec, lean: Double, nod: Double) {
        self.hip = hip
        chest = hip + Vec(sin(lean), cos(lean)) * Figure.torso
        head = chest + Vec(sin(lean * 0.6 + nod), cos(lean * 0.6 + nod)) * 0.135
        face = -lean * 0.35 - nod
    }

    /// Où se pose un pied pendant la marche. `phase` de 0 à 1 : 60 % au sol (il recule sous le corps), 40 % en l'air.
    private static func foot(_ phase: Double, center: Double, half: Double, lift: Double) -> (pos: Vec, pitch: Double) {
        let p = phase - floor(phase)
        if p < 0.6 {
            let t = p / 0.6
            return (Vec(center + half - 2 * half * t, 0.035), t > 0.8 ? -(t - 0.8) * 2.2 : 0)
        }
        let t = (p - 0.6) / 0.4
        return (Vec(center - half + 2 * half * smoothstep(t), 0.035 + lift * sin(Double.pi * t)), -0.45 * sin(Double.pi * t))
    }

    // MARK: Les attitudes

    /// Il pousse le rocher. `effort` de 0 (facile) à 1 (il n'en peut plus).
    static func pushing(gait: Double, effort: Double, time: Double, boulder: Vec) -> Figure {
        var f = Figure()
        let shake = effort > 0.5 ? (effort - 0.5) * 0.016 * sin(time * 47) : 0
        let lean = (40 + 16 * effort) * Double.pi / 180
        f.spine(hip: Vec(shake, 0.385 - 0.05 * effort + 0.012 * sin(gait * 4 * Double.pi)), lean: lean, nod: -0.25)
        let a = foot(gait, center: -0.1 - 0.04 * effort, half: 0.2, lift: 0.07)
        let b = foot(gait + 0.5, center: -0.1 - 0.04 * effort, half: 0.2, lift: 0.07)
        f.leg(near: true, ankle: a.pos, pitch: a.pitch)
        f.leg(near: false, ankle: b.pos, pitch: b.pitch)
        // Les mains à plat sur le rocher, l'une au-dessus de l'autre.
        let r = World.radius / Figure.height
        f.arm(near: true, hand: boulder + Vec.polar(176 * Double.pi / 180, r + 0.014))
        f.arm(near: false, hand: boulder + Vec.polar(158 * Double.pi / 180, r + 0.014))
        f.mood = effort > 0.45 ? 1 : 0
        f.shout = clamp((effort - 0.45) * 2, 0, 1)
        return f
    }

    /// Il marche vers le rocher.
    static func walking(gait: Double) -> Figure {
        var f = Figure()
        let swing = sin(gait * 2 * Double.pi)
        f.spine(hip: Vec(0, 0.45 + 0.012 * cos(gait * 4 * Double.pi)), lean: 0.12, nod: 0.05)
        let a = foot(gait, center: 0.02, half: 0.17, lift: 0.06)
        let b = foot(gait + 0.5, center: 0.02, half: 0.17, lift: 0.06)
        f.leg(near: true, ankle: a.pos, pitch: a.pitch)
        f.leg(near: false, ankle: b.pos, pitch: b.pitch)
        f.arm(near: true, hand: f.chest + Vec(-0.13 * swing + 0.04, -0.3))
        f.arm(near: false, hand: f.chest + Vec(0.13 * swing + 0.04, -0.3))
        return f
    }

    /// Il attend au pied de la pente, les poings sur les hanches, et tape du pied.
    static func waiting(time: Double) -> Figure {
        var f = Figure()
        f.spine(hip: Vec(0, 0.455), lean: -0.06, nod: -0.12)
        let tap = max(0, sin(time * 11))
        f.leg(near: true, ankle: Vec(0.1, 0.035), pitch: 0.5 * tap)
        f.leg(near: false, ankle: Vec(-0.07, 0.035), pitch: 0)
        f.arm(near: true, hand: f.hip + Vec(0.03, 0.05))
        f.arm(near: false, hand: f.hip + Vec(-0.02, 0.06))
        f.face = 0.35
        f.mood = 3
        return f
    }

    /// Il dévale, roulé en boule, bras et jambes battant l'air.
    static func tumbling(spin: Double, time: Double, speed: Double) -> Figure {
        var f = Figure()
        let flail = sin(time * 13)
        f.hip = Vec(-0.02, -0.12)
        f.chest = Vec(0.05, 0.17)
        f.head = Vec(0.17, 0.25)
        f.face = -0.7
        f.kneeA = Vec(0.2, 0.0 + 0.04 * flail)
        f.ankleA = Vec(0.13 + 0.05 * flail, -0.22)
        f.toeA = f.ankleA + Vec(0.11, -0.05)
        f.kneeB = Vec(0.15, -0.14 - 0.04 * flail)
        f.ankleB = Vec(0.3 - 0.05 * flail, -0.28)
        f.toeB = f.ankleB + Vec(0.11, 0.04)
        f.elbowA = f.chest + Vec(-0.13, 0.1 + 0.03 * flail)
        f.handA = f.elbowA + Vec(-0.1 - 0.04 * flail, 0.13)
        f.elbowB = f.chest + Vec(0.14, -0.08)
        f.handB = f.elbowB + Vec(0.13, 0.08 * flail)
        // Tout le corps tourne autour de son milieu, qui rebondit un peu.
        let hop = 0.36 + 0.09 * abs(sin(spin * 0.5)) * min(1, abs(speed) / 0.5)
        f.turn(spin, around: .zero, then: Vec(0, hop))
        f.mood = 1
        f.shout = 1
        return f
    }

    /// Sonné, sur le dos, les pieds en l'air contre le rocher.
    static func dazed(time: Double) -> Figure {
        var f = Figure()
        let twitch = sin(time * 6)
        f.hip = Vec(0.0, 0.09)
        f.chest = Vec(-0.3, 0.1)
        f.head = Vec(-0.44, 0.13)
        f.face = Double.pi / 2 + 0.2
        f.kneeA = f.hip + Vec(0.12, 0.2)
        f.ankleA = f.kneeA + Vec(0.1 + 0.02 * twitch, 0.19)
        f.toeA = f.ankleA + Vec(0.06, 0.1)
        f.kneeB = f.hip + Vec(0.2, 0.13)
        f.ankleB = f.kneeB + Vec(0.16, 0.14 - 0.02 * twitch)
        f.toeB = f.ankleB + Vec(0.07, 0.09)
        f.elbowA = f.chest + Vec(-0.02, 0.15)
        f.handA = f.elbowA + Vec(-0.14, 0.07 + 0.02 * twitch)
        f.elbowB = f.chest + Vec(0.1, 0.12)
        f.handB = f.elbowB + Vec(0.12, -0.08)
        f.mood = 2
        return f
    }

    /// Au sommet : les bras au ciel, il saute de joie.
    static func cheering(time: Double) -> Figure {
        var f = Figure()
        let jump = 0.1 * abs(sin(time * 7))
        f.spine(hip: Vec(0, 0.46 + jump), lean: -0.05, nod: -0.2)
        f.leg(near: true, ankle: Vec(0.08, 0.035 + jump * 0.9), pitch: -0.3 * (jump / 0.1))
        f.leg(near: false, ankle: Vec(-0.07, 0.035 + jump * 0.9), pitch: -0.3 * (jump / 0.1))
        f.arm(near: true, hand: f.chest + Vec(0.14, 0.3), side: 1)
        f.arm(near: false, hand: f.chest + Vec(-0.12, 0.3), side: -1)
        f.face = 0.5
        f.mood = 4
        f.shout = 1
        return f
    }

    // MARK: Passer d'une attitude à l'autre

    private mutating func turn(_ angle: Double, around c: Vec, then shift: Vec) {
        func m(_ p: Vec) -> Vec { (p - c).rotated(angle) + c + shift }
        hip = m(hip)
        chest = m(chest)
        head = m(head)
        elbowA = m(elbowA)
        handA = m(handA)
        elbowB = m(elbowB)
        handB = m(handB)
        kneeA = m(kneeA)
        ankleA = m(ankleA)
        toeA = m(toeA)
        kneeB = m(kneeB)
        ankleB = m(ankleB)
        toeB = m(toeB)
        face += angle
    }

    func blended(_ o: Figure, _ t: Double) -> Figure {
        var f = o
        f.hip = hip.lerp(o.hip, t)
        f.chest = chest.lerp(o.chest, t)
        f.head = head.lerp(o.head, t)
        // L'angle du visage prend le chemin le plus court.
        var d = (o.face - face).truncatingRemainder(dividingBy: 2 * Double.pi)
        if d > Double.pi { d -= 2 * Double.pi }
        if d < -Double.pi { d += 2 * Double.pi }
        f.face = face + d * t
        f.elbowA = elbowA.lerp(o.elbowA, t)
        f.handA = handA.lerp(o.handA, t)
        f.elbowB = elbowB.lerp(o.elbowB, t)
        f.handB = handB.lerp(o.handB, t)
        f.kneeA = kneeA.lerp(o.kneeA, t)
        f.ankleA = ankleA.lerp(o.ankleA, t)
        f.toeA = toeA.lerp(o.toeA, t)
        f.kneeB = kneeB.lerp(o.kneeB, t)
        f.ankleB = ankleB.lerp(o.ankleB, t)
        f.toeB = toeB.lerp(o.toeB, t)
        f.shout = shout + (o.shout - shout) * t
        return f
    }

    /// L'attitude que demande l'état du monde.
    static func wanted(_ w: World) -> Figure {
        let boulder = Vec((w.b - w.h) / Figure.height, World.radius / Figure.height)
        switch w.act {
        case .pushing:
            let steep = clamp(sin(w.slope(at: w.b)) / sin(w.holdAngle), 0, 1)
            return pushing(gait: w.gait, effort: 0.45 * steep, time: w.time, boulder: boulder)
        case .straining:
            return pushing(gait: w.gait, effort: clamp(0.6 + 0.4 * (1 - w.stamina), 0, 1), time: w.time, boulder: boulder)
        case .walking:
            return walking(gait: w.gait)
        case .waiting:
            return waiting(time: w.time)
        case .tumbling:
            return tumbling(spin: w.spin, time: w.time, speed: w.vb)
        case .dazed:
            return dazed(time: w.time)
        case .rising:
            return dazed(time: w.time).blended(walking(gait: w.gait), smoothstep(w.actTime / 0.45))
        case .cheering:
            return cheering(time: w.actTime)
        }
    }
}

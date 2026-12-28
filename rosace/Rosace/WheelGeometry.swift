import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// La géométrie de la rosace : deux anneaux de secteurs autour d'un moyeu. Tout est calculé ici (où dessiner,
// quel secteur est sous le doigt), sans interface : ce fichier se teste aussi sur Linux.

enum WheelAction: String, CaseIterable {
    case newEvent, newTodo, newMemo, scan, input, today
    case list, week, month, byTag, home, inbox, notes, deadlines, datePad, settings
}

enum WheelHit: Equatable {
    case outside, hub
    case inner(Int)
    case outer(Int)
}

struct WheelGeometry: Equatable {
    var center: CGPoint
    var scale: CGFloat = 1
    var outerCount: Int
    /// Bouton à gauche : la rosace est dessinée en miroir.
    var mirrored = false

    static let innerCount = 6
    /// L'anneau extérieur part d'un peu au-dessus de l'horizontale, côté bouton, et tourne par le haut.
    static let outerStart = 20.5
    static let outerSpan = 27.2

    var hub: CGFloat { 30 * scale }
    var r1: CGFloat { 35 * scale }
    var r2: CGFloat { 96 * scale }
    var r3: CGFloat { 100 * scale }
    var r4: CGFloat { 164 * scale }

    /// Où poser la rosace : dans le coin du bouton, tout entière à l'écran.
    static func place(in size: CGSize, bottomInset: CGFloat, mirrored: Bool, outerCount: Int) -> WheelGeometry {
        let scale = max(0.6, min(1, (size.width - 24) / 328, (size.height - 70) / 328))
        let radius = 164 * scale
        let x = mirrored ? radius + 19 : size.width - radius - 19
        let y = size.height - radius - max(10, bottomInset - 20)
        return WheelGeometry(center: CGPoint(x: x, y: y), scale: scale, outerCount: outerCount, mirrored: mirrored)
    }

    /// Angles en degrés, 0 à droite, 90 en haut. Le secteur 0 de l'anneau intérieur est en haut, les suivants
    /// tournent dans le sens des aiguilles d'une montre.
    func innerAngles(_ i: Int) -> (from: Double, to: Double) {
        let mid = 90 - Double(i) * 60
        return (mid - 30, mid + 30)
    }

    func outerAngles(_ j: Int) -> (from: Double, to: Double) {
        let from = WheelGeometry.outerStart + Double(j) * WheelGeometry.outerSpan
        return (from, from + WheelGeometry.outerSpan)
    }

    func point(radius: CGFloat, degrees: Double) -> CGPoint {
        let a = degrees * Double.pi / 180
        let dx = CGFloat(cos(a)) * radius * (mirrored ? -1 : 1)
        return CGPoint(x: center.x + dx, y: center.y - CGFloat(sin(a)) * radius)
    }

    func innerLabel(_ i: Int) -> CGPoint {
        let a = innerAngles(i)
        return point(radius: (r1 + r2) / 2 + 3 * scale, degrees: (a.from + a.to) / 2)
    }

    func outerLabel(_ j: Int) -> CGPoint {
        let a = outerAngles(j)
        return point(radius: (r3 + r4) / 2 + 1 * scale, degrees: (a.from + a.to) / 2)
    }

    /// Le contour d'un secteur d'anneau, avec un intervalle de largeur constante entre voisins.
    func sector(inner: CGFloat, outer: CGFloat, from: Double, to: Double, gap: CGFloat) -> [CGPoint] {
        let go = Double(gap / outer) * 180 / Double.pi
        let gi = Double(gap / inner) * 180 / Double.pi
        var points: [CGPoint] = []
        let steps = max(2, Int((to - from) / 3))
        for k in 0...steps {
            let a = (from + go) + (to - from - 2 * go) * Double(k) / Double(steps)
            points.append(point(radius: outer, degrees: a))
        }
        for k in 0...steps {
            let a = (to - gi) - (to - from - 2 * gi) * Double(k) / Double(steps)
            points.append(point(radius: inner, degrees: a))
        }
        return points
    }

    /// Ce qu'il y a sous le doigt. `loose` : au-delà du bord, la direction compte encore (geste glissé).
    func hit(_ p: CGPoint, loose: Bool = false) -> WheelHit {
        var dx = Double(p.x - center.x)
        if mirrored { dx = -dx }
        let dy = Double(center.y - p.y)
        let r = CGFloat((dx * dx + dy * dy).squareRoot())
        if r < hub { return .hub }
        var degrees = atan2(dy, dx) * 180 / Double.pi
        if r <= (r2 + r3) / 2 {
            let i = Int(((90 - degrees) / 60).rounded())
            return .inner(((i % 6) + 6) % 6)
        }
        if r <= r4 + 4 || loose {
            if degrees < WheelGeometry.outerStart { degrees += 360 }
            let j = Int(((degrees - WheelGeometry.outerStart) / WheelGeometry.outerSpan).rounded(.down))
            return j >= 0 && j < outerCount ? .outer(j) : .outside
        }
        return .outside
    }
}

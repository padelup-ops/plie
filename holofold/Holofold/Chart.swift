import SceneKit
import UIKit
import simd

// MARK: - Les courbes en relief

/// Trois courbes de cours rangées l'une derrière l'autre, comme un graphique de marché vu en relief : chaque
/// courbe est un rideau de lumière, vert quand elle monte, rouge quand elle descend, avec un point brillant sur sa
/// dernière valeur. Les courbes se tracent de gauche à droite, tiennent, puis s'effacent et recommencent.
///
/// **Les cours sont inventés.** Ils sortent d'un tirage au sort fixé d'avance (`series`), les noms n'existent pas,
/// et l'app ne se connecte à aucun service : rien n'est lu en ligne, rien n'est envoyé. L'écran le dit sous l'objet
/// (« Données fictives »). L'idée d'une scène de marché vient du projet libre Ghostlight (Nyllon LLC, licence MIT),
/// qui sait lire des cours en ligne ; ici, seule la mise en scène est reprise, redessinée pour Fold Holo.
enum Chart {
    static let id = "chart"
    /// Le nombre de valeurs par courbe.
    static let count = 48
    /// Les noms des trois valeurs inventées, et la graine de leur tirage.
    static let names: [(name: String, seed: UInt32)] = [("ORBI", 11), ("NOVA", 23), ("HELIX", 5)]
    /// Le temps du tracé, de la tenue et de l'effacement, en secondes.
    static let draw: Float = 3
    static let hold: Float = 9
    static let fade: Float = 1

    /// Une courbe inventée : une marche au hasard qui part de 100, toujours la même pour une graine donnée.
    static func series(seed: UInt32, count: Int = Chart.count) -> [Float] {
        var state = seed &* 2_654_435_761 &+ 12345
        func next() -> Float {
            // Un générateur congruentiel : des nombres de 0 à 1, les mêmes à chaque lancement.
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state >> 8) / Float(1 << 24)
        }
        var value: Float = 100
        var drift: Float = (next() - 0.45) * 0.8
        var out: [Float] = []
        for _ in 0..<max(2, count) {
            out.append(value)
            drift = drift * 0.9 + (next() - 0.5) * 0.9
            value = max(20, value + drift + (next() - 0.5) * 2.4)
        }
        return out
    }

    /// La variation entre la première et la dernière valeur, en pour cent.
    static func change(_ values: [Float]) -> Float {
        guard let first = values.first, let last = values.last, first > 0 else { return 0 }
        return (last - first) / first * 100
    }

    /// Les valeurs ramenées entre 0 (la plus basse) et 1 (la plus haute). Une courbe plate reste au milieu.
    static func heights(_ values: [Float]) -> [Float] {
        guard let low = values.min(), let high = values.max(), high - low > 0.0001 else {
            return [Float](repeating: 0.5, count: values.count)
        }
        return values.map { ($0 - low) / (high - low) }
    }

    /// La part du graphique tracée à l'instant `t` (de 0 à 1) et son éclat (de 0 à 1) : tracé, tenue, effacement.
    static func phase(_ t: Float) -> (drawn: Float, light: Float) {
        let cycle = draw + hold + fade
        let at = t.isFinite ? max(0, t).truncatingRemainder(dividingBy: cycle) : 0
        if at < draw { return (at / draw, 1) }
        if at < draw + hold { return (1, 1) }
        return (1, max(0, 1 - (at - draw - hold) / fade))
    }

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x4DFFB4)
        e.silent = true
        let up = SIMD3<Float>(0.18, 1.0, 0.62), down = SIMD3<Float>(1.0, 0.24, 0.36)
        let left: Float = -0.36, right: Float = 0.36, low: Float = 0.16, high: Float = 0.9
        let rows: [Float] = [0.2, 0, -0.2]

        func lit(_ mesh: Tunnel.Mesh, add: Bool) -> SCNNode {
            let skin = SCNMaterial()
            skin.lightingModel = .constant
            skin.diffuse.contents = UIColor.white
            skin.isDoubleSided = true
            if add {
                skin.blendMode = .add
                skin.writesToDepthBuffer = false
            }
            let shape = mesh.geometry()
            shape.materials = [skin]
            let node = SCNNode(geometry: shape)
            node.castsShadow = false
            node.renderingOrder = add ? 5 : 4
            return node
        }

        // Le socle du graphique : une grille au sol et des graduations sur le fond.
        var grid = Tunnel.Mesh()
        let line = SIMD3<Float>(0.1, 0.3, 0.34), w: Float = 0.0025
        for i in 0...6 {
            let x = left + (right - left) * Float(i) / 6
            grid.quad(SIMD3<Float>(x - w, low - 0.04, -0.3), SIMD3<Float>(x + w, low - 0.04, -0.3),
                      SIMD3<Float>(x + w, low - 0.04, 0.3), SIMD3<Float>(x - w, low - 0.04, 0.3), line)
        }
        for z in [-0.3, -0.1, 0.1, 0.3] as [Float] {
            grid.quad(SIMD3<Float>(left, low - 0.04, z - w), SIMD3<Float>(right, low - 0.04, z - w),
                      SIMD3<Float>(right, low - 0.04, z + w), SIMD3<Float>(left, low - 0.04, z + w), line)
        }
        for i in 0...4 {
            let y = low + (high - low) * Float(i) / 4
            grid.quad(SIMD3<Float>(left, y - w, -0.3), SIMD3<Float>(right, y - w, -0.3),
                      SIMD3<Float>(right, y + w, -0.3), SIMD3<Float>(left, y + w, -0.3), line * 0.7)
        }
        e.node.addChildNode(lit(grid, add: false))

        // Les trois courbes. Chaque tronçon est une pièce à part : le tracé les montre l'une après l'autre.
        var pieces: [(node: SCNNode, at: Float)] = []
        var marks: [(node: SCNNode, points: [SIMD3<Float>])] = []
        var labels: [SCNNode] = []
        for (row, item) in names.enumerated() {
            let values = series(seed: item.seed)
            let levels = heights(values)
            let z = rows[row]
            var points: [SIMD3<Float>] = []
            for (i, level) in levels.enumerated() {
                let x = left + (right - left) * Float(i) / Float(levels.count - 1)
                points.append(SIMD3<Float>(x, low + (high - low) * level, z))
            }
            for i in 1..<points.count {
                let a = points[i - 1], b = points[i]
                let tint = b.y >= a.y ? up : down
                var curtain = Tunnel.Mesh()
                // Le rideau : clair sous la courbe, éteint au sol.
                curtain.quad(SIMD3<Float>(a.x, low - 0.04, z), SIMD3<Float>(b.x, low - 0.04, z), b, a,
                             [tint * 0.02, tint * 0.02, tint * 0.34, tint * 0.34])
                // Le trait : une bande épaisse au sommet du rideau.
                let t: Float = 0.007
                curtain.quad(a - SIMD3<Float>(0, t, 0), b - SIMD3<Float>(0, t, 0), b + SIMD3<Float>(0, t, 0), a + SIMD3<Float>(0, t, 0), tint)
                let node = lit(curtain, add: true)
                e.node.addChildNode(node)
                pieces.append((node, Float(i) / Float(points.count - 1)))
            }
            // Le point de la dernière valeur tracée.
            let rising = change(values) >= 0
            let dot = part(SCNSphere(radius: 0.016), Mat.glow(UIColor(hex: rising ? 0x4DFFB4 : 0xFF5A6E), power: 3), in: e.node)
            dot.castsShadow = false
            marks.append((dot, points))

            // Le nom inventé et sa variation, au bout de la courbe.
            let percent = change(values).formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))
            let text = SCNText(string: "\(item.name)  \(percent) %", extrusionDepth: 0.4)
            text.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .bold)
            text.flatness = 0.3
            let label = part(text, Mat.glow(UIColor(hex: rising ? 0x4DFFB4 : 0xFF5A6E), power: 1.6), in: e.node)
            let corner = label.boundingBox.min
            let scale: Float = 0.0042
            label.scale = SCNVector3(scale, scale, scale)
            // Calé à gauche, juste au-dessus du haut du graphique, dans le plan de sa courbe.
            label.simdPosition = SIMD3<Float>(left - corner.x * scale, high + 0.02 - corner.y * scale, z)
            label.castsShadow = false
            labels.append(label)
        }
        // Les trois étiquettes s'étagent pour ne pas se cacher : celle du fond est la plus haute.
        for (row, label) in labels.enumerated() { label.simdPosition.y += Float(row) * 0.012 }

        e.animate = { t in
            let now = Chart.phase(t)
            for piece in pieces {
                piece.node.isHidden = piece.at > now.drawn + 0.0001
                piece.node.opacity = CGFloat(now.light)
            }
            for mark in marks {
                // Le point suit le bout du tracé, d'une valeur à la suivante.
                let reach = now.drawn * Float(mark.points.count - 1)
                let i = min(mark.points.count - 2, max(0, Int(reach)))
                let k = min(1, max(0, reach - Float(i)))
                mark.node.simdPosition = mark.points[i] + (mark.points[i + 1] - mark.points[i]) * k
                mark.node.opacity = CGFloat(now.light * (0.75 + 0.25 * sin(t * 6)))
            }
            for label in labels { label.opacity = CGFloat(now.light * min(1, now.drawn * 4)) }
        }
        return e
    }
}

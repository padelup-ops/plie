import CoreGraphics
import Foundation

// MARK: - Les niveaux (Levels.json)

/// La forme de la poêle : un rond (k = "c") ou un rectangle arrondi (k = "r", demi-largeur w, demi-hauteur h).
/// Tout est exprimé dans le repère de la poêle : x et y vont de -1 à 1, y vers le bas de l'écran.
struct PanShape: Codable {
    let k: String
    let x: Double
    let y: Double
    let r: Double?
    let w: Double?
    let h: Double?
    let rad: Double?

    var halfWidth: Double { k == "c" ? (r ?? 1) : (w ?? 1) }
    var halfHeight: Double { k == "c" ? (r ?? 1) : (h ?? 1) }

    /// Distance signée au bord (négative à l'intérieur). Exacte pour ces deux formes.
    func distance(_ px: Double, _ py: Double) -> Double {
        if k == "c" { return hypot(px - x, py - y) - (r ?? 1) }
        let corner = rad ?? 0
        let qx = abs(px - x) - ((w ?? 1) - corner)
        let qy = abs(py - y) - ((h ?? 1) - corner)
        return hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - corner
    }
}

/// Un obstacle rond posé dans la poêle. Avec une orbite, il tourne autour du centre (en radians par seconde).
struct Bump: Codable {
    let x: Double
    let y: Double
    let r: Double
    let orbit: Double?
    let look: String?

    var moves: Bool { (orbit ?? 0) != 0 }

    func place(at t: Double) -> (x: Double, y: Double, vx: Double, vy: Double) {
        let w = orbit ?? 0
        if w == 0 { return (x, y, 0, 0) }
        let c = cos(w * t), s = sin(w * t)
        let bx = x * c - y * s, by = x * s + y * c
        return (bx, by, -w * by, w * bx)
    }
}

struct Level: Codable, Identifiable {
    let id: String
    let fr: String
    let en: String
    let tipFr: String
    let tipEn: String
    let rim: String
    let pan: String
    let shape: PanShape
    let bumps: [Bump]?
    /// Fond creux (positif : le beurre retombe au centre) ou bombé (négatif : il file vers les bords).
    let bowl: Double?
    /// Rainures horizontales : le beurre est freiné quand il les traverse.
    let ridges: Bool?
    /// Réchaud bancal : une pente permanente.
    let slope: [Double]?
    let start: [Double]
    /// Temps (en secondes) à battre pour trois étoiles, puis pour deux. Calculés par tools/sim.py.
    let gold: Double
    let silver: Double

    var name: String { T(fr, en) }
    var tip: String { T(tipFr, tipEn) }
    var obstacles: [Bump] { bumps ?? [] }

    func stars(for time: Double) -> Int { time <= gold ? 3 : (time <= silver ? 2 : 1) }
}

enum Levels {
    static let all: [Level] = {
        guard let url = Bundle.main.url(forResource: "Levels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Level].self, from: data) else { return [] }
        return list
    }()
}

// MARK: - La partie

/// Une bulle de beurre qui grésille.
struct Bubble {
    let x: Double
    let y: Double
    let size: Double
    let born: Double
}

/// La physique d'une poêle : le beurre glisse selon l'inclinaison, rebondit sur les bords et les obstacles,
/// et nappe les cases qu'il recouvre. Les constantes sont les mêmes que dans tools/sim.py, qui cale les étoiles.
final class Game {
    static let n = 128
    static let cell = 2.0 / Double(n)
    static let startRadius = 0.23
    static let melt = 0.42
    static let body = 0.70
    static let gravity = 3.2
    static let frictionDry = 1.9
    static let frictionWet = 1.1
    static let ridgeDrag = 3.5
    static let bounce = 0.35
    static let doneShare = 0.992
    static let step = 1.0 / 120

    let level: Level

    /// Les cases que le beurre peut napper, et celles qui sont dans la poêle.
    private(set) var mask: [Bool]
    private(set) var inside: [Bool]
    private(set) var coated: [Bool]
    private(set) var total = 0
    private(set) var done = 0

    private(set) var px: Double
    private(set) var py: Double
    private(set) var vx = 0.0
    private(set) var vy = 0.0
    private(set) var spin = 0.0

    /// Inclinaison lissée, de -1 à 1 sur chaque axe.
    private(set) var tiltX = 0.0
    private(set) var tiltY = 0.0

    /// Temps de jeu (le chrono) et horloge des animations.
    private(set) var time = 0.0
    private(set) var clock = 0.0
    private(set) var running = false
    private(set) var finished = false
    private(set) var finishedAt: Date?
    private(set) var bubbles: [Bubble] = []

    /// Le robot joue à la place du joueur (captures d'écran).
    var autopilot = false
    var onImpact: ((Double) -> Void)?
    var onFinish: ((Double) -> Void)?

    private var last: Date?
    private var pending = 0.0
    private var film: [UInt8]
    private var filmDirty = true
    private var filmCache: CGImage?
    private var dryDirty = true
    private var dryCache: CGImage?
    private var botTarget: (x: Double, y: Double) = (0, 0)
    private var botStep = 0
    private var botLastGain = 0.0
    private var botWander = 0.0

    init(level: Level) {
        self.level = level
        let n = Game.n
        px = level.start.first ?? 0
        py = level.start.count > 1 ? level.start[1] : 0
        mask = Array(repeating: false, count: n * n)
        inside = Array(repeating: false, count: n * n)
        coated = Array(repeating: false, count: n * n)
        film = Array(repeating: 0, count: n * n * 4)
        buildMask()
        botTarget = (px, py)
    }

    // MARK: Grille

    private static func center(_ index: Int) -> Double { (Double(index) + 0.5) * cell - 1 }
    private static func index(_ value: Double) -> Int { min(n - 1, max(0, Int((value + 1) / cell))) }

    /// Distance au bord de la poêle en comptant les obstacles immobiles.
    private func free(_ x: Double, _ y: Double) -> Double {
        var d = level.shape.distance(x, y)
        for b in level.obstacles where !b.moves {
            d = max(d, b.r - hypot(x - b.x, y - b.y))
        }
        return d
    }

    /// Les cases à napper : celles qu'un beurre presque fondu peut encore atteindre depuis le départ.
    /// Les recoins inaccessibles (entre deux obstacles collés) ne comptent pas.
    private func buildMask() {
        let n = Game.n, cell = Game.cell
        let smallest = Game.startRadius * (1 - Game.melt)
        var open = Array(repeating: false, count: n * n)
        for i in 0..<n {
            for j in 0..<n {
                let d = free(Game.center(j), Game.center(i))
                inside[i * n + j] = d < 0
                open[i * n + j] = d <= -(smallest * Game.body + 0.5 * cell)
            }
        }
        var seen = Array(repeating: false, count: n * n)
        var stack = [Game.index(py) * n + Game.index(px)]
        if open[stack[0]] { seen[stack[0]] = true } else { stack.removeAll() }
        while let q = stack.popLast() {
            let i = q / n, j = q % n
            if i + 1 < n, open[q + n], !seen[q + n] { seen[q + n] = true; stack.append(q + n) }
            if i > 0, open[q - n], !seen[q - n] { seen[q - n] = true; stack.append(q - n) }
            if j + 1 < n, open[q + 1], !seen[q + 1] { seen[q + 1] = true; stack.append(q + 1) }
            if j > 0, open[q - 1], !seen[q - 1] { seen[q - 1] = true; stack.append(q - 1) }
        }
        let reach = smallest - 0.5 * cell
        let k = Int((reach / cell).rounded(.up))
        var offsets: [(Int, Int)] = []
        for di in -k...k {
            for dj in -k...k where Double(di * di + dj * dj) * cell * cell <= reach * reach {
                offsets.append((di, dj))
            }
        }
        for i in 0..<n {
            for j in 0..<n where seen[i * n + j] {
                for (di, dj) in offsets {
                    let a = i + di, b = j + dj
                    if a >= 0, a < n, b >= 0, b < n { mask[a * n + b] = true }
                }
            }
        }
        total = 0
        for q in 0..<(n * n) {
            mask[q] = mask[q] && inside[q]
            if mask[q] { total += 1 }
        }
    }

    // MARK: État lu par l'affichage

    /// Part nappée, de 0 à 1 (1 = niveau terminé).
    var coverage: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(done) / (Game.doneShare * Double(total)))
    }

    /// Rayon de la flaque de beurre : il fond à mesure que la poêle se couvre.
    var radius: Double {
        let share = total > 0 ? Double(done) / Double(total) : 0
        return Game.startRadius * (1 - Game.melt * share)
    }

    var speed: Double { hypot(vx, vy) }

    /// Les dernières zones sèches sont montrées en couleur quand il n'en reste presque plus.
    var showsDry: Bool { !finished && total > 0 && Double(done) >= 0.88 * Double(total) }

    /// Le voile de beurre : une image dont l'opacité vaut 1 sur les cases nappées.
    var filmImage: CGImage? {
        if filmDirty || filmCache == nil {
            filmCache = Game.image(film)
            filmDirty = false
        }
        return filmCache
    }

    /// Les cases encore sèches (pour l'indice de fin de niveau).
    var dryImage: CGImage? {
        if dryDirty || dryCache == nil {
            let n = Game.n
            var pixels = Array(repeating: UInt8(0), count: n * n * 4)
            for q in 0..<(n * n) where mask[q] && !coated[q] {
                pixels[q * 4] = 255
                pixels[q * 4 + 1] = 255
                pixels[q * 4 + 2] = 255
                pixels[q * 4 + 3] = 255
            }
            dryCache = Game.image(pixels)
            dryDirty = false
        }
        return dryCache
    }

    private static func image(_ pixels: [UInt8]) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: Déroulement

    func start() {
        guard !running, !finished else { return }
        running = true
        last = nil
        pending = 0
    }

    /// Avance jusqu'à l'instant donné. `tilt` est l'inclinaison voulue par le joueur (-1 à 1 sur chaque axe).
    func advance(now: Date, tilt: (x: Double, y: Double)) {
        var dt = 0.0
        if let last { dt = min(0.05, max(0, now.timeIntervalSince(last))) }
        last = now
        clock += dt
        if !autopilot {
            let blend = 1 - exp(-dt / 0.05)
            tiltX += (tilt.x - tiltX) * blend
            tiltY += (tilt.y - tiltY) * blend
        }
        bubbles.removeAll { clock - $0.born > 0.7 }
        guard running, !finished else { return }
        pending += dt
        while pending >= Game.step, !finished {
            pending -= Game.step
            stepOnce()
        }
        if finished { finishedAt = now }
    }

    /// Joue d'un coup plusieurs secondes (captures d'écran). S'arrête si le niveau est terminé.
    func fastForward(seconds: Double) {
        start()
        var left = Int(seconds / Game.step)
        while left > 0, !finished {
            stepOnce()
            left -= 1
        }
        if finished { finishedAt = Date().addingTimeInterval(-3) }
    }

    private func stepOnce() {
        let h = Game.step
        let r = radius
        let rc = r * Game.body
        if autopilot { botSteer() }
        let bowl = level.bowl ?? 0
        let slopeX = level.slope?.first ?? 0
        let slopeY = (level.slope?.count ?? 0) > 1 ? level.slope![1] : 0
        vx += (Game.gravity * tiltX - bowl * px + slopeX) * h
        vy += (Game.gravity * tiltY - bowl * py + slopeY) * h
        let under = Game.index(py) * Game.n + Game.index(px)
        let friction = coated[under] ? Game.frictionWet : Game.frictionDry
        vx *= exp(-friction * h)
        vy *= exp(-friction * (level.ridges == true ? Game.ridgeDrag : 1) * h)
        px += vx * h
        py += vy * h

        var hit = 0.0
        for _ in 0..<3 {
            let d = level.shape.distance(px, py)
            if d > -rc {
                let e = 1e-3
                var gx = level.shape.distance(px + e, py) - level.shape.distance(px - e, py)
                var gy = level.shape.distance(px, py + e) - level.shape.distance(px, py - e)
                let g = hypot(gx, gy)
                if g > 0 { gx /= g; gy /= g }
                px -= gx * (d + rc)
                py -= gy * (d + rc)
                let vn = vx * gx + vy * gy
                if vn > 0 {
                    vx -= (1 + Game.bounce) * vn * gx
                    vy -= (1 + Game.bounce) * vn * gy
                    hit = max(hit, vn)
                }
            }
            for b in level.obstacles {
                let at = b.place(at: time)
                let dist = hypot(px - at.x, py - at.y)
                let over = b.r + rc - dist
                if over > 0 {
                    let nx = dist > 1e-6 ? (px - at.x) / dist : 0
                    let ny = dist > 1e-6 ? (py - at.y) / dist : 1
                    px += nx * over
                    py += ny * over
                    let vn = (vx - at.vx) * nx + (vy - at.vy) * ny
                    if vn < 0 {
                        vx -= (1 + Game.bounce) * vn * nx
                        vy -= (1 + Game.bounce) * vn * ny
                        hit = max(hit, -vn)
                    }
                }
            }
        }
        if hit > 0.25 { onImpact?(hit) }

        // Le nappage : toutes les cases sous la flaque.
        let n = Game.n, cell = Game.cell
        let i0 = max(0, Int((py - r + 1) / cell)), i1 = min(n - 1, Int((py + r + 1) / cell))
        let j0 = max(0, Int((px - r + 1) / cell)), j1 = min(n - 1, Int((px + r + 1) / cell))
        var gain = 0
        if i0 <= i1, j0 <= j1 {
            for i in i0...i1 {
                let dy = Game.center(i) - py
                for j in j0...j1 {
                    let q = i * n + j
                    if mask[q], !coated[q] {
                        let dx = Game.center(j) - px
                        if dx * dx + dy * dy <= r * r {
                            coat(q)
                            gain += 1
                        }
                    }
                }
            }
        }
        if gain > 0 {
            done += gain
            botLastGain = time
            filmDirty = true
            dryDirty = true
        }

        spin += vx * 0.9 * h
        let v = hypot(vx, vy)
        if v > 0.25, bubbles.count < 40, Double.random(in: 0..<1) < v * 0.09 {
            let a = Double.random(in: 0..<(2 * Double.pi)), d = Double.random(in: 0.4..<1.0) * r
            bubbles.append(Bubble(x: px + cos(a) * d, y: py + sin(a) * d, size: Double.random(in: 0.012..<0.03), born: clock))
        }

        time += h
        if Double(done) >= Game.doneShare * Double(total) {
            finished = true
            running = false
            // Les dernières miettes et les recoins : tout brille à l'arrivée.
            for q in 0..<(n * n) where inside[q] && !coated[q] { coat(q) }
            filmDirty = true
            onFinish?(time)
        }
    }

    private func coat(_ q: Int) {
        coated[q] = true
        film[q * 4] = 255
        film[q * 4 + 1] = 255
        film[q * 4 + 2] = 255
        film[q * 4 + 3] = 255
    }

    // MARK: Le robot

    /// Le même robot que tools/sim.py : il fonce vers la case sèche la plus proche de sa trajectoire.
    private func botSteer() {
        let n = Game.n
        if botStep % 6 == 0 {
            if time - botLastGain > 1.2, botWander <= 0 {
                botWander = 0.8
                let dry = (0..<(n * n)).filter { mask[$0] && !coated[$0] }
                if let q = dry.randomElement() { botTarget = (Game.center(q % n), Game.center(q / n)) }
            } else if botWander <= 0 {
                let fx = px + vx * 0.25, fy = py + vy * 0.25
                var best = Double.greatestFiniteMagnitude
                for q in 0..<(n * n) where mask[q] && !coated[q] {
                    let dx = Game.center(q % n) - fx, dy = Game.center(q / n) - fy
                    let d = dx * dx + dy * dy
                    if d < best { best = d; botTarget = (Game.center(q % n), Game.center(q / n)) }
                }
            }
        }
        botStep += 1
        botWander -= Game.step
        let bowl = level.bowl ?? 0
        let slopeX = level.slope?.first ?? 0
        let slopeY = (level.slope?.count ?? 0) > 1 ? level.slope![1] : 0
        let gain = 40.0, lead = 0.22
        var tx = ((botTarget.x - px) - lead * vx) * gain / Game.gravity + (bowl * px - slopeX) / Game.gravity
        var ty = ((botTarget.y - py) - lead * vy) * gain / Game.gravity + (bowl * py - slopeY) / Game.gravity
        let m = hypot(tx, ty)
        if m > 1 { tx /= m; ty /= m }
        tiltX = tx
        tiltY = ty
    }
}

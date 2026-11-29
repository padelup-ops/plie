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
    /// Par ingrédient : le temps (en secondes) à battre pour trois étoiles, puis pour deux. Calculés par tools/sim.py.
    let times: [String: [Double]]

    var name: String { T(fr, en) }
    var tip: String { T(tipFr, tipEn) }
    var obstacles: [Bump] { bumps ?? [] }

    func gold(_ ingredient: Ingredient) -> Double { times[ingredient.id]?.first ?? 30 }
    func silver(_ ingredient: Ingredient) -> Double { (times[ingredient.id]?.count ?? 0) > 1 ? times[ingredient.id]![1] : 50 }

    func stars(for time: Double, with ingredient: Ingredient) -> Int {
        time <= gold(ingredient) ? 3 : (time <= silver(ingredient) ? 2 : 1)
    }
}

enum Levels {
    /// Nombre de poêles jouables sans le Pass (au beurre).
    static let freeCount = 4

    static let all: [Level] = {
        guard let url = Bundle.main.url(forResource: "Levels", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Level].self, from: data) else { return [] }
        return list
    }()
}

// MARK: - Les ingrédients (Ingredients.json)

/// Ce qu'on fait fondre dans la poêle. Chaque ingrédient a sa physique : le miel est lent et collant,
/// l'huile file et rebondit, le chocolat fige dès qu'il s'arrête. tools/sim.py lit le même fichier.
struct Ingredient: Codable, Identifiable, Equatable {
    let id: String
    let fr: String
    let en: String
    let free: Bool
    let tipFr: String
    let tipEn: String
    /// Rayon de la flaque au départ, et part perdue quand tout est nappé.
    let radius: Double
    let melt: Double
    let gravity: Double
    let frictionDry: Double
    let frictionWet: Double
    let bounce: Double
    /// Fige après ce temps d'immobilité (en secondes) ; il faut alors au moins cette inclinaison pour repartir.
    let setAfter: Double?
    let breakTilt: Double?
    /// Couleur du voile fondu (rouge, vert, bleu de 0 à 255, opacité de 0 à 1).
    let film: [Double]
    let froth: Bool
    /// Rugosité du voile : plus c'est bas, plus ça brille.
    let gloss: Double
    /// Couleur et forme du morceau : "pat" (un pavé) ou "drop" (une goutte).
    let piece: String
    let shape: String

    var name: String { T(fr, en) }
    var tip: String { T(tipFr, tipEn) }
    var sets: Bool { (setAfter ?? 0) > 0 }
}

enum Ingredients {
    static let all: [Ingredient] = {
        guard let url = Bundle.main.url(forResource: "Ingredients", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Ingredient].self, from: data) else { return [] }
        return list
    }()

    /// Le beurre, toujours là (même si le fichier manquait).
    static let butter: Ingredient = all.first ?? Ingredient(
        id: "butter", fr: "Beurre", en: "Butter", free: true, tipFr: "", tipEn: "", radius: 0.23, melt: 0.42, gravity: 3.2,
        frictionDry: 1.9, frictionWet: 1.1, bounce: 0.35, setAfter: nil, breakTilt: nil, film: [240, 186, 50, 0.8],
        froth: true, gloss: 0.1, piece: "EDC24D", shape: "pat")

    static func named(_ id: String?) -> Ingredient { all.first { $0.id == id } ?? butter }
}

// MARK: - La partie

/// La physique d'une poêle : l'ingrédient glisse selon l'inclinaison, rebondit sur les bords et les obstacles,
/// et nappe les cases qu'il recouvre. C'est la même physique que dans tools/sim.py, qui cale les étoiles.
final class Game {
    static let n = 128
    static let cell = 2.0 / Double(n)
    static let body = 0.70
    static let ridgeDrag = 3.5
    static let doneShare = 0.992
    static let step = 1.0 / 120

    let level: Level
    let ingredient: Ingredient

    /// Les cases que l'ingrédient peut napper, et celles qui sont dans la poêle.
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
    /// Figé (chocolat) : le morceau ne bouge plus tant qu'on n'incline pas franchement.
    private(set) var isSet = false
    private var still = 0.0

    /// Le robot joue à la place du joueur (captures d'écran).
    var autopilot = false
    var onImpact: ((Double) -> Void)?
    var onFinish: ((Double) -> Void)?
    /// Un quart de poêle nappé de plus (1, 2 ou 3).
    var onQuarter: ((Int) -> Void)?
    /// L'ingrédient vient de figer (vrai) ou de se décoller (faux).
    var onSet: ((Bool) -> Void)?
    /// De 0 à 1 : à quel point on est en train de napper du neuf (le grésillement est plus fort sur la poêle sèche).
    private(set) var fresh = 0.0
    private var quarter = 0

    private var last: Date?
    private var pending = 0.0
    /// Le voile de beurre, de 0 (sec) à 1 (nappé), avec un bord adouci autour de la flaque.
    private var wet: [Float]
    /// Ces numéros changent quand le voile (ou les zones sèches) changent : l'affichage sait quand refaire sa texture.
    private(set) var filmStamp = 0
    private(set) var dryStamp = 0
    private var filmBuilt = -1
    private var filmCache: CGImage?
    private var dryBuilt = -1
    private var dryCache: CGImage?
    private var dryFrom: Double?
    private var botTarget: (x: Double, y: Double) = (0, 0)
    private var botStep = 0
    private var botLastGain = 0.0
    private var botWander = 0.0

    init(level: Level, ingredient: Ingredient) {
        self.level = level
        self.ingredient = ingredient
        isSet = ingredient.sets
        let n = Game.n
        px = level.start.first ?? 0
        py = level.start.count > 1 ? level.start[1] : 0
        mask = Array(repeating: false, count: n * n)
        inside = Array(repeating: false, count: n * n)
        coated = Array(repeating: false, count: n * n)
        wet = Array(repeating: 0, count: n * n)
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
        let smallest = ingredient.radius * (1 - ingredient.melt)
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
        return ingredient.radius * (1 - ingredient.melt * share)
    }

    var speed: Double { hypot(vx, vy) }

    /// Les dernières zones sèches sont montrées en couleur quand il n'en reste presque plus, après un court délai.
    var showsDry: Bool {
        guard !finished, let from = dryFrom else { return false }
        return time - from > 1.5
    }

    /// Le voile de beurre fondu : une image dorée, transparente là où la poêle est sèche.
    var filmImage: CGImage? {
        if filmBuilt != filmStamp || filmCache == nil {
            filmCache = Game.film(wet, of: ingredient)
            filmBuilt = filmStamp
        }
        return filmCache
    }

    /// Le voile d'une poêle entièrement nappée (vignettes du menu).
    static func fullFilm(of ingredient: Ingredient) -> CGImage? { film(Array(repeating: 1, count: n * n), of: ingredient) }

    private static func film(_ wet: [Float], of ingredient: Ingredient) -> CGImage? {
        let tint = ingredient.film.count >= 4 ? ingredient.film : [240, 186, 50, 0.8]
        let red = Float(tint[0]), green = Float(tint[1]), blue = Float(tint[2]), cover = Float(tint[3])
        var pixels = Array(repeating: UInt8(0), count: n * n * 4)
        for q in 0..<(n * n) where wet[q] > 0 {
            // Un voile fondu un peu translucide (couleurs prémultipliées par l'opacité).
            let alpha = wet[q] * cover
            pixels[q * 4] = UInt8(red * alpha)
            pixels[q * 4 + 1] = UInt8(green * alpha)
            pixels[q * 4 + 2] = UInt8(blue * alpha)
            pixels[q * 4 + 3] = UInt8(255 * alpha)
        }
        return smooth(image(pixels), froth: ingredient.froth ? froth : nil)
    }

    /// Agrandit une image de la grille avec un lissage : les bords du voile deviennent des courbes nettes.
    private static func smooth(_ small: CGImage?, froth: CGImage? = nil) -> CGImage? {
        guard let small else { return nil }
        let side = n * 3
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return small }
        context.interpolationQuality = .high
        context.draw(small, in: CGRect(x: 0, y: 0, width: side, height: side))
        if let froth {
            // La mousse ne se dessine que là où il y a du beurre.
            context.setBlendMode(.sourceAtop)
            context.draw(froth, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return context.makeImage() ?? small
    }

    /// La mousse du beurre fondu : des marbrures ambrées, une écume claire et de petites bulles. Dessinée une seule fois.
    private static let froth: CGImage? = {
        let side = n * 3
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 40) / CGFloat(1 << 24)
        }
        let span = CGFloat(side)
        for _ in 0..<80 {
            let r = 10 + next() * 30
            context.setFillColor(red: 0.6, green: 0.34, blue: 0.03, alpha: 0.05)
            context.fillEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        for _ in 0..<1100 {
            let r = 0.5 + next() * 1.9
            context.setFillColor(red: 1, green: 0.96, blue: 0.8, alpha: 0.08 + next() * 0.2)
            context.fillEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        context.setLineWidth(0.8)
        for _ in 0..<170 {
            let r = 1.4 + next() * 2.8
            context.setStrokeColor(red: 1, green: 0.97, blue: 0.82, alpha: 0.3)
            context.strokeEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        return context.makeImage()
    }()

    /// Les cases encore sèches, en rose (pour l'indice de fin de niveau).
    var dryImage: CGImage? {
        if dryBuilt != dryStamp || dryCache == nil {
            let n = Game.n
            var pixels = Array(repeating: UInt8(0), count: n * n * 4)
            for q in 0..<(n * n) where mask[q] && !coated[q] {
                pixels[q * 4] = 255
                pixels[q * 4 + 1] = 77
                pixels[q * 4 + 2] = 122
                pixels[q * 4 + 3] = 255
            }
            dryCache = Game.smooth(Game.image(pixels))
            dryBuilt = dryStamp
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
        if let setAfter = ingredient.setAfter, setAfter > 0 {
            // Le chocolat fige quand il reste immobile ; il faut une inclinaison franche pour le décoller.
            if isSet {
                if hypot(tiltX, tiltY) >= (ingredient.breakTilt ?? 0.7) {
                    isSet = false
                    still = 0
                    onSet?(false)
                }
            } else {
                still = hypot(vx, vy) < 0.12 ? still + h : 0
                if still >= setAfter {
                    isSet = true
                    onSet?(true)
                }
            }
        }
        if isSet {
            vx = 0
            vy = 0
        } else {
            vx += (ingredient.gravity * tiltX - bowl * px + slopeX) * h
            vy += (ingredient.gravity * tiltY - bowl * py + slopeY) * h
        }
        let under = Game.index(py) * Game.n + Game.index(px)
        let friction = coated[under] ? ingredient.frictionWet : ingredient.frictionDry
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
                    vx -= (1 + ingredient.bounce) * vn * gx
                    vy -= (1 + ingredient.bounce) * vn * gy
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
                        vx -= (1 + ingredient.bounce) * vn * nx
                        vy -= (1 + ingredient.bounce) * vn * ny
                        hit = max(hit, -vn)
                    }
                }
            }
        }
        if hit > 0.25 { onImpact?(hit) }

        // Le nappage : toutes les cases sous la flaque. Le voile déborde un peu, avec un bord adouci.
        let n = Game.n, cell = Game.cell
        let soft = r * 1.14, core = r * 0.86
        let i0 = max(0, Int((py - soft + 1) / cell)), i1 = min(n - 1, Int((py + soft + 1) / cell))
        let j0 = max(0, Int((px - soft + 1) / cell)), j1 = min(n - 1, Int((px + soft + 1) / cell))
        var gain = 0
        var painted = false
        if i0 <= i1, j0 <= j1 {
            for i in i0...i1 {
                let dy = Game.center(i) - py
                for j in j0...j1 {
                    let q = i * n + j
                    if wet[q] >= 1 { continue }
                    let dx = Game.center(j) - px
                    let d = (dx * dx + dy * dy).squareRoot()
                    if d >= soft { continue }
                    let amount = Float(d <= core ? 1 : (soft - d) / (soft - core))
                    if amount > wet[q] {
                        wet[q] = amount
                        painted = true
                    }
                    if d <= r, mask[q], !coated[q] {
                        coated[q] = true
                        gain += 1
                    }
                }
            }
        }
        if painted { filmStamp += 1 }
        fresh += ((gain > 0 ? 1 : 0) - fresh) * (1 - exp(-h / 0.12))
        if gain > 0 {
            done += gain
            botLastGain = time
            dryStamp += 1
            if dryFrom == nil, Double(done) >= 0.95 * Double(total) { dryFrom = time }
            let reached = min(3, Int(coverage * 4))
            if reached > quarter {
                quarter = reached
                onQuarter?(reached)
            }
        }

        spin += vx * 0.9 * h

        time += h
        if Double(done) >= Game.doneShare * Double(total) {
            finished = true
            running = false
            // Les dernières miettes et les recoins : tout brille à l'arrivée.
            for q in 0..<(n * n) { wet[q] = 1 }
            filmStamp += 1
            onFinish?(time)
        }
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
        var tx = ((botTarget.x - px) - lead * vx) * gain / ingredient.gravity + (bowl * px - slopeX) / ingredient.gravity
        var ty = ((botTarget.y - py) - lead * vy) * gain / ingredient.gravity + (bowl * py - slopeY) / ingredient.gravity
        let m = hypot(tx, ty)
        if m > 1 { tx /= m; ty /= m }
        tiltX = tx
        tiltY = ty
    }
}

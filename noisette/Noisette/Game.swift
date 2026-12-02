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

    var name: String { Lang.text(fr, en) }
    var tip: String { Lang.text(tipFr, tipEn) }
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

    /// Une crêpière toute simple, pour le bonus, si le fichier des niveaux manquait.
    static let fallback: Level = Level(
        id: "crepiere", fr: "La crêpière", en: "The crêpe pan", tipFr: "", tipEn: "", rim: "9DA3AB", pan: "2B2E33",
        shape: PanShape(k: "c", x: 0, y: 0, r: 1, w: nil, h: nil, rad: nil), bumps: nil, bowl: nil, ridges: nil, slope: nil,
        start: [0, 0], times: [:])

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

    var name: String { Lang.text(fr, en) }
    var tip: String { Lang.text(tipFr, tipEn) }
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
    /// L'allure du jeu : tout ce qui met l'ingrédient en mouvement (inclinaison, creux, pente) est multiplié par ce nombre.
    /// Les poêles gardent leur caractère, tout va simplement plus vite.
    static let pace = 1.6
    /// Une case compte dès que le voile la teinte nettement : il déborde un peu de la flaque (voir `stepOnce`).
    static let brush = 1.07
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

    private var last: TimeInterval?
    private var pending = 0.0
    /// La partie avance dans la boucle d'affichage (hors du fil principal) : ce verrou la protège des rares
    /// actions venues d'ailleurs (le robot des captures qui joue d'un coup plusieurs secondes).
    private let lock = NSLock()

    /// Le voile fondu est dessiné sur une grille deux fois plus fine que celle du jeu, pour des bords bien lisses.
    static let fine = 256
    /// Pour chaque point du voile : à quel point il est nappé (0 = sec, 255 = nappé), avec un bord adouci.
    private var soak: [UInt8]
    /// Le voile prêt à être envoyé à la carte graphique : rouge, vert, bleu, opacité (couleurs prémultipliées).
    private(set) var filmPixels: [UInt8]
    /// Ces numéros changent quand le voile (ou les zones sèches) changent : l'affichage sait quand rafraîchir sa texture.
    private(set) var filmStamp = 0
    private(set) var dryStamp = 0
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
        soak = Array(repeating: 0, count: Game.fine * Game.fine)
        filmPixels = Array(repeating: 0, count: Game.fine * Game.fine * 4)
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

    /// Part nappée, de 0 à 1. Le niveau ne se termine qu'à 1 : toute la poêle, sans rien laisser.
    var coverage: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(done) / Double(total))
    }

    /// Ce qu'affiche la jauge : 100 seulement quand tout est nappé, jamais avant.
    var percent: Int { done >= total && total > 0 ? 100 : min(99, Int(coverage * 100)) }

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

    /// La position montrée à l'écran : celle de la physique, prolongée du petit temps écoulé depuis son dernier pas.
    /// Le mouvement reste régulier même quand les images n'arrivent pas à intervalles parfaitement égaux.
    var shownX: Double { px + vx * pending }
    var shownY: Double { py + vy * pending }

    /// Donne à lire le voile, à l'abri d'une modification en cours. Rend faux si la partie est occupée : on réessaiera
    /// à l'image suivante, sans jamais faire attendre l'affichage.
    func readFilm(_ body: ([UInt8]) -> Void) -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        body(filmPixels)
        return true
    }

    /// Le voile d'une poêle entièrement nappée (vignettes du menu).
    static func fullFilm(of ingredient: Ingredient) -> [UInt8] {
        var pixels = Array(repeating: UInt8(0), count: fine * fine * 4)
        for q in 0..<(fine * fine) { shade(&pixels, q, 255, ingredient) }
        return pixels
    }

    /// Colore un point du voile : la teinte de l'ingrédient, un peu translucide, avec sa mousse s'il en fait.
    private static func shade(_ pixels: inout [UInt8], _ q: Int, _ amount: UInt8, _ ingredient: Ingredient) {
        let tint = ingredient.film
        guard tint.count >= 4 else { return }
        let alpha = Float(amount) / 255 * Float(tint[3])
        var red = Float(tint[0]), green = Float(tint[1]), blue = Float(tint[2])
        if ingredient.froth {
            // La mousse se pose par-dessus la teinte (ses couleurs sont déjà multipliées par son opacité).
            let keep = 1 - Float(froth[q * 4 + 3]) / 255
            red = red * keep + Float(froth[q * 4])
            green = green * keep + Float(froth[q * 4 + 1])
            blue = blue * keep + Float(froth[q * 4 + 2])
        }
        // Les couleurs sont multipliées par l'opacité, mais la carte graphique décode ensuite ces valeurs (elles sont
        // en sRGB) : pour que la teinte tombe juste, on multiplie par l'opacité « encodée » de la même façon.
        let weight = powf(max(0, alpha), 1 / 2.2)
        pixels[q * 4] = UInt8(max(0, min(255, red * weight)))
        pixels[q * 4 + 1] = UInt8(max(0, min(255, green * weight)))
        pixels[q * 4 + 2] = UInt8(max(0, min(255, blue * weight)))
        pixels[q * 4 + 3] = UInt8(max(0, min(255, 255 * alpha)))
    }

    /// La mousse du beurre fondu : des marbrures ambrées, une écume claire et de petites bulles. Dessinée une seule fois.
    private static let froth: [UInt8] = {
        let side = fine
        var pixels = Array(repeating: UInt8(0), count: side * side * 4)
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return pixels }
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 40) / CGFloat(1 << 24)
        }
        let span = CGFloat(side)
        for _ in 0..<80 {
            let r = 7 + next() * 20
            context.setFillColor(red: 0.6, green: 0.34, blue: 0.03, alpha: 0.05)
            context.fillEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        for _ in 0..<1100 {
            let r = 0.35 + next() * 1.3
            context.setFillColor(red: 1, green: 0.96, blue: 0.8, alpha: 0.08 + next() * 0.2)
            context.fillEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        context.setLineWidth(0.6)
        for _ in 0..<170 {
            let r = 0.9 + next() * 1.9
            context.setStrokeColor(red: 1, green: 0.97, blue: 0.82, alpha: 0.3)
            context.strokeEllipse(in: CGRect(x: next() * span - r, y: next() * span - r, width: r * 2, height: r * 2))
        }
        if let data = context.data {
            let bytes = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
            for k in 0..<(side * side * 4) { pixels[k] = bytes[k] }
        }
        return pixels
    }()

    /// Les cases encore sèches, en rose (pour l'indice de fin de niveau) : une image de la taille de la grille du jeu.
    func dryPixels() -> [UInt8]? {
        guard lock.try() else { return nil }
        defer { lock.unlock() }
        let n = Game.n
        var pixels = Array(repeating: UInt8(0), count: n * n * 4)
        for q in 0..<(n * n) where mask[q] && !coated[q] {
            pixels[q * 4] = 255
            pixels[q * 4 + 1] = 77
            pixels[q * 4 + 2] = 122
            pixels[q * 4 + 3] = 255
        }
        return pixels
    }

    // MARK: Déroulement

    func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !running, !finished else { return }
        running = true
        pending = 0
    }

    /// Avance jusqu'à l'instant donné (l'horloge de la boucle d'affichage, en secondes).
    /// `tilt` est l'inclinaison voulue par le joueur (-1 à 1 sur chaque axe).
    ///
    /// Cette fonction est appelée par la boucle d'affichage, qui ne doit jamais attendre : si la partie est occupée
    /// ailleurs (le robot des captures), on passe simplement ce tour.
    func advance(at now: TimeInterval, tilt: (x: Double, y: Double)) {
        guard lock.try() else { return }
        defer { lock.unlock() }
        var dt = 0.0
        if let last { dt = min(0.05, max(0, now - last)) }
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
        if finished, finishedAt == nil { finishedAt = Date() }
    }

    /// Joue d'un coup plusieurs secondes (captures d'écran). S'arrête si le niveau est terminé.
    /// La partie est rendue à l'affichage toutes les demi-secondes de jeu : la poêle se nappe à vue d'œil au lieu de rester figée.
    func fastForward(seconds: Double) {
        start()
        var left = Int(seconds / Game.step)
        var over = false
        while left > 0, !over {
            lock.lock()
            var chunk = 60
            while chunk > 0, left > 0, !finished {
                stepOnce()
                chunk -= 1
                left -= 1
            }
            over = finished
            if finished, finishedAt == nil { finishedAt = Date() }
            lock.unlock()
        }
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
            vx += (ingredient.gravity * tiltX - bowl * px + slopeX) * Game.pace * h
            vy += (ingredient.gravity * tiltY - bowl * py + slopeY) * Game.pace * h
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

        // Le nappage : toutes les cases du jeu sous la flaque comptent, jusqu'où le voile teinte nettement la poêle.
        let n = Game.n, cell = Game.cell
        let reach = r * Game.brush
        let i0 = max(0, Int((py - reach + 1) / cell)), i1 = min(n - 1, Int((py + reach + 1) / cell))
        let j0 = max(0, Int((px - reach + 1) / cell)), j1 = min(n - 1, Int((px + reach + 1) / cell))
        var gain = 0
        if i0 <= i1, j0 <= j1 {
            for i in i0...i1 {
                let dy = Game.center(i) - py
                for j in j0...j1 {
                    let q = i * n + j
                    if !mask[q] || coated[q] { continue }
                    let dx = Game.center(j) - px
                    if dx * dx + dy * dy <= reach * reach {
                        coated[q] = true
                        gain += 1
                    }
                }
            }
        }
        // Le voile montré à l'écran : sur sa grille fine, il déborde un peu de la flaque, avec un bord adouci.
        let fine = Game.fine, dot = 2.0 / Double(fine)
        let soft = r * 1.14, core = r * 0.86
        let a0 = max(0, Int((py - soft + 1) / dot)), a1 = min(fine - 1, Int((py + soft + 1) / dot))
        let b0 = max(0, Int((px - soft + 1) / dot)), b1 = min(fine - 1, Int((px + soft + 1) / dot))
        var painted = false
        if a0 <= a1, b0 <= b1 {
            for a in a0...a1 {
                let dy = (Double(a) + 0.5) * dot - 1 - py
                for b in b0...b1 {
                    let q = a * fine + b
                    if soak[q] == 255 { continue }
                    let dx = (Double(b) + 0.5) * dot - 1 - px
                    let d = (dx * dx + dy * dy).squareRoot()
                    if d >= soft { continue }
                    let amount = UInt8(d <= core ? 255 : 255 * (soft - d) / (soft - core))
                    if amount > soak[q] {
                        soak[q] = amount
                        Game.shade(&filmPixels, q, amount, ingredient)
                        painted = true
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
        if done >= total {
            finished = true
            running = false
            // Tout est nappé par le joueur. Il ne reste que les recoins hors d'atteinte et le bord adouci du voile :
            // tout brille à l'arrivée.
            for q in 0..<(Game.fine * Game.fine) where soak[q] < 255 {
                soak[q] = 255
                Game.shade(&filmPixels, q, 255, ingredient)
            }
            filmStamp += 1
            onFinish?(time)
        }
    }

    // MARK: Le robot

    /// Le robot des captures d'écran : il fonce vers la case sèche la plus proche de sa trajectoire.
    /// Celui de tools/sim.py sait en plus contourner les parois quand la ligne droite est barrée.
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
        let gain = 64.0, lead = 0.17
        let pull = ingredient.gravity * Game.pace
        var tx = ((botTarget.x - px) - lead * vx) * gain / pull + (bowl * px - slopeX) / ingredient.gravity
        var ty = ((botTarget.y - py) - lead * vy) * gain / pull + (bowl * py - slopeY) / ingredient.gravity
        let m = hypot(tx, ty)
        if m > 1 { tx /= m; ty /= m }
        tiltX = tx
        tiltY = ty
    }
}

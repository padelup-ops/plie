import Foundation
#if canImport(Metal)
import Metal
#endif

// Ce qu'on voit : la prise de vue, puis chaque effet par-dessus. Ce fichier décide quoi dessiner et où, image après
// image, d'après l'état du moteur de gestes ; `Renderer` s'occupe de la carte graphique.

/// Une couleur d'énergie : sa teinte vive et sa teinte profonde.
struct Energy {
    let main: RGB
    let deep: RGB
}

let COLORS: [String: Energy] = [
    "azur": Energy(main: .bytes(70, 200, 255), deep: .bytes(25, 85, 255)),
    "jade": Energy(main: .bytes(90, 255, 190), deep: .bytes(0, 165, 125)),
    "violet": Energy(main: .bytes(205, 130, 255), deep: .bytes(105, 50, 255)),
    "rose": Energy(main: .bytes(255, 110, 170), deep: .bytes(255, 30, 90)),
    "or": Energy(main: .bytes(255, 215, 90), deep: .bytes(255, 130, 10)),
    "braise": Energy(main: .bytes(255, 160, 60), deep: .bytes(255, 50, 20)),
    "rouge": Energy(main: .bytes(255, 95, 85), deep: .bytes(225, 15, 45)),
    "foudre": Energy(main: .bytes(185, 230, 255), deep: .bytes(80, 130, 255)),
    "glace": Energy(main: .bytes(160, 245, 255), deep: .bytes(40, 150, 255)),
    "nacre": Energy(main: .bytes(255, 240, 205), deep: .bytes(255, 170, 110)),
    "nuit": Energy(main: .bytes(150, 165, 255), deep: .bytes(90, 40, 220)),
    "abysse": Energy(main: .bytes(90, 230, 235), deep: .bytes(10, 70, 190)),
    "ombre": Energy(main: .bytes(215, 225, 245), deep: .bytes(110, 130, 190)),
]
private let WHITE = Energy(main: .white, deep: .white)
/// La couleur d'une clé ; « white » et toute clé inconnue donnent du blanc.
func energyColor(_ key: String) -> Energy { COLORS[key] ?? WHITE }

/// Les territoires : le décor que chaque mudra ouvre.
struct Territory {
    let tech: String
    let shader: String
    let veil: RGB
    let kanji: String
    let kana: String
}

let TERR: [String: Territory] = [
    "nuit": Territory(tech: "terr-nuit", shader: "cosmos", veil: .bytes(3, 3, 14), kanji: "夜", kana: "キィィィン"),
    "braise": Territory(tech: "terr-braise", shader: "ember", veil: .bytes(12, 2, 2), kanji: "炎", kana: "ゴオオオ!!"),
    "abysse": Territory(tech: "terr-abysse", shader: "abyss", veil: .bytes(1, 6, 15), kanji: "淵", kana: "ザァァァ…"),
]
/// Où se tiennent les doubles : pas de côté, taille, délai avant d'apparaître.
private let CLONE_SPOTS: [(n: Double, sc: Double, delay: Double)] = [(-2, 0.78, 0.3), (2, 0.78, 0.4), (-1, 0.9, 0.05), (1, 0.9, 0.15)]

private let TAU = Double.pi * 2
private let HAND_LINKS: [(Int, Int)] = [(0, 1), (1, 2), (2, 3), (3, 4), (0, 5), (5, 6), (6, 7), (7, 8), (5, 9), (9, 10), (10, 11), (11, 12),
                                        (9, 13), (13, 14), (14, 15), (15, 16), (13, 17), (17, 18), (18, 19), (19, 20), (0, 17)]
private let BODY_LINKS: [(Int, Int)] = [(11, 12), (11, 13), (13, 15), (12, 14), (14, 16), (11, 23), (12, 24), (23, 24)]

private func hash1(_ n: Double) -> Double {
    let s = sin(n * 127.1 + 311.7) * 43758.5453
    return s - s.rounded(.down)
}

/// Comment la prise de vue (sw × sh) remplit l'image (W × H) : agrandie pour la couvrir, centrée, en miroir ou non.
struct Framing {
    let W: Double
    let H: Double
    let sw: Double
    let sh: Double
    let s: Double
    let ox: Double
    let oy: Double
    let mirror: Bool

    init(W: Double, H: Double, sw: Double, sh: Double, mirror: Bool) {
        self.W = W; self.H = H; self.sw = sw; self.sh = sh; self.mirror = mirror
        s = max(W / sw, H / sh)
        ox = (W - sw * s) / 2
        oy = (H - sh * s) / 2
    }

    /// Un point de la prise de vue (0 à 1) vers les pixels de l'image.
    func map(_ nx: Double, _ ny: Double) -> Vec {
        let x = ox + nx * sw * s
        return Vec(x: mirror ? W - x : x, y: oy + ny * sh * s)
    }
}

/// La silhouette de la personne, un octet par pixel (255 sur le corps), dans le repère de la prise de vue.
final class MaskImage {
    let w: Int
    let h: Int
    var bytes: [UInt8]
    init(w: Int, h: Int, bytes: [UInt8]) { self.w = w; self.h = h; self.bytes = bytes }

    /// La silhouette très floue, où les flammes et les décors lisent la chaleur du corps : la silhouette réduite deux
    /// fois de suite à quelques points, que l'affichage étire ensuite. Chaque point d'une réduction est pris entre ses
    /// quatre voisins de l'image d'avant, et non sur la moyenne de toute la zone qu'il couvre : un bras fin y reste
    /// presque plein au lieu de s'y diluer, et les flammes montent aussi haut des bras que du torse.
    static func wide(_ src: UnsafePointer<UInt8>, w: Int, h: Int, rowBytes: Int) -> (bytes: [UInt8], w: Int, h: Int) {
        // Les tailles sont celles d'une silhouette de 256 points de long : au-delà, on réduit d'autant plus.
        let k = max(1, Double(max(w, h)) / 256)
        let tw = max(4, Int((Double(w) / k / 6).rounded())), th = max(4, Int((Double(h) / k / 6).rounded()))
        let ww = max(3, Int((Double(w) / k / 15).rounded())), wh = max(3, Int((Double(h) / k / 15).rounded()))
        let tiny = shrink(src, w, h, rowBytes, tw, th)
        let out = tiny.withUnsafeBufferPointer { shrink($0.baseAddress!, tw, th, tw, ww, wh) }
        return (out, ww, wh)
    }

    /// Une image réduite : chaque point lu au centre de sa case, entre les quatre points voisins de l'image d'origine.
    private static func shrink(_ src: UnsafePointer<UInt8>, _ sw: Int, _ sh: Int, _ row: Int, _ dw: Int, _ dh: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: dw * dh)
        for j in 0..<dh {
            let y = (Double(j) + 0.5) * Double(sh) / Double(dh) - 0.5
            let y0 = Int(y.rounded(.down)), fy = y - Double(y0)
            let ya = min(max(y0, 0), sh - 1) * row, yb = min(max(y0 + 1, 0), sh - 1) * row
            for i in 0..<dw {
                let x = (Double(i) + 0.5) * Double(sw) / Double(dw) - 0.5
                let x0 = Int(x.rounded(.down)), fx = x - Double(x0)
                let xa = min(max(x0, 0), sw - 1), xb = min(max(x0 + 1, 0), sw - 1)
                let top = Double(src[ya + xa]) * (1 - fx) + Double(src[ya + xb]) * fx
                let low = Double(src[yb + xa]) * (1 - fx) + Double(src[yb + xb]) * fx
                out[j * dw + i] = UInt8(min(255, max(0, (top * (1 - fy) + low * fy).rounded())))
            }
        }
        return out
    }
}

final class Effects {
    struct Options {
        var skeleton = false
        var hud = true
        var calm = false
        /// Ce que l'écran cache en bas et à gauche (encoche, coins ronds, barre d'accueil), en pixels de l'image.
        var insetLeft = 0.0
        var insetBottom = 0.0
    }

    private struct Particle {
        var x: Double, y: Double, vx: Double, vy: Double
        var life: Double, max: Double
        var size: Double
        var c: Energy
        var kind: Int       // 0 braise, 1 étincelle (un trait), 2 flamme, 3 fumée
        var drag: Double, grav: Double
        var tx = 0.0, ty = 0.0, pull = 0.0, stop = 0.0
    }
    private struct Ring { var x: Double, y: Double, r: Double, vr: Double, life: Double, max: Double, c: Energy, lw: Double }
    private struct Kana { var s: String, key: String, size: Double, rot: Double, life: Double, max: Double, x: Double, y: Double }
    private struct Stamp { var x: Double, y: Double, s: String, key: String, life: Double, max: Double }
    private struct Cut { var x: Double, y: Double, dir: Vec, life: Double, max: Double }
    private struct Bolt { var pts: [Double], x: Double, y: Double }
    private struct Spot { var x: Double, y: Double, r: Double }

    /// « auto » : chaque technique garde sa couleur. Sinon, la couleur d'énergie choisie.
    var energy = "auto"
    /// Tous les tirages au hasard passent par ici : on peut le remplacer pour rejouer une image à l'identique.
    var rand: () -> Double = { Double.random(in: 0..<1) }

    private(set) var t = 0.0
    private var ps: [Particle] = []
    private var rings: [Ring] = []
    private var texts: [Kana] = []
    private var shake = 0.0, flash = 0.0, dim = 0.0, lines = 0.0, linePulse = 0.0
    private var focus = Vec(x: 0, y: 0)
    private var bolts: [[Bolt]] = [[], []]
    private var link: [Double]? = nil
    private var boltT = 0.0
    private var bannerId: String? = nil
    private var bannerK = 0.0, bannerLinger = 0.0
    private var cuts: [Cut] = []
    private var stamps: [Stamp] = []
    private var cloneUp = [false, false, false, false]
    private var cloneX: [Spot] = []
    private var quality = 1.0, slow = 0.0
    private var u = 8.0
    private var W = 1.0, H = 1.0

    // Le temps d'une image.
    private var stage: Stage!
    private var list: DrawList!
    private var mask: MaskImage? = nil
    private var view = Framing(W: 1, H: 1, sw: 1, sh: 1, mirror: false)
    private var viewCorners: [SIMD2<Double>] = []
    private var viewUV: [SIMD2<Double>] = []

    init() {}

    /// Oublie tout ce qui est en vol (au changement d'écran).
    func clear() {
        ps.removeAll(); rings.removeAll(); texts.removeAll(); stamps.removeAll(); cuts.removeAll()
        bolts = [[], []]; link = nil
    }

    // La fusion garde ses couleurs quelle que soit l'énergie choisie : le bleu et le rouge qui donnent du violet, c'est
    // la technique. Les territoires et les doubles aussi : leurs couleurs sont leur décor.
    private func key(_ tech: String) -> String {
        energy == "auto" || tech == "fusion" || tech == "clones" || tech.hasPrefix("terr-") ? (TECH_BY_ID[tech]?.color ?? "azur") : energy
    }

    private func rnd(_ a: Double = 1) -> Double { rand() * a }
    private func rnd(_ a: Double, _ b: Double) -> Double { a + rand() * (b - a) }

    private func glow(_ key: String, _ x: Double, _ y: Double, _ r: Double, _ a: Double) {
        let c = energyColor(key)
        list.glow(c.main, c.deep, x, y, r, a)
    }

    private func spawn(_ p: Particle) { if Double(ps.count) < 900 * quality { ps.append(p) } }
    private func n(_ count: Double) -> Int {
        let v = count * quality
        return Int(v.rounded(.down)) + (rand() < v.truncatingRemainder(dividingBy: 1) ? 1 : 0)
    }

    private func burst(_ x: Double, _ y: Double, _ count: Double, _ speed: Double, _ key: String, dir: Vec? = nil, life lifeK: Double = 1) {
        let c = energyColor(key)
        for _ in 0..<n(count) {
            let a = dir.map { atan2($0.y, $0.x) + rnd(-0.7, 0.7) } ?? rnd(TAU), v = speed * rnd(0.25, 1)
            let life = rnd(0.25, 0.7) * lifeK
            spawn(Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, life: life, max: life, size: u * rnd(0.5, 1.1), c: c, kind: 1, drag: 2.2, grav: 0))
        }
    }
    private func ring(_ x: Double, _ y: Double, _ r: Double, _ vr: Double, _ life: Double, _ key: String, _ lw: Double = 0.7) {
        rings.append(Ring(x: x, y: y, r: r, vr: vr, life: life, max: life, c: energyColor(key), lw: lw))
    }
    private func say(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ key: String = "white") {
        let fs = (size * u).rounded()
        // Le mot reste en entier dans l'image : sa demi-largeur compte un carré par signe, moitié moins pour un « ! ».
        let squares = s.reduce(0.0) { $0 + ($1 == "!" ? 0.5 : 1) }
        let half = min(W * 0.48, max(fs * 2.2, (squares * 0.56 + 0.4) * fs))
        let q = Kana(s: s, key: key, size: fs, rot: rnd(-0.22, 0.1), life: 1.1, max: 1.1,
                     x: clamp(x + rnd(-6, 6) * u, half, W - half), y: clamp(y, fs * 1.4, H - fs * 1.2))
        texts = texts.filter { hypot($0.x - q.x, $0.y - q.y) > 22 * u }
        texts.append(q)
        if texts.count > 6 { texts.removeFirst() }
    }

    private func boltPath(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ sway: Double, _ depth: Int, _ out: inout [Double]) {
        if depth == 0 { out.append(x2); out.append(y2); return }
        let mx = (x1 + x2) / 2 + (rand() - 0.5) * sway, my = (y1 + y2) / 2 + (rand() - 0.5) * sway
        boltPath(x1, y1, mx, my, sway / 2, depth - 1, &out)
        boltPath(mx, my, x2, y2, sway / 2, depth - 1, &out)
    }

    // MARK: - Les événements du moteur de gestes

    private func onEvent(_ ev: GestureEvent) {
        let D = max(W, H), x = ev.x, y = ev.y
        switch ev.type {
        case "wave-charge": say("ゴゴゴゴ", x, y - 16 * u, 5, key("wave"))
        case "fusion-charge":
            say("ギュオオオ", x, y - 18 * u, 6, "violet"); flash = max(flash, 0.3)
            ring(x, y, 2 * u, 70 * u, 0.4, "azur", 0.8); ring(x, y, 2 * u, 100 * u, 0.5, "rouge", 0.8)
        case "wave-release":
            flash = max(flash, 0.45); ring(x, y, 2 * u, 90 * u, 0.35, key(ev.fusion ? "fusion" : "wave"))
        case "wave-fire":
            let k = key(ev.fusion ? "fusion" : "wave")
            flash = max(flash, ev.frontal ? 1.1 : 0.8); shake = max(shake, (1.4 + 2 * ev.power) * (ev.fusion ? 1.3 : 1))
            say(ev.fusion ? "ズガァァン!!" : "ドオオオン!!", x, y - 20 * u, ev.fusion ? 9.5 : 8.5, ev.fusion ? "violet" : "white"); linePulse = 1
            ring(x, y, 4 * u, 160 * u, 0.5, k, 1.2)
            burst(x, y, 50, D * 0.9, k)
            if ev.fusion {
                burst(x, y, 25, D * 0.8, "azur"); burst(x, y, 25, D * 0.8, "rouge"); ring(x, y, 2 * u, 110 * u, 0.7, "white", 0.7)
            }
        case "fizzle":
            for _ in 0..<n(14) {
                let a = rnd(TAU), v = rnd(4, 14) * u, life = rnd(0.3, 0.7)
                spawn(Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v - 4 * u, life: life, max: life, size: u * rnd(1, 2), c: WHITE, kind: 0, drag: 1, grav: 0))
            }
        case "orb": say("ギュルル", x, y - 13 * u, 4.2, key("orb")); ring(x, y, u, 40 * u, 0.3, key("orb"), 0.5)
        case "orb-throw": say("シュッ!", x, y - 10 * u, 5)
        case "boom":
            let k = ev.hue ?? key("orb")
            burst(x, y, 45, D * 0.7, k); ring(x, y, 2 * u, 110 * u, 0.45, k, 1)
            ring(x, y, u, 60 * u, 0.6, "white", 0.5)
            flash = max(flash, 0.35); shake = max(shake, 1.3)
            say("ドン!", x, y - 8 * u, 6.5)
        case "fist": say("バチバチ", x, y - 14 * u, 4.6, key("fist"))
        case "punch":
            ring(x, y, 3 * u, 170 * u, 0.4, "white", 1.3); ring(x, y, 2 * u, 100 * u, 0.55, key("fist"), 0.9)
            burst(x, y, 40, D * 0.9, key("fist"), dir: ev.dir)
            flash = max(flash, 0.5); shake = max(shake, 1.9); linePulse = 1
            focus = Vec(x: x, y: y)
            say("ドゴォ!!", x, y - 14 * u, 7.5)
        case "ray": say("ピシュン", x, y - 10 * u, 4, key("ray"))
        case "aura":
            flash = max(flash, 0.55); shake = max(shake, 1.5); linePulse = 1
            ring(x, y, 4 * u, 150 * u, 0.6, key("aura"), 1.4)
            burst(x, y, 50, D * 0.6, key("aura"))
            say("ゴオオオ!!", x, y - 34 * u, 7.5, key("aura"))
        case "sun": say("キィィン", x, y - 6 * u, 5, key("sun"))
        case "breath":
            flash = max(flash, 0.3); shake = max(shake, 1.1)
            ring(x, y, 2 * u, 80 * u, 0.35, key("breath"), 0.9)
            say("ボオオオッ!!", x + (ev.dir?.x ?? 0) * 16 * u, y - 14 * u, 6.5, key("breath"))
        case "shield":
            flash = max(flash, 0.25)
            ring(x, y, ev.r * 0.4, ev.r * 3.5, 0.4, key("shield"), 1)
            say("キィン!", x, y - ev.r - 5 * u, 5.5, key("shield"))
        case "shield-hit":
            burst(x, y, 12, D * 0.22, key("shield")); ring(x, y, u, 45 * u, 0.3, "white", 0.5)
            shake = max(shake, 0.5)
            if rand() < 0.6 { say("ガキン!", x, y - 7 * u, 3.6) }
        case "shield-off":
            ring(x, y, ev.r, 90 * u, 0.4, key("shield"), 0.6); burst(x, y, 20, D * 0.4, key("shield"))
        case "blade": say("シャキン", x, y - 13 * u, 4.2, key("slash"))
        case "slash":
            flash = max(flash, 0.22); linePulse = max(linePulse, 0.6); focus = Vec(x: x, y: y)
            cuts.append(Cut(x: x, y: y, dir: ev.dir ?? Vec(x: 1, y: 0), life: 0.4, max: 0.4))
            say("ザンッ!!", x, y - 14 * u, 6.5, key("slash"))
        case "slash-end":
            let d = ev.dir ?? Vec(x: 1, y: 0)
            burst(x, y, 26, D * 0.6, key("slash"), dir: Vec(x: -d.x, y: -d.y))
            ring(x, y, 2 * u, 90 * u, 0.35, key("slash"), 0.8); shake = max(shake, 0.9)
        case "wings":
            flash = max(flash, 0.5); shake = max(shake, 1); linePulse = 1; focus = Vec(x: x, y: y)
            ring(x, y, 4 * u, 170 * u, 0.6, key("wings"), 1.2)
            burst(x, y, 60, D * 0.6, key("wings"))
            say("バサァッ!!", x, y - 30 * u, 7, key("wings"))
        case "domain-charge":
            guard let tr = TERR[ev.kind ?? ""] else { break }
            let k = key(tr.tech)
            stamps.append(Stamp(x: x, y: y - 17 * u, s: tr.kanji, key: k, life: 1.15, max: 1.15))
            say("ズズズズ", x + 22 * u, y - 6 * u, 4.6, k)
        case "domain":
            guard let tr = TERR[ev.kind ?? ""] else { break }
            let k = key(tr.tech)
            flash = max(flash, 1); shake = max(shake, 2.2); linePulse = 1; focus = Vec(x: x, y: y)
            ring(x, y, 3 * u, 200 * u, 0.7, k, 1.5); ring(x, y, 2 * u, 130 * u, 0.9, "white", 0.7)
            burst(x, y, 70, D * 0.9, k)
            say(tr.kana, x, y - 22 * u, 8.5, k)
        case "domain-end": flash = max(flash, 0.3)
        case "clones":
            flash = max(flash, 0.35); shake = max(shake, 0.8)
            stamps.append(Stamp(x: x, y: y - 17 * u, s: "影", key: "ombre", life: 0.9, max: 0.9))
            say("ボンッ!!", x + 24 * u, y - 8 * u, 7)
        case "clones-end":
            for q in cloneX { puff(q.x, q.y, q.r) }
        case "sun-throw": shake = max(shake, 0.9); say("ハアアッ!!", x, y, 7)
        case "sun-boom":
            let p = ev.power
            flash = max(flash, 1.2 + 0.6 * p); shake = max(shake, 2.4 + 2.2 * p); linePulse = 1
            focus = Vec(x: x, y: y)
            for i in 0..<3 {
                let f = Double(i)
                ring(x, y, (3 + f * 5) * u, (190 - f * 45) * u, 0.7 + f * 0.2, i == 1 ? "white" : key("sun"), 1.6)
            }
            burst(x, y, 130, D * 1.1, key("sun"), life: 1.5)
            say("ドカーン!!", x, y - 6 * u, 10)
        default: break
        }
    }

    // MARK: - Une image

    /// Dessine une image. `source` : la prise de vue (ou le mannequin de la démonstration), dans le repère de `view`.
    func render(_ stage: Stage, source: MTLTexture?, st: Engine, pose: PoseInput?, mask: MaskImage?, view: Framing,
                dt: Double, opt: Options) {
        let W = view.W, H = view.H
        self.W = W; self.H = H; self.stage = stage; self.list = stage.list; self.mask = mask; self.view = view
        u = min(W, H) / 100
        t += dt
        // Alléger les effets quand les images traînent, les rétablir quand il y a de la marge.
        slow = lerp(slow, dt, 0.05)
        if slow > 0.03 { quality = max(0.35, quality - 0.01) } else if slow < 0.02 { quality = min(1, quality + 0.004) }

        for ev in st.events { onEvent(ev) }

        let w = st.wave, au = st.aura, sun = st.sun, sa = st.slots[0], sb = st.slots[1]
        let hand = max(sa.orb, sb.orb) * 0.22 + max(sa.fist, sb.fist) * 0.25 + max(sa.ray, sb.ray) * 0.16
        var dimT = min(0.3, hand), lineT = 0.0, shakeC = 0.0
        if w.phase == "charge" { dimT = 0.3 + 0.25 * w.charge; shakeC = 0.25 * w.charge * w.charge; focus = w.pos }
        if w.phase == "fire" { dimT = 0.62; lineT = 0.85 * w.env; shakeC = 0.3 + 0.9 * w.env * (0.5 + w.power); focus = w.pos }
        if sun.phase != "idle" { dimT = max(dimT, 0.35 + 0.35 * sun.level); shakeC = max(shakeC, 0.3 * sun.level) }
        if au.level > 0.02 {
            dimT = max(dimT, 0.5 * au.level); lineT = max(lineT, 0.5 * au.level); shakeC = max(shakeC, 0.3 * au.level)
            if w.phase == "idle" { focus = au.pos }
        }
        let br = st.breath, dm = st.domain
        dimT = max(max(dimT, max(sa.blade, sb.blade) * 0.2), max(0.4 * st.shield.level, 0.5 * st.wings.level))
        if br.level > 0.02 {
            dimT = max(dimT, 0.48 * br.level); lineT = max(lineT, 0.3 * br.level); shakeC = max(shakeC, 0.35 * br.level); focus = br.pos
        }
        if dm.phase == "charge" { dimT = max(dimT, 0.3 + 0.4 * dm.charge); shakeC = max(shakeC, 0.3 * dm.charge); focus = dm.pos }
        dim = lerp(dim, dimT, ease(dt, 0.18))
        linePulse = max(0, linePulse - dt * 2.4)
        lines = max(lerp(lines, lineT, ease(dt, 0.12)), linePulse)
        shake = max(shake * exp(-dt * 5.5), shakeC)
        flash = max(0, min(flash, 1.25) - dt * 2.8)
        if opt.calm { shake *= 0.35; flash = min(flash, 0.25) }

        var jolt = Frame2D()
        if shake > 0.02 {
            let s = shake * u, rx = rnd(-s, s), ry = rnd(-s, s)
            jolt.scale = 1.035
            jolt.shift = SIMD2(Float(rx - 0.035 * W / 2), Float(ry - 0.035 * H / 2))
        }
        let fxScale = clamp(1100 / max(W, H), 0.5, 1) * (quality < 0.6 ? 0.75 : 1)
        let vw = view.sw * view.s, vh = view.sh * view.s
        stage.begin(time: t, fxScale: fxScale, place: SIMD4(Float(view.ox), Float(view.oy), Float(1 / vw), Float(1 / vh)),
                    mirror: view.mirror, shake: jolt)

        let x0 = view.ox, y0 = view.oy, x1 = view.ox + vw, y1 = view.oy + vh
        viewCorners = [SIMD2(x0, y0), SIMD2(x1, y0), SIMD2(x0, y1), SIMD2(x1, y1)]
        viewUV = view.mirror ? [SIMD2(1, 0), SIMD2(0, 0), SIMD2(1, 1), SIMD2(0, 1)] : [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1)]
        if let source = source {
            list.image(source, corners: viewCorners, uv: viewUV, opaque: true)
        } else {
            list.rect(x: 0, y: 0, w: W, h: H, .ink, 1)
        }
        if dim > 0.01 { list.rect(x: -W * 0.05, y: -H * 0.05, w: W * 1.1, h: H * 1.1, .bytes(3, 5, 14), dim) }

        drawVeil(st)
        drawClones(source, st)

        drawTerritory(st)
        drawWings(st)
        drawAura(st)
        drawShield(st)
        drawBreath(st)
        drawSun(st)
        drawWave(st)
        boltT -= dt
        let rebolt = boltT <= 0
        if rebolt { boltT = 0.045 }
        for (i, s) in st.slots.enumerated() {
            if s.orb > 0.01 { drawOrb(s.orbPos.x, s.orbPos.y, s.size * 1.1 * (0.35 + 0.65 * s.orb), s.orb, s.hue ?? key("orb"), true) }
            if s.fist > 0.01 { drawFist(s, i, rebolt) }
            if s.ray > 0.01 { drawRay(s) }
            if s.blade > 0.01 { drawBlade(s) }
        }
        drawSlashes(st, dt)
        drawLink(st, rebolt)
        for q in st.shots {
            let qk = q.hue ?? key("orb"), c = energyColor(qk)
            drawOrb(q.x, q.y, q.r, 1, qk, false)
            for _ in 0..<n(3) {
                let life = rnd(0.2, 0.4)
                spawn(Particle(x: q.x + rnd(-q.r, q.r) * 0.5, y: q.y + rnd(-q.r, q.r) * 0.5, vx: -q.vx * 0.1, vy: -q.vy * 0.1,
                               life: life, max: life, size: q.r * rnd(0.4, 0.8), c: c, kind: 0, drag: 2, grav: 0))
            }
        }
        stage.composeEffects()
        drawRings(dt)
        drawParticles(dt)

        if lines > 0.03 { drawLines() }
        if flash > 0.01 { list.rect(x: -W * 0.05, y: -H * 0.05, w: W * 1.1, h: H * 1.1, .white, min(0.85, flash)) }
        drawStamps(dt)
        drawTexts(dt)
        if opt.skeleton { drawSkeleton(st, pose) }
        list.still = true
        if opt.hud { drawBanner(st, dt, opt) }
        self.stage = nil; self.list = nil
    }

    // MARK: - Les techniques

    private func drawOrb(_ x: Double, _ y: Double, _ r: Double, _ lv: Double, _ key: String, _ shed: Bool) {
        let c = energyColor(key)
        list.shade(x, y, r * 1.7, 0.8 * lv)
        stage.effect("orb", x, y, r * 3, r * 3, 0, lv, c.main, c.deep, [1, 1, 1, 0], nil, nil)
        if shed {
            for _ in 0..<n(1.2 * lv) {
                let a = rnd(TAU), life = rnd(0.2, 0.4), v = r * 6
                spawn(Particle(x: x + cos(a) * r, y: y + sin(a) * r, vx: -sin(a) * v, vy: cos(a) * v, life: life, max: life,
                               size: r * 0.3, c: c, kind: 0, drag: 3, grav: 0))
            }
        }
    }

    /// Un éclair : un halo de la couleur de l'énergie, un cœur blanc.
    private func strokeBolt(_ pts: [Double], _ key: String, _ a: Double, dx: Double = 0, dy: Double = 0) {
        list.stroke(pts, width: u * 1.1, energyColor(key).main, 0.4 * a, light: true, closed: false, dx: dx, dy: dy)
        list.stroke(pts, width: max(1, u * 0.3), .white, a, light: true, closed: false, dx: dx, dy: dy)
    }

    private func drawFist(_ s: Slot, _ i: Int, _ rebolt: Bool) {
        let k = key("fist"), c = energyColor(k), x = s.palm.x, y = s.palm.y, lv = s.fist
        if rebolt || bolts[i].isEmpty {
            var made: [Bolt] = []
            for _ in 0..<5 {
                let a = rnd(TAU), len = min(s.size * rnd(1.3, 2.7), 34 * u)
                var pts = [x, y]
                boltPath(x, y, x + cos(a) * len, y + sin(a) * len, len * 0.38, 4, &pts)
                made.append(Bolt(pts: pts, x: x, y: y))
                if rand() < 0.45 {
                    let m = 2 * (pts.count / 4), a2 = a + rnd(-1, 1), l2 = len * 0.5
                    var branch = [pts[m], pts[m + 1]]
                    boltPath(pts[m], pts[m + 1], pts[m] + cos(a2) * l2, pts[m + 1] + sin(a2) * l2, l2 * 0.4, 3, &branch)
                    made.append(Bolt(pts: branch, x: x, y: y))
                }
            }
            bolts[i] = made
        }
        let fl = 0.65 + 0.35 * rand()
        glow(k, x, y, s.size * 3.1, 0.6 * lv * fl)
        for b in bolts[i] { strokeBolt(b.pts, k, lv * fl, dx: x - b.x, dy: y - b.y) }
        glow("white", x, y, s.size * 1.2, 0.5 * lv)
        for _ in 0..<n(1.5 * lv) {
            let a = rnd(TAU), v = s.size * rnd(8, 20), life = rnd(0.12, 0.28)
            spawn(Particle(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, life: life, max: life, size: u * 0.7, c: c, kind: 1, drag: 3, grav: 0))
        }
    }

    /// Un arc saute entre deux poings chargés.
    private func drawLink(_ st: Engine, _ rebolt: Bool) {
        let a = st.slots[0], b = st.slots[1], lv = min(a.fist, b.fist)
        if lv < 0.3 || !(a.present && b.present) { link = nil; return }
        if rebolt || link == nil {
            let d = hypot(a.palm.x - b.palm.x, a.palm.y - b.palm.y)
            var pts = [a.palm.x, a.palm.y]
            boltPath(a.palm.x, a.palm.y, b.palm.x, b.palm.y, d * 0.3, 5, &pts)
            link = pts
        }
        if let pts = link { strokeBolt(pts, key("fist"), lv * (0.5 + 0.5 * rand())) }
    }

    private func drawRay(_ s: Slot) {
        let k = key("ray"), c = energyColor(k), lv = s.ray, d = s.rayDir
        let x0 = s.tip.x + d.x * s.size * 0.12, y0 = s.tip.y + d.y * s.size * 0.12
        let along = clamp((s.rayFlat - 0.4) / 0.25, 0, 1)
        if along > 0.02 {
            // Le rayon court jusqu'au bord de l'image.
            var far = hypot(W, H)
            if d.x > 1e-4 { far = min(far, (W - x0) / d.x) } else if d.x < -1e-4 { far = min(far, -x0 / d.x) }
            if d.y > 1e-4 { far = min(far, (H - y0) / d.y) } else if d.y < -1e-4 { far = min(far, -y0 / d.y) }
            far = max(far, 0)
            let x1 = x0 + d.x * far, y1 = y0 + d.y * far, a = lv * along
            stage.effect("ray", (x0 + x1) / 2, (y0 + y1) / 2, far / 2, 3.4 * u, atan2(d.y, d.x), a, c.main, c.deep, [far / (u * 4), 0, 0, 0], nil, nil)
            stage.effect("flare", x1, y1, 10 * u, 10 * u, t * 0.8, a, c.main, c.deep, [60, 1, 0, 0], nil, nil)
            for _ in 0..<n(2 * a) {
                let an = atan2(-d.y, -d.x) + rnd(-1.2, 1.2), v = rnd(20, 70) * u, life = rnd(0.15, 0.4)
                spawn(Particle(x: x1, y: y1, vx: cos(an) * v, vy: sin(an) * v, life: life, max: life, size: u * 0.7, c: c, kind: 1, drag: 2, grav: 60 * u))
            }
        }
        let fr = s.size * (0.9 + 1.8 * (1 - along)) * lv
        stage.effect("flare", x0, y0, fr * 3.4, fr * 3.4, t * 0.5, lv, c.main, c.deep, [50, 1, 0, 0], nil, nil)
    }

    private func drawWave(_ st: Engine) {
        let w = st.wave
        if w.phase == "idle" { return }
        let fus = w.fusion, k = key(fus ? "fusion" : "wave"), c = energyColor(k), x = w.pos.x, y = w.pos.y
        let azur = energyColor("azur").main, rouge = energyColor("rouge").main
        if w.phase == "charge" {
            let ch = w.charge, r = w.size * (0.35 + 0.75 * ch) * (1 + 0.05 * sin(t * 30))
            for _ in 0..<n(1 + 2.5 * ch) {
                let a = rnd(TAU), d = r * rnd(3, 6.5), life = rnd(0.35, 0.6)
                spawn(Particle(x: x + cos(a) * d, y: y + sin(a) * d, vx: -sin(a) * d * 1.5, vy: cos(a) * d * 1.5, life: life, max: life,
                               size: u * rnd(0.5, 1), c: c, kind: 0, drag: 1, grav: 0, tx: x, ty: y, pull: d * 14))
            }
            list.shade(x, y, r * 1.7, 0.8)
            stage.effect("orb", x, y, r * 3, r * 3, 0, 1, c.main, c.deep, [1.5, 0.8, 0.8, 0], nil, nil)
            stage.effect("flare", x, y, r * 6, r * 6, 0, 0.12 + 0.3 * ch, c.main, c.deep, [90, 0, 0, 0], nil, nil)
            if fus {
                // L'orbe bleu et l'orbe rouge descendent en spirale vers le centre, puis tournent autour comme deux comètes.
                let kk = clamp(w.age / 0.7, 0, 1), orbit = r * lerp(2.8, 1.55, kk), spin = t * 9
                for (key2, ph) in [("azur", 0.0), ("rouge", Double.pi)] {
                    let ox = x + cos(spin + ph) * orbit, oy = y + sin(spin + ph) * orbit * 0.6
                    let c2 = energyColor(key2), rr = r * lerp(0.8, 0.26, kk)
                    stage.effect("orb", ox, oy, rr * 3, rr * 3, 0, 1, c2.main, c2.deep, [1.6, 1, 0.5, 0], nil, nil)
                    for _ in 0..<n(2) {
                        let life = rnd(0.25, 0.5)
                        spawn(Particle(x: ox, y: oy, vx: rnd(-3, 3) * u, vy: rnd(-3, 3) * u, life: life, max: life, size: r * rnd(0.2, 0.4),
                                       c: c2, kind: 0, drag: 1, grav: 0))
                    }
                }
            }
            if ch > 0.6 {
                for _ in 0..<2 {
                    let a = rnd(TAU), l = r * rnd(1.4, 2.4)
                    var pts = [x + cos(a) * r * 0.7, y + sin(a) * r * 0.7]
                    boltPath(pts[0], pts[1], x + cos(a + 0.6) * l, y + sin(a + 0.6) * l, l * 0.4, 3, &pts)
                    strokeBolt(pts, k, (ch - 0.6) * 2)
                }
            }
            return
        }
        if !w.decided {
            let r = w.size * (1.2 + 7 * (w.fireT / 0.16))
            stage.effect("flare", x, y, r * 4, r * 4, 0, 1, c.main, c.deep, [45, 1, 0, 0], nil, nil)
            stage.effect("orb", x, y, r * 2, r * 2, 0, 1, c.main, c.deep, [2, 0.3, 0, 0], nil, nil)
            return
        }
        let env = w.env, pw = w.power
        if w.frontal {
            // Droit sur la caméra : un disque qui enfle jusqu'à remplir l'image.
            let kk = clamp((w.fireT - 0.16) / 0.3, 0, 1), k2 = kk * (2 - kk)
            let R = lerp(w.size * 2, max(W, H) * (0.36 + 0.22 * pw), k2) * env.squareRoot() * (1 + 0.04 * sin(t * 45))
            stage.effect("blast", x, y, R * 2.2, R * 2.2, 0, env, c.main, c.deep, [0, fus ? 1 : 0, 0, 0], azur, rouge)
            burst(x, y, 7 * env, max(W, H) * 1.3, k)
            flash = max(flash, 0.16 * env)
            return
        }
        // En travers de l'image : un faisceau des mains jusqu'au bord.
        let wd = w.size * (1.1 + 1.5 * pw) * (fus ? 1.3 : 1) * env * (1 + 0.06 * sin(t * 50))
        if wd < 1 { return }
        let L = W + H, ang = atan2(w.dir.y, w.dir.x)
        let half = (L - 3 * wd) / 2
        stage.effect("beam", x + w.dir.x * half, y + w.dir.y * half, (L + 3 * wd) / 2, wd * 3, ang, 1, c.main, c.deep,
                     [L / wd, fus ? 1 : 0, 0, 0], azur, rouge)
        let px = -w.dir.y, py = w.dir.x
        for _ in 0..<n(5 * env) {
            let al = rnd(L * 0.5), side: Double = rand() < 0.5 ? -1 : 1, v = rnd(60, 130) * u, life = rnd(0.25, 0.55)
            let sx = px * side * rnd(10, 40) * u, sy = py * side * rnd(10, 40) * u
            spawn(Particle(x: x + w.dir.x * al + px * side * wd, y: y + w.dir.y * al + py * side * wd,
                           vx: w.dir.x * v + sx, vy: w.dir.y * v + sy,
                           life: life, max: life, size: u * rnd(0.5, 1), c: c, kind: 1, drag: 1, grav: 0))
        }
    }

    private func drawSun(_ st: Engine) {
        let s = st.sun
        if s.phase == "idle" { return }
        let k = key("sun"), c = energyColor(k), x = s.pos.x, y = s.pos.y, r = s.r
        list.shade(x, y, r * 1.5, 0.9)
        stage.effect("sun", x, y, r * 2.4, r * 2.4, 0, 1, c.main, c.deep, [], nil, nil)
        if s.phase == "grow" {
            let D = hypot(W, H) * 0.6
            for _ in 0..<n(3 + 3 * s.level) {
                let a = rnd(TAU), d = rnd(0.5, 1) * D, life = rnd(0.7, 1.1)
                spawn(Particle(x: x + cos(a) * d, y: y + sin(a) * d, vx: 0, vy: 0, life: life, max: life, size: u * rnd(0.6, 1.3),
                               c: c, kind: 0, drag: 0.5, grav: 0, tx: x, ty: y, pull: d * 5, stop: r * 0.6))
            }
        } else {
            burst(x, y, 6, r * 5, k)
        }
    }

    private func drawAura(_ st: Engine) {
        let au = st.aura, lv = au.level
        if lv < 0.02 { return }
        let k = key("aura"), c = energyColor(k)
        glow(k, au.pos.x, au.pos.y, au.size * 3.2, 0.3 * lv)
        if let m = mask {
            let hw = (view.sw * view.s) / 2, hh = (view.sh * view.s) / 2
            stage.effect("flame", view.ox + hw, view.oy + hh, hw, hh, 0, lv, c.main, c.deep, [view.mirror ? 1 : 0, 0, 0, 0], nil, nil)
            // Des flammèches se détachent du bord de la silhouette.
            let w = m.w, h = m.h
            if w > 8, h > 8, m.bytes.count >= w * h {
                for _ in 0..<Int((40 * quality).rounded()) {
                    let mx = Int(rand() * Double(w)), my = Int(rand() * Double(h - 4)) + 3
                    if m.bytes[my * w + mx] < 128 { continue }
                    let up = m.bytes[(my - 3) * w + mx] < 128
                    let sideL = mx > 2 && m.bytes[my * w + mx - 3] < 128, sideR = mx < w - 3 && m.bytes[my * w + mx + 3] < 128
                    if !(up || sideL || sideR) { continue }
                    let p = view.map((Double(mx) + 0.5) / Double(w), (Double(my) + 0.5) / Double(h)), life = rnd(0.35, 0.8) * (up ? 1 : 0.7)
                    // Dans une image en miroir, ce qui est à gauche de la silhouette est à droite à l'écran.
                    let push: Double = (sideL ? -8 : sideR ? 8 : 0) * (view.mirror ? -1 : 1)
                    spawn(Particle(x: p.x, y: p.y, vx: rnd(-6, 6) * u + push * u, vy: -rnd(22, 55) * u, life: life, max: life,
                                   size: u * rnd(2.2, 4.5) * lv, c: c, kind: 2, drag: 0.6, grav: 0))
                }
            }
        } else {
            for _ in 0..<n(6 * lv) {
                let a2 = rnd(TAU), life = rnd(0.4, 0.9)
                spawn(Particle(x: au.pos.x + cos(a2) * au.size * 1.1, y: au.pos.y + sin(a2) * au.size * 1.9, vx: rnd(-5, 5) * u, vy: -rnd(25, 60) * u,
                               life: life, max: life, size: u * rnd(2.5, 5) * lv, c: c, kind: 2, drag: 0.6, grav: 0))
            }
        }
        for _ in 0..<n(2 * lv) {
            let life = rnd(0.4, 0.9)
            spawn(Particle(x: au.pos.x + rnd(-1.6, 1.6) * au.size, y: au.pos.y + rnd(-0.5, 2) * au.size, vx: 0, vy: -rnd(40, 90) * u,
                           life: life, max: life, size: u * rnd(0.5, 0.9), c: c, kind: 1, drag: 0, grav: 0))
        }
    }

    private func drawShield(_ st: Engine) {
        let sh = st.shield, lv = sh.level
        if lv < 0.02 { return }
        let c = energyColor(key("shield")), R = sh.r * (0.85 + 0.15 * lv)
        stage.effect("shield", sh.pos.x, sh.pos.y, R * 1.3, R * 1.3, 0, min(1, lv * 1.25), c.main, c.deep, [sh.hit.x, sh.hit.y, sh.hit.age, lv], nil, nil)
    }

    private func drawBreath(_ st: Engine) {
        let br = st.breath, lv = br.level
        if lv < 0.02 { return }
        let c = energyColor(key("breath")), d = br.dir
        let L = clamp(br.size * 11, 42 * u, 88 * u) * (0.35 + 0.65 * lv), x0 = br.pos.x, y0 = br.pos.y
        stage.effect("fire", x0 + (d.x * L) / 2, y0 + (d.y * L) / 2, L / 2, L * 0.36, atan2(d.y, d.x), lv, c.main, c.deep, [], nil, nil)
        stage.effect("flare", x0, y0, br.size * 2.4, br.size * 2.4, 0, lv * 0.55, c.main, c.deep, [30, 1, 0, 0], nil, nil)
        for _ in 0..<n(3 * lv) {
            let f = rnd(0.05, 0.75), sp = rnd(-0.22, 0.22) * f * L, life = rnd(0.35, 0.8), v = L * rnd(0.8, 1.6)
            spawn(Particle(x: x0 + d.x * f * L - d.y * sp, y: y0 + d.y * f * L + d.x * sp, vx: d.x * v + rnd(-8, 8) * u, vy: d.y * v - rnd(5, 25) * u,
                           life: life, max: life, size: u * rnd(0.5, 1), c: c, kind: 1, drag: 1.6, grav: -30 * u))
        }
    }

    private func drawBlade(_ s: Slot) {
        let lv = s.blade, c = energyColor(key("slash")), d = s.twoDir
        let L = s.size * 3.3 * lv, x0 = s.twoTip.x - d.x * s.size * 0.25, y0 = s.twoTip.y - d.y * s.size * 0.25
        stage.effect("blade", x0 + (d.x * L) / 2, y0 + (d.y * L) / 2, L / 2, s.size * 1.1, atan2(d.y, d.x), lv, c.main, c.deep, [], nil, nil)
        for _ in 0..<n(0.7 * lv) {
            let f = rnd(0.1, 0.9), life = rnd(0.2, 0.45)
            spawn(Particle(x: x0 + d.x * L * f, y: y0 + d.y * L * f, vx: -d.y * rnd(-12, 12) * u, vy: d.x * rnd(-12, 12) * u - 4 * u,
                           life: life, max: life, size: u * 0.6, c: c, kind: 1, drag: 2, grav: 0))
        }
    }

    /// Les croissants en vol, et le trait que chacun a laissé dans l'air en quittant la lame.
    private func drawSlashes(_ st: Engine, _ dt: Double) {
        let c = energyColor(key("slash")), D = hypot(W, H)
        var kept: [Cut] = []
        for var q in cuts {
            q.life -= dt
            if q.life <= 0 { continue }
            let a = pow(q.life / q.max, 1.5), ang = atan2(q.dir.y, q.dir.x)
            stage.effect("ray", q.x + (q.dir.x * D) / 2, q.y + (q.dir.y * D) / 2, D / 2, 2.2 * u, ang, a, c.main, c.deep, [0, 0, 0, 0], nil, nil)
            kept.append(q)
        }
        cuts = kept
        for q in st.slashes {
            let hw = (q.size / 1.575) * (1 + 0.35 * min(1, q.life * 2.5)), ang = atan2(q.dir.y, q.dir.x)
            stage.effect("crescent", q.x - q.dir.x * hw * 0.26, q.y - q.dir.y * hw * 0.26, hw, hw, ang, 1, c.main, c.deep, [], nil, nil)
            for _ in 0..<n(2) {
                let side = rnd(-0.75, 0.75) * hw, life = rnd(0.15, 0.35)
                spawn(Particle(x: q.x - q.dir.y * side, y: q.y + q.dir.x * side, vx: -q.vx * 0.08, vy: -q.vy * 0.08, life: life, max: life,
                               size: u * 0.7, c: c, kind: 1, drag: 2, grav: 0))
            }
        }
    }

    // MARK: - Territoires, doubles, ailes

    /// Un territoire s'ouvre en cercle depuis les mains, jusqu'à couvrir l'image.
    private func opening(_ st: Engine) -> (tr: Territory, R: Double)? {
        let d = st.domain
        guard d.phase == "on", d.level > 0.003, let tr = TERR[d.kind] else { return nil }
        let e = d.reveal * d.reveal * (3 - 2 * d.reveal)
        let far = hypot(max(d.pos.x, W - d.pos.x), max(d.pos.y, H - d.pos.y))
        return (tr, u * 3 + e * (far + u * 16))
    }

    /// D'abord la pièce est noircie dans ce cercle, partout sauf sur la personne.
    private func drawVeil(_ st: Engine) {
        guard let o = opening(st) else { return }
        let d = st.domain
        stage.veil(color: o.tr.veil, alpha: (mask != nil ? 0.95 : 0.62) * d.level, x: d.pos.x, y: d.pos.y, radius: o.R)
    }

    /// Puis le décor s'allume par-dessus. Tant que le sceau est tenu, l'énergie se rassemble au bout des doigts.
    private func drawTerritory(_ st: Engine) {
        let d = st.domain
        if d.phase == "charge" {
            guard let tr = TERR[d.kind] else { return }
            let c = energyColor(key(tr.tech)), r = u * (1.5 + 4.5 * d.charge) * (1 + 0.06 * sin(t * 30)), x = d.pos.x, y = d.pos.y
            list.shade(x, y, r * 2.2, 0.85)
            stage.effect("orb", x, y, r * 3, r * 3, 0, 1, c.main, c.deep, [1.8, 0.7, 1, 0], nil, nil)
            stage.effect("flare", x, y, r * 7, r * 7, t * 0.6, 0.25 + 0.5 * d.charge, c.main, c.deep, [70, 0, 0, 0], nil, nil)
            for _ in 0..<n(2 + 3 * d.charge) {
                let a = rnd(TAU), dist = u * rnd(14, 34), life = rnd(0.35, 0.6)
                spawn(Particle(x: x + cos(a) * dist, y: y + sin(a) * dist, vx: -sin(a) * dist, vy: cos(a) * dist, life: life, max: life,
                               size: u * rnd(0.5, 1), c: c, kind: 0, drag: 1, grav: 0, tx: x, ty: y, pull: dist * 14))
            }
            return
        }
        guard let o = opening(st) else { return }
        let c = energyColor(key(o.tr.tech))
        stage.effect(o.tr.shader, W / 2, H / 2, W / 2, H / 2, 0, d.level, c.main, c.deep, [d.pos.x, d.pos.y, o.R, u * 4], .bytes(255, 120, 190), nil)
    }

    /// Les doubles : la personne découpée dans l'image et reposée de chaque côté, la vraie devant.
    private func drawClones(_ source: MTLTexture?, _ st: Engine) {
        let cl = st.clones
        if cl.level <= 0.01 || mask == nil || source == nil {
            cloneUp = [false, false, false, false]
            if cl.level <= 0.01 { cloneX = [] }
            return
        }
        let px = st.body?.chest.x ?? cl.pos.x, py = st.body?.chest.y ?? H * 0.55, step = min(W * 0.22, H * 0.4)
        cloneX = []
        for (i, spot) in CLONE_SPOTS.enumerated() {
            let a = clamp((cl.t - spot.delay) / 0.2, 0, 1) * cl.level, cx = px + spot.n * step
            if a <= 0.01 { cloneUp[i] = false; continue }
            let at = Spot(x: cx, y: H - (H - py) * spot.sc, r: step * 0.9)
            cloneX.append(at)
            if !cloneUp[i] { cloneUp[i] = true; puff(at.x, at.y, at.r) }
            // Un double sur deux est retourné ; tous gardent les pieds au bas de l'image.
            let sx = (i % 2 == 1 ? -1 : 1) * spot.sc, sy = spot.sc
            let moved = viewCorners.map { SIMD2(cx + sx * ($0.x - px), H + sy * ($0.y - H)) }
            list.image(source, corners: moved, uv: viewUV, alpha: a, cut: 1, opaque: true)
        }
        list.image(source, corners: viewCorners, uv: viewUV, alpha: cl.level, cut: 1, opaque: true)
    }

    private func puff(_ x: Double, _ y: Double, _ r: Double) {
        let c = energyColor("ombre")
        for _ in 0..<n(18) {
            let a = rnd(TAU), d = rnd(0, r * 0.5), life = rnd(0.35, 0.8), v = r * rnd(0.3, 1.1)
            spawn(Particle(x: x + cos(a) * d * 0.6, y: y + sin(a) * d * 1.4, vx: cos(a) * v, vy: sin(a) * v - r * 0.3, life: life, max: life,
                           size: r * rnd(0.35, 0.7), c: c, kind: 3, drag: 2.5, grav: 0))
        }
    }

    /// Des ailes de lumière dans le dos : trois rangs de plumes pendus à un bord d'attaque qui monte de l'omoplate et
    /// file jusqu'à la pointe. Dessinées plume par plume, le corps retiré, puis nimbées d'un halo.
    private func drawWings(_ st: Engine) {
        let wg = st.wings, lv = wg.level
        if lv < 0.02 { return }
        let c = energyColor(key("wings")), g = stage.wings
        let open = lv * lv * (3 - 2 * lv), S = wg.span, flap = sin(t * 1.9) * 0.07 * open
        let P1 = Vec(x: 0.2, y: -0.5 - flap * 0.5), P2 = Vec(x: lerp(0.3, 0.88, open), y: lerp(-0.1, -0.42, open) - flap)
        func bone(_ q: Double) -> Vec {
            Vec(x: 2 * q * (1 - q) * P1.x + q * q * P2.x, y: 2 * q * (1 - q) * P1.y + q * q * P2.y)
        }
        g.featherColors(main: c.main, deep: c.deep)
        var shafts: [(SIMD2<Double>, SIMD2<Double>, Double)] = []
        for side in [-1.0, 1.0] {
            let root = side < 0 ? wg.l : wg.r
            func feather(_ q: Double, _ len: Double, _ wid: Double, _ bright: Double, _ i: Double, _ lean: Double) {
                let B = bone(q)
                // Le sens où elle pend : droit vers le bas près du corps, presque à l'horizontale à la pointe.
                let hang = lerp(1.75, lerp(1.25, 0.16, open), pow(q, 1.5))
                let ang = hang + lean + flap * (0.6 + q) + 0.035 * sin(t * 2.3 + i * 0.7)
                let ux = side * cos(ang), uy = sin(ang), nx = -uy, ny = ux
                let bx = root.x + side * B.x * S, by = root.y + B.y * S, L = len * S * (0.5 + 0.5 * open), Wd = wid * S
                let tx = bx + ux * L, ty = by + uy * L
                let a = bright * lv * (0.72 + 0.28 * sin(t * 3.2 - q * 7))
                g.feather(base: SIMD2(bx, by), tip: SIMD2(tx, ty),
                          c1: SIMD2(bx + ux * L * 0.2 + nx * Wd * 1.25, by + uy * L * 0.2 + ny * Wd * 1.25),
                          c2: SIMD2(bx + ux * L * 0.8 + nx * Wd * 1.1, by + uy * L * 0.8 + ny * Wd * 1.1),
                          d1: SIMD2(bx + ux * L * 0.2 - nx * Wd * 0.9, by + uy * L * 0.2 - ny * Wd * 0.9),
                          d2: SIMD2(bx + ux * L * 0.8 - nx * Wd * 0.9, by + uy * L * 0.8 - ny * Wd * 0.9), alpha: a)
                shafts.append((SIMD2(bx, by), SIMD2(bx + ux * L * 0.93, by + uy * L * 0.93), 0.45 * a))
            }
            for i in 0..<15 { let q = 0.1 + 0.9 * (Double(i) / 14); feather(q, 0.3 + 0.42 * min(1, q / 0.9), 0.05 + 0.022 * q, 1, Double(i), 0) }
            for i in 0..<11 { let q = 0.08 + 0.86 * (Double(i) / 10); feather(q, 0.16 + 0.19 * q, 0.045 + 0.018 * q, 0.8, Double(i + 20), -0.1) }
            for i in 0..<8 { let q = 0.1 + 0.8 * (Double(i) / 7); feather(q, 0.08 + 0.08 * q, 0.04, 0.7, Double(i + 40), -0.18) }
            for _ in 0..<n(0.9 * lv) {
                let life = rnd(0.8, 1.6)
                spawn(Particle(x: root.x + side * rnd(0.15, 1.15) * S, y: root.y + rnd(-0.4, 0.5) * S, vx: rnd(-3, 3) * u, vy: rnd(4, 12) * u,
                               life: life, max: life, size: u * rnd(0.5, 1.2), c: c, kind: 0, drag: 0.3, grav: 0))
            }
        }
        for s in shafts { g.line(s.0.x, s.0.y, s.1.x, s.1.y, width: max(1, u * 0.13), .white, s.2, light: true) }
        // Le bord d'attaque.
        for side in [-1.0, 1.0] {
            let root = side < 0 ? wg.l : wg.r
            var pts: [Double] = []
            for i in 0...16 {
                let q = Double(i) / 16, B = bone(q)
                pts.append(root.x + side * B.x * S); pts.append(root.y + B.y * S)
            }
            g.stroke(pts, width: u * 1.5, c.main, 0.2 * lv)
            g.stroke(pts, width: u * 0.32, .white, 0.5 * lv)
        }
        if mask != nil { g.image(nil, corners: viewCorners, uv: viewUV, cut: 2) }
        stage.composeWings(bloom: 0.55)
    }

    // MARK: - Par-dessus tout

    /// Le sceau qu'on vient de faire, tamponné dans l'air là où sont les mains.
    private func drawStamps(_ dt: Double) {
        var kept: [Stamp] = []
        for var q in stamps {
            q.life -= dt
            if q.life <= 0 { continue }
            kept.append(q)
            let k = 1 - q.life / q.max, r = u * (8 + 3.5 * k), sc = k < 0.1 ? lerp(1.6, 1, k / 0.1) : 1
            let a = (q.life < 0.3 ? q.life / 0.3 : 1) * min(1, k / 0.06), c = energyColor(q.key).main
            list.ring(q.x, q.y, r * sc, width: max(1.5, u * 0.55) * sc, c, a, light: false)
            list.ring(q.x, q.y, r * 1.22 * sc, width: max(1, u * 0.3) * sc, c, a, light: false, dash: (u * 1.6 * sc, u * 1.1 * sc), rot: t * 1.4)
            // Le signe est tracé une fois à une taille fixe, puis mis à l'échelle : il grandit sans être retracé.
            let ref = (u * 12).rounded()
            if let img = stage.text(q.s, size: ref, fill: .white, outline: ref * 0.2 / 1.15) {
                let k2 = r * 1.15 / ref * sc
                list.image(img.texture, corners: quad(q.x, q.y + r * 0.04 * sc, img.w * k2, img.h * k2, 0), alpha: a)
            }
        }
        stamps = kept
    }

    private func drawRings(_ dt: Double) {
        var kept: [Ring] = []
        for var r in rings {
            r.life -= dt
            if r.life <= 0 { continue }
            r.r += r.vr * dt; r.vr *= exp(-dt * 2.5)
            let k = r.life / r.max
            list.ring(r.x, r.y, r.r, width: max(1, r.lw * u * (0.4 + k)), r.c.main, k, light: true)
            kept.append(r)
        }
        rings = kept
    }

    private func drawParticles(_ dt: Double) {
        var i = ps.count - 1
        while i >= 0 {
            var p = ps[i]
            p.life -= dt
            if p.pull != 0 {
                let dx = p.tx - p.x, dy = p.ty - p.y, d = orOne(hypot(dx, dy))
                p.vx += (dx / d) * p.pull * dt; p.vy += (dy / d) * p.pull * dt
                if d < (p.stop != 0 ? p.stop : p.size * 2) { p.life = 0 }
            }
            if p.life <= 0 {
                ps[i] = ps[ps.count - 1]; ps.removeLast(); i -= 1
                continue
            }
            let dr = exp(-p.drag * dt)
            p.vx *= dr; p.vy = p.vy * dr + p.grav * dt
            p.x += p.vx * dt; p.y += p.vy * dt
            ps[i] = p
            let k = p.life / p.max
            if p.kind == 1 {
                list.line(p.x, p.y, p.x - p.vx * 0.035, p.y - p.vy * 0.035, width: max(1, p.size * 0.45), p.c.main, min(1, k * 1.6), light: true)
            } else {
                let sz = p.kind == 3 ? p.size * (1.6 - 0.9 * k) : p.kind == 2 ? p.size * (0.35 + 0.9 * k) : p.size * (0.5 + 0.5 * k)
                let a = min(1, p.kind == 3 ? k * 0.5 : p.kind == 2 ? k * 0.9 : k * 2)
                list.glow(p.c.main, p.c.deep, p.x, p.y, sz, a)
            }
            i -= 1
        }
    }

    /// Les traits de concentration du manga, qui convergent vers l'action.
    private func drawLines() {
        let I = min(1, lines), f = focus, seed = (t * 20).rounded(.down), D = hypot(W, H)
        let count = Int((64 * I).rounded())
        for i in 0..<count {
            let fi = Double(i)
            let a = hash1(seed * 13 + fi * 3.1) * TAU, wv = 0.004 + 0.013 * hash1(seed + fi * 5.3)
            let r0 = D * (0.26 + 0.3 * hash1(seed * 7 + fi)) * (1.2 - 0.4 * I)
            let alpha = (0.3 + 0.55 * hash1(fi + seed * 2)) * I
            let col: RGB = hash1(fi * 9 + seed) < 0.12 ? .ink : .white
            list.tri(SIMD2(f.x + cos(a) * r0, f.y + sin(a) * r0),
                     SIMD2(f.x + cos(a - wv) * D * 1.3, f.y + sin(a - wv) * D * 1.3),
                     SIMD2(f.x + cos(a + wv) * D * 1.3, f.y + sin(a + wv) * D * 1.3), col, alpha)
        }
    }

    /// Les quatre coins (haut gauche, haut droit, bas gauche, bas droit) d'un rectangle centré, tourné de `rot`.
    private func quad(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double, _ rot: Double) -> [SIMD2<Double>] {
        let c = cos(rot), s = sin(rot), hw = w / 2, hh = h / 2
        func at(_ x: Double, _ y: Double) -> SIMD2<Double> { SIMD2(cx + x * c - y * s, cy + x * s + y * c) }
        return [at(-hw, -hh), at(hw, -hh), at(-hw, hh), at(hw, hh)]
    }

    private func drawTexts(_ dt: Double) {
        var kept: [Kana] = []
        for var q in texts {
            q.life -= dt
            if q.life <= 0 { continue }
            kept.append(q)
            let k = 1 - q.life / q.max, sc = k < 0.12 ? lerp(1.7, 1, k / 0.12) : 1 + k * 0.1
            let fill: RGB = q.key == "white" ? .white : energyColor(q.key).main
            guard let img = stage.text(q.s, size: q.size, fill: fill, outline: q.size * 0.24) else { continue }
            list.image(img.texture, corners: quad(q.x, q.y - k * q.size * 0.4, img.w * sc, img.h * sc, q.rot),
                       alpha: q.life < 0.3 ? q.life / 0.3 : 1)
        }
        texts = kept
    }

    /// Le suivi, pour qui veut le voir : le corps en pointillé, les mains en traits et en points.
    private func drawSkeleton(_ st: Engine, _ pose: PoseInput?) {
        let lw = max(1.5, u * 0.35)
        if let pts = pose?.pts, pts.count >= 25 {
            for (a, b) in BODY_LINKS {
                if pts[a].v < 0.5 || pts[b].v < 0.5 { continue }
                let dx = pts[b].x - pts[a].x, dy = pts[b].y - pts[a].y, len = hypot(dx, dy)
                if len < 1 { continue }
                var at = 0.0
                while at < len {
                    let e = min(len, at + u)
                    list.line(pts[a].x + dx * at / len, pts[a].y + dy * at / len, pts[a].x + dx * e / len, pts[a].y + dy * e / len,
                              width: lw, .white, 0.45, light: false)
                    at += 2 * u
                }
            }
        }
        for s in st.slots {
            guard s.present, let pts = s.pts, pts.count >= 21 else { continue }
            for (a, b) in HAND_LINKS { list.line(pts[a].x, pts[a].y, pts[b].x, pts[b].y, width: lw, .white, 0.85, light: false) }
            for p in pts { list.dot(p.x, p.y, max(2, u * 0.45), .bytes(255, 61, 46), 1) }
        }
    }

    /// Le nom de la technique, en bas à gauche, dans un cartouche penché.
    private func drawBanner(_ st: Engine, _ dt: Double, _ opt: Options) {
        if let label = st.label { bannerId = label; bannerLinger = 0.7 } else { bannerLinger -= dt }
        bannerK = lerp(bannerK, bannerLinger > 0 ? 1 : 0, ease(dt, 0.07))
        guard bannerK >= 0.01, let id = bannerId, let tech = TECH_BY_ID[id] else { return }
        let c = energyColor(key(id)).main
        let fs = clamp(min(W, H) * 0.052, 17, 46).rounded(), m = max(14, min(W, H) * 0.035)
        guard let img = stage.text(L(tech.name), size: fs, fill: .paper, outline: 0) else { return }
        let left = m + opt.insetLeft
        let tw = img.w - 2 * img.pad, bh = fs * 1.8, sk = bh * 0.3, bw = min(tw + fs * 2.1, W - left - m - sk)
        let x = lerp(-bw - sk - 10, left, bannerK), y = H - m - opt.insetBottom - bh - fs * 0.75
        func slant(_ x0: Double, _ wd: Double, _ y0: Double, _ hh: Double) -> [SIMD2<Double>] {
            let k0 = sk * (hh / bh)
            return [SIMD2(x0 + k0, y0), SIMD2(x0 + wd + k0, y0), SIMD2(x0 + wd, y0 + hh), SIMD2(x0, y0 + hh)]
        }
        let box = slant(x, bw, y, bh)
        list.quad(box[0], box[1], box[2], box[3], .ink, 0.9)
        list.stroke(box.flatMap { [$0.x, $0.y] }, width: max(2, fs * 0.07), .paper, 1, light: false, closed: true)
        let mark = slant(x + fs * 0.28, fs * 0.3, y + bh * 0.2, bh * 0.6)
        list.quad(mark[0], mark[1], mark[2], mark[3], c, 1)
        // Le nom, coupé net au bord du cartouche s'il est trop long.
        let tx = x + fs * 1.15 - img.pad, room = x + bw + sk - tx, shown = min(img.w, max(0, room)), part = shown / img.w
        let ty = y + bh / 2 + fs * 0.04 - img.h / 2
        if shown > 1 {
            list.image(img.texture, corners: [SIMD2(tx, ty), SIMD2(tx + shown, ty), SIMD2(tx, ty + img.h), SIMD2(tx + shown, ty + img.h)],
                       uv: [SIMD2(0, 0), SIMD2(part, 0), SIMD2(0, 1), SIMD2(part, 1)])
        }
        if let gauge = st.gauge {
            let gy = y + bh + fs * 0.28, gh = fs * 0.34, gw = bw * 0.86
            list.rect(x: x, y: gy, w: gw, h: gh, .ink, 0.85)
            let full = gauge >= 0.999
            list.rect(x: x, y: gy, w: gw * clamp(gauge, 0, 1), h: gh, full && sin(t * 22) > 0 ? .white : c, 1)
            list.stroke([x, gy, x + gw, gy, x + gw, gy + gh, x, gy + gh], width: max(1.5, fs * 0.045), .paper, 1, light: false, closed: true)
        }
    }
}

import Foundation

// Lit les mains suivies (et le corps, quand on le voit) et en fait des techniques.
// Logique pure : aucun dessin. Les positions sont en pixels de la scène.

struct Tech {
    let id: String
    let name: String
    let color: String
    let how: String
}

let TECHS: [Tech] = [
    Tech(id: "wave", name: "VAGUE D'ÉNERGIE", color: "azur",
         how: "Rapproche tes deux mains pour charger, puis pousse d’un coup sec."),
    Tech(id: "orb", name: "ORBE TOURBILLON", color: "azur",
         how: "Ouvre une main, doigts tendus. Un geste vif lance l’orbe."),
    Tech(id: "fusion", name: "FUSION VIOLETTE", color: "violet",
         how: "Un orbe dans chaque main : un bleu, un rouge. Rapproche-les, ils fusionnent. Puis pousse."),
    Tech(id: "fist", name: "POING FOUDRE", color: "foudre",
         how: "Serre le poing. Frappe vers la caméra pour l’onde de choc."),
    Tech(id: "ray", name: "RAYON PERÇANT", color: "rose",
         how: "Tends l’index seul : le rayon suit ton doigt."),
    Tech(id: "aura", name: "AURA ARDENTE", color: "or",
         how: "Serre les deux poings, bras écartés, et tiens la pose."),
    Tech(id: "sun", name: "ASTRE GÉANT", color: "braise",
         how: "Lève les deux mains ouvertes au-dessus de la tête, puis abats-les."),
    Tech(id: "breath", name: "SOUFFLE DU DRAGON", color: "braise",
         how: "Porte ton poing devant la bouche : les flammes partent du côté de ta main."),
    Tech(id: "shield", name: "BOUCLIER PRISME", color: "jade",
         how: "Croise les avant-bras devant toi et tiens la garde."),
    Tech(id: "slash", name: "CROISSANT TRANCHANT", color: "glace",
         how: "Tends l’index et le majeur : une lame apparaît. Un coup sec lance le croissant."),
    Tech(id: "wings", name: "AILES CÉLESTES", color: "nacre",
         how: "Écarte grand les bras, mains ouvertes, et tiens la pose."),
    Tech(id: "terr-nuit", name: "NUIT ASTRALE", color: "nuit",
         how: "Territoire. Mudra à une main : index et majeur dressés devant la poitrine, sans bouger. Le décor devient un ciel étoilé."),
    Tech(id: "terr-braise", name: "PLAINE DE BRAISES", color: "braise",
         how: "Territoire. Mudra : mains jointes, les deux index dressés. Une terre de lave s’ouvre autour de toi."),
    Tech(id: "terr-abysse", name: "ABYSSE AZUR", color: "abysse",
         how: "Territoire. Mudra : paumes jointes devant la poitrine, doigts vers le haut. Tu plonges dans les profondeurs."),
    Tech(id: "clones", name: "DÉDOUBLEMENT", color: "ombre",
         how: "Mudra : croise l’index et le majeur d’une main sur ceux de l’autre. Tes doubles apparaissent."),
]
let TECH_BY_ID: [String: Tech] = Dictionary(uniqueKeysWithValues: TECHS.map { ($0.id, $0) })

// MARK: - Points et petits calculs

struct Vec {
    var x: Double
    var y: Double
}

struct Vec3 {
    var x: Double
    var y: Double
    var z: Double
}

func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
func ease(_ dt: Double, _ tau: Double) -> Double { 1 - exp(-dt / tau) }
func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }
func d2(_ a: Vec, _ b: Vec) -> Double { hypot(a.x - b.x, a.y - b.y) }
func d3(_ a: Vec3, _ b: Vec3) -> Double {
    let x = a.x - b.x, y = a.y - b.y, z = a.z - b.z
    return (x * x + y * y + z * z).squareRoot()
}
func mid(_ a: Vec, _ b: Vec) -> Vec { Vec(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
func norm(_ v: Vec) -> Vec {
    let l = orOne(hypot(v.x, v.y))
    return Vec(x: v.x / l, y: v.y / l)
}
/// Une longueur nulle (ou indéfinie) compte pour 1 : on divise sans crainte.
func orOne(_ v: Double) -> Double { v == 0 || v.isNaN ? 1 : v }

// MARK: - Ce qui entre : une image du suivi

struct HandSign {
    var name: String
    var score: Double
}

/// Une main : 21 points à l'écran, et les mêmes en mètres quand le suivi les donne.
struct HandInput {
    var pts: [Vec]
    var world: [Vec3]?
    var sign: HandSign?
}

struct PosePoint {
    var x: Double
    var y: Double
    var v: Double
}

/// Le corps : 33 points, dans l'ordre de MediaPipe Pose.
struct PoseInput {
    var pts: [PosePoint]
}

/// La silhouette qui accompagne l'image : ici seulement sa taille, le dessin est fait ailleurs.
struct MaskInput {
    var w: Int
    var h: Int
}

struct FrameInput {
    var W: Double
    var H: Double
    var fresh: Bool
    var dtDet: Double
    var hands: [HandInput]
    var pose: PoseInput?
    var mask: MaskInput?
}

// MARK: - Forme de la main

/// À quel point chaque doigt est tendu (index → auriculaire) : 1 = tendu, ~0,35 = replié dans le poing.
func fingerRatios(_ w: [Vec3]) -> [Double] {
    var out: [Double] = []
    for m in [5, 9, 13, 17] {
        let chain = d3(w[m], w[m + 1]) + d3(w[m + 1], w[m + 2]) + d3(w[m + 2], w[m + 3])
        out.append(chain > 1e-9 ? d3(w[m], w[m + 3]) / chain : 1)
    }
    return out
}

func classify(_ r: [Double]) -> String {
    var ext = 0, curl = 0
    for v in r { if v > 0.82 { ext += 1 } else if v < 0.64 { curl += 1 } }
    if ext == 4 || (ext == 3 && curl == 0) { return "open" }
    if curl == 4 || (curl == 3 && ext == 0) { return "fist" }
    if r[0] > 0.84 && r[1] > 0.84 && max(r[2], r[3]) < 0.74 { return "two" }
    if r[0] > 0.84 && max(r[1], r[2], r[3]) < 0.74 { return "point" }
    return "other"
}

// Les signes du réseau entraîné, dans les mots de ce moteur. Un pouce levé ou baissé est un poing ici.
private let SIGNS: [String: String] = [
    "Closed_Fist": "fist", "Open_Palm": "open", "Pointing_Up": "point", "Victory": "two",
    "Thumb_Up": "fist", "Thumb_Down": "fist",
]

/// Deux lectures de la même main : la géométrie des doigts, et celle du réseau (absente dans la démo).
/// Le réseau tranche les cas que la géométrie laisse ouverts ; contre une lecture nette, il doit être très sûr.
/// Il connaît moins de poses que la géométrie : son silence ne décide de rien.
func fuse(_ geo: String, _ sign: HandSign?) -> String {
    guard let sign = sign, sign.score >= 0.55, let named = SIGNS[sign.name] else { return geo }
    if named == geo { return geo }
    if geo == "other" { return named }
    return sign.score >= 0.8 ? named : geo
}

// MARK: - Une main suivie

final class Slot {
    var present = false
    var seen = -9.0
    var born = 0.0
    var pts: [Vec]? = nil
    var world: [Vec3]? = nil
    var sign: HandSign? = nil
    var palm = Vec(x: 0, y: 0)
    var rawPalm = Vec(x: 0, y: 0)
    var size = 60.0
    var sizeSlow = 60.0
    var growth = 1.0
    var vel = Vec(x: 0, y: 0)
    var speed = 0.0
    var shape = "other"
    var cand = "other"
    var candT = 0.0
    var shapeT = 0.0
    var lift = 0.0
    var orb = 0.0
    var fist = 0.0
    var ray = 0.0
    var orbSeen = -9.0
    var hue: String? = nil
    var orbPos = Vec(x: 0, y: 0)
    var tip = Vec(x: 0, y: 0)
    var rayDir = Vec(x: 0, y: -1)
    var rayFlat = 1.0
    var blade = 0.0
    var twoDir = Vec(x: 0, y: -1)
    var twoTip = Vec(x: 0, y: 0)
    var cool = 0.0
    var punchCool = 0.0
    var slashCool = 0.0

    init() { clear() }

    func clear() {
        present = false; seen = -9; born = 0
        pts = nil; world = nil; sign = nil
        palm = Vec(x: 0, y: 0); rawPalm = Vec(x: 0, y: 0)
        size = 60; sizeSlow = 60; growth = 1
        vel = Vec(x: 0, y: 0); speed = 0
        shape = "other"; cand = "other"; candT = 0; shapeT = 0
        lift = 0
        orb = 0; fist = 0; ray = 0; orbSeen = -9; hue = nil
        orbPos = Vec(x: 0, y: 0); tip = Vec(x: 0, y: 0)
        rayDir = Vec(x: 0, y: -1); rayFlat = 1
        blade = 0; twoDir = Vec(x: 0, y: -1); twoTip = Vec(x: 0, y: 0)
        cool = 0; punchCool = 0; slashCool = 0
    }

    func feed(_ h: HandInput, _ dt: Double, _ t: Double) {
        let p = h.pts
        let raw = Vec(
            x: (p[0].x + p[5].x + p[9].x + p[13].x + p[17].x) / 5,
            y: (p[0].y + p[5].y + p[9].y + p[13].y + p[17].y) / 5
        )
        let rawSize = max(d2(p[0], p[9]), 1.25 * d2(p[5], p[17]), 1)
        let fresh = !present
        if fresh {
            born = t; pts = p.map { Vec(x: $0.x, y: $0.y) }
            palm = raw; size = rawSize; sizeSlow = rawSize; vel = Vec(x: 0, y: 0)
            self.shape = "other"; cand = "other"; candT = 0; shapeT = 0
        } else {
            let k = ease(dt, 0.03)
            for i in 0..<21 {
                pts![i].x = lerp(pts![i].x, p[i].x, k)
                pts![i].y = lerp(pts![i].y, p[i].y, k)
            }
            let kv = ease(dt, 0.06)
            vel.x = lerp(vel.x, (raw.x - rawPalm.x) / dt, kv)
            vel.y = lerp(vel.y, (raw.y - rawPalm.y) / dt, kv)
            palm.x = lerp(palm.x, raw.x, k)
            palm.y = lerp(palm.y, raw.y, k)
            size = lerp(size, rawSize, ease(dt, 0.08))
            sizeSlow = lerp(sizeSlow, rawSize, ease(dt, 0.7))
        }
        rawPalm = raw
        world = h.world
        growth = size / sizeSlow
        speed = hypot(vel.x, vel.y) / size
        present = true; seen = t

        // La forme de la main, tenue un instant avant de compter : une image bruitée ne change rien.
        let src: [Vec3] = h.world ?? p.map { Vec3(x: $0.x, y: $0.y, z: 0) }
        let shape = fuse(classify(fingerRatios(src)), h.sign)
        sign = h.sign
        if shape == cand { candT += dt } else { cand = shape; candT = 0 }
        let need = shape == "other" ? 0.18 : 0.09
        if cand != self.shape && (fresh || candT >= need) { self.shape = cand; shapeT = 0 }
        else { shapeT += dt }

        // À quel point la main est à plat (0 = doigts en haut ou en bas, 1 = à l'horizontale) :
        // soulève l'orbe au-dessus d'une paume tenue à plat.
        let a = src[0], b = src[9]
        let len = orOne(d3(a, b))
        lift = lerp(lift, 1 - abs((b.y - a.y) / len), fresh ? 1 : ease(dt, 0.1))

        // `tip` suit pts[8] : les points ne bougent qu'ici, la copie reste donc juste jusqu'au prochain appel.
        let tip = pts![8], base = pts![5]
        let fl = d2(tip, base)
        self.tip = tip
        rayFlat = clamp(fl / (size * 0.75), 0, 1)
        if fl > 1 {
            let nd = Vec(x: (tip.x - base.x) / fl, y: (tip.y - base.y) / fl)
            let kd = fresh ? 1 : ease(dt, 0.05)
            rayDir = norm(Vec(x: lerp(rayDir.x, nd.x, kd), y: lerp(rayDir.y, nd.y, kd)))
        }
        // Index et majeur ensemble : où ils finissent, et vers où ils pointent.
        let tip2 = mid(pts![8], pts![12]), base2 = mid(pts![5], pts![9])
        let l2 = d2(tip2, base2)
        twoTip = tip2
        if l2 > 1 {
            let nd = Vec(x: (tip2.x - base2.x) / l2, y: (tip2.y - base2.y) / l2)
            let kd = fresh ? 1 : ease(dt, 0.05)
            twoDir = norm(Vec(x: lerp(twoDir.x, nd.x, kd), y: lerp(twoDir.y, nd.y, kd)))
        }
    }
}

// MARK: - États des techniques

final class WaveState {
    var phase = "idle"
    var charge = 0.0
    var near = 0.0
    var cool = 0.0
    var lost = 0.0
    var full = 0.0
    var pos = Vec(x: 0, y: 0)
    var size = 60.0
    var vel = Vec(x: 0, y: 0)
    var growth = 1.0
    var relVel = Vec(x: 0, y: 0)
    var relSpeed = 0.0
    var pushed = false
    var fireT = 0.0
    var fireDur = 0.0
    var decided = false
    var frontal = true
    var dir = Vec(x: 1, y: 0)
    var env = 0.0
    var power = 0.0
    var fusion = false
    var age = 0.0
}

final class AuraState {
    var on = false
    var level = 0.0
    var hold = 0.0
    var off = 0.0
    var pos = Vec(x: 0, y: 0)
    var size = 80.0
}

final class SunState {
    var phase = "idle"
    var level = 0.0
    var hold = 0.0
    var lost = 0.0
    var cool = 0.0
    var size = 60.0
    var pos = Vec(x: 0, y: 0)
    var r = 0.0
    var throwT = 0.0
    var from: Vec? = nil
    var to: Vec? = nil
    var r0 = 0.0
}

final class BreathState {
    var on = false
    var level = 0.0
    var hold = 0.0
    var off = 9.0
    var hand: Slot? = nil
    var pos = Vec(x: 0, y: 0)
    var dir = Vec(x: -1, y: 0)
    var size = 60.0
}

/// Un impact sur le bouclier : position en rayons du bouclier, et son âge en secondes.
struct ShieldHit {
    var x: Double
    var y: Double
    var age: Double
}

final class ShieldState {
    var on = false
    var level = 0.0
    var hold = 0.0
    var off = 9.0
    var pos = Vec(x: 0, y: 0)
    var r = 120.0
    var hit = ShieldHit(x: 0, y: 0, age: 9)
    var hitT = 0.0
}

final class WingsState {
    var on = false
    var level = 0.0
    var hold = 0.0
    var off = 9.0
    var l = Vec(x: 0, y: 0)
    var r = Vec(x: 0, y: 0)
    var span = 200.0
}

final class SealState {
    var id: String? = nil
    var hold = 0.0
    var lost = 9.0
    var pos = Vec(x: 0, y: 0)
    var hands: [Slot] = []
}

final class DomainState {
    var phase = "idle"
    var kind = "nuit"
    var level = 0.0
    var reveal = 0.0
    var charge = 0.0
    var lost = 0.0
    var t = 0.0
    var cool = 0.0
    var pos = Vec(x: 0, y: 0)
}

final class ClonesState {
    var on = false
    var level = 0.0
    var t = 0.0
    var cool = 0.0
    var pos = Vec(x: 0, y: 0)
}

/// Un orbe lancé.
final class Shot {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var r: Double
    var life: Double
    var hue: String?
    init(x: Double, y: Double, vx: Double, vy: Double, r: Double, life: Double, hue: String?) {
        self.x = x; self.y = y; self.vx = vx; self.vy = vy; self.r = r; self.life = life; self.hue = hue
    }
}

/// Un croissant parti de la lame.
final class Slash {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var dir: Vec
    var size: Double
    var life: Double
    init(x: Double, y: Double, vx: Double, vy: Double, dir: Vec, size: Double, life: Double) {
        self.x = x; self.y = y; self.vx = vx; self.vy = vy; self.dir = dir; self.size = size; self.life = life
    }
}

/// Ce qu'on a lu du corps à la dernière image où il était visible.
final class BodyReading {
    var chest: Vec
    var nose: Vec
    var sw: Double
    var hips: Vec?
    var mouth: Vec?
    var sh: [Vec]
    var wr: [Vec]?
    var seen: Double
    init(chest: Vec, nose: Vec, sw: Double, hips: Vec?, mouth: Vec?, sh: [Vec], wr: [Vec]?, seen: Double) {
        self.chest = chest; self.nose = nose; self.sw = sw; self.hips = hips; self.mouth = mouth
        self.sh = sh; self.wr = wr; self.seen = seen
    }
}

/// Les deux mains vues ensemble à l'instant.
struct HandPair {
    let a: Slot
    let b: Slot
    let size: Double
    let mid: Vec
    let dist: Double
}

/// Le mudra en train d'être fait.
struct SealReading {
    let id: String
    let pos: Vec
    let hands: [Slot]
}

/// Un événement d'une image. Les champs qu'un type ne porte pas gardent leur valeur par défaut.
struct GestureEvent {
    var type: String
    var x: Double = 0
    var y: Double = 0
    var r: Double = 0
    var dir: Vec? = nil
    var span: Double = 0
    var kind: String? = nil
    var power: Double = 0
    var fusion: Bool = false
    var frontal: Bool = false
    var size: Double = 0
    var hue: String? = nil
}

// MARK: - Le moteur

final class Engine {
    let slots: [Slot] = [Slot(), Slot()]
    let wave = WaveState()
    let aura = AuraState()
    let sun = SunState()
    let breath = BreathState()
    let shield = ShieldState()
    let wings = WingsState()
    let seal = SealState()
    let domain = DomainState()
    let clones = ClonesState()
    var shots: [Shot] = []
    var slashes: [Slash] = []
    var events: [GestureEvent] = []
    var body: BodyReading? = nil
    var label: String? = nil
    var gauge: Double? = nil
    var t = 0.0
    var W = 1.0
    var H = 1.0
    /// Tous les tirages au hasard passent par ici : on peut le remplacer pour rejouer une séquence à l'identique.
    var rand: () -> Double = { Double.random(in: 0..<1) }

    init() {}

    func reset() {
        for s in slots { s.clear() }
        wave.phase = "idle"; wave.charge = 0; wave.env = 0; wave.near = 0
        aura.on = false; aura.level = 0; aura.hold = 0
        sun.phase = "idle"; sun.level = 0; sun.hold = 0
        breath.on = false; breath.level = 0; breath.hold = 0; breath.off = 9; breath.hand = nil
        shield.on = false; shield.level = 0; shield.hold = 0; shield.off = 9
        wings.on = false; wings.level = 0; wings.hold = 0; wings.off = 9
        seal.id = nil; seal.hold = 0; seal.lost = 9; seal.hands = []
        domain.phase = "idle"; domain.level = 0; domain.reveal = 0; domain.cool = 0
        clones.on = false; clones.level = 0; clones.t = 0; clones.cool = 0
        shots.removeAll(); slashes.removeAll()
        events.removeAll(); body = nil; label = nil; gauge = nil
    }

    func update(_ frame: FrameInput, _ dt: Double) {
        t += dt; W = frame.W; H = frame.H
        events.removeAll(keepingCapacity: true)
        if frame.fresh { track(frame); readBody(frame) }
        for s in slots {
            if s.present && t - s.seen > 0.3 { s.present = false }
            s.cool = max(0, s.cool - dt); s.punchCool = max(0, s.punchCool - dt); s.slashCool = max(0, s.slashCool - dt)
        }
        if let b = body, t - b.seen > 0.7 { body = nil }

        updateShield(dt)
        updateBreath(dt)
        updateSeals(dt)
        updateSun(dt)
        updateWave(dt)
        updateWings(dt)
        updateAura(dt)
        updateHands(dt)
        updateShots(dt)
        pickLabel()
    }

    /// Garde chaque main suivie dans la même case d'une image à l'autre.
    func track(_ frame: FrameInput) {
        let det = Array(frame.hands.prefix(2))
        let a = slots[0], b = slots[1]
        let dtDet = frame.dtDet == 0 || frame.dtDet.isNaN ? 0.033 : frame.dtDet
        let dt = max(dtDet, 0.008)
        let reach = max(W, H) * 0.45
        func cost(_ s: Slot, _ h: HandInput) -> Double {
            let c = Vec(x: (h.pts[0].x + h.pts[9].x) / 2, y: (h.pts[0].y + h.pts[9].y) / 2)
            return s.present ? d2(s.palm, c) : reach * 0.9
        }
        if det.count == 2 {
            let straight = cost(a, det[0]) + cost(b, det[1])
            let crossed = cost(a, det[1]) + cost(b, det[0])
            if straight <= crossed { a.feed(det[0], dt, t); b.feed(det[1], dt, t) }
            else { a.feed(det[1], dt, t); b.feed(det[0], dt, t) }
        } else if det.count == 1 {
            let ca = cost(a, det[0]), cb = cost(b, det[0])
            let s = ca <= cb ? a : b
            if s.present && min(ca, cb) > reach { s.present = false }
            s.feed(det[0], dt, t)
        }
    }

    func readBody(_ frame: FrameInput) {
        guard let p = frame.pose?.pts, p.count > 12, p[11].v > 0.5 && p[12].v > 0.5 else { return }
        func at(_ i: Int) -> Vec { Vec(x: p[i].x, y: p[i].y) }
        func vis(_ i: Int) -> Bool { i < p.count && p[i].v > 0.5 }
        let chest = mid(at(11), at(12))
        body = BodyReading(
            chest: chest, nose: at(0), sw: d2(at(11), at(12)),
            hips: vis(23) && vis(24) ? mid(at(23), at(24)) : nil,
            mouth: vis(9) && vis(10) ? mid(at(9), at(10)) : nil,
            sh: [at(11), at(12)],
            wr: vis(15) && vis(16) ? [at(15), at(16)] : nil,
            seen: t
        )
    }

    func headLine() -> Double {
        if let b = body { return b.nose.y - 0.15 * abs(b.chest.y - b.nose.y) }
        return H * 0.3
    }

    func pair() -> HandPair? {
        let a = slots[0], b = slots[1]
        // Les deux mains doivent avoir été vues à l'instant : une main sortie de l'image ne s'apparie pas.
        if !(a.present && b.present) || t - a.seen > 0.15 || t - b.seen > 0.15 { return nil }
        let size = (a.size + b.size) / 2
        return HandPair(a: a, b: b, size: size, mid: mid(a.palm, b.palm), dist: d2(a.palm, b.palm) / size)
    }

    // --- Bouclier prisme : avant-bras croisés devant la poitrine. Lu sur le corps : chaque poignet passé de l'autre côté.
    func updateShield(_ dt: Double) {
        let sh = shield, b = body
        var ok = false
        if let b = b, let w = b.wr, wave.phase != "fire", sun.phase == "idle" {
            let wl = w[0], wr = w[1], sl = b.sh[0], sr = b.sh[1]
            let side: Double = sl.x - sr.x < 0 ? -1 : 1
            let swapped = (wl.x - wr.x) * side < -0.22 * b.sw
            let across = (wl.x - b.chest.x) * (wr.x - b.chest.x) < 0
            let top = b.chest.y - 0.75 * b.sw, bottom = b.chest.y + 1.25 * b.sw
            let level = wl.y > top && wl.y < bottom && wr.y > top && wr.y < bottom
            let near = abs(wl.x - b.chest.x) < 0.95 * b.sw && abs(wr.x - b.chest.x) < 0.95 * b.sw
            ok = swapped && across && level && near
        }
        if ok { sh.hold += dt; sh.off = 0 } else { sh.off += dt; if sh.off > 0.3 { sh.hold = 0 } }
        let on = sh.hold > 0.25 && sh.off <= 0.3
        if let b = b {
            let k = sh.level < 0.05 ? 1 : ease(dt, 0.12)
            sh.pos.x = lerp(sh.pos.x, b.chest.x, k); sh.pos.y = lerp(sh.pos.y, b.chest.y + 0.2 * b.sw, k)
            sh.r = lerp(sh.r, b.sw * 1.7, k)
        }
        if on && !sh.on {
            // Une vague à peine commencée, c'étaient les bras qui se fermaient en garde.
            if wave.phase == "charge" && wave.charge < 0.4 { wave.phase = "idle"; wave.near = 0; wave.charge = 0 }
            sh.hitT = 0.7
            events.append(GestureEvent(type: "shield", x: sh.pos.x, y: sh.pos.y, r: sh.r))
        }
        if !on && sh.on {
            events.append(GestureEvent(type: "shield-off", x: sh.pos.x, y: sh.pos.y, r: sh.r))
            for s in slots { s.cool = max(s.cool, 0.5); s.punchCool = max(s.punchCool, 0.7) }
        }
        sh.on = on
        sh.level = lerp(sh.level, on ? 1 : 0, ease(dt, on ? 0.12 : 0.2))
        if sh.level < 0.01 && !on { sh.level = 0 }
        // De temps en temps quelque chose frappe le bouclier : une onde le parcourt.
        sh.hit.age += dt
        if on {
            sh.hitT -= dt
            if sh.hitT <= 0 {
                sh.hitT = 0.7 + rand() * 1.2
                let a = rand() * 6.283, d = rand().squareRoot() * 0.7
                sh.hit = ShieldHit(x: cos(a) * d, y: sin(a) * d, age: 0)
                events.append(GestureEvent(type: "shield-hit", x: sh.pos.x + sh.hit.x * sh.r, y: sh.pos.y + sh.hit.y * sh.r))
            }
        }
    }

    // --- Souffle du dragon : une main fermée tenue devant la bouche. Le feu part du côté où est la main.
    func updateBreath(_ dt: Double) {
        let br = breath, b = body
        var hand: Slot? = nil
        var best = 1.45
        if let b = b, let mouth = b.mouth, shield.hold <= 0, wave.phase == "idle", sun.phase == "idle" {
            for s in slots {
                if !s.present || !(s.shape == "fist" || s.shape == "other") { continue }
                let d = d2(s.palm, mouth) / s.size
                if d < best { best = d; hand = s }
            }
        }
        if let hand = hand { br.hold += dt; br.off = 0; br.hand = hand }
        else { br.off += dt; if br.off > 0.3 { br.hold = 0; br.hand = nil } }
        let on = br.hold > 0.28 && br.off <= 0.3
        if let hand = hand, let mouth = b?.mouth, let hp = hand.pts {
            let o = Vec(x: hand.palm.x - mouth.x, y: hand.palm.y - mouth.y)
            let ax = norm(Vec(x: hp[9].x - hp[0].x, y: hp[9].y - hp[0].y))
            // Surtout là où la main se tient par rapport à la bouche ; main en plein centre, le long de la main.
            let want = norm(Vec(x: o.x / hand.size + ax.x * 0.3, y: (o.y / hand.size + ax.y * 0.3) * 0.7))
            let k = br.level < 0.05 ? 1 : ease(dt, 0.15)
            br.dir = norm(Vec(x: lerp(br.dir.x, want.x, k), y: lerp(br.dir.y, want.y, k)))
            br.size = hand.size
            let reach = hypot(o.x, o.y) + hand.size * 0.55
            br.pos = Vec(x: mouth.x + br.dir.x * reach, y: mouth.y + br.dir.y * reach)
        }
        if on && !br.on { events.append(GestureEvent(type: "breath", x: br.pos.x, y: br.pos.y, dir: br.dir)) }
        br.on = on
        br.level = lerp(br.level, on ? 1 : 0, ease(dt, on ? 0.14 : 0.22))
        if br.level < 0.01 && !on { br.level = 0 }
    }

    // --- Ailes célestes : bras grands ouverts à hauteur d'épaules, mains ouvertes.
    func updateWings(_ dt: Double) {
        let wg = wings, pr = pair(), b = body
        var ok = false
        if let pr = pr, pr.a.shape != "fist", pr.b.shape != "fist", wave.phase == "idle", sun.phase == "idle", shield.hold <= 0 {
            let dx = abs(pr.a.palm.x - pr.b.palm.x), dy = abs(pr.a.palm.y - pr.b.palm.y)
            if let b = b {
                let head = headLine()
                ok = dx > 3.1 * b.sw && abs(pr.a.palm.y - b.chest.y) < b.sw && abs(pr.b.palm.y - b.chest.y) < b.sw
                    && min(pr.a.palm.y, pr.b.palm.y) > head
            } else { ok = pr.dist > 7.5 && dy < 2.5 * pr.size }
            if !wg.on { ok = ok && pr.a.shape == "open" && pr.b.shape == "open" }
        }
        if ok { wg.hold += dt; wg.off = 0 } else { wg.off += dt; if wg.off > 0.4 { wg.hold = 0 } }
        let on = wg.hold > 0.35 && wg.off <= 0.4
        // Les ailes prennent racine entre les omoplates, un peu en dedans de chaque épaule.
        if let b = b {
            let s1 = b.sh[0], s2 = b.sh[1], left = s1.x <= s2.x ? s1 : s2, right = s1.x <= s2.x ? s2 : s1
            let k = wg.level < 0.05 ? 1 : ease(dt, 0.08)
            func root(_ q: Vec) -> Vec { Vec(x: lerp(q.x, b.chest.x, 0.45), y: q.y + 0.12 * b.sw) }
            let l = root(left), r = root(right)
            wg.l.x = lerp(wg.l.x, l.x, k); wg.l.y = lerp(wg.l.y, l.y, k)
            wg.r.x = lerp(wg.r.x, r.x, k); wg.r.y = lerp(wg.r.y, r.y, k)
            wg.span = lerp(wg.span, b.sw * 2.5, k)
        } else if let pr = pr {
            wg.l = Vec(x: pr.mid.x - pr.size * 0.6, y: pr.mid.y); wg.r = Vec(x: pr.mid.x + pr.size * 0.6, y: pr.mid.y)
            wg.span = pr.dist * pr.size * 0.5
        }
        if on && !wg.on { events.append(GestureEvent(type: "wings", x: (wg.l.x + wg.r.x) / 2, y: wg.l.y, span: wg.span)) }
        wg.on = on
        wg.level = lerp(wg.level, on ? 1 : 0, ease(dt, on ? 0.35 : 0.3))
        if wg.level < 0.01 && !on { wg.level = 0 }
    }

    // --- Mudras : un sceau des mains tenu immobile devant la poitrine. Lequel est fait à l'instant, s'il y en a un.
    //  nuit    une main, index et majeur dressés
    //  braise  mains jointes, les deux index dressés
    //  abysse  paumes pressées l'une contre l'autre, doigts vers le haut
    //  clones  index et majeur d'une main posés en travers de ceux de l'autre
    func readSeal() -> SealReading? {
        let b = body, pr = pair(), live = slots.filter { $0.present }
        if live.isEmpty || live.contains(where: { $0.speed > 2.6 }) { return nil }
        func up(_ s: Slot) -> Bool { s.pts![9].y < s.pts![0].y && s.lift < 0.5 }
        func atChest(_ q: Vec) -> Bool {
            guard let b = b else { return true }
            return abs(q.x - b.chest.x) < 0.8 * b.sw && q.y > b.nose.y - 0.25 * b.sw && q.y < b.chest.y + 1.2 * b.sw
        }
        // Les deux poignets réunis, tels que le corps les montre : vrai même quand une main cache l'autre.
        var joined = false
        if let b = b, let wr = b.wr { joined = d2(wr[0], wr[1]) < 0.6 * b.sw && atChest(mid(wr[0], wr[1])) }
        func finger(_ s: Slot) -> Vec { s.shape == "two" ? s.twoDir : s.rayDir }
        if let pr = pr {
            let a = pr.a, c = pr.b, both = [a, c]
            if !atChest(pr.mid) { return nil }
            let fa = finger(a), fc = finger(c)
            func lays(_ s: Slot) -> Bool { s.shape == "two" || s.shape == "point" }
            if lays(a) && lays(c) && (a.shape == "two" || c.shape == "two") {
                let ma = mid(a.pts![6], a.pts![11]), mc = mid(c.pts![6], c.pts![11])
                if abs(fa.x * fc.x + fa.y * fc.y) < 0.74 && d2(ma, mc) < 0.95 * pr.size {
                    return SealReading(id: "clones", pos: mid(ma, mc), hands: both)
                }
            }
            if pr.dist < 1.2 {
                let pa = a.shape == "point" && fa.y < -0.72, pc = c.shape == "point" && fc.y < -0.72
                if (pa && pc) || (pa && c.shape != "open" && c.shape != "two") || (pc && a.shape != "open" && a.shape != "two") {
                    return SealReading(id: "braise", pos: pa && pc ? mid(a.tip, c.tip) : (pa ? a.tip : c.tip), hands: both)
                }
                if pr.dist < 1.05 && up(a) && up(c) && (a.shape == "open" || c.shape == "open") && a.shape != "fist" && c.shape != "fist"
                    && a.shape != "point" && c.shape != "point" {
                    return SealReading(id: "abysse", pos: mid(a.pts![12], c.pts![12]), hands: both)
                }
            }
        }
        for s in live {
            if !atChest(s.palm) { continue }
            let alone = pr == nil || pr!.dist > 1.7
            if s.shape == "two" && s.twoDir.y < -0.8 && alone { return SealReading(id: "nuit", pos: s.twoTip, hands: [s]) }
            // Une main en vue, l'autre derrière : les poignets disent que les mains sont jointes.
            if live.count == 1 && joined {
                if s.shape == "point" && s.rayDir.y < -0.72 { return SealReading(id: "braise", pos: s.tip, hands: [s]) }
                if s.shape == "open" && up(s) { return SealReading(id: "abysse", pos: s.pts![12], hands: [s]) }
            }
        }
        return nil
    }

    /// Un sceau tenu un moment ouvre un territoire (le décor change quelques secondes) ou appelle les doubles.
    func updateSeals(_ dt: Double) {
        let sl = seal, d = domain, cl = clones
        d.cool = max(0, d.cool - dt); cl.cool = max(0, cl.cool - dt)
        // Une vague à peine commencée, c'étaient les mains qui se joignaient pour le sceau : le sceau l'emporte.
        let young = wave.phase == "charge" && !wave.fusion && wave.charge < 0.5
        let free = (wave.phase == "idle" || young) && sun.phase == "idle" && shield.hold <= 0 && breath.hold <= 0
        let cand = free ? readSeal() : nil
        if cand != nil && young { wave.phase = "idle"; wave.near = 0; wave.charge = 0 }
        if let cand = cand {
            if cand.id != sl.id { sl.id = cand.id; sl.hold = 0 }
            sl.hold += dt; sl.lost = 0; sl.pos = Vec(x: cand.pos.x, y: cand.pos.y); sl.hands = cand.hands
        } else {
            sl.lost += dt
            if sl.lost > 0.25 { sl.id = nil; sl.hold = 0; sl.hands = [] }
        }
        let kind: String? = sl.id != nil && sl.id != "clones" ? sl.id : nil
        if d.phase == "idle" {
            d.level = 0; d.reveal = 0
            if let kind = kind, sl.hold > 0.3, d.cool <= 0 {
                d.phase = "charge"; d.kind = kind; d.charge = 0; d.lost = 0; d.pos = sl.pos
                events.append(GestureEvent(type: "domain-charge", x: d.pos.x, y: d.pos.y, kind: kind))
            }
        } else if d.phase == "charge" {
            if kind == d.kind && sl.lost == 0 {
                d.lost = 0; d.charge += dt / 0.9; d.pos = sl.pos
                if d.charge >= 1 { d.phase = "on"; d.t = 0; events.append(GestureEvent(type: "domain", x: d.pos.x, y: d.pos.y, kind: d.kind)) }
            } else {
                d.lost += dt
                if d.lost > 0.3 { d.phase = "idle"; d.cool = 0.3; events.append(GestureEvent(type: "fizzle", x: d.pos.x, y: d.pos.y)) }
            }
        } else {
            d.t += dt
            let dur = 8.0
            d.reveal = clamp(d.t / 0.9, 0, 1)
            d.level = clamp((dur - d.t) / 1.1, 0, 1)
            if d.t >= dur { d.phase = "idle"; d.cool = 1.5; d.level = 0; d.reveal = 0; events.append(GestureEvent(type: "domain-end", kind: d.kind)) }
        }
        if !cl.on {
            if sl.id == "clones" && sl.hold > 0.4 && cl.cool <= 0 {
                cl.on = true; cl.t = 0; cl.pos = sl.pos
                events.append(GestureEvent(type: "clones", x: cl.pos.x, y: cl.pos.y))
            }
        } else {
            cl.t += dt
            if cl.t > 7 { cl.on = false; cl.cool = 1; events.append(GestureEvent(type: "clones-end")) }
        }
        cl.level = lerp(cl.level, cl.on ? 1 : 0, ease(dt, cl.on ? 0.1 : 0.25))
        if cl.level < 0.01 && !cl.on { cl.level = 0 }
    }

    // --- Astre géant : les deux mains ouvertes au-dessus de la tête, puis on les abat.
    func updateSun(_ dt: Double) {
        let s = sun, pr = pair()
        s.cool = max(0, s.cool - dt)
        let head = headLine()
        var up = false
        if let pr = pr {
            up = pr.a.palm.y < head && pr.b.palm.y < head
                && pr.a.shape != "fist" && pr.b.shape != "fist" && wave.phase != "fire"
        }
        if s.phase == "idle" {
            s.level = 0
            if up, let pr = pr, s.cool <= 0 {
                s.hold += dt
                if s.hold > 0.3 {
                    s.phase = "grow"; s.lost = 0; s.size = pr.size
                    s.r = pr.size * 0.6; s.pos = Vec(x: pr.mid.x, y: pr.mid.y - pr.size)
                    if wave.phase == "charge" { wave.phase = "idle"; wave.charge = 0 }
                    events.append(GestureEvent(type: "sun", x: s.pos.x, y: s.pos.y))
                }
            } else { s.hold = 0 }
        } else if s.phase == "grow" {
            if up, let pr = pr {
                s.lost = 0
                s.level = min(1, s.level + dt / 3.2)
                s.size = lerp(s.size, pr.size, ease(dt, 0.2))
                let k = s.level * (2 - s.level)
                s.r = lerp(s.r, s.size * (0.8 + 2.6 * k), ease(dt, 0.15))
                let top = min(pr.a.palm.y, pr.b.palm.y)
                let ty = max(top - s.r - s.size * 0.5, s.r * 0.9)
                s.pos.x = lerp(s.pos.x, pr.mid.x, ease(dt, 0.08))
                s.pos.y = lerp(s.pos.y, ty, ease(dt, 0.08))
            } else {
                s.lost += dt
                if s.lost > 0.22 {
                    if s.level > 0.18 {
                        s.phase = "throw"; s.throwT = 0; s.from = s.pos; s.r0 = s.r
                        s.to = Vec(x: lerp(s.pos.x, W / 2, 0.6), y: H * 0.56)
                        events.append(GestureEvent(type: "sun-throw", x: s.pos.x, y: s.pos.y))
                    } else { s.phase = "idle"; s.hold = 0; s.cool = 0.3; events.append(GestureEvent(type: "fizzle", x: s.pos.x, y: s.pos.y)) }
                }
            }
        } else if s.phase == "throw" {
            s.throwT += dt
            let k = clamp(s.throwT / 0.5, 0, 1), e = k * k
            let from = s.from!, to = s.to!
            s.pos.x = lerp(from.x, to.x, e); s.pos.y = lerp(from.y, to.y, e)
            s.r = s.r0 * (1 + 1.3 * e)
            if k >= 1 {
                events.append(GestureEvent(type: "sun-boom", x: s.pos.x, y: s.pos.y, power: s.level))
                s.phase = "idle"; s.hold = 0; s.cool = 0.9; s.level = 0
                for h in slots { h.cool = max(h.cool, 0.8) }
            }
        }
    }

    // --- Vague d'énergie : mains réunies pour charger, une poussée sèche pour tirer.
    func updateWave(_ dt: Double) {
        let w = wave, pr = pair()
        let a = slots[0], b = slots[1]
        let sunBusy = sun.phase != "idle"
        let one: Slot? = a.present != b.present ? (a.present ? a : b) : nil

        if w.phase == "idle" {
            w.cool = max(0, w.cool - dt)
            w.charge = 0; w.env = 0
            // Les mains doivent se poser ensemble : deux mains qui se croisent seulement (bras croisés) ne chargent pas.
            var settled = false
            if let pr = pr { settled = hypot(a.vel.x - b.vel.x, a.vel.y - b.vel.y) / pr.size < 5 }
            if let pr = pr, pr.dist < 1.9, settled, !sunBusy, w.cool <= 0, shield.hold <= 0, breath.hold <= 0, seal.id == nil {
                w.near += dt
                // Mains pressées et dressées devant la poitrine : peut-être un mudra en route. On lui laisse le temps
                // de se former avant de charger.
                func upright(_ h: Slot) -> Bool { h.pts![9].y < h.pts![0].y && h.lift < 0.5 }
                let fusing = t - a.orbSeen < 0.5 && t - b.orbSeen < 0.5
                var centred = true
                if let bd = body { centred = abs(pr.mid.x - bd.chest.x) < 0.8 * bd.sw }
                let sealish = pr.dist < 1.7 && !fusing && (upright(a) || upright(b)) && centred
                if w.near > (sealish ? 0.65 : 0.15) {
                    // Deux orbes rapprochés, un par main, fusionnent au lieu de charger une simple vague.
                    w.fusion = fusing
                    w.phase = "charge"; w.charge = w.fusion ? 0.3 : 0; w.lost = 0; w.full = 0; w.age = 0
                    w.pos = pr.mid; w.size = pr.size; w.vel = Vec(x: 0, y: 0); w.growth = 1
                    events.append(GestureEvent(type: w.fusion ? "fusion-charge" : "wave-charge", x: w.pos.x, y: w.pos.y))
                }
            } else { w.near = 0 }
            return
        }

        // Suit les mains ; une seule suffit pour continuer pendant que l'autre est cachée derrière.
        var target: Vec? = nil
        let far = w.phase == "fire" ? 4.5 : 2.8
        if let pr = pr, pr.dist < far {
            target = pr.mid; w.size = lerp(w.size, pr.size, ease(dt, 0.15))
            w.vel = Vec(x: (a.vel.x + b.vel.x) / 2, y: (a.vel.y + b.vel.y) / 2)
            w.growth = (a.growth + b.growth) / 2
        } else if let one = one, d2(one.palm, w.pos) < 2.8 * w.size {
            target = one.palm; w.vel = one.vel; w.growth = one.growth
        }
        if let target = target {
            w.lost = 0
            w.pos.x = lerp(w.pos.x, target.x, ease(dt, 0.045))
            w.pos.y = lerp(w.pos.y, target.y, ease(dt, 0.045))
        } else { w.lost += dt }

        if w.phase == "charge" {
            if sunBusy { w.phase = "idle"; w.near = 0; return }
            w.age += dt
            w.charge = min(1, w.charge + dt / (w.fusion ? 1.4 : 1.7))
            if w.charge >= 1 { w.full += dt }
            let sp = hypot(w.vel.x, w.vel.y) / w.size
            var apart = false
            if let pr = pr { apart = pr.dist >= 2.8 }
            var why: String? = nil
            if w.charge >= 0.3 {
                if target != nil && sp > 7 { why = "thrust" }
                else if target != nil && w.growth > 1.22 { why = "push" }
                else if w.full > 1.3 { why = "auto" }
                else if apart && w.charge >= 0.45 { why = "open" }
            }
            if let why = why {
                w.phase = "fire"; w.fireT = 0; w.decided = false; w.env = 0
                w.power = w.charge; w.fireDur = (1.5 + 1.7 * w.charge) * (w.fusion ? 1.15 : 1)
                w.relVel = w.vel; w.relSpeed = sp; w.pushed = why == "push"
                events.append(GestureEvent(type: "wave-release", x: w.pos.x, y: w.pos.y, power: w.power, fusion: w.fusion))
            } else if w.lost > 0.4 || apart {
                w.phase = "idle"; w.cool = 0.3; w.near = 0
                events.append(GestureEvent(type: "fizzle", x: w.pos.x, y: w.pos.y))
            }
            return
        }

        // phase == "fire"
        w.fireT += dt
        let lead = 0.16
        if !w.decided && w.fireT >= lead {
            // La poussée a porté, on tranche : un faisceau en travers de l'image, ou un souffle droit vers la caméra.
            w.decided = true; w.frontal = true
            let vdir: Vec? = w.relSpeed > 5 ? norm(w.relVel) : nil
            if !w.pushed {
                if let b2 = body {
                    let d = Vec(x: w.pos.x - b2.chest.x, y: w.pos.y - b2.chest.y)
                    let L = hypot(d.x, d.y)
                    if L > 2.8 * w.size {
                        let dn = Vec(x: d.x / L, y: d.y / L)
                        var agree = false
                        if let vdir = vdir { agree = vdir.x * dn.x + vdir.y * dn.y > 0.76 }
                        if abs(dn.x) >= 0.7 || agree { w.frontal = false; w.dir = dn }
                    }
                } else if let vdir = vdir, w.growth < 1.12 { w.frontal = false; w.dir = vdir }
            }
            events.append(GestureEvent(type: "wave-fire", x: w.pos.x, y: w.pos.y, dir: w.dir, power: w.power, fusion: w.fusion, frontal: w.frontal))
        }
        if w.decided {
            if !w.frontal, let bd = body {
                let d = Vec(x: w.pos.x - bd.chest.x, y: w.pos.y - bd.chest.y)
                if hypot(d.x, d.y) > 2.2 * w.size {
                    let dn = norm(d), k = ease(dt, 0.2)
                    w.dir = norm(Vec(x: lerp(w.dir.x, dn.x, k), y: lerp(w.dir.y, dn.y, k)))
                }
            }
            let tt = w.fireT - lead, left = w.fireDur - w.fireT
            w.env = clamp(min(tt / 0.1, left / 0.45), 0, 1)
        }
        if w.fireT >= w.fireDur {
            w.phase = "idle"; w.cool = 0.6; w.near = 0; w.charge = 0; w.env = 0
            for s in slots { s.cool = max(s.cool, 0.8) }
        }
    }

    // --- Aura ardente : les deux poings serrés, écartés.
    func updateAura(_ dt: Double) {
        let au = aura, pr = pair()
        var ok = false
        if let pr = pr {
            ok = pr.a.shape == "fist" && pr.b.shape == "fist" && pr.dist > 2.2
                && wave.phase == "idle" && sun.phase == "idle" && shield.hold <= 0 && breath.hold <= 0
        }
        if ok { au.hold += dt; au.off = 0 } else { au.off += dt; if au.off > 0.35 { au.hold = 0 } }
        let on = au.hold > 0.3 && au.off <= 0.35
        if on && !au.on { events.append(GestureEvent(type: "aura", x: au.pos.x, y: au.pos.y)) }
        au.on = on
        au.level = lerp(au.level, on ? 1 : 0, ease(dt, on ? 0.5 : 0.3))
        if au.level < 0.01 && !on { au.level = 0 }
        if let pr = pr {
            var c = pr.mid
            if let bd = body { c = Vec(x: bd.chest.x, y: lerp(bd.chest.y, pr.mid.y, 0.4)) }
            au.pos = c; au.size = max(pr.dist * pr.size * 0.5, pr.size * 2)
        }
    }

    // --- Techniques à une main : orbe (main ouverte), poing foudre, rayon du doigt, lame à deux doigts.
    func updateHands(_ dt: Double) {
        let busy = wave.phase != "idle" || sun.phase != "idle" || shield.hold > 0.08
        let pr = pair()
        let ha = slots[0], hb = slots[1]
        let spread = wings.hold > 0, sealed = seal.hands
        // Deux mains qui se rapprochent annoncent une vague, pas deux orbes ; les orbes déjà formés restent, pour fusionner.
        var joining = false
        if let pr = pr { joining = pr.dist < 2.4 && !(ha.orb > 0.5 && hb.orb > 0.5) }
        // Un orbe dans chaque main : celui de gauche devient bleu, celui de droite rouge.
        if ha.orb > 0.3 && hb.orb > 0.3 {
            if ha.hue == nil || hb.hue == nil {
                let leftA = ha.palm.x <= hb.palm.x
                ha.hue = leftA ? "azur" : "rouge"; hb.hue = leftA ? "rouge" : "azur"
            }
        } else if !busy { if ha.orb < 0.05 { ha.hue = nil }; if hb.orb < 0.05 { hb.hue = nil } }
        for s in slots {
            let live = s.present && !busy
            // Un orbe ne naît que sur une main à peu près immobile ; une fois formé il suit la main.
            let steady = s.orb > 0.15 || s.speed < 3.5
            let inSeal = sealed.contains { $0 === s }
            let orbT: Double = live && s.shape == "open" && s.cool <= 0 && steady && !joining && !spread && !inSeal ? 1 : 0
            let fistT: Double = live && s.shape == "fist" && s !== breath.hand && !inSeal ? (aura.on ? 0.6 : 1) : 0
            // Une main qui tient un sceau ne tire rien d'elle-même.
            let rayT: Double = live && s.shape == "point" && !inSeal ? 1 : 0
            let bladeT: Double = live && s.shape == "two" && !inSeal ? 1 : 0
            let wasOrb = s.orb, wasFist = s.fist, wasRay = s.ray, wasBlade = s.blade
            s.orb = lerp(s.orb, orbT, ease(dt, orbT != 0 ? 0.28 : 0.1))
            s.fist = lerp(s.fist, fistT, ease(dt, fistT != 0 ? 0.12 : 0.1))
            s.ray = lerp(s.ray, rayT, ease(dt, rayT != 0 ? 0.1 : 0.07))
            s.blade = lerp(s.blade, bladeT, ease(dt, bladeT != 0 ? 0.14 : 0.08))
            if s.orb < 0.005 { s.orb = 0 }; if s.fist < 0.005 { s.fist = 0 }
            if s.ray < 0.005 { s.ray = 0 }; if s.blade < 0.005 { s.blade = 0 }
            if s.orb > 0.5 { s.orbSeen = t }
            if s.orb == 0 && !(ha.orb > 0.3 && hb.orb > 0.3) { s.hue = nil }
            if !s.present { continue }

            let r = s.size * 1.1
            s.orbPos = Vec(x: s.palm.x, y: s.palm.y - s.size * (0.1 + 0.75 * s.lift))
            if wasOrb < 0.5 && s.orb >= 0.5 { events.append(GestureEvent(type: "orb", x: s.orbPos.x, y: s.orbPos.y)) }
            if wasFist < 0.5 && s.fist >= 0.5 && !aura.on && aura.hold <= 0 { events.append(GestureEvent(type: "fist", x: s.palm.x, y: s.palm.y)) }
            if wasRay < 0.5 && s.ray >= 0.5 { events.append(GestureEvent(type: "ray", x: s.tip.x, y: s.tip.y)) }
            if wasBlade < 0.5 && s.blade >= 0.5 { events.append(GestureEvent(type: "blade", x: s.twoTip.x, y: s.twoTip.y)) }

            // Un coup de poignet vif avec un orbe plein le lance.
            let other = s === ha ? hb : ha
            let toward = other.present && other.orb > 0.3
                && (other.palm.x - s.palm.x) * s.vel.x + (other.palm.y - s.palm.y) * s.vel.y > 0
            if live && s.orb > 0.75 && s.shapeT > 0.4 && s.speed > 8 && !toward {
                let dir = norm(s.vel), D = max(W, H)
                let v = clamp(hypot(s.vel.x, s.vel.y) * 1.3, D * 1.3, D * 2.8)
                shots.append(Shot(x: s.orbPos.x, y: s.orbPos.y, vx: dir.x * v, vy: dir.y * v, r: r, life: 0, hue: s.hue))
                events.append(GestureEvent(type: "orb-throw", x: s.orbPos.x, y: s.orbPos.y))
                s.orb = 0; s.cool = 0.7
            }
            // Un coup sec de la lame en détache un croissant.
            if live && s.blade > 0.7 && s.shapeT > 0.25 && s.speed > 7.5 && s.slashCool <= 0 {
                let dir = norm(s.vel), D = max(W, H)
                let c = Vec(x: s.twoTip.x + s.twoDir.x * s.size * 1.3, y: s.twoTip.y + s.twoDir.y * s.size * 1.3)
                slashes.append(Slash(x: c.x, y: c.y, vx: dir.x * D * 1.45, vy: dir.y * D * 1.45, dir: dir, size: s.size * 3.4, life: 0))
                events.append(GestureEvent(type: "slash", x: c.x, y: c.y, dir: dir))
                s.slashCool = 0.45
            }
            // Un coup de poing rapide (de côté, ou droit vers la caméra) envoie une onde de choc.
            if live && s.fist > 0.55 && s.punchCool <= 0 && s.shapeT > 0.3 && (s.speed > 9 || s.growth > 1.3) {
                s.punchCool = 0.9
                events.append(GestureEvent(type: "punch", x: s.palm.x, y: s.palm.y, dir: s.speed > 9 ? norm(s.vel) : nil, size: s.size))
            }
        }
    }

    func updateShots(_ dt: Double) {
        var i = shots.count - 1
        while i >= 0 {
            let q = shots[i]
            q.life += dt; q.x += q.vx * dt; q.y += q.vy * dt
            let out = q.x < 0 || q.y < 0 || q.x > W || q.y > H
            if out || q.life > 1.4 {
                events.append(GestureEvent(type: "boom", x: clamp(q.x, 0, W), y: clamp(q.y, 0, H), size: q.r, hue: q.hue))
                shots.remove(at: i)
            }
            i -= 1
        }
        i = slashes.count - 1
        while i >= 0 {
            let q = slashes[i]
            q.life += dt; q.x += q.vx * dt; q.y += q.vy * dt
            let m = q.size * 0.6
            if q.x < -m || q.y < -m || q.x > W + m || q.y > H + m || q.life > 1.3 {
                events.append(GestureEvent(type: "slash-end", x: clamp(q.x, 0, W), y: clamp(q.y, 0, H), dir: q.dir))
                slashes.remove(at: i)
            }
            i -= 1
        }
    }

    func pickLabel() {
        let w = wave, s = sun, a = slots[0], b = slots[1]
        gauge = nil
        var id: String? = nil
        if w.phase == "fire" { id = w.fusion ? "fusion" : "wave" }
        else if w.phase == "charge" { id = w.fusion ? "fusion" : "wave"; gauge = w.charge }
        else if s.phase != "idle" { id = "sun"; if s.phase == "grow" { gauge = s.level } }
        else if domain.phase == "charge" { id = "terr-" + domain.kind; gauge = domain.charge }
        else if clones.on && clones.t < 1.5 { id = "clones" }
        else if shield.on { id = "shield" }
        else if breath.on { id = "breath" }
        else if wings.on { id = "wings" }
        else if aura.on { id = "aura" }
        else {
            // La plus forte des quatre ; à égalité, la première de la liste.
            let list: [(String, Double)] = [("orb", max(a.orb, b.orb)), ("fist", max(a.fist, b.fist)), ("ray", max(a.ray, b.ray)), ("slash", max(a.blade, b.blade))]
            var best = list[0]
            for c in list.dropFirst() where c.1 > best.1 { best = c }
            if best.1 > 0.5 && !(best.0 == "fist" && aura.hold > 0) { id = best.0 }
            else if !shots.isEmpty { id = "orb" }
            else if !slashes.isEmpty { id = "slash" }
            else if domain.phase == "on" { id = "terr-" + domain.kind }
            else if clones.on { id = "clones" }
        }
        label = id
    }
}

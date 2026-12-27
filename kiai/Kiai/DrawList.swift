import Foundation
#if canImport(Metal)
import Metal
#endif

// Ce qu'on demande au rendu, image après image : des formes à plat, des triangles et des images, dans l'ordre.
// Rien ici ne touche à la carte graphique : `Renderer` reçoit ces listes et les envoie.

// MARK: - Données partagées avec Shaders.metal (même disposition en mémoire)

struct FxUniform {
    var uC = SIMD2<Float>(0, 0)
    var uH = SIMD2<Float>(0, 0)
    var uRes = SIMD2<Float>(0, 0)
    var uRot: Float = 0
    var t: Float = 0
    var lv: Float = 0
    var pad0: Float = 0
    var pad1: Float = 0
    var pad2: Float = 0
    var cA = SIMD4<Float>(0, 0, 0, 0)
    var cB = SIMD4<Float>(0, 0, 0, 0)
    var cC = SIMD4<Float>(0, 0, 0, 0)
    var cD = SIMD4<Float>(0, 0, 0, 0)
    var p = SIMD4<Float>(0, 0, 0, 0)
    var uM = SIMD4<Float>(0, 0, 0, 0)
    var uK = SIMD4<Float>(1, 0, 0, 0)
}

struct Frame2D {
    var res = SIMD2<Float>(1, 1)
    var scale: Float = 1
    var px: Float = 1
    var shift = SIMD2<Float>(0, 0)
    var pad = SIMD2<Float>(0, 0)
}

struct Prim {
    var a: SIMD2<Float>
    var b: SIMD2<Float>
    var color: SIMD4<Float>
    var deep: SIMD4<Float>
    var q: SIMD4<Float>
}

struct TriVertex {
    var pos: SIMD2<Float>
    var k: SIMD2<Float>
    var color: SIMD4<Float>
    var q: SIMD4<Float>
}

struct TriUniform {
    var main = SIMD4<Float>(1, 1, 1, 1)
    var deep = SIMD4<Float>(1, 1, 1, 1)
}

struct ImageUniform {
    var p0 = SIMD4<Float>(0, 0, 0, 0)
    var p1 = SIMD4<Float>(0, 0, 0, 0)
    var uv0 = SIMD4<Float>(0, 0, 1, 0)
    var uv1 = SIMD4<Float>(0, 1, 1, 1)
    var tint = SIMD4<Float>(1, 1, 1, 1)
    var mode = SIMD4<Float>(0, 0, 0, 0)
}

/// Une couleur en composantes de 0 à 1.
typealias RGB = SIMD3<Float>

extension SIMD3 where Scalar == Float {
    static let white = SIMD3<Float>(1, 1, 1)
    /// L'encre des cases de manga.
    static let ink = SIMD3<Float>(10 / 255, 11 / 255, 16 / 255)
    static let paper = SIMD3<Float>(243 / 255, 239 / 255, 230 / 255)
    static func bytes(_ r: Float, _ g: Float, _ b: Float) -> SIMD3<Float> { SIMD3<Float>(r / 255, g / 255, b / 255) }
}

// MARK: - Ce que le dessin des effets attend du rendu

/// Un texte déjà tracé, prêt à être posé : `w` × `h` pixels à la taille demandée, marge `pad` comprise de chaque côté.
struct TextImage {
    let texture: MTLTexture?
    let w: Double
    let h: Double
    let pad: Double
}

/// La scène sur laquelle `Effects` dessine une image. `Renderer` en est la seule vraie ; le protocole sert à vérifier
/// le dessin des effets sans carte graphique.
protocol Stage: AnyObject {
    /// Les dessins à plat de l'image, dans l'ordre.
    var list: DrawList { get }
    /// Les dessins du calque des ailes.
    var wings: DrawList { get }
    func begin(time: Double, fxScale: Double, place: SIMD4<Float>, mirror: Bool, shake: Frame2D)
    /// Un effet d'énergie sur un rectangle : centre, demi-taille, rotation, en pixels de l'image.
    func effect(_ name: String, _ x: Double, _ y: Double, _ hw: Double, _ hh: Double, _ rot: Double, _ lv: Double,
                _ cA: RGB, _ cB: RGB, _ p: [Double], _ cC: RGB?, _ cD: RGB?)
    func veil(color: RGB, alpha: Double, x: Double, y: Double, radius: Double)
    func composeEffects()
    func composeWings(bloom: Double)
    /// Un texte dans la police des onomatopées, avec un cerne d'encre de `outline` pixels (0 : sans cerne).
    func text(_ s: String, size: Double, fill: RGB, outline: Double) -> TextImage?
}

// MARK: - La liste de dessins d'une cible

/// Ce qu'on veut dessiner sur une cible, dans l'ordre. Les formes de même nature qui se suivent partent en un seul envoi.
final class DrawList {
    enum Cmd {
        case prims(start: Int, count: Int, still: Bool)
        case tris(start: Int, count: Int, still: Bool, feather: Int)
        case image(index: Int, still: Bool)
        case veil(index: Int)
    }

    var prims: [Prim] = []
    var tris: [TriVertex] = []
    var feathers: [TriUniform] = [TriUniform()]
    var images: [ImageUniform] = []
    var imageTextures: [MTLTexture?] = []
    var veils: [FxUniform] = []
    var cmds: [Cmd] = []
    /// Les dessins « posés » ne bougent pas avec la secousse de l'image (le bandeau du nom de la technique).
    var still = false
    private var feather = 0

    func reset() {
        prims.removeAll(keepingCapacity: true)
        tris.removeAll(keepingCapacity: true)
        feathers.removeAll(keepingCapacity: true)
        feathers.append(TriUniform())
        images.removeAll(keepingCapacity: true)
        imageTextures.removeAll(keepingCapacity: true)
        veils.removeAll(keepingCapacity: true)
        cmds.removeAll(keepingCapacity: true)
        still = false
        feather = 0
    }

    private func push(_ p: Prim) {
        if case let .prims(start, count, s)? = cmds.last, s == still {
            cmds[cmds.count - 1] = .prims(start: start, count: count + 1, still: s)
        } else {
            cmds.append(.prims(start: prims.count, count: 1, still: still))
        }
        prims.append(p)
    }

    private func push(_ v: [TriVertex]) {
        if case let .tris(start, count, s, f)? = cmds.last, s == still, f == feather {
            cmds[cmds.count - 1] = .tris(start: start, count: count + v.count, still: s, feather: f)
        } else {
            cmds.append(.tris(start: tris.count, count: v.count, still: still, feather: feather))
        }
        tris.append(contentsOf: v)
    }

    // Formes pleines ------------------------------------------------------------------------------------------

    func rect(x: Double, y: Double, w: Double, h: Double, _ c: RGB, _ a: Double, light: Bool = false, rot: Double = 0) {
        guard a > 0.003, w > 0, h > 0 else { return }
        push(Prim(a: SIMD2(Float(x + w / 2), Float(y + h / 2)), b: SIMD2(Float(w / 2), Float(h / 2)),
                  color: SIMD4(c, Float(min(1, a))), deep: .zero, q: SIMD4(0, 0, Float(rot), light ? 1 : 0)))
    }

    /// Un halo rond : la couleur vive au centre, la couleur profonde autour, puis plus rien. Toujours en lumière.
    func glow(_ main: RGB, _ deep: RGB, _ x: Double, _ y: Double, _ r: Double, _ a: Double) {
        guard a > 0.004, r > 0.5 else { return }
        push(Prim(a: SIMD2(Float(x), Float(y)), b: SIMD2(Float(r), Float(r)),
                  color: SIMD4(main, Float(min(1, a))), deep: SIMD4(deep, 1), q: SIMD4(1, 0, 0, 1)))
    }

    /// Un disque sombre et doux sous une boule d'énergie, pour qu'elle paraisse pleine même dans une pièce claire.
    func shade(_ x: Double, _ y: Double, _ r: Double, _ a: Double) {
        guard a > 0.004, r > 0.5 else { return }
        push(Prim(a: SIMD2(Float(x), Float(y)), b: SIMD2(Float(r), Float(r)),
                  color: SIMD4(0, 0, 0, Float(min(1, a))), deep: .zero, q: SIMD4(2, 0, 0, 0)))
    }

    /// Un trait à bouts ronds.
    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, width: Double, _ c: RGB, _ a: Double, light: Bool = true) {
        guard a > 0.003 else { return }
        push(Prim(a: SIMD2(Float(x0), Float(y0)), b: SIMD2(Float(x1), Float(y1)),
                  color: SIMD4(c, Float(min(1, a))), deep: .zero, q: SIMD4(4, Float(width), 0, light ? 1 : 0)))
    }

    /// Un cercle tracé, éventuellement en pointillé (longueur du plein, longueur du vide, en pixels).
    func ring(_ x: Double, _ y: Double, _ r: Double, width: Double, _ c: RGB, _ a: Double, light: Bool = true,
              dash: (Double, Double)? = nil, rot: Double = 0) {
        guard a > 0.003, r > 0 else { return }
        let d = dash.map { SIMD4<Float>(Float($0.0), Float($0.1), 0, 0) } ?? .zero
        push(Prim(a: SIMD2(Float(x), Float(y)), b: SIMD2(Float(r), 0),
                  color: SIMD4(c, Float(min(1, a))), deep: d, q: SIMD4(5, Float(width), Float(rot), light ? 1 : 0)))
    }

    func dot(_ x: Double, _ y: Double, _ r: Double, _ c: RGB, _ a: Double) {
        guard a > 0.003 else { return }
        push(Prim(a: SIMD2(Float(x), Float(y)), b: SIMD2(Float(r), Float(r)),
                  color: SIMD4(c, Float(min(1, a))), deep: .zero, q: SIMD4(6, 0, 0, 0)))
    }

    // Triangles -----------------------------------------------------------------------------------------------

    /// Un triangle aux trois bords adoucis.
    func tri(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>, _ col: RGB, _ alpha: Double, light: Bool = false) {
        guard alpha > 0.003 else { return }
        let color = SIMD4(col, Float(min(1, alpha))), g: Float = light ? 1 : 0
        push([TriVertex(pos: f2(a), k: .zero, color: color, q: SIMD4(1, 0, 0, g)),
              TriVertex(pos: f2(b), k: .zero, color: color, q: SIMD4(0, 1, 0, g)),
              TriVertex(pos: f2(c), k: .zero, color: color, q: SIMD4(0, 0, 1, g))])
    }

    /// Un quadrilatère convexe (sommets dans l'ordre du tour), bords extérieurs adoucis.
    func quad(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>, _ d: SIMD2<Double>, _ col: RGB, _ alpha: Double, light: Bool = false) {
        guard alpha > 0.003 else { return }
        let color = SIMD4(col, Float(min(1, alpha))), g: Float = light ? 1 : 0
        // La diagonale a-c est à l'intérieur : sa coordonnée reste à 1 pour ne pas l'adoucir.
        push([TriVertex(pos: f2(a), k: .zero, color: color, q: SIMD4(1, 1, 0, g)),
              TriVertex(pos: f2(b), k: .zero, color: color, q: SIMD4(0, 1, 0, g)),
              TriVertex(pos: f2(c), k: .zero, color: color, q: SIMD4(0, 1, 1, g)),
              TriVertex(pos: f2(a), k: .zero, color: color, q: SIMD4(0, 1, 1, g)),
              TriVertex(pos: f2(c), k: .zero, color: color, q: SIMD4(1, 1, 0, g)),
              TriVertex(pos: f2(d), k: .zero, color: color, q: SIMD4(0, 1, 0, g))])
    }

    /// Une ligne brisée d'un seul tenant : pas de surépaisseur aux angles, même en lumière. `pts` = x0, y0, x1, y1…
    func stroke(_ pts: [Double], width: Double, _ col: RGB, _ alpha: Double, light: Bool = true, closed: Bool = false,
                dx: Double = 0, dy: Double = 0) {
        let n = pts.count / 2
        guard alpha > 0.003, n >= 2 else { return }
        let hw = max(width / 2, 0.01), ext = hw + 1
        let color = SIMD4(col, Float(min(1, alpha))), g: Float = light ? 1 : 0
        func pt(_ i: Int) -> SIMD2<Double> { SIMD2(pts[i * 2] + dx, pts[i * 2 + 1] + dy) }
        func dir(_ i: Int, _ j: Int) -> SIMD2<Double> {
            let d = pt(j) - pt(i), l = (d.x * d.x + d.y * d.y).squareRoot()
            return l > 1e-9 ? d / l : SIMD2(1, 0)
        }
        // À chaque sommet, le décalage vers la gauche du tracé : la bissectrice, allongée pour garder l'épaisseur.
        var left: [SIMD2<Double>] = []
        left.reserveCapacity(n)
        for i in 0..<n {
            let hasPrev = closed || i > 0, hasNext = closed || i < n - 1
            let d0 = hasPrev ? dir((i + n - 1) % n, i) : dir(i, i + 1)
            let d1 = hasNext ? dir(i, (i + 1) % n) : d0
            let n0 = SIMD2(-d0.y, d0.x), n1 = SIMD2(-d1.y, d1.x)
            var m = n0 + n1
            let ml = (m.x * m.x + m.y * m.y).squareRoot()
            if ml < 1e-6 { m = n0 } else { m /= ml }
            let cosHalf = max(m.x * n0.x + m.y * n0.y, closed ? 0.2 : 0.45)
            left.append(m * (1 / cosHalf))
        }
        var out: [TriVertex] = []
        let segs = closed ? n : n - 1
        out.reserveCapacity(segs * 6)
        for i in 0..<segs {
            let j = (i + 1) % n
            let a = pt(i), b = pt(j), la = left[i] * ext, lb = left[j] * ext
            let e = Float(ext), h = Float(hw)
            let v0 = TriVertex(pos: f2(a + la), k: SIMD2(0, 2), color: color, q: SIMD4(e, h, 0, g))
            let v1 = TriVertex(pos: f2(a - la), k: SIMD2(0, 2), color: color, q: SIMD4(-e, h, 0, g))
            let v2 = TriVertex(pos: f2(b + lb), k: SIMD2(0, 2), color: color, q: SIMD4(e, h, 0, g))
            let v3 = TriVertex(pos: f2(b - lb), k: SIMD2(0, 2), color: color, q: SIMD4(-e, h, 0, g))
            out.append(contentsOf: [v0, v1, v2, v1, v3, v2])
        }
        push(out)
    }

    /// Une plume : une lentille entre deux courbes, de la base à la pointe. `main`/`deep` viennent de `featherColors`.
    func feather(base: SIMD2<Double>, tip: SIMD2<Double>, c1: SIMD2<Double>, c2: SIMD2<Double>,
                 d1: SIMD2<Double>, d2: SIMD2<Double>, alpha: Double) {
        guard alpha > 0.003 else { return }
        let steps = 9
        let axis = tip - base, len2 = max(axis.x * axis.x + axis.y * axis.y, 1e-9)
        func bez(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>, _ d: SIMD2<Double>, _ t: Double) -> SIMD2<Double> {
            let u = 1 - t
            return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
        }
        func vert(_ p: SIMD2<Double>, _ edge: Float) -> TriVertex {
            let k = ((p.x - base.x) * axis.x + (p.y - base.y) * axis.y) / len2
            return TriVertex(pos: f2(p), k: SIMD2(Float(k), 1), color: SIMD4(1, 1, 1, Float(alpha)), q: SIMD4(edge, 1, 1, 1))
        }
        var out: [TriVertex] = []
        out.reserveCapacity(steps * 6)
        var l0 = base, r0 = base
        for i in 1...steps {
            let t = Double(i) / Double(steps)
            let l1 = bez(base, c1, c2, tip, t), r1 = bez(base, d1, d2, tip, t)
            // Deux triangles par tranche ; seul le bord qui longe une courbe est adouci.
            out.append(contentsOf: [vert(l0, 0), vert(r0, 1), vert(l1, 0), vert(r0, 0), vert(r1, 0), vert(l1, 1)])
            l0 = l1; r0 = r1
        }
        push(out)
    }

    /// Les couleurs du dégradé des plumes qui suivent.
    func featherColors(main: RGB, deep: RGB) {
        feathers.append(TriUniform(main: SIMD4(main, 1), deep: SIMD4(deep, 1)))
        feather = feathers.count - 1
    }

    // Images --------------------------------------------------------------------------------------------------

    /// Une image posée sur un quadrilatère (haut gauche, haut droit, bas gauche, bas droit).
    /// `cut` : 1 = n'en garder que la silhouette de la personne, 2 = effacer la cible sous la silhouette (sans image).
    /// La silhouette se lit aux mêmes coordonnées que l'image : les deux sont dans le repère de la prise de vue.
    func image(_ texture: MTLTexture?, corners: [SIMD2<Double>], uv: [SIMD2<Double>]? = nil,
               alpha: Double = 1, tint: RGB = .white, light: Bool = false, cut: Float = 0, lod: Float = 0, opaque: Bool = false) {
        guard alpha > 0.003, corners.count == 4 else { return }
        var u = ImageUniform()
        u.p0 = SIMD4(lowHalf: f2(corners[0]), highHalf: f2(corners[1])); u.p1 = SIMD4(lowHalf: f2(corners[2]), highHalf: f2(corners[3]))
        if let uv = uv, uv.count == 4 { u.uv0 = SIMD4(lowHalf: f2(uv[0]), highHalf: f2(uv[1])); u.uv1 = SIMD4(lowHalf: f2(uv[2]), highHalf: f2(uv[3])) }
        u.tint = SIMD4(tint, Float(min(1, alpha)))
        u.mode = SIMD4(light ? 1 : 0, cut, lod, opaque ? 1 : 0)
        cmds.append(.image(index: images.count, still: still))
        images.append(u)
        imageTextures.append(texture)
    }

    func veil(_ u: FxUniform) {
        cmds.append(.veil(index: veils.count))
        veils.append(u)
    }

    private func f2(_ v: SIMD2<Double>) -> SIMD2<Float> { SIMD2(Float(v.x), Float(v.y)) }
}

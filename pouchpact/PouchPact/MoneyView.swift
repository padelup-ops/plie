import SwiftUI

// Un billet ou une pièce en relief, hors du porte-monnaie : dessiné par le shader `pill`, comme les pilules d'Hélium.

/// L'orientation dans l'espace : les trois axes de l'objet vus de l'écran.
struct Axes: Equatable {
    var x: SIMD3<Double>
    var y: SIMD3<Double>
    var z: SIMD3<Double>

    /// Bascule autour de x puis de y, puis rotation à plat ; en radians.
    init(_ rx: Double, _ ry: Double, _ rz: Double) {
        let (cx, sx, cy, sy, cz, sz) = (cos(rx), sin(rx), cos(ry), sin(ry), cos(rz), sin(rz))
        x = SIMD3(cz * cy, sz * cy, -sy)
        y = SIMD3(cz * sy * sx - sz * cx, sz * sy * sx + cz * cx, cy * sx)
        z = SIMD3(cz * sy * cx + sz * sx, sz * sy * cx - cz * sx, cy * cx)
    }
    static let flat = Axes(0, 0, 0)
}

private func f3(_ v: SIMD3<Double>) -> Shader.Argument { .float3(v.x, v.y, v.z) }

struct MoneyView: View {
    var bill: Bool
    /// Des dollars pour un billet, des cents pour une pièce.
    var value: Int
    /// 1 : la taille dans un porte-monnaie de 395 points de large.
    var scale = 1.0
    var axes = Axes.flat
    @Environment(\.displayScale) private var displayScale

    private var coin: Coin { Coin(rawValue: value) ?? .penny }
    private var half: Double { bill ? Note.half * scale : 0 }
    private var radius: Double { (bill ? Note.halfHeight : coin.radius) * scale }
    var side: Double { 2 * (half + radius * 1.1) + 6 }

    var body: some View {
        let rgb = bill ? Note.rgb : coin.rgb
        Rectangle()
            .fill(.white)
            .frame(width: side, height: side)
            .colorEffect(ShaderLibrary.pill(.float2(side / 2, side / 2), .float(1 / displayScale), f3(axes.x), f3(axes.y), f3(axes.z),
                                            .float4(bill ? Note.kind : Coin.kind, half, radius, 0),
                                            .float3(rgb.0, rgb.1, rgb.2), .float3(bill ? Double(value) : coin.strike, 0, 0)))
            .accessibilityHidden(true)
    }
}

/// Le porte-monnaie immobile, avec une somme dedans : pour l'accueil, le choix de l'objectif, l'abonnement.
struct PurseStill: View {
    var cents: Int
    var top = 20
    var full = 20
    var width: Double
    @Environment(\.displayScale) private var displayScale

    private static var cache: [String: [Float]] = [:]
    private var margin: Double { 22 }
    private var box: Box { Box(x: margin, y: margin, w: width, h: width * 0.97) }

    private var rows: [Float] {
        let key = "\(cents)/\(top)/\(full)/\(Int(width))"
        if let r = Self.cache[key] { return r }
        let scene = PurseScene()
        scene.fullCount = full
        scene.layout(box)
        scene.set(Purse(cents: cents, top: top), animated: false)
        let r = scene.rows()
        Self.cache[key] = r
        return r
    }

    var body: some View {
        let b = box, pills = rows
        Rectangle()
            .fill(.white)
            .frame(width: b.w + 2 * margin, height: b.h + 2 * margin + 8)
            .colorEffect(ShaderLibrary.pouch(
                .float(1 / displayScale),
                .float4(b.x, b.y, b.w, b.h),
                .float4(0, 1, Look.trim, 28),
                .float4(0, 0, 0, 60),
                .float4(0, 0, 0, 0),
                .float(0),
                .float(1),
                .floatArray(pills.isEmpty ? [0] : pills),
                .image(Image("Folds"))))
            .accessibilityHidden(true)
    }
}

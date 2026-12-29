import SwiftUI

// Une pilule en relief, dessinée par le shader `pill`.

extension PillTint {
    var color: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }
    /// Pour les anneaux : le blanc doit rester visible sur du blanc.
    var ringColor: Color { self == .white ? Color(white: 0.70) : color }
    var argument: Shader.Argument { .float3(rgb.0, rgb.1, rgb.2) }
}

/// L'orientation d'une pilule : ses trois axes dans l'espace de l'écran.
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
    static let flat = Axes(0, 0, 0.42)
}

private func f3(_ v: SIMD3<Double>) -> Shader.Argument { .float3(v.x, v.y, v.z) }

struct PillView: View {
    var shape: PillShape
    var tint: PillTint
    var tint2: PillTint = .white
    var radius: Double
    var axes = Axes.flat
    var open = 0.0
    @Environment(\.displayScale) private var displayScale

    private var half: Double { radius * shape.half / shape.radius }
    var side: Double { 2 * (half + radius * (shape == .drop ? 1.75 : 1.05) + radius * 0.5 * open) + 6 }

    var body: some View {
        Rectangle()
            .fill(.white)
            .frame(width: side, height: side)
            .colorEffect(ShaderLibrary.pill(.float2(side / 2, side / 2), .float(1 / displayScale), f3(axes.x), f3(axes.y), f3(axes.z),
                                            .float4(shape.kind, half, radius, open), tint.argument, tint2.argument))
            .accessibilityHidden(true)
    }
}

extension PillView {
    init(_ t: Treatment, height: Double, axes: Axes? = nil) {
        // Les formes allongées sont penchées, les autres de face : toutes tiennent dans la même case.
        let long = t.shape.half > 0
        let r = long ? height / 2 * 0.60 : t.shape == .drop ? height / 2 * 0.66 : height / 2 * 0.94
        self.init(shape: t.shape, tint: t.tint, tint2: t.tint2, radius: r, axes: axes ?? Axes(0, 0, t.shape == .drop ? 0.25 : long ? -0.42 : 0.42))
    }
}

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
        let r = long ? height / 2 * 0.53 : t.shape == .drop ? height / 2 * 0.66 : height / 2 * 0.94
        self.init(shape: t.shape, tint: t.tint, tint2: t.tint2, radius: r, axes: axes ?? Axes(0, 0, t.shape == .drop ? 0.25 : long ? -0.42 : 0.42))
    }
}

/// Une pilule hors du sachet, avec la lueur qu'elle laisse sur la page.
struct FloatingPill: View {
    var sprite: Sprite

    var body: some View {
        let p = sprite
        PillView(shape: p.shape, tint: p.c1, tint2: p.c2, radius: p.radius, axes: p.axes, open: p.open)
            .background {
                Circle()
                    .fill(RadialGradient(colors: [p.c1.color.opacity(0.20), p.c1.color.opacity(0)], center: .center, startRadius: 0, endRadius: p.radius * 1.7))
                    .frame(width: p.radius * 3.4, height: p.radius * 3.4)
                    .offset(y: p.radius * 0.34)
            }
            .opacity(p.alpha)
            .position(p.pos)
    }
}

/// Les miettes de pilule et les bouts de film. `centered` : les positions partent du milieu de la vue.
struct Splinters: View {
    var bits: [Bit]
    var centered: Bool

    var body: some View {
        Canvas { context, size in
            if centered { context.translateBy(x: size.width / 2, y: size.height / 2) }
            for b in bits {
                var c = context
                c.opacity = b.alpha
                c.translateBy(x: b.x, y: b.y)
                c.rotate(by: .radians(b.angle))
                let shape = Self.outline(b)
                if b.film {
                    c.fill(shape, with: .color(.white.opacity(0.92)))
                    c.stroke(shape, with: .color(Color(white: 0.72).opacity(0.7)), lineWidth: 0.6)
                } else {
                    c.fill(shape, with: .color(b.tint.color))
                    // Le dessous est dans l'ombre, comme sur la pilule.
                    c.rotate(by: .radians(-b.angle))
                    c.fill(shape.applying(CGAffineTransform(rotationAngle: b.angle)),
                           with: .linearGradient(Gradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.20)]), startPoint: CGPoint(x: 0, y: -b.size), endPoint: CGPoint(x: 0, y: b.size)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Un caillou irrégulier ; un bout de film est plus long que large.
    private static func outline(_ b: Bit) -> Path {
        let n = b.film ? 5 : 7
        var path = Path()
        for i in 0..<n {
            let a = 2 * .pi * Double(i) / Double(n), r = b.size * (0.68 + 0.5 * Bit.chance(b.seed, 20 + i))
            let q = CGPoint(x: cos(a) * r * (b.film ? 1.5 : 1), y: sin(a) * r * (b.film ? 0.55 : 0.86))
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        path.closeSubpath()
        return path
    }
}

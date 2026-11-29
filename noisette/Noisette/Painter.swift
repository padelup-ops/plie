import SwiftUI

// MARK: - Le dessin de la cuisinière, de la poêle et du beurre

/// Tout est dessiné vu de dessus dans un Canvas. Le repère de la poêle (-1 à 1) est placé à l'écran par un `Spot`.
enum Painter {
    /// Où la poêle se trouve à l'écran : son centre, et le nombre de points par unité.
    struct Spot {
        let c: CGPoint
        let k: CGFloat
    }

    static func layout(_ size: CGSize) -> Spot {
        let k = min(size.width * 0.435, size.height * 0.262)
        return Spot(c: CGPoint(x: size.width / 2, y: size.height * 0.455), k: k)
    }

    static func point(_ x: Double, _ y: Double, _ spot: Spot) -> CGPoint {
        CGPoint(x: spot.c.x + CGFloat(x) * spot.k, y: spot.c.y + CGFloat(y) * spot.k)
    }

    static func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Le contour de la poêle, agrandi de `grow` (pour le rebord).
    static func outline(_ shape: PanShape, grow: Double, _ spot: Spot) -> Path {
        let center = point(shape.x, shape.y, spot)
        if shape.k == "c" {
            return disc(center, CGFloat((shape.r ?? 1) + grow) * spot.k)
        }
        let w = CGFloat((shape.w ?? 1) + grow) * spot.k
        let h = CGFloat((shape.h ?? 1) + grow) * spot.k
        let corner = min(CGFloat((shape.rad ?? 0) + grow) * spot.k, min(w, h))
        return Path(roundedRect: CGRect(x: center.x - w, y: center.y - h, width: w * 2, height: h * 2),
                    cornerRadius: corner, style: .circular)
    }

    // MARK: Cuisinière

    static func stove(_ ctx: inout GraphicsContext, size: CGSize, level: Level, spot: Spot, clock: Double) {
        let k = spot.k
        let reach = max(size.width, size.height) * 0.8
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .radialGradient(Gradient(colors: [Ink.stoveLight, Ink.stove, Color(hex: 0x0C0D0F)]),
                                       center: spot.c, startRadius: 0, endRadius: reach))
        // La grille du brûleur
        for quarter in 0..<4 {
            let angle = Double.pi / 4 + Double(quarter) * Double.pi / 2
            var bar = Path()
            bar.move(to: point(cos(angle) * 0.3, sin(angle) * 0.3, spot))
            bar.addLine(to: point(cos(angle) * 1.55, sin(angle) * 1.55, spot))
            ctx.stroke(bar, with: .color(Color(hex: 0x08090A)), style: StrokeStyle(lineWidth: k * 0.11, lineCap: .round))
            ctx.stroke(bar, with: .color(Color.white.opacity(0.05)), style: StrokeStyle(lineWidth: k * 0.02, lineCap: .round))
        }
        // La couronne de flammes, qui dépasse sous la poêle
        let ring = min(level.shape.halfWidth, level.shape.halfHeight) + 0.1
        let flicker = 0.78 + 0.22 * sin(clock * 9) * sin(clock * 5.3)
        let outer = ring + 0.22
        let stops = [
            Gradient.Stop(color: Ink.flame.opacity(0), location: CGFloat((ring - 0.16) / outer)),
            Gradient.Stop(color: Ink.flame.opacity(0.8 * flicker), location: CGFloat(ring / outer)),
            Gradient.Stop(color: Ink.flame.opacity(0), location: 1),
        ]
        ctx.fill(disc(spot.c, CGFloat(outer) * k),
                 with: .radialGradient(Gradient(stops: stops), center: spot.c, startRadius: 0, endRadius: CGFloat(outer) * k))
    }

    // MARK: Poêle

    static func pan(_ ctx: inout GraphicsContext, level: Level, spot: Spot, handle: Bool) {
        let k = spot.k
        let shape = level.shape
        let rim = Color(code: level.rim)
        let base = Color(code: level.pan)
        let center = point(shape.x, shape.y, spot)

        let shadowSpot = Spot(c: CGPoint(x: spot.c.x + k * 0.03, y: spot.c.y + k * 0.07), k: k)
        ctx.fill(outline(shape, grow: 0.1, shadowSpot), with: .color(Color.black.opacity(0.45)))

        if handle {
            let top = center.y + CGFloat(shape.halfHeight) * k
            let grip = CGRect(x: center.x - k * 0.13, y: top, width: k * 0.26, height: k * 1.0)
            ctx.fill(Path(roundedRect: grip, cornerRadius: k * 0.11),
                     with: .linearGradient(Gradient(colors: [Color(hex: 0x3A3D43), Color(hex: 0x1A1C1F), Color(hex: 0x2B2D31)]),
                                           startPoint: CGPoint(x: grip.minX, y: grip.midY), endPoint: CGPoint(x: grip.maxX, y: grip.midY)))
            let hole = CGRect(x: center.x - k * 0.04, y: grip.maxY - k * 0.2, width: k * 0.08, height: k * 0.12)
            ctx.fill(Path(roundedRect: hole, cornerRadius: k * 0.04), with: .color(Color(hex: 0x0E0F11)))
            let neck = CGRect(x: center.x - k * 0.1, y: top - k * 0.02, width: k * 0.2, height: k * 0.24)
            ctx.fill(Path(roundedRect: neck, cornerRadius: k * 0.04), with: .color(rim))
            ctx.fill(Path(roundedRect: neck, cornerRadius: k * 0.04), with: .color(Color.black.opacity(0.25)))
            for side in [-1.0, 1.0] {
                let rivet = CGPoint(x: center.x + CGFloat(side) * k * 0.05, y: top + k * 0.13)
                ctx.fill(disc(rivet, k * 0.018), with: .color(Color.white.opacity(0.55)))
            }
        }

        let outer = outline(shape, grow: 0.085, spot)
        let lip = outline(shape, grow: 0.025, spot)
        let inner = outline(shape, grow: 0, spot)
        let light = CGPoint(x: spot.c.x - k, y: spot.c.y - k)
        let dark = CGPoint(x: spot.c.x + k, y: spot.c.y + k)
        ctx.fill(outer, with: .color(rim))
        ctx.fill(outer, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.4), Color.white.opacity(0), Color.black.opacity(0.45)]),
                                              startPoint: light, endPoint: dark))
        ctx.fill(lip, with: .color(Color.black.opacity(0.42)))
        ctx.fill(inner, with: .color(base))

        // Le relief du fond : creux (wok), bombé, ou presque plat.
        let bowl = level.bowl ?? 0
        let span = CGFloat(max(shape.halfWidth, shape.halfHeight)) * k
        let relief: Gradient
        if bowl > 0 {
            relief = Gradient(stops: [.init(color: Color.black.opacity(0.5), location: 0), .init(color: Color.black.opacity(0.08), location: 0.7),
                                      .init(color: Color.white.opacity(0.08), location: 1)])
        } else if bowl < 0 {
            relief = Gradient(stops: [.init(color: Color.white.opacity(0.2), location: 0), .init(color: Color.white.opacity(0.02), location: 0.6),
                                      .init(color: Color.black.opacity(0.3), location: 1)])
        } else {
            relief = Gradient(stops: [.init(color: Color.white.opacity(0.07), location: 0), .init(color: Color.white.opacity(0), location: 0.6),
                                      .init(color: Color.black.opacity(0.24), location: 1)])
        }
        ctx.fill(inner, with: .radialGradient(relief, center: center, startRadius: 0, endRadius: span))
        if bowl != 0 {
            for share in [0.3, 0.55, 0.8] {
                ctx.stroke(disc(center, CGFloat(share) * span), with: .color(Color.white.opacity(0.05)), lineWidth: max(1, k * 0.006))
            }
        }

        if level.ridges == true {
            var grooves = ctx
            grooves.clip(to: inner)
            for row in stride(from: -0.9375, through: 0.94, by: 0.125) {
                var line = Path()
                line.move(to: point(-1.1, row, spot))
                line.addLine(to: point(1.1, row, spot))
                grooves.stroke(line, with: .color(Color.black.opacity(0.45)), lineWidth: k * 0.034)
                var shine = Path()
                shine.move(to: point(-1.1, row - 0.026, spot))
                shine.addLine(to: point(1.1, row - 0.026, spot))
                grooves.stroke(shine, with: .color(Color.white.opacity(0.08)), lineWidth: max(1, k * 0.01))
            }
        }
    }

    /// Le voile de beurre : on remplit de doré là où l'image `mask` est opaque.
    static func film(_ ctx: inout GraphicsContext, level: Level, spot: Spot, mask: CGImage, tilt: (x: Double, y: Double)) {
        let k = spot.k
        let inner = outline(level.shape, grow: 0, spot)
        let grid = CGRect(x: spot.c.x - k, y: spot.c.y - k, width: k * 2, height: k * 2)
        let picture = Image(decorative: mask, scale: 1).interpolation(.high)
        let glint = CGPoint(x: spot.c.x - k * CGFloat(0.3 + 0.3 * tilt.x), y: spot.c.y - k * CGFloat(0.35 + 0.3 * tilt.y))
        ctx.drawLayer { layer in
            layer.clip(to: inner)
            layer.clipToLayer { hole in
                hole.draw(picture, in: grid)
            }
            layer.fill(Path(grid), with: .linearGradient(Gradient(colors: [Color(hex: 0xFFDC6A, opacity: 0.78), Color(hex: 0xE7A52A, opacity: 0.74)]),
                                                         startPoint: CGPoint(x: grid.minX, y: grid.minY), endPoint: CGPoint(x: grid.maxX, y: grid.maxY)))
            layer.fill(disc(glint, k * 0.7), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.3), Color.white.opacity(0)]),
                                                                  center: glint, startRadius: 0, endRadius: k * 0.7))
        }
    }

    /// Poêle entièrement nappée (vignettes du menu).
    static func gold(_ ctx: inout GraphicsContext, level: Level, spot: Spot) {
        let inner = outline(level.shape, grow: 0, spot)
        let k = spot.k
        ctx.fill(inner, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFDC6A, opacity: 0.8), Color(hex: 0xE7A52A, opacity: 0.76)]),
                                              startPoint: CGPoint(x: spot.c.x - k, y: spot.c.y - k), endPoint: CGPoint(x: spot.c.x + k, y: spot.c.y + k)))
    }

    /// Les dernières zones sèches, qui clignotent.
    static func dry(_ ctx: inout GraphicsContext, level: Level, spot: Spot, mask: CGImage, clock: Double) {
        let k = spot.k
        let inner = outline(level.shape, grow: 0, spot)
        let grid = CGRect(x: spot.c.x - k, y: spot.c.y - k, width: k * 2, height: k * 2)
        let picture = Image(decorative: mask, scale: 1).interpolation(.high)
        let pulse = 0.45 + 0.4 * (0.5 + 0.5 * sin(clock * 7))
        ctx.drawLayer { layer in
            layer.opacity = pulse
            layer.clip(to: inner)
            layer.clipToLayer { hole in
                hole.draw(picture, in: grid)
            }
            layer.fill(Path(grid), with: .color(Ink.hint))
        }
    }

    // MARK: Obstacles

    static func bump(_ ctx: inout GraphicsContext, _ bump: Bump, at place: (x: Double, y: Double), level: Level, spot: Spot, turn: Double) {
        let k = spot.k
        let p = point(place.x, place.y, spot)
        let r = CGFloat(bump.r) * k
        let lit = CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.35)
        ctx.fill(disc(CGPoint(x: p.x + r * 0.12, y: p.y + r * 0.22), r * 1.02), with: .color(Color.black.opacity(0.4)))

        switch bump.look ?? "metal" {
        case "tomato":
            ctx.fill(disc(p, r), with: .radialGradient(Gradient(colors: [Color(hex: 0xFF8A70), Color(hex: 0xE5392C), Color(hex: 0xA51C17)]),
                                                       center: lit, startRadius: 0, endRadius: r * 1.5))
            var leaves = ctx
            leaves.translateBy(x: p.x, y: p.y)
            leaves.rotate(by: .radians(turn))
            var star = Path()
            for tip in 0..<10 {
                let angle = Double(tip) * Double.pi / 5
                let reach = (tip % 2 == 0 ? 0.46 : 0.14) * r
                let corner = CGPoint(x: CGFloat(cos(angle)) * reach, y: CGFloat(sin(angle)) * reach)
                if tip == 0 { star.move(to: corner) } else { star.addLine(to: corner) }
            }
            star.closeSubpath()
            leaves.fill(star, with: .color(Color(hex: 0x3F8F3A)))
            ctx.fill(disc(CGPoint(x: p.x - r * 0.42, y: p.y - r * 0.45), r * 0.16), with: .color(Color.white.opacity(0.55)))
        case "garlic":
            ctx.fill(disc(p, r), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFFDF6), Color(hex: 0xEDE1CB), Color(hex: 0xC2AE8E)]),
                                                       center: lit, startRadius: 0, endRadius: r * 1.5))
            for bend in [-0.5, 0.0, 0.5] {
                var seam = Path()
                seam.move(to: CGPoint(x: p.x, y: p.y - r * 0.82))
                seam.addQuadCurve(to: CGPoint(x: p.x, y: p.y + r * 0.82), control: CGPoint(x: p.x + r * CGFloat(bend) * 2, y: p.y))
                ctx.stroke(seam, with: .color(Color(hex: 0xA8926E, opacity: 0.55)), lineWidth: max(1, r * 0.06))
            }
            ctx.fill(disc(CGPoint(x: p.x, y: p.y - r * 0.82), r * 0.1), with: .color(Color(hex: 0xA8926E)))
        case "lemon":
            ctx.fill(disc(p, r), with: .color(Color(hex: 0xF4C91F)))
            ctx.fill(disc(p, r * 0.88), with: .color(Color(hex: 0xFFF8CF)))
            ctx.fill(disc(p, r * 0.78), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF08A), Color(hex: 0xF7D63A)]),
                                                              center: p, startRadius: 0, endRadius: r * 0.78))
            for slice in 0..<8 {
                let angle = Double(slice) * Double.pi / 4
                var cut = Path()
                cut.move(to: p)
                cut.addLine(to: CGPoint(x: p.x + CGFloat(cos(angle)) * r * 0.78, y: p.y + CGFloat(sin(angle)) * r * 0.78))
                ctx.stroke(cut, with: .color(Color(hex: 0xFFF8CF)), lineWidth: max(1, r * 0.07))
            }
            ctx.fill(disc(p, r * 0.1), with: .color(Color(hex: 0xFFF8CF)))
        default:
            // Une cheminée de moule : le même métal que le rebord.
            ctx.fill(disc(p, r), with: .color(Color(code: level.rim)))
            ctx.fill(disc(p, r), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.4), Color.white.opacity(0), Color.black.opacity(0.45)]),
                                                       startPoint: CGPoint(x: p.x - r, y: p.y - r), endPoint: CGPoint(x: p.x + r, y: p.y + r)))
            ctx.fill(disc(p, r * 0.5), with: .radialGradient(Gradient(colors: [Color(hex: 0x050506), Color(hex: 0x1C1E21)]),
                                                             center: p, startRadius: 0, endRadius: r * 0.5))
        }
    }

    // MARK: Beurre

    static func butter(_ ctx: inout GraphicsContext, game: Game, spot: Spot) {
        let k = spot.k
        let p = point(game.px, game.py, spot)
        let r = CGFloat(game.radius) * k
        let half = r * CGFloat(Game.body) * 0.74

        // La flaque fondue autour du morceau
        ctx.fill(disc(p, r), with: .radialGradient(Gradient(stops: [.init(color: Color(hex: 0xFFF3B0, opacity: 0.85), location: 0),
                                                                    .init(color: Color(hex: 0xFFE27A, opacity: 0.5), location: 0.72),
                                                                    .init(color: Color(hex: 0xFFE27A, opacity: 0), location: 1)]),
                                                   center: p, startRadius: 0, endRadius: r))

        // Le morceau : il tourne un peu en glissant, mais son épaisseur reste vers le bas de l'écran.
        var pat = ctx
        pat.translateBy(x: p.x, y: p.y)
        pat.rotate(by: .radians(game.spin))
        let down = CGPoint(x: CGFloat(sin(game.spin)), y: CGFloat(cos(game.spin)))
        let top = CGRect(x: -half, y: -half, width: half * 2, height: half * 2)
        let corner = half * 0.28
        pat.fill(Path(roundedRect: top.offsetBy(dx: down.x * half * 0.34, dy: down.y * half * 0.34), cornerRadius: corner),
                 with: .color(Color.black.opacity(0.28)))
        pat.fill(Path(roundedRect: top.offsetBy(dx: down.x * half * 0.16, dy: down.y * half * 0.16), cornerRadius: corner),
                 with: .color(Color(hex: 0xDDAA2C)))
        pat.fill(Path(roundedRect: top, cornerRadius: corner),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF6BE), Color(hex: 0xFFDE66)]),
                                       startPoint: CGPoint(x: -half, y: -half), endPoint: CGPoint(x: half, y: half)))
        let gleam = CGRect(x: -half * 0.72, y: -half * 0.74, width: half * 0.95, height: half * 0.26)
        pat.fill(Path(roundedRect: gleam, cornerRadius: half * 0.13), with: .color(Color.white.opacity(0.6)))
    }

    // MARK: La scène complète

    static func scene(_ ctx: inout GraphicsContext, size: CGSize, game: Game, now: Date) {
        let spot = layout(size)
        let level = game.level
        let k = spot.k
        let inner = outline(level.shape, grow: 0, spot)

        stove(&ctx, size: size, level: level, spot: spot, clock: game.clock)
        pan(&ctx, level: level, spot: spot, handle: true)

        if game.done > 0, let mask = game.filmImage {
            film(&ctx, level: level, spot: spot, mask: mask, tilt: (game.tiltX, game.tiltY))
        }
        if game.showsDry, let mask = game.dryImage {
            dry(&ctx, level: level, spot: spot, mask: mask, clock: game.clock)
        }

        // Les bulles du beurre qui grésille
        for bubble in game.bubbles {
            let age = min(1, max(0, (game.clock - bubble.born) / 0.7))
            let radius = CGFloat(bubble.size * (0.6 + 1.2 * age)) * k
            ctx.stroke(disc(point(bubble.x, bubble.y, spot), radius), with: .color(Color.white.opacity(0.55 * (1 - age))), lineWidth: max(1, k * 0.006))
        }

        for bump in level.obstacles {
            let place = bump.place(at: game.time)
            Painter.bump(&ctx, bump, at: (place.x, place.y), level: level, spot: spot, turn: game.time * (bump.orbit ?? 0) * 2)
        }

        // Une ombre portée par le rebord, pour asseoir le tout
        var edge = ctx
        edge.clip(to: inner)
        edge.stroke(inner, with: .color(Color.black.opacity(0.3)), lineWidth: k * 0.05)

        guard let end = game.finishedAt else {
            butter(&ctx, game: game, spot: spot)
            return
        }

        // Fin de niveau : un reflet traverse la poêle, puis elle scintille.
        let since = now.timeIntervalSince(end)
        var glow = ctx
        glow.clip(to: inner)
        if since < 1.0 {
            let x = spot.c.x + k * CGFloat(-1.7 + 3.4 * since / 1.0)
            var band = Path()
            band.move(to: CGPoint(x: x - k * 0.1, y: spot.c.y - k * 1.1))
            band.addLine(to: CGPoint(x: x + k * 0.35, y: spot.c.y - k * 1.1))
            band.addLine(to: CGPoint(x: x + k * 0.05, y: spot.c.y + k * 1.1))
            band.addLine(to: CGPoint(x: x - k * 0.4, y: spot.c.y + k * 1.1))
            band.closeSubpath()
            glow.fill(band, with: .color(Color.white.opacity(0.45)))
        }
        let places: [(Double, Double)] = [(-0.42, -0.38), (0.36, -0.52), (0.5, 0.2), (-0.3, 0.44), (0.05, -0.05)]
        for (number, place) in places.enumerated() {
            if level.shape.distance(place.0, place.1) > -0.12 { continue }
            let twinkle = max(0, sin(since * 2.6 + Double(number) * 1.3))
            let reach = k * CGFloat(0.05 + 0.1 * twinkle)
            let c = point(place.0, place.1, spot)
            var spark = Path()
            for tip in 0..<8 {
                let angle = Double(tip) * Double.pi / 4
                let d = tip % 2 == 0 ? reach : reach * 0.22
                let corner = CGPoint(x: c.x + CGFloat(cos(angle)) * d, y: c.y + CGFloat(sin(angle)) * d)
                if tip == 0 { spark.move(to: corner) } else { spark.addLine(to: corner) }
            }
            spark.closeSubpath()
            glow.fill(spark, with: .color(Color.white.opacity(0.85 * twinkle)))
        }
    }
}

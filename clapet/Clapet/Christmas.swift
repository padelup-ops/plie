import SwiftUI

// MARK: - Noël dans Foldly
//
// Du 1er décembre au 6 janvier : une guirlande lumineuse en haut de l'accueil et un peu de neige, par-dessus tous les
// thèmes (rien ne se touche : les appuis passent au travers). Désactivable dans les Réglages (Apparence).
// Les mouvements réduits d'iOS : la guirlande reste allumée sans clignoter, pas de neige.

enum Christmas {
    static let key = "christmasDecor"

    static var season: Bool {
        let c = Calendar.current.dateComponents([.month, .day], from: Date())
        guard let m = c.month, let d = c.day else { return false }
        return m == 12 || (m == 1 && d <= 6)
    }

    /// Les décorations à l'écran : la saison, et le réglage allumé (par défaut).
    static var show: Bool {
        season && (UserDefaults.standard.object(forKey: key) as? Bool ?? true)
    }
}

/// La guirlande et la neige, posées sur l'accueil.
struct ChristmasDecor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                if !reduceMotion { Snowfall() }
                Garland(width: g.size.width, twinkle: !reduceMotion)
                    .frame(height: 34)
                    .padding(.top, max(0, g.safeAreaInsets.top - 6))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Une guirlande en festons, avec des ampoules colorées qui scintillent doucement.
struct Garland: View {
    let width: CGFloat
    var twinkle = true

    private static let colors: [Color] = [
        Color(red: 0.95, green: 0.22, blue: 0.24), Color(red: 1.0, green: 0.78, blue: 0.2),
        Color(red: 0.2, green: 0.78, blue: 0.42), Color(red: 0.3, green: 0.62, blue: 1.0),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !twinkle)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let swags = max(3, Int(size.width / 110))
                let span = size.width / CGFloat(swags)
                let sag: CGFloat = 12
                var wire = Path()
                wire.move(to: CGPoint(x: 0, y: 4))
                for i in 0..<swags {
                    let x0 = CGFloat(i) * span
                    wire.addQuadCurve(to: CGPoint(x: x0 + span, y: 4), control: CGPoint(x: x0 + span / 2, y: 4 + 2 * sag))
                }
                ctx.stroke(wire, with: .color(Color(red: 0.12, green: 0.35, blue: 0.18)), lineWidth: 2)
                // Les ampoules, le long de chaque feston.
                let perSwag = 5
                for i in 0..<swags {
                    for k in 0..<perSwag {
                        let u = (CGFloat(k) + 0.5) / CGFloat(perSwag)
                        let x0 = CGFloat(i) * span
                        // Point sur la courbe de Bézier quadratique.
                        let px = x0 + span * u
                        let py = 4 + 2 * sag * 2 * u * (1 - u)
                        let n = i * perSwag + k
                        let base = Self.colors[n % Self.colors.count]
                        let glow = twinkle ? 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 2.2 + Double(n) * 1.7)) : 1
                        let bulb = CGRect(x: px - 3.5, y: py + 2, width: 7, height: 10)
                        ctx.fill(Path(ellipseIn: bulb.insetBy(dx: -5, dy: -5)), with: .color(base.opacity(0.22 * glow)))
                        ctx.fill(Path(roundedRect: bulb, cornerRadius: 3.5), with: .color(base.opacity(glow)))
                        ctx.fill(Path(CGRect(x: px - 2, y: py, width: 4, height: 3)), with: .color(Color(white: 0.75)))
                    }
                }
            }
        }
        .frame(width: width)
    }
}

/// Quelques flocons qui tombent lentement (blancs dans le noir, bleutés sur fond clair).
struct Snowfall: View {
    @Environment(\.colorScheme) private var scheme

    private struct Flake { let x: Double; let speed: Double; let size: Double; let drift: Double; let phase: Double }
    private static let flakes: [Flake] = (0..<36).map { i in
        var g = SystemRandomNumberGenerator()
        _ = i
        return Flake(x: Double.random(in: 0...1, using: &g), speed: Double.random(in: 0.025...0.06, using: &g),
                     size: Double.random(in: 2...4.5, using: &g), drift: Double.random(in: 6...18, using: &g),
                     phase: Double.random(in: 0...6.28, using: &g))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let color = scheme == .dark ? Color.white : Color(red: 0.62, green: 0.75, blue: 0.88)
                for f in Self.flakes {
                    let y = ((t * f.speed + f.phase).truncatingRemainder(dividingBy: 1)) * (size.height + 20) - 10
                    let x = f.x * size.width + sin(t * 0.8 + f.phase) * f.drift
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: f.size, height: f.size)),
                             with: .color(color.opacity(scheme == .dark ? 0.55 : 0.7)))
                }
            }
        }
    }
}

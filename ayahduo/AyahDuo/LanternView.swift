import SwiftUI
import UIKit

// La lanterne du Ramadan (un fanous), dessinée à la main : éteinte, elle attend ; allumée, elle brille et ne s'éteint
// plus. Et le ciel de nuit derrière elle : un dégradé, des étoiles fixes, un croissant de lune.

/// Le contour d'une lanterne : un anneau, un chapeau, un corps de verre, un pied.
struct LanternParts {
    var rect: CGRect

    private func x(_ f: CGFloat) -> CGFloat { rect.minX + rect.width * f }
    private func y(_ f: CGFloat) -> CGFloat { rect.minY + rect.height * f }

    /// L'anneau pour la suspendre.
    var ring: Path {
        Path(ellipseIn: CGRect(x: x(0.41), y: y(0.0), width: rect.width * 0.18, height: rect.height * 0.12))
    }

    /// Le chapeau : un petit dôme.
    var cap: Path {
        var p = Path()
        p.move(to: CGPoint(x: x(0.24), y: y(0.30)))
        p.addQuadCurve(to: CGPoint(x: x(0.50), y: y(0.10)), control: CGPoint(x: x(0.27), y: y(0.13)))
        p.addQuadCurve(to: CGPoint(x: x(0.76), y: y(0.30)), control: CGPoint(x: x(0.73), y: y(0.13)))
        p.closeSubpath()
        return p
    }

    /// Le verre : plus large au milieu.
    var glass: Path {
        var p = Path()
        p.move(to: CGPoint(x: x(0.28), y: y(0.32)))
        p.addLine(to: CGPoint(x: x(0.72), y: y(0.32)))
        p.addQuadCurve(to: CGPoint(x: x(0.66), y: y(0.84)), control: CGPoint(x: x(0.96), y: y(0.58)))
        p.addLine(to: CGPoint(x: x(0.34), y: y(0.84)))
        p.addQuadCurve(to: CGPoint(x: x(0.28), y: y(0.32)), control: CGPoint(x: x(0.04), y: y(0.58)))
        p.closeSubpath()
        return p
    }

    /// Les montants du verre.
    var ribs: Path {
        var p = Path()
        p.move(to: CGPoint(x: x(0.50), y: y(0.32)))
        p.addLine(to: CGPoint(x: x(0.50), y: y(0.84)))
        p.move(to: CGPoint(x: x(0.38), y: y(0.32)))
        p.addQuadCurve(to: CGPoint(x: x(0.41), y: y(0.84)), control: CGPoint(x: x(0.27), y: y(0.58)))
        p.move(to: CGPoint(x: x(0.62), y: y(0.32)))
        p.addQuadCurve(to: CGPoint(x: x(0.59), y: y(0.84)), control: CGPoint(x: x(0.73), y: y(0.58)))
        return p
    }

    var base: Path {
        Path(roundedRect: CGRect(x: x(0.26), y: y(0.86), width: rect.width * 0.48, height: rect.height * 0.12), cornerRadius: rect.height * 0.04)
    }

    /// La flamme, au cœur du verre.
    var flame: Path {
        var p = Path()
        p.move(to: CGPoint(x: x(0.50), y: y(0.42)))
        p.addQuadCurve(to: CGPoint(x: x(0.50), y: y(0.76)), control: CGPoint(x: x(0.72), y: y(0.66)))
        p.addQuadCurve(to: CGPoint(x: x(0.50), y: y(0.42)), control: CGPoint(x: x(0.28), y: y(0.66)))
        p.closeSubpath()
        return p
    }
}

struct LanternView: View {
    var lit: Bool
    /// Le numéro du jour, écrit sur le pied.
    var number: Int?
    /// La lanterne du jour : elle respire doucement.
    var today = false
    /// Fermée sans l'abonnement.
    var locked = false
    /// Sur le ciel de nuit (sinon sur le papier clair).
    var onNight = true

    @State private var breathe = false

    var body: some View {
        GeometryReader { geo in
            let parts = LanternParts(rect: CGRect(origin: .zero, size: geo.size))
            let metal = lit ? Look.goldDeep : (onNight ? Color.white.opacity(0.30) : Look.faint)
            ZStack {
                if lit {
                    // Le halo.
                    Circle()
                        .fill(RadialGradient(colors: [Look.gold.opacity(0.55), Look.gold.opacity(0)], center: .center, startRadius: 0, endRadius: geo.size.width * 0.75))
                        .frame(width: geo.size.width * 1.5, height: geo.size.width * 1.5)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.58)
                        .scaleEffect(breathe ? 1.06 : 0.96)
                }
                parts.ring.stroke(metal, lineWidth: max(1.5, geo.size.width * 0.05))
                parts.cap.fill(metal)
                parts.glass.fill(
                    lit ? LinearGradient(colors: [Color(red: 1, green: 0.93, blue: 0.62), Look.gold, Look.ember], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [onNight ? Color.white.opacity(0.10) : Look.hair, onNight ? Color.white.opacity(0.05) : Look.hair.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                )
                if lit {
                    parts.flame.fill(Color.white.opacity(0.85))
                }
                parts.ribs.stroke(metal.opacity(lit ? 0.75 : 1), lineWidth: max(1, geo.size.width * 0.03))
                parts.glass.stroke(metal, lineWidth: max(1.5, geo.size.width * 0.045))
                parts.base.fill(metal)
                if today && !lit {
                    parts.glass.stroke(Look.gold, lineWidth: max(2, geo.size.width * 0.06))
                        .opacity(breathe ? 1 : 0.35)
                }
                if locked && !lit {
                    Image(systemName: "lock.fill")
                        .font(.system(size: geo.size.width * 0.24, weight: .bold))
                        .foregroundStyle(onNight ? Color.white.opacity(0.55) : Look.grey)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.58)
                } else if let number {
                    Text("\(number)")
                        .font(Look.font(geo.size.width * 0.30, .heavy))
                        .foregroundStyle(lit ? Look.ink.opacity(0.78) : (onNight ? Color.white.opacity(0.6) : Look.grey))
                        .minimumScaleFactor(0.5)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.585)
                }
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .onAppear {
            guard (lit || today), Launch.shot == nil, !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true }
        }
        .accessibilityHidden(true)
    }
}

/// Le ciel de nuit : un dégradé, des étoiles toujours aux mêmes places, un croissant.
struct NightSky: View {
    var moon = true

    /// Des étoiles semées une fois pour toutes (un petit générateur, toujours le même tirage).
    private static let stars: [(x: Double, y: Double, r: Double, a: Double)] = {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> Double {
            seed ^= seed << 13
            seed ^= seed >> 7
            seed ^= seed << 17
            return Double(seed % 10_000) / 10_000
        }
        return (0..<70).map { _ in (next(), next(), 0.6 + next() * 1.4, 0.35 + next() * 0.65) }
    }()

    var body: some View {
        ZStack {
            LinearGradient(colors: [Look.nightDeep, Look.night, Look.dusk], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                for star in Self.stars {
                    let rect = CGRect(x: star.x * size.width, y: star.y * size.height * 0.85, width: star.r * 2, height: star.r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(star.a)))
                }
            }
            if moon {
                GeometryReader { geo in
                    Crescent()
                        .fill(Color(red: 1, green: 0.95, blue: 0.78))
                        .frame(width: 54, height: 54)
                        .shadow(color: Look.gold.opacity(0.6), radius: 14)
                        .position(x: geo.size.width - 58, y: 74)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Un croissant de lune.
struct Crescent: Shape {
    func path(in rect: CGRect) -> Path {
        let full = Path(ellipseIn: rect)
        let bite = Path(ellipseIn: rect.offsetBy(dx: rect.width * 0.28, dy: -rect.height * 0.10).insetBy(dx: rect.width * 0.06, dy: rect.height * 0.06))
        return full.subtracting(bite)
    }
}

/// Des étoiles qui jaillissent quand le parent donne l'étoile ou qu'une lanterne s'allume.
struct StarBurst: View {
    var running: Bool
    var color: Color = Look.gold

    var body: some View {
        ZStack {
            ForEach(0..<10, id: \.self) { i in
                let angle = Double(i) / 10 * 2 * Double.pi
                Image(systemName: i % 2 == 0 ? "star.fill" : "sparkle")
                    .font(.system(size: i % 2 == 0 ? 22 : 16, weight: .bold))
                    .foregroundStyle(color)
                    .offset(x: running ? cos(angle) * 120 : 0, y: running ? sin(angle) * 120 : 0)
                    .scaleEffect(running ? 1 : 0.2)
                    .opacity(running ? 0 : 1)
                    .animation(.easeOut(duration: 1.1).delay(Double(i % 3) * 0.05), value: running)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

import SwiftUI
import UIKit

// Les lanternes du Ramadan : éteinte, une lanterne dort ; allumée, elle brille et ne s'éteint plus. Et la nuit
// derrière elles : quelques étoiles fixes, un croissant de lune.

/// Une lanterne du Ramadan, vue de près : la même que les compagnes (Mascot.swift), avec son jour écrit sur le pied.
struct LanternView: View {
    var lit: Bool
    /// Le numéro du jour, écrit sur le pied.
    var number: Int?
    /// La lanterne du jour : elle respire doucement.
    var today = false
    /// Fermée sans l'abonnement.
    var locked = false
    /// Sur la nuit (sinon sur le blanc).
    var onNight = true

    @State private var breathe = false

    var body: some View {
        Mascot(hue: .violet, pose: lit ? .cheer : .idle, eyes: lit ? .happy : (today ? .open : .sleep), lit: lit, glow: lit, onNight: onNight, blank: locked && !lit)
            .overlay {
                GeometryReader { geo in
                    let u = geo.size.width / 200
                    if locked && !lit {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 44 * u, weight: .bold))
                            .foregroundStyle(onNight ? Look.nightMute : Look.mute)
                            .position(x: 100 * u, y: 156 * u)
                    }
                    if let number {
                        Text(String(number))
                            .font(Look.caps(22 * u))
                            .foregroundStyle(.white)
                            .position(x: 100 * u, y: 228 * u)
                    }
                }
            }
            .scaleEffect(breathe ? 1.04 : 1, anchor: .bottom)
            .onAppear {
                guard today, !lit, Launch.shot == nil, !UIAccessibility.isReduceMotionEnabled else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { breathe = true }
            }
            .accessibilityHidden(true)
    }
}

/// Une lanterne du calendrier : un rond sur son chant. Allumée, elle est en or ; celle du jour est cerclée d'or ;
/// les autres attendent dans la nuit.
struct LanternNode: View {
    var day: Int
    var lit: Bool
    var today = false
    var locked = false
    var size: CGFloat = 54

    var body: some View {
        ZStack {
            if locked && !lit {
                Image(systemName: "lock.fill").font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(Color(hex: 0x5B68BA))
            } else {
                Text(String(day)).font(Look.caps(size * 0.32)).foregroundStyle(lit ? Look.ink : (today ? Look.gold : Color(hex: 0x7F8BD6)))
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(lit ? Look.gold : Look.nightLift))
        .overlay {
            if !lit { Circle().strokeBorder(today ? Look.gold : Look.nightLine, lineWidth: today ? 3 : 2) }
        }
        .background(Circle().fill(lit ? Look.goldDeep : Look.nightEdge).offset(y: 5))
        .background {
            // Le halo de celles qui brillent.
            if lit || today { Circle().fill(Look.gold.opacity(lit ? 0.16 : 0.22)).padding(-7).offset(y: 2) }
        }
        .padding(.bottom, 5)
    }
}

/// La nuit : des étoiles toujours aux mêmes places, un croissant en haut à droite.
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
        return (0..<34).map { _ in (next(), next(), 0.8 + next() * 1.2, 0.4 + next() * 0.5) }
    }()

    var body: some View {
        ZStack {
            Look.night
            Canvas { context, size in
                for star in Self.stars {
                    let rect = CGRect(x: star.x * size.width, y: star.y * size.height * 0.9, width: star.r * 2, height: star.r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(star.a)))
                }
            }
            if moon {
                GeometryReader { geo in
                    Crescent()
                        .fill(Look.gold)
                        .frame(width: 50, height: 50)
                        .position(x: geo.size.width - 52, y: 92)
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
                Image(systemName: "star.fill")
                    .font(.system(size: i % 2 == 0 ? 22 : 14, weight: .bold))
                    .foregroundStyle(i % 3 == 0 ? Look.bright(i) : color)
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

import SwiftUI

// Les mouvements partagés : courbes, coche, titre qui se barre, pétales de la rosace, page qui se referme en bouton.
// Quand les animations sont réduites dans les réglages de l'iPhone, tout arrive en place d'un coup.

enum Ease {
    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    /// L'avancement, de 0 à 1, d'un mouvement qui commence à `from` et dure `length` secondes.
    static func part(_ t: Double, _ from: Double, _ length: Double) -> Double { clamp((t - from) / length) }
    static func inOut(_ x: Double) -> Double {
        if x < 0.5 { return 4 * x * x * x }
        let y = 2 - 2 * x
        return 1 - y * y * y / 2
    }
    static func out(_ x: Double) -> Double {
        let y = 1 - x
        return 1 - y * y * y
    }
    /// Arrive un peu trop loin, puis revient.
    static func back(_ x: Double) -> Double {
        let y = x - 1
        return 1 + 2.70158 * y * y * y + 1.70158 * y * y
    }
    static func mix(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
    static func mix(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * CGFloat(p), y: a.y + (b.y - a.y) * CGFloat(p))
    }
}

// MARK: - Cocher une tâche

/// La coche, tracée d'un trait.
struct Tick: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.37, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

/// Le titre d'une tâche : quand elle est faite, un trait le barre de gauche à droite.
struct TaskTitle: View {
    let text: String
    let font: Font
    let done: Bool
    var lines = 2
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(Theme.ink)
            .lineLimit(lines)
            .multilineTextAlignment(.leading)
            .overlay(alignment: .topLeading) {
                Text(text)
                    .strikethrough(true, color: Theme.ink)
                    .font(font)
                    .foregroundStyle(Color.clear)
                    .lineLimit(lines)
                    .multilineTextAlignment(.leading)
                    .mask(alignment: .leading) { Rectangle().scaleEffect(x: done ? 1 : 0, anchor: .leading) }
                    .accessibilityHidden(true)
            }
            .animation(calm ? nil : .easeInOut(duration: 0.34), value: done)
    }
}

extension AnyTransition {
    /// Une ligne qui s'en va s'efface vite, avant que la suivante ne prenne sa place : les deux textes ne se croisent pas.
    static var leavingRow: AnyTransition {
        .asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.08)))
    }
}

// MARK: - La rosace

/// Un secteur de la rosace. `bloom` va de 0 (replié sur le moyeu) à 1 (en place) : il grandit en tournant, comme un pétale.
struct PetalShape: Shape {
    let geo: WheelGeometry
    let inner: Bool
    let index: Int
    var bloom: Double
    var gap: CGFloat = 1.6

    var animatableData: Double {
        get { bloom }
        set { bloom = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let grow = CGFloat(max(0.2, 0.3 + 0.7 * bloom))
        let turn = 55 * (1 - bloom)
        let angles = inner ? geo.innerAngles(index) : geo.outerAngles(index)
        let points = geo.sector(inner: (inner ? geo.r1 : geo.r3) * grow, outer: (inner ? geo.r2 : geo.r4) * grow,
                                from: angles.from - turn, to: angles.to - turn, gap: gap)
        return SectorShape(points: points).path(in: rect)
    }
}

// MARK: - La page qui se referme

/// Toute la page, puis un disque qui se resserre sur un point : la présentation se referme dans le bouton rond.
struct FoldShape: Shape {
    var closing: Double
    let target: CGPoint
    var radius: CGFloat = 25

    var animatableData: Double {
        get { closing }
        set { closing = newValue }
    }

    func path(in rect: CGRect) -> Path {
        if closing <= 0 { return Path(rect) }
        let full = Double((rect.width * rect.width + rect.height * rect.height).squareRoot()) / 2 + 2
        let r = CGFloat(Ease.mix(full, Double(radius), Ease.clamp(closing)))
        let center = Ease.mix(CGPoint(x: rect.midX, y: rect.midY), target, Ease.clamp(closing))
        return Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
    }
}

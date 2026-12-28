import ReserveEngine
import SwiftUI

/// Le partage du mois en anneau : la part de côté, puis celle qui reste. Se dessine à l'ouverture et glisse d'un mois à l'autre.
struct SplitRing: View {
    let split: Split
    var lineWidth: CGFloat = 22
    @State private var drawn = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let diameter = max(1, min(geometry.size.width, geometry.size.height) - lineWidth)
            // L'écart entre les deux arcs, bouts arrondis compris, en part de tour.
            let gap = Double((lineWidth + 6) / (.pi * diameter))
            ZStack {
                if split.amount > .zero {
                    if split.share > 0 { arc(from: 0, to: split.share, gap: gap, color: Theme.aside) }
                    arc(from: split.share, to: 1, gap: gap, color: Theme.yours)
                } else {
                    Circle().stroke(Theme.track, lineWidth: lineWidth)
                }
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(-90))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            guard !reduceMotion else { return drawn = 1 }
            withAnimation(.smooth(duration: 0.8)) { drawn = 1 }
        }
        .accessibilityHidden(true)
    }

    private func arc(from start: Double, to end: Double, gap: Double, color: Color) -> some View {
        let first = start + gap / 2
        let last = max(first + 0.001, end - gap / 2)
        return Circle()
            .trim(from: first * drawn, to: last * drawn)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .opacity(drawn > 0 ? 1 : 0)
    }
}

/// Le même partage en ligne, pour la saisie et l'accueil du premier lancement.
struct SplitBar: View {
    let split: Split
    var height: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = split.share > 0 ? 4 : 0
            HStack(spacing: gap) {
                if split.share > 0 {
                    Capsule().fill(Theme.aside).frame(width: max(height, (geometry.size.width - gap) * split.share))
                }
                Capsule().fill(split.amount > .zero ? Theme.yours : Theme.track)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

extension Split {
    /// La part mise de côté, de 0 à 1.
    var share: Double { amount > .zero ? Double(setAside.cents) / Double(amount.cents) : 0 }
}

/// L'écran vide : la pièce de l'icône, en pointillés, qui attend le premier encaissement.
struct WaitingCoin: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let style = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [9, 10])
        HStack(spacing: 12) {
            CoinPart(isSlice: false).stroke(Theme.yours, style: style).frame(width: 82, height: 116)
            CoinPart(isSlice: true).stroke(Theme.aside, style: style).frame(width: 34, height: 116)
                .phaseAnimator(reduceMotion ? [0.0] : [0.0, 6.0]) { slice, offset in
                    slice.offset(x: offset)
                } animation: { _ in .easeInOut(duration: 1.8) }
        }
        .accessibilityHidden(true)
    }
}

/// Une part de pièce : le grand morceau à gauche, ou la tranche à droite, coupés au même endroit.
private struct CoinPart: Shape {
    let isSlice: Bool

    func path(in rect: CGRect) -> Path {
        let radius = rect.height / 2
        // La coupe passe à 41 % du rayon, à droite du centre.
        let angle = Angle.radians(acos(0.41))
        let center = CGPoint(x: isSlice ? rect.minX - radius * 0.41 : rect.minX + radius, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: radius, startAngle: isSlice ? -angle : angle,
                    endAngle: isSlice ? angle : .degrees(360) - angle, clockwise: false)
        path.closeSubpath()
        return path
    }
}

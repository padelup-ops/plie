import SwiftUI

/// L'écran extérieur de l'iPhone Duo fermé. L'effet se joue sur l'écran intérieur, avec ses deux moitiés : ici, on
/// donne l'heure et on montre le geste à faire. Du noir, du blanc, un seul trait de couleur, rien qui clignote.
struct CoverPage: View {
    /// L'orange de la trotteuse, le même que sur le site.
    static let signal = Color(red: 0.94, green: 0.35, blue: 0.10)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("FoldView Clock")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 12)
                OpeningSketch()
                    .frame(maxWidth: .infinity)
                    .frame(height: 170)
                Spacer(minLength: 12)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let now = ClockSource.now()
                    Text(now.hourText(ClockOptions()) + ":" + now.minuteText)
                        .font(.system(size: 84, weight: .medium))
                        .monospacedDigit()
                        .kerning(-2)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                Text(T("Ouvre l'iPhone", "Open the iPhone"))
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.top, 10)
                Text(T("La pièce se regarde sur l'écran intérieur. Ouvre-le à moitié et pose-le sur le bureau, comme un petit ordinateur : elle apparaît dans le pli, sur les deux moitiés.",
                       "The room lives on the inner screen. Open it halfway and set it on the desk like a small laptop: it appears in the fold, across both halves."))
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineSpacing(3)
                    .padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.top, 64)
            .padding(.bottom, 44)
            .frame(maxWidth: 520, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// L'iPhone Duo vu de côté, qui s'ouvre : une moitié reste sur le bureau, l'autre se relève jusqu'à l'équerre, attend,
/// puis se referme. Un trait, deux secondes de mouvement, pas d'effet.
struct OpeningSketch: View {
    /// L'angle d'ouverture, de 0 (fermé) à 1 (en équerre), au temps `t` d'une boucle de 6 secondes.
    static func opening(at t: Double) -> Double {
        func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }
        switch t.truncatingRemainder(dividingBy: 6) {
        case let x where x < 0.6: return 0
        case let x where x < 2.2: return ease((x - 0.6) / 1.6)
        case let x where x < 4.6: return 1
        case let x where x < 5.6: return 1 - ease((x - 4.6) / 1.0)
        default: return 0
        }
    }

    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: still)) { context in
            Canvas { canvas, size in
                let open = still ? 1 : OpeningSketch.opening(at: context.date.timeIntervalSinceReferenceDate)
                let length = min(size.width * 0.42, size.height * 0.8)
                let desk = size.height - 14
                let hinge = CGPoint(x: size.width / 2 - length * 0.35, y: desk - 9)
                // Le bureau
                var line = Path()
                line.move(to: CGPoint(x: 0, y: desk))
                line.addLine(to: CGPoint(x: size.width, y: desk))
                canvas.stroke(line, with: .color(.white.opacity(0.22)), lineWidth: 1)
                // La moitié posée
                var flat = Path()
                flat.move(to: hinge)
                flat.addLine(to: CGPoint(x: hinge.x + length, y: hinge.y))
                canvas.stroke(flat, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                // La moitié qui se relève : de 6° (fermé) à 105°
                let angle = (6 + 99 * open) * Double.pi / 180
                let tip = CGPoint(x: hinge.x + cos(angle) * length, y: hinge.y - 9 * (1 - open) - sin(angle) * length)
                var raised = Path()
                raised.move(to: CGPoint(x: hinge.x, y: hinge.y - 9 * (1 - open)))
                raised.addLine(to: tip)
                canvas.stroke(raised, with: .color(CoverPage.signal), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

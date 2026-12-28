import QuittanceEngine
import SwiftUI

/// On signe au doigt, une fois. La signature est réutilisée sur chaque document.
struct SignaturePad: View {
    @Binding var signature: Signature
    @State private var current: [Signature.Point] = []

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Canvas { context, _ in
                for stroke in signature.strokes + [current] where !stroke.isEmpty {
                    context.stroke(
                        Self.path(stroke), with: .color(Color(red: 0.07, green: 0.09, blue: 0.11)),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(height: 220)
            .background(alignment: .bottom) {
                Rectangle().fill(Theme.softInk.opacity(0.35)).frame(height: 1).padding(.horizontal, 24).padding(.bottom, 48)
            }
            .background(.white, in: .rect(cornerRadius: 4))
            .overlay {
                if signature.isEmpty, current.isEmpty {
                    Text("Signez ici").font(.headline).foregroundStyle(Color(red: 0.31, green: 0.36, blue: 0.4)).allowsHitTesting(false)
                }
            }
            .contentShape(.rect)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { current.append(.init(x: $0.location.x, y: $0.location.y)) }
                    .onEnded { _ in
                        signature.strokes.append(current)
                        current = []
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Zone de signature")
            .accessibilityValue(signature.isEmpty ? "Vide" : "Signée")
            .accessibilityAddTraits(.allowsDirectInteraction)
            Button("Effacer") { signature = Signature(strokes: []) }
                .frame(minHeight: 44)
                .disabled(signature.isEmpty)
        }
    }

    /// Le même lissage que sur le PDF : une courbe par le milieu de chaque segment.
    private static func path(_ stroke: [Signature.Point]) -> Path {
        let points = stroke.map { CGPoint(x: $0.x, y: $0.y) }
        return Path { path in
            path.move(to: points[0])
            for (a, b) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
            }
            path.addLine(to: points[points.count - 1])
        }
    }
}

import SwiftUI

/// Le pinceau de l'appli : mêmes ordres que Brush, dessinés par SwiftUI.
struct CanvasBrush: Brush {
    var c: GraphicsContext

    private func color(_ t: Tint) -> Color { Color(UIColor(hex: t.hex)).opacity(max(0, min(1, t.alpha))) }
    private func point(_ s: Spot) -> CGPoint { CGPoint(x: s.x, y: s.y) }
    private func gradient(_ l: [Tint]) -> Gradient { Gradient(stops: l.map { .init(color: color($0), location: $0.at) }) }

    private func shading(_ ink: Ink) -> GraphicsContext.Shading {
        switch ink {
        case .flat(let t): return .color(color(t))
        case .fade(let l, let a, let b): return .linearGradient(gradient(l), startPoint: point(a), endPoint: point(b))
        case .glow(let l, let at, let r): return .radialGradient(gradient(l), center: point(at), startRadius: 0, endRadius: r)
        }
    }

    private func path(_ o: Outline) -> Path {
        var p = Path()
        for step in o.steps {
            switch step {
            case .move(let s): p.move(to: point(s))
            case .line(let s): p.addLine(to: point(s))
            case .quad(let q, let s): p.addQuadCurve(to: point(s), control: point(q))
            case .curve(let q, let r, let s): p.addCurve(to: point(s), control1: point(q), control2: point(r))
            case .close: p.closeSubpath()
            case .box(let x, let y, let w, let h, let r):
                p.addRoundedRect(in: CGRect(x: x, y: y, width: max(0, w), height: max(0, h)), cornerSize: CGSize(width: min(r, w / 2, h / 2), height: min(r, w / 2, h / 2)))
            case .oval(let x, let y, let w, let h): p.addEllipse(in: CGRect(x: x, y: y, width: w, height: h))
            }
        }
        return p
    }

    mutating func fill(_ o: Outline, _ ink: Ink) { c.fill(path(o), with: shading(ink)) }

    mutating func stroke(_ o: Outline, _ ink: Ink, _ width: Double, dash: [Double], phase: Double) {
        c.stroke(path(o), with: shading(ink), style: StrokeStyle(lineWidth: width, lineCap: dash.isEmpty ? .round : .butt, lineJoin: .round, dash: dash.map { CGFloat($0) }, dashPhase: phase))
    }

    mutating func text(_ s: String, _ at: Spot, _ size: Double, _ ink: Ink, width: Double?, lead: Bool) {
        func made(_ size: Double) -> GraphicsContext.ResolvedText {
            var t = c.resolve(Text(s).font(.system(size: size, weight: .heavy).width(.condensed)))
            t.shading = shading(ink)
            return t
        }
        var t = made(size)
        let wide = Double(t.measure(in: CGSize(width: 2000, height: 200)).width)
        if let width, wide > width { t = made(size * width / wide) }
        c.draw(t, at: point(at), anchor: lead ? .leading : .center)
    }

    mutating func group(x: Double, y: Double, sx: Double, sy: Double, turn: Double, alpha: Double, _ body: (inout CanvasBrush) -> Void) {
        var inner = c
        inner.translateBy(x: x, y: y)
        inner.rotate(by: .radians(turn))
        inner.scaleBy(x: max(0.001, sx), y: max(0.001, sy))
        inner.opacity *= max(0, min(1, alpha))
        var b = CanvasBrush(c: inner)
        body(&b)
    }
}

/// Un décor qui vit avec le temps. `paint` reçoit la taille et l'instant.
struct Painted: View {
    var paused = false
    let paint: (inout CanvasBrush, CGSize, Date) -> Void

    var body: some View {
        TimelineView(.animation(paused: paused)) { line in
            Canvas { context, size in
                var b = CanvasBrush(c: context)
                paint(&b, size, line.date)
            }
        }
        .accessibilityHidden(true)
    }
}

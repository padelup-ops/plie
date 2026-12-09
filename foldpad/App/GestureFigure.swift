import SwiftUI

/// One line of gestures (« 2 fingers »), played: a small drawing of the half-folded phone (the page above, the pad
/// below) shows the gestures of the line one after the other, and the one playing is lit in the list beside it.
struct GestureRow: View {
    let number: Int        // 1…4: how many fingers
    let title: String
    let items: [String]
    @Environment(\.accessibilityReduceMotion) private var still

    /// The time of one gesture, in seconds.
    private static let length = 2.8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate / Self.length
            let count = max(items.count, 1)
            let phase = still ? 0 : Int(time) % count
            let progress = still ? 0.5 : time - time.rounded(.down)
            HStack(alignment: .top, spacing: 18) {
                GestureFigure(fingers: number, phase: phase, progress: progress)
                    .frame(width: 100, height: 150)
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(Look.serif(26)).foregroundStyle(Look.ink)
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        Text(item)
                            .font(Look.sans(15))
                            .foregroundStyle(still || index == phase ? Look.ink : Look.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// The drawing itself, at one moment of one gesture.
struct GestureFigure: View {
    let fingers: Int
    let phase: Int
    let progress: Double

    var body: some View {
        Canvas { context, size in
            Moment.of(fingers: fingers, phase: phase, p: progress).draw(in: context, size: size)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - What is seen

/// Everything the drawing shows at one moment. Positions on the page and on the pad go from 0 to 1.
private struct Moment {
    var touches: [CGPoint] = []
    var touchAlpha = 1.0
    var pressed = false
    var hold = 0.0              // the ring that closes around a long press
    var cursor = CGPoint(x: 0.5, y: 0.5)
    var ripples: [Double] = []  // clicks spreading from the cursor, 0…1 each
    var rippleAccent = false
    var button: Double? = nil   // a button under the cursor, lit by the click
    var word = 0.0              // a word selected by the double tap
    var menu = 0.0              // a menu at the cursor
    var block: CGPoint? = nil   // something carried by the cursor
    var blockAlpha = 1.0
    var scroll = 0.0            // how far the page went up, in page heights
    var zoom = 1.0
    var slide = 0.0             // the page sliding away (back)
    var pageAlpha = 1.0
    var newTab = 0.0            // a tab opened by the middle click
    var keyboard = 0.0          // the pad turned into the keyboard
    var padDown = 0.0           // the pad put away
    var toggle = 0.0            // the round button left when the pad is away

    // MARK: The gestures

    static func of(fingers: Int, phase: Int, p: Double) -> Moment {
        var f = Moment()
        switch fingers {
        case 1: f.one(phase % 5, p)
        case 2: f.two(phase % 4, p)
        case 3: f.three(phase % 2, p)
        default: f.four(phase % 2, p)
        }
        return f
    }

    /// Move · tap to click · double tap · long press for a right click · drag and drop.
    private mutating func one(_ phase: Int, _ p: Double) {
        switch phase {
        case 0:
            let k = ease(seg(p, 0.12, 0.78))
            touches = [mix(pt(0.28, 0.7), pt(0.72, 0.36), k)]
            touchAlpha = shown(p, 0.04, 0.92)
            cursor = mix(pt(0.26, 0.68), pt(0.7, 0.32), k)
        case 1:
            cursor = pt(0.6, 0.46)
            touches = [pt(0.5, 0.55)]
            touchAlpha = shown(p, 0.16, 0.56)
            pressed = p > 0.28 && p < 0.42
            ripples = wave(p, from: [0.34])
            button = shown(p, 0.34, 0.92, fade: 0.1)
        case 2:
            cursor = pt(0.42, 0.44)
            touches = [pt(0.5, 0.55)]
            touchAlpha = shown(p, 0.12, 0.62)
            pressed = (p > 0.22 && p < 0.3) || (p > 0.38 && p < 0.46)
            ripples = wave(p, from: [0.26, 0.42], length: 0.3)
            word = shown(p, 0.44, 0.94, fade: 0.08)
        case 3:
            cursor = pt(0.46, 0.4)
            touches = [pt(0.5, 0.55)]
            touchAlpha = shown(p, 0.08, 0.72)
            pressed = p > 0.12 && p < 0.66
            hold = p < 0.64 ? seg(p, 0.16, 0.54) : 0
            menu = shown(p, 0.56, 0.94, fade: 0.08)
        default:
            let k = ease(seg(p, 0.34, 0.76))
            let carried = mix(pt(0.28, 0.54), pt(0.7, 0.54), k)
            block = carried
            blockAlpha = 1 - seg(p, 0.9, 1)
            cursor = CGPoint(x: carried.x + 0.04, y: carried.y + 0.04)
            touches = [mix(pt(0.32, 0.56), pt(0.68, 0.56), k)]
            touchAlpha = shown(p, 0.06, 0.86)
            pressed = (p > 0.1 && p < 0.17) || (p > 0.24 && p < 0.8)
        }
    }

    /// Scroll · pinch to zoom · tap for a right click · swipe from an edge for back and forward.
    private mutating func two(_ phase: Int, _ p: Double) {
        switch phase {
        case 0:
            let k = ease(seg(p, 0.12, 0.56))
            let glide = 1 - pow(1 - seg(p, 0.56, 0.92), 3)
            touches = hand(2, mix(pt(0.5, 0.74), pt(0.5, 0.3), k))
            touchAlpha = shown(p, 0.06, 0.62)
            pressed = true
            // Four lines of the page exactly: the next round starts where this one ends.
            scroll = 0.36 * k + 0.14 * glide
            cursor = pt(0.58, 0.5)
        case 1:
            let apart = ease(seg(p, 0.12, 0.48)), together = ease(seg(p, 0.56, 0.9))
            touches = hand(2, pt(0.5, 0.52), spread: 0.14 + 0.34 * apart - 0.34 * together)
            touchAlpha = shown(p, 0.06, 0.94)
            pressed = true
            zoom = 1 + 0.7 * apart - 0.7 * together
            cursor = pt(0.6, 0.56)
        case 2:
            cursor = pt(0.42, 0.36)
            touches = hand(2, pt(0.5, 0.55), spread: 0.2)
            touchAlpha = shown(p, 0.14, 0.42)
            pressed = p > 0.24 && p < 0.34
            menu = shown(p, 0.34, 0.94, fade: 0.08)
        default:
            let k = ease(seg(p, 0.12, 0.58))
            let x = 0.05 + 0.6 * k
            touches = [pt(x, 0.42), pt(x + 0.03, 0.64)]
            touchAlpha = shown(p, 0.06, 0.62)
            pressed = true
            back(p, k)
        }
    }

    /// Swipe for back, forward, top and bottom · drag and middle click.
    private mutating func three(_ phase: Int, _ p: Double) {
        if phase == 0 {
            let k = ease(seg(p, 0.12, 0.58))
            touches = hand(3, mix(pt(0.3, 0.56), pt(0.7, 0.56), k), spread: 0.17)
            touchAlpha = shown(p, 0.06, 0.62)
            pressed = true
            back(p, k)
            return
        }
        if p < 0.5 {
            cursor = pt(0.56, 0.34)
            touches = hand(3, pt(0.5, 0.56), spread: 0.17)
            touchAlpha = shown(p, 0.06, 0.3)
            pressed = p > 0.12 && p < 0.2
            ripples = wave(p, from: [0.16])
            rippleAccent = true
            newTab = shown(p, 0.2, 0.5)
        } else {
            let k = ease(seg(p, 0.58, 0.86))
            let carried = mix(pt(0.3, 0.6), pt(0.68, 0.6), k)
            block = carried
            blockAlpha = shown(p, 0.5, 0.98)
            cursor = CGPoint(x: carried.x + 0.04, y: carried.y + 0.04)
            touches = hand(3, mix(pt(0.34, 0.58), pt(0.66, 0.58), k), spread: 0.17)
            touchAlpha = shown(p, 0.52, 0.92)
            pressed = true
        }
    }

    /// Tap for the keyboard · swipe down to hide the pad.
    private mutating func four(_ phase: Int, _ p: Double) {
        if phase == 0 {
            touches = hand(4, pt(0.5, 0.56), spread: 0.18)
            touchAlpha = shown(p, 0.08, 0.32)
            pressed = p > 0.15 && p < 0.25
            keyboard = shown(p, 0.27, 0.95, fade: 0.1)
            cursor = pt(0.5, 0.42)
            return
        }
        let k = ease(seg(p, 0.1, 0.42))
        touches = hand(4, mix(pt(0.5, 0.36), pt(0.5, 0.86), k), spread: 0.18)
        touchAlpha = shown(p, 0.04, 0.44)
        pressed = true
        padDown = p < 0.74 ? k : 1 - ease(seg(p, 0.74, 0.94))
        toggle = shown(p, 0.44, 0.8)
        cursor = pt(0.5, 0.42)
    }

    /// The page slides away, the way back is shown, then the previous page is there.
    private mutating func back(_ p: Double, _ k: Double) {
        if p < 0.62 {
            slide = k
        } else {
            slide = 0
            pageAlpha = seg(p, 0.64, 0.84)
        }
        cursor = pt(0.6, 0.5)
    }

    // MARK: Drawing

    func draw(in context: GraphicsContext, size: CGSize) {
        let gap: CGFloat = 6
        let half = (size.height - gap) / 2
        let page = CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: half - 1)
        let pad = CGRect(x: 0.5, y: half + gap + 0.5, width: size.width - 1, height: half - 1)
        drawPage(in: context, rect: page)
        drawPad(in: context, rect: pad, bottom: size.height)
    }

    private func drawPage(in context: GraphicsContext, rect: CGRect) {
        let shape = Path(roundedRect: rect, cornerRadius: 10)
        var inside = context
        inside.clip(to: shape)
        inside.fill(shape, with: .color(Color(white: 0.05)))

        // The page: lines of text, a button, what is selected or carried.
        var content = inside
        content.opacity = pageAlpha * (1 - 0.5 * slide)
        content.translateBy(x: rect.midX + CGFloat(slide) * rect.width * 0.72, y: rect.midY)
        content.scaleBy(x: CGFloat(zoom), y: CGFloat(zoom))
        content.translateBy(x: -rect.midX, y: -rect.midY)
        let spacing = rect.height * 0.125
        let moved = CGFloat(scroll) * rect.height
        let first = Int((moved / spacing).rounded(.down))
        let shift = moved - CGFloat(first) * spacing
        // Four widths, four lines a round of scrolling: the page comes back the same.
        let widths: [CGFloat] = [0.78, 0.52, 0.7, 0.4]
        for i in -1...9 {
            let y = rect.minY + 12 + CGFloat(i) * spacing - shift
            let w = widths[((i + first) % widths.count + widths.count) % widths.count]
            let line = CGRect(x: rect.minX + 10, y: y, width: (rect.width - 20) * w, height: 3)
            content.fill(Path(roundedRect: line, cornerRadius: 1.5), with: .color(Color(white: 0.27)))
        }
        if let lit = button {
            let r = box(rect, cursor, 34, 14, dx: -6, dy: -4)
            content.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(Look.accent.opacity(0.18 + 0.6 * lit)))
            content.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(Look.accent), lineWidth: 1)
        }
        if word > 0 {
            content.fill(Path(roundedRect: box(rect, cursor, 26, 9, dx: -13, dy: -3), cornerRadius: 2), with: .color(Look.accent.opacity(0.55 * word)))
        }
        if let carried = block {
            let r = box(rect, carried, 16, 16, dx: -8, dy: -8)
            content.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(Look.accent.opacity(0.85 * blockAlpha)))
        }

        // Over the page: the way back, a new tab, the menu, the clicks, the cursor.
        if slide > 0 {
            let c = CGPoint(x: rect.minX + 16, y: rect.midY)
            inside.fill(Path(ellipseIn: CGRect(x: c.x - 10, y: c.y - 10, width: 20, height: 20)), with: .color(Look.ink.opacity(0.9 * slide)))
            var chevron = Path()
            chevron.move(to: CGPoint(x: c.x + 2, y: c.y - 5))
            chevron.addLine(to: CGPoint(x: c.x - 3, y: c.y))
            chevron.addLine(to: CGPoint(x: c.x + 2, y: c.y + 5))
            inside.stroke(chevron, with: .color(Color.black.opacity(slide)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        if newTab > 0 {
            let r = CGRect(x: rect.maxX - 40, y: rect.minY + 6 + 8 * CGFloat(1 - newTab), width: 32, height: 12)
            inside.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(Look.accent.opacity(newTab)), lineWidth: 1)
            inside.fill(Path(roundedRect: CGRect(x: r.minX + 5, y: r.midY - 1, width: 16, height: 2), cornerRadius: 1), with: .color(Look.accent.opacity(newTab)))
        }
        let tip = point(rect, cursor)
        if menu > 0 {
            let r = CGRect(x: min(tip.x + 4, rect.maxX - 48), y: min(tip.y + 4, rect.maxY - 42), width: 44, height: 38)
            var sheet = inside
            sheet.opacity = menu
            sheet.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(Color(white: 0.16)))
            sheet.stroke(Path(roundedRect: r, cornerRadius: 5), with: .color(Look.dim.opacity(0.6)), lineWidth: 0.75)
            for i in 0..<3 {
                let line = CGRect(x: r.minX + 6, y: r.minY + 8 + CGFloat(i) * 10, width: i == 1 ? 24 : 30, height: 2.5)
                sheet.fill(Path(roundedRect: line, cornerRadius: 1), with: .color(Look.ink.opacity(0.75)))
            }
        }
        for spread in ripples {
            let radius = CGFloat(3 + 13 * spread)
            let ring = Path(ellipseIn: CGRect(x: tip.x - radius, y: tip.y - radius, width: radius * 2, height: radius * 2))
            inside.stroke(ring, with: .color((rippleAccent ? Look.accent : Look.ink).opacity(1 - spread)), lineWidth: 1.2)
        }
        do {
            var arrow = Path()
            let s: CGFloat = 0.85
            let corners: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 14), CGPoint(x: 3.6, y: 10.6), CGPoint(x: 6.2, y: 16.4),
                                      CGPoint(x: 8.4, y: 15.4), CGPoint(x: 5.9, y: 9.8), CGPoint(x: 10.8, y: 9.8)]
            arrow.addLines(corners.map { CGPoint(x: tip.x + $0.x * s, y: tip.y + $0.y * s) })
            arrow.closeSubpath()
            inside.fill(arrow, with: .color(Look.ink))
            inside.stroke(arrow, with: .color(.black), lineWidth: 0.8)
        }

        context.stroke(shape, with: .color(Look.dim.opacity(0.55)), lineWidth: 1)
    }

    private func drawPad(in context: GraphicsContext, rect: CGRect, bottom: CGFloat) {
        var pad = context
        pad.translateBy(x: 0, y: CGFloat(padDown) * rect.height * 0.9)
        pad.opacity = 1 - padDown
        let shape = Path(roundedRect: rect, cornerRadius: 10)
        pad.fill(shape, with: .color(Color(white: 0.07)))
        var inside = pad
        inside.clip(to: shape)

        // The sheet of dots, or the keys when it has turned into the keyboard.
        let step: CGFloat = 9
        var dots = Path()
        var y = rect.minY + step / 2 + 2
        while y < rect.maxY {
            var x = rect.minX + step / 2 + 1
            while x < rect.maxX {
                dots.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                x += step
            }
            y += step
        }
        inside.fill(dots, with: .color(Color(white: 0.26).opacity(1 - keyboard)))
        if keyboard > 0 {
            let rows: [Int] = [8, 7, 6]
            let keyHeight = (rect.height - 30) / 4
            for (r, count) in rows.enumerated() {
                let keyWidth = (rect.width - 12 - CGFloat(count - 1) * 3) / CGFloat(count)
                for k in 0..<count {
                    let key = CGRect(x: rect.minX + 6 + CGFloat(k) * (keyWidth + 3), y: rect.minY + 6 + CGFloat(r) * (keyHeight + 4), width: keyWidth, height: keyHeight)
                    inside.fill(Path(roundedRect: key, cornerRadius: 2.5), with: .color(Look.ink.opacity(0.22 * keyboard)))
                }
            }
            let space = CGRect(x: rect.midX - rect.width * 0.25, y: rect.minY + 6 + 3 * (keyHeight + 4), width: rect.width * 0.5, height: keyHeight)
            inside.fill(Path(roundedRect: space, cornerRadius: 2.5), with: .color(Look.ink.opacity(0.22 * keyboard)))
        }

        // The fingers: a soft light under each, smaller when pressed; the ring of a long press around.
        for touch in touches {
            let c = point(rect, touch)
            let halo: CGFloat = 13
            inside.fill(Path(ellipseIn: CGRect(x: c.x - halo, y: c.y - halo, width: halo * 2, height: halo * 2)), with: .color(Look.ink.opacity(0.1 * touchAlpha)))
            let r: CGFloat = pressed ? 6.2 : 7.4
            inside.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Look.ink.opacity(0.92 * touchAlpha)))
            if hold > 0 {
                var ring = Path()
                ring.addArc(center: c, radius: 11, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * hold), clockwise: false)
                inside.stroke(ring, with: .color(Look.accent.opacity(touchAlpha)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
        pad.stroke(shape, with: .color(Look.dim.opacity(0.55)), lineWidth: 1)

        if toggle > 0 {
            let c = CGPoint(x: rect.maxX - 14, y: bottom - 14)
            context.stroke(Path(ellipseIn: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)), with: .color(Look.ink.opacity(toggle)), lineWidth: 1)
        }
    }

    // MARK: Helpers

    private func point(_ rect: CGRect, _ unit: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + unit.x * rect.width, y: rect.minY + unit.y * rect.height)
    }

    private func box(_ rect: CGRect, _ unit: CGPoint, _ width: CGFloat, _ height: CGFloat, dx: CGFloat, dy: CGFloat) -> CGRect {
        let c = point(rect, unit)
        return CGRect(x: c.x + dx, y: c.y + dy, width: width, height: height)
    }
}

private func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

/// `n` fingers side by side around `center`, the middle ones a little higher, as a hand lies.
private func hand(_ n: Int, _ center: CGPoint, spread: Double = 0.18) -> [CGPoint] {
    let middle = Double(n - 1) / 2
    return (0..<n).map { i in
        let off = Double(i) - middle
        return CGPoint(x: Double(center.x) + off * spread, y: Double(center.y) + abs(off) * 0.05)
    }
}

/// Where `p` is between `a` and `b`, from 0 to 1.
private func seg(_ p: Double, _ a: Double, _ b: Double) -> Double { min(max((p - a) / (b - a), 0), 1) }

private func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

private func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * CGFloat(k), y: a.y + (b.y - a.y) * CGFloat(k))
}

/// Seen from `a` to `b`, fading in and out.
private func shown(_ p: Double, _ a: Double, _ b: Double, fade: Double = 0.06) -> Double {
    min(seg(p, a, a + fade), 1 - seg(p, b - fade, b))
}

/// The clicks that started at the times `from`, as far as they have spread.
private func wave(_ p: Double, from starts: [Double], length: Double = 0.36) -> [Double] {
    starts.compactMap { start in p >= start && p <= start + length ? (p - start) / length : nil }
}

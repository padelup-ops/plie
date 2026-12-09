import SwiftUI

/// Full width, shown: the front screen of the folded phone twice, the page as Safari lays it out (beside the column of
/// its buttons) and as Foldpad Pro lays it out (pictures and bars to the edge of the glass, text before the buttons).
struct WideFigure: View {
    let before: String
    let after: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            screen(wide: false, label: before)
            screen(wide: true, label: after)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(before + ", " + after)
    }

    private func screen(wide: Bool, label: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Canvas { context, size in Self.draw(wide: wide, in: &context, size: size) }
                .aspectRatio(466.0 / 560.0, contentMode: .fit)
            mono(label, wide ? Look.ink : Look.dim, size: 11)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// In points of the real screen (466 wide upright, Safari's column 84), scaled to the drawing.
    private static func draw(wide: Bool, in context: inout GraphicsContext, size: CGSize) {
        let k = size.width / 466
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * k, y: y * k, width: w * k, height: h * k) }
        let glass = RoundedRectangle(cornerRadius: 30 * k, style: .continuous)
        let frame = CGRect(origin: .zero, size: size)
        let page = wide ? 466.0 : 382.0   // how far the page's pictures and bars reach
        let text = 382.0 - 6 - 22          // text always ends before the buttons
        let paper = Color(red: 0.16, green: 0.16, blue: 0.155)

        context.fill(glass.path(in: frame), with: .color(.black))
        var inside = context
        inside.clip(to: glass.path(in: frame))
        // The page: a bar, a picture, lines of text, a band of colour.
        inside.fill(Path(r(0, 0, page, size.height / k)), with: .color(paper))
        inside.fill(Path(r(0, 0, page, 58)), with: .color(Color(red: 0.24, green: 0.24, blue: 0.23)))
        inside.fill(Path(roundedRect: r(22, 18, 70, 22), cornerRadius: 4 * k), with: .color(Look.dim.opacity(0.7)))
        let picture = wide ? r(0, 78, page, 190) : r(22, 78, page - 44, 190)
        inside.fill(Path(roundedRect: picture, cornerRadius: (wide ? 0 : 10) * k), with: .color(Look.accent.opacity(0.55)))
        var y = 292.0
        for width in [1.0, 0.92, 0.97, 0.6] {
            inside.fill(Path(roundedRect: r(22, y, (text - 22) * width, 12), cornerRadius: 3 * k), with: .color(Look.ink.opacity(0.55)))
            y += 26
        }
        inside.fill(Path(r(0, 412, page, size.height / k - 412)), with: .color(Color(red: 0.30, green: 0.27, blue: 0.22)))
        for (index, width) in [0.8, 0.5].enumerated() {
            inside.fill(Path(roundedRect: r(22, 440 + Double(index) * 26, (text - 22) * width, 12), cornerRadius: 3 * k),
                        with: .color(Look.ink.opacity(0.5)))
        }
        // Safari's buttons, in their column on the right, over whatever is under them.
        for (index, y) in [150.0, 280.0, 410.0].enumerated() {
            let button = r(466 - 42 - 21, y - 21, 42, 42)
            inside.fill(Path(ellipseIn: button), with: .color(Color(white: index == 1 ? 0.32 : 0.26).opacity(0.92)))
            inside.stroke(Path(ellipseIn: button), with: .color(Look.ink.opacity(0.35)), lineWidth: 1)
        }
        context.stroke(glass.path(in: frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(Look.ink.opacity(0.5)), lineWidth: 1)
    }
}

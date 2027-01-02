import SwiftUI

// Les deux compagnes : une grande lanterne et une petite, comme le parent et l'enfant. Elles sont dessinées ici, trait
// par trait : aucune image importée, aucun être vivant, deux lanternes. Leurs yeux et leur sourire se retirent d'un
// seul réglage (`Look.faces`).

/// Une lanterne : un verre doré quand elle est allumée, un chapeau et un pied de sa couleur.
struct Mascot: View {
    enum Pose { case idle, wave, cheer }
    enum Eyes { case open, happy, sleep }

    var hue: Hue = .sky
    var pose: Pose = .idle
    var eyes: Eyes = .open
    /// Allumée, son verre est doré ; éteinte, il est gris (ou bleu nuit sur la nuit).
    var lit = true
    /// Un halo autour d'elle.
    var glow = false
    var onNight = false
    /// Sans visage (une lanterne fermée par un cadenas, par exemple).
    var blank = false

    /// Le dessin tient dans une boîte de 200 sur 262.
    static let ratio: CGFloat = 200.0 / 262.0

    var body: some View {
        Canvas { context, size in
            let k = min(size.width / 200, size.height / 262)
            let ox = (size.width - 200 * k) / 2, oy = (size.height - 262 * k) / 2
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
            func line(_ a: CGPoint, _ b: CGPoint) -> Path {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                return path
            }
            func curve(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> Path {
                var path = Path()
                path.move(to: a)
                path.addQuadCurve(to: b, control: c)
                return path
            }
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: ox + x * k, y: oy + y * k, width: w * k, height: h * k), cornerRadius: r * k)
            }
            func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: ox + (cx - rx) * k, y: oy + (cy - ry) * k, width: 2 * rx * k, height: 2 * ry * k))
            }
            let round = StrokeStyle(lineWidth: 15 * k, lineCap: .round)
            let glass = lit ? Look.gold : (onNight ? Color(hex: 0x34409A) : Color(hex: 0xD5DBEA))
            let shade = lit ? Color(hex: 0xF5AE10) : (onNight ? Color(hex: 0x2A3582) : Color(hex: 0xBCC5DB))
            let shine = lit ? Look.glow : (onNight ? Color(hex: 0x4A57B5) : Color(hex: 0xEEF1F8))
            let dark = lit || !onNight ? Look.ink : Color(hex: 0x0E1338)

            // L'anneau, les bras, le pied.
            context.stroke(oval(100, 24, 15, 15), with: .color(hue.edge), lineWidth: 9 * k)
            switch pose {
            case .idle:
                context.stroke(line(p(44, 158), p(26, 186)), with: .color(hue.edge), style: round)
                context.stroke(line(p(156, 158), p(174, 186)), with: .color(hue.edge), style: round)
            case .wave:
                context.stroke(line(p(44, 158), p(26, 186)), with: .color(hue.edge), style: round)
                context.stroke(line(p(156, 150), p(184, 116)), with: .color(hue.edge), style: round)
            case .cheer:
                context.stroke(line(p(44, 150), p(18, 112)), with: .color(hue.edge), style: round)
                context.stroke(line(p(156, 150), p(182, 112)), with: .color(hue.edge), style: round)
            }
            context.fill(box(46, 214, 108, 28, 10), with: .color(hue.edge))

            // Le verre, son ombre, son reflet.
            var glassPath = Path()
            glassPath.move(to: p(50, 96))
            glassPath.addLine(to: p(150, 96))
            glassPath.addCurve(to: p(146, 220), control1: p(176, 122), control2: p(178, 186))
            glassPath.addLine(to: p(54, 220))
            glassPath.addCurve(to: p(50, 96), control1: p(22, 186), control2: p(24, 122))
            glassPath.closeSubpath()
            context.fill(glassPath, with: .color(glass))
            var belly = Path()
            belly.move(to: p(54, 220))
            belly.addCurve(to: p(32, 168), control1: p(40, 205), control2: p(33, 186))
            belly.addCurve(to: p(168, 168), control1: p(52, 196), control2: p(148, 196))
            belly.addCurve(to: p(146, 220), control1: p(167, 186), control2: p(160, 205))
            belly.closeSubpath()
            context.fill(belly, with: .color(shade))
            var gleam = Path()
            gleam.move(to: p(58, 110))
            gleam.addCurve(to: p(44, 164), control1: p(46, 126), control2: p(42, 146))
            context.stroke(gleam, with: .color(shine), style: StrokeStyle(lineWidth: 9 * k, lineCap: .round))

            // Le chapeau et son bord.
            var cap = Path()
            cap.move(to: p(52, 92))
            cap.addCurve(to: p(100, 40), control1: p(54, 52), control2: p(76, 40))
            cap.addCurve(to: p(148, 92), control1: p(124, 40), control2: p(146, 52))
            cap.closeSubpath()
            context.fill(cap, with: .color(hue.face))
            context.fill(box(40, 84, 120, 20, 10), with: .color(hue.edge))

            // Le visage.
            guard Look.faces, !blank else { return }
            let pen = StrokeStyle(lineWidth: 6 * k, lineCap: .round)
            if lit {
                context.fill(oval(62, 170, 9, 9), with: .color(Color(hex: 0xFF8A4C).opacity(0.55)))
                context.fill(oval(138, 170, 9, 9), with: .color(Color(hex: 0xFF8A4C).opacity(0.55)))
            }
            switch eyes {
            case .open:
                context.fill(oval(79, 148, 9.5, 13), with: .color(dark))
                context.fill(oval(121, 148, 9.5, 13), with: .color(dark))
                context.fill(oval(75.5, 142.5, 3.8, 3.8), with: .color(.white))
                context.fill(oval(117.5, 142.5, 3.8, 3.8), with: .color(.white))
            case .happy:
                context.stroke(curve(p(68, 152), p(79, 138), p(90, 152)), with: .color(dark), style: pen)
                context.stroke(curve(p(110, 152), p(121, 138), p(132, 152)), with: .color(dark), style: pen)
            case .sleep:
                context.stroke(curve(p(68, 148), p(79, 158), p(90, 148)), with: .color(dark), style: pen)
                context.stroke(curve(p(110, 148), p(121, 158), p(132, 148)), with: .color(dark), style: pen)
            }
            if eyes == .sleep {
                context.fill(oval(100, 176, 6, 5), with: .color(dark))
            } else if pose == .cheer {
                var mouth = curve(p(85, 168), p(100, 192), p(115, 168))
                mouth.closeSubpath()
                context.fill(mouth, with: .color(dark))
            } else {
                context.stroke(curve(p(87, 170), p(100, 183), p(113, 170)), with: .color(dark), style: pen)
            }
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .background {
            if glow {
                // Le halo dépasse de la boîte : il est posé derrière, centré sur le verre.
                GeometryReader { geo in
                    let u = geo.size.width / 200
                    ZStack {
                        // De l'or pâle sur le blanc ; sur la nuit, deux ronds de nuit plus claire (l'or y vire au brun).
                        Circle().fill(onNight ? Look.nightLift : Look.gold.opacity(0.16)).frame(width: 256 * u, height: 256 * u)
                        Circle().fill(onNight ? Color(hex: 0x2A3585) : Look.gold.opacity(0.16)).frame(width: 196 * u, height: 196 * u)
                    }
                    .position(x: 100 * u, y: 150 * u)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Les deux lanternes ensemble : la grande, et la petite contre elle.
struct Duo: View {
    var pose: Mascot.Pose = .idle
    var eyes: Mascot.Eyes = .open
    var glow = false
    /// Sur la nuit (sinon sur le blanc).
    var onNight = false
    /// La largeur de la grande.
    var size: CGFloat = 150

    var body: some View {
        HStack(alignment: .bottom, spacing: -size * 0.09) {
            Mascot(hue: .sky, pose: pose, eyes: eyes, glow: glow, onNight: onNight).frame(width: size)
            Mascot(hue: .coral, pose: pose == .wave ? .idle : pose, eyes: eyes, onNight: onNight).frame(width: size * 0.62)
        }
        .accessibilityHidden(true)
    }
}

/// Des confettis, lancés une fois : de petits rectangles de toutes les couleurs.
struct Confetti: View {
    var running: Bool
    @State private var out = false

    /// Toujours les mêmes, aux mêmes places (en parts de la largeur et de la hauteur).
    private static let pieces: [(x: CGFloat, y: CGFloat, turn: Double)] = [
        (0.10, 0.14, 20), (0.86, 0.10, -30), (0.18, 0.30, 40), (0.82, 0.32, 12), (0.06, 0.48, -18), (0.92, 0.50, 50),
        (0.28, 0.08, -40), (0.68, 0.06, 24), (0.44, 0.16, 70), (0.58, 0.24, -12), (0.12, 0.66, 32), (0.88, 0.70, -48),
    ]

    var body: some View {
        GeometryReader { geo in
            ForEach(Self.pieces.indices, id: \.self) { i in
                let piece = Self.pieces[i]
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Look.bright(i))
                    .frame(width: 14, height: 8)
                    .rotationEffect(.degrees(piece.turn + (out ? 0 : 90)))
                    .position(x: out ? geo.size.width * piece.x : geo.size.width / 2, y: out ? geo.size.height * piece.y : geo.size.height * 0.3)
                    .opacity(out ? 1 : 0)
                    .animation(.spring(duration: 0.7, bounce: 0.35).delay(Double(i) * 0.02), value: out)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { out = running }
        .onChange(of: running) { _, now in out = now }
    }
}

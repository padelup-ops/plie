import SwiftUI

// MARK: - La présentation
//
// Deux temps. D'abord quelques planches animées, dessinées au trait comme le schéma d'un appareil : ce que fait
// Rewind Mirror, sans un mot de trop. Ensuite un guide posé sur la vraie interface : une fenêtre s'ouvre sur chaque
// commande, un point bat là où poser le doigt.

/// Les planches. Les deux dernières ne concernent que l'iPhone Duo.
enum IntroScene: Hashable {
    case echo, ruler, fold, outer

    var kicker: String {
        switch self {
        case .echo: return T("LE MIROIR DIFFÉRÉ", "THE DELAYED MIRROR")
        case .ruler: return T("LE RETARD", "THE DELAY")
        case .fold: return T("LA MOLETTE TEMPORELLE", "THE TIME WHEEL")
        case .outer: return T("DUO OUVERT", "DUO OPEN")
        }
    }

    var title: String {
        switch self {
        case .echo: return T("Ton reflet a quelques secondes de retard.", "Your reflection runs a few seconds late.")
        case .ruler: return T("Tu choisis de combien.", "You choose by how much.")
        case .fold: return T("Raté ? Plie, tu le revois.", "Missed it? Fold to see it again.")
        case .outer: return T("Tu filmes, l'autre se voit.", "You film, they watch themselves.")
        }
    }

    var detail: String {
        switch self {
        case .echo:
            return T("Fais ton geste, puis regarde l'écran : il te le rejoue juste après. Rien à enregistrer, rien à relire.",
                     "Do your move, then look at the screen: it plays it back right after. Nothing to record, nothing to rewatch.")
        case .ruler:
            return T("Touche un cran de la règle : 2 secondes pour un geste court, jusqu'à 60 pour un enchaînement.",
                     "Tap a notch on the ruler: 2 seconds for a short move, up to 60 for a full routine.")
        case .fold:
            return T("Ton geste est déjà passé à l'écran ? Plie le téléphone : l'image remonte, jusqu'à 10 secondes, et s'arrête dessus. Déplie : le miroir repart.",
                     "Your move already went by on screen? Fold the phone: the picture goes back, up to 10 seconds, and holds on it. Unfold: the mirror runs again.")
        case .outer:
            return T("Les caméras arrière filment. L'écran extérieur montre son reflet à la personne filmée ; toi, tu gardes le direct et les commandes.",
                     "The rear cameras film. The outer screen shows the replay to the person filmed; you keep the live view and the controls.")
        }
    }
}

struct IntroView: View {
    let session: Session
    let size: CGSize
    let insets: EdgeInsets

    @State private var began = Date()

    private var scenes: [IntroScene] {
        session.hasHinge ? [.echo, .ruler, .fold, .outer] : [.echo, .ruler]
    }

    var body: some View {
        let scenes = self.scenes
        let index = min(max(0, session.introPage), scenes.count - 1)
        let scene = scenes[index]
        let wide = size.width > size.height
        ZStack {
            Tint.ink
            Group {
                if wide {
                    HStack(spacing: 28) {
                        stage(scene)
                        VStack(alignment: .leading, spacing: 0) {
                            header(index: index, count: scenes.count)
                            Spacer(minLength: 12)
                            words(scene)
                            Spacer(minLength: 12)
                            buttons(last: index == scenes.count - 1, count: scenes.count)
                        }
                        .frame(width: min(380, size.width * 0.4))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        header(index: index, count: scenes.count)
                        stage(scene)
                            .padding(.top, 34)
                            .padding(.bottom, 18)
                        words(scene)
                        buttons(last: index == scenes.count - 1, count: scenes.count)
                            .padding(.top, 22)
                    }
                }
            }
            .padding(.top, max(insets.top, 16) + 8)
            .padding(.bottom, max(insets.bottom, 16) + 8)
            .padding(.leading, max(insets.leading, 22))
            .padding(.trailing, max(insets.trailing, 22))
        }
        .contentShape(Rectangle())
        .onChange(of: session.introPage) { _, _ in began = Date() }
        .animation(.easeInOut(duration: 0.28), value: index)
    }

    // MARK: L'en-tête : la marque, et où l'on en est

    private func header(index: Int, count: Int) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Tint.signal)
                .frame(width: 7, height: 7)
            Text("REWIND MIRROR")
                .font(Face.label(13, weight: .bold))
                .tracking(2)
                .foregroundStyle(Tint.text)
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { step in
                    Rectangle()
                        .fill(step <= index ? Tint.signal : Tint.line)
                        .frame(width: 18, height: 2)
                }
            }
            Text(String(format: "%02d / %02d", index + 1, count))
                .font(Face.digits(12, weight: .semibold))
                .foregroundStyle(Tint.dim)
            Spacer(minLength: 0)
        }
        .frame(height: 28)
    }

    // MARK: La planche animée

    private func stage(_ scene: IntroScene) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let time = timeline.date.timeIntervalSince(began)
            Canvas { context, canvas in
                IntroArt.draw(scene, in: &context, size: canvas, time: time)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(scene)
        .transition(.opacity)
        .accessibilityHidden(true)
    }

    // MARK: Les mots

    private func words(_ scene: IntroScene) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(scene.kicker)
                .font(Face.label(13, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(Tint.signal)
            Text(scene.title)
                .font(Face.title(30))
                .foregroundStyle(Tint.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(scene.detail)
                .font(.system(size: 16))
                .foregroundStyle(Tint.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 520, alignment: .leading)
        .id(scene)
        .transition(.opacity)
    }

    // MARK: Passer, suivant

    private func buttons(last: Bool, count: Int) -> some View {
        HStack(spacing: 14) {
            if !last {
                Button {
                    session.skipIntro()
                } label: {
                    Text(T("PASSER", "SKIP"))
                        .font(Face.label(13, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(Tint.dim)
                        .frame(height: 52)
                        .padding(.trailing, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button {
                session.introNext(count: count)
            } label: {
                HStack(spacing: 10) {
                    Text(last ? T("C'EST PARTI", "LET'S GO") : T("SUIVANT", "NEXT"))
                        .font(Face.label(15, weight: .bold))
                        .tracking(1.5)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Tint.ink)
                .padding(.horizontal, 22)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Tint.signal))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: 520)
    }
}

// MARK: - Les dessins

/// Tout est tracé au trait, dans les trois encres de l'app : blanc cassé pour le présent, orange pour le reflet
/// et ce qu'on touche, gris pour le décor.
private enum IntroArt {
    static func draw(_ scene: IntroScene, in context: inout GraphicsContext, size: CGSize, time: Double) {
        backdrop(&context, size: size, time: time)
        switch scene {
        case .echo: echo(&context, size: size, time: time)
        case .ruler: ruler(&context, size: size, time: time)
        case .fold: fold(&context, size: size, time: time)
        case .outer: outer(&context, size: size, time: time)
        }
    }

    // MARK: Outils

    static func line(_ context: inout GraphicsContext, from start: CGPoint, to end: CGPoint, color: Color,
                     width: CGFloat = 1.5, dash: [CGFloat] = [], phase: CGFloat = 0) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: dash, dashPhase: phase))
    }

    static func label(_ context: inout GraphicsContext, _ text: String, at point: CGPoint, size: CGFloat = 10.5,
                      color: Color = Tint.dim, anchor: UnitPoint = .center) {
        let resolved = Text(text)
            .font(Face.label(size, weight: .bold))
            .tracking(1.3)
            .foregroundStyle(color)
        context.draw(resolved, at: point, anchor: anchor)
    }

    static func digits(_ context: inout GraphicsContext, _ text: String, at point: CGPoint, size: CGFloat,
                       color: Color = Tint.text, anchor: UnitPoint = .center) {
        let resolved = Text(text)
            .font(Face.digits(size, weight: .semibold))
            .foregroundStyle(color)
        context.draw(resolved, at: point, anchor: anchor)
    }

    static func ease(_ value: Double) -> Double {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }

    static func cycle(_ time: Double, _ period: Double) -> Double {
        let rest = time.truncatingRemainder(dividingBy: period)
        return rest < 0 ? rest + period : rest
    }

    /// Le geste : lever les bras en sautant, 1,6 s, puis attendre. De 0 (au repos) à 1 (bras en l'air).
    static func lift(at time: Double, period: Double = 5) -> CGFloat {
        let moment = cycle(time, period)
        return moment < 1.6 ? CGFloat(sin(Double.pi * moment / 1.6)) : 0
    }

    /// Un personnage en fil de fer, les pieds posés sur `feet`.
    static func figure(_ context: inout GraphicsContext, feet: CGPoint, height: CGFloat, lift: CGFloat, color: Color, width: CGFloat = 2) {
        let ground = CGPoint(x: feet.x, y: feet.y - lift * height * 0.07)
        let hip = CGPoint(x: ground.x, y: ground.y - height * 0.42)
        let neck = CGPoint(x: ground.x, y: ground.y - height * 0.76)
        let radius = height * 0.09
        line(&context, from: hip, to: CGPoint(x: ground.x - height * 0.11, y: ground.y), color: color, width: width)
        line(&context, from: hip, to: CGPoint(x: ground.x + height * 0.11, y: ground.y), color: color, width: width)
        line(&context, from: hip, to: neck, color: color, width: width)
        let shoulder = CGPoint(x: neck.x, y: neck.y + height * 0.03)
        let angle = (-72 + 128 * Double(lift)) * Double.pi / 180
        let reach = height * 0.3
        for side: CGFloat in [-1, 1] {
            let hand = CGPoint(x: shoulder.x + side * CGFloat(cos(angle)) * reach, y: shoulder.y - CGFloat(sin(angle)) * reach)
            line(&context, from: shoulder, to: hand, color: color, width: width)
        }
        let head = CGRect(x: neck.x - radius, y: neck.y - radius * 2 - height * 0.015, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: head), with: .color(color), lineWidth: width)
    }

    /// Un point qui bat : là où poser le doigt.
    static func pulse(_ context: inout GraphicsContext, at point: CGPoint, time: Double, color: Color = Tint.signal, reach: CGFloat = 24) {
        for offset in [0.0, 0.5] {
            let beat = cycle(time * 0.9 + offset, 1)
            let radius = 6 + reach * CGFloat(beat)
            let ring = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            context.stroke(Path(ellipseIn: ring), with: .color(color.opacity(0.9 * (1 - beat))), lineWidth: 2)
        }
        let dot = CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: dot), with: .color(color))
    }

    /// Le fond de la planche : une trame de points, quatre repères d'angle, un trait de balayage, un compteur.
    static func backdrop(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        var dots = Path()
        let step: CGFloat = 26
        var y = step / 2
        while y < size.height {
            var x = step / 2
            while x < size.width {
                dots.addRect(CGRect(x: x, y: y, width: 1, height: 1))
                x += step
            }
            y += step
        }
        context.fill(dots, with: .color(Tint.text.opacity(0.1)))

        let arm: CGFloat = 14
        var corners = Path()
        for (cornerX, cornerY, dirX, dirY) in [(CGFloat(0.5), CGFloat(0.5), CGFloat(1), CGFloat(1)),
                                               (size.width - 0.5, 0.5, -1, 1),
                                               (0.5, size.height - 0.5, 1, -1),
                                               (size.width - 0.5, size.height - 0.5, -1, -1)] {
            corners.move(to: CGPoint(x: cornerX, y: cornerY + dirY * arm))
            corners.addLine(to: CGPoint(x: cornerX, y: cornerY))
            corners.addLine(to: CGPoint(x: cornerX + dirX * arm, y: cornerY))
        }
        context.stroke(corners, with: .color(Tint.dim.opacity(0.8)), lineWidth: 1)

        let sweep = size.height * CGFloat(cycle(time * 0.16, 1))
        line(&context, from: CGPoint(x: 0, y: sweep), to: CGPoint(x: size.width, y: sweep), color: Tint.signal.opacity(0.13), width: 1)

        let seconds = cycle(time, 60)
        digits(&context, String(format: "T+%04.1f", seconds), at: CGPoint(x: 10, y: 12), size: 10, color: Tint.dim.opacity(0.8), anchor: .leading)
    }

    // MARK: Planche 1 : le geste, puis son reflet

    static func echo(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let delay = 2.0
        let ground = size.height * 0.76
        let tall = min(size.height * 0.44, size.width * 0.36)
        let liveX = size.width * 0.25
        let screenX = size.width * 0.72
        let screenWidth = tall * 0.92
        let screenHeight = tall * 1.42
        let screen = CGRect(x: screenX - screenWidth / 2, y: ground + tall * 0.1 - screenHeight, width: screenWidth, height: screenHeight)

        line(&context, from: CGPoint(x: size.width * 0.06, y: ground), to: CGPoint(x: size.width * 0.94, y: ground), color: Tint.line, width: 1)

        // Toi, maintenant.
        figure(&context, feet: CGPoint(x: liveX, y: ground), height: tall, lift: lift(at: time), color: Tint.text)
        label(&context, T("TOI, MAINTENANT", "YOU, NOW"), at: CGPoint(x: liveX, y: ground + 18), color: Tint.text)

        // L'écran : le même geste, deux secondes après.
        context.stroke(Path(roundedRect: screen, cornerRadius: 10), with: .color(Tint.text.opacity(0.85)), lineWidth: 1.5)
        figure(&context, feet: CGPoint(x: screenX, y: ground), height: tall * 0.86, lift: lift(at: time - delay), color: Tint.signal, width: 2.4)
        label(&context, T("L'ÉCRAN, 2 S APRÈS", "THE SCREEN, 2 S LATER"), at: CGPoint(x: screenX, y: ground + tall * 0.1 + 18), color: Tint.signal)

        // Entre les deux, le temps qui passe.
        let from = CGPoint(x: liveX + tall * 0.42, y: ground - tall * 0.5)
        let to = CGPoint(x: screen.minX - 10, y: ground - tall * 0.5)
        if to.x - from.x > 24 {
            line(&context, from: from, to: to, color: Tint.dim, width: 1.5, dash: [5, 6], phase: -CGFloat(time) * 26)
            line(&context, from: to, to: CGPoint(x: to.x - 7, y: to.y - 5), color: Tint.dim)
            line(&context, from: to, to: CGPoint(x: to.x - 7, y: to.y + 5), color: Tint.dim)
            digits(&context, "−2 s", at: CGPoint(x: (from.x + to.x) / 2, y: from.y - 16), size: 15, color: Tint.text)
        }
    }

    // MARK: Planche 2 : la règle, et le doigt qui choisit

    static func ruler(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let values = [2, 3, 5, 8, 12, 20, 30, 60]
        let order = [1, 3, 5, 2]
        let span = 1.9
        let turn = Int(time / span)
        let moment = cycle(time, span) / span
        let current = order[((turn % order.count) + order.count) % order.count]
        let next = order[(((turn + 1) % order.count) + order.count) % order.count]

        let left = size.width * 0.07
        let right = size.width * 0.93
        let cell = (right - left) / CGFloat(values.count)
        let base = size.height * 0.62
        func center(_ index: Int) -> CGFloat { left + cell * (CGFloat(index) + 0.5) }

        // Le repère glisse d'un cran à l'autre une fois le doigt posé.
        let slide = CGFloat(ease((moment - 0.5) / 0.22))
        let head = center(current) + (center(next) - center(current)) * slide
        let shown = moment > 0.6 ? next : current

        label(&context, T("DIFFÉRÉ", "DELAY"), at: CGPoint(x: size.width / 2, y: size.height * 0.16), size: 12, color: Tint.dim)
        digits(&context, "−\(values[shown]) s", at: CGPoint(x: size.width / 2, y: size.height * 0.33),
               size: min(size.height * 0.2, 76), color: Tint.signal)

        line(&context, from: CGPoint(x: left, y: base), to: CGPoint(x: right, y: base), color: Tint.text.opacity(0.7), width: 1)
        for index in values.indices {
            let x = center(index)
            let chosen = index == shown && (moment < 0.5 || moment > 0.72)
            for minor: CGFloat in [-0.3, -0.15, 0.15, 0.3] {
                line(&context, from: CGPoint(x: x + cell * minor, y: base), to: CGPoint(x: x + cell * minor, y: base + 5),
                     color: Tint.text.opacity(0.4), width: 1)
            }
            line(&context, from: CGPoint(x: x, y: base), to: CGPoint(x: x, y: base + 13), color: chosen ? Tint.signal : Tint.text.opacity(0.75),
                 width: chosen ? 2 : 1)
            digits(&context, "\(values[index])", at: CGPoint(x: x, y: base + 30), size: 15, color: chosen ? Tint.signal : Tint.text.opacity(0.75))
        }
        var marker = Path()
        marker.move(to: CGPoint(x: head - 7, y: base - 14))
        marker.addLine(to: CGPoint(x: head + 7, y: base - 14))
        marker.addLine(to: CGPoint(x: head, y: base - 2))
        marker.closeSubpath()
        context.fill(marker, with: .color(Tint.signal))

        // Le doigt : il bat sur le cran visé, puis le repère y vient.
        if moment < 0.6 {
            pulse(&context, at: CGPoint(x: center(next), y: base + 30), time: time)
        }
        label(&context, T("TOUCHE UN CRAN", "TAP A NOTCH"), at: CGPoint(x: size.width / 2, y: min(size.height - 14, base + 72)), color: Tint.text)
    }

    // MARK: Planche 3 : plier, c'est remonter le temps

    static func fold(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        // Une petite histoire en boucle : le geste file dans le passé, on plie pour le retrouver, on déplie.
        let moment = cycle(time, 7)
        let missed = 6.0
        let gone = ease(moment / 1.4)
        let bend: Double
        if moment < 1.8 {
            bend = 0
        } else if moment < 3.3 {
            bend = ease((moment - 1.8) / 1.5)
        } else if moment < 4.9 {
            bend = 1
        } else if moment < 6.2 {
            bend = 1 - ease((moment - 4.9) / 1.3)
        } else {
            bend = 0
        }
        let found = bend > 0.97
        let presence = moment > 6.2 ? max(0, 1 - (moment - 6.2) / 0.6) : 1

        // La piste du temps : le présent à droite, la tête de lecture qui recule jusqu'au geste.
        let left = size.width * 0.12
        let right = size.width * 0.88
        let track = size.height * 0.34
        let reach = (right - left) * CGFloat(missed / 10)
        let head = right - reach * CGFloat(bend)
        let spot = CGPoint(x: right - reach * CGFloat(gone), y: track)
        digits(&context, offsetText(bend * missed), at: CGPoint(x: size.width / 2, y: size.height * 0.12),
               size: min(size.height * 0.12, 40), color: bend > 0.02 ? Tint.signal : Tint.text)
        for step in 0...10 {
            let x = left + (right - left) * CGFloat(step) / 10
            line(&context, from: CGPoint(x: x, y: track - (step % 5 == 0 ? 8 : 4)), to: CGPoint(x: x, y: track), color: Tint.text.opacity(0.45), width: 1)
        }
        line(&context, from: CGPoint(x: left, y: track), to: CGPoint(x: right, y: track), color: Tint.text.opacity(0.45), width: 1)
        line(&context, from: CGPoint(x: head, y: track), to: CGPoint(x: right, y: track), color: Tint.signal, width: 3)
        line(&context, from: CGPoint(x: head, y: track - 12), to: CGPoint(x: head, y: track + 12), color: Tint.signal, width: 2)
        label(&context, "−10 s", at: CGPoint(x: left, y: track + 20), color: Tint.dim)
        label(&context, T("MAINTENANT", "NOW"), at: CGPoint(x: right, y: track + 20), color: Tint.dim, anchor: .trailing)

        // Le geste qu'on veut revoir : un repère qui s'éloigne du présent, et que la tête de lecture vient rechercher.
        let mark = Path(ellipseIn: CGRect(x: spot.x - 6, y: spot.y - 6, width: 12, height: 12))
        if found {
            pulse(&context, at: spot, time: time)
        } else {
            context.fill(mark, with: .color(Tint.ink))
            context.stroke(mark, with: .color(Tint.text.opacity(presence)), lineWidth: 2)
        }
        let caption = found ? T("TU LE REVOIS", "THERE IT IS") : gone < 0.98 ? T("TON GESTE", "YOUR MOVE") : T("DÉJÀ PASSÉ", "ALREADY GONE")
        label(&context, caption, at: CGPoint(x: min(spot.x, right - 34), y: track - 24),
              color: (found ? Tint.signal : Tint.text).opacity(presence))

        // Le téléphone vu par la tranche : deux moitiés autour de la charnière.
        let hinge = CGPoint(x: size.width / 2, y: size.height * 0.82)
        let half = min(size.width * 0.3, size.height * 0.36)
        let tilt = bend * 17.5 * Double.pi / 180
        let reachX = CGFloat(cos(tilt)) * half
        let reachY = CGFloat(sin(tilt)) * half
        line(&context, from: CGPoint(x: hinge.x - half, y: hinge.y), to: CGPoint(x: hinge.x + half, y: hinge.y), color: Tint.line, width: 1.5, dash: [4, 5])
        line(&context, from: hinge, to: CGPoint(x: hinge.x - reachX, y: hinge.y - reachY), color: Tint.text, width: 6)
        line(&context, from: hinge, to: CGPoint(x: hinge.x + reachX, y: hinge.y - reachY), color: Tint.text, width: 6)
        let knuckle = CGRect(x: hinge.x - 5, y: hinge.y - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: knuckle), with: .color(Tint.signal))
        digits(&context, "\(Int((180 - bend * 35).rounded()))°", at: CGPoint(x: hinge.x, y: hinge.y + 20), size: 13, color: Tint.dim)

        // Les deux mains poussent les bords vers le haut.
        if bend > 0.02 && bend < 0.98 {
            for side: CGFloat in [-1, 1] {
                let tip = CGPoint(x: hinge.x + side * reachX, y: hinge.y - reachY - 12)
                line(&context, from: CGPoint(x: tip.x, y: tip.y + 22 + reachY * 0.2), to: tip, color: Tint.signal, width: 1.5, dash: [3, 4])
            }
        }
        // La charnière commande la tête de lecture.
        line(&context, from: CGPoint(x: head, y: track + 14), to: CGPoint(x: head, y: track + 30), color: Tint.signal.opacity(0.6), width: 1, dash: [2, 4])
    }

    // MARK: Planche 4 : Duo ouvert, l'écran extérieur face à la personne filmée

    static func outer(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let delay = 2.0
        let ground = size.height * 0.8
        let tall = min(size.height * 0.4, size.width * 0.3)
        let subjectX = size.width * 0.2
        let phoneX = size.width * 0.58
        let coachX = size.width * 0.86
        let chest = ground - tall * 0.58
        let slab = CGRect(x: phoneX - 4, y: chest - tall * 0.3, width: 8, height: tall * 0.6)

        line(&context, from: CGPoint(x: size.width * 0.06, y: ground), to: CGPoint(x: size.width * 0.94, y: ground), color: Tint.line, width: 1)

        // La personne filmée, toi, et le téléphone ouvert entre vous deux (vu par la tranche).
        figure(&context, feet: CGPoint(x: subjectX, y: ground), height: tall, lift: lift(at: time), color: Tint.text)
        figure(&context, feet: CGPoint(x: coachX, y: ground), height: tall * 0.94, lift: 0.12, color: Tint.dim)
        context.fill(Path(roundedRect: slab, cornerRadius: 3), with: .color(Tint.text))
        context.fill(Path(CGRect(x: slab.minX - 3, y: slab.minY + 12, width: 3, height: slab.height - 20)), with: .color(Tint.signal))
        label(&context, T("LA PERSONNE FILMÉE", "THE PERSON FILMED"), at: CGPoint(x: subjectX, y: ground + 18), color: Tint.text)
        label(&context, T("TOI", "YOU"), at: CGPoint(x: coachX, y: ground + 18), color: Tint.dim)

        // Les caméras arrière la filment ; l'écran extérieur lui renvoie son reflet.
        let flow = CGFloat(time) * 26
        let near = subjectX + tall * 0.4
        line(&context, from: CGPoint(x: near, y: slab.minY + 6), to: CGPoint(x: slab.minX - 8, y: slab.minY + 6),
             color: Tint.text.opacity(0.7), width: 1.5, dash: [5, 6], phase: -flow)
        line(&context, from: CGPoint(x: near, y: chest + 6), to: CGPoint(x: slab.minX - 8, y: chest + 6),
             color: Tint.signal, width: 1.5, dash: [5, 6], phase: flow)
        line(&context, from: CGPoint(x: slab.maxX + 8, y: chest), to: CGPoint(x: coachX - tall * 0.3, y: chest),
             color: Tint.dim, width: 1.5, dash: [5, 6], phase: -flow)

        // Ce que montre l'écran extérieur, en grand : son geste, deux secondes après.
        let glassHeight = min(size.height * 0.34, tall * 0.9)
        let glassWidth = glassHeight * 0.68
        let glass = CGRect(x: phoneX - glassWidth / 2, y: max(26, slab.minY - glassHeight - 22), width: glassWidth, height: glassHeight)
        context.stroke(Path(roundedRect: glass, cornerRadius: 8), with: .color(Tint.signal), lineWidth: 1.5)
        figure(&context, feet: CGPoint(x: glass.midX, y: glass.maxY - 10), height: glassHeight * 0.7, lift: lift(at: time - delay),
               color: Tint.signal, width: 2)
        line(&context, from: CGPoint(x: slab.minX - 1, y: slab.minY + 12), to: CGPoint(x: glass.minX + 4, y: glass.maxY),
             color: Tint.signal.opacity(0.6), width: 1, dash: [2, 4])
        label(&context, T("ÉCRAN EXTÉRIEUR  −2 s", "OUTER SCREEN  −2 s"), at: CGPoint(x: glass.midX, y: glass.minY - 12), color: Tint.signal)
    }
}

// MARK: - Le guide sur la vraie interface

/// Les endroits que le guide montre du doigt.
enum CoachSpot: Hashable {
    case mirror, ruler, keys, settings
}

struct CoachSpotKey: PreferenceKey {
    static var defaultValue: [CoachSpot: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [CoachSpot: Anchor<CGRect>], nextValue: () -> [CoachSpot: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Déclare cette vue comme un endroit que le guide peut éclairer.
    func coachSpot(_ spot: CoachSpot) -> some View {
        anchorPreference(key: CoachSpotKey.self, value: .bounds) { [spot: $0] }
    }
}

/// Un voile sombre sur l'interface, une fenêtre sur la commande du moment, un point qui bat là où poser le doigt,
/// et une carte qui dit à quoi elle sert. Toucher n'importe où passe à la suite.
/// Le voile sombre du guide, percé d'une fenêtre sur la commande montrée.
private struct CoachVeil: Shape {
    let hole: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: 8, height: 8))
        return path
    }
}

struct CoachOverlay: View {
    let session: Session
    let step: Int
    let spots: [CoachSpot: CGRect]
    let size: CGSize

    @State private var began = Date()

    var body: some View {
        let steps = Session.guideSteps
        let spot = steps[min(max(0, step), steps.count - 1)]
        let hole = window(for: spot)
        let cardWidth = min(360, size.width - 32)
        // Ce qui bouge (le liseré, le point de contact) tient dans un petit cadre autour de la fenêtre.
        let lively = hole.insetBy(dx: -36, dy: -36)
        ZStack {
            // Le voile ne bouge pas : il n'est dessiné qu'une fois par étape, pas à chaque image.
            CoachVeil(hole: hole)
                .fill(Color.black.opacity(0.74), style: FillStyle(eoFill: true))
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let time = timeline.date.timeIntervalSince(began)
                Canvas { context, _ in
                    context.translateBy(x: -lively.minX, y: -lively.minY)
                    context.stroke(Path(roundedRect: hole, cornerRadius: 8), with: .color(Tint.signal),
                                   style: StrokeStyle(lineWidth: 1.5, dash: [7, 6], dashPhase: -CGFloat(time) * 16))
                    if let point = touchPoint(for: spot, in: hole, time: time) {
                        IntroArt.pulse(&context, at: point, time: time)
                    }
                }
            }
            .frame(width: lively.width, height: lively.height)
            .position(x: lively.midX, y: lively.midY)
            .allowsHitTesting(false)
            card(spot: spot, count: steps.count)
                .frame(width: cardWidth)
                .offset(x: cardShift(hole: hole, cardWidth: cardWidth))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: cardPlacement(hole: hole).alignment)
                .padding(cardPlacement(hole: hole).edge, cardPlacement(hole: hole).distance)
        }
        .contentShape(Rectangle())
        .onTapGesture { session.advanceGuide() }
        .animation(.easeInOut(duration: 0.25), value: step)
        .accessibilityAddTraits(.isButton)
    }

    /// La fenêtre : le cadre de la commande, un peu élargi. Le miroir en plein écran est réduit à son milieu.
    private func window(for spot: CoachSpot) -> CGRect {
        let raw = spots[spot] ?? CGRect(x: size.width / 2 - 70, y: size.height / 2 - 70, width: 140, height: 140)
        if spot == .mirror && raw.width * raw.height > size.width * size.height * 0.7 {
            return CGRect(x: size.width * 0.1, y: size.height * 0.16, width: size.width * 0.8, height: size.height * 0.4)
        }
        let grown = raw.insetBy(dx: spot == .mirror ? 0 : -6, dy: spot == .mirror ? 0 : -6)
        return grown.intersection(CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4))
    }

    /// Là où poser le doigt : un cran de la règle, les touches l'une après l'autre, le bouton des réglages.
    private func touchPoint(for spot: CoachSpot, in hole: CGRect, time: Double) -> CGPoint? {
        switch spot {
        case .mirror:
            return nil
        case .ruler:
            return CGPoint(x: hole.minX + hole.width * 2.5 / 8, y: hole.maxY - 16)
        case .keys:
            let key = Int(time / 1.1) % 6
            return CGPoint(x: hole.minX + hole.width * (CGFloat(key) + 0.5) / 6, y: hole.midY)
        case .settings:
            return CGPoint(x: hole.midX, y: hole.midY)
        }
    }

    /// La carte se pose sous la fenêtre s'il y a la place, au-dessus sinon, et à défaut en bas de la fenêtre.
    private func cardPlacement(hole: CGRect) -> (alignment: Alignment, edge: Edge.Set, distance: CGFloat) {
        let room: CGFloat = 210
        if size.height - hole.maxY >= room {
            return (.top, .top, hole.maxY + 16)
        }
        if hole.minY >= room {
            return (.bottom, .bottom, size.height - hole.minY + 16)
        }
        return (.bottom, .bottom, size.height - hole.maxY + 16)
    }

    private func cardShift(hole: CGRect, cardWidth: CGFloat) -> CGFloat {
        let limit = max(0, size.width / 2 - cardWidth / 2 - 16)
        return min(limit, max(-limit, hole.midX - size.width / 2))
    }

    private func card(spot: CoachSpot, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(String(format: "%02d / %02d", step + 1, count))
                    .font(Face.digits(12, weight: .semibold))
                    .foregroundStyle(Tint.signal)
                Spacer(minLength: 0)
                Button {
                    session.endIntro()
                } label: {
                    Text(T("PASSER", "SKIP"))
                        .font(Face.label(12, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(Tint.dim)
                        .frame(height: 30)
                        .padding(.leading, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Text(title(spot))
                .font(Face.title(22))
                .foregroundStyle(Tint.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail(spot))
                .font(.system(size: 15))
                .foregroundStyle(Tint.dim)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Text(step + 1 < count ? T("TOUCHE POUR CONTINUER", "TAP TO CONTINUE") : T("TOUCHE POUR COMMENCER", "TAP TO START"))
                    .font(Face.label(12, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Tint.text)
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Tint.signal)
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Tint.panel)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Tint.line, lineWidth: 1))
        )
        .id(step)
        .transition(.opacity)
    }

    private func title(_ spot: CoachSpot) -> String {
        let seconds = Int(session.replay.delay)
        switch spot {
        case .mirror:
            return T("Ici, tout arrive \(seconds) secondes après.", "Here, everything shows up \(seconds) seconds later.")
        case .ruler:
            return T("Le retard se règle ici.", "Set the delay here.")
        case .keys:
            return T("Six touches sous le pouce.", "Six keys under your thumb.")
        case .settings:
            return T("Le reste est rangé ici.", "The rest lives here.")
        }
    }

    private func detail(_ spot: CoachSpot) -> String {
        switch spot {
        case .mirror:
            return T("Recule d'un pas, fais un geste, puis regarde : l'écran te le rejoue.",
                     "Step back, make a move, then look: the screen plays it back.")
        case .ruler:
            return T("Touche un cran : de 2 à 8 secondes, et jusqu'à 60 avec Pro.",
                     "Tap a notch: 2 to 8 seconds, and up to 60 with Pro.")
        case .keys:
            return T("CAMÉRA change d'objectif, MIROIR retourne l'image, RALENTI rejoue en boucle, PAUSE arrête l'image, GARDER enregistre un clip, GRILLE aide à se placer.",
                     "CAMERA switches lens, MIRROR flips the picture, SLOW-MO loops the replay, PAUSE stops the picture, KEEP saves a clip, GRID helps you line up.")
        case .settings:
            return session.hasHinge
                ? T("Écran extérieur, molette temporelle, affichage, et cette présentation quand tu veux la revoir.",
                    "Outer screen, time wheel, display, and this introduction whenever you want it again.")
                : T("L'affichage, les achats, et cette présentation quand tu veux la revoir.",
                    "Display, purchases, and this introduction whenever you want it again.")
        }
    }
}

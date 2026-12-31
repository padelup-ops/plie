import SwiftUI

// Les écrans : la toile où se dessine la scène, et ce qui se pose dessus (score, titre, pause, fin de partie, aide).
// Tout est mesuré en « petits côtés d'écran » comme le dessin, pour tenir sur l'iPhone Duo comme sur un iPhone.

extension Ink {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

/// Rend une liste de formes dans une toile SwiftUI.
enum Brush {
    static func path(_ t: Trace) -> Path {
        var p = Path()
        for s in t.segs {
            switch s {
            case .move(let v): p.move(to: CGPoint(x: v.x, y: v.y))
            case .line(let v): p.addLine(to: CGPoint(x: v.x, y: v.y))
            case .quad(let c, let v): p.addQuadCurve(to: CGPoint(x: v.x, y: v.y), control: CGPoint(x: c.x, y: c.y))
            case .cubic(let a, let b, let v):
                p.addCurve(to: CGPoint(x: v.x, y: v.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
            case .close: p.closeSubpath()
            }
        }
        return p
    }

    static func paint(_ pen: Pen, _ context: GraphicsContext) {
        for mark in pen.marks {
            switch mark {
            case .fill(let trace, let ink):
                context.fill(path(trace), with: .color(ink.color))
            case .stroke(let trace, let ink, let width):
                context.stroke(path(trace), with: .color(ink.color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            case .text(let string, let at, let size, let ink, let bold):
                let text = Text(string).font(.system(size: size, weight: bold ? .heavy : .regular, design: .serif)).foregroundStyle(ink.color)
                context.draw(text, at: CGPoint(x: at.x, y: at.y), anchor: .center)
            }
        }
    }
}

/// L'argile, la frise et l'olivier : dessinés une fois, tant que l'écran ne change pas de taille.
struct Backdrop: View, Equatable {
    let layout: Layout

    var body: some View {
        Canvas { context, _ in
            Brush.paint(Art.backdrop(layout), context)
        }
        .accessibilityHidden(true)
    }
}

/// La scène vivante : à chaque image, le monde avance puis se redessine.
struct SceneCanvas: View {
    let stage: Stage

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: stage.screen == .paused || stage.closed)) { time in
            Canvas { context, _ in
                stage.advance(to: time.date)
                Brush.paint(stage.pen, context)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Les mesures communes aux écrans.
struct Metrics {
    let layout: Layout
    /// Ce que le système réserve sur les côtés de l'écran couché (l'encoche, les coins arrondis).
    let sideInset: Double
    /// Ce que le système réserve en bas de l'écran couché (la barre d'accueil).
    let bottomInset: Double

    var s: Double { layout.short }
    /// Les bords intérieurs du terrain, entre les deux bandes noires, sans jamais passer sous l'encoche.
    var fieldLeft: Double { max(layout.left + World.border * s, sideInset) }
    var fieldWidth: Double { layout.long - 2 * fieldLeft }
    var band: Double { Layout.band * s }
    /// Le pied noir du vase, sous la frise.
    var baseTop: Double { (Layout.ground + 0.14) * s }
    var baseHeight: Double { max(0.09 * s, layout.short - baseTop - bottomInset * 0.6) }

    func font(_ size: Double, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size * s, weight: weight, design: .serif)
    }
}

/// Un bouton plein, couleur d'argile, ou seulement cerné quand il est secondaire.
struct VaseButton: ButtonStyle {
    let m: Metrics
    var filled = true
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        let height = (small ? 0.07 : 0.088) * m.s
        configuration.label
            .font(m.font(small ? 0.034 : 0.042))
            .tracking(0.004 * m.s)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(filled ? Paint.glaze.color : Paint.clayLight.color)
            .padding(.horizontal, (small ? 0.028 : 0.045) * m.s)
            .frame(minWidth: height, minHeight: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: 0.012 * m.s, style: .continuous)
                if filled {
                    shape.fill(configuration.isPressed ? Paint.clayLight.color : Paint.clay.color)
                    shape.inset(by: 0.007 * m.s).stroke(Paint.glaze.color.opacity(0.75), lineWidth: max(1, 0.003 * m.s))
                } else {
                    shape.fill(Paint.glaze.color)
                    shape.stroke(Paint.clay.color.opacity(configuration.isPressed ? 1 : 0.8), lineWidth: max(1, 0.004 * m.s))
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(Rectangle())
    }
}

/// Un cartouche noir cerné d'argile, pour la pause, la fin de partie et l'aide.
struct Panel<Content: View>: View {
    let m: Metrics
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
            VStack(spacing: 0.028 * m.s, content: content)
                .padding(.horizontal, 0.06 * m.s)
                .padding(.vertical, 0.05 * m.s)
                .frame(maxWidth: min(1.05 * m.s, m.fieldWidth - 0.08 * m.s))
                .background {
                    let shape = RoundedRectangle(cornerRadius: 0.02 * m.s, style: .continuous)
                    shape.fill(Paint.glaze.color)
                    shape.stroke(Paint.clay.color, lineWidth: max(1.5, 0.006 * m.s))
                    shape.inset(by: 0.014 * m.s).stroke(Paint.clay.color.opacity(0.55), lineWidth: max(1, 0.0025 * m.s))
                }
        }
        .frame(width: m.layout.long, height: m.layout.short)
    }
}

/// Tout ce qui se voit quand l'écran est couché : la scène et ce qui se pose dessus.
struct Board: View {
    let stage: Stage
    let layout: Layout
    let sideInset: Double
    let bottomInset: Double

    private var m: Metrics { Metrics(layout: layout, sideInset: sideInset, bottomInset: bottomInset) }

    var body: some View {
        let _ = stage.fit(layout)
        ZStack(alignment: .topLeading) {
            Backdrop(layout: layout).equatable()
            SceneCanvas(stage: stage)
            if !stage.hasHinge && (stage.screen == .playing || stage.screen == .title) && !stage.help {
                fingerPad
            }
            switch stage.screen {
            case .title: title
            case .playing: hud
            case .paused:
                hud
                paused
            case .over:
                hud
                over
            }
            if stage.help { help }
        }
        .frame(width: layout.long, height: layout.short)
        .clipped()
    }

    // MARK: Le doigt, quand il n'y a pas de charnière

    private var fingerPad: some View {
        Color.clear
            .frame(width: layout.long, height: m.baseTop)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in stage.fingerMoved(Double(v.startLocation.y - v.location.y) / (0.42 * layout.short)) }
                    .onEnded { _ in stage.fingerReleased() }
            )
            .accessibilityLabel(T("Glisser vers le haut pour dresser la colline", "Drag up to raise the hill"))
    }

    // MARK: En jeu

    private var hud: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0.03 * m.s) {
                Button {
                    stage.pause()
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 0.045 * m.s, weight: .bold))
                        .foregroundStyle(Paint.clayLight.color)
                        .frame(width: max(44, m.band), height: m.band)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T("Pause", "Pause"))
                .opacity(stage.screen == .playing ? 1 : 0)
                // Le score à gauche, le record tout à droite : rien d'écrit sur la charnière, au milieu.
                if stage.mode == .challenge {
                    label(T("SCORE", "SCORE"), grouped(stage.score))
                    Spacer(minLength: 0)
                    label(T("RECORD", "BEST"), grouped(max(stage.best, stage.score)))
                } else {
                    label(T("JOUR", "DAY"), roman(stage.days))
                    Spacer(minLength: 0)
                    label(T("CHUTES", "FALLS"), grouped(stage.falls))
                }
            }
            .padding(.trailing, 0.035 * m.s)
            .frame(width: m.fieldWidth, height: m.band)
            .offset(x: m.fieldLeft, y: 0)

            if (stage.hint || stage.stalled) && stage.screen == .playing {
                Text(stage.stalled
                     ? (stage.hasHinge
                        ? T("Il attend. Remets ton iPhone Duo à plat.", "He is waiting. Lay your iPhone Duo flat.")
                        : T("Il attend. Lâche l'écran.", "He is waiting. Let go of the screen."))
                     : (stage.hasHinge
                        ? T("Plie ton iPhone Duo pour dresser la colline", "Fold your iPhone Duo to raise the hill")
                        : T("Glisse le doigt vers le haut pour dresser la colline", "Drag a finger up to raise the hill")))
                    .font(m.font(0.04, .bold))
                    .foregroundStyle(Paint.clayLight.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: m.fieldWidth - 0.06 * m.s, height: m.baseHeight)
                    .offset(x: m.fieldLeft + 0.03 * m.s, y: m.baseTop)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: stage.hint)
        .animation(.easeInOut(duration: 0.4), value: stage.stalled)
    }

    private func label(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0.014 * m.s) {
            Text(name)
                .font(m.font(0.03, .bold))
                .tracking(0.004 * m.s)
                .foregroundStyle(Paint.clay.color)
            Text(value)
                .font(m.font(0.052))
                .monospacedDigit()
                .foregroundStyle(Paint.clayLight.color)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private func roman(_ n: Int) -> String {
        guard n > 0 && n < 4000 else { return "\(n)" }
        let table: [(Int, String)] = [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
                                      (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
        var left = n
        var out = ""
        for (value, letters) in table {
            while left >= value {
                out += letters
                left -= value
            }
        }
        return out
    }

    // MARK: L'accueil

    private var title: some View {
        ZStack(alignment: .topLeading) {
            // Le titre, dans le ciel, entre l'olivier et la colonne.
            let skyLeft = layout.left + 0.46 * m.s
            let skyRight = layout.left + (layout.width - 0.2) * m.s
            VStack(spacing: 0.006 * m.s) {
                Text("SISYFOLD")
                    .font(m.font(0.125, .black))
                    .tracking(0.012 * m.s)
                    .foregroundStyle(Paint.glaze.color)
                Text(T("Tu es la colline.", "You are the hill."))
                    .font(.system(size: 0.047 * m.s, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Paint.glaze.color.opacity(0.9))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: max(0.3 * m.s, skyRight - skyLeft), height: 0.24 * m.s)
            .offset(x: skyLeft, y: m.band + 0.045 * m.s)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            HStack(spacing: 0.022 * m.s) {
                Button(T("ÉTERNITÉ", "ETERNITY")) { stage.begin(.eternity) }
                    .buttonStyle(VaseButton(m: m, filled: false))
                Button(T("DÉFI", "CHALLENGE")) { stage.begin(.challenge) }
                    .buttonStyle(VaseButton(m: m))
                Spacer(minLength: 0)
                if stage.best > 0 {
                    label(T("RECORD", "BEST"), grouped(stage.best))
                }
                icon(stage.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill", T("Sons", "Sounds")) { stage.setSound(!stage.soundOn) }
                icon("questionmark", T("Comment jouer", "How to play")) { stage.help = true }
            }
            .frame(width: m.fieldWidth - 0.05 * m.s, height: m.baseHeight)
            .offset(x: m.fieldLeft + 0.025 * m.s, y: m.baseTop)
        }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 0.038 * m.s, weight: .bold))
        }
        .buttonStyle(VaseButton(m: m, filled: false, small: true))
        .accessibilityLabel(label)
    }

    // MARK: La pause

    private var paused: some View {
        Panel(m: m) {
            Text(T("PAUSE", "PAUSED"))
                .font(m.font(0.075, .black))
                .tracking(0.01 * m.s)
                .foregroundStyle(Paint.clayLight.color)
            HStack(spacing: 0.02 * m.s) {
                toggle(T("Sons", "Sounds"), stage.soundOn) { stage.setSound(!stage.soundOn) }
                toggle(T("Musique", "Music"), stage.musicOn) { stage.setMusic(!stage.musicOn) }
                toggle(T("Vibrations", "Haptics"), stage.hapticsOn) { stage.setHaptics(!stage.hapticsOn) }
            }
            HStack(spacing: 0.025 * m.s) {
                Button(T("ACCUEIL", "HOME")) { stage.quit() }
                    .buttonStyle(VaseButton(m: m, filled: false))
                Button(T("REPRENDRE", "RESUME")) { stage.resume() }
                    .buttonStyle(VaseButton(m: m))
            }
        }
    }

    private func toggle(_ name: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 0.012 * m.s) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                Text(name)
            }
        }
        .buttonStyle(VaseButton(m: m, filled: false, small: true))
        .opacity(on ? 1 : 0.6)
        .accessibilityValue(on ? T("activé", "on") : T("coupé", "off"))
    }

    // MARK: La fin de partie

    private var over: some View {
        Panel(m: m) {
            Text(T("SISYPHE EST LIBRE", "SISYPHUS IS FREE"))
                .font(m.font(0.07, .black))
                .tracking(0.006 * m.s)
                .foregroundStyle(Paint.clayLight.color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(stage.falls == 0
                 ? T("Il a atteint le sommet sans que la colline bouge.", "He reached the summit and the hill never moved.")
                 : (stage.falls == 1
                    ? T("Tu l'as fait tomber une fois avant qu'il n'atteigne le sommet.", "You sent him down once before he reached the summit.")
                    : T("Tu l'as fait tomber \(stage.falls) fois avant qu'il n'atteigne le sommet.", "You sent him down \(stage.falls) times before he reached the summit.")))
                .font(.system(size: 0.036 * m.s, weight: .medium, design: .serif).italic())
                .foregroundStyle(Paint.white.color.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            HStack(alignment: .firstTextBaseline, spacing: 0.06 * m.s) {
                label(T("SCORE", "SCORE"), grouped(stage.score))
                if stage.record {
                    Text(T("NOUVEAU RECORD", "NEW BEST"))
                        .font(m.font(0.036, .bold))
                        .foregroundStyle(Paint.white.color)
                } else {
                    label(T("RECORD", "BEST"), grouped(stage.best))
                }
            }
            HStack(spacing: 0.025 * m.s) {
                Button(T("ACCUEIL", "HOME")) { stage.quit() }
                    .buttonStyle(VaseButton(m: m, filled: false))
                Button(T("REJOUER", "PLAY AGAIN")) { stage.begin(.challenge) }
                    .buttonStyle(VaseButton(m: m))
            }
        }
        .transition(.opacity)
    }

    // MARK: L'aide

    private var help: some View {
        Panel(m: m) {
            Text(T("COMMENT JOUER", "HOW TO PLAY"))
                .font(m.font(0.058, .black))
                .tracking(0.008 * m.s)
                .foregroundStyle(Paint.clayLight.color)
            VStack(alignment: .leading, spacing: 0.016 * m.s) {
                line(T("Sisyphe pousse son rocher vers le sommet. Toi, tu es la colline.",
                       "Sisyphus pushes his boulder to the summit. You are the hill."))
                line(stage.hasHinge
                     ? T("Plie ton iPhone Duo : le versant se dresse et Sisyphe dévale avec son rocher.",
                         "Fold your iPhone Duo: the slope rises and Sisyphus tumbles down with his boulder.")
                     : T("Glisse le doigt vers le haut : le versant se dresse et Sisyphe dévale. Sur iPhone Duo, il suffit de plier le téléphone.",
                         "Drag a finger up: the slope rises and Sisyphus tumbles down. On iPhone Duo, just fold the phone."))
                line(T("Défi : plus il tombe de haut, plus tu marques. Par surprise ×2, tout près du sommet ×3. S'il y arrive, il est libre et la partie s'arrête.",
                       "Challenge: the higher he falls from, the more you score. By surprise ×2, right below the summit ×3. If he makes it, he is free and the game ends."))
                line(T("Éternité : ni score ni fin. Au sommet, le rocher repart tout seul, comme dans le mythe.",
                       "Eternity: no score, no end. At the summit the boulder rolls back on its own, as in the myth."))
            }
            Button(T("COMPRIS", "GOT IT")) { stage.help = false }
                .buttonStyle(VaseButton(m: m))
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 0.034 * m.s, weight: .medium, design: .serif))
            .foregroundStyle(Paint.white.color.opacity(0.92))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// L'iPhone Duo est refermé : on invite à le déplier.
struct ClosedPrompt: View {
    var body: some View {
        ZStack {
            Paint.glaze.color
            VStack(spacing: 22) {
                // Deux volets qui s'ouvrent.
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Paint.clay.color).frame(width: 44, height: 62)
                        .rotation3DEffect(.degrees(28), axis: (x: 0, y: 1, z: 0), anchor: .trailing)
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Paint.clayLight.color).frame(width: 44, height: 62)
                        .rotation3DEffect(.degrees(-28), axis: (x: 0, y: 1, z: 0), anchor: .leading)
                }
                Text("SISYFOLD")
                    .font(.system(size: 34, weight: .black, design: .serif))
                    .tracking(3)
                    .foregroundStyle(Paint.clayLight.color)
                Text(T("Déplie ton iPhone Duo pour jouer.", "Unfold your iPhone Duo to play."))
                    .font(.system(size: 19, weight: .medium, design: .serif))
                    .foregroundStyle(Paint.white.color.opacity(0.9))
                    .multilineTextAlignment(.center)
            }
            .padding(28)
        }
    }
}

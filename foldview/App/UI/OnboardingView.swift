import SwiftUI

/// L'accueil : comment poser le téléphone, en trois étapes. L'effet ne marche que si l'écran est une vraie fenêtre fixe :
/// bien incliné, à bonne distance, et avec le suivi de la tête.
struct OnboardingView: View {
    @Bindable var model: AppModel
    let posture: Posture
    @State private var step = 0

    /// L'angle conseillé entre l'écran et le bureau, en degrés.
    static let goodAngle = 60...75

    var body: some View {
        ZStack {
            Ink.night.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 22) {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i <= step ? Ink.glow : Ink.dim.opacity(0.3))
                            .frame(width: i == step ? 28 : 10, height: 6)
                    }
                }
                .accessibilityLabel(T("Étape \(step + 1) sur 3", "Step \(step + 1) of 3"))

                Group {
                    switch step {
                    case 0: place
                    case 1: sit
                    default: track
                    }
                }
                .frame(maxWidth: 440)
                .transition(.opacity)
            }
            .padding(28)
        }
        .animation(.easeOut(duration: 0.2), value: step)
    }

    // MARK: 1. Poser

    private var place: some View {
        VStack(spacing: 18) {
            PostureDiagram(angle: Double(model.elevation), showsViewer: false)
                .frame(height: 150)
            Text(T("Pose le téléphone", "Set the phone down"))
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(posture == .stand
                 ? T("Plié à moitié, la moitié basse à plat sur le bureau. Incline la moitié haute entre 60 et 75° : la pièce apparaît dans le pli, sur les deux moitiés.",
                     "Half folded, bottom half flat on the desk. Tilt the top half between 60 and 75°: the room appears in the fold, across both halves.")
                 : T("Sur un support, ou plié à moitié si c'est un iPhone Duo. L'écran doit pencher en arrière, entre 60 et 75° par rapport au bureau.",
                     "On a stand, or half folded if it's an iPhone Duo. The screen should lean back, between 60 and 75° from the desk."))
                .multilineTextAlignment(.center)
                .foregroundStyle(Ink.dim)
            if model.tiltAvailable || posture == .stand {
                let good = OnboardingView.goodAngle.contains(model.elevation)
                Label(T("Angle actuel : \(model.elevation)°", "Current angle: \(model.elevation)°"),
                      systemImage: good ? "checkmark.circle.fill" : "arrow.up.and.down.circle")
                    .font(.system(.headline, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(good ? Ink.good : Ink.warn)
            }
            primary(T("Continuer", "Continue")) { step = 1 }
        }
    }

    // MARK: 2. S'installer

    private var sit: some View {
        VStack(spacing: 18) {
            PostureDiagram(angle: Double(model.elevation), showsViewer: true)
                .frame(height: 150)
            Text(T("Installe-toi en face", "Sit in front of it"))
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(T("Le visage à 50 à 70 cm de l'écran, à peu près la longueur d'un bras. L'écran devient une fenêtre : la pièce derrière garde sa place quand tu bouges.",
                   "Your face 50 to 70 cm from the screen, about an arm's length. The screen becomes a window: the room behind it stays put when you move."))
                .multilineTextAlignment(.center)
                .foregroundStyle(Ink.dim)
            primary(T("Continuer", "Continue")) { step = 2 }
            secondary(T("Retour", "Back")) { step = 0 }
        }
    }

    // MARK: 3. Activer le suivi

    private var track: some View {
        VStack(spacing: 18) {
            Image(systemName: "eye.fill")
                .font(.system(size: 54))
                .foregroundStyle(Ink.glow)
                .frame(height: 90)
            Text(T("Active le suivi de la tête", "Turn on head tracking"))
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(T("La caméra avant repère où sont tes yeux pour redessiner la perspective à chaque image. Tout se passe sur l'appareil : aucune image n'est enregistrée ni envoyée. Tu peux couper le suivi à tout moment.",
                   "The front camera finds where your eyes are and redraws the perspective on every frame. Everything stays on the device: no image is recorded or sent. You can turn tracking off at any time."))
                .multilineTextAlignment(.center)
                .foregroundStyle(Ink.dim)
            primary(T("Activer le suivi", "Turn on tracking")) {
                model.trackingEnabled = true
                model.onboardingDone = true
            }
            secondary(T("Continuer sans la caméra", "Continue without the camera")) {
                model.trackingEnabled = false
                model.onboardingDone = true
            }
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(Ink.night)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Ink.glow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.top, 6)
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(Ink.dim)
            .frame(minHeight: 44)
    }
}

/// Le croquis de la posture, vu de côté : le bureau, le téléphone à son angle actuel, et la personne en face.
struct PostureDiagram: View {
    /// L'angle entre l'écran et le bureau, en degrés.
    let angle: Double
    let showsViewer: Bool

    var body: some View {
        Canvas { context, size in
            let desk = size.height - 18
            let foot = CGPoint(x: showsViewer ? size.width * 0.24 : size.width * 0.42, y: desk)
            let length = size.height * 0.62
            let a = max(15, min(100, angle)) * .pi / 180
            // Le bureau
            var deskLine = Path()
            deskLine.move(to: CGPoint(x: 12, y: desk)); deskLine.addLine(to: CGPoint(x: size.width - 12, y: desk))
            context.stroke(deskLine, with: .color(Ink.dim.opacity(0.5)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            // La moitié posée à plat (iPhone Duo), vers la personne
            var flat = Path()
            flat.move(to: foot); flat.addLine(to: CGPoint(x: foot.x + length * 0.9, y: desk))
            context.stroke(flat, with: .color(Ink.line.opacity(0.5)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            // L'écran : il penche en arrière, loin de la personne (qui est à droite)
            let top = CGPoint(x: foot.x - cos(a) * length, y: desk - sin(a) * length)
            var screen = Path()
            screen.move(to: foot); screen.addLine(to: top)
            context.stroke(screen, with: .color(Ink.glow), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            // L'arc de l'angle
            var arc = Path()
            arc.addArc(center: foot, radius: length * 0.36, startAngle: .degrees(180), endAngle: .degrees(180 + max(15, min(100, angle))), clockwise: false)
            context.stroke(arc, with: .color(Ink.warn), lineWidth: 2)
            let good = OnboardingView.goodAngle.contains(Int(angle.rounded()))
            context.draw(Text("\(Int(angle.rounded()))°").font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(good ? Ink.good : Ink.warn),
                         at: CGPoint(x: foot.x - length * 0.56, y: desk - length * 0.2))
            if showsViewer {
                // La personne : une tête, et la distance
                let head = CGPoint(x: size.width * 0.86, y: desk - length * 1.05)
                context.fill(Path(ellipseIn: CGRect(x: head.x - 15, y: head.y - 15, width: 30, height: 30)), with: .color(Ink.text))
                let middle = CGPoint(x: (foot.x + top.x) / 2, y: (foot.y + top.y) / 2)
                var sight = Path()
                sight.move(to: CGPoint(x: head.x - 20, y: head.y + 4)); sight.addLine(to: CGPoint(x: middle.x + 10, y: middle.y - 4))
                context.stroke(sight, with: .color(Ink.dim), style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
                context.draw(Text("50–70 cm").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(Ink.text),
                             at: CGPoint(x: (head.x + middle.x) / 2, y: (head.y + middle.y) / 2 - 16))
            }
        }
        .accessibilityHidden(true)
    }
}

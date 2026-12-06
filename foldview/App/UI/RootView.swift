import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    /// Les commandes posées sur la pièce s'effacent après quelques secondes sans toucher l'écran : il ne reste que la
    /// pièce et l'horloge (mode « toujours allumé »). Un appui les fait revenir.
    @State private var controlsShown = true
    @State private var lastTouch = Date()

    /// Sur un écran d'un seul tenant, le panneau est une feuille ; sur l'iPhone Duo à moitié plié, il est sur le pupitre.
    private var sheetShown: Binding<Bool> {
        Binding(get: { model.panel != nil && model.posture != .stand && !model.arranger.active },
                set: { if !$0, !model.arranger.active { model.panel = nil } })
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let posture = Posture.from(hinge: model.hingeAngle, wide: wide)
            ZStack {
                VStack(spacing: 0) {
                    // La fenêtre : tout l'écran, ou la moitié relevée de l'iPhone Duo.
                    Stage(model: model)
                        .overlay { PeekSurface(model: model) { lastTouch = Date() } }
                    if posture == .stand {
                        // La moitié posée sur le bureau : le sol de la pièce s'y prolonge, à l'échelle.
                        DeckView(model: model, awake: controlsShown) { lastTouch = Date() }
                            .frame(height: geo.size.height / 2)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                if model.arranger.active {
                    ArrangeBar(arranger: model.arranger)
                        .padding(.top, max(14, geo.safeAreaInsets.top + 6))
                        .padding(.horizontal, 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if posture != .stand, model.onboardingDone, controlsShown {
                    FloatingControls(model: model)
                        .padding(.horizontal, 18)
                        .padding(.bottom, max(18, geo.safeAreaInsets.bottom + 8))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity)
                }
                if let ringing = model.timer.ringing, model.onboardingDone {
                    // Ça sonne : de quoi arrêter sans ouvrir le panneau.
                    RingBanner(timer: model.timer, ringing: ringing)
                        .padding(.top, max(14, geo.safeAreaInsets.top + 6))
                        .padding(.horizontal, 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if !model.onboardingDone {
                    OnboardingView(model: model, posture: posture)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: posture)
            .animation(.easeOut(duration: 0.25), value: model.onboardingDone)
            .animation(.easeOut(duration: 0.2), value: model.arranger.active)
            .animation(.easeInOut(duration: 0.6), value: controlsShown)
            .animation(.easeOut(duration: 0.25), value: model.timer.ringing)
            .onChange(of: posture, initial: true) { _, new in model.posture = new }
        }
        .ignoresSafeArea()
        .background(Ink.night)
        .onHinge { angle in
            if model.debugHinge == nil { model.hingeAngle = angle }
        }
        .onAppear {
            if let simulated = model.debugHinge { model.hingeAngle = simulated }
        }
        .onChange(of: phase, initial: true) { _, new in model.setActive(new == .active) }
        .task(id: lastTouch) {
            controlsShown = true
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { controlsShown = false }
        }
        .sheet(isPresented: sheetShown) {
            ControlPanel(model: model)
                .presentationDetents([.height(330), .medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationBackground(.ultraThinMaterial)
        }

        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

/// Les gestes sur la pièce. Suivi coupé, on glisse le doigt pour jeter un œil sur les côtés. Quand on déplace un objet
/// (`Arranger`), on glisse pour le déplacer, on pince pour sa taille, on tourne deux doigts pour le faire pivoter.
struct PeekSurface: View {
    let model: AppModel
    /// On a touché la pièce : les commandes reviennent.
    var onTouch: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { onTouch() }
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if abs(value.translation.width) + abs(value.translation.height) < 12 { onTouch() }
                            if model.arranger.active {
                                model.arranger.drag(from: value.startLocation, to: value.location, in: geo.size)
                            } else if !model.faceVisible {
                                model.peek(value.translation)
                            }
                        }
                        .onEnded { _ in
                            model.arranger.dragEnded()
                            model.peek(nil)
                        }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            if model.arranger.active { model.arranger.pinch(value.magnification) }
                        }
                        .onEnded { _ in model.arranger.pinchEnded() }
                )
                .simultaneousGesture(
                    RotateGesture()
                        .onChanged { value in
                            if model.arranger.active { model.arranger.twist(value.rotation.radians) }
                        }
                        .onEnded { _ in model.arranger.twistEnded() }
                )
        }
        .accessibilityHidden(true)
    }
}

/// Le bandeau affiché pendant qu'on déplace un objet.
struct ArrangeBar: View {
    let arranger: Arranger

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(arranger.title).font(.system(.subheadline, design: .rounded, weight: .bold))
                Text(T("Glisse, pince, tourne", "Drag, pinch, twist"))
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Ink.dim)
            }
            Spacer(minLength: 0)
            if arranger.onWall {
                Button(T("Autre mur", "Other wall")) { arranger.nextWall() }
            }
            Button(T("Remettre", "Reset")) { arranger.reset() }
            Button(T("OK", "Done")) { arranger.done() }
                .buttonStyle(.borderedProminent)
                .tint(Ink.glow)
                .foregroundStyle(Ink.night)
        }
        .buttonStyle(.bordered)
        .font(.system(.subheadline, design: .rounded, weight: .semibold))
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Le bandeau affiché quand le minuteur ou l'alarme sonne.
struct RingBanner: View {
    let timer: TimerDesk
    let ringing: Ringing

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: ringing == .alarm ? "alarm.fill" : "timer")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Ink.glow)
            Text(ringing == .alarm ? T("C'est l'heure", "Time to wake up") : T("Minuteur terminé", "Timer done"))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
            Spacer(minLength: 0)
            if ringing == .alarm {
                Button(T("9 min", "9 min")) { timer.snooze() }
                    .accessibilityLabel(T("Répéter dans 9 minutes", "Snooze for 9 minutes"))
            }
            Button(T("Arrêter", "Stop")) { timer.stopRinging() }
                .buttonStyle(.borderedProminent)
                .tint(Ink.glow)
                .foregroundStyle(Ink.night)
        }
        .buttonStyle(.bordered)
        .font(.system(.subheadline, design: .rounded, weight: .semibold))
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Les commandes posées sur la pièce, quand l'écran est d'un seul tenant.
struct FloatingControls: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            StatusPill(model: model)
            Spacer(minLength: 0)
            RoundButton(symbol: model.trackingEnabled ? "eye.fill" : "eye.slash", label: T("Suivi de la tête", "Head tracking"),
                        active: model.trackingEnabled) {
                model.trackingEnabled.toggle()
            }
            RoundButton(symbol: "square.grid.2x2.fill", label: T("La pièce", "The room")) {
                model.panel = .decor
            }
        }
    }
}

/// Le sol du décor, prolongé sur la moitié posée : la même image, à la même échelle, calée sur la pliure. Cette moitié
/// est dans le plan du sol : il n'y a aucune perspective à calculer, et ce qui s'y dessine ne bouge pas avec la tête.
struct DeckFloor: View {
    let model: AppModel

    /// Répète l'image tous les `side` points. Dans la pièce, elle se répète depuis x = 0 (le milieu de l'écran) et
    /// z = 0 (la pliure, ici le bord haut).
    static func tile(_ image: UIImage, in context: GraphicsContext, size: CGSize, side: CGFloat) {
        guard side > 8 else { return }
        let tile = context.resolve(Image(uiImage: image))
        var x: CGFloat = size.width / 2 - (size.width / 2 / side).rounded(.up) * side
        while x < size.width {
            var y: CGFloat = 0
            while y < size.height {
                context.draw(tile, in: CGRect(x: x, y: y, width: side + 0.5, height: side + 0.5))
                y += side
            }
            x += side
        }
    }

    var body: some View {
        // Le décor se construit sur le fil du rendu, un instant après le choix : on relit son sol de temps en temps.
        TimelineView(.periodic(from: .now, by: 0.7)) { _ in
            Canvas { context, size in
                let floor = FloorSample.shared.current
                let all = Path(CGRect(origin: .zero, size: size))
                context.fill(all, with: .color(Color(uiColor: floor.color)))
                let side: CGFloat = CGFloat(floor.tile) * model.pointsPerMeter
                if let image = floor.image { DeckFloor.tile(image, in: context, size: size, side: side) }
                // La lumière de la pièce teinte le sol ; la moitié relevée lui fait de l'ombre près de la pliure.
                let light = model.stage.light.mood
                let level: Float = min(1, max(0.08, light.brightness * 0.85))
                let rgb: SIMD3<Float> = light.rgb * level
                context.blendMode = .multiply
                context.fill(all, with: .color(Color(red: Double(min(1, rgb.x)), green: Double(min(1, rgb.y)), blue: Double(min(1, rgb.z)))))
                context.blendMode = .normal
                context.fill(all, with: .linearGradient(Gradient(colors: [.black.opacity(0.4), .black.opacity(0)]),
                                                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.2)))
                if let glow = floor.glow {
                    context.blendMode = .plusLighter
                    DeckFloor.tile(glow, in: context, size: size, side: side)
                    context.blendMode = .normal
                }
            }
        }
    }
}

/// La moitié de l'iPhone Duo posée sur le bureau. Elle est dans le plan du sol de la pièce : le quadrillage s'y prolonge
/// donc tel quel, à l'échelle 1, sans perspective à calculer. Ce qui est dans le plan de l'écran ne bouge pas avec la tête.
struct DeckView: View {
    @Bindable var model: AppModel
    /// Faux après quelques secondes sans toucher : les commandes s'estompent pour ne pas marquer l'écran.
    var awake = true
    var onTouch: () -> Void = {}

    var body: some View {
        ZStack {
            Canvas { context, size in
                let cm = model.pointsPerMeter / 100
                guard cm > 4, model.decorID == Catalog.grid.id else { return }
                var thin = Path(), bold = Path()
                // Les lignes qui s'éloignent de la pliure, comptées depuis le milieu
                var i = 0
                while CGFloat(i) * cm <= size.width / 2 {
                    for x in Set([size.width / 2 + CGFloat(i) * cm, size.width / 2 - CGFloat(i) * cm]) {
                        if i % 5 == 0 { bold.move(to: CGPoint(x: x, y: 0)); bold.addLine(to: CGPoint(x: x, y: size.height)) }
                        else { thin.move(to: CGPoint(x: x, y: 0)); thin.addLine(to: CGPoint(x: x, y: size.height)) }
                    }
                    i += 1
                }
                // Les lignes parallèles à la pliure, comptées depuis elle
                var j = 0
                while CGFloat(j) * cm <= size.height {
                    let y = CGFloat(j) * cm
                    if j % 5 == 0 { bold.move(to: CGPoint(x: 0, y: y)); bold.addLine(to: CGPoint(x: size.width, y: y)) }
                    else { thin.move(to: CGPoint(x: 0, y: y)); thin.addLine(to: CGPoint(x: size.width, y: y)) }
                    j += 1
                }
                context.stroke(thin, with: .color(Ink.line.opacity(0.55)), lineWidth: max(1, cm * 0.03))
                context.stroke(bold, with: .color(Ink.glow), lineWidth: max(1.5, cm * 0.10))
            }
            .background(Ink.night)
            .accessibilityHidden(true)

            if model.decorID != Catalog.grid.id {
                DeckFloor(model: model)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 14) {
                StatusPill(model: model)
                HStack(spacing: 14) {
                    RoundButton(symbol: model.trackingEnabled ? "eye.fill" : "eye.slash", label: T("Suivi de la tête", "Head tracking"),
                                active: model.trackingEnabled) {
                        model.trackingEnabled.toggle()
                    }
                    RoundButton(symbol: "scope", label: T("Recentrer", "Recenter")) {
                        _ = model.recenter()
                    }
                    RoundButton(symbol: "square.grid.2x2.fill", label: T("La pièce", "The room")) {
                        model.panel = .decor
                    }
                }
            }
            .padding(.top, 40)
            .frame(maxHeight: .infinity, alignment: .center)
            .opacity(model.panel == nil ? (awake ? 1 : 0.18) : 0)

            if model.panel != nil {
                // Le panneau de réglages tient sur la moitié posée : la fenêtre reste entièrement visible.
                ControlPanel(model: model)
                    .background(Ink.panel)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.panel)
        .animation(.easeInOut(duration: 0.6), value: awake)
        .simultaneousGesture(TapGesture().onEnded { onTouch() })
    }
}

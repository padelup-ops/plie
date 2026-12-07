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
        Binding(get: { model.panel != nil && model.posture != .stand && model.posture != .cover && !model.arranger.active },
                // En deux moitiés, le panneau est sur le pupitre : la feuille qui se ferme ne doit pas l'emporter.
                set: { if !$0, !model.arranger.active, model.posture != .stand { model.panel = nil } })
    }

    var body: some View {
        GeometryReader { geo in
            let posture = Posture.from(hinge: model.hingeAngle, size: geo.size, duo: model.isDuo, mode: model.foldMode)
            ZStack {
                VStack(spacing: 0) {
                    // La fenêtre : tout l'écran, ou la moitié relevée de l'iPhone Duo.
                    Stage(model: model, pace: model.frameRate)
                        .overlay { PeekSurface(model: model) { touch() } }
                        .overlay(alignment: .top) {
                            // Ce que l'assistant entend et répond, en haut de la vitre : le personnage reste dégagé.
                            if model.onboardingDone, posture != .cover {
                                AssistantCaption(desk: model.assistant)
                                    .padding(.top, max(16, geo.safeAreaInsets.top + 8))
                                    .padding(.horizontal, 18)
                            }
                        }
                    if posture == .stand {
                        // La moitié posée sur le bureau : l'autre pan de la vitre. La pièce s'y prolonge, vue du même œil.
                        DeckView(model: model, awake: controlsShown && !model.filming) { touch() }
                            .frame(height: geo.size.height / 2)
                    }
                }
                .overlay { WindowDressing(frame: CGFloat(model.frameWidth / 1000) * model.pointsPerMeter, shadow: posture == .stand ? 0 : 0.24) }
                if model.arranger.active {
                    ArrangeBar(arranger: model.arranger)
                        .padding(.top, max(14, geo.safeAreaInsets.top + 6))
                        .padding(.horizontal, 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if posture == .single || posture == .book, model.onboardingDone, controlsShown, !model.filming {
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
                if posture == .cover {
                    // iPhone Duo fermé : l'effet se joue sur l'écran intérieur.
                    CoverPage()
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
        .onChange(of: lastTouch) { _, _ in model.touched() }
        .task(id: lastTouch) {
            controlsShown = true
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { controlsShown = false }
        }
        .sheet(isPresented: sheetShown) {
            ControlPanel(model: model)
                .presentationDetents([.height(330), .medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationBackground(Ink.panel)
                .presentationCornerRadius(16)
        }

        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

extension RootView {
    private func touch() { lastTouch = Date() }
}

/// Ce qui habille la vitre : les bords un peu assombris, comme l'embrasure d'une fenêtre, et un cadre noir réglable
/// qui cache ce que le bord de l'écran coupe. Sur l'iPhone Duo plié, il fait le tour des deux moitiés d'un seul trait.
struct WindowDressing: View {
    /// La largeur du cadre, en points.
    let frame: CGFloat
    /// L'ombre des bords. Sur l'iPhone Duo plié il n'y en a pas : le sol de la scène est l'écran lui-même et ce qui se
    /// dresse dans le pli en sort, une embrasure sombre renverrait tout derrière la vitre.
    var shadow: Double = 0.24

    var body: some View {
        GeometryReader { geo in
            let reach = min(geo.size.width, geo.size.height) * 0.14
            let shade = [Color.black.opacity(shadow), Color.black.opacity(0)]
            ZStack {
                LinearGradient(colors: shade, startPoint: .top, endPoint: .bottom)
                    .frame(height: reach).frame(maxHeight: .infinity, alignment: .top)
                LinearGradient(colors: shade, startPoint: .bottom, endPoint: .top)
                    .frame(height: reach).frame(maxHeight: .infinity, alignment: .bottom)
                LinearGradient(colors: shade, startPoint: .leading, endPoint: .trailing)
                    .frame(width: reach).frame(maxWidth: .infinity, alignment: .leading)
                LinearGradient(colors: shade, startPoint: .trailing, endPoint: .leading)
                    .frame(width: reach).frame(maxWidth: .infinity, alignment: .trailing)
                if frame > 0.5 {
                    Rectangle().strokeBorder(Color.black, lineWidth: frame)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Les gestes sur la pièce. Suivi coupé, on glisse le doigt pour jeter un œil sur les côtés. Quand on déplace un objet
/// (`Arranger`), on glisse pour le déplacer, on pince pour sa taille, on tourne deux doigts pour le faire pivoter.
struct PeekSurface: View {
    let model: AppModel
    /// Peut-on y déplacer les objets ?
    var arranges = true
    /// Cette surface couvre la moitié couchée de l'iPhone Duo plié : le sol de la scène.
    var deck = false
    /// On a touché la pièce : les commandes reviennent.
    var onTouch: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { place in
                    onTouch()
                    guard geo.size.width > 0, geo.size.height > 0 else { return }
                    model.tapped(u: Float(place.x / geo.size.width), v: Float(1 - place.y / geo.size.height), deck: deck)
                }
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if abs(value.translation.width) + abs(value.translation.height) < 12 { onTouch() }
                            if model.arranger.active {
                                if arranges { model.arranger.drag(from: value.startLocation, to: value.location, in: geo.size, deck: deck) }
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
                Text(arranger.title).font(.system(.subheadline, weight: .bold))
                Text(T("Glisse, pince, tourne", "Drag, pinch, twist"))
                    .font(.caption)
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
        .font(.system(.subheadline, weight: .semibold))
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Ink.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                .font(.system(.subheadline, weight: .bold))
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
        .font(.system(.subheadline, weight: .semibold))
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Ink.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Les commandes posées sur la pièce, quand l'écran est d'un seul tenant.
struct FloatingControls: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            StatusPill(model: model)
            Spacer(minLength: 0)
            AssistantButton(desk: model.assistant)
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

/// La moitié de l'iPhone Duo posée sur le bureau : le deuxième pan de la vitre. Elle est le sol de la scène : on y voit
/// le pied de ce qui se dresse dans le pli, et son ombre. Les commandes s'y posent quand on touche l'écran, puis
/// s'effacent tout à fait.
struct DeckView: View {
    @Bindable var model: AppModel
    /// Faux après quelques secondes sans toucher : les commandes disparaissent.
    var awake = true
    var onTouch: () -> Void = {}

    var body: some View {
        ZStack {
            Stage(model: model, deck: true, pace: model.frameRate)
                .overlay { PeekSurface(model: model, deck: true, onTouch: onTouch) }
                .accessibilityHidden(true)

            HStack(spacing: 12) {
                StatusPill(model: model)
                Spacer(minLength: 0)
                AssistantButton(desk: model.assistant)
                RoundButton(symbol: model.trackingEnabled ? "eye.fill" : "eye.slash", label: T("Suivi de la tête", "Head tracking"),
                            active: model.trackingEnabled) {
                    model.trackingEnabled.toggle()
                }
                RoundButton(symbol: "scope", label: T("Calibrer", "Calibrate")) {
                    _ = model.calibrate()
                }
                RoundButton(symbol: "square.grid.2x2.fill", label: T("La pièce", "The room")) {
                    model.panel = .decor
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .opacity(model.panel == nil && awake ? 1 : 0)
            .allowsHitTesting(model.panel == nil && awake)

            if model.panel != nil {
                // Le panneau de réglages tient sur la moitié posée : la moitié relevée reste entièrement visible.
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

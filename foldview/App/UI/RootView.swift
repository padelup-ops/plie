import SwiftUI
import UIKit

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
        // Les marges de l'écran (l'encoche, en haut) se lisent ici, avant que la fenêtre ne s'étende sous elles :
        // une fois l'écran entier pris, elles se lisent à zéro.
        GeometryReader { outer in
            window(safe: outer.safeAreaInsets)
        }
    }

    private func window(safe: EdgeInsets) -> some View {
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
                                    .padding(.top, max(16, safe.top + 8))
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
                        .padding(.top, max(14, safe.top + 6))
                        .padding(.horizontal, 14)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if posture == .single || posture == .book, model.onboardingDone, controlsShown, !model.filming {
                    FloatingControls(model: model)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity)
                }
                if let ringing = model.timer.ringing, model.onboardingDone {
                    // Ça sonne : de quoi arrêter sans ouvrir le panneau.
                    RingBanner(timer: model.timer, ringing: ringing)
                        .padding(.top, max(14, safe.top + 6))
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
/// Dans la scène vide, les modèles 3D se manipulent directement, comme un hologramme : on glisse pour les faire
/// tourner (lancés, ils continuent sur leur élan), on appuie un instant puis on glisse pour les déplacer, on pince
/// pour leur taille, on tourne deux doigts pour les faire pivoter, on touche deux fois pour les remettre droits.
struct PeekSurface: View {
    let model: AppModel
    /// Peut-on y déplacer les objets ?
    var arranges = true
    /// Cette surface couvre la moitié couchée de l'iPhone Duo plié : le sol de la scène.
    var deck = false
    /// On a touché la pièce : les commandes reviennent.
    var onTouch: () -> Void = {}

    /// Ce que fait le doigt posé sur un modèle 3D de la scène vide.
    private enum Hand { case none, spin, carry }
    @State private var hand: Hand = .none
    /// Un doigt est posé. Revient à `false` tout seul, même si le système interrompt le geste.
    @GestureState private var touching = false
    /// L'appui en cours a déjà été vu.
    @State private var armed = false
    /// Le numéro de l'appui : l'attente d'un appui long ne vaut que pour le sien.
    @State private var press = 0
    /// Deux doigts sont passés par là pendant cet appui : il ne fait plus tourner l'objet.
    @State private var gripping = false
    @State private var lastTranslation: CGSize = .zero
    @State private var lastTap: Date = .distantPast

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { location in
                    onTouch()
                    // Deux touches rapprochées sur un modèle : il se remet droit.
                    let now = Date()
                    if now.timeIntervalSince(lastTap) < 0.35 {
                        lastTap = .distantPast
                        if !model.arranger.active { model.models.resetHand(at: location, in: geo.size, deck: deck) }
                    } else {
                        lastTap = now
                        // Une touche sur le personnage : on lui parle.
                        if geo.size.width > 0, geo.size.height > 0 {
                            model.tapped(u: Float(location.x / geo.size.width), v: Float(1 - location.y / geo.size.height), deck: deck)
                        }
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if abs(value.translation.width) + abs(value.translation.height) < 12 { onTouch() }
                            if model.arranger.active {
                                if arranges { model.arranger.drag(from: value.startLocation, to: value.location, in: geo.size, deck: deck) }
                                return
                            }
                            if hand == .none, !gripping, model.models.grab(at: value.startLocation, in: geo.size, deck: deck) {
                                hand = .spin
                                lastTranslation = value.translation
                            }
                            switch hand {
                            case .spin:
                                if !gripping {
                                    model.models.spin(by: CGSize(width: value.translation.width - lastTranslation.width,
                                                                 height: value.translation.height - lastTranslation.height))
                                }
                                lastTranslation = value.translation
                            case .carry:
                                model.models.carry(from: value.startLocation, to: value.location, in: geo.size, deck: deck)
                            case .none:
                                if !model.faceVisible { model.peek(value.translation) }
                            }
                        }
                        .onEnded { value in
                            model.arranger.dragEnded()
                            if hand == .spin, !gripping { model.models.fling(value.velocity) }
                            if hand != .none {
                                hand = .none
                                model.models.handEnded()
                            }
                            model.peek(nil)
                        }
                )
                // Ce geste ne déplace rien : il dit seulement quand un doigt se pose, pour reconnaître l'appui long.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .updating($touching) { _, state, _ in state = true }
                        .onChanged { value in
                            guard !armed else { return }
                            armed = true
                            // Un geste précédent a pu être interrompu sans prévenir : on repart de zéro.
                            if hand != .none {
                                hand = .none
                                model.models.handEnded()
                            }
                            gripping = false
                            press += 1
                            let mine: Int = press
                            let start: CGPoint = value.startLocation
                            let size: CGSize = geo.size
                            guard !model.arranger.active, model.models.pick(at: start, in: size, deck: deck) != nil else { return }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                // Toujours le même appui, et le doigt n'a pas bougé : l'objet est pris en main.
                                guard press == mine, hand == .none, !gripping, !model.arranger.active,
                                      model.models.grab(at: start, in: size, deck: deck) else { return }
                                hand = .carry
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                        }
                )
                .onChange(of: touching) { _, down in
                    guard !down else { return }
                    // Le doigt est levé (ou le geste interrompu) : l'attente d'un appui long tombe.
                    armed = false
                    press += 1
                    if hand == .carry {
                        hand = .none
                        model.models.handEnded()
                    }
                }
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            if model.arranger.active {
                                model.arranger.pinch(value.magnification)
                            } else if model.models.handles {
                                gripping = true
                                model.models.pinch(value.magnification, at: value.startLocation, in: geo.size, deck: deck)
                            }
                        }
                        .onEnded { _ in
                            model.arranger.pinchEnded()
                            model.models.pinchEnded()
                        }
                )
                .simultaneousGesture(
                    RotateGesture()
                        .onChanged { value in
                            if model.arranger.active {
                                model.arranger.twist(value.rotation.radians)
                            } else if model.models.handles {
                                gripping = true
                                model.models.twist(value.rotation.radians, at: value.startLocation, in: geo.size, deck: deck)
                            }
                        }
                        .onEnded { _ in
                            model.arranger.twistEnded()
                            model.models.twistEnded()
                        }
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

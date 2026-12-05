import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let posture = Posture.from(hinge: model.hingeAngle, wide: wide)
            ZStack {
                VStack(spacing: 0) {
                    // La fenêtre : tout l'écran, ou la moitié relevée de l'iPhone Duo.
                    Stage(model: model)
                        .overlay { PeekSurface(model: model) }
                    if posture == .stand {
                        // La moitié posée sur le bureau : le sol de la pièce s'y prolonge, à l'échelle.
                        DeckView(model: model)
                            .frame(height: geo.size.height / 2)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                if posture != .stand, model.onboardingDone {
                    FloatingControls(model: model)
                        .padding(.horizontal, 18)
                        .padding(.bottom, max(18, geo.safeAreaInsets.bottom + 8))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                if !model.onboardingDone {
                    OnboardingView(model: model, posture: posture)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: posture)
            .animation(.easeOut(duration: 0.25), value: model.onboardingDone)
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
        .sheet(isPresented: $model.showSettings) {
            SettingsView(model: model)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

/// Suivi coupé : on glisse le doigt sur la pièce pour jeter un œil sur les côtés.
struct PeekSurface: View {
    let model: AppModel

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if !model.faceVisible { model.peek(value.translation) }
                    }
                    .onEnded { _ in model.peek(nil) }
            )
            .accessibilityHidden(true)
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
            RoundButton(symbol: "slider.horizontal.3", label: T("Réglages", "Settings")) {
                model.showSettings = true
            }
        }
    }
}

/// La moitié de l'iPhone Duo posée sur le bureau. Elle est dans le plan du sol de la pièce : le quadrillage s'y prolonge
/// donc tel quel, à l'échelle 1, sans perspective à calculer. Ce qui est dans le plan de l'écran ne bouge pas avec la tête.
struct DeckView: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            Canvas { context, size in
                let cm = model.pointsPerMeter / 100
                guard cm > 4 else { return }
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
                    RoundButton(symbol: "slider.horizontal.3", label: T("Réglages", "Settings")) {
                        model.showSettings = true
                    }
                }
            }
            .padding(.top, 40)
            .frame(maxHeight: .infinity, alignment: .center)
        }
    }
}

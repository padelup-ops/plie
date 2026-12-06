import SwiftUI
import UIKit

// MARK: - L'écran principal

struct RootView: View {
    @State private var session = Session()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Tint.ink
                layout(size: geo.size, insets: geo.safeAreaInsets)
                if session.cameraState == .denied {
                    CameraDeniedView()
                }
                toast(bottom: geo.safeAreaInsets.bottom)
            }
            .onHinge { angle in session.hingeChanged(angle, size: geo.size) }
            .onChange(of: geo.size) { _, size in session.sizeChanged(size) }
        }
        .ignoresSafeArea()
        .outerScreen(isEnabled: $session.outerEnabled, onAvailabilityChange: { session.outerAvailable = $0 }) {
            OuterView(session: session)
        }
        .sheet(isPresented: $session.showPaywall) { PaywallView(session: session) }
        .sheet(isPresented: $session.showSettings) { SettingsView(session: session) }
        .task {
            session.start()
            await session.shop.load()
        }
        .onChange(of: scenePhase) { _, phase in
            session.setActive(phase == .active)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            session.replay.handleMemoryWarning()
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    // MARK: Les trois mises en page

    @ViewBuilder
    private func layout(size: CGSize, insets: EdgeInsets) -> some View {
        switch session.posture {
        case .single:
            singleLayout(size: size, insets: insets)
        case .tabletop:
            tabletopLayout(size: size, insets: insets)
        case .open:
            openLayout(size: size, insets: insets)
        }
    }

    /// Un seul écran (iPhone, ou Duo fermé) : le miroir différé plein écran, les commandes par-dessus.
    private func singleLayout(size: CGSize, insets: EdgeInsets) -> some View {
        let corner = cornerClearance(size: size, insets: insets)
        return ZStack {
            MirrorPane(session: session, large: true)
            VStack(spacing: 0) {
                TopBar(session: session)
                    .padding(.top, max(insets.top, 12) + 4)
                    .padding(.leading, max(insets.leading, 16, corner.leading))
                    .padding(.trailing, max(insets.trailing, 16, corner.trailing))
                Spacer(minLength: 0)
                ControlDeck(session: session, compact: true)
                    .padding(.top, 36)
                    .padding(.bottom, max(insets.bottom, 12) + 4)
                    .padding(.leading, insets.leading)
                    .padding(.trailing, insets.trailing)
                    .background(
                        LinearGradient(colors: [Tint.ink.opacity(0), Tint.ink.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    )
            }
        }
    }

    /// L'écran extérieur du Duo a son objectif dans un coin, et la zone sûre ne le couvre pas quand la barre d'état
    /// est masquée : on écarte la barre du haut de ce coin. Un iPhone à encoche garde ses marges habituelles.
    private func cornerClearance(size: CGSize, insets: EdgeInsets) -> (leading: CGFloat, trailing: CGFloat) {
        let portrait = size.height >= size.width
        guard session.hasHinge || (portrait && insets.top < 30) else { return (0, 0) }
        // Debout, l'objectif est en haut à droite ; couché, il peut se retrouver en haut à gauche.
        return portrait ? (0, 84) : (84, 84)
    }

    /// Duo à moitié plié, posé comme un petit ordinateur : la pliure passe au milieu de la hauteur.
    /// La moitié debout montre le miroir, la moitié à plat porte les commandes.
    private func tabletopLayout(size: CGSize, insets: EdgeInsets) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                MirrorPane(session: session, large: true)
                TopBar(session: session)
                    .padding(.top, max(insets.top, 12) + 4)
                    .padding(.horizontal, 16)
            }
            .frame(height: size.height / 2)
            .clipped()
            ControlDeck(session: session, compact: false)
                .padding(.top, 20)
                .padding(.bottom, max(insets.bottom, 12) + 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: size.height / 2)
                .background(Tint.ink)
        }
    }

    /// Duo ouvert : la console de la personne qui filme. Le direct d'un côté de la pliure, le différé de l'autre ;
    /// la personne filmée, elle, regarde l'écran extérieur.
    private func openLayout(size: CGSize, insets: EdgeInsets) -> some View {
        let wide = size.width > size.height
        return VStack(spacing: 0) {
            TopBar(session: session)
                .padding(.top, max(insets.top, 12) + 4)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            Group {
                if wide {
                    HStack(spacing: 4) {
                        LivePane(session: session)
                        MirrorPane(session: session, large: false)
                    }
                } else {
                    VStack(spacing: 4) {
                        LivePane(session: session)
                        MirrorPane(session: session, large: false)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            ControlDeck(session: session, compact: false)
                .padding(.top, 16)
                .padding(.bottom, max(insets.bottom, 12) + 4)
        }
    }

    // MARK: Message

    @ViewBuilder
    private func toast(bottom: CGFloat) -> some View {
        VStack {
            Spacer()
            if let text = session.toast {
                Text(text)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Tint.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Tint.panel).overlay(Capsule().strokeBorder(Tint.line, lineWidth: 1)))
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, bottom + 190)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: session.toast)
    }
}

// MARK: - Le miroir différé, avec sa grille et son compte à rebours

struct MirrorPane: View {
    let session: Session
    /// Vrai quand le miroir occupe tout un écran : le compte à rebours est dessiné en grand.
    let large: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ReplayView(replay: session.replay, mirrored: session.mirrored, fill: session.fill)
            if session.showGrid {
                GridOverlay()
            }
            if session.replay.mode == .delayed && session.replay.warmup > 0 {
                WarmupOverlay(seconds: session.replay.warmup, numberSize: large ? 120 : 72)
            }
            if session.wheelShowing {
                WheelDial(seconds: session.replay.frozenOffset,
                          progress: 1 - session.replay.scrub,
                          size: large ? 112 : 96)
                    // Dans un coin, pour ne pas cacher la personne qu'on regarde : sous la barre du haut en plein écran,
                    // à la place de l'étiquette du différé dans un panneau.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: large ? .topLeading : .topTrailing)
                    .padding(.top, large ? 76 : 10)
                    .padding(.horizontal, large ? 14 : 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if !large {
                PaneTag(text: "−\(Int(session.replay.delay)) s", highlighted: true)
            }
        }
        .clipped()
        .animation(.easeOut(duration: 0.18), value: session.wheelShowing)
    }
}

/// Le direct, pour la personne qui tient le téléphone.
private struct LivePane: View {
    let session: Session

    @ViewBuilder
    private var live: some View {
        #if DEBUG
        if DemoFeed.isOn {
            DemoLiveView()
        } else {
            LivePreview(session: session.camera.session, token: session.cameraToken)
        }
        #else
        LivePreview(session: session.camera.session, token: session.cameraToken)
        #endif
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            live
            PaneTag(text: T("DIRECT", "LIVE"), highlighted: false)
        }
        .clipped()
    }
}

private struct PaneTag: View {
    let text: String
    let highlighted: Bool

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .rounded, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(highlighted ? Tint.ink : Tint.text)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(highlighted ? Tint.lime : Tint.ink.opacity(0.7)))
            .padding(12)
    }
}

// MARK: - La barre du haut

private struct TopBar: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            badge(text: "−\(Int(session.replay.delay)) s", symbol: "clock.arrow.circlepath", color: Tint.lime)
            modeBadge
            if session.outerAvailable && session.outerEnabled {
                badge(text: T("Écran extérieur", "Outer screen"), symbol: "rectangle.on.rectangle", color: Tint.text)
            }
            Spacer(minLength: 0)
            if !session.shop.isPro {
                Button {
                    Haptic.tap()
                    session.showPaywall = true
                } label: {
                    Text("PRO")
                        .font(.system(.footnote, design: .rounded, weight: .heavy))
                        .foregroundStyle(Tint.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Capsule().fill(Tint.lime))
                }
                .buttonStyle(.plain)
            }
            Button {
                Haptic.tap()
                session.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Tint.text)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Tint.ink.opacity(0.7)).overlay(Circle().strokeBorder(Tint.line, lineWidth: 1)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Réglages", "Settings"))
        }
    }

    @ViewBuilder
    private var modeBadge: some View {
        switch session.replay.mode {
        case .delayed:
            EmptyView()
        case .loop:
            badge(text: T("RALENTI", "SLOW-MO") + " ×" + rateText(session.replay.rate), symbol: "repeat", color: Tint.lime)
        case .frozen:
            if session.wheelShowing {
                badge(text: T("MOLETTE", "TIME WHEEL"), symbol: "dial.high.fill", color: Tint.lime)
            } else {
                badge(text: "PAUSE", symbol: "pause.fill", color: Tint.red)
            }
        }
    }

    private func badge(text: String, symbol: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .font(.system(.footnote, design: .rounded, weight: .bold))
        .foregroundStyle(color)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Tint.ink.opacity(0.7)).overlay(Capsule().strokeBorder(Tint.line, lineWidth: 1)))
    }
}

/// « 1 », « 0,5 » ou « 0,25 », écrit selon la langue.
func rateText(_ rate: Double) -> String {
    let text = rate == 1 ? "1" : (rate == 0.5 ? "0.5" : "0.25")
    return Lang.french ? text.replacingOccurrences(of: ".", with: ",") : text
}

/// « −7,4 s » : à combien de secondes du présent se trouve l'image arrêtée.
func offsetText(_ seconds: Double) -> String {
    let text = String(format: "%.1f", max(0, seconds))
    return "−" + (Lang.french ? text.replacingOccurrences(of: ".", with: ",") : text) + " s"
}

// MARK: - La molette temporelle

/// Le cadran qui apparaît quand on plie le téléphone : un arc qui se remplit à mesure qu'on remonte le temps,
/// et l'instant montré, en gros. `progress` va de 0 (le présent) à 1 (le plus ancien).
struct WheelDial: View {
    let seconds: Double
    let progress: Double
    let size: CGFloat

    var body: some View {
        let clamped = min(1, max(0, progress))
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(Tint.text.opacity(0.22), style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
                .rotationEffect(.degrees(135))
            // Le passé se déroule dans le sens inverse des aiguilles : l'arc se remplit depuis la droite.
            Circle()
                .trim(from: 0.75 * (1 - clamped), to: 0.75)
                .stroke(Tint.lime, style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
                .rotationEffect(.degrees(135))
            VStack(spacing: 0) {
                Image(systemName: "backward.fill")
                    .font(.system(size: size * 0.11, weight: .bold))
                    .foregroundStyle(Tint.lime)
                Text(offsetText(seconds))
                    .font(.system(size: size * 0.2, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Tint.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, size * 0.16)
        }
        .frame(width: size, height: size)
        .padding(size * 0.1)
        .background(Circle().fill(Tint.ink.opacity(0.72)))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Molette temporelle", "Time wheel"))
        .accessibilityValue(offsetText(seconds))
    }
}

// MARK: - Compte à rebours avant la première image différée

struct WarmupOverlay: View {
    let seconds: Int
    let numberSize: CGFloat

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(spacing: numberSize / 10) {
                Text("\(seconds)")
                    .font(.system(size: numberSize, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Tint.lime)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: seconds)
                Text(T("Ton reflet arrive dans…", "Your replay starts in…"))
                    .font(.system(size: max(15, numberSize / 5), weight: .semibold, design: .rounded))
                    .foregroundStyle(Tint.text)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

// MARK: - Grille (tiers et axe vertical)

private struct GridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                for x in [w / 3, w / 2, 2 * w / 3] {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))
                }
                for y in [h / 3, 2 * h / 3] {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Tint.lime.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Caméra refusée

private struct CameraDeniedView: View {
    var body: some View {
        ZStack {
            Tint.ink
            VStack(spacing: 20) {
                Image(systemName: "video.slash.fill")
                    .font(.system(size: 56, weight: .regular))
                    .foregroundStyle(Tint.dim)
                Text(T("La caméra est coupée", "The camera is off"))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(Tint.text)
                    .multilineTextAlignment(.center)
                Text(T("Rewind Mirror te filme pour te montrer ce que tu viens de faire. Autorise la caméra dans Réglages : rien n'est enregistré ni envoyé.",
                       "Rewind Mirror films you to show what you just did. Allow the camera in Settings: nothing is recorded or uploaded."))
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(Tint.dim)
                    .multilineTextAlignment(.center)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text(T("Ouvrir Réglages", "Open Settings"))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Tint.ink)
                        .padding(.horizontal, 28)
                        .frame(height: 52)
                        .background(Capsule().fill(Tint.lime))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 420)
            .padding(32)
        }
    }
}

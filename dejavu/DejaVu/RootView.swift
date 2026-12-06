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
                if session.intro == .scenes {
                    IntroView(session: session, size: geo.size, insets: geo.safeAreaInsets)
                        .transition(.opacity)
                        .zIndex(5)
                }
            }
            // Le guide : une fenêtre sur chaque commande, une fois la caméra lancée.
            .overlayPreferenceValue(CoachSpotKey.self) { anchors in
                if case .guide(let step) = session.intro, session.cameraState == .running {
                    GeometryReader { proxy in
                        CoachOverlay(session: session, step: step, spots: anchors.mapValues { proxy[$0] }, size: proxy.size)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: session.intro)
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
            // Première ouverture : la présentation d'abord, la caméra (et sa demande d'autorisation) ensuite.
            if session.intro != .scenes { session.start() }
            await session.shop.load()
        }
        .onChange(of: scenePhase) { _, phase in
            session.phaseChanged(phase)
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
                    .coachSpot(.mirror)
            TopShade()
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
                    .coachSpot(.mirror)
                TopShade()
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
                            .coachSpot(.mirror)
                    }
                } else {
                    VStack(spacing: 4) {
                        LivePane(session: session)
                        MirrorPane(session: session, large: false)
                            .coachSpot(.mirror)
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
                    .font(.system(.subheadline, weight: .medium))
                    .foregroundStyle(Tint.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Tint.panel)
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Tint.line, lineWidth: 1))
                    )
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
                WheelReadout(seconds: session.replay.frozenOffset, progress: 1 - session.replay.scrub, large: large)
                    // Dans un coin, pour ne pas cacher la personne qu'on regarde : sous la barre du haut en plein écran,
                    // à la place de l'étiquette du différé dans un panneau.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: large ? .topLeading : .topTrailing)
                    .padding(.top, large ? 72 : 10)
                    .padding(.horizontal, large ? 16 : 10)
                    .transition(.opacity)
            } else if !large {
                PaneTag(text: "−\(Int(session.replay.delay)) s", live: false)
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
            LiveView(camera: session.camera, mirrored: session.mirrored)
        }
        #else
        LiveView(camera: session.camera, mirrored: session.mirrored)
        #endif
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            live
            PaneTag(text: T("DIRECT", "LIVE"), live: true)
        }
        .clipped()
    }
}

/// L'étiquette d'un panneau : le direct porte le voyant, le différé son retard.
private struct PaneTag: View {
    let text: String
    let live: Bool

    var body: some View {
        HStack(spacing: 6) {
            if live {
                Circle()
                    .fill(Tint.signal)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(live ? Face.label(12, weight: .bold) : Face.digits(12, weight: .semibold))
                .tracking(live ? 1.2 : 0)
        }
        .foregroundStyle(Tint.text)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.black.opacity(0.62)))
        .padding(10)
    }
}

/// Un voile sombre en haut de l'image, pour que la barre du haut reste lisible sur n'importe quel décor.
private struct TopShade: View {
    var body: some View {
        LinearGradient(colors: [Color.black.opacity(0.6), Color.black.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: 120)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}

// MARK: - La barre du haut

/// À gauche, ce que l'écran montre, écrit comme sur un moniteur : l'état et le retard. À droite, Pro et les réglages.
private struct TopBar: View {
    let session: Session

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Tint.signal)
                .frame(width: 7, height: 7)
            Text(stateLabel)
                .font(Face.label(13, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(Tint.text)
                .lineLimit(1)
            Text(timeLabel)
                .font(Face.digits(14, weight: .semibold))
                .foregroundStyle(Tint.text)
                .lineLimit(1)
            if session.outerAvailable && session.outerEnabled {
                Text(T("+ ÉCRAN EXTÉRIEUR", "+ OUTER SCREEN"))
                    .font(Face.label(12, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Tint.dim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if !session.shop.isPro {
                Button {
                    Haptic.tap()
                    session.showPaywall = true
                } label: {
                    Text("PRO")
                        .font(Face.label(13, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(Tint.signal)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Tint.signal, lineWidth: 1))
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button {
                Haptic.tap()
                session.showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Tint.text)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Réglages", "Settings"))
            .coachSpot(.settings)
        }
        .shadow(color: Color.black.opacity(0.55), radius: 3, y: 1)
    }

    private var stateLabel: String {
        switch session.replay.mode {
        case .delayed:
            return T("DIFFÉRÉ", "DELAY")
        case .loop:
            return T("RALENTI", "SLOW-MO") + " ×" + rateText(session.replay.rate)
        case .frozen:
            return session.wheelShowing ? T("MOLETTE", "REWIND") : "PAUSE"
        }
    }

    private var timeLabel: String {
        session.replay.mode == .frozen ? offsetText(session.replay.frozenOffset) : "−\(Int(session.replay.delay)) s"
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

/// Ce qui apparaît quand on plie le téléphone : l'instant montré, en chiffres de compteur, et une règle où la tête
/// de lecture recule vers la gauche à mesure qu'on remonte le temps. `progress` va de 0 (le présent) à 1 (le plus ancien).
struct WheelReadout: View {
    let seconds: Double
    let progress: Double
    let large: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 7 : 5) {
            Text(T("RETOUR EN ARRIÈRE", "REWIND"))
                .font(Face.label(large ? 12 : 11, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(Tint.signal)
            Text(offsetText(seconds))
                .font(Face.digits(large ? 32 : 24, weight: .semibold))
                .foregroundStyle(Tint.text)
                .lineLimit(1)
                .fixedSize()
            TimeTrack(progress: progress)
                .frame(width: large ? 150 : 116, height: 12)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.66)))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Molette temporelle", "Time wheel"))
        .accessibilityValue(offsetText(seconds))
    }
}

/// Une petite règle graduée : le présent à droite, la tête de lecture là où on est remonté.
private struct TimeTrack: View {
    let progress: Double

    var body: some View {
        Canvas { context, size in
            let clamped = min(1, max(0, progress))
            let head = size.width * (1 - clamped)
            let middle = size.height / 2
            for step in 0...10 {
                let x = 0.5 + (size.width - 1) * CGFloat(step) / 10
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: step % 5 == 0 ? 0 : middle - 1))
                tick.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(tick, with: .color(Tint.text.opacity(0.4)), lineWidth: 1)
            }
            var travelled = Path()
            travelled.move(to: CGPoint(x: head, y: middle))
            travelled.addLine(to: CGPoint(x: size.width, y: middle))
            context.stroke(travelled, with: .color(Tint.signal), lineWidth: 3)
            var marker = Path()
            marker.move(to: CGPoint(x: head, y: 0))
            marker.addLine(to: CGPoint(x: head, y: size.height))
            context.stroke(marker, with: .color(Tint.signal), lineWidth: 2)
        }
    }
}

// MARK: - Compte à rebours avant la première image différée

struct WarmupOverlay: View {
    let seconds: Int
    let numberSize: CGFloat

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(spacing: numberSize / 12) {
                Text(T("TON REFLET ARRIVE DANS", "YOUR REPLAY STARTS IN"))
                    .font(Face.label(max(12, numberSize / 7), weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(Tint.text)
                    .multilineTextAlignment(.center)
                Text("\(seconds)")
                    .font(Face.digits(numberSize, weight: .semibold))
                    .foregroundStyle(Tint.signal)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: seconds)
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
            .stroke(Tint.text.opacity(0.4), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Caméra refusée

private struct CameraDeniedView: View {
    var body: some View {
        ZStack {
            Tint.ink
            VStack(alignment: .leading, spacing: 16) {
                Text(T("CAMÉRA COUPÉE", "CAMERA OFF"))
                    .font(Face.label(13, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(Tint.signal)
                Text(T("Sans caméra, pas de reflet.", "No camera, no replay."))
                    .font(Face.title(30))
                    .foregroundStyle(Tint.text)
                Text(T("Rewind Mirror te filme pour te montrer ce que tu viens de faire. Autorise la caméra dans Réglages : rien n'est enregistré ni envoyé.",
                       "Rewind Mirror films you to show what you just did. Allow the camera in Settings: nothing is recorded or uploaded."))
                    .font(.system(.body))
                    .foregroundStyle(Tint.dim)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text(T("Ouvrir Réglages", "Open Settings"))
                        .font(.system(.headline))
                        .foregroundStyle(Tint.ink)
                        .padding(.horizontal, 22)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Tint.text))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(32)
        }
    }
}

import SwiftUI
import UniformTypeIdentifiers

// MARK: - L'écran principal

/// Duo-gram ne montre sa scène que sur l'iPhone Duo plié en équerre : l'objet tient debout dans le coin, à cheval
/// sur le pli. Dans toute autre posture une consigne dit quoi faire. Les commandes n'apparaissent qu'au toucher et
/// s'effacent seules : le moindre bouton posé sur l'image rappelle que c'est un écran, et l'illusion tombe.
struct RootView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @ObservedObject var show: Showcase
    @Environment(\.scenePhase) private var phase
    @Environment(\.layoutDirection) private var direction

    @State private var controls = true
    @State private var pinned = false
    @State private var sheet: Sheet?
    @State private var calibrating = false
    @State private var importing = false
    @State private var importFailed = false
    @State private var hideTask: Task<Void, Never>?
    @State private var lastDrag = CGSize.zero
    /// Le doigt tient-il le demi-cercle ? `nil` : aucun glissement en cours.
    @State private var dialing: Bool?
    @State private var dialSpot = CGPoint.zero
    @State private var sizeFrom: Float?
    /// Ce qui empêche de montrer la scène en ce moment. Tant qu'on ne sait rien, elle n'est pas montrée.
    @State private var gate = FoldGate.fold
    /// Au lancement, le système n'a pas encore dit si l'appareil a une charnière : on attend sa réponse, ou une
    /// demi-seconde, avant d'annoncer qu'il n'en a pas.
    @State private var hingeKnown = false

    init(show: Showcase) {
        self.show = show
    }

    enum Sheet: String, Identifiable {
        case settings, guide, pro
        var id: String { rawValue }
    }

    var body: some View {
        // La mise en page part de la fenêtre réelle : sa taille, ses marges et les zones que le système réserve
        // (le pli). Aucune taille d'écran n'est écrite en dur.
        GeometryReader { proxy in
            let surface = FoldSurfaceReader.surface(proxy, rightToLeft: direction == .rightToLeft)
            let plan = SpatialLayoutEngine.plan(surface: surface, state: show.foldState(for: surface))
            studio(plan)
                .onAppear {
                    show.setSurface(surface)
                    admit(plan.gate)
                }
                .onChange(of: surface) { _, new in show.setSurface(new) }
                .onChange(of: plan.gate) { _, new in admit(new) }
        }
        .ignoresSafeArea()
        .onHinge {
            show.setHinge($0)
            hingeKnown = true
        }
        .onAppear { appear() }
        .onChange(of: settings.tuning) { old, new in
            show.apply(new)
            if old.exhibit != new.exhibit, !calibrating { show.show(new.exhibit) }
        }
        .onChange(of: phase) { _, _ in run() }
        .onChange(of: shop.owned) { _, _ in keepToWhatIsOpen() }
        .sheet(item: $sheet) { which in
            switch which {
            case .settings:
                SettingsView(calibrate: {
                    sheet = nil
                    beginCalibration()
                }, pro: { sheet = .pro })
            case .guide:
                NavigationStack { GuideView(done: { sheet = nil }) }
            case .pro:
                ProView()
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: ModelLoader.types) { result in
            guard shop.owned, case .success(let url) = result else { return }
            if show.importModel(from: url) {
                if settings.tuning.exhibit == Gallery.imported {
                    show.show(Gallery.imported)
                } else {
                    settings.tuning.exhibit = Gallery.imported
                }
            } else {
                importFailed = true
            }
        }
        .alert(T("Ce fichier n'a pas pu être ouvert.", "This file could not be opened."), isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: La scène, ou la consigne

    /// La vue 3D garde la même place dans la hiérarchie quelle que soit la posture : ouvrir, plier ou fermer
    /// l'appareil la cache ou la montre, sans jamais la recréer.
    private func studio(_ plan: SpatialPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black
            StageHost(show: show)
                .placed(in: plan.stage)
            if plan.gate == .noHinge && !hingeKnown {
                Color.black
            } else if plan.gate == .noHinge || plan.gate == .closed {
                // Pas un iPhone Duo, ou l'écran extérieur : il n'y a rien d'autre à dire.
                Color.black
                GateView(gate: plan.gate)
                    .placed(in: plan.notice)
            } else if !settings.tuning.welcomed {
                // Le premier lancement, sur l'écran intérieur, plié ou non.
                Color.black
                OnboardingView { begin() }
                    .placed(in: plan.gate == .none ? plan.controls : plan.notice)
            } else if plan.gate != .none {
                Color.black
                GateView(gate: plan.gate)
                    .placed(in: plan.notice)
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(drag)
                    .simultaneousGesture(pinch)
                    .onTapGesture { toggleControls() }
                    .placed(in: plan.stage)
                if calibrating {
                    CalibrationPanel(show: show) { endCalibration() }
                        .placed(in: plan.controls)
                } else if controls {
                    // Tout ce qui se touche est sur la moitié relevée, jamais sur le pli ; la moitié à plat
                    // porte le demi-cercle, qui fait partie de la scène.
                    ControlsView(show: show, readout: show.readout, open: { sheet = $0 },
                                 importModel: { if shop.owned { importing = true } else { sheet = .pro } },
                                 touched: { scheduleHide() })
                        .placed(in: plan.controls)
                        .transition(.opacity)
                }
            }
        }
    }

    /// La posture a changé : la scène est montrée ou cachée, et la caméra suit.
    private func admit(_ new: FoldGate) {
        gate = new
        run()
    }

    /// La scène n'est dessinée, et le regard n'est suivi, que lorsqu'elle est montrée : accueil passé, appareil
    /// plié en équerre, app au premier plan. Dans tous les autres cas la caméra est éteinte.
    private func run() {
        let shown = gate == .none && settings.tuning.welcomed
        show.present(shown)
        if phase == .active, shown {
            show.start()
        } else {
            show.stop()
        }
    }

    // MARK: Gestes

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                // Un glissement parti du demi-cercle tourne l'objet avec le doigt, et la rotation automatique
                // s'arrête : l'objet reste comme on l'a mis. Ailleurs, le glissement lui donne de l'élan.
                if dialing == nil {
                    dialing = show.dialGrabs(value.startLocation)
                    dialSpot = value.startLocation
                }
                if dialing == true {
                    show.dial(from: dialSpot, to: value.location)
                    dialSpot = value.location
                    if settings.tuning.autoSpin { settings.tuning.autoSpin = false }
                    return
                }
                let dx = Float(value.translation.width - lastDrag.width)
                lastDrag = value.translation
                show.drag(dx: dx)
            }
            .onEnded { _ in
                lastDrag = .zero
                dialing = nil
            }
    }

    /// Écarter les doigts grossit l'objet.
    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                let from = sizeFrom ?? settings.tuning.cornerZoom
                sizeFrom = from
                let range = Layout.cornerZoom
                settings.tuning.cornerZoom = max(range.lowerBound, min(range.upperBound, from * Float(max(0.2, scale))))
                show.wake()
            }
            .onEnded { _ in sizeFrom = nil }
    }

    private func toggleControls() {
        show.wake()
        withAnimation(.easeInOut(duration: 0.25)) { controls.toggle() }
        if controls { scheduleHide() }
    }

    /// Les commandes s'effacent au bout de quelques secondes sans toucher.
    private func scheduleHide() {
        hideTask?.cancel()
        guard !pinned else { return }
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, sheet == nil else { return }
            withAnimation(.easeInOut(duration: 0.6)) { controls = false }
        }
    }

    // MARK: Démarrage

    private func appear() {
        #if DEBUG
        stageShot()
        #endif
        // Chaque écran a sa calibration : quand l'app change d'écran, les réglages passent à celle de cet écran.
        let store = settings
        show.adoptCalibration = { role in
            let next = MultiDisplayCalibrationEngine.switched(store.tuning, to: role)
            guard next != store.tuning else { return nil }
            store.tuning = next
            return next
        }
        _ = show.adoptCalibration?(show.fold.role)
        show.apply(settings.tuning)
        let known = Gallery.all.contains { $0.id == settings.tuning.exhibit }
        if settings.tuning.exhibit == Gallery.imported ? !Gallery.hasModel : !known { settings.tuning.exhibit = Gallery.first }
        keepToWhatIsOpen()
        if !calibrating { show.show(settings.tuning.exhibit) }
        run()
        scheduleHide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { hingeKnown = true }
    }

    /// Sans Duo-gram Pro, seuls les objets offerts sont exposés : si l'objet en cours n'en est pas un (achat
    /// remboursé, réglages d'un autre appareil), on revient au premier.
    private func keepToWhatIsOpen() {
        if !shop.allows(settings.tuning.exhibit) { settings.tuning.exhibit = Gallery.first }
    }

    /// L'accueil est passé. L'objet est exposé de nouveau : il se matérialise au moment où l'accueil se lève.
    private func begin() {
        withAnimation(.easeInOut(duration: 0.5)) { settings.tuning.welcomed = true }
        show.show(settings.tuning.exhibit)
        run()
        scheduleHide()
    }

    private func beginCalibration() {
        calibrating = true
        show.show(Gallery.grid)
    }

    private func endCalibration() {
        calibrating = false
        show.show(settings.tuning.exhibit)
        scheduleHide()
    }

    #if DEBUG
    /// Pour les captures d'écran : « -shot earth », « -shot settings », « -shot welcome » (avec « -page 2 »)…
    private func stageShot() {
        guard let route = UserDefaults.standard.string(forKey: "shot") else { return }
        // « -orient laptop » (ou book) demande au système de tourner l'interface pour que le pli soit horizontal
        // (ou vertical) ; « landscape » et « portrait » nomment l'orientation. C'est l'API publique
        // `requestGeometryUpdate` : sur un simulateur, la seule façon de tenir l'appareil dans l'autre sens.
        if let wanted = UserDefaults.standard.string(forKey: "orient") {
            let show = show
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    let mask: UIInterfaceOrientationMask
                    switch wanted {
                    case "landscape": mask = .landscape
                    case "portrait": mask = .portrait
                    default:
                        let target: FoldAxis = wanted == "laptop" ? .horizontal : .vertical
                        guard let axis = show.fold.fold?.axis, axis != target else { continue }
                        mask = scene.effectiveGeometry.interfaceOrientation.isPortrait ? .landscape : .portrait
                    }
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
                }
            }
        }
        if route == "welcome" {
            settings.tuning.welcomed = false
            return
        }
        settings.tuning.welcomed = true
        pinned = true
        controls = false
        // Une feuille ouverte avant que l'interface ait tourné (« -orient ») la retient dans l'ancien sens : elle
        // attend donc la fin de la rotation.
        let wait: TimeInterval = UserDefaults.standard.string(forKey: "orient") == nil ? 0 : 3.5
        func open(_ wanted: Sheet) {
            if wait == 0 { sheet = wanted } else { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { sheet = wanted } }
        }
        switch route {
        case "controls": controls = true
        case "settings": open(.settings)
        case "guide": open(.guide)
        case "pro": open(.pro)
        case "calib":
            calibrating = true
            show.show(Gallery.grid)
        default:
            if Gallery.all.contains(where: { $0.id == route }) { settings.tuning.exhibit = route }
        }
        // « -controls 1 » : les commandes restent affichées par-dessus l'objet exposé.
        if UserDefaults.standard.string(forKey: "controls") == "1" { controls = true }
    }
    #endif
}

// MARK: - La consigne

/// Ce qui remplace la scène tant que l'appareil n'est pas plié en équerre : le logo, et quoi faire.
private struct GateView: View {
    let gate: FoldGate

    private var title: String {
        switch gate {
        case .noHinge: return T("Duo-gram fonctionne sur iPhone Duo", "Duo-gram works on iPhone Duo")
        case .closed: return T("Ouvrez le téléphone pour utiliser l'application", "Open your phone to use the app")
        case .turn: return T("Tournez le téléphone", "Turn your phone")
        default: return T("Pliez le téléphone à angle droit", "Fold your phone at a right angle")
        }
    }

    private var text: String {
        switch gate {
        case .noHinge:
            return T("Cette app a besoin d'un écran qui se plie : l'objet tient debout dans le coin de l'écran plié, comme un hologramme.",
                     "This app needs a screen that folds: the object stands in the corner of the folded screen, like a hologram.")
        case .closed:
            return T("Puis pliez-le à angle droit et posez-le, une moitié à plat sur la table.",
                     "Then fold it at a right angle and set it down, one half flat on the table.")
        case .turn:
            return T("Le pli doit être à l'horizontale : une moitié à plat sur la table, l'autre relevée face à vous.",
                     "The fold must be horizontal: one half flat on the table, the other raised, facing you.")
        default:
            return T("Posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous.",
                     "Set it down like a tiny laptop: one half flat on the table, the other raised, facing you.")
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            LogoMark(size: 104)
            Text("Duo-gram")
                .font(.system(size: 30, weight: .bold, design: .rounded))
            Text(title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Le logo de l'app : le téléphone plié en équerre et l'hologramme qui se dresse dans son coin.
struct LogoMark: View {
    let size: CGFloat

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Les commandes

/// Sur la moitié relevée : en haut l'état du suivi ; à gauche les réglages, l'angle de la charnière, la rotation
/// automatique et le recentrage ; à droite un curseur vertical pour la taille de l'objet ; en bas les objets.
private struct ControlsView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @ObservedObject var show: Showcase
    @ObservedObject var readout: CornerReadout
    let open: (RootView.Sheet) -> Void
    let importModel: () -> Void
    let touched: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            notice
            Spacer(minLength: 0)
            HStack(alignment: .center) {
                VStack(spacing: 10) {
                    round("gearshape.fill", T("Réglages", "Settings")) { open(.settings) }
                    badge
                    round(settings.tuning.autoSpin ? "pause.fill" : "play.fill", T("Rotation automatique", "Automatic rotation"),
                          value: settings.tuning.autoSpin ? T("Activé", "On") : T("Coupé", "Off")) {
                        settings.tuning.autoSpin.toggle()
                    }
                    round("scope", T("Recentrer", "Recentre")) { show.recenter() }
                }
                Spacer()
                SizeSlider(value: $settings.tuning.cornerZoom, range: Layout.cornerZoom, touched: touched)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 0)
            objects
        }
    }

    @ViewBuilder
    private var notice: some View {
        if let status {
            Label(status.text, systemImage: status.symbol)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 8)
        }
    }

    /// Les objets à exposer, le modèle du spectateur s'il en a importé un, et l'importation. Sans Duo-gram Pro,
    /// ceux qui ne sont pas offerts portent un cadenas et ouvrent la carte d'achat.
    private var objects: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Gallery.all) { item in
                    let allowed = shop.allows(item.id)
                    chip(item.name, allowed ? item.symbol : "lock.fill", on: settings.tuning.exhibit == item.id) {
                        pick(item.id)
                    }
                    .accessibilityHint(Text(verbatim: allowed ? "" : "Duo-gram Pro"))
                }
                if Gallery.hasModel, shop.owned {
                    chip(T("Mon modèle", "My model"), "cube.fill", on: settings.tuning.exhibit == Gallery.imported) {
                        pick(Gallery.imported)
                    }
                }
                chip(T("Importer", "Import"), shop.owned ? "square.and.arrow.down" : "lock.fill", on: false) { importModel() }
            }
            .padding(.horizontal, 14)
        }
        .padding(.bottom, 10)
    }

    private func pick(_ id: String) {
        if shop.allows(id) {
            settings.tuning.exhibit = id
        } else {
            open(.pro)
        }
    }

    private var status: (text: String, symbol: String)? {
        switch show.mode {
        case .face, .camera:
            return show.seen ? (T("Votre regard est suivi", "Following your eyes"), "eye.fill")
                : (T("Placez votre visage face à l'écran", "Bring your face in front of the screen"), "eye.slash.fill")
        case .tilt:
            return (T("Sans caméra : inclinez l'appareil", "No camera: tilt the device"), "iphone.gen3.radiowaves.left.and.right")
        case .simulated:
            return (T("Visage simulé", "Simulated face"), "theatermasks.fill")
        case .none:
            return settings.tuning.tracking ? nil : (T("Suivi du visage coupé", "Face tracking off"), "eye.slash.fill")
        }
    }

    /// L'angle lu sur la charnière, précédé d'un point : vert quand le regard est suivi, orange quand la caméra
    /// cherche un visage, gris quand le suivi ne passe pas par la caméra.
    private var badge: some View {
        HStack(spacing: 6) {
            Circle().fill(lamp).frame(width: 8, height: 8)
            if let degrees = readout.degrees {
                Text("\(degrees)°")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Angle de la charnière", "Hinge angle"))
        .accessibilityValue(readout.degrees.map { "\($0)°" } ?? "")
    }

    private var lamp: Color {
        switch show.mode {
        case .face, .camera: return show.seen ? Color(hex: 0x4CD964) : Color(hex: 0xFF9F0A)
        case .simulated: return Color(hex: 0x4CD964)
        default: return Color.white.opacity(0.35)
        }
    }

    private func round(_ symbol: String, _ label: String, value: String? = nil, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            touched()
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value ?? "")
    }

    private func chip(_ title: String, _ symbol: String, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            touched()
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? Color.black : Color.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(on ? AnyShapeStyle(Color.white) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Un curseur vertical : en haut plus grand, en bas plus petit. La course est logarithmique, pour que doubler la
/// taille demande le même geste d'où que l'on parte.
private struct SizeSlider: View {
    @Binding var value: Float
    let range: ClosedRange<Float>
    let touched: () -> Void

    private static let size = CGSize(width: 44, height: 210)
    private static let inset: CGFloat = 30

    /// La place du repère le long de la course : 0 en bas, 1 en haut.
    static func fraction(of value: Float, in range: ClosedRange<Float>) -> CGFloat {
        let v = max(range.lowerBound, min(range.upperBound, value))
        return CGFloat(log(v / range.lowerBound) / log(range.upperBound / range.lowerBound))
    }

    static func value(at fraction: CGFloat, in range: ClosedRange<Float>) -> Float {
        let f = Float(max(0, min(1, fraction)))
        return range.lowerBound * pow(range.upperBound / range.lowerBound, f)
    }

    var body: some View {
        let track = SizeSlider.size.height - 2 * SizeSlider.inset
        let at = SizeSlider.fraction(of: value, in: range)
        ZStack {
            Capsule().fill(.ultraThinMaterial)
            VStack {
                Image(systemName: "arrowtriangle.up.fill")
                Spacer()
                Image(systemName: "arrowtriangle.down.fill")
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.7))
            .padding(.vertical, 10)
            // Des graduations fines, et le repère de la taille en cours.
            VStack(spacing: 0) {
                ForEach(0..<9, id: \.self) { index in
                    Rectangle().fill(Color.white.opacity(0.28)).frame(width: 12, height: 1)
                    if index < 8 { Spacer(minLength: 0) }
                }
            }
            .frame(height: track)
            Capsule()
                .fill(Color.white)
                .frame(width: 26, height: 5)
                .offset(y: track / 2 - at * track)
        }
        .frame(width: SizeSlider.size.width, height: SizeSlider.size.height)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    value = SizeSlider.value(at: 1 - (drag.location.y - SizeSlider.inset) / track, in: range)
                    touched()
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Taille de l'objet", "Object size"))
        .accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = direction == .increment ? 0.1 : -0.1
            value = SizeSlider.value(at: SizeSlider.fraction(of: value, in: range) + step, in: range)
        }
    }
}

// MARK: - L'accueil

/// Le premier lancement. Un petit projecteur s'allume et le logo se matérialise comme un hologramme ; puis trois
/// écrans disent comment s'y prendre, chacun avec son image projetée de la même façon. La caméra n'est demandée
/// qu'après, une fois dit à quoi elle sert.
private struct OnboardingView: View {
    let done: () -> Void
    @State private var page = OnboardingView.firstPage

    private struct Step {
        /// Le symbole projeté ; rien : le logo.
        let symbol: String?
        let title: String
        let text: String
        var note: String?
    }

    #if DEBUG
    /// Pour les captures d'écran : « -page 2 » ouvre l'accueil à cet écran.
    private static var firstPage: Int { max(0, min(3, UserDefaults.standard.integer(forKey: "page"))) }
    #else
    private static let firstPage = 0
    #endif

    private var steps: [Step] {
        [
            Step(symbol: nil, title: "Duo-gram",
                 text: T("L'objet tient debout dans le coin de votre écran plié, comme un hologramme.",
                         "The object stands in the corner of your folded screen, like a hologram.")),
            Step(symbol: "laptopcomputer", title: T("Pliez le téléphone à angle droit", "Fold your phone at a right angle"),
                 text: T("Posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous.",
                         "Set it down like a tiny laptop: one half flat on the table, the other raised, facing you.")),
            Step(symbol: "eye.fill", title: T("La caméra avant suit votre regard", "The front camera follows your eyes"),
                 text: T("L'image se redessine à chaque instant pour l'endroit exact d'où vous regardez. Bougez la tête : vous faites le tour de l'objet.",
                         "The picture is redrawn at every instant for the exact spot you are looking from. Move your head: you look around the object."),
                 note: T("Les images de la caméra sont analysées sur l'appareil, jamais enregistrées ni envoyées.",
                         "Camera images are analysed on the device, never recorded and never sent.")),
            Step(symbol: "sparkles", title: T("Le secret : fermez un œil", "The secret: close one eye"),
                 text: T("Avec un seul œil, le cerveau n'a plus aucun moyen de savoir que l'écran est plat.",
                         "With one eye only, your brain has no way left to tell the screen is flat.")),
        ]
    }

    var body: some View {
        let all = steps
        let index = max(0, min(all.count - 1, page))
        let step = all[index]
        let last = index == all.count - 1
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            // Chaque écran a son hologramme, qui se matérialise quand on y arrive.
            HoloStage(side: step.symbol == nil ? 112 : 92) { picture(step) }
                .id(index)
            Text(step.title)
                .font(.system(size: step.symbol == nil ? 34 : 22, weight: .bold, design: .rounded))
                .foregroundStyle(Holo.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(step.text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
            if let note = step.note {
                Label(note, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Holo.blue)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                ForEach(0..<all.count, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? Holo.blue : Color.white.opacity(0.25))
                        .frame(width: i == index ? 20 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            Button {
                if last {
                    done()
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) { page = index + 1 }
                }
            } label: {
                Text(last ? T("Commencer", "Start") : T("Continuer", "Continue"))
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Holo.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func picture(_ step: Step) -> some View {
        if let symbol = step.symbol {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .padding(10)
                .foregroundStyle(Holo.ink)
        } else {
            LogoMark(size: 112)
        }
    }
}

/// Les couleurs des hologrammes de l'interface.
enum Holo {
    static let blue = Color(hex: 0x58C8FF)
    static let violet = Color(hex: 0xA878FF)
    /// Du bleu au violet, comme le trait du logo.
    static let ink = LinearGradient(colors: [blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// De 0 à 1 pendant que `t` va de `from` à `to`.
    static func ramp(_ t: Double, _ from: Double, _ to: Double) -> Double {
        guard to > from else { return t >= to ? 1 : 0 }
        return max(0, min(1, (t - from) / (to - from)))
    }
}

/// Un hologramme d'interface : un petit projecteur s'allume, son faisceau monte, et ce qu'il montre se dessine de
/// bas en haut sous une barre de lumière, strié de lignes qui défilent. L'image tremble tant qu'elle n'est pas
/// stable, puis flotte doucement. Tout est fonction du temps écoulé depuis l'apparition de la vue.
private struct HoloStage<Content: View>: View {
    let side: CGFloat
    private let content: () -> Content
    @State private var start = Date()

    init(side: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.side = side
        self.content = content
    }

    var body: some View {
        TimelineView(.animation) { context in
            drawn(at: context.date.timeIntervalSince(start))
        }
        .frame(width: side * 1.6, height: side * 1.42)
        .accessibilityHidden(true)
    }

    private func drawn(at t: Double) -> some View {
        let lit: Double = Holo.ramp(t, 0, 0.35)
        let reveal: Double = Holo.ramp(t, 0.3, 1.4)
        let settled: Double = Holo.ramp(t, 1.4, 2.0)
        let shake: Double = (1 - settled) * (0.5 + 0.5 * sin(t * 47))
        let pulse: Double = 0.85 + 0.15 * sin(t * 2.2)
        let drawing: Bool = reveal > 0 && reveal < 1
        let lift: CGFloat = side * 0.2
        let float: CGFloat = CGFloat(settled * 3 * sin(t * 1.6))
        let jitter: CGFloat = CGFloat((1 - settled) * 2.5 * sin(t * 131))
        let shown: CGFloat = side * CGFloat(reveal)
        let lines: Double = 0.9 - 0.45 * settled
        return ZStack(alignment: .bottom) {
            // Le faisceau, du projecteur vers le haut.
            Beam()
                .fill(LinearGradient(colors: [Holo.blue.opacity(0.42), Holo.blue.opacity(0)], startPoint: .bottom, endPoint: .top))
                .frame(width: side * 1.6, height: side * 1.3)
                .opacity(lit * pulse)
            // Ce qu'il montre : dessiné de bas en haut, strié.
            content()
                .frame(width: side, height: side)
                .overlay(ScanLines(time: t).opacity(lines).blendMode(.destinationOut))
                .compositingGroup()
                .mask(alignment: .bottom) { Rectangle().frame(height: shown) }
                .opacity(1 - 0.45 * shake)
                .shadow(color: Holo.blue.opacity(0.65 * reveal), radius: 14)
                .offset(x: jitter, y: float - lift)
            // La barre de lumière qui le dessine.
            Capsule()
                .fill(Color(hex: 0xC8F0FF))
                .frame(width: side * 1.2, height: 3)
                .shadow(color: Holo.blue, radius: 8)
                .offset(y: -lift - shown)
                .opacity(drawing ? 1 : 0)
            // Le projecteur.
            Ellipse()
                .stroke(Holo.blue, lineWidth: 2.5)
                .frame(width: side * 0.66, height: side * 0.14)
                .shadow(color: Holo.blue, radius: 6)
                .opacity(lit)
        }
    }
}

/// Le faisceau d'un projecteur : étroit en bas, large en haut.
private struct Beam: SwiftUI.Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - rect.width * 0.16, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.16, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// Des lignes d'hologramme qui montent avec le temps. Posées sur une image, elles y creusent des rayures.
private struct ScanLines: View {
    /// Le temps, en secondes.
    let time: Double

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 5
            var y = size.height + step - CGFloat((time * 14).truncatingRemainder(dividingBy: 5))
            while y > -step {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.5)), with: .color(Color.black.opacity(0.55)))
                y -= step
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Les réglages

private struct SettingsView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @Environment(\.dismiss) private var dismiss
    let calibrate: () -> Void
    let pro: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        pro()
                    } label: {
                        HStack {
                            Label("Duo-gram Pro", systemImage: shop.owned ? "checkmark.seal.fill" : "sparkles")
                            Spacer()
                            Text(shop.owned ? T("Activé", "On") : T("Tous les objets", "Every object"))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Toggle(T("Rotation automatique", "Automatic rotation"), isOn: $settings.tuning.autoSpin)
                    Toggle(T("Sons", "Sounds"), isOn: $settings.tuning.sound)
                }
                Section {
                    Toggle(T("Suivi du visage", "Face tracking"), isOn: $settings.tuning.tracking)
                    Picker(T("Œil suivi", "Tracked eye"), selection: $settings.tuning.eye) {
                        Text(T("Gauche", "Left")).tag(1)
                        Text(T("Les deux", "Both")).tag(0)
                        Text(T("Droit", "Right")).tag(2)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(T("Suivi coupé, la caméra est éteinte et la vue reste au point de vue par défaut. Si vous fermez un œil, choisissez ici celui qui reste ouvert.",
                           "With tracking off, the camera is off and the view stays at the default viewpoint. If you close one eye, pick the one that stays open."))
                }
                Section {
                    Picker(T("Écran toujours allumé", "Keep the screen on"), selection: $settings.tuning.awake) {
                        Text(T("Pendant la charge", "While charging")).tag(0)
                        Text(T("Toujours", "Always")).tag(1)
                        Text(T("Jamais", "Never")).tag(2)
                    }
                    Button(T("Régler le pli et la taille réelle", "Adjust the fold and the true size")) { calibrate() }
                    NavigationLink(T("Guide d'installation", "Setup guide")) { GuideView(done: nil) }
                }
                Section(T("Confidentialité", "Privacy")) {
                    Text(T("Duo-gram utilise la caméra avant pour savoir où sont vos yeux. Les images sont analysées sur l'appareil, à l'instant, puis oubliées : rien n'est enregistré, rien n'est envoyé, et l'app ne se connecte à aucun serveur.",
                           "Duo-gram uses the front camera to know where your eyes are. Images are analysed on the device, on the spot, then forgotten: nothing is recorded, nothing is sent, and the app connects to no server."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(T("Réglages", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("OK", "Done")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Le guide

private struct GuideView: View {
    let done: (() -> Void)?

    private var steps: [(String, String, String)] {
        [
            ("laptopcomputer", T("iPhone Duo : pliez-le à angle droit", "iPhone Duo: fold it at a right angle"),
             T("Posé comme un petit ordinateur portable, une moitié à plat sur la table. L'objet tient alors debout dans le coin, à cheval sur le pli.",
               "Set down like a tiny laptop, one half flat on the table. The object then stands in the corner, across the fold.")),
            ("dial.low.fill", T("iPhone Duo : tournez et grossissez l'objet", "iPhone Duo: turn and resize the object"),
             T("Sur la moitié posée, glissez le doigt le long du demi-cercle pour le tourner. Écartez deux doigts, ou montez le curseur, pour le grossir.",
               "On the flat half, slide a finger along the half-circle to turn it. Spread two fingers, or raise the slider, to make it bigger.")),
            ("eye.fill", T("Fermez un œil", "Close one eye"),
             T("C'est ce qui rend l'illusion totale. Dans les réglages, choisissez l'œil qui reste ouvert.",
               "This is what makes the illusion complete. In the settings, pick the eye that stays open.")),
            ("lightbulb.fill", T("Baissez la lumière", "Dim the lights"),
             T("Dans la pénombre, luminosité à fond, les bords de l'écran disparaissent.",
               "In a dim room, with brightness all the way up, the edges of the screen vanish.")),
            ("arrow.left.and.right", T("Bougez doucement", "Move slowly"),
             T("De côté, de haut en bas, plus près, plus loin. Une seule personne à la fois : l'image n'est juste que pour l'œil suivi.",
               "Sideways, up and down, closer, further. One person at a time: the picture is only right for the tracked eye.")),
        ]
    }

    var body: some View {
        List {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: step.0)
                        .font(.title3)
                        .frame(width: 30)
                        .foregroundStyle(Color(hex: 0x9FB2FF))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.1).font(.headline)
                        Text(step.2).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(T("Guide d'installation", "Setup guide"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let done {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("OK", "Done")) { done() }
                }
            }
        }
    }
}

// MARK: - Le réglage du pli

/// Un panneau en bas de l'écran, la grille de réglage à la place de l'objet. Trois vérifications : les rails restent
/// droits en passant le pli (angle), le mât est vertical (hauteur du regard), la barre mesure 5 cm (taille réelle).
private struct CalibrationPanel: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    let done: () -> Void

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                if show.fold.role != .single {
                    // Chaque écran a ses propres corrections : on dit lequel est en train d'être réglé.
                    Text(show.displayLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if show.corner {
                    trim(T("Angle du pli", "Fold angle"), $settings.tuning.hingeTrim, -20...20,
                         T("Les deux rails jaunes doivent rester droits en passant le pli.", "The two yellow rails must stay straight across the fold."))
                    trim(T("Hauteur du regard", "Eye height"), $settings.tuning.tiltTrim, -25...25,
                         T("Le mât jaune doit paraître bien vertical.", "The yellow pole must look perfectly upright."))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Rectangle()
                        .fill(Color(hex: 0xFFD27A))
                        .frame(width: CGFloat(0.05 * show.pointsPerMeter), height: 3)
                    trim(T("Taille réelle", "True size"), $settings.tuning.scale, 0.85...1.15,
                         T("La barre ci-dessus doit mesurer exactement 5 cm.", "The bar above must measure exactly 5 cm."))
                }
                Menu {
                    Toggle(T("Inverser gauche-droite", "Flip left-right"), isOn: $settings.tuning.flipX)
                    Toggle(T("Inverser haut-bas", "Flip up-down"), isOn: $settings.tuning.flipY)
                    Toggle(T("Échanger les deux axes", "Swap the two axes"), isOn: $settings.tuning.swapAxes)
                    // La place de la caméra vient du système ou d'un relevé sur ce modèle ; les deux réglages à la
                    // main ne sont proposés que si l'on ne sait rien, ou si le spectateur a repris la main.
                    let folded = show.corner || show.fold.posture == .laptop || show.fold.posture == .book
                    if folded, show.lens.basis != .manual || !settings.tuning.cameraAuto {
                        Toggle(T("Place de la caméra automatique", "Automatic camera position"), isOn: $settings.tuning.cameraAuto)
                    }
                    if show.lens.basis == .manual {
                        if show.corner || show.fold.posture == .laptop {
                            Toggle(T("Caméra sur la moitié relevée", "Camera on the raised half"), isOn: $settings.tuning.cameraOnWall)
                        }
                        if show.fold.posture == .book {
                            Toggle(T("Caméra sur l'autre moitié", "Camera on the other half"), isOn: $settings.tuning.cameraAcross)
                        }
                    }
                } label: {
                    Label(T("La vue part du mauvais côté ?", "Does the view move the wrong way?"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.footnote)
                }
                HStack {
                    Button(T("Remettre à zéro", "Reset")) {
                        settings.tuning.hingeTrim = 0
                        settings.tuning.tiltTrim = 0
                        settings.tuning.scale = 1
                        settings.tuning.flipX = false
                        settings.tuning.flipY = false
                        settings.tuning.swapAxes = false
                        settings.tuning.cameraOnWall = false
                        settings.tuning.cameraAcross = false
                        settings.tuning.cameraAuto = true
                    }
                    Spacer()
                    Button(T("Terminé", "Done")) { done() }
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(10)
            .frame(maxWidth: 480)
        }
        .tint(Color(hex: 0x7AD7FF))
    }

    private func trim(_ title: String, _ value: Binding<Float>, _ range: ClosedRange<Float>, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Slider(value: value, in: range)
            }
            Text(hint).font(.caption).foregroundStyle(.secondary)
        }
    }
}

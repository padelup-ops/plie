import SwiftUI
import UniformTypeIdentifiers

// MARK: - L'écran principal

/// La vitrine en plein écran. Les commandes n'apparaissent qu'au toucher et s'effacent seules : le moindre bouton
/// posé sur l'image rappelle que c'est un écran, et l'illusion tombe.
struct RootView: View {
    @EnvironmentObject private var settings: Settings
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
    @State private var pinchFrom: Float?
    /// Le doigt tient-il le demi-cercle du coin ? `nil` : aucun glissement en cours.
    @State private var dialing: Bool?
    @State private var dialSpot = CGPoint.zero
    @State private var sizeFrom: Float?
    /// Pour les captures : le panneau du studio imposé (montré ou caché), et une disposition du système à l'essai.
    @State private var forcedPanel: Bool?
    @State private var systemArrangement = 0

    init(show: Showcase) {
        self.show = show
    }

    enum Sheet: String, Identifiable {
        case settings, guide, spatial
        var id: String { rawValue }
    }

    /// Le spectateur veut-il le panneau de commandes à côté de la scène ? Il n'est proposé que sur l'écran
    /// intérieur d'un appareil pliable : c'est la mise en page qui en décide.
    private var wantsPanel: Bool {
        guard settings.tuning.welcomed else { return false }
        return forcedPanel ?? settings.tuning.studioPanel
    }

    var body: some View {
        // La mise en page part de la fenêtre réelle : sa taille, ses marges et les zones que le système réserve
        // (le pli). Aucune taille d'écran n'est écrite en dur.
        GeometryReader { proxy in
            let surface = FoldSurfaceReader.surface(proxy, rightToLeft: direction == .rightToLeft)
            let plan = SpatialLayoutEngine.plan(surface: surface, state: show.foldState(for: surface),
                                                wantsPanel: wantsPanel, side: settings.tuning.bookSide, dial: show.wantsDots)
            studio(plan, surface: surface)
                .onAppear { show.setSurface(surface) }
                .onChange(of: surface) { _, new in show.setSurface(new) }
        }
        .ignoresSafeArea()
        .onHinge { show.setHinge($0) }
        .onAppear { appear() }
        .onChange(of: settings.tuning) { old, new in
            show.apply(new)
            if old.exhibit != new.exhibit, !calibrating { show.show(new.exhibit) }
        }
        .onChange(of: phase) { _, new in
            if new == .active {
                if settings.tuning.welcomed { show.start() }
            } else {
                show.stop()
            }
        }
        .sheet(item: $sheet) { which in
            switch which {
            case .settings:
                SettingsView(show: show, calibrate: {
                    sheet = nil
                    beginCalibration()
                })
            case .guide:
                NavigationStack { GuideView(done: { sheet = nil }) }
            case .spatial:
                NavigationStack {
                    SpatialPanel(show: show, calibrate: {
                        sheet = nil
                        beginCalibration()
                    })
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(T("OK", "Done")) { sheet = nil }
                        }
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: ModelLoader.types) { result in
            guard case .success(let url) = result else { return }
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

    // MARK: Le studio

    /// La scène, le panneau de commandes s'il y en a un, et ce qui passe par-dessus la scène. La vue 3D garde la
    /// même place dans la hiérarchie quelle que soit la disposition : ouvrir, plier ou fermer l'appareil la
    /// déplace et la redimensionne, sans jamais la recréer.
    private func studio(_ plan: SpatialPlan, surface: FoldSurface) -> some View {
        // Ce qui s'écrit par-dessus la scène reste hors des marges du système.
        let clear = plan.stage.intersection(CGRect(origin: .zero, size: surface.size).inset(by: surface.safeArea))
        return ZStack(alignment: .topLeading) {
            Color.black
            StudioContainer(plan: plan, system: systemArrangement) {
                StageHost(show: show)
            } panel: {
                sidePanel
            }
            if show.showsDiagnostics {
                DiagnosticsOverlay(diagnostics: show.diagnostics, mode: show.renderMode, device: { show.deviceLines })
                    .placed(in: clear)
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(drag)
                .simultaneousGesture(pinch)
                .onTapGesture { toggleControls() }
                .placed(in: plan.stage)
            if !settings.tuning.welcomed {
                Color.black.opacity(0.78)
                WelcomeView { begin() }
                    .placed(in: plan.controls)
            } else if calibrating {
                if plan.kind == .overlay {
                    CalibrationPanel(show: show) { endCalibration() }
                        .placed(in: plan.controls)
                }
            } else if controls {
                // L'état du suivi se lit en haut de la scène ; ce qui se touche va là où la mise en page le
                // permet, jamais sur le pli. Avec le panneau du studio à côté, il n'y a rien d'autre à toucher ici.
                ControlsView(show: show, part: .notices, studio: nil,
                             open: { sheet = $0 }, importModel: { importing = true }, touched: { scheduleHide() })
                    .allowsHitTesting(false)
                    .placed(in: clear)
                    .transition(.opacity)
                if plan.kind == .overlay {
                    ControlsView(show: show, part: .actions, studio: plan.panelAvailable ? { showPanel() } : nil,
                                 open: { sheet = $0 }, importModel: { importing = true }, touched: { scheduleHide() })
                        .placed(in: plan.controls)
                        .transition(.opacity)
                    if show.dotted {
                        // Le coin à points : l'angle de la charnière, la rotation et la taille de l'objet, sur
                        // la moitié relevée. Le demi-cercle, lui, fait partie de la scène.
                        CornerControls(show: show, readout: show.readout, touched: { scheduleHide() })
                            .placed(in: plan.controls)
                            .transition(.opacity)
                    }
                }
            }
        }
    }

    /// Le contenu du panneau à côté de la scène : les commandes du studio, ou le réglage du pli pendant qu'on le fait.
    @ViewBuilder
    private var sidePanel: some View {
        if calibrating {
            CalibrationPanel(show: show) { endCalibration() }
        } else {
            StudioPanel(show: show, open: { sheet = $0 }, importModel: { importing = true },
                        calibrate: { beginCalibration() }, hide: { hidePanel() })
        }
    }

    private func showPanel() {
        forcedPanel = nil
        settings.tuning.studioPanel = true
    }

    private func hidePanel() {
        forcedPanel = nil
        settings.tuning.studioPanel = false
        controls = true
        scheduleHide()
    }

    // MARK: Gestes

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                // Dans le coin à points, un glissement parti du demi-cercle tourne l'objet avec le doigt, et la
                // rotation automatique s'arrête : l'objet reste comme on l'a mis.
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
                let dx = Float(value.translation.width - lastDrag.width), dy = Float(value.translation.height - lastDrag.height)
                lastDrag = value.translation
                show.drag(dx: dx, dy: dy)
            }
            .onEnded { _ in
                lastDrag = .zero
                dialing = nil
            }
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                if show.dotted, !show.filming {
                    // Dans le coin à points, écarter les doigts grossit l'objet.
                    let from = sizeFrom ?? settings.tuning.cornerZoom
                    sizeFrom = from
                    let range = Layout.cornerZoom
                    settings.tuning.cornerZoom = max(range.lowerBound, min(range.upperBound, from * Float(max(0.2, scale))))
                    show.wake()
                    return
                }
                let from = pinchFrom ?? show.viewpoint.distance
                pinchFrom = from
                show.zoom(to: from / Float(max(0.2, scale)))
            }
            .onEnded { _ in
                pinchFrom = nil
                sizeFrom = nil
            }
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
            guard !Task.isCancelled, sheet == nil, !show.filming else { return }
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
        if settings.tuning.exhibit == Gallery.imported, !Gallery.hasModel { settings.tuning.exhibit = "planet" }
        if !calibrating { show.show(settings.tuning.exhibit) }
        if settings.tuning.welcomed { show.start() }
        scheduleHide()
    }

    private func begin() {
        withAnimation { settings.tuning.welcomed = true }
        show.start()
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
    /// Pour les captures d'écran : « -shot planet », « -shot settings »…
    private func stageShot() {
        guard let route = UserDefaults.standard.string(forKey: "shot") else { return }
        if route == "welcome" {
            settings.tuning.welcomed = false
            return
        }
        settings.tuning.welcomed = true
        pinned = true
        controls = false
        // « -studio 1 » montre le panneau du studio à côté de la scène, « -arrange 1 » (ou 2) essaie la
        // disposition côte à côte (ou superposée) du système à la place de celle de l'app.
        forcedPanel = UserDefaults.standard.string(forKey: "studio") == "1"
        systemArrangement = UserDefaults.standard.string(forKey: "arrange").flatMap { Int($0) } ?? 0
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
        switch route {
        case "controls": controls = true
        case "settings": sheet = .settings
        case "guide": sheet = .guide
        case "spatial": sheet = .spatial
        case "calib":
            calibrating = true
            show.show(Gallery.grid)
        case "film":
            controls = true
            show.filming = true
        default:
            if Gallery.all.contains(where: { $0.id == route }) { settings.tuning.exhibit = route }
        }
        // « -controls 1 » : les commandes restent affichées par-dessus l'objet exposé.
        if UserDefaults.standard.string(forKey: "controls") == "1" { controls = true }
    }
    #endif
}

// MARK: - Les commandes du coin à points

/// Sur la moitié relevée de l'écran plié : à gauche l'angle de la charnière, l'état du suivi et la rotation
/// automatique ; à droite un curseur vertical pour la taille de l'objet.
private struct CornerControls: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    @ObservedObject var readout: CornerReadout
    let touched: () -> Void

    var body: some View {
        // Le haut est laissé à l'état du suivi, le bas aux objets et aux actions.
        VStack(spacing: 0) {
            Spacer(minLength: 46)
            HStack(alignment: .center) {
                VStack(spacing: 10) {
                    badge
                    Button {
                        settings.tuning.autoSpin.toggle()
                        touched()
                    } label: {
                        Image(systemName: settings.tuning.autoSpin ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(T("Rotation automatique", "Automatic rotation"))
                    .accessibilityValue(settings.tuning.autoSpin ? T("Activé", "On") : T("Coupé", "Off"))
                }
                Spacer()
                SizeSlider(value: $settings.tuning.cornerZoom, range: Layout.cornerZoom, touched: touched)
            }
            .padding(.horizontal, 14)
            Spacer(minLength: 136)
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

// MARK: - Les commandes

private struct ControlsView: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    enum Part {
        /// L'état du suivi, en haut de la scène.
        case notices
        /// Ce qui se touche : les objets à exposer et les actions, en bas de la zone libre.
        case actions
    }

    let part: Part
    /// Montre le panneau du studio, quand l'écran s'y prête.
    let studio: (() -> Void)?
    let open: (RootView.Sheet) -> Void
    let importModel: () -> Void
    let touched: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            switch part {
            case .notices:
                notices
                Spacer()
            case .actions:
                Spacer()
                actions
            }
        }
    }

    @ViewBuilder
    private var notices: some View {
        if let status {
            Label(status.text, systemImage: status.symbol)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 8)
        }
        if let note = show.modeNote {
            Label(note, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 14)
        }
    }

    @ViewBuilder
    private var actions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Gallery.all) { item in
                    chip(item.name, item.symbol, on: settings.tuning.exhibit == item.id) {
                        settings.tuning.exhibit = item.id
                    }
                }
                if Gallery.hasModel {
                    chip(T("Mon modèle", "My model"), "cube.fill", on: settings.tuning.exhibit == Gallery.imported) {
                        settings.tuning.exhibit = Gallery.imported
                    }
                }
                chip(T("Importer", "Import"), "square.and.arrow.down", on: false) { importModel() }
            }
            .padding(.horizontal, 14)
        }
        HStack(spacing: 10) {
            action(T("Recentrer", "Recentre"), "scope") { show.recenter() }
            action(show.filming ? T("Suivre mon regard", "Follow my eyes") : T("Tournage", "Filming"),
                   show.filming ? "eye.fill" : "video.fill") { show.filming.toggle() }
            action(T("Relief", "Depth"), "cube.transparent") { open(.spatial) }
            action(T("Réglages", "Settings"), "slider.horizontal.3") { open(.settings) }
            if let studio {
                action(T("Studio", "Studio"), "rectangle.split.2x1") { studio() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private var status: (text: String, symbol: String)? {
        guard let base = baseStatus else { return nil }
        // En rendu en deux images, le mode est rappelé : sans l'accessoire qui va avec, l'image paraît double.
        guard show.renderMode.isStereo else { return base }
        return (text: base.text + " · " + show.renderMode.name, symbol: base.symbol)
    }

    private var baseStatus: (text: String, symbol: String)? {
        if show.filming {
            let cm = Int((show.viewpoint.distance * 100).rounded())
            let rise = Int((show.viewpoint.rise * 180 / .pi).rounded())
            let turn = Int((show.viewpoint.turn * 180 / .pi).rounded())
            return (TF("Objectif à %@ cm · %@° de haut · %@° de côté", "Lens at %@ cm · %@° up · %@° sideways", "\(cm)", "\(rise)", "\(turn)"), "video.fill")
        }
        switch show.mode {
        case .face, .camera:
            if !settings.tuning.dynamic { return (T("Perspective fixe", "Fixed perspective"), "eye.slash.fill") }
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

    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            touched()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3).frame(height: 26)
                Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Le panneau du studio

/// « Foldable Spatial Studio » : sur l'écran intérieur d'un appareil pliable, toutes les commandes tiennent à côté
/// de la scène au lieu de la recouvrir. Le panneau se cache d'un toucher pour rendre toute la place à la scène.
private struct StudioPanel: View {
    @ObservedObject var show: Showcase
    let open: (RootView.Sheet) -> Void
    let importModel: () -> Void
    let calibrate: () -> Void
    let hide: () -> Void

    var body: some View {
        NavigationStack {
            SpatialPanel(show: show, calibrate: calibrate,
                         studio: StudioActions(importModel: importModel, guide: { open(.guide) }))
                .toolbar {
                    // Le titre entier, même dans un panneau étroit : il rétrécit au lieu d'être coupé.
                    ToolbarItem(placement: .principal) {
                        Text("Foldable Spatial Studio")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button { hide() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                            .accessibilityLabel(T("Scène en plein écran", "Full-screen scene"))
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { open(.settings) } label: { Image(systemName: "slider.horizontal.3") }
                            .accessibilityLabel(T("Réglages", "Settings"))
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(6)
    }
}

// MARK: - L'accueil

private struct WelcomeView: View {
    let start: () -> Void

    var body: some View {
        // Sur une demi-fenêtre (appareil à moitié plié) ou sur un petit écran, le texte défile au lieu d'être
        // coupé ; le bouton, lui, reste toujours visible sous le texte.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 18) {
                Spacer()
                text
                Spacer()
                button
            }
            VStack(alignment: .leading, spacing: 12) {
                ScrollView { text.frame(maxWidth: .infinity, alignment: .leading) }
                button
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Le nom et la signature de la marque, tels quels dans toutes les langues.
            VStack(alignment: .leading, spacing: 4) {
                Text("Veyra")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text("See beyond the screen.")
                    .font(.title3.weight(.semibold))
            }
            Text(T("Votre écran devient une vitrine en relief.", "Your screen becomes a showcase with real depth."))
                .font(.title3)
                .foregroundStyle(.white.opacity(0.8))
            row("eye.fill", T("La caméra avant suit votre regard", "The front camera follows your eyes"),
                T("L'image se redessine à chaque instant pour l'endroit exact d'où vous regardez. Bougez la tête : vous faites le tour de l'objet.",
                  "The picture is redrawn at every instant for the exact spot you are looking from. Move your head: you look around the object."))
            row("lock.fill", T("Rien ne quitte votre appareil", "Nothing leaves your device"),
                T("Les images de la caméra sont analysées sur l'appareil, jamais enregistrées ni envoyées.",
                  "Camera images are analysed on the device, never recorded and never sent."))
            row("sparkles", T("Le secret : fermez un œil", "The secret: close one eye"),
                T("Avec un seul œil, le cerveau n'a plus aucun moyen de savoir que l'écran est plat.",
                  "With one eye only, your brain has no way left to tell the screen is flat."))
        }
    }

    private var button: some View {
        Button(action: start) {
            Text(T("Commencer", "Start"))
                .font(.headline)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func row(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .frame(width: 34)
                .foregroundStyle(Color(hex: 0x7AD7FF))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

// MARK: - Les réglages

private struct SettingsView: View {
    @EnvironmentObject private var settings: Settings
    @Environment(\.dismiss) private var dismiss
    let show: Showcase
    let calibrate: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink(T("Relief et suivi", "Depth and tracking")) {
                        SpatialPanel(show: show, calibrate: calibrate)
                    }
                } footer: {
                    Text(T("Suivi du visage, mode de rendu (perspective dynamique, côte à côte, anaglyphe), profondeur, calibration et diagnostic.",
                           "Face tracking, rendering mode (dynamic perspective, side by side, anaglyph), depth, calibration and diagnostics."))
                }
                Section {
                    slider(T("Sensibilité", "Sensitivity"), $settings.tuning.sensitivity, 0.5...1.5, "\(Int((settings.tuning.sensitivity * 100).rounded())) %")
                    slider(T("Lissage", "Smoothing"), $settings.tuning.smoothing, 0...1, "\(Int((settings.tuning.smoothing * 100).rounded())) %")
                    Picker(T("Œil suivi", "Tracked eye"), selection: $settings.tuning.eye) {
                        Text(T("Gauche", "Left")).tag(1)
                        Text(T("Les deux", "Both")).tag(0)
                        Text(T("Droit", "Right")).tag(2)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(T("Effet de relief", "Depth effect"))
                } footer: {
                    Text(T("À 100 %, la perspective est exactement celle d'un vrai objet. Si vous fermez un œil, choisissez ici celui qui reste ouvert.",
                           "At 100%, the perspective is exactly that of a real object. If you close one eye, pick the one that stays open."))
                }
                Section(T("La pièce", "The room")) {
                    slider(T("Profondeur", "Depth"), $settings.tuning.roomDepth, 0.15...0.30, "\(Int((settings.tuning.roomDepth * 100).rounded())) cm")
                    slider(T("Cadre noir", "Black frame"), $settings.tuning.frame, 0...0.008, String(format: "%.1f mm", settings.tuning.frame * 1000))
                    Toggle(T("Rotation automatique", "Automatic rotation"), isOn: $settings.tuning.autoSpin)
                    if show.device.hinge.present {
                        // Sur un appareil pliable : ce qui entoure l'objet quand l'écran est plié en équerre.
                        Picker(T("Décor de l'écran plié", "Folded-screen backdrop"), selection: $settings.tuning.cornerDecor) {
                            Text(T("Points", "Dots")).tag(0)
                            Text(T("Pièce", "Room")).tag(1)
                        }
                    }
                }
                Section {
                    Toggle(T("Sons", "Sounds"), isOn: $settings.tuning.sound)
                    Picker(T("Écran toujours allumé", "Keep the screen on"), selection: $settings.tuning.awake) {
                        Text(T("Pendant la charge", "While charging")).tag(0)
                        Text(T("Toujours", "Always")).tag(1)
                        Text(T("Jamais", "Never")).tag(2)
                    }
                    Button(T("Régler le pli et la taille réelle", "Adjust the fold and the true size")) { calibrate() }
                    NavigationLink(T("Guide d'installation", "Setup guide")) { GuideView(done: nil) }
                }
                Section(T("Confidentialité", "Privacy")) {
                    Text(T("Veyra utilise la caméra avant pour savoir où sont vos yeux. Les images sont analysées sur l'appareil, à l'instant, puis oubliées : rien n'est enregistré, rien n'est envoyé, et l'app ne se connecte à aucun serveur.",
                           "Veyra uses the front camera to know where your eyes are. Images are analysed on the device, on the spot, then forgotten: nothing is recorded, nothing is sent, and the app connects to no server."))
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

    private func slider(_ title: String, _ value: Binding<Float>, _ range: ClosedRange<Float>, _ shown: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(shown).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: value, in: range)
        }
    }
}

// MARK: - Le guide

private struct GuideView: View {
    let done: (() -> Void)?

    private var steps: [(String, String, String)] {
        [
            ("iphone.gen3", T("Posez l'appareil", "Put the device down"),
             T("Sur un support, incliné de 60 à 75°, à 50–70 cm de vous. Il ne doit plus bouger : c'est vous qui bougez.",
               "On a stand, tilted 60 to 75°, 50–70 cm away from you. It must not move any more: you are the one who moves.")),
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
            ("video.fill", T("Pour filmer", "To film it"),
             T("Passez en mode Tournage : le point de vue ne suit plus personne. Placez l'objectif à l'endroit indiqué en haut de l'écran, et glissez le doigt pour le déplacer.",
               "Switch to Filming mode: the viewpoint no longer follows anyone. Put the lens at the spot shown at the top of the screen, and drag to move it.")),
        ]
    }

    var body: some View {
        List {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: step.0)
                        .font(.title3)
                        .frame(width: 30)
                        .foregroundStyle(Color(hex: 0x7AD7FF))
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

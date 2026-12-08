import SwiftUI
import UniformTypeIdentifiers

// MARK: - L'écran principal

/// La vitrine en plein écran. Les commandes n'apparaissent qu'au toucher et s'effacent seules : le moindre bouton
/// posé sur l'image rappelle que c'est un écran, et l'illusion tombe.
struct RootView: View {
    @EnvironmentObject private var settings: Settings
    @StateObject private var show = Showcase()
    @Environment(\.scenePhase) private var phase

    @State private var controls = true
    @State private var pinned = false
    @State private var sheet: Sheet?
    @State private var calibrating = false
    @State private var importing = false
    @State private var importFailed = false
    @State private var hideTask: Task<Void, Never>?
    @State private var lastDrag = CGSize.zero
    @State private var pinchFrom: Float?

    enum Sheet: String, Identifiable {
        case settings, guide, spatial
        var id: String { rawValue }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            StageHost(show: show).ignoresSafeArea()
            if show.showsDiagnostics {
                DiagnosticsOverlay(diagnostics: show.diagnostics, mode: show.renderMode)
            }
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .gesture(drag)
                .simultaneousGesture(pinch)
                .onTapGesture { toggleControls() }
            if !settings.tuning.welcomed {
                WelcomeView { begin() }
            } else if calibrating {
                CalibrationPanel(show: show) { endCalibration() }
            } else if controls {
                ControlsView(show: show, open: { sheet = $0 }, importModel: { importing = true }, touched: { scheduleHide() })
                    .transition(.opacity)
            }
        }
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

    // MARK: Gestes

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                let dx = Float(value.translation.width - lastDrag.width), dy = Float(value.translation.height - lastDrag.height)
                lastDrag = value.translation
                show.drag(dx: dx, dy: dy)
            }
            .onEnded { _ in lastDrag = .zero }
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                let from = pinchFrom ?? show.viewpoint.distance
                pinchFrom = from
                show.zoom(to: from / Float(max(0.2, scale)))
            }
            .onEnded { _ in pinchFrom = nil }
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
    }
    #endif
}

// MARK: - Les commandes

private struct ControlsView: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    let open: (RootView.Sheet) -> Void
    let importModel: () -> Void
    let touched: () -> Void

    var body: some View {
        VStack(spacing: 10) {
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
            Spacer()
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
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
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

// MARK: - L'accueil

private struct WelcomeView: View {
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text("Holofold")
                .font(.system(size: 40, weight: .bold, design: .rounded))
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
            Spacer()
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
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.78).ignoresSafeArea())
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
                    Text(T("Holofold utilise la caméra avant pour savoir où sont vos yeux. Les images sont analysées sur l'appareil, à l'instant, puis oubliées : rien n'est enregistré, rien n'est envoyé, et l'app ne se connecte à aucun serveur.",
                           "Holofold uses the front camera to know where your eyes are. Images are analysed on the device, on the spot, then forgotten: nothing is recorded, nothing is sent, and the app connects to no server."))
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
                    if show.corner {
                        Toggle(T("Caméra sur la moitié relevée", "Camera on the raised half"), isOn: $settings.tuning.cameraOnWall)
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

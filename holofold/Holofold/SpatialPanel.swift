import SwiftUI
import simd

// MARK: - Le panneau « Relief et suivi »

/// Un réglage à curseur, avec sa valeur lisible à droite.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let shown: String

    init(_ title: String, _ value: Binding<Float>, _ range: ClosedRange<Float>, _ shown: String) {
        self.title = title
        _value = value
        self.range = range
        self.shown = shown
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(shown).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: $value, in: range)
        }
    }
}

/// Ce que le panneau du studio ajoute aux réglages du relief : ce qui, ailleurs, se fait depuis les commandes
/// posées sur la scène.
struct StudioActions {
    let importModel: () -> Void
    let guide: () -> Void
}

/// Tous les réglages du relief : le suivi, le mode de rendu, la profondeur, la calibration, et ce que l'appareil
/// sait faire. Les valeurs en direct (yeux, cadence) sont relevées cinq fois par seconde, pas à chaque image.
/// Avec `studio`, c'est le panneau du studio, à côté de la scène : il commence par le choix de l'objet.
struct SpatialPanel: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    @ObservedObject var diagnostics: TrackingDiagnostics
    let calibrate: () -> Void
    let studio: StudioActions?

    @State private var capabilities = DeviceCapabilities()

    init(show: Showcase, calibrate: @escaping () -> Void, studio: StudioActions? = nil) {
        self.show = show
        diagnostics = show.diagnostics
        self.calibrate = calibrate
        self.studio = studio
    }

    var body: some View {
        Form {
            if let studio { sceneSection(studio) }
            trackingSection
            modeSection
            depthSection
            calibrationSection
            diagnosticSection
            deviceSection
        }
        .navigationTitle(studio == nil ? T("Relief et suivi", "Depth and tracking") : "Foldable Spatial Studio")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            diagnostics.retain()
            capabilities = show.capabilities()
        }
        .onDisappear { diagnostics.release() }
        // L'appareil a été ouvert, plié ou fermé : ce qu'il sait faire est redemandé au système.
        .onChange(of: show.fold) { _, _ in capabilities = show.capabilities() }
    }

    private func percent(_ v: Float) -> String { "\(Int((v * 100).rounded())) %" }

    // MARK: La scène (panneau du studio)

    private func sceneSection(_ studio: StudioActions) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Gallery.all) { item in
                        exhibit(item.name, item.symbol, id: item.id)
                    }
                    if Gallery.hasModel {
                        exhibit(T("Mon modèle", "My model"), "cube.fill", id: Gallery.imported)
                    }
                }
            }
            Button { studio.importModel() } label: {
                Label(T("Importer un modèle", "Import a model"), systemImage: "square.and.arrow.down")
            }
            Button { show.recenter() } label: {
                Label(T("Recentrer", "Recentre"), systemImage: "scope")
            }
            Toggle(T("Tournage (point de vue fixe)", "Filming (fixed viewpoint)"), isOn: $show.filming)
            Toggle(T("Sons", "Sounds"), isOn: $settings.tuning.sound)
            Toggle(T("Rotation automatique", "Automatic rotation"), isOn: $settings.tuning.autoSpin)
            if show.fold.posture == .book {
                Picker(T("Côté de la scène", "Side of the scene"), selection: $settings.tuning.bookSide) {
                    Text(T("Automatique", "Automatic")).tag(0)
                    Text(T("Gauche", "Left")).tag(1)
                    Text(T("Droite", "Right")).tag(2)
                }
            }
            Button { studio.guide() } label: {
                Label(T("Guide d'installation", "Setup guide"), systemImage: "questionmark.circle")
            }
        } header: {
            Text(T("Scène", "Scene"))
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if !show.displayLine.isEmpty { Text(show.displayLine) }
                // Ouvert à moitié sans être tourné, l'appareil a son pli vertical : la scène tient d'un côté. Le coin
                // holographique demande un pli horizontal, et rien ne le dit ailleurs que dans le guide.
                if show.fold.posture == .book {
                    Text(T("Pour que l'objet tienne dans le coin, à cheval sur le pli : tournez l'appareil d'un quart de tour et posez une moitié à plat.",
                           "To make the object stand in the corner, across the fold: turn the device a quarter turn and lay one half flat."))
                } else if show.fold.holographic {
                    // Pli horizontal, à un angle où le coin est possible : c'est ce panneau qui occupe la moitié posée.
                    Text(T("Masquez ce panneau pour que l'objet tienne dans le coin, à cheval sur le pli.",
                           "Hide this panel to make the object stand in the corner, across the fold."))
                }
            }
        }
    }

    private func exhibit(_ title: String, _ symbol: String, id: String) -> some View {
        let on = settings.tuning.exhibit == id
        return Button {
            settings.tuning.exhibit = id
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? Color.black : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(on ? Color.white : Color.secondary.opacity(0.22), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Le suivi

    private var trackingSection: some View {
        Section {
            Toggle(T("Suivi du visage", "Face tracking"), isOn: $settings.tuning.tracking)
            Toggle(T("Perspective dynamique", "Dynamic perspective"), isOn: $settings.tuning.dynamic)
            TrackingStatusRow(tracking: diagnostics.snapshot.tracking)
            EyeRows(snapshot: diagnostics.snapshot)
        } header: {
            Text(T("Suivi", "Tracking"))
        } footer: {
            Text(T("Suivi coupé, la caméra est éteinte et la vue reste au point de vue par défaut. Perspective coupée, la tête est suivie mais l'image ne la suit plus. Les positions sont données par rapport au centre de l'écran : vers la droite, vers le haut, et la distance.",
                   "With tracking off, the camera is off and the view stays at the default viewpoint. With perspective off, the head is tracked but the picture no longer follows it. Positions are given from the centre of the screen: rightwards, upwards, and the distance."))
        }
    }

    // MARK: Le mode de rendu

    private var requested: RenderMode { RenderMode(rawValue: settings.tuning.mode) ?? .dynamic }

    private var modeSection: some View {
        Section {
            Picker(T("Mode de rendu", "Rendering mode"), selection: $settings.tuning.mode) {
                ForEach(RenderMode.allCases) { mode in
                    Text(mode.name).tag(mode.rawValue)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if let note = show.modeNote {
                Label(note, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            modeOptions
        } header: {
            Text(T("Mode de rendu", "Rendering mode"))
        } footer: {
            Text(requested.needs)
        }
    }

    @ViewBuilder
    private var modeOptions: some View {
        switch requested {
        case .dynamic:
            EmptyView()
        case .sideBySide:
            Picker(T("Format", "Format"), selection: $settings.tuning.sbsFormat) {
                Text(T("Visionneuse, vision libre", "Viewer, free viewing")).tag(0)
                Text(T("Téléviseur 3D", "3D television")).tag(1)
            }
            if settings.tuning.sbsFormat == 0 {
                LabeledSlider(T("Écart entre les deux images", "Spacing between the two pictures"), $settings.tuning.sbsSeparation, -0.02...0.02,
                              String(format: "%+.1f mm", settings.tuning.sbsSeparation * 1000))
            }
            Toggle(T("Vision croisée (échanger les images)", "Cross-eyed viewing (swap the pictures)"), isOn: $settings.tuning.swapEyes)
        case .anaglyph:
            Picker(T("Teintes", "Tints"), selection: $settings.tuning.anaglyph) {
                Text(T("Couleurs", "Colour")).tag(0)
                Text(T("Gris", "Grey")).tag(1)
            }
            .pickerStyle(.segmented)
            Toggle(T("Lunettes à l'envers (échanger les images)", "Glasses reversed (swap the pictures)"), isOn: $settings.tuning.swapEyes)
        case .lenticular:
            LabeledSlider(T("Lentilles par pouce", "Lenses per inch"), $settings.tuning.lensLPI, 20...200,
                          String(format: "%.0f", settings.tuning.lensLPI))
            LabeledSlider(T("Distance des lentilles à l'écran", "Lens-to-screen distance"), $settings.tuning.lensGap, 0.0001...0.003,
                          String(format: "%.2f mm", settings.tuning.lensGap * 1000))
            LabeledSlider(T("Décalage de pose", "Placement offset"), $settings.tuning.lensPhase, -0.5...0.5,
                          String(format: "%+.2f", settings.tuning.lensPhase))
            Toggle(T("Échanger les images", "Swap the pictures"), isOn: $settings.tuning.swapEyes)
        }
    }

    // MARK: La profondeur

    private var convergenceText: String {
        let cm = String(format: "%.1f", abs(settings.tuning.convergence) * 100)
        if settings.tuning.convergence > 0.0005 { return TF("avancé de %@ cm", "%@ cm forward", cm) }
        if settings.tuning.convergence < -0.0005 { return TF("reculé de %@ cm", "%@ cm back", cm) }
        return T("place d'origine", "original place")
    }

    private var depthSection: some View {
        Section {
            LabeledSlider(T("Intensité de la profondeur", "Depth intensity"), $settings.tuning.depthIntensity,
                          DepthControls.Range.depthIntensity, percent(settings.tuning.depthIntensity))
            LabeledSlider(T("Séparation stéréo", "Stereo separation"), $settings.tuning.interocular,
                          DepthControls.Range.interocularScale, percent(settings.tuning.interocular))
            LabeledSlider(T("Convergence", "Convergence"), $settings.tuning.convergence,
                          DepthControls.Range.convergenceShift, convergenceText)
            LabeledSlider(T("Disparité maximale", "Maximum disparity"), $settings.tuning.maxParallax,
                          DepthControls.Range.maxParallax, String(format: "%.1f°", settings.tuning.maxParallax))
            LabeledSlider(T("Distance de vue par défaut", "Default viewing distance"), $settings.tuning.viewDistance,
                          DepthControls.Range.virtualCameraDistance, "\(Int((settings.tuning.viewDistance * 100).rounded())) cm")
            LabeledSlider(T("Lissage du suivi", "Tracking smoothing"), $settings.tuning.smoothing,
                          DepthControls.Range.trackingSmoothing, percent(settings.tuning.smoothing))
            LabeledSlider(T("Sensibilité de la perspective", "Perspective sensitivity"), $settings.tuning.sensitivity,
                          DepthControls.Range.perspectiveSensitivity, percent(settings.tuning.sensitivity))
            if let frame = diagnostics.snapshot.frame, show.renderMode.isStereo {
                Text(TF("Caméras écartées de %@ de l'écart des yeux · disparité de %@° à %@°",
                        "Cameras %@ of the eye spacing apart · disparity from %@° to %@°",
                        percent(frame.baselineScale), String(format: "%+.1f", frame.parallax.lowerBound),
                        String(format: "%+.1f", frame.parallax.upperBound)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(T("Profondeur", "Depth"))
        } footer: {
            Text(T("L'intensité étire ou écrase réellement la scène en profondeur. La séparation règle l'écart des deux caméras par rapport à celui de vos yeux. La convergence avance l'objet devant l'écran ou le recule derrière. Si la disparité dépasse le maximum, les caméras sont rapprochées d'elles-mêmes.",
                   "Intensity really stretches or flattens the scene in depth. Separation sets the spacing of the two cameras relative to your eyes. Convergence brings the object in front of the screen or pushes it behind. If the disparity exceeds the maximum, the cameras are brought closer automatically."))
        }
    }

    // MARK: La calibration

    private var calibrationSection: some View {
        Section {
            LabeledSlider(T("Écart de vos yeux", "Your eye spacing"), $settings.tuning.ipd, 0.05...0.075,
                          String(format: "%.1f mm", settings.tuning.ipd * 1000))
            Toggle(T("Position absolue de la caméra", "Absolute camera position"), isOn: $settings.tuning.anchored)
            Button(T("Recentrer : je suis bien en face", "Recentre: I am right in front")) { show.recenter() }
            Button(T("Régler le pli et la taille réelle", "Adjust the fold and the true size")) { calibrate() }
            Button(T("Réinitialiser la calibration", "Reset calibration"), role: .destructive) { resetCalibration() }
            if show.fold.role != .single {
                // Chaque écran a ses corrections : régler l'un ne touche pas à l'autre.
                Text(TF("Écran en cours de réglage : %@. La taille réelle, le pli et les axes se règlent écran par écran.",
                        "Display being adjusted: %@. True size, fold and axes are set display by display.", show.fold.role.name))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(T("Calibration", "Calibration"))
        } footer: {
            Text(T("Par défaut, la position de votre tête au premier regard, ou au dernier « Recentrer », est prise pour « bien en face ». En position absolue, l'app se fie à l'emplacement supposé de l'objectif (au milieu du bord du haut), qui n'est pas vérifié pour chaque modèle.",
                   "By default, the position of your head at first glance, or at the last “Recentre”, is taken as “right in front”. In absolute position, the app trusts the assumed place of the lens (middle of the top edge), which is not verified for every model."))
        }
    }

    private func resetCalibration() {
        settings.tuning.hingeTrim = 0
        settings.tuning.tiltTrim = 0
        settings.tuning.scale = 1
        settings.tuning.flipX = false
        settings.tuning.flipY = false
        settings.tuning.swapAxes = false
        settings.tuning.cameraOnWall = false
        settings.tuning.cameraAcross = false
        settings.tuning.cameraAuto = true
        settings.tuning.ipd = 0.063
        settings.tuning.anchored = false
        show.recenter()
    }

    // MARK: Le diagnostic

    private func scriptName(_ script: SimulatedFaceProvider.Script) -> String {
        switch script {
        case .still: return T("Immobile", "Still")
        case .sway: return T("De gauche à droite", "Left to right")
        case .nod: return T("De haut en bas", "Up and down")
        case .approach: return T("Plus près, plus loin", "Closer, further")
        case .roll: return T("Tête penchée", "Head tilted")
        case .orbit: return T("Tout à la fois", "All at once")
        case .dropout: return T("Visage perdu puis retrouvé", "Face lost then found")
        }
    }

    private var diagnosticSection: some View {
        let p = diagnostics.snapshot.performance
        let t = diagnostics.snapshot.tracking
        return Section {
            Toggle(T("Diagnostic sur la scène", "Diagnostics over the scene"), isOn: $settings.tuning.diagnostics)
            Picker(T("Visage simulé", "Simulated face"), selection: $settings.tuning.simulation) {
                Text(T("Aucun", "None")).tag("")
                ForEach(SimulatedFaceProvider.Script.allCases, id: \.rawValue) { script in
                    Text(scriptName(script)).tag(script.rawValue)
                }
            }
            LabeledContent(T("Images par seconde", "Frames per second"), value: String(format: "%.0f / %d", p.fps, p.target))
            LabeledContent(T("Temps par image", "Time per frame"), value: String(format: "%.1f ms (max %.1f)", p.frameTime, p.worst))
            LabeledContent(T("Carte graphique", "Graphics processor"),
                           value: p.gpuTime.map { String(format: "%.1f ms", $0) } ?? T("non mesuré dans ce mode", "not measured in this mode"))
            LabeledContent(T("Images en retard", "Late frames"), value: "\(p.dropped) / \(p.frames)")
            LabeledContent(T("Processeur · mémoire", "Processor · memory"), value: String(format: "%.0f %% · %.0f Mo", p.cpuLoad, p.memory))
            LabeledContent(T("Mesures du visage", "Face measurements"), value: String(format: "%.0f /s · %.0f ms", t.rate, t.latency * 1000))
        } header: {
            Text(T("Diagnostic", "Diagnostics"))
        } footer: {
            Text(T("Ces valeurs sont mesurées sur cet appareil, à l'instant. Le visage simulé remplace la caméra : il sert à juger le rendu sans bouger.",
                   "These values are measured on this device, right now. The simulated face replaces the camera: use it to judge the rendering without moving."))
        }
    }

    // MARK: L'appareil

    private var deviceSection: some View {
        Section(T("Ce que cet appareil sait faire", "What this device can do")) {
            ForEach(DeviceCapabilityManager.report(capabilities)) { line in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: line.available ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(line.available ? Color.green : Color.secondary)
                        Text(line.title)
                        Spacer()
                        Text(line.value)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    if let note = line.note {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// L'état du suivi : une pastille, un mot, la qualité en pour cent et d'où vient la mesure.
private struct TrackingStatusRow: View {
    let tracking: TrackingSnapshot

    private var color: Color {
        switch tracking.state {
        case .tracking: return .green
        case .limited, .recovering: return .yellow
        case .initializing: return .blue
        case .lost: return .orange
        case .unavailable: return .gray
        }
    }

    /// D'où vient la mesure, et ce qui la gêne.
    private var detail: String {
        var text = TrackingDiagnostics.name(tracking.sample?.source)
        if tracking.sample?.lowLight == true { text += " · " + T("pièce sombre", "dim room") }
        if (tracking.sample?.faces ?? 0) > 1 { text += " · " + T("plusieurs visages", "several faces") }
        if tracking.interrupted { text += " · " + T("caméra interrompue", "camera interrupted") }
        return text
    }

    var body: some View {
        let quality = TrackingDiagnostics.quality(tracking)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(TrackingDiagnostics.name(tracking.state))
                Spacer()
                Text("\(Int((quality * 100).rounded())) %").monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: Double(quality)).tint(color)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// La position des deux yeux, en direct, dans le repère de l'écran.
private struct EyeRows: View {
    let snapshot: DiagnosticsSnapshot

    private func place(_ p: SIMD3<Float>) -> String {
        String(format: "x %+5.1f  y %+5.1f  z %5.1f cm", p.x * 100, p.y * 100, p.z * 100)
    }

    var body: some View {
        if let frame = snapshot.frame {
            let left = frame.wallScreen.local(frame.tracked.left)
            let right = frame.wallScreen.local(frame.tracked.right)
            LabeledContent(T("Œil gauche", "Left eye"), value: place(left)).monospacedDigit()
            LabeledContent(T("Œil droit", "Right eye"), value: place(right)).monospacedDigit()
            LabeledContent(T("Écart des yeux", "Eye spacing"),
                           value: String(format: "%.1f mm", frame.tracked.interocularDistance * 1000)
                               + " · " + (frame.source == .measured ? T("mesuré", "measured") : T("réglé", "set")))
        }
    }
}

// MARK: - Le diagnostic par-dessus la scène

/// En direct par-dessus la scène : les coordonnées des yeux, les matrices de projection, la cadence, et un schéma
/// vu de dessus. Ne capte aucun toucher.
struct DiagnosticsOverlay: View {
    @ObservedObject var diagnostics: TrackingDiagnostics
    let mode: RenderMode
    /// L'écran en service et la caméra du suivi, relus à chaque rafraîchissement du diagnostic.
    var device: () -> [String] = { [] }

    var body: some View {
        let snapshot = diagnostics.snapshot
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array((device() + lines(snapshot)).enumerated()), id: \.offset) { _, line in
                Text(line)
            }
            if let frame = snapshot.frame {
                RigDiagram(frame: frame, stereo: mode.isStereo)
                    .frame(width: 200, height: 150)
                    .padding(.top, 4)
            }
        }
        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
        .foregroundStyle(.white)
        .padding(8)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.top, 56)
        .padding(.leading, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .onAppear { diagnostics.retain() }
        .onDisappear { diagnostics.release() }
    }

    private func row(_ m: simd_float4x4, _ i: Int) -> String {
        String(format: "%7.2f %7.2f %7.2f %7.2f", m.columns.0[i], m.columns.1[i], m.columns.2[i], m.columns.3[i])
    }

    private func lines(_ s: DiagnosticsSnapshot) -> [String] {
        var out: [String] = []
        let t = s.tracking, p = s.performance
        let quality = Int((TrackingDiagnostics.quality(t) * 100).rounded())
        out.append("SUIVI  \(TrackingDiagnostics.name(t.state)) · \(TrackingDiagnostics.name(t.sample?.source)) · \(quality) %")
        out.append(String(format: "       %.0f Hz · retard %.0f ms · avance %.0f ms", t.rate, t.latency * 1000, (s.frame?.lead ?? 0) * 1000))
        if let frame = s.frame {
            let l = frame.wallScreen.local(frame.tracked.left), r = frame.wallScreen.local(frame.tracked.right)
            out.append(String(format: "ŒIL G  x %+6.1f  y %+6.1f  z %5.1f cm", l.x * 100, l.y * 100, l.z * 100))
            out.append(String(format: "ŒIL D  x %+6.1f  y %+6.1f  z %5.1f cm", r.x * 100, r.y * 100, r.z * 100))
            var head = String(format: "       écart %.1f mm", frame.tracked.interocularDistance * 1000)
            if let a = t.sample?.angles {
                head += String(format: " · tête %+.0f° %+.0f° %+.0f°", a.x * 180 / .pi, a.y * 180 / .pi, a.z * 180 / .pi)
            }
            out.append(head)
        }
        out.append("RENDU  \(mode.name)")
        var speed = String(format: "       %.0f/%d i/s · %.1f ms (max %.1f)", p.fps, p.target, p.frameTime, p.worst)
        if let gpu = p.gpuTime { speed += String(format: " · GPU %.1f ms", gpu) }
        out.append(speed)
        out.append(String(format: "       retards %d/%d · CPU %.0f %% · %.0f Mo · ", p.dropped, p.frames, p.cpuLoad, p.memory)
                   + DeviceCapabilityManager.thermalName(s.thermal))
        guard let frame = s.frame else { return out }
        if mode.isStereo {
            out.append(String(format: "STÉRÉO écart caméras %.0f %% (%.1f mm) · disparité %+.1f°…%+.1f°", frame.baselineScale * 100,
                              frame.stereo.interocularDistance * 1000, frame.parallax.lowerBound, frame.parallax.upperBound))
            out.append("PROJECTION GAUCHE                 PROJECTION DROITE")
            for i in 0..<4 {
                out.append(row(frame.left.wall.projection, i) + "   " + row(frame.right.wall.projection, i))
            }
        } else {
            out.append("PROJECTION (hors axe)")
            for i in 0..<4 { out.append(row(frame.mono.wall.projection, i)) }
        }
        return out
    }
}

/// Le dispositif vu de dessus : l'écran (trait blanc) et sa normale, les deux yeux, le champ de vision de chacun
/// à travers l'écran, l'étendue de la scène (bande grise) et l'objet (point jaune). Le spectateur est en bas.
struct RigDiagram: View {
    let frame: SpatialFrame
    let stereo: Bool

    var body: some View {
        Canvas { context, size in
            // Une copie dessine dans la même image : les fonctions locales peuvent s'en servir librement.
            let canvas = context
            let screen = frame.wallScreen
            let width = CGFloat(screen.width)
            let far = CGFloat(max(0.05, frame.depths.upperBound))
            let front = CGFloat(max(0, -frame.depths.lowerBound))
            let left = screen.local(stereo ? frame.stereo.left : frame.tracked.left)
            let right = screen.local(stereo ? frame.stereo.right : frame.tracked.right)
            let reach = CGFloat(max(0.2, max(left.z, right.z))) + 0.02
            let across = max(width * 1.5, CGFloat(max(abs(left.x), abs(right.x))) * 2 + 0.06)
            // Un téléphone est étroit et on le regarde de loin : à la même échelle dans les deux sens, l'écran ne
            // ferait que quelques points de large. La largeur est donc étirée (quatre fois au plus) ; les droites
            // restent des droites, et elles passent toujours par les bords de l'écran.
            let deep = size.height / (far + reach)
            let wide = min(size.width / across, deep * 4)
            func at(_ x: CGFloat, _ z: CGFloat) -> CGPoint {
                CGPoint(x: size.width / 2 + x * wide, y: far * deep + z * deep)
            }

            // L'étendue de la scène, devant et derrière l'écran.
            let band = CGRect(x: size.width / 2 - width / 2 * wide, y: 0, width: width * wide, height: (far + front) * deep)
            canvas.fill(Path(band), with: .color(.white.opacity(0.1)))

            // Le champ de vision de chaque œil : les deux droites qui passent par les bords de l'écran.
            func field(_ eye: SIMD3<Float>, _ color: Color) {
                let e = CGPoint(x: CGFloat(eye.x), y: CGFloat(max(0.03, eye.z)))
                var path = Path()
                for edge in [-width / 2, width / 2] {
                    let k = (e.y + far) / e.y
                    path.move(to: at(e.x, e.y))
                    path.addLine(to: at(e.x + (edge - e.x) * k, -far))
                }
                canvas.stroke(path, with: .color(color.opacity(0.8)), lineWidth: 1)
                canvas.fill(Path(ellipseIn: CGRect(x: at(e.x, e.y).x - 3, y: at(e.x, e.y).y - 3, width: 6, height: 6)), with: .color(color))
            }
            field(left, Color(hex: 0xFF5A5A))
            field(right, Color(hex: 0x5AD7FF))

            // L'écran et sa normale.
            var glass = Path()
            glass.move(to: at(-width / 2, 0))
            glass.addLine(to: at(width / 2, 0))
            canvas.stroke(glass, with: .color(.white), lineWidth: 2)
            var normal = Path()
            normal.move(to: at(0, 0))
            normal.addLine(to: at(0, 0.035))
            canvas.stroke(normal, with: .color(.white.opacity(0.7)), lineWidth: 1)

            // L'objet.
            let object = screen.local(frame.pivot)
            let spot = at(CGFloat(object.x), CGFloat(object.z))
            canvas.fill(Path(ellipseIn: CGRect(x: spot.x - 3, y: spot.y - 3, width: 6, height: 6)), with: .color(Color(hex: 0xFFD27A)))
        }
    }
}

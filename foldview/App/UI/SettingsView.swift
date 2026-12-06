import HeadTracking
import SwiftUI

/// La page « Réglages » : le suivi et sa calibration, la pièce (profondeur, cadre), la pliure de l'iPhone Duo.
/// Le panneau n'occupe que le bas de l'écran : on voit l'effet de chaque réglage sur la pièce, en direct.
struct SettingsPage: View {
    @Bindable var model: AppModel
    @State private var note: String?
    @State private var tiltNote: String?

    var body: some View {
        Group {
            Form {
                Section {
                    Toggle(T("Suivi de la tête", "Head tracking"), isOn: $model.trackingEnabled)
                    LabeledContent(T("État", "Status"), value: status)
                    if model.cameraDenied {
                        Button(T("Autoriser la caméra dans Réglages", "Allow the camera in Settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                    if HeadTracker.hasDepthCamera {
                        Toggle(T("Caméra ordinaire (sans capteur de profondeur)", "Plain camera (no depth sensor)"), isOn: $model.plainCamera)
                    }
                } header: {
                    Text(T("Suivi", "Tracking"))
                } footer: {
                    Text(T("La caméra avant sert seulement à savoir où sont tes yeux. Les images sont analysées sur l'appareil, jamais enregistrées, jamais envoyées. Suivi coupé, la caméra est éteinte : glisse le doigt sur la pièce pour regarder sur les côtés.",
                           "The front camera is only used to find where your eyes are. Images are analysed on the device, never recorded, never sent. With tracking off, the camera is off: drag on the room to look around."))
                }

                Section {
                    Button(T("Calibrer : je suis bien en face", "Calibrate: I'm right in front")) {
                        note = model.calibrate()
                            ? T("C'est noté : ta position devient le zéro.", "Done: your position is now the zero.")
                            : T("Je ne vois pas ton visage.", "I can't see your face.")
                    }
                    if model.calibrated {
                        Button(T("Effacer la calibration", "Clear calibration"), role: .destructive) {
                            model.resetCenter()
                            note = nil
                        }
                    }
                    if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                    Picker(T("Œil suivi", "Tracked eye"), selection: $model.trackedEye) {
                        Text(T("Les deux", "Both")).tag(TrackedEye.both)
                        Text(T("Gauche", "Left")).tag(TrackedEye.left)
                        Text(T("Droit", "Right")).tag(TrackedEye.right)
                    }
                    slider(T("Sensibilité", "Sensitivity"), value: $model.strength, range: 0...2, text: "× " + model.strength.formatted(.number.precision(.fractionLength(1))))
                    slider(T("Lissage", "Smoothing"), value: $model.smoothing, range: 0...1, text: "\(Int((model.smoothing * 100).rounded())) %")
                } header: {
                    Text(T("Calibration", "Calibration"))
                } footer: {
                    Text(T("Regarde l'écran bien en face, à ta distance habituelle, et touche « Calibrer ». L'illusion est la plus forte avec un seul œil ouvert : choisis alors lequel suivre. À × 1, la perspective est exacte.",
                           "Look straight at the screen from your usual distance and tap Calibrate. The illusion is strongest with one eye open: then choose which one to follow. At × 1 the perspective is exact."))
                }

                Section {
                    slider(T("Profondeur de la pièce", "Room depth"), value: $model.depth, range: 0.5...3, text: "× " + model.depth.formatted(.number.precision(.fractionLength(1))))
                    Toggle(T("Poussières dans la lumière", "Dust in the light"), isOn: $model.motes)
                    Toggle(T("Ombres de contact", "Contact shadows"), isOn: $model.relief)
                    slider(T("Cadre noir", "Black frame"), value: $model.frameWidth, range: 0...10, text: model.frameWidth.formatted(.number.precision(.fractionLength(1))) + " mm")
                    LabeledContent(T("Taille de la fenêtre", "Window size"),
                                   value: "\(Int(model.windowMillimeters.width)) × \(Int(model.windowMillimeters.height)) mm")
                } header: {
                    Text(T("Pièce", "Room"))
                } footer: {
                    Text(T("Le cadre cache ce que le bord de l'écran coupe quand un objet sort de la vitre.",
                           "The frame hides what the edge of the screen cuts when an object comes out of the glass."))
                }

                Section {
                    Picker(T("Deux moitiés", "Two halves"), selection: $model.foldMode) {
                        Text(T("Automatique", "Automatic")).tag(FoldMode.auto)
                        Text(T("Toujours", "Always")).tag(FoldMode.on)
                        Text(T("Jamais", "Never")).tag(FoldMode.off)
                    }
                    if model.posture == .stand {
                        if let angle = model.hingeAngle {
                            LabeledContent(T("Angle mesuré", "Measured angle"), value: "\(Int(angle.rounded()))°")
                            slider(T("Correction", "Correction"), value: $model.foldTrim, range: -20...20,
                                   text: model.foldTrim.formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false))) + "°")
                        } else {
                            slider(T("Angle de la pliure", "Fold angle"), value: $model.manualHinge, range: 60...140,
                                   text: "\(Int(model.manualHinge.rounded()))°")
                        }
                        Button(T("Afficher le quadrillage", "Show the grid")) { model.chooseDecor(Catalog.grid) }
                        if model.cameraOnDeck {
                            Text(T("La caméra est sur la moitié posée à plat, elle te voit mal. Tourne l'iPhone d'un demi-tour pour qu'elle soit sur la moitié relevée.",
                                   "The camera is on the half lying flat and can hardly see you. Turn the iPhone half a turn so it sits on the raised half."))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(T("Pliure (iPhone Duo)", "Fold (iPhone Duo)"))
                } footer: {
                    Text(T("Posé à moitié plié, l'iPhone Duo montre la pièce sur ses deux moitiés : le sol sous celle qui est à plat, le fond derrière celle qui est relevée. Si les lignes se cassent à la pliure, affiche le quadrillage et corrige l'angle jusqu'à ce qu'elles soient droites. « Toujours » impose les deux moitiés si l'iPhone ne donne pas l'angle de sa charnière.",
                           "Half folded on a desk, iPhone Duo shows the room on both halves: the floor under the flat one, the back wall behind the raised one. If lines break at the fold, show the grid and correct the angle until they are straight. Always forces the two halves if the iPhone does not report its hinge angle."))
                }

                Section {
                    LabeledContent(T("Angle de l'écran", "Screen angle"), value: "\(model.elevation)°")
                    Button(T("Remettre l'inclinaison à zéro (téléphone à plat)", "Zero the tilt (phone lying flat)")) {
                        tiltNote = model.calibrateTilt()
                            ? T("Inclinaison remise à zéro.", "Tilt set to zero.")
                            : T("Pose d'abord le téléphone à plat sur le bureau, écran vers le haut.", "First lay the phone flat on the desk, screen up.")
                    }
                    .disabled(!model.tiltAvailable)
                    if model.tiltCalibrated {
                        Button(T("Effacer ce zéro", "Clear this zero"), role: .destructive) {
                            model.resetTilt()
                            tiltNote = nil
                        }
                    }
                    if let tiltNote { Text(tiltNote).font(.footnote).foregroundStyle(.secondary) }
                    slider(T("Distance", "Distance"), value: $model.distanceScale, range: 0.7...1.4, text: "× " + model.distanceScale.formatted(.number.precision(.fractionLength(2))))
                    if model.source == .camera {
                        Button(T("Je suis à 55 cm de l'écran", "I'm 55 cm from the screen")) {
                            tiltNote = model.calibrateDistance()
                                ? T("Distance étalonnée.", "Distance calibrated.")
                                : T("Je ne vois pas ton visage.", "I can't see your face.")
                        }
                    }
                    slider(T("Centre, horizontal", "Centre, horizontal"), value: $model.centerX, range: -20...20, text: centimetres(model.centerX))
                    slider(T("Centre, vertical", "Centre, vertical"), value: $model.centerY, range: -20...20, text: centimetres(model.centerY))
                } header: {
                    Text(T("Réglages fins", "Fine tuning"))
                } footer: {
                    Text(T("Le sol de la pièce suit le vrai bureau. Sans capteur de profondeur, la distance est estimée d'après l'écart de tes yeux : mets-toi à 55 cm et étalonne-la.",
                           "The floor of the room follows the real desk. Without a depth sensor, distance is estimated from the spacing of your eyes: sit 55 cm away and calibrate it."))
                }

                Section {
                    Toggle(T("Écran toujours allumé", "Keep the screen on"), isOn: $model.keepAwake)
                    if model.keepAwake {
                        Toggle(T("Seulement pendant la charge", "Only while charging"), isOn: $model.awakeOnlyCharging)
                    }
                    Button(T("Guide d'installation", "Setup guide")) {
                        model.panel = nil
                        model.onboardingDone = false
                    }
                    Button(T("Pièce quadrillée (pour régler l'effet)", "Grid room (to tune the effect)")) {
                        model.chooseDecor(Catalog.grid)
                    }
                } footer: {
                    Text(T("Quand personne n'est devant l'écran, la pièce ne se redessine plus qu'une fois par seconde et la caméra se met en veille : la batterie tient plus longtemps.",
                           "When nobody is in front of the screen, the room is redrawn only once a second and the camera rests: the battery lasts longer."))
                }

                Section {
                    // Ce que les capteurs disent, relu deux fois par seconde.
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(model.diagnosticLines, id: \.self) { line in
                                Text(line)
                            }
                        }
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } header: {
                    Text(T("Diagnostic", "Diagnostics"))
                } footer: {
                    Text(T("Si l'effet te semble faux, envoie une capture de ces lignes.",
                           "If the effect looks wrong, send a screenshot of these lines."))
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    private var status: String {
        if model.cameraDenied { return T("Caméra refusée", "Camera denied") }
        if !model.trackingEnabled { return T("Coupé", "Off") }
        switch model.source {
        case .depth: return model.faceVisible ? T("Capteur de profondeur, \(model.eyeDistance ?? 0) cm", "Depth sensor, \(model.eyeDistance ?? 0) cm") : T("Capteur de profondeur, pas de visage", "Depth sensor, no face")
        case .camera: return model.faceVisible ? T("Caméra, environ \(model.eyeDistance ?? 0) cm", "Camera, about \(model.eyeDistance ?? 0) cm") : T("Caméra, pas de visage", "Camera, no face")
        case .none: return T("En attente", "Waiting")
        }
    }

    private func centimetres(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) + " cm"
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(text).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(text)
        }
    }
}

import HeadTracking
import SwiftUI

/// La page « Réglages » : le suivi, la calibration (inclinaison, distance, centre) et la profondeur de la pièce.
/// Le panneau n'occupe que le bas de l'écran : on voit l'effet de chaque réglage sur la pièce, en direct.
struct SettingsPage: View {
    @Bindable var model: AppModel
    @State private var note: String?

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
                    LabeledContent(T("Angle de l'écran", "Screen angle"), value: "\(model.elevation)°")
                    Button(T("Calibrer (téléphone posé à plat)", "Calibrate (phone lying flat)")) {
                        note = model.calibrateTilt()
                            ? T("Inclinaison remise à zéro.", "Tilt set to zero.")
                            : T("Pose d'abord le téléphone à plat sur le bureau, écran vers le haut.", "First lay the phone flat on the desk, screen up.")
                    }
                    .disabled(!model.tiltAvailable)
                    if model.tiltCalibrated {
                        Button(T("Effacer la calibration", "Clear calibration"), role: .destructive) {
                            model.resetTilt()
                            note = nil
                        }
                    }
                    if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
                } header: {
                    Text(T("Inclinaison", "Tilt"))
                } footer: {
                    Text(T("Le sol de la pièce suit le vrai bureau. Si l'horizon te semble de travers, pose le téléphone à plat et calibre.",
                           "The floor of the room follows the real desk. If the horizon looks off, lay the phone flat and calibrate."))
                }

                Section {
                    slider(T("Distance", "Distance"), value: $model.distanceScale, range: 0.7...1.4, text: "× " + model.distanceScale.formatted(.number.precision(.fractionLength(2))))
                    if model.source == .camera {
                        Button(T("Je suis à 55 cm de l'écran", "I'm 55 cm from the screen")) {
                            note = model.calibrateDistance()
                                ? T("Distance étalonnée.", "Distance calibrated.")
                                : T("Je ne vois pas ton visage.", "I can't see your face.")
                        }
                    }
                    slider(T("Centre, horizontal", "Centre, horizontal"), value: $model.centerX, range: -20...20, text: centimetres(model.centerX))
                    slider(T("Centre, vertical", "Centre, vertical"), value: $model.centerY, range: -20...20, text: centimetres(model.centerY))
                    Button(T("Recentrer sur ma position", "Recentre on my position")) {
                        if !model.recenter() { note = T("Je ne vois pas ton visage.", "I can't see your face.") }
                    }
                    Button(T("Remettre le centre à zéro", "Reset the centre")) { model.resetCenter() }
                    if model.posture == .stand, model.cameraOnDeck {
                        Text(T("La caméra est sur la moitié posée à plat, elle te voit mal. Tourne l'iPhone d'un demi-tour pour qu'elle soit sur la moitié relevée.",
                               "The camera is on the half lying flat and can hardly see you. Turn the iPhone half a turn so it sits on the raised half."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(T("Distance et centre", "Distance and centre"))
                }

                Section {
                    slider(T("Profondeur de la pièce", "Room depth"), value: $model.depth, range: 0.5...3, text: "× " + model.depth.formatted(.number.precision(.fractionLength(1))))
                    slider(T("Force de l'effet", "Effect strength"), value: $model.strength, range: 0...2, text: "× " + model.strength.formatted(.number.precision(.fractionLength(1))))
                    LabeledContent(T("Taille de la fenêtre", "Window size"),
                                   value: "\(Int(model.windowMillimeters.width)) × \(Int(model.windowMillimeters.height)) mm")
                } header: {
                    Text(T("Pièce", "Room"))
                } footer: {
                    Text(T("À × 1, la perspective est exacte : c'est le réglage le plus convaincant.",
                           "At × 1 the perspective is exact: that's the most convincing setting."))
                }

                Section {
                    Toggle(T("Écran toujours allumé", "Keep the screen on"), isOn: $model.keepAwake)
                    Button(T("Revoir l'accueil", "Show the introduction again")) {
                        model.panel = nil
                        model.onboardingDone = false
                    }
                    Button(T("Pièce quadrillée (pour régler l'effet)", "Grid room (to tune the effect)")) {
                        model.chooseDecor(Catalog.grid)
                    }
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

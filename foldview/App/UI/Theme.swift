import SwiftUI

/// Les couleurs de l'interface : sombre, pour que l'écran s'efface autour de la fenêtre.
enum Ink {
    static let night = Color(red: 0.03, green: 0.06, blue: 0.10)
    static let panel = Color(red: 0.07, green: 0.11, blue: 0.16)
    static let line = Color(red: 0.25, green: 0.75, blue: 0.95)
    static let glow = Color(red: 0.45, green: 0.95, blue: 1)
    static let good = Color(red: 0.4, green: 0.9, blue: 0.6)
    static let warn = Color(red: 1, green: 0.7, blue: 0.3)
    static let text = Color.white
    static let dim = Color.white.opacity(0.62)
}

/// Un bouton rond, lisible sur la pièce comme sur le pupitre.
struct RoundButton: View {
    let symbol: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(active ? Ink.night : Ink.text)
                .frame(width: 48, height: 48)
                .background(active ? AnyShapeStyle(Ink.glow) : AnyShapeStyle(.ultraThinMaterial), in: Circle())
        }
        .accessibilityLabel(label)
    }
}

/// L'état du suivi, en une ligne : la source, la distance, l'angle de l'écran.
struct StatusPill: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Label(trackingText, systemImage: trackingSymbol)
            Divider().frame(height: 14).overlay(Ink.dim)
            Label("\(model.elevation)°", systemImage: "angle")
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var trackingSymbol: String {
        if !model.trackingEnabled || model.cameraDenied { return "eye.slash" }
        return model.faceVisible ? "eye.fill" : "eye"
    }

    private var trackingText: String {
        if model.cameraDenied { return T("Caméra refusée", "Camera denied") }
        if !model.trackingEnabled { return T("Suivi coupé", "Tracking off") }
        if let d = model.eyeDistance, model.faceVisible { return "\(d) cm" }
        if model.cameraOnDeck { return T("Caméra en bas : tourne-moi", "Camera is down: turn me") }
        return T("Je te cherche…", "Looking for you…")
    }
}

import SwiftUI

/// Les couleurs de l'interface : un noir chaud, un blanc de papier, et un seul trait de couleur, l'orange de la
/// trotteuse. Pas de dégradé, pas de verre dépoli : l'écran s'efface autour de la fenêtre.
enum Ink {
    static let night = Color(red: 0.043, green: 0.040, blue: 0.036)
    static let panel = Color(red: 0.075, green: 0.070, blue: 0.063)
    /// Le blanc de papier : le texte, et le fond de ce qui est choisi.
    static let paper = Color(red: 0.93, green: 0.905, blue: 0.86)
    /// L'orange de la trotteuse, le même que sur le site.
    static let signal = Color(red: 0.94, green: 0.35, blue: 0.10)
    static let line = paper
    static let glow = paper
    static let good = Color(red: 0.56, green: 0.78, blue: 0.57)
    static let warn = signal
    static let text = paper
    static let dim = paper.opacity(0.58)
    /// Un filet entre deux lignes.
    static let rule = paper.opacity(0.14)
    /// Le fond des commandes posées sur la pièce.
    static let scrim = Color.black.opacity(0.55)
}

/// Un bouton carré aux coins à peine arrondis, lisible sur la pièce comme sur le pupitre.
struct RoundButton: View {
    let symbol: String
    let label: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(active ? Ink.night : Ink.text)
                .frame(width: 46, height: 46)
                .background(active ? Ink.paper : Ink.scrim, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .accessibilityLabel(label)
    }
}

/// L'état du suivi, en une ligne : la source, la distance, l'angle de l'écran.
struct StatusPill: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 9) {
            Circle()
                .fill(model.faceVisible && model.trackingEnabled ? Ink.signal : Ink.dim)
                .frame(width: 6, height: 6)
            Text(trackingText)
            Text("\(model.elevation)°").foregroundStyle(Ink.dim)
        }
        .font(.system(size: 13, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(Ink.text)
        .padding(.horizontal, 13)
        .frame(height: 46)
        .background(Ink.scrim, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var trackingText: String {
        if model.cameraDenied { return T("Caméra refusée", "Camera denied") }
        if !model.trackingEnabled { return T("Suivi coupé", "Tracking off") }
        if let d = model.eyeDistance, model.faceVisible { return "\(d) cm" }
        if model.cameraOnDeck { return T("Caméra en bas : tourne-moi", "Camera is down: turn me") }
        return T("Je te cherche…", "Looking for you…")
    }
}

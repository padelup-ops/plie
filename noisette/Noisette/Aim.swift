import Combine
import SwiftUI

/// Le réglage du sens du capteur, sur l'écran intérieur de l'iPhone Duo (voir `Session.screenChanged`).
/// `offered` : on est sur cet écran, le réglage est proposé. `asking` : la carte de réglage est affichée.
@Observable
final class Aim {
    static let shared = Aim()
    var offered = false
    var asking = false
}

/// La carte de réglage : le joueur penche une fois vers la droite, et le jeu sait dans quel sens lire le capteur.
/// Elle couvre l'écran tant que ce n'est pas fait (ou remis à plus tard).
struct AimCard: View {
    @State private var candidate: Int?
    @State private var since = Date()
    @State private var leaning = false
    /// Ce que le jeu sait du capteur, affiché après un appui long sur le dessin : pour comprendre un sens faux
    /// sur un vrai appareil.
    @State private var report: String?
    private let clock = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 14) {
                // Une petite poêle qui penche à droite, et le beurre qui part de ce côté.
                ZStack {
                    Circle()
                        .fill(Ink.stoveLight)
                        .overlay(Circle().strokeBorder(Ink.line, lineWidth: 4))
                        .frame(width: 96, height: 96)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Ink.butter)
                        .frame(width: 22, height: 22)
                        .offset(x: leaning ? 26 : -8)
                }
                .rotation3DEffect(.degrees(leaning ? 28 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .accessibilityHidden(true)
                .onLongPressGesture(minimumDuration: 1) { report = Session.aimReport() }
                if let report {
                    Text(report)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Ink.dim)
                }
                Label(T("Réglage de l'écran ouvert", "Open-screen setup"), systemImage: "arrow.right.circle.fill")
                    .font(.round(19, .heavy))
                    .foregroundStyle(Ink.butter)
                    .multilineTextAlignment(.center)
                Text(T("Penche ton téléphone vers la droite, comme pour faire glisser le beurre de ce côté.",
                       "Tilt your phone to the right, as if to slide the butter that way."))
                    .font(.round(16, .semibold))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(T("À faire une seule fois : le jeu saura ensuite dans quel sens lire tes mouvements sur cet écran.",
                       "You only do this once: the game then knows which way to read your moves on this screen."))
                    .font(.round(13, .medium))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Haptics.tap()
                    Session.skipAim()
                } label: {
                    Text(T("Plus tard", "Later")).frame(maxWidth: .infinity)
                }
                .buttonStyle(ButterButton(filled: false))
            }
            .padding(20)
            .frame(maxWidth: 380)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.card))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .padding(20)
        }
        .onAppear {
            // La position du moment sert de repos : le geste se mesure à partir d'elle.
            Session.sensor.calibrate()
            Session.aimStarted()
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { leaning = true }
        }
        .onReceive(clock) { now in
            if report != nil { report = Session.aimReport() }
            // Le geste doit être net et tenu un instant, pour ne pas prendre un tremblement pour une réponse.
            guard let quarter = TiltSensor.quarter(pointingRight: Session.sensor.raw) else {
                candidate = nil
                return
            }
            if candidate != quarter {
                candidate = quarter
                since = now
            } else if now.timeIntervalSince(since) > 0.35 {
                Session.aimed(quarter)
                Session.sensor.calibrate()
                Haptics.success()
                Sound.play(.tick)
            }
        }
    }
}

/// Sur l'écran intérieur du Duo : le petit bouton qui permet de refaire le réglage si le beurre part de travers.
struct AimButton: View {
    var body: some View {
        if Aim.shared.offered {
            Button {
                Haptics.tap()
                Session.askAim()
            } label: {
                Label(T("Le beurre part de travers ? Régler le sens", "Butter going the wrong way? Fix the direction"),
                      systemImage: "arrow.triangle.2.circlepath")
                    .font(.round(13, .bold))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.plain)
        }
    }
}

/// À poser sur un écran de jeu : affiche la carte de réglage quand il le faut, et relit le sens de l'écran
/// (voir `Session.watch`). `idle` dit si aucune partie n'est en cours ; on le redemande à chaque fois.
private struct AimGate: ViewModifier {
    let idle: () -> Bool
    private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    func body(content: Content) -> some View {
        content
            .overlay {
                if Aim.shared.asking { AimCard().transition(.opacity) }
            }
            .onReceive(clock) { _ in Session.watch(idle: idle()) }
    }
}

extension View {
    func aimGate(idle: @escaping () -> Bool) -> some View { modifier(AimGate(idle: idle)) }
}

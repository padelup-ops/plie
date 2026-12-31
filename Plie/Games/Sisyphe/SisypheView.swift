import SwiftUI

// MARK: - SISYPHE : l'écran
//
// Une feuille blanche, le bonhomme et son rocher : rien d'autre. Le jeu se tient à l'horizontale :
// il part du bord gauche et pousse vers le bord droit, par-dessus la charnière.
// La moitié droite est la colline.

struct SisypheView: View {
    @Environment(AppState.self) private var app
    @State private var game = SisypheGame()
    /// Faux tant que l'écran n'a pas donné sa taille : le jeu n'avance pas avant.
    @State private var landscape = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let isWide = size.width > size.height
            // La même marge des deux côtés : l'encoche peut être à gauche ou à droite.
            let side = max(proxy.safeAreaInsets.leading, proxy.safeAreaInsets.trailing)

            ZStack {
                if isWide {
                    SisypheHill(game: game)

                    // Sans charnière : on dresse la colline en glissant le doigt vers le haut.
                    Color.white.opacity(0.001)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    game.drag(up: Double(-value.translation.height / max(1, size.height * 0.4)))
                                }
                                .onEnded { _ in game.release() }
                        )

                    VStack {
                        HStack(spacing: 10) {
                            IconButton(symbol: "chevron.left", label: L("Retour")) { app.route = .hub }
                            HowToButton(game: .sisyphe)
                            Spacer()
                        }
                        .padding(.leading, max(14, side))
                        .padding(.top, 14)
                        // Des boutons en papier clair, comme la feuille (même si l'iPhone est en mode sombre).
                        .environment(\.colorScheme, .light)
                        Spacer()
                    }
                } else {
                    RotateToLandscapePrompt(color: Theme.sisyphe,
                                            text: L("Sisyphe se joue à l'horizontale : il pousse son rocher d'un bout à l'autre de l'écran, par-dessus la charnière.")) {
                        app.route = .hub
                    }
                }
            }
            // Rien d'autre que la feuille : ni heure ni batterie pendant le jeu.
            .statusBarHidden(isWide)
            .onAppear {
                landscape = isWide
                if isWide { game.configure(size: size, leading: side, trailing: side) }
            }
            .onChange(of: size) { _, newSize in
                landscape = newSize.width > newSize.height
                if landscape { game.configure(size: newSize, leading: side, trailing: side) }
            }
        }
        .ignoresSafeArea()
        .onFrame { dt in
            // En portrait, le jeu attend que le téléphone soit tourné.
            if landscape { game.tick(dt: dt) }
        }
        .onHingeAngle { game.hinge($0) }
        .onChange(of: game.plays) { _, _ in
            // Il est arrivé au bout après trois chutes provoquées par le joueur : une partie de jouée.
            app.gamePlayed()
        }
    }
}

// MARK: - La scène

/// Dessine la feuille à chaque image. Sur un iPhone sans charnière, la moitié droite de l'écran
/// se relève toute seule, comme si on pliait le téléphone.
struct SisypheHill: View {
    let game: SisypheGame

    var body: some View {
        let _ = game.frame
        let hint: String? = !game.needsHint ? nil
            : game.hasHinge ? L("Plie le téléphone : tu es la colline") : L("Glisse le doigt vers le haut : tu es la colline")
        let fold = game.drawsFold ? game.tilt : 0

        ZStack {
            if game.drawsFold {
                // Ce qu'on voit derrière la moitié relevée.
                SisypheArt.table
                scene(hint)
                    .clipShape(SisypheHalf(far: false))
                scene(hint)
                    .overlay(Color.black.opacity(min(0.2, fold / 75 * 0.2)))
                    .clipShape(SisypheHalf(far: true))
                    .rotation3DEffect(.degrees(-fold * 0.75), axis: (x: 0, y: 1, z: 0), anchor: .center, perspective: 0.45)
            } else {
                scene(hint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Sisyphe pousse son rocher sur la colline"))
    }

    private func scene(_ hint: String?) -> some View {
        // L'image du moment, copiée ici : c'est parce qu'elle change que SwiftUI redessine la feuille.
        let picture = game.picture
        return Canvas { context, size in
            SisypheArt.draw(context, size: size, picture: picture, hint: hint)
        }
    }
}

/// Une moitié de l'écran : celle du départ, ou celle de la colline.
private struct SisypheHalf: Shape {
    let far: Bool

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: far ? rect.midX : rect.minX, y: rect.minY, width: rect.width / 2, height: rect.height))
    }
}

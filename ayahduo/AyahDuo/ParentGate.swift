import SwiftUI

// La porte des parents : avant tout achat, tout lien vers l'extérieur et tout réglage, une question qu'un jeune
// enfant ne sait pas résoudre. Rien n'est retenu : la porte se referme dès qu'on quitte l'espace parent.
// C'est la grande lanterne qui pose la question, dans sa bulle ; les touches sont de gros boutons blancs.

struct ParentGate: View {
    var reason: String
    var pass: () -> Void
    var cancel: () -> Void

    @Environment(\.screen) private var screen
    @State private var a = Launch.shot == nil ? Int.random(in: 12...19) : 14
    @State private var b = Launch.shot == nil ? Int.random(in: 6...9) : 7
    @State private var typed = ""
    @State private var wrong = false

    private func press(_ key: String) {
        Feel.tick()
        wrong = false
        if key == "⌫" {
            if !typed.isEmpty { typed.removeLast() }
            return
        }
        guard typed.count < 3 else { return }
        typed += key
        let answer = "\(a * b)"
        if typed == answer {
            Feel.success()
            pass()
        } else if typed.count >= answer.count {
            // Raté : une autre question, sans commentaire.
            wrong = true
            typed = ""
            a = Int.random(in: 12...19)
            b = Int.random(in: 6...9)
        }
    }

    var body: some View {
        // La question s'écrit telle quelle : des chiffres, jamais mis en forme par la langue de l'appareil.
        let question = String(a) + " × " + String(b) + " = " + (typed.isEmpty ? "?" : typed)
        // Écran étroit : la lanterne, puis le calcul et les touches. Livre ouvert : une page chacun.
        let pages = screen.book ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 14))
        ZStack {
            Look.white.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 40, glaze: .ghost, action: cancel)
                    Spacer()
                }
                Spacer(minLength: 0)
                pages {
                // La grande lanterne dit pourquoi la porte est là, et ce qu'il faut faire.
                HStack(alignment: .bottom, spacing: 6) {
                    Mascot(hue: .sky).frame(width: 96)
                    Speech(tail: .leading) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(reason).font(Look.font(18, .heavy)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                            Text(tr("To continue, answer this:", "Pour continuer, répondez :")).font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.bottom, 26)
                }
                .frame(maxWidth: 340)
                .frame(maxWidth: screen.book ? .infinity : nil)
                VStack(spacing: 14) {
                Text(question)
                    .font(Look.display(40))
                    .monospacedDigit()
                    .foregroundStyle(wrong ? Look.coral : Look.ink)
                    .accessibilityLabel(tr("\(a) times \(b)", "\(a) fois \(b)"))
                    .padding(.vertical, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 10) {
                    ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"], id: \.self) { key in
                        if key.isEmpty {
                            Color.clear.frame(height: 65)
                        } else {
                            Button {
                                press(key)
                            } label: {
                                if key == "⌫" {
                                    Image(systemName: "delete.left.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(Look.ash)
                                } else {
                                    Text(key).font(Look.font(22, .black)).foregroundStyle(Look.ink)
                                }
                            }
                            .buttonStyle(Tile(glaze: .white, height: 60))
                            .accessibilityLabel(key == "⌫" ? tr("Delete", "Effacer") : key)
                        }
                    }
                }
                .frame(maxWidth: 320)
                }
                .frame(maxWidth: screen.book ? .infinity : nil)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .zoomed()
        }
    }
}

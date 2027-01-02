import SwiftUI

// La porte des parents : avant tout achat, tout lien vers l'extérieur et tout réglage, une question qu'un jeune
// enfant ne sait pas résoudre. Rien n'est retenu : la porte se referme dès qu'on quitte l'espace parent.

struct ParentGate: View {
    var reason: String
    var pass: () -> Void
    var cancel: () -> Void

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
        ZStack {
            Look.paper.ignoresSafeArea()
            VStack(spacing: 18) {
                HStack {
                    RoundIcon(icon: "xmark", label: tr("Close", "Fermer"), size: 46, color: Look.card, ink: Look.grey, action: cancel)
                    Spacer()
                }
                Spacer(minLength: 0)
                Image(systemName: "lock.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(Look.dusk))
                Text(reason).font(Look.font(22, .heavy)).foregroundStyle(Look.ink).multilineTextAlignment(.center)
                Text(tr("To continue, answer this:", "Pour continuer, répondez :")).font(Look.font(16, .medium)).foregroundStyle(Look.grey)
                Text("\(a) × \(b) = \(typed.isEmpty ? "?" : typed)")
                    .font(Look.font(40, .heavy))
                    .monospacedDigit()
                    .foregroundStyle(wrong ? Look.rose : Look.ink)
                    .accessibilityLabel(tr("\(a) times \(b)", "\(a) fois \(b)"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"], id: \.self) { key in
                        if key.isEmpty {
                            Color.clear.frame(height: 62)
                        } else {
                            Button {
                                press(key)
                            } label: {
                                Group {
                                    if key == "⌫" { Image(systemName: "delete.left.fill") } else { Text(key) }
                                }
                                .font(Look.font(26, .bold))
                                .foregroundStyle(Look.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 62)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.card).shadow(color: Look.ink.opacity(0.06), radius: 5, y: 2))
                            }
                            .buttonStyle(Press())
                            .accessibilityLabel(key == "⌫" ? tr("Delete", "Effacer") : key)
                        }
                    }
                }
                .frame(maxWidth: 320)
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }
}

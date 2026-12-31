import SwiftUI

// MARK: - L'alerte de l'accueil

/// « Le comptage automatique ne répond plus » : affichée seulement quand l'automatisation a déjà marché et ne suit
/// plus les plis vus par la charnière (voir AutoHealth). Un toucher ouvre l'écran « Comptage automatique ».
struct AutoSilentBanner: View {
    /// Seule l'automatisation « ouvert » manque : les plis sont comptés, pas le temps ouvert.
    var openOnly = false
    /// Les automatisations envoient « fermé » et « ouvert » ensemble (voir AutoHealth.together).
    var together = false
    /// Jamais répondu (voir AutoSetup) : pas de croix, elle s'en va au premier pli compté tout seul.
    var never = false
    var corner: CGFloat = 20
    let action: () -> Void
    var onHide: () -> Void = {}

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                (together ? Text("Fix automatic counting") : never ? Text("Automatic counting isn't on yet") : Text("Automatic counting stopped answering"))
                    .font(.headline)
                    .foregroundStyle(.primary)
                (together ? Text("Your automations send “closed” and “opened” at the same time.")
                 : openOnly ? Text("Time open isn't measured anymore. Tap to fix it.")
                          : Text("Folds are only counted while Foldly is on screen. Tap to fix it."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !never {
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Hide"))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.orange.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

// MARK: - Le test en direct

/// Les lignes du test, dans l'écran « Comptage automatique » : un bouton, l'attente du geste, puis le résultat,
/// automatisation par automatisation.
struct AutoTestRows: View {
    @Environment(ClapetModel.self) private var model

    /// Version de test (TestFlight ou Xcode) : on y montre ce que l'écran disait au moment de chaque appel.
    private static let testBuild: Bool = {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()

    /// Une seule ligne de liste : tout le test tient dans une colonne.
    var body: some View {
        Group {
            if let demo = Demo.autoPhase {
                column { rows(demo) }
            } else if let test = model.autoTest, Date().timeIntervalSince(test.started) < 600 {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    column { rows(test.phase(model.autoHealth, now: context.date)) }
                }
            } else {
                column { idle }
            }
        }
        .padding(.vertical, 4)
    }

    private func column<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Avant le test

    @ViewBuilder private var idle: some View {
        if model.autoTogether {
            line("exclamationmark.triangle.fill", .orange, Text("Your automations send “closed” and “opened” at the same time."))
            AutoTogetherFix()
        } else if model.autoSilent {
            line("exclamationmark.triangle.fill", .orange, Text("Automatic counting stopped answering"))
        } else if let last = model.stats.autoLast {
            line("checkmark.circle.fill", Color.dfAccent,
                 Text("Working. Last automatic count \(last, format: .relative(presentation: .named))."))
        }
        Text("Foldly watches the hinge while you close and reopen your phone, and tells you which automation answered.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        Button { model.startAutoTest() } label: {
            Text("Test now")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 8)
        }
        .buttonStyle(.borderedProminent)
    }

    // MARK: Pendant et après

    @ViewBuilder private func rows(_ phase: AutoTest.Phase) -> some View {
        switch phase {
        case .waiting(let closed):
            progress(closed ? Text("Fold seen. Now open your phone again.")
                            : Text("Close your phone, wait two seconds, then open it again."))
            Button(role: .cancel) { model.endAutoTest() } label: { Text("Cancel") }
                .buttonStyle(.borderless)
        case .checking:
            progress(Text("Checking…"))
        case .done(let result):
            switch result {
            case .both:
                line("checkmark.circle.fill", .green, Text("Everything works: folds and openings are counted automatically."))
            case .closeOnly:
                line("checkmark.circle.fill", .green, Text("Folds are counted automatically."))
                Text("The “Opened” automation didn't answer. It's optional: add it in step 3 to measure how long your phone stays open.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .openOnly:
                line("exclamationmark.triangle.fill", .orange,
                     Text("The “Closed” automation didn't answer: folds are only counted while Foldly is on screen."))
                AutoFixList()
            case .none:
                line("exclamationmark.triangle.fill", .orange, Text("No automation answered."))
                AutoFixList()
            case .noGesture:
                line("questionmark.circle.fill", .secondary,
                     Text("Foldly didn't see your phone close. Try again and close it all the way."))
            case .together:
                line("exclamationmark.triangle.fill", .orange,
                     Text("Your automations send “closed” and “opened” at the same time."))
                AutoTogetherFix()
            }
            diagnostic
            Button { model.startAutoTest() } label: {
                Label { Text("Test again") } icon: { Image(systemName: "arrow.clockwise") }
            }
            .buttonStyle(.bordered)
        }
    }

    /// Versions de test seulement : la taille de l'écran actif (en points) quand chaque automatisation a tourné.
    @ViewBuilder private var diagnostic: some View {
        if Self.testBuild, Demo.autoPhase == nil {
            let h = model.autoHealth
            let c = h.closeScreen.map { String(Int($0)) } ?? "–"
            let o = h.openScreen.map { String(Int($0)) } ?? "–"
            Text(verbatim: "TestFlight · screen at close \(c) pt · at open \(o) pt")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
        }
    }

    private func line(_ symbol: String, _ color: Color, _ text: Text) -> some View {
        Label {
            text.fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }

    private func progress(_ text: Text) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            text
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

/// Les réglages de Raccourcis qui bloquent presque toujours, quand une automatisation ne répond pas.
/// « Fermé » et « ouvert » envoyés ensemble : chaque automatisation ne doit garder qu'un seul déclencheur.
struct AutoTogetherFix: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("In Shortcuts, open each Foldly automation and tap the blue words: keep only **Closed** for Count a fold, and only **Opened** for Count an opening. Also select **Run Immediately**.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: "shortcuts://") { openURL(url) }
            } label: {
                Label { Text("Open Shortcuts") } icon: { Image(systemName: "arrow.up.forward.app") }
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
    }
}

struct AutoFixList: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Still not counting? Check these 4 things in Shortcuts:")
                .font(.subheadline.weight(.semibold))
            check(1, Text("**Automation** tab: each Foldly automation is **turned on**. iOS often adds them switched off."))
            check(2, Text("Open each one: **Run Immediately** is selected (not “Run After Confirmation”)."))
            check(3, Text("No duplicates: if you installed twice, delete them all and install again from this screen."))
            check(4, Text("**Shortcuts** tab: tap each Foldly shortcut once (▶) and allow it. iOS asks only the first time."))
            Button {
                if let url = URL(string: "shortcuts://") { openURL(url) }
            } label: {
                Label { Text("Open Shortcuts") } icon: { Image(systemName: "arrow.up.forward.app") }
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }

    private func check(_ n: Int, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.dfOnAccent)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.dfAccent))
            text.font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

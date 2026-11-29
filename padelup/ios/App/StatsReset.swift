import StoreKit
import SwiftUI

// Réinitialisation payante des statistiques (achat intégré Apple, consommable).
//
// L'achat se fait avec StoreKit 2 ; la transaction signée par Apple est envoyée au serveur PadelUp, qui vérifie la
// signature, s'assure qu'elle n'a jamais servi (ni à ce compte, ni à un autre), puis remet les compteurs à zéro.
// L'achat n'est « terminé » auprès d'Apple qu'une fois le serveur d'accord : si le réseau coupe entre les deux, il est
// rejoué au prochain lancement, sans repayer.

struct StatsResetOffer: Decodable {
    let productId: String
    let accountToken: String
    let lastResetAt: String?
    let resetsCount: Int?

    var lastReset: Date? {
        guard let lastResetAt else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: lastResetAt) ?? ISO8601DateFormatter().date(from: lastResetAt)
    }
}

extension ServerAPI {
    func statsResetOffer() async throws -> StatsResetOffer {
        try decoder.decode(StatsResetOffer.self, from: await call("GET", "stats/reset/"))
    }

    func resetStats(signedTransaction: String) async throws {
        _ = try await call("POST", "stats/reset/", body: ["signed_transaction": signedTransaction])
    }
}

@MainActor
final class StatsResetStore: ObservableObject {
    static let productID = "com.padelup.neo.statsreset"

    enum Phase: Equatable { case idle, loading, purchasing, applying, pending, done, failed(String) }

    @Published var product: Product?
    @Published var offer: StatsResetOffer?
    @Published var phase: Phase = .idle
    /// Achat payé mais pas encore appliqué par le serveur : on peut réessayer sans repayer.
    @Published var unapplied = false

    var priceLabel: String? {
        if ShotMode.current != nil { return "4,99 €" }
        return product?.displayPrice
    }

    func load(server: ServerAPI) async {
        guard ShotMode.current == nil else { return }
        phase = .loading
        offer = try? await server.statsResetOffer()
        let id = offer?.productId ?? Self.productID
        product = try? await Product.products(for: [id]).first
        phase = .idle
        unapplied = await Self.hasUnfinished()
    }

    func buy(server: ServerAPI) async {
        guard let product else { phase = .failed("L'achat n'est pas encore disponible. Réessaie plus tard."); return }
        phase = .purchasing
        var options: Set<Product.PurchaseOption> = []
        // Relie l'achat à ce compte PadelUp : il ne pourra pas servir à un autre compte.
        if let token = offer?.accountToken, let uuid = UUID(uuidString: token) { options.insert(.appAccountToken(uuid)) }
        do {
            switch try await product.purchase(options: options) {
            case .success(let verification): await apply(verification, server: server)
            case .pending: phase = .pending
            case .userCancelled: phase = .idle
            @unknown default: phase = .idle
            }
        } catch {
            phase = .failed("L'achat n'a pas abouti : \(error.localizedDescription)")
        }
    }

    /// Réessaie un achat déjà payé (réseau coupé, serveur indisponible).
    func retry(server: ServerAPI) async {
        phase = .applying
        let ok = await Self.applyUnfinished(server: server)
        unapplied = await Self.hasUnfinished()
        phase = ok ? .done : .failed("Le serveur n'a pas encore répondu. Ton achat est gardé : réessaie dans un instant.")
        if ok { await server.refreshMe() }
    }

    private func apply(_ verification: VerificationResult<StoreKit.Transaction>, server: ServerAPI) async {
        guard case .verified(let tx) = verification else {
            phase = .failed("Apple n'a pas validé cet achat.")
            return
        }
        phase = .applying
        do {
            try await server.resetStats(signedTransaction: verification.jwsRepresentation)
            await tx.finish()
            await server.refreshMe()
            phase = .done
        } catch {
            unapplied = true
            phase = .failed("Achat bien reçu, mais le serveur n'a pas répondu (\(error.localizedDescription)). Tu ne repaieras pas : réessaie.")
        }
    }

    // MARK: Achats restés en suspens

    static func hasUnfinished() async -> Bool {
        for await result in StoreKit.Transaction.unfinished {
            if case .verified(let tx) = result, tx.productID == productID { return true }
        }
        return false
    }

    /// Au lancement et quand Apple valide un achat plus tard (contrôle parental) : on applique ce qui a été payé.
    @discardableResult
    static func applyUnfinished(server: ServerAPI) async -> Bool {
        guard server.isLoggedIn else { return false }
        var allOK = true
        for await result in StoreKit.Transaction.unfinished {
            guard case .verified(let tx) = result, tx.productID == productID else { continue }
            do {
                try await server.resetStats(signedTransaction: result.jwsRepresentation)
                await tx.finish()
            } catch {
                allOK = false
            }
        }
        return allOK
    }

    /// Écoute les achats qui arrivent hors de l'écran d'achat (validation parentale, autre appareil).
    static func listen(server: ServerAPI) -> Task<Void, Never> {
        Task {
            for await result in StoreKit.Transaction.updates {
                guard case .verified(let tx) = result, tx.productID == productID, server.isLoggedIn else { continue }
                if (try? await server.resetStats(signedTransaction: result.jwsRepresentation)) != nil {
                    await tx.finish()
                    await server.refreshMe()
                }
            }
        }
    }
}

/// « Repars de zéro » : ce qui est remis à zéro, ce qui reste, le prix, puis la page blanche.
struct StatsResetView: View {
    @EnvironmentObject private var server: ServerAPI
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = StatsResetStore()
    @State private var confirm = false

    private var stats: APIStats? { server.me?.stats }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow(text: "Statistiques")
                        Text(store.phase == .done ? "Page blanche." : "Repars de zéro.")
                            .font(UI.display(36)).foregroundStyle(UI.ink)
                        Text(store.phase == .done
                             ? "Tes statistiques repartent de zéro. Le prochain match compte."
                             : "Une mauvaise saison, un retour de blessure, un nouveau départ : tes compteurs reviennent à zéro.")
                            .font(UI.callout()).foregroundStyle(UI.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    beforeAfter
                    if store.phase != .done { details }
                    action
                }
                .padding(.horizontal, UI.margin)
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
            .background(PageBackground(seasonal: false))
            .overlay { if store.phase == .done { ConfettiBurst().allowsHitTesting(false) } }
            .sensoryFeedback(.success, trigger: store.phase == .done)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(store.phase == .done ? "Terminé" : "Fermer") { dismiss() }.fontWeight(.semibold) }
            }
            .confirmationDialog("Remettre tes statistiques à zéro ?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Payer \(store.priceLabel ?? "") et repartir de zéro", role: .destructive) { Task { await store.buy(server: server) } }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Matchs, victoires, défaites, réussite et heures de jeu reviennent à zéro. C'est définitif.")
            }
        }
        .tint(UI.court)
        .task { await store.load(server: server) }
    }

    private var played: Int { store.phase == .done ? 0 : (stats?.matchesPlayed ?? 0) }
    private var won: Int { store.phase == .done ? 0 : (stats?.matchesWon ?? 0) }
    private var rate: Int { store.phase == .done ? 0 : Int((stats?.winRate ?? 0).rounded()) }

    /// Aujourd'hui → après : les compteurs, et leur version à zéro.
    private var beforeAfter: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                counter("\(played)", "matchs")
                counter("\(won)", "victoires")
                counter("\(rate) %", "réussite")
            }
            .animation(.snappy, value: store.phase)
            if store.phase != .done {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down").font(.system(size: 12, weight: .bold)).foregroundStyle(UI.muted)
                    Text("après : 0 · 0 · 0 %").font(UI.score(16)).foregroundStyle(UI.muted)
                }
            }
            if let last = store.offer?.lastReset {
                Text("Dernière remise à zéro : \(FR.longDay(last))").font(UI.caption()).foregroundStyle(UI.faint)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(UI.raised))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(UI.rule, lineWidth: 1))
    }

    private func counter(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(UI.scoreHeavy(40)).foregroundStyle(UI.ink).contentTransition(.numericText())
            Text(label).font(UI.caption()).foregroundStyle(UI.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            list("Remis à zéro", "arrow.counterclockwise",
                 ["Matchs joués, victoires et défaites", "Pourcentage de réussite", "Heures de jeu", "Courbe de progression"])
            list("Ce qui reste", "checkmark",
                 ["Ton niveau et ton classement par niveau", "Tes badges et tes amis", "L'historique de tes matchs"])
            Text("Les matchs joués avant la remise à zéro ne comptent plus. Les statistiques des autres joueurs ne changent pas.")
                .font(UI.caption()).foregroundStyle(UI.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func list(_ title: String, _ icon: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: title)
            ForEach(items, id: \.self) { item in
                HStack(spacing: 10) {
                    Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(UI.ink).frame(width: 18)
                    Text(item).font(UI.body()).foregroundStyle(UI.ink)
                }
            }
        }
    }

    @ViewBuilder private var action: some View {
        if server.me == nil && ShotMode.current == nil {
            Text("Connecte-toi à ton compte PadelUp pour réinitialiser tes statistiques.").font(UI.callout()).foregroundStyle(UI.muted)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                switch store.phase {
                case .done:
                    Button("Terminé") { dismiss() }.buttonStyle(PrimaryButtonStyle())
                case .purchasing, .applying, .loading:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(store.phase == .applying ? "Je remets tes compteurs à zéro…" : (store.phase == .loading ? "Chargement…" : "Paiement en cours…"))
                            .font(UI.callout()).foregroundStyle(UI.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                case .pending:
                    Text("Achat en attente de validation (contrôle parental). Tes statistiques seront remises à zéro dès qu'il sera accepté.")
                        .font(UI.callout()).foregroundStyle(UI.muted).fixedSize(horizontal: false, vertical: true)
                case .idle, .failed:
                    if case .failed(let message) = store.phase {
                        Text(message).font(UI.callout()).foregroundStyle(UI.danger).fixedSize(horizontal: false, vertical: true)
                    }
                    if store.unapplied {
                        Button("Réessayer (déjà payé)") { Task { await store.retry(server: server) } }.buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button { confirm = true } label: {
                            Text(store.priceLabel.map { "Repartir de zéro · \($0)" } ?? "Repartir de zéro")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(store.priceLabel == nil)
                        if store.priceLabel == nil && store.phase == .idle {
                            Text("L'achat n'est pas encore disponible sur l'App Store.").font(UI.caption()).foregroundStyle(UI.faint)
                        }
                    }
                }
                Text("Paiement unique par l'App Store. Rien ne se renouvelle.").font(UI.caption()).foregroundStyle(UI.faint)
            }
        }
    }
}

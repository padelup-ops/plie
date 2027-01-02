import Observation
import StoreKit
import SwiftUI

// Le Pass Rosace : l'agenda, les tâches et les notes sont gratuits ; un seul achat débloque le scan, le calendrier de
// l'iPhone, les images jointes et les échéances. Le verrou est à l'entrée : ce qui est déjà noté reste lisible, modifiable
// et sous les rappels, avec ou sans Pass.

enum Extra: String, CaseIterable, Identifiable {
    case scan, phone, images, deadlines

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .scan: return "doc.viewfinder"
        case .phone: return "calendar"
        case .images: return "photo.on.rectangle"
        case .deadlines: return "hourglass"
        }
    }

    var title: String {
        switch self {
        case .scan: return L("Scan d’un billet ou d’un document")
        case .phone: return L("Calendrier de l’iPhone")
        case .images: return L("Billets et plans en image")
        case .deadlines: return L("Échéances et contrats")
        }
    }

    var detail: String {
        switch self {
        case .scan: return L("La date et l’heure sont repérées toutes seules")
        case .phone: return L("Vos rendez-vous existants ici, ceux de Rosace dans Calendrier")
        case .images: return L("Ouverts d’un toucher depuis la liste")
        case .deadlines: return L("Avec un rappel la veille")
        }
    }
}

@Observable
final class Pass {
    static let shared = Pass()
    static let product = "com.padelup.rosace.pass"
    /// Jusqu'au 1er janvier 2027, Rosace se payait au téléchargement. Ceux qui l'ont prise avant le 3 (le temps que le
    /// nouveau prix soit partout sur l'App Store) ont tout, sans rien racheter.
    static let freeSince = Date(timeIntervalSince1970: 1_798_934_400)

    private(set) var bought: Bool
    private(set) var early: Bool
    /// Le prix tel que l'App Store le donne dans ce pays ; vide tant qu'il n'a pas répondu.
    private(set) var price: String?
    private(set) var busy = false
    var note: String?

    var owned: Bool { bought || early }

    @ObservationIgnored private let memory: UserDefaults
    @ObservationIgnored private var item: Product?
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// Captures et essais : rien n'est demandé à l'App Store.
    @ObservationIgnored private var pretending = false

    /// Ce que l'on savait la dernière fois, pour ne rien verrouiller pendant que l'App Store répond.
    init(memory: UserDefaults = .standard) {
        self.memory = memory
        bought = memory.bool(forKey: "pass.bought")
        early = memory.bool(forKey: "pass.early")
    }

    // MARK: Au lancement

    @MainActor func start() async {
        guard !pretending, updates == nil else { return }
        // Un achat fait sur un autre appareil, accepté par un parent, ou remboursé.
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let sale) = result { await sale.finish() }
                await self?.refresh()
            }
        }
        await refresh()
        await recognise()
        await load()
    }

    @MainActor func refresh() async {
        var found = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let sale) = result, sale.productID == Pass.product, sale.revocationDate == nil { found = true }
        }
        if bought != found { bought = found }
        memory.set(found, forKey: "pass.bought")
    }

    @MainActor func load() async {
        guard !pretending, item == nil else { return }
        item = try? await Product.products(for: [Pass.product]).first
        if let item { price = item.displayPrice }
    }

    /// Ceux qui ont payé l'appli à l'époque où elle était payante.
    @MainActor private func recognise(asking: Bool = false) async {
        #if !targetEnvironment(simulator)
        guard !early else { return }
        var proof = try? await AppTransaction.shared
        if proof == nil, asking { proof = try? await AppTransaction.refresh() }
        guard case .verified(let app)? = proof,
              Pass.paid(on: app.originalPurchaseDate, store: app.environment == .production) else { return }
        early = true
        memory.set(true, forKey: "pass.early")
        #endif
    }

    /// Hors de l'App Store (TestFlight, vérification d'Apple), la date d'achat est fausse : elle ne compte pas.
    static func paid(on date: Date, store: Bool) -> Bool {
        store && date < freeSince
    }

    // MARK: Acheter, retrouver

    /// Vrai si le Pass est acquis à la fin.
    @MainActor func buy() async -> Bool {
        guard !busy else { return false }
        busy = true
        note = nil
        defer { busy = false }
        if pretending { bought = true; return true }
        await load()
        guard let item else {
            note = L("L’App Store ne répond pas. Réessayez dans un moment.")
            return false
        }
        do {
            switch try await item.purchase() {
            case .success(.verified(let sale)):
                await sale.finish()
                bought = true
                memory.set(true, forKey: "pass.bought")
            case .success(.unverified):
                note = L("L’App Store n’a pas confirmé l’achat.")
            case .pending:
                note = L("Achat en attente d’un accord. Le Pass s’ouvrira tout seul.")
            default:
                break                                     // annulé : rien à dire
            }
        } catch {
            note = error.localizedDescription
        }
        return owned
    }

    @MainActor func restore() async -> Bool {
        guard !busy else { return false }
        busy = true
        note = nil
        defer { busy = false }
        if !pretending {
            try? await AppStore.sync()
            await refresh()
            await recognise(asking: true)
        }
        if !owned { note = L("Aucun achat à retrouver sur ce compte.") }
        return owned
    }

    /// Pour les captures et les essais : avec ou sans Pass, sans App Store.
    func pretend(owned: Bool) {
        pretending = true
        bought = owned
        early = false
        price = Lang.current.european ? "1,99 €" : (Lang.current == .ja ? "¥300" : "$1.99")
    }
}

// MARK: - À l'écran

/// La fenêtre du Pass. `asked` : ce que l'on voulait faire, mis en tête.
struct PassPopup: View {
    let asked: Extra?
    @Environment(UI.self) private var ui
    private let pass = Pass.shared

    var body: some View {
        VStack(spacing: 0) {
            PopupTitle(text: L("Pass Rosace"))
            FitScroller {
                VStack(alignment: .leading, spacing: 12) {
                    Text(pass.owned ? L("Tout est débloqué, pour toujours. Merci !")
                                    : L("Un seul achat, pour toujours. Ni abonnement, ni publicité."))
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(extras) { extra in
                            if extra != extras.first { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 40) }
                            line(extra)
                        }
                    }
                    .padding(.horizontal, 14)
                    .card()
                    if !pass.owned { offer }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .task { await pass.load() }
        .onAppear { pass.note = nil }
    }

    private var extras: [Extra] {
        guard let asked else { return Extra.allCases }
        return [asked] + Extra.allCases.filter { $0 != asked }
    }

    private func line(_ extra: Extra) -> some View {
        HStack(spacing: 12) {
            Image(systemName: extra.icon)
                .font(.system(size: 17))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(extra.title).font(Theme.font(15, .semibold)).foregroundStyle(Theme.ink)
                Text(extra.detail).font(Theme.font(12.5)).foregroundStyle(Theme.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if pass.owned { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.accent) }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var offer: some View {
        Text(L("L’agenda, les tâches et les notes restent gratuits, sans limite."))
            .font(Theme.font(12.5))
            .foregroundStyle(Theme.ink3)
            .fixedSize(horizontal: false, vertical: true)
        if let note = pass.note {
            Text(note)
                .font(Theme.font(13, .medium))
                .foregroundStyle(Theme.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        Tap({ Task { @MainActor in if await pass.buy() { ui.passOpened() } } }) {
            ZStack {
                if pass.busy {
                    ProgressView().tint(.white)
                } else {
                    Text(pass.price.map { LF("Débloquer pour %@", $0) } ?? L("Débloquer"))
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Capsule().fill(Theme.accent))
        }
        .disabled(pass.busy)
        Tap({ Task { @MainActor in if await pass.restore() { ui.passOpened() } } }) {
            Text(L("Retrouver mon achat"))
                .font(Theme.font(13.5, .semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
        .disabled(pass.busy)
    }
}

/// Sur un écran qui demande le Pass : une ligne qui le dit, et qui l'ouvre. Rien du tout une fois le Pass acquis.
struct PassHint: View {
    let extra: Extra
    @Environment(UI.self) private var ui
    private let pass = Pass.shared

    var body: some View {
        if !pass.owned {
            Tap({ ui.showPass(extra) }) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").font(.system(size: 12, weight: .semibold))
                    Text(L("Avec le Pass Rosace")).font(Theme.font(13.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    if let price = pass.price { Text(price).font(Theme.font(13.5, .bold)) }
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 14)
                .frame(minHeight: 42)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accentSoft))
            }
        }
    }
}

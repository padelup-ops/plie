import QuittanceData
import QuittanceEngine
import SwiftData
import SwiftUI
import UIKit

struct HomeScreen: View {
    let home: Home
    let homes: [Home]
    let select: (Home) -> Void
    let delete: (Home) -> Void

    /// Un mois d'un bail : un logement peut avoir eu plusieurs locataires.
    struct Entry: Hashable, Identifiable {
        let lease: Lease
        let month: RentPeriod
        var id: String { "\(lease.persistentModelID.hashValue)-\(month.first.iso)" }
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selection: Entry?
    @State private var today = Today.day
    @State private var sheet: Sheet?
    /// Le mois dont le papier est en train de sortir : lui seul est animé.
    @State private var printing: Entry?
    @State private var problem: String?
    @Environment(ProStore.self) private var pro
    @Environment(Reminders.self) private var reminders
    /// Le mois dont la quittance attend l'abonnement : elle s'établit dès qu'il est pris.
    @State private var waiting: Entry?
    /// Vrai entre la toute première quittance et la présentation de Quittance Pro.
    @State private var owesOffer = false

    enum Sheet: Identifiable {
        case settings, payment(Entry), document(AppDocument), paywall(PaywallReason)
        var id: String {
            switch self {
            case .settings: return "settings"
            case .payment(let entry): return "payment-\(entry.id)"
            case .document(let document): return "document-\(document.hashValue)"
            case .paywall(let reason): return "paywall-\(reason.id)"
            }
        }
    }

    private var entries: [Entry] {
        home.leases.flatMap { lease in lease.shownMonths(upTo: today).map { Entry(lease: lease, month: $0) } }
            .sorted { ($0.month, $0.lease.start) > ($1.month, $1.lease.start) }
    }

    private var current: Entry? { selection ?? entries.first }

    /// La version gratuite montre les trois derniers mois. Un mois qui a déjà son document reste toujours visible.
    private var visibleEntries: [Entry] {
        pro.isPro ? entries : entries.enumerated().filter { $0.offset < 3 || document($0.element) != nil }.map(\.element)
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header.id("top")
                    if let current {
                        MonthPanel(
                            entry: current, document: document(current), today: today, isPrinting: printing == current,
                            move: { selection = Entry(lease: current.lease, month: $0) },
                            openPayment: { sheet = .payment(current) },
                            openDocument: { sheet = .document($0) },
                            redo: { issue(current) },
                            cancel: { withAnimation { current.lease.cancelLastPayment(for: current.month) } })
                    }
                    MonthList(
                        entries: visibleEntries, hidden: entries.count - visibleEntries.count, selected: current, today: today,
                        select: { entry in
                            selection = entry
                            withAnimation { scroll.scrollTo("top", anchor: .top) }
                        },
                        showAll: { sheet = .paywall(.history) })
                    if !pro.isPro { freeNote }
                }
                .column()
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.ground)
        .safeAreaInset(edge: .bottom) { if let current { primaryAction(current) } }
        .alert("Le document n’a pas pu être établi", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .onChange(of: selection) { printing = nil }
        .onChange(of: scenePhase) { _, phase in
            // L'app rouverte le lendemain ou le mois suivant revient au mois en cours.
            guard phase == .active else { return }
            Task { await pro.refresh() }
            if today.month != Today.day.month || today.year != Today.day.year { selection = nil }
            today = Today.day
        }
        .sheet(item: $sheet, onDismiss: resume) { sheet in
            switch sheet {
            case .settings: SettingsScreen(home: home, homes: homes, select: select, delete: delete)
            case .payment(let entry):
                PaymentSheet(lease: entry.lease, month: entry.month, today: today) {
                    self.sheet = nil
                    withAnimation(reduceMotion ? nil : .paper) { issue(entry) }
                }
            case .document(let document): DocumentScreen(document: document)
            case .paywall(let reason): PaywallScreen(reason: reason)
            }
        }
        .task(id: owesOffer) { await presentOffer() }
        .onChange(of: reminders.opened, initial: true) { _, id in
            // Un rappel touché ouvre son mois, quel que soit l'écran où l'on était.
            guard let id, let lease = home.leases.first(where: { $0.month(ofReminder: id) != nil }), let month = lease.month(ofReminder: id)
            else { return }
            sheet = nil
            selection = Entry(lease: lease, month: month)
            reminders.opened = nil
        }
        #if DEBUG
        .onAppear { openForShot() }
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            if homes.count > 1 {
                Menu {
                    ForEach(homes) { other in Button(other.address.oneLine) { select(other) } }
                } label: { Plaque(address: home.address) }
                .accessibilityLabel("Changer de logement")
            } else {
                Plaque(address: home.address)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(home.address.lines.first ?? "").font(.headline).foregroundStyle(Theme.ink)
                Text((current?.lease.tenants ?? []).frenchList).font(.subheadline).foregroundStyle(Theme.softInk)
            }
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill").font(.title3).foregroundStyle(Theme.softInk).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Réglages")
        }
    }

    /// L'action du moment, sous le pouce : glisser tant qu'il manque de l'argent, envoyer ensuite. Le papier sort au-dessus.
    @ViewBuilder
    private func primaryAction(_ entry: Entry) -> some View {
        if entry.lease.due(for: entry.month) != nil {
            let settlement = entry.lease.settlement(for: entry.month)
            ZStack {
                switch settlement {
                case .unpaid: SlideToConfirm(title: "Glisser : loyer reçu") { receive(entry) }
                case .partial: SlideToConfirm(title: "Glisser : le reste est reçu") { receive(entry) }
                case .paid:
                    if let document = document(entry), !document.isReceipt {
                        SendButton(document: document)
                    } else {
                        // Le loyer est noté, mais la quittance n'a pas encore pu être établie.
                        Button("Établir la quittance") { issue(entry) }.buttonStyle(FilledButtonStyle())
                    }
                }
            }
            .animation(.snappy(duration: 0.4 * Motion.pace), value: settlement)
            .column()
            .padding(.vertical, 12)
            .background(Theme.ground)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
        }
    }

    private func document(_ entry: Entry) -> AppDocument? {
        entry.lease.latestDocument(for: entry.month).flatMap(AppDocument.init)
    }

    private func receive(_ entry: Entry) -> Bool {
        // Le carnet descend au rythme du papier qui sort.
        withAnimation(reduceMotion ? nil : .paper) {
            do {
                try entry.lease.receive(on: today, for: entry.month)
                issue(entry)
                if case .paid = entry.lease.settlement(for: entry.month) { return true }
                return false
            } catch {
                problem = message(for: error)
                return false
            }
        }
    }

    private func issue(_ entry: Entry) {
        let key = entry.lease.quotaKey(for: entry.month)
        // Un reçu de paiement partiel est toujours gratuit : seul un mois soldé passe par le compteur.
        if case .paid = entry.lease.settlement(for: entry.month), !pro.allowsQuittance(key) {
            try? entry.lease.modelContext?.save()
            waiting = entry
            sheet = .paywall(.limit)
            return
        }
        do {
            printing = entry
            let issued = try entry.lease.issueDocument(for: entry.month, on: today)
            try entry.lease.modelContext?.save()
            if issued.kind == .quittance, pro.countQuittance(key), !pro.isPro { owesOffer = true }
        } catch {
            printing = nil
            problem = message(for: error)
        }
    }

    /// L'abonnement vient d'être pris : la quittance qui l'attendait sort.
    private func resume() {
        guard sheet == nil, let entry = waiting else { return }
        waiting = nil
        if pro.isPro { withAnimation(reduceMotion ? nil : .paper) { issue(entry) } }
    }

    /// Après la première quittance : l'offre laisse le papier sortir, et attend que la feuille de partage soit refermée.
    private func presentOffer() async {
        guard owesOffer else { return }
        repeat { try? await Task.sleep(for: .seconds(3)) } while !Task.isCancelled && (sheet != nil || UIApplication.shared.isPresenting)
        guard !Task.isCancelled else { return }
        if !pro.isPro { sheet = .paywall(.firstReceipt) }
        owesOffer = false
    }

    private var freeNote: some View {
        Button { sheet = .paywall(.offer) } label: {
            HStack {
                Text(pro.quota.leftText).foregroundStyle(Theme.softInk)
                Spacer(minLength: 8)
                Text("Voir Pro").fontWeight(.semibold).foregroundStyle(Theme.accent)
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, -14)
    }

    #if DEBUG
    private func openForShot() {
        guard let entry = entries.first else { return }
        switch Shot.requested {
        case .versement: sheet = .payment(entry)
        case .reglages, .revision, .bail, .rappel: sheet = .settings
        case .paywall: sheet = .paywall(.firstReceipt)
        case .document: sheet = document(entry).map(Sheet.document)
        default: break
        }
    }
    #endif
}

extension FreeQuota {
    var leftText: String {
        switch left {
        case 0: return "Vos trois quittances gratuites sont utilisées"
        case 1: return "Il vous reste une quittance gratuite"
        default: return "Il vous reste \(left) quittances gratuites"
        }
    }
}

private extension UIApplication {
    /// Une feuille est ouverte par-dessus l'app : le partage, un menu, une alerte.
    var isPresenting: Bool {
        connectedScenes.contains { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil }
    }
}

/// Le mois choisi : ce qui est attendu, puis le document une fois le loyer reçu.
private struct MonthPanel: View {
    let entry: HomeScreen.Entry
    let document: AppDocument?
    let today: Day
    let isPrinting: Bool
    let move: (RentPeriod) -> Void
    let openPayment: () -> Void
    let openDocument: (AppDocument) -> Void
    let redo: () -> Void
    let cancel: () -> Void

    private var lease: Lease { entry.lease }
    private var month: RentPeriod { entry.month }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            monthSwitcher
            if let due = lease.due(for: month) {
                AmountBlock(due: due, settlement: lease.settlement(for: month), dueDate: lease.dueDate(for: month), today: today)
                    .padding(.top, 14)
                PrinterSlot().padding(.top, 22).zIndex(1)
                if let document {
                    PrintedPaper(document: document, printing: isPrinting) { openDocument(document) }
                        .id(document)
                        .padding(.top, -6)
                        .padding(.horizontal, 10)
                        .transition(.identity)
                        // Le papier passe devant le bouton qui s'efface.
                        .zIndex(0.5)
                }
                otherActions.padding(.top, 20)
            } else {
                Text("Le logement n’était pas loué ce mois-là.").foregroundStyle(Theme.softInk).padding(.top, 14)
            }
        }
    }

    private var monthSwitcher: some View {
        HStack(spacing: 0) {
            Text(month.title).font(.plate(.largeTitle)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            arrow("chevron.left", "Mois précédent", to: month.previous, enabled: month.previous.last >= lease.start)
            // Un mois d'avance, pour le loyer payé avant le premier du mois.
            arrow("chevron.right", "Mois suivant", to: month.next, enabled: month <= RentPeriod(containing: today))
        }
    }

    private func arrow(_ symbol: String, _ label: String, to target: RentPeriod, enabled: Bool) -> some View {
        Button { move(target) } label: {
            Image(systemName: symbol).font(.body.weight(.bold)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .foregroundStyle(Theme.accent)
        .opacity(enabled ? 1 : 0.25)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// Ce qui n'est pas l'action du moment, laquelle est en bas de l'écran.
    private var otherActions: some View {
        VStack(spacing: 10) {
            switch lease.settlement(for: month) {
            case .unpaid:
                Button("Paiement partiel ou autre date", action: openPayment).buttonStyle(QuietButtonStyle())
            case .partial:
                if let document { SendButton(document: document, filled: false) }
                Button("Noter un autre montant", action: openPayment).buttonStyle(QuietButtonStyle())
                corrections
            case .paid:
                corrections
            }
        }
    }

    private var corrections: some View {
        Menu {
            Button("Refaire avec les informations actuelles", systemImage: "arrow.clockwise", action: redo)
            Button("Annuler le dernier versement", systemImage: "arrow.uturn.backward", role: .destructive, action: cancel)
        } label: {
            Text("Corriger").font(.headline).foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

extension RentPeriod {
    /// « Décembre 2026 », pour un titre.
    var title: String { monthText.prefix(1).uppercased() + monthText.dropFirst() }
}

/// Une phrase qui dit quoi faire, pour chaque raison de ne pas établir un document.
func message(for error: Error) -> String {
    switch error {
    case RentDocument.Problem.missing(let fields):
        let names = fields.map { field -> String in
            switch field {
            case .landlord: return "le nom du bailleur"
            case .landlordAddress: return "l’adresse du bailleur"
            case .tenants: return "le nom du locataire"
            case .home: return "l’adresse du logement"
            case .rent: return "le montant du loyer"
            case .issuedIn: return "la ville du bailleur"
            }
        }
        return "Il manque \(names.frenchList). Complétez dans les réglages, puis recommencez."
    case RentDocument.Problem.issuedBeforePayment(let day):
        return "Le paiement est daté du \(day.text). Le document pourra être établi à partir de ce jour-là."
    case RentDocument.Problem.nothingPaid:
        return "Aucun versement du locataire n’est noté pour ce mois."
    case RevisionLetter.Problem.retroactive(let earliest):
        return "Une révision n’est pas rétroactive : le nouveau loyer peut s’appliquer à partir du \(earliest.text)."
    default:
        return "Le logement ou le bail est incomplet. Vérifiez-le dans les réglages."
    }
}

/// Le montant du mois, et où il en est.
private struct AmountBlock: View {
    let due: RentDue
    let settlement: Settlement
    let dueDate: Day
    let today: Day
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 60

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(amount.text)
                .font(.plate(size: size))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(.default, value: amount)
            Text(status).font(.headline).foregroundStyle(statusColor).animation(.snappy(duration: 0.3 * Motion.pace), value: status)
            Text(detail).font(.subheadline).foregroundStyle(Theme.softInk)
        }
        .accessibilityElement(children: .combine)
    }

    private var amount: Money {
        if case .partial(_, let remaining) = settlement { return remaining }
        return due.tenantShare
    }

    private var status: String {
        switch settlement {
        case .paid(let day, let surplus):
            let paid = day.map { "Reçu le \($0.text)" } ?? "Réglé par l’aide au logement"
            return surplus > .zero ? "\(paid), \(surplus.text) en trop" : paid
        case .partial(let paid, _): return "Reste dû, après \(paid.text) reçus"
        case .unpaid:
            if dueDate == today { return "Attendu aujourd’hui" }
            return dueDate < today ? "Attendu depuis le \(dueDate.text)" : "Attendu le \(dueDate.text)"
        }
    }

    private var statusColor: Color {
        switch settlement {
        case .paid: return Theme.paid
        case .partial: return Theme.late
        case .unpaid: return dueDate < today ? Theme.late : Theme.ink
        }
    }

    private var detail: String {
        var text = "Loyer \(due.rent.text)"
        if due.charges > .zero { text += ", charges \(due.charges.text)" }
        if due.housingAid > .zero { text += ", aide au logement déduite \(due.housingAid.text)" }
        if !due.period.isFullMonth { text += ", au prorata \(due.period.rangeText)" }
        return text
    }
}

/// Les mois suivis, comme les souches d'un carnet.
private struct MonthList: View {
    let entries: [HomeScreen.Entry]
    /// Les mois plus anciens que la version gratuite ne montre pas.
    let hidden: Int
    let selected: HomeScreen.Entry?
    let today: Day
    let select: (HomeScreen.Entry) -> Void
    let showAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Carnet").font(.plate(.title2)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(entries) { entry in
                    Button { select(entry) } label: { row(entry) }.buttonStyle(.plain)
                    if entry != entries.last || hidden > 0 { Divider().overlay(Theme.line).padding(.leading, 44) }
                }
                if hidden > 0 {
                    Button(hidden == 1 ? "Voir le mois plus ancien" : "Voir les \(hidden) mois plus anciens", action: showAll)
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
        }
    }

    private func row(_ entry: HomeScreen.Entry) -> some View {
        let settlement = entry.lease.settlement(for: entry.month)
        return HStack(spacing: 12) {
            stub(settlement)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.month.title).font(.body.weight(entry == selected ? .bold : .regular))
                    .foregroundStyle(Theme.ink)
                Text(label(settlement, entry)).font(.subheadline).foregroundStyle(Theme.softInk)
            }
            Spacer(minLength: 8)
            if let due = entry.lease.due(for: entry.month) {
                Text(due.tenantShare.text).font(.body).monospacedDigit().foregroundStyle(Theme.ink)
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(entry == selected ? .isSelected : [])
    }

    /// Un petit feuillet : blanc pour une quittance, jaune pour un reçu, vide en attente.
    private func stub(_ settlement: Settlement) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2)
        return ZStack {
            switch settlement {
            case .paid: shape.fill(Color.white)
            case .partial: shape.fill(Theme.yellowPaper)
            case .unpaid: shape.fill(.clear)
            }
            if case .unpaid = settlement {
                shape.strokeBorder(Theme.softInk, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            } else {
                shape.strokeBorder(Theme.line, lineWidth: 1)
                Image(systemName: isPaid(settlement) ? "checkmark" : "ellipsis")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(Color(red: 0.07, green: 0.09, blue: 0.11))
            }
        }
        .frame(width: 18, height: 25)
        // Quand le carnet descend, l'ancien feuillet part avec sa ligne au lieu de s'effacer sur place.
        .geometryGroup()
        .accessibilityHidden(true)
    }

    private func isPaid(_ settlement: Settlement) -> Bool {
        if case .paid = settlement { return true }
        return false
    }

    private func label(_ settlement: Settlement, _ entry: HomeScreen.Entry) -> String {
        switch settlement {
        case .paid: return entry.lease.latestDocument(for: entry.month)?.kind == .quittance ? "Quittance" : "Reçu, quittance à établir"
        case .partial(_, let remaining): return "Reçu partiel, reste \(remaining.text)"
        case .unpaid: return entry.lease.dueDate(for: entry.month) < today ? "En retard" : "En attente"
        }
    }
}

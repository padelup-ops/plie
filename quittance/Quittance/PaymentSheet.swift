import QuittanceData
import QuittanceEngine
import SwiftUI

/// Un versement d'un autre montant ou d'un autre jour. L'écran dit d'avance quel document il donnera.
struct PaymentSheet: View {
    let lease: Lease
    let month: RentPeriod
    let today: Day
    /// Appelé juste avant que le document soit établi, pour que l'accueil le montre en train de sortir.
    let willIssue: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var date = Date()
    @State private var aid = ""
    @State private var problem: String?
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 56

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Versé par le locataire").font(.subheadline).foregroundStyle(Theme.softInk)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("0", text: $amount)
                                .keyboardType(.decimalPad)
                                .focused($focused)
                                .fixedSize(horizontal: amount.count < 9, vertical: false)
                                .accessibilityLabel("Montant versé, en euros")
                            Text("€").foregroundStyle(Theme.softInk).accessibilityHidden(true)
                        }
                        .font(.plate(size: size))
                        .foregroundStyle(Theme.ink)
                    }
                    outcome
                    FieldGroup {
                        FormRow("Reçu le") {
                            DatePicker("Reçu le", selection: $date, in: ...today.date(), displayedComponents: .date)
                        }
                        FieldDivider()
                        AmountField("Aide au logement versée au bailleur ce mois-ci", text: $aid)
                    }
                }
                .column()
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ground)
            .safeAreaInset(edge: .bottom) {
                Button(button, action: save)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(typed == nil || typedAid == nil)
                    .column()
                    .padding(.vertical, 12)
                    .background(Theme.ground)
            }
            .navigationTitle(month.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
            .alert("Le versement n’a pas été noté", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
        .tint(Theme.accent)
        .onAppear {
            date = today.date()
            aid = lease.due(for: month)?.housingAid.typed ?? ""
            focused = true
            #if DEBUG
            if Shot.requested == .versement { amount = "300" }
            #endif
        }
    }

    private var typed: Money? { Money(typed: amount).flatMap { $0 > .zero ? $0 : nil } }
    private var typedAid: Money? { aid.isEmpty ? .zero : Money(typed: aid) }

    /// Où en sera le mois après ce versement.
    private var after: Settlement? {
        guard let typed, let typedAid, let due = lease.due(for: month)?.with(housingAid: typedAid) else { return nil }
        let before = lease.record(for: month)?.payments.map(\.payment) ?? []
        return Settlement(due: due, payments: before + [Payment(day: Day(date), amount: typed)])
    }

    private var button: String {
        if case .paid = after { return "Établir la quittance" }
        return "Établir le reçu"
    }

    @ViewBuilder private var outcome: some View {
        let (text, color): (String, Color) = {
            switch after {
            case .paid(_, let surplus) where surplus > .zero:
                return ("Le mois est soldé, avec \(surplus.text) en trop : ce sera une quittance.", .white)
            case .paid: return ("Le mois est soldé : ce sera une quittance.", .white)
            case .partial(_, let remaining): return ("Il restera \(remaining.text) à payer : ce sera un reçu.", Theme.yellowPaper)
            case .unpaid, nil:
                let left = lease.due(for: month).map { $0.with(housingAid: typedAid ?? $0.housingAid).tenantShare.text } ?? ""
                return ("Le locataire doit \(left) pour ce mois.", Theme.surface)
            }
        }()
        let onPaper = color != Theme.surface
        Text(text)
            .font(.headline)
            .foregroundStyle(onPaper ? Color(red: 0.07, green: 0.09, blue: 0.11) : Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(color, in: .rect(cornerRadius: 4))
            .animation(.default, value: text)
    }

    private func save() {
        guard let typed, let typedAid else { return }
        do {
            if typedAid != lease.due(for: month)?.housingAid { try lease.setHousingAid(typedAid, for: month) }
            try lease.receive(typed, on: Day(date), for: month)
        } catch {
            problem = message(for: error)
            return
        }
        // Le versement est noté. S'il manque une information, l'accueil proposera d'établir le document ensuite.
        withAnimation(.paper) {
            willIssue()
            _ = try? lease.issueDocument(for: month, on: max(today, Day(date)))
        }
        try? lease.modelContext?.save()
        dismiss()
    }
}

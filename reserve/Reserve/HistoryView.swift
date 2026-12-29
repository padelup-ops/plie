import ReserveEngine
import SwiftData
import SwiftUI

struct HistoryView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.today) private var today
    @Query(sort: Income.newestFirst) private var incomes: [Income]
    @State private var edited: Income?
    @State private var isAdding = false
    @State private var paywall: PaywallReason?
    @State private var isExporting = Demo.screen == "export"
    /// Un seuil vient d'être passé : montré une fois la saisie refermée.
    @State private var pendingAlert: ThresholdAlert?
    @State private var alert: ThresholdAlert?

    /// Un trimestre et ses mois, du plus récent au plus ancien.
    private struct Quarter: Identifiable {
        let id: Day
        let total: Money
        let months: [Month]
    }

    private struct Month: Identifiable {
        let id: Day
        let split: Split
        let incomes: [Income]
    }

    var body: some View {
        let engine = preferences.engine
        NavigationStack {
            Group {
                if incomes.isEmpty {
                    empty
                } else {
                    list(engine)
                }
            }
            .background(Theme.background)
            .navigationTitle("Historique")
            .toolbarTitleDisplayMode(.inlineLarge)
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .toolbar {
                if !incomes.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Exporter", systemImage: "square.and.arrow.up") {
                            if store.isPro { isExporting = true } else { paywall = .export }
                        }
                    }
                }
            }
            .sheet(isPresented: $isExporting) { ExportView() }
            .sheet(item: $edited, onDismiss: { alert = pendingAlert }) { income in
                IncomeEditor(income: income) { pendingAlert = $0.alert }
            }
            .sheet(isPresented: $isAdding, onDismiss: { alert = pendingAlert }) {
                IncomeEditor(income: nil) { pendingAlert = $0.alert }
            }
            .sheet(item: $alert, onDismiss: { pendingAlert = nil }) { ThresholdAlertView(alert: $0) }
        }
    }

    private var empty: some View {
        ScrollView {
            VStack(spacing: 16) {
                WaitingCoin().padding(.bottom, 8)
                Text("Aucun encaissement")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Tes encaissements seront rangés ici, mois par mois, avec le montant à déclarer.")
                    .foregroundStyle(Theme.secondary)
                Button("Ajouter un encaissement") { isAdding = true }.buttonStyle(MainButtonStyle()).padding(.top, 8)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: Theme.maxWidth)
            .containerRelativeFrame([.horizontal, .vertical])
        }
    }

    private func list(_ engine: Engine) -> some View {
        List {
            declarations(engine)
            ForEach(quarters(engine)) { quarter in
                Section {
                    ValueRow(value: Fmt.euros(quarter.total), bold: true) { Text(Fmt.quarter(quarter.id)).fontWeight(.semibold) }
                        .accessibilityIdentifier("trimestre")
                }
                .listRowBackground(Theme.card)
                ForEach(quarter.months) { month in
                    Section {
                        ForEach(month.incomes) { row($0, engine) }
                    } header: {
                        ValueRow(value: Fmt.euros(month.split.amount), bold: true) { Text(Fmt.monthAndYear(month.id).capitalizedFirst) }
                            .font(.subheadline)
                            .foregroundStyle(Color.primary)
                            .textCase(nil)
                    } footer: {
                        Text("\(Fmt.euros(month.split.setAside)) à mettre de côté").foregroundStyle(Theme.secondary)
                    }
                    .listRowBackground(Theme.card)
                }
            }
            if !locked.isEmpty { older }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: L'historique gratuit

    private var historyStart: Day { FreePlan.historyStart(today: today) }
    /// Sans Pro, les mois plus anciens restent enregistrés et comptent dans les seuils ; seule leur liste est repliée.
    private var locked: [Income] { store.isPro ? [] : incomes.filter { $0.day < historyStart } }

    private var older: some View {
        Section {
            Button { paywall = .history } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Avant \(Fmt.monthAndYear(historyStart))")
                        Text("\(locked.count) encaissement\(locked.count > 1 ? "s" : "") plus ancien\(locked.count > 1 ? "s" : "")")
                            .font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    ProTag()
                }
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("anciens")
        }
        .listRowBackground(Theme.card)
    }

    /// Ce qu'il faut recopier sur le site de l'URSSAF : la période à déclarer, et celle en cours.
    private func declarations(_ engine: Engine) -> some View {
        let next = engine.nextDeclaration(from: today)
        let current = Period(containing: today, frequency: engine.profile.frequency)
        return Section {
            if next != current { declaration(next, "Au plus tard le \(Fmt.longDay(next.due))", engine) }
            declaration(current, "Période en cours, à déclarer pour le \(Fmt.longDay(current.due))", engine)
        } header: {
            SectionTitle("Chiffre d'affaires à déclarer")
        }
        .listRowBackground(Theme.card)
    }

    @ViewBuilder
    private func declaration(_ period: Period, _ detail: String, _ engine: Engine) -> some View {
        let turnover = engine.turnover(incomes.map { $0.receipt(for: preferences.profile) }, in: period)
        VStack(alignment: .leading, spacing: 6) {
            ValueRow(value: Fmt.turnover(turnover), bold: !turnover.isEmpty) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.period(period, engine.profile.frequency).capitalizedFirst).fontWeight(.medium)
                    Text(detail).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            // En activité mixte, l'URSSAF demande un montant par type.
            if turnover.count > 1 {
                ForEach(Activity.allCases.filter { turnover[$0] != nil }, id: \.self) { activity in
                    ValueRow(value: Fmt.euros(turnover[activity] ?? .zero)) { Text(activity.name) }
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }

    private func row(_ income: Income, _ engine: Engine) -> some View {
        let split = engine.split(income.receipt(for: preferences.profile))
        return Button { edited = income } label: {
            ValueRow(value: Fmt.euros(income.amount)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(income.label.isEmpty ? "Encaissement" : income.label)
                    Text(detail(income, split)).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            .foregroundStyle(Color.primary)
            .contentShape(Rectangle())
        }
        .accessibilityHint("Touche pour modifier")
        .accessibilityIdentifier("encaissement")
        .swipeActions(allowsFullSwipe: false) {
            Button("Supprimer", systemImage: "trash", role: .destructive) {
                context.delete(income)
                try? context.save()
            }
        }
    }

    private func detail(_ income: Income, _ split: Split) -> String {
        var parts = [Fmt.shortDay(income.day)]
        if let activity = income.activity { parts.append(activity.name) }
        parts.append("\(Fmt.euros(split.setAside)) de côté")
        return parts.joined(separator: " · ")
    }

    private func quarters(_ engine: Engine) -> [Quarter] {
        let shown = store.isPro ? incomes : incomes.filter { $0.day >= historyStart }
        let byMonth = Dictionary(grouping: shown) { Day.firstDay(ofMonth: $0.day.month, year: $0.day.year) }
        let months = byMonth.map { first, incomes in
            Month(id: first, split: engine.split(incomes.map { $0.receipt(for: preferences.profile) }), incomes: incomes)
        }
        let byQuarter = Dictionary(grouping: months) { Period(containing: $0.id, frequency: .quarterly).first }
        return byQuarter
            .map { first, months in
                Quarter(id: first, total: months.map(\.split.amount).reduce(.zero, +), months: months.sorted { $0.id > $1.id })
            }
            .sorted { $0.id > $1.id }
    }
}

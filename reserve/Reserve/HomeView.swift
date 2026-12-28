import ReserveEngine
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(\.today) private var today
    @Query(sort: Income.newestFirst) private var incomes: [Income]
    @State private var isAdding = Demo.opensEditor

    var body: some View {
        let engine = preferences.engine
        let receipts = incomes.map { $0.receipt(for: preferences.profile) }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if receipts.isEmpty {
                        WelcomeCard(engine: engine, today: today)
                    } else {
                        MonthCard(receipts: receipts, engine: engine, today: today)
                    }
                    DeadlineCard(receipts: receipts, engine: engine, today: today)
                    GaugesCard(receipts: receipts, engine: engine, today: today)
                    Disclaimer().padding(.horizontal, 4).padding(.top, 4)
                }
                .frame(maxWidth: Theme.maxWidth)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(Demo.showsBottom ? .bottom : nil)
            .background(Theme.background)
            .navigationTitle(Fmt.monthAndYear(today).capitalizedFirst)
            .toolbarTitleDisplayMode(.inlineLarge)
            .safeAreaInset(edge: .bottom) {
                Button { isAdding = true } label: {
                    Label("Encaissement", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(MainButtonStyle())
                .accessibilityLabel("Ajouter un encaissement")
                .accessibilityIdentifier("ajouter")
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            .sheet(isPresented: $isAdding) { IncomeEditor(income: nil) }
        }
    }
}

/// Le mois en cours : ce qui part, ce qui reste.
private struct MonthCard: View {
    let receipts: [Receipt]
    let engine: Engine
    let today: Day
    @State private var showsDetail = false

    var body: some View {
        let month = Period(containing: today, frequency: .monthly)
        let split = engine.split(receipts.filter { month.contains($0.day) })
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("À mettre de côté ce mois-ci").font(.headline)
                BigAmount(split.setAside, size: 64, color: Theme.aside)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("À mettre de côté ce mois-ci : \(Fmt.euros(split.setAside))")
            .accessibilityIdentifier("mettre-de-cote")

            SplitBar(split: split)

            VStack(alignment: .leading, spacing: 0) {
                Text("Vraiment à toi").font(.headline)
                BigAmount(split.yours, size: 38, color: Theme.yours)
                Text(yoursNote(split)).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Vraiment à toi : \(Fmt.euros(split.yours)), \(yoursNote(split))")
            .accessibilityIdentifier("vraiment-a-toi")

            if split.amount > .zero {
                DisclosureGroup("Voir le détail", isExpanded: $showsDetail) {
                    Breakdown(split: split, engine: engine).padding(.top, 10)
                }
                .font(.subheadline)
            }
        }
    }

    private func yoursNote(_ split: Split) -> String {
        guard split.amount > .zero else { return "Rien encaissé en \(Fmt.month(today)) pour l'instant" }
        let base = "sur \(Fmt.euros(split.amount)) encaissés"
        return engine.profile.paysIncomeTaxAtSource ? base : base + ", avant impôt sur le revenu"
    }
}

/// Le tout premier lancement : montrer ce que l'app va faire, avec les vrais taux de l'utilisateur.
private struct WelcomeCard: View {
    let engine: Engine
    let today: Day

    var body: some View {
        let split = engine.split(Receipt(amount: Money(euros: 1000), day: today, activity: engine.profile.activity))
        Card {
            Text("Exemple avec ton activité").font(.subheadline).foregroundStyle(Theme.secondary)
            PromiseText(split: split, start: "Sur")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            SplitBar(split: split)
            Text("Note ton premier encaissement pour voir ta vraie part.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
        .accessibilityIdentifier("bienvenue")
    }
}

/// « Sur ces 1 000 €, mets 258 € de côté, il te reste 742 € vraiment à toi. »
struct PromiseText: View {
    let split: Split
    /// « Sur ces » pour un encaissement réel, « Sur » pour un exemple.
    let start: String

    var body: some View {
        let aside = Text(Fmt.euros(split.setAside)).foregroundStyle(Theme.aside)
        let yours = Text(Fmt.euros(split.yours)).foregroundStyle(Theme.yours)
        Text("\(start) \(Fmt.euros(split.amount)), mets \(aside) de côté, il te reste \(yours) vraiment à toi.")
    }
}

/// La prochaine déclaration, avec son compte à rebours et le montant à déclarer.
private struct DeadlineCard: View {
    let receipts: [Receipt]
    let engine: Engine
    let today: Day

    var body: some View {
        let period = engine.nextDeclaration(from: today)
        let days = today.days(until: period.due)
        let turnover = engine.turnover(receipts, in: period)
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("Prochaine déclaration").font(.subheadline).foregroundStyle(Theme.secondary)
                Text(Fmt.countdown(days))
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(days <= 7 ? Theme.near : Color.primary)
                Text("Au plus tard le \(Fmt.longDay(period.due))")
            }
            .accessibilityElement(children: .combine)
            Divider()
            ValueRow(value: Fmt.turnover(turnover), bold: !turnover.isEmpty) {
                Text("Chiffre d'affaires \(periodName(period))" + (period.contains(today) ? ", pour l'instant" : ""))
            }
            if engine.isFirstDeadlineUncertain(for: period) {
                Text("Nouvelle activité : ta première échéance peut être plus tardive. Vérifie-la sur ton compte URSSAF.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private func periodName(_ period: Period) -> String {
        engine.profile.frequency == .monthly ? Fmt.of(Fmt.month(period.first)) : "du \(Fmt.quarter(period.first))"
    }
}

/// Le plafond micro et la franchise de TVA de l'année.
private struct GaugesCard: View {
    let receipts: [Receipt]
    let engine: Engine
    let today: Day

    var body: some View {
        let ceiling = engine.gauges(.microCeiling, receipts: receipts, year: today.year)
        let vat = engine.gauges(.vatExemption, receipts: receipts, year: today.year)
        Card {
            Text("Tes seuils \(String(today.year))").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(ceiling + vat, id: \.self) { gauge in
                GaugeRow(gauge: gauge, showsScope: ceiling.count > 1)
            }
            if let days = ceiling.first?.proratedDays {
                Text("Année de création : seuils réduits à \(days) jour\(days > 1 ? "s" : "") d'activité.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
    }
}

private struct GaugeRow: View {
    let gauge: ThresholdGauge
    /// En activité mixte, deux jauges par seuil : préciser ce que chacune compte.
    let showsScope: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ValueRow(value: Fmt.percent(gauge.ratio), bold: true) { Text(title) }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    if gauge.used > .zero {
                        Capsule().fill(gauge.level.color).frame(width: max(10, geometry.size.width * min(gauge.ratio, 1)))
                    }
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            Text("\(Fmt.euros(gauge.used)) sur \(Fmt.euros(gauge.limit))").font(.subheadline).foregroundStyle(Theme.secondary)
            if let message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(gauge.level.color)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        let name = gauge.kind == .microCeiling ? "Plafond micro" : "Franchise de TVA"
        guard showsScope else { return name }
        return name + (gauge.scope == .services ? ", services" : ", total")
    }

    private var message: String? {
        switch gauge.level {
        case .calm: return nil
        case .near: return "Plus que \(Fmt.euros(gauge.remaining)) avant le seuil"
        case .reached: return "Seuil atteint"
        case .raisedExceeded: return "Seuil majoré dépassé (\(Fmt.euros(gauge.raisedLimit ?? gauge.limit)))"
        }
    }
}

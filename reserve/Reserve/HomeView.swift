import ReserveEngine
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(Store.self) private var store
    @Environment(\.today) private var today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: Income.newestFirst) private var incomes: [Income]
    @State private var isAdding = Demo.opensEditor
    /// Le mois affiché, compté à partir du mois en cours : 0, -1, -2…
    @State private var offset = 0
    /// L'encaissement qui vient d'être ajouté, confirmé quelques secondes en haut de l'écran.
    @State private var added: Split?
    @State private var paywall: PaywallReason?
    /// Un seuil vient d'être passé : montré une fois la saisie refermée.
    @State private var pendingAlert: ThresholdAlert?
    @State private var alert = Demo.alert

    var body: some View {
        let engine = preferences.engine
        let receipts = incomes.map { $0.receipt(for: preferences.profile) }
        let month = Period(containing: Day.firstDay(ofMonth: today.month + offset, year: today.year), frequency: .monthly)
        let split = engine.split(receipts.filter { month.contains($0.day) })
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if receipts.isEmpty {
                        WelcomeCard(engine: engine, today: today)
                    } else {
                        MonthSplit(split: split, engine: engine, month: month, isCurrent: offset == 0)
                            .contentShape(Rectangle())
                            .simultaneousGesture(swipe(receipts))
                    }
                    DeadlineCard(receipts: receipts, engine: engine, today: today)
                    GaugesCard(receipts: receipts, engine: engine, today: today)
                    Disclaimer().padding(.horizontal, 4).padding(.top, 4)
                }
                .frame(maxWidth: Theme.maxWidth)
                .padding(16)
                .frame(maxWidth: .infinity)
                .animation(reduceMotion ? nil : .snappy(duration: 0.45), value: split)
            }
            .defaultScrollAnchor(Demo.showsBottom ? .bottom : nil)
            .background(Theme.background)
            .navigationTitle(Fmt.monthAndYear(month.first).capitalizedFirst)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !receipts.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        // Au bout de l'historique gratuit, la flèche mène à l'abonnement ; glisser s'arrête simplement là.
                        Button("Mois précédent", systemImage: "chevron.left") {
                            if offset > oldest(receipts) { move(-1, receipts) } else { paywall = .history }
                        }
                        .disabled(offset <= monthOffset(receipts.map(\.day).min() ?? today))
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Mois suivant", systemImage: "chevron.right") { move(1, receipts) }
                            .disabled(offset == 0)
                    }
                }
            }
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
            .overlay(alignment: .top) { banner }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $isAdding, onDismiss: { alert = pendingAlert }) {
                IncomeEditor(income: nil) { saved in
                    confirm(saved.split, saved.day)
                    pendingAlert = saved.alert
                }
            }
            .sheet(item: $alert, onDismiss: { pendingAlert = nil }) { ThresholdAlertView(alert: $0) }
        }
    }

    // MARK: D'un mois à l'autre

    /// Le mois d'un jour, compté à partir du mois en cours.
    private func monthOffset(_ day: Day) -> Int { min(0, (day.year - today.year) * 12 + day.month - today.month) }

    /// Le mois le plus ancien à montrer : le premier encaissement, ou le début de l'historique gratuit.
    private func oldest(_ receipts: [Receipt]) -> Int {
        let first = monthOffset(receipts.map(\.day).min() ?? today)
        return store.isPro ? first : max(first, monthOffset(FreePlan.historyStart(today: today)))
    }

    private func move(_ step: Int, _ receipts: [Receipt]) {
        offset = min(0, max(oldest(receipts), offset + step))
    }

    private func swipe(_ receipts: [Receipt]) -> some Gesture {
        DragGesture(minimumDistance: 30).onEnded { drag in
            let across = drag.translation.width
            guard abs(across) > 60, abs(across) > abs(drag.translation.height) * 1.5 else { return }
            move(across > 0 ? -1 : 1, receipts)
        }
    }

    // MARK: Confirmation

    private func confirm(_ split: Split, _ day: Day) {
        offset = monthOffset(day)
        withAnimation(reduceMotion ? nil : .snappy) { added = split }
    }

    @ViewBuilder private var banner: some View {
        if let added {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(Theme.yours)
                VStack(alignment: .leading, spacing: 1) {
                    Text("+ \(Fmt.euros(added.amount))").font(.system(.headline, design: .rounded))
                    Text("dont \(Fmt.euros(added.setAside)) à mettre de côté").font(.subheadline).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.card, in: Capsule())
            .shadow(color: .black.opacity(0.14), radius: 18, y: 6)
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("confirmation")
            .onTapGesture { withAnimation { self.added = nil } }
            .task(id: added) {
                // VoiceOver coupe une annonce faite pendant la fermeture de la feuille : attendre qu'elle soit partie.
                try? await Task.sleep(for: .seconds(0.8))
                guard !Task.isCancelled else { return }
                AccessibilityNotification.Announcement("Encaissement ajouté, \(Fmt.euros(added.setAside)) à mettre de côté").post()
                try? await Task.sleep(for: Demo.readingTime - .seconds(0.8))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .snappy) { self.added = nil }
            }
        }
    }
}

/// Un mois : ce qui part au centre de l'anneau, ce qui reste en dessous.
private struct MonthSplit: View {
    let split: Split
    let engine: Engine
    let month: Period
    let isCurrent: Bool
    @State private var showsDetail = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 14) {
            if typeSize.isAccessibilitySize {
                // En très grand texte, l'anneau serrerait le chiffre : la barre prend sa place.
                VStack(alignment: .leading, spacing: 10) {
                    aside(size: 56)
                    SplitBar(split: split)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                SplitRing(split: split)
                    .overlay { aside(size: 52).multilineTextAlignment(.center).padding(.horizontal, 36) }
                    .frame(maxWidth: 270)
                    .padding(.top, 4)
            }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .center, spacing: 0) {
                Text("Vraiment à toi").font(.headline)
                BigAmount(split.yours, size: 40, color: Theme.yours)
                Text(note).font(.subheadline).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
            }
            .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Vraiment à toi : \(Fmt.euros(split.yours)), \(note)")
            .accessibilityIdentifier("vraiment-a-toi")

            if split.amount > .zero {
                Card {
                    DisclosureGroup("Voir le détail", isExpanded: $showsDetail) {
                        Breakdown(split: split, engine: engine).padding(.top, 12)
                    }
                    .font(.subheadline.weight(.medium))
                }
            }
        }
    }

    private func aside(size: CGFloat) -> some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .center, spacing: 0) {
            Text("À mettre de côté").font(.headline)
            BigAmount(split.setAside, size: size, color: Theme.aside)
            Text(when).font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("À mettre de côté \(when) : \(Fmt.euros(split.setAside))")
        .accessibilityIdentifier("mettre-de-cote")
    }

    private var when: String { isCurrent ? "ce mois-ci" : "en \(Fmt.month(month.first))" }

    private var note: String {
        guard split.amount > .zero else {
            return "Rien encaissé en \(Fmt.month(month.first))" + (isCurrent ? " pour l'instant" : "")
        }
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
        VStack(spacing: 18) {
            WaitingCoin().padding(.top, 20)
            Text("Note ton premier encaissement")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            PromiseText(split: split, start: "Avec ton activité, sur").foregroundStyle(Theme.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 16)
        .accessibilityIdentifier("bienvenue")
    }
}

/// « Sur ces 1 000 €, mets 258 € de côté, il te reste 742 € vraiment à toi. »
struct PromiseText: View {
    let split: Split
    /// « Sur ces » pour un encaissement réel, « sur » pour un exemple.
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
                Text("Chiffre d'affaires \(Fmt.ofPeriod(period, engine.profile.frequency))" + (period.contains(today) ? ", pour l'instant" : ""))
            }
            if engine.isFirstDeadlineUncertain(for: period) {
                Text("Nouvelle activité : ta première échéance peut être plus tardive. Vérifie-la sur ton compte URSSAF.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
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
    @State private var isFilled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ValueRow(value: Fmt.percent(gauge.ratio), bold: true) { Text(title) }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    if gauge.used > .zero {
                        Capsule().fill(gauge.level.color)
                            .frame(width: max(10, geometry.size.width * (isFilled ? min(gauge.ratio, 1) : 0)))
                    }
                }
            }
            .frame(height: 10)
            .onAppear {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.8).delay(0.15)) { isFilled = true }
            }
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

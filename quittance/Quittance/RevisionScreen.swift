import QuittanceData
import QuittanceEngine
import SwiftUI

/// La révision annuelle : ce que dit le bail, puis le calcul ou la raison de ne pas réviser, puis la lettre.
struct RevisionScreen: View {
    let lease: Lease
    let home: Home

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var usesManual = false
    @State private var manualNew = ""
    @State private var manualOld = ""
    /// Le premier loyer au nouveau montant. Toujours un mois entier : la quittance n'a pas à couper un mois en deux.
    @State private var effective: RentPeriod?
    @State private var letter: AppDocument?
    @State private var problem: String?
    @State private var showsPaywall = false
    @Environment(ProStore.self) private var pro

    private var today: Day { Today.day }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                conditions
                if let terms = lease.revisionTerms {
                    let outlook = RevisionOutlook(terms: terms, on: today)
                    if !outlook.obstacles.isEmpty {
                        obstacles(outlook)
                    } else if pro.isPro {
                        calculation(outlook)
                    } else {
                        offer(outlook)
                    }
                }
                Text(Legal.notice).font(.footnote).foregroundStyle(Theme.softInk)
            }
            .column()
            .padding(.vertical, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.ground)
        .navigationTitle("Révision du loyer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if lease.referenceQuarter == nil { lease.referenceQuarter = defaultQuarter }
        }
        .sheet(isPresented: $showsPaywall) { PaywallScreen(reason: .revision) }
        .sheet(item: $letter) { DocumentScreen(document: $0) }
        .alert("La lettre n’a pas été établie", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    // MARK: Ce que dit le bail

    private var conditions: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("Ce que dit le bail")
            FieldGroup {
                Toggle("Le bail prévoit une révision annuelle", isOn: .init(get: { lease.hasRevisionClause }, set: { lease.hasRevisionClause = $0 }))
                    .tint(Theme.enamel)
                    .padding(.vertical, 8)
                if lease.hasRevisionClause {
                    FieldDivider()
                    FormRow("Date de départ") {
                        DatePicker(
                            "Date de départ", selection: .init(get: { lease.revisionAnchor.date() }, set: { lease.revisionAnchor = Day($0) }),
                            displayedComponents: .date)
                    }
                    FieldDivider()
                    FormRow("Trimestre IRL") {
                        Picker("Trimestre IRL", selection: .init(get: { lease.referenceQuarter }, set: { lease.referenceQuarter = $0 })) {
                            ForEach(quarters, id: \.self) { Text($0.text).tag(Optional($0)) }
                        }
                        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                    }
                }
                FieldDivider()
                FormRow("Classe énergie (DPE)") {
                    Picker("Classe énergie (DPE)", selection: .init(get: { home.energyClass }, set: { home.energyClass = $0 })) {
                        Text("Non précisée").tag(EnergyClass?.none)
                        ForEach(EnergyClass.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }
                }
            }
            if lease.hasRevisionClause {
                Text("La date et le trimestre sont écrits dans le bail. Sinon, gardez le début du bail et le dernier indice publié à la signature.")
                    .font(.footnote).foregroundStyle(Theme.softInk)
            }
        }
    }

    private func index(_ quarter: Quarter, _ value: IndexValue) -> some View {
        let title = "IRL du \(quarter.text)"
        return FormRow(title) { Text(value.text).monospacedDigit().accessibilityLabel("\(title), \(value.text)") }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.plate(.title2)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
    }

    /// Les trimestres possibles au départ : de deux ans avant le bail à l'année qui le suit.
    private var quarters: [Quarter] {
        let year = lease.revisionAnchor.year
        var list = (year - 2...year).flatMap { y in (1...4).compactMap { Quarter(y, $0) } }
        if let chosen = lease.referenceQuarter, !list.contains(chosen) { list.append(chosen) }
        return list.sorted(by: >)
    }

    /// Deux trimestres avant la date de départ : le plus souvent, le dernier publié à la signature.
    private var defaultQuarter: Quarter {
        let day = lease.revisionAnchor
        let index = day.year * 4 + (day.month - 1) / 3 - 2
        return Quarter(index / 4, index % 4 + 1)!
    }

    // MARK: Pourquoi ce n'est pas possible

    private func obstacles(_ outlook: RevisionOutlook) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("Pas de révision possible")
            ForEach(outlook.obstacles, id: \.self) { obstacle in
                Text(text(for: obstacle))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
            }
            if outlook.obstacles.contains(where: { if case .alreadyRevised = $0 { return true } else { return false } }) {
                if let last = lease.documents.filter({ $0.kind == .revision }).max(by: { $0.createdAt < $1.createdAt }) {
                    Button("Revoir la lettre") { letter = AppDocument(last) }.buttonStyle(QuietButtonStyle())
                    Button("Annuler cette révision", role: .destructive) { withAnimation { lease.cancelLastRevision() } }.frame(minHeight: 44)
                }
            }
        }
    }

    private func text(for obstacle: RevisionOutlook.Obstacle) -> String {
        switch obstacle {
        case .noClause: return "Sans clause de révision dans le bail, le loyer reste le même jusqu’à son terme."
        case .energyClass(let energyClass):
            return "Le logement est classé \(energyClass.rawValue). La loi interdit d’augmenter le loyer d’un logement classé F ou G."
        case .tooEarly(let day): return "La première révision est possible à partir du \(day.text)."
        case .alreadyRevised(let day): return "Le loyer a déjà été révisé cette année. Prochaine révision à partir du \(day.text)."
        }
    }

    /// Sans abonnement : dire qu'une révision est possible, avant de proposer Pro.
    private func offer(_ outlook: RevisionOutlook) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("Révision possible")
            Text("Le loyer peut être révisé depuis le \(outlook.dueOn.text), avec l’IRL du \(outlook.newQuarter.text).")
                .foregroundStyle(Theme.ink)
            if outlook.energyClassUnknown { energyWarning }
            Button("Calculer le nouveau loyer") { showsPaywall = true }.buttonStyle(FilledButtonStyle())
        }
    }

    private var energyWarning: some View {
        Text("Vérifiez le DPE : un logement classé F ou G ne peut pas être révisé.").font(.headline).foregroundStyle(Theme.late)
    }

    // MARK: Le calcul

    private func revision(_ outlook: RevisionOutlook) -> Revision? {
        // Le nouvel indice s'applique au loyer d'aujourd'hui.
        guard let rent = lease.rentStep(on: today)?.rent else { return nil }
        guard usesManual || !isPublished(outlook) else { return Revision(currentRent: rent, quarter: outlook.newQuarter, zone: home.zone) }
        guard let new = IndexValue(manualNew), let old = IndexValue(manualOld) else { return nil }
        return Revision(currentRent: rent, quarter: outlook.newQuarter, newIndex: new, oldIndex: old)
    }

    private func isPublished(_ outlook: RevisionOutlook) -> Bool {
        Revision(currentRent: .zero, quarter: outlook.newQuarter, zone: home.zone) != nil
    }

    @ViewBuilder
    private func calculation(_ outlook: RevisionOutlook) -> some View {
        let revision = revision(outlook)
        VStack(alignment: .leading, spacing: 10) {
            heading("Nouveau loyer")
            if let revision {
                VStack(alignment: .leading, spacing: 2) {
                    Text(revision.newRent.text)
                        .font(.plate(.largeTitle))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text("hors charges, au lieu de \(revision.currentRent.text)").foregroundStyle(Theme.softInk)
                }
                .accessibilityElement(children: .combine)
            }
            FieldGroup {
                if usesManual || !isPublished(outlook) {
                    indexField("IRL du \(outlook.newQuarter.text)", $manualNew)
                    FieldDivider()
                    indexField("IRL du \(outlook.oldQuarter.text)", $manualOld)
                } else if let revision {
                    index(outlook.newQuarter, revision.newIndex)
                    FieldDivider()
                    index(outlook.oldQuarter, revision.oldIndex)
                }
                FieldDivider()
                FormRow("À partir du loyer de") {
                    Picker("À partir du loyer de", selection: .init(get: { effective ?? months(outlook)[0] }, set: { effective = $0 })) {
                        ForEach(months(outlook), id: \.self) { Text($0.monthText).tag($0) }
                    }
                }
            }
            if isPublished(outlook) {
                Button(usesManual ? "Reprendre les indices de l’Insee" : "Saisir les indices à la main") { withAnimation { usesManual.toggle() } }
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                Text("Indices de l’Insee relevés le \(RentIndexTable.bundled.updatedOn.text).").font(.footnote).foregroundStyle(Theme.softInk)
            } else {
                Text("Cet indice n’est pas encore dans l’app. Vous le trouverez sur insee.fr.").font(.footnote).foregroundStyle(Theme.softInk)
            }
            if outlook.energyClassUnknown { energyWarning }
            Text("La révision n’est pas rétroactive : elle vaut à partir de votre demande.").font(.footnote).foregroundStyle(Theme.softInk)
            Button("Établir la lettre") { if let revision { establish(revision, outlook) } }
                .buttonStyle(FilledButtonStyle())
                .disabled(revision == nil)
        }
    }

    private func indexField(_ label: String, _ text: Binding<String>) -> some View {
        FormRow(label) {
            TextField(label, text: text, prompt: Text("148,37"))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 104)
                .accessibilityLabel(label)
        }
    }

    /// Les prochains mois entiers à partir desquels la révision peut s'appliquer.
    private func months(_ outlook: RevisionOutlook) -> [RentPeriod] {
        let earliest = max(outlook.dueOn, today)
        let month = RentPeriod(containing: earliest)
        let first = earliest == month.first ? month : month.next
        return [first, first.next, first.next.next]
    }

    private func establish(_ revision: Revision, _ outlook: RevisionOutlook) {
        do {
            let issued = try lease.revise(revision, dueOn: outlook.dueOn, effectiveOn: (effective ?? months(outlook)[0]).first, issuedOn: today)
            try lease.modelContext?.save()
            letter = AppDocument(issued)
        } catch {
            problem = message(for: error)
        }
    }
}

extension AppDocument: Identifiable {
    var id: Int { hashValue }
}

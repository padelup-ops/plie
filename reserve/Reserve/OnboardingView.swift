import ReserveEngine
import SwiftUI

/// Quelques questions, un appui chacune. Une question qui ne concerne pas l'utilisateur n'est pas posée.
struct OnboardingView: View {
    enum Page: Hashable { case activity, creation, acre, incomeTax, consularTax, frequency }

    @Environment(Preferences.self) private var preferences
    @Environment(\.today) private var today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = Profile(activity: .servicesBIC)
    @State private var page = Page.activity
    @State private var creation = Today.current

    /// Les questions à poser, selon les réponses déjà données.
    private var pages: [Page] {
        var pages: [Page] = [.activity, .creation]
        if let creation = draft.creation, isAcrePossible(creation) { pages.append(.acre) }
        pages.append(.incomeTax)
        if draft.activity == .artisan || (!draft.activity.isLiberal && !isFirstYear) { pages.append(.consularTax) }
        pages.append(.frequency)
        return pages
    }

    private var isFirstYear: Bool { draft.creation?.year == today.year }

    /// L'ACRE d'une activité ancienne est terminée : inutile de poser la question.
    private func isAcrePossible(_ creation: Day) -> Bool {
        let engine = Engine(profile: Profile(activity: draft.activity, creation: creation, hasAcre: true))
        return (engine.acreLastDay?.year ?? 0) >= Copy.firstYear
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }
                    .frame(maxWidth: Theme.maxWidth, alignment: .leading)
                    .padding(20)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(page)
            .transition(.opacity)
        }
        .safeAreaInset(edge: .bottom) {
            // Dès la première réponse, l'effet de chaque choix se voit sur 1 000 €.
            if page != .activity { preview }
        }
        .background(Theme.background)
        .animation(reduceMotion ? nil : .snappy, value: page)
        .animation(reduceMotion ? nil : .snappy, value: draft)
        #if DEBUG
        .onAppear { Demo.prepareOnboarding(&draft, &page) }
        #endif
    }

    private var preview: some View {
        let split = Engine(profile: draft).split(Receipt(amount: Money(euros: 1000), day: today, activity: draft.activity))
        return VStack(alignment: .leading, spacing: 10) {
            PromiseText(split: split, start: "Sur")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .contentTransition(.numericText())
            SplitBar(split: split, height: 12)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: Theme.maxWidth, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .accessibilityIdentifier("apercu")
    }

    private var header: some View {
        let index = pages.firstIndex(of: page) ?? 0
        return HStack(spacing: 12) {
            Button { page = pages[max(0, index - 1)] } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 48, height: 48).contentShape(Rectangle())
            }
                .accessibilityLabel("Retour")
                .opacity(index == 0 ? 0 : 1)
                .disabled(index == 0)
                .accessibilityHidden(index == 0)
            ProgressView(value: Double(index + 1), total: Double(pages.count))
                .accessibilityLabel("Question \(index + 1) sur \(pages.count)")
            Color.clear.frame(width: 48, height: 48)
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .activity:
            title("Quelle est ton activité ?", "Réserve te dira combien mettre de côté à chaque encaissement.")
            ForEach(Activity.allCases, id: \.self) { activity in
                choice(activity.name, activity.examples, symbol: activity.symbol) { draft.activity = activity }
            }

        case .creation:
            title("Quand l'as-tu créée ?", "La première année, tes plafonds sont réduits au nombre de jours d'activité.")
            DatePicker("Date de création", selection: Binding(get: { creation.date() }, set: { creation = Day($0) }),
                       in: ...today.date(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            Button("Continuer") {
                draft.creation = creation
                next()
            }
            .buttonStyle(MainButtonStyle())
            choice("Avant \(String(Copy.firstYear))", "Mais si tu as encore l'ACRE, indique plutôt la date") {
                draft.creation = nil
                draft.hasAcre = false
            }

        case .acre:
            title("As-tu l'ACRE ?", "L'aide aux créateurs d'entreprise réduit tes cotisations les premiers trimestres. Elle s'obtient sur demande.")
            choice("Oui", acreEnd) { draft.hasAcre = true }
            choice("Non") { draft.hasAcre = false }

        case .incomeTax:
            title("As-tu choisi le versement libératoire ?", "C'est l'option pour payer ton impôt sur le revenu en même temps que tes cotisations.")
            choice("Oui", "Réserve compte aussi l'impôt") { draft.paysIncomeTaxAtSource = true }
            choice("Non", "Réserve ne compte pas l'impôt sur le revenu") { draft.paysIncomeTaxAtSource = false }

        case .consularTax:
            consularTax

        case .frequency:
            title("Tu déclares ton chiffre d'affaires…", "À l'URSSAF, sur ton compte auto-entrepreneur.")
            choice(Frequency.monthly.name, "À la fin du mois suivant") { finish(.monthly) }
            choice(Frequency.quarterly.name, "Fin avril, juillet, octobre et janvier") { finish(.quarterly) }
            Disclaimer().padding(.top, 8)
        }
    }

    private var acreEnd: String? {
        guard let creation = draft.creation else { return nil }
        let engine = Engine(profile: Profile(activity: draft.activity, creation: creation, hasAcre: true))
        return engine.acreLastDay.map { "Taux réduit jusqu'au \(Fmt.fullDay($0))" }
    }

    @ViewBuilder private var consularTax: some View {
        if isFirstYear {
            title("Où es-tu installé ?", "La taxe de chambre de métiers en dépend. Elle n'est pas due la première année : Réserve la comptera à partir du 1er janvier \(String(today.year + 1)).")
        } else {
            title("Paies-tu déjà la taxe de chambre consulaire ?", Copy.consularHelp)
        }
        if draft.activity == .artisan {
            Card {
                Text("Ton département").font(.headline)
                Picker("Ton département", selection: $draft.craftRegion) {
                    ForEach(CraftRegion.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .padding(.leading, -12)
                Text("Le taux est plus élevé en Alsace et en Moselle.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        if isFirstYear {
            Button("Continuer") {
                draft.consularTax = .unknown
                next()
            }
            .buttonStyle(MainButtonStyle())
        } else {
            choice(ConsularTaxAnswer.yes.name) { draft.consularTax = .yes }
            choice(ConsularTaxAnswer.no.name) { draft.consularTax = .no }
            choice(ConsularTaxAnswer.unknown.name, "Réserve la compte par prudence") { draft.consularTax = .unknown }
        }
    }

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(detail).foregroundStyle(Theme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, 8)
    }

    /// Une réponse : on la touche, elle est notée et la question suivante arrive.
    private func choice(_ title: String, _ detail: String? = nil, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            action()
            next()
        } label: {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol).font(.title3).frame(width: 32).foregroundStyle(Theme.accent).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.primary)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(Theme.secondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }

    private func next() {
        guard let index = pages.firstIndex(of: page), index + 1 < pages.count else { return }
        page = pages[index + 1]
    }

    private func finish(_ frequency: Frequency) {
        draft.frequency = frequency
        preferences.profile = draft
        preferences.isOnboarded = true
    }
}

import ReserveEngine
import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(Store.self) private var store
    @Environment(Reminders.self) private var reminders
    @Environment(\.openURL) private var openURL
    @Environment(\.today) private var today
    @State private var paywall: PaywallReason?
    @State private var managesSubscription = false

    var body: some View {
        @Bindable var preferences = preferences
        NavigationStack {
            Form {
                activitySection($preferences.profile)
                reminderSection(week: $preferences.remindsWeekBefore, day: $preferences.remindsDayBefore)
                contributionSection($preferences.profile)
                if showsConsularTax { consularSection($preferences.profile) }
                mixedSection($preferences.isMixed)
                proSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Réglages")
            .toolbarTitleDisplayMode(.inlineLarge)
            .sheet(item: $paywall) { reason in
                PaywallView(reason: reason)
                    .onDisappear { if reason == .mixed, store.isPro { preferences.isMixed = true } }
            }
            .manageSubscriptionsSheet(isPresented: $managesSubscription)
            .onAppear { store.message = nil }
        }
    }

    // MARK: Réserve Pro

    /// Le mode mixte fait partie de Pro. Avant le premier encaissement, il ne mène nulle part : l'abonnement n'est pas proposé.
    private func mixedSection(_ isMixed: Binding<Bool>) -> some View {
        Section {
            if store.isPro {
                Toggle("Mode mixte", isOn: isMixed)
            } else {
                proRow("Mode mixte", .mixed)
            }
        } footer: {
            Text("Tu as plusieurs activités ? Choisis le type à chaque encaissement."
                 + (store.isPro || preferences.hasCalculated ? "" : " Disponible après ton premier encaissement."))
                .foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }

    /// Ce que Pro ouvre, en version gratuite : la ligne mène à l'abonnement, une fois le premier calcul fait.
    private func proRow(_ title: String, _ reason: PaywallReason) -> some View {
        Button { paywall = reason } label: {
            HStack {
                Text(title).foregroundStyle(preferences.hasCalculated ? Color.primary : Theme.secondary)
                Spacer()
                ProTag()
            }
            .contentShape(Rectangle())
        }
        .disabled(!preferences.hasCalculated)
    }

    // MARK: Rappels

    private func reminderSection(week: Binding<Bool>, day: Binding<Bool>) -> some View {
        Section {
            if store.isPro {
                Toggle("7 jours avant", isOn: allowed(week))
                Toggle("La veille", isOn: allowed(day))
                if reminders.permission == .denied {
                    Button("Autoriser dans les réglages de l'iPhone") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            } else {
                proRow("Rappels", .reminders)
            }
        } header: {
            SectionTitle("Rappels de déclaration")
        } footer: {
            Text(reminderNote).foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }

    /// Un rappel n'est affiché comme actif que si l'iPhone le laisse passer. L'activer demande l'autorisation.
    private func allowed(_ wanted: Binding<Bool>) -> Binding<Bool> {
        Binding {
            wanted.wrappedValue && reminders.permission == .granted
        } set: { isOn in
            wanted.wrappedValue = isOn
            if isOn { Task { await reminders.ask() } }
        }
    }

    private var reminderNote: String {
        guard store.isPro else { return "Une notification 7 jours avant la date limite, puis la veille." }
        switch reminders.permission {
        case .denied: return "Les notifications de Réserve sont coupées sur cet iPhone."
        case .undecided: return "Une notification à \(Reminders.hour) h, sans montant affiché."
        case .granted:
            let next = preferences.engine.reminders(from: today, daysBefore: preferences.reminderDays, declarations: 2).first { $0.day > today }
            guard let next else { return "Aucun rappel ne sera envoyé." }
            return "Prochain rappel : \(Fmt.longDay(next.day)) à \(Reminders.hour) h."
        }
    }

    private var proSection: some View {
        Section {
            if store.isPro {
                LabeledContent("Réserve Pro", value: "Actif")
                Button("Gérer mon abonnement") { managesSubscription = true }
            } else if preferences.hasCalculated {
                Button("Découvrir Réserve Pro") { paywall = .settings }
            }
            Button("Restaurer mes achats") { Task { await store.restore() } }.disabled(store.isBusy)
        } header: {
            SectionTitle("Abonnement")
        } footer: {
            if let message = store.message { Text(message).foregroundStyle(Theme.secondary) }
        }
        .listRowBackground(Theme.card)
    }

    // MARK: Activité

    private func activitySection(_ profile: Binding<Profile>) -> some View {
        Section {
            NavigationLink {
                ActivityPicker(selection: profile.activity)
            } label: {
                LabeledContent("Activité", value: profile.wrappedValue.activity.name)
            }

            Toggle("Créée avant \(String(Copy.firstYear))", isOn: Binding(
                get: { profile.wrappedValue.creation == nil },
                set: { isBefore in
                    profile.wrappedValue.creation = isBefore ? nil : today
                    if isBefore { profile.wrappedValue.hasAcre = false }
                }))
            if let creation = profile.wrappedValue.creation {
                DatePicker("Date de création", selection: Binding(get: { creation.date() }, set: { profile.wrappedValue.creation = Day($0) }),
                           in: ...today.date(), displayedComponents: .date)
            }
            Picker("Déclaration", selection: profile.frequency) {
                ForEach(Frequency.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        } header: {
            SectionTitle("Ton activité")
        } footer: {
            Text("Un changement recalcule tous tes encaissements.").foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }

    // MARK: Cotisations et impôt

    private func contributionSection(_ profile: Binding<Profile>) -> some View {
        Section {
            if profile.wrappedValue.creation != nil { Toggle("ACRE", isOn: profile.hasAcre) }
            Toggle("Versement libératoire", isOn: profile.paysIncomeTaxAtSource)
        } header: {
            SectionTitle("Cotisations et impôt")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let last = preferences.engine.acreLastDay {
                    Text(last < today ? "Ton ACRE s'est terminée le \(Fmt.fullDay(last))." : "Taux réduit jusqu'au \(Fmt.fullDay(last)).")
                }
                Text(profile.wrappedValue.paysIncomeTaxAtSource
                     ? "Ton impôt sur le revenu est compté avec tes cotisations."
                     : "Sans versement libératoire, l'impôt sur le revenu n'est pas compté.")
            }
            .foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }

    // MARK: Taxe de chambre consulaire

    private var showsConsularTax: Bool { !preferences.profile.activity.isLiberal || preferences.isMixed }

    private func consularSection(_ profile: Binding<Profile>) -> some View {
        Section {
            Picker("Tu la paies", selection: profile.consularTax) {
                ForEach(ConsularTaxAnswer.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            if profile.wrappedValue.activity == .artisan || preferences.isMixed {
                Picker("Département de l'artisan", selection: profile.craftRegion) {
                    ForEach(CraftRegion.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Artisan inscrit aussi à la CCI", isOn: profile.craftAlsoInCCI)
            }
        } header: {
            SectionTitle("Taxe de chambre consulaire")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.consularHelp)
                if profile.wrappedValue.creation?.year == today.year {
                    Text("Tu es dans ta première année : Réserve ne la compte pas avant le 1er janvier \(String(today.year + 1)).")
                } else if profile.wrappedValue.consularTax == .unknown {
                    Text(Copy.consularUnknown)
                }
            }
            .foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }

    // MARK: À propos

    private var aboutSection: some View {
        let table = RateBook.bundled.table(on: today)
        return Section {
            NavigationLink("Aide") { HelpView() }
            Link("Conditions d'utilisation", destination: Copy.terms)
            Link("Confidentialité", destination: Copy.privacy)
            LabeledContent("Barèmes") {
                Text("\(String(table.validFrom.year)), vérifiés le \(Fmt.fullDay(table.checkedOn))").multilineTextAlignment(.trailing)
            }
            LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
        } header: {
            SectionTitle("À propos")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if table.validFrom.year < today.year {
                    Text("Les barèmes \(String(table.validFrom.year)) servent encore en \(String(today.year)) : pense à mettre l'app à jour.")
                }
                Text(Copy.disclaimer)
                Text("Tes données restent sur ton iPhone. Réserve n'a ni compte, ni serveur.")
            }
            .foregroundStyle(Theme.secondary)
        }
        .listRowBackground(Theme.card)
    }
}

/// Le choix de l'activité, avec des exemples pour s'y retrouver.
private struct ActivityPicker: View {
    @Binding var selection: Activity
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(Activity.allCases, id: \.self) { activity in
            Button {
                selection = activity
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activity.name)
                        Text(activity.examples).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    if activity == selection { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                }
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(activity == selection ? .isSelected : [])
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Activité")
        .navigationBarTitleDisplayMode(.inline)
    }
}

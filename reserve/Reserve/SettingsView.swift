import ReserveEngine
import SwiftUI

struct SettingsView: View {
    @Environment(Preferences.self) private var preferences
    @Environment(\.today) private var today

    var body: some View {
        @Bindable var preferences = preferences
        NavigationStack {
            Form {
                activitySection($preferences.profile)
                contributionSection($preferences.profile)
                if showsConsularTax { consularSection($preferences.profile) }
                Section {
                    Toggle("Mode mixte", isOn: $preferences.isMixed)
                } footer: {
                    Text("Tu as plusieurs activités ? Choisis le type à chaque encaissement.").foregroundStyle(Theme.secondary)
                }
                .listRowBackground(Theme.card)
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Réglages")
            .toolbarTitleDisplayMode(.inlineLarge)
        }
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

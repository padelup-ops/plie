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
                    Text("Tu as plusieurs activités ? Choisis le type à chaque encaissement.")
                }
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Réglages")
        }
    }

    // MARK: Activité

    private func activitySection(_ profile: Binding<Profile>) -> some View {
        Section {
            Picker("Activité", selection: profile.activity) {
                ForEach(Activity.allCases, id: \.self) { activity in
                    VStack(alignment: .leading) {
                        Text(activity.name)
                        Text(activity.examples).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    .tag(activity)
                }
            }
            .pickerStyle(.navigationLink)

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
            Text("Ton activité")
        } footer: {
            Text("Un changement recalcule tous tes encaissements.")
        }
    }

    // MARK: Cotisations et impôt

    private func contributionSection(_ profile: Binding<Profile>) -> some View {
        Section {
            if profile.wrappedValue.creation != nil { Toggle("ACRE", isOn: profile.hasAcre) }
            Toggle("Versement libératoire", isOn: profile.paysIncomeTaxAtSource)
        } header: {
            Text("Cotisations et impôt")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let last = preferences.engine.acreLastDay {
                    Text(last < today ? "Ton ACRE s'est terminée le \(Fmt.fullDay(last))." : "Taux réduit jusqu'au \(Fmt.fullDay(last)).")
                }
                Text(profile.wrappedValue.paysIncomeTaxAtSource
                     ? "Ton impôt sur le revenu est compté avec tes cotisations."
                     : "Sans versement libératoire, l'impôt sur le revenu n'est pas compté.")
            }
        }
    }

    // MARK: Taxe de chambre consulaire

    private var showsConsularTax: Bool { !preferences.profile.activity.isLiberal || preferences.isMixed }

    private func consularSection(_ profile: Binding<Profile>) -> some View {
        Section {
            Picker("Tu la paies", selection: profile.consularTax) {
                ForEach(ConsularTaxAnswer.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            if profile.wrappedValue.activity == .artisan || preferences.isMixed {
                Picker("Artisan installé en", selection: profile.craftRegion) {
                    ForEach(CraftRegion.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Artisan inscrit aussi à la CCI", isOn: profile.craftAlsoInCCI)
            }
        } header: {
            Text("Taxe de chambre consulaire")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(Copy.consularHelp)
                if profile.wrappedValue.creation?.year == today.year {
                    Text("Tu es dans ta première année : Réserve ne la compte pas avant le 1er janvier \(String(today.year + 1)).")
                } else if profile.wrappedValue.consularTax == .unknown {
                    Text(Copy.consularUnknown)
                }
            }
        }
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
            Text("À propos")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if table.validFrom.year < today.year {
                    Text("Les barèmes \(String(table.validFrom.year)) servent encore en \(String(today.year)) : pense à mettre l'app à jour.")
                }
                Text(Copy.disclaimer)
                Text("Tes données restent sur ton iPhone. Réserve n'a ni compte, ni serveur.")
            }
        }
    }
}

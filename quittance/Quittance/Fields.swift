import QuittanceEngine
import SwiftUI

// Les champs partagés par l'accueil du premier lancement et les réglages.

/// Un groupe de champs sur une même surface.
struct FieldGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
    }
}

struct FieldDivider: View {
    var body: some View { Divider().overlay(Theme.line) }
}

/// Un nom et sa valeur : côte à côte, ou l'un sous l'autre quand le texte est très grand.
struct FormRow<Value: View>: View {
    let title: String
    let hidesLabels: Bool
    let value: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, hidesLabels: Bool = true, @ViewBuilder value: () -> Value) {
        self.title = title
        self.hidesLabels = hidesLabels
        self.value = value()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            // La valeur porte déjà ce nom pour VoiceOver.
            Text(title).foregroundStyle(Theme.ink).accessibilityHidden(true)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if hidesLabels { value.labelsHidden() } else { value }
        }
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .padding(.vertical, 6)
    }
}

/// Un choix dans un menu. Le bouton de menu d'iOS coupe les très gros caractères ; celui-ci passe à la ligne.
struct ChoiceRow<Option: Hashable>: View {
    let title: String
    @Binding var selection: Option
    let options: [Option]
    let text: (Option) -> String

    init(_ title: String, selection: Binding<Option>, options: [Option], text: @escaping (Option) -> String) {
        self.title = title
        _selection = selection
        self.options = options
        self.text = text
    }

    var body: some View {
        FormRow(title, hidesLabels: false) {
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(options, id: \.self) { Text(text($0)).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 6) {
                    Text(text(selection)).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 36)
                .contentShape(.rect)
            }
            .accessibilityLabel(title)
            .accessibilityValue(text(selection))
        }
    }
}

/// Un champ avec son nom toujours visible au-dessus.
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var multiline = false

    init(_ label: String, text: Binding<String>, multiline: Bool = false) {
        self.label = label
        _text = text
        self.multiline = multiline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(Theme.softInk).accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(""), axis: multiline ? .vertical : .horizontal)
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(label)
        }
        .padding(.vertical, 9)
    }
}

struct AmountField: View {
    let label: String
    @Binding var text: String

    init(_ label: String, text: Binding<String>) {
        self.label = label
        _text = text
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isWrong: Bool { !text.isEmpty && Money(typed: text) == nil }

    var body: some View {
        FormRow(label) {
            HStack(spacing: 8) {
                TextField(label, text: $text, prompt: Text("0"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .monospacedDigit()
                    .foregroundStyle(isWrong ? Theme.late : Theme.ink)
                    .frame(width: typeSize.isAccessibilitySize ? nil : 104)
                    .fixedSize(horizontal: typeSize.isAccessibilitySize, vertical: false)
                    .accessibilityLabel("\(label), en euros")
                Text("€").foregroundStyle(Theme.softInk).accessibilityHidden(true)
            }
        }
    }
}

struct AddressFields: View {
    @Binding var address: Address
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 14))
        LabeledField("Numéro et rue", text: $address.street, multiline: true).textContentType(.fullStreetAddress)
        FieldDivider()
        layout {
            LabeledField("Code postal", text: $address.postalCode)
                .textContentType(.postalCode)
                .keyboardType(.numberPad)
                .frame(width: typeSize.isAccessibilitySize ? nil : 100)
            LabeledField("Ville", text: $address.city).textContentType(.addressCity)
        }
    }
}

struct TenantFields: View {
    @Binding var tenants: [String]

    var body: some View {
        ForEach(tenants.indices, id: \.self) { index in
            HStack {
                LabeledField(
                    tenants.count > 1 ? "Locataire \(index + 1)" : "Prénom et nom",
                    text: Binding(
                        get: { tenants.indices.contains(index) ? tenants[index] : "" },
                        set: { if tenants.indices.contains(index) { tenants[index] = $0 } }))
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                if tenants.count > 1 {
                    Button { tenants.remove(at: index) } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(Theme.softInk).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Retirer le locataire \(index + 1)")
                }
            }
            FieldDivider()
        }
        Button { tenants.append("") } label: {
            Label("Ajouter un locataire", systemImage: "plus").frame(minHeight: 44)
        }
        .foregroundStyle(Theme.accent)
    }
}

/// Le loyer, les charges et l'aide au logement, tels qu'on les tape.
struct RentDraft: Equatable {
    var rent = ""
    var charges = ""
    var chargesKind = ChargesKind.provision
    var receivesAid = false
    var aid = ""

    private func money(_ text: String) -> Money? { text.isEmpty ? .zero : Money(typed: text) }

    /// Nil tant qu'un montant est illisible ou que le loyer manque.
    var amounts: (rent: Money, charges: Money, aid: Money)? {
        guard let rent = money(rent), rent > .zero, let charges = money(charges), let aid = receivesAid ? money(aid) : .zero else { return nil }
        return (rent, charges, aid)
    }
}

struct RentFields: View {
    @Binding var draft: RentDraft

    var body: some View {
        FieldGroup {
            AmountField("Loyer hors charges", text: $draft.rent)
            FieldDivider()
            AmountField("Charges", text: $draft.charges)
            FieldDivider()
            Picker("Type de charges", selection: $draft.chargesKind) {
                Text("Provision").tag(ChargesKind.provision)
                Text("Forfait").tag(ChargesKind.forfait)
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 10)
        }
        Text(draft.chargesKind == .provision
            ? "Provision : vous comparez chaque année avec les dépenses réelles."
            : "Forfait : le montant est fixe, sans régularisation.")
            .font(.footnote).foregroundStyle(Theme.softInk)
        FieldGroup {
            Toggle("L’aide au logement m’est versée directement", isOn: $draft.receivesAid.animation())
                .tint(Theme.enamel)
                .padding(.vertical, 8)
            if draft.receivesAid {
                FieldDivider()
                AmountField("Aide chaque mois", text: $draft.aid)
            }
        }
        if draft.receivesAid {
            Text("Elle vient de la CAF ou de la MSA. Le montant reste modifiable chaque mois.")
                .font(.footnote).foregroundStyle(Theme.softInk)
        }
    }
}

/// Les dates du bail et sa durée.
struct LeaseDraft: Equatable {
    /// Le premier du mois plutôt qu'aujourd'hui : un bail en cours, qu'on n'a pas corrigé, doit donner un loyer entier.
    var start = RentPeriod(containing: Today.day).first.date()
    var dueDay = 5
    var years = 3
}

struct LeaseFields: View {
    @Binding var draft: LeaseDraft

    var body: some View {
        FieldGroup {
            FormRow("Début du bail") { DatePicker("Début du bail", selection: $draft.start, displayedComponents: .date) }
            FieldDivider()
            ChoiceRow("Loyer attendu le", selection: $draft.dueDay, options: Array(1...31)) { $0 == 1 ? "1er du mois" : "\($0) du mois" }
            FieldDivider()
            ChoiceRow("Type de bail", selection: $draft.years, options: [3, 1, 6]) { years in
                switch years {
                case 1: return "Meublé, 1 an"
                case 6: return "Société, 6 ans"
                default: return "Vide, 3 ans"
                }
            }
        }
        Text(note).font(.footnote).foregroundStyle(Theme.softInk)
    }

    private var note: String {
        let start = Day(draft.start)
        let month = RentPeriod(containing: start)
        if start > month.first, month >= RentPeriod(containing: Today.day), let first = month.limited(from: start, to: nil) {
            return "Le premier loyer sera calculé au prorata, \(first.rangeText)."
        }
        return "Indiquez la date écrite dans le bail. Elle sert aussi à la révision annuelle."
    }
}

/// L'enchaînement titre, explication, champs : le même partout.
struct FormTitle: View {
    let title: String
    let text: String?

    init(_ title: String, _ text: String? = nil) {
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Le point d'interrogation ne passe jamais seul à la ligne.
            Text(title.replacingOccurrences(of: " ?", with: "\u{00A0}?")).font(.plate(.largeTitle)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            if let text { Text(text).foregroundStyle(Theme.softInk) }
        }
    }
}

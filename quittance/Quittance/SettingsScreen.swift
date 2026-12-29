import QuittanceData
import QuittanceEngine
import StoreKit
import SwiftData
import SwiftUI
import UIKit

struct SettingsScreen: View {
    let home: Home
    let homes: [Home]
    let select: (Home) -> Void
    let delete: (Home) -> Void

    enum Route: Hashable { case home, lease, rent, revision, landlord, signature, privacy }

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []
    @State private var addsHome = false
    @State private var paywall: PaywallReason?
    @State private var managesSubscription = false
    /// Les rappels demandés avant l'abonnement : ils s'allument dès qu'il est pris.
    @State private var wantsReminders = false
    @Environment(ProStore.self) private var pro
    @Environment(Reminders.self) private var reminders
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    private var lease: Lease? { home.latestLease }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    link("Adresse", home.address.oneLine, .home)
                    if let lease {
                        link("Locataires et bail", lease.tenants.frenchList, .lease)
                        if let step = lease.rentStep(on: Today.day) {
                            link("Loyer et charges", (step.rent + step.charges).text, .rent)
                        }
                        link("Révision du loyer", "Avec l’indice IRL", .revision)
                    }
                } header: { heading("Logement") }
                .listRowBackground(Theme.surface)
                remindersSection
                Section {
                    if let landlord = home.landlord {
                        link("Nom et adresse", landlord.name, .landlord)
                        link("Signature", landlord.signature == nil ? "À dessiner" : "Enregistrée", .signature)
                    }
                } header: { heading("Bailleur") }
                .listRowBackground(Theme.surface)
                Section {
                    ForEach(homes.filter { $0 !== home }) { other in
                        Button {
                            select(other)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Plaque(address: other.address)
                                Text(other.address.oneLine).foregroundStyle(Theme.ink)
                            }
                        }
                    }
                    Button("Ajouter un logement", systemImage: "plus") {
                        if pro.isPro { addsHome = true } else { paywall = .homes }
                    }
                } header: { heading("Autres logements") }
                .listRowBackground(Theme.surface)
                Section {
                    if pro.isPro {
                        Button("Gérer l’abonnement") { managesSubscription = true }
                    } else {
                        Button { paywall = .offer } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Passer à Quittance Pro")
                                Text(pro.quota.leftText).font(.subheadline).foregroundStyle(Theme.softInk)
                            }
                        }
                        Button("Restaurer un achat") { Task { await pro.restore() } }.disabled(pro.isBusy)
                    }
                    Link("Conditions d’utilisation", destination: Legal.terms)
                    link("Confidentialité", "Aucune donnée recueillie", .privacy)
                } header: { heading(pro.isPro ? "Quittance Pro, actif" : "Abonnement") } footer: {
                    if paywall == nil, let message = pro.message { Text(message) }
                }
                .listRowBackground(Theme.surface)
                Section {
                    ForEach(Help.all, id: \.question) { help in
                        DisclosureGroup(help.question) { Text(help.answer).foregroundStyle(Theme.softInk) }
                    }
                } header: { heading("Aide") } footer: { Text(Legal.notice + " Vos données restent sur cet iPhone.") }
                .listRowBackground(Theme.surface)
            }
            .plainGround()
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .home: HomeEditor(home: home) {
                    dismiss()
                    delete(home)
                }
                case .lease: if let lease { LeaseEditor(lease: lease) }
                case .rent: if let lease { RentEditor(lease: lease) }
                case .revision: if let lease { RevisionScreen(lease: lease, home: home) }
                case .landlord: if let landlord = home.landlord { LandlordEditor(landlord: landlord) }
                case .signature: if let landlord = home.landlord { SignatureEditor(landlord: landlord) }
                case .privacy: PrivacyScreen()
                }
            }
            .manageSubscriptionsSheet(isPresented: $managesSubscription)
            .sheet(item: $paywall, onDismiss: {
                if wantsReminders, pro.isPro { Task { await reminders.turn(true) } }
                wantsReminders = false
            }) { PaywallScreen(reason: $0) }
            .sheet(isPresented: $addsHome) {
                if let landlord = home.landlord { SetupFlow(mode: .home(landlord)) { added in
                    addsHome = false
                    select(added)
                    dismiss()
                } }
            }
        }
        .tint(Theme.accent)
        #if DEBUG
        .onAppear {
            if Shot.requested == .revision { path = [.revision] }
            if Shot.requested == .bail { path = [.lease] }
        }
        #endif
    }

    private var remindersSection: some View {
        let isOn = reminders.isOn && pro.isPro
        return Section {
            Toggle("Me prévenir quand le loyer est attendu", isOn: .init(get: { isOn }, set: { on in
                if on, !pro.isPro {
                    wantsReminders = true
                    paywall = .reminders
                } else {
                    Task { await reminders.turn(on) }
                }
            }))
            .tint(Theme.enamel)
            if isOn {
                DatePicker("Heure", selection: Bindable(reminders).time, displayedComponents: .hourAndMinute)
            }
            if reminders.isRefused, pro.isPro {
                Button("Autoriser les notifications") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        } header: { heading("Rappels") } footer: {
            if reminders.isRefused, pro.isPro {
                Text("Les notifications de Quittance sont coupées dans les réglages de l’iPhone.")
            } else if isOn, reminders.isBlocked {
                Text("L’iPhone n’a pas enregistré le rappel. Éteignez cette option, puis rallumez-la.")
            } else if isOn {
                let coming = homes.flatMap(\.leases).flatMap { $0.reminders(from: Today.day) }
                Text(reminders.next(in: coming).map { "Prochain rappel le \($0.day.text), si le loyer n’est pas encore noté." }
                    ?? "Aucun loyer n’est attendu pour l’instant.")
            }
        }
        .listRowBackground(Theme.surface)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.plate(.title3)).foregroundStyle(Theme.ink).textCase(nil)
    }

    private func link(_ title: String, _ value: String, _ route: Route) -> some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(Theme.ink)
                Text(value).font(.subheadline).foregroundStyle(Theme.softInk).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            }
        }
    }
}

extension Home {
    /// Le bail en cours, ou le dernier.
    var latestLease: Lease? { leases.max { $0.start < $1.start } }
}

extension View {
    /// Un formulaire d'iOS, sur le fond de l'app.
    func plainGround() -> some View {
        scrollContentBackground(.hidden).background(Theme.ground)
    }
}

private enum Help {
    static let all: [(question: String, answer: String)] = [
        ("Quittance ou reçu ?", "La quittance prouve que tout le mois est payé. S’il manque une partie, la loi demande un reçu. L’app choisit "
            + "selon ce que vous avez noté."),
        ("Suis-je obligé de donner une quittance ?", "Oui, si le locataire la demande, et toujours gratuitement (article 21 de la loi du "
            + "6 juillet 1989)."),
        ("Puis-je l’envoyer par e-mail ?", "Oui, avec l’accord exprès du locataire. Gardez une trace écrite de cet accord."),
        ("Combien de temps la garder ?", "Le locataire garde ses quittances trois ans. Gardez votre exemplaire aussi longtemps."),
        ("Et si je change d’iPhone ?", "Les données suivent la sauvegarde de votre iPhone, sur iCloud ou sur un ordinateur."),
    ]
}

// MARK: Les pages de modification

private struct HomeEditor: View {
    let home: Home
    let delete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var address: Address
    @State private var asksDeletion = false

    init(home: Home, delete: @escaping () -> Void) {
        self.home = home
        self.delete = delete
        _address = State(initialValue: home.address)
    }

    var body: some View {
        EditorPage(title: "Adresse", canSave: address.isComplete) {
            home.address = address
            dismiss()
        } content: {
            Plaque(address: address)
            FieldGroup { AddressFields(address: $address) }
            Text("Les documents déjà établis ne changent pas.").font(.footnote).foregroundStyle(Theme.softInk)
            Button("Supprimer ce logement", role: .destructive) { asksDeletion = true }.frame(minHeight: 44)
        }
        .confirmationDialog("Supprimer ce logement ?", isPresented: $asksDeletion, titleVisibility: .visible) {
            Button("Supprimer le logement et ses quittances", role: .destructive, action: delete)
        } message: { Text("Le bail, les versements et tous les documents seront effacés. Envoyez-vous d’abord ceux à garder.") }
    }
}

private struct LeaseEditor: View {
    let lease: Lease
    @Environment(\.dismiss) private var dismiss
    @State private var tenants: [String]
    @State private var draft: LeaseDraft
    @State private var hasEnded: Bool
    @State private var end: Date
    @State private var addsTenant = false

    init(lease: Lease) {
        self.lease = lease
        _tenants = State(initialValue: lease.tenants)
        _draft = State(initialValue: LeaseDraft(start: lease.start.date(), dueDay: lease.dueDay, years: lease.years))
        _hasEnded = State(initialValue: lease.end != nil)
        _end = State(initialValue: (lease.end ?? max(Today.day, lease.start)).date())
    }

    var body: some View {
        EditorPage(title: "Locataires et bail", canSave: tenants.contains { !$0.isBlank }) {
            save()
            dismiss()
        } content: {
            FieldGroup { TenantFields(tenants: $tenants) }
            LeaseFields(draft: $draft)
            FieldGroup {
                Toggle("Le locataire part", isOn: $hasEnded.animation()).tint(Theme.enamel).padding(.vertical, 8)
                if hasEnded {
                    FieldDivider()
                    FormRow("Dernier jour") { DatePicker("Dernier jour", selection: $end, in: draft.start..., displayedComponents: .date) }
                }
            }
            if hasEnded {
                Text("Le dernier mois est calculé au prorata des jours occupés.").font(.footnote).foregroundStyle(Theme.softInk)
                Button("Ajouter le locataire suivant") {
                    save()
                    addsTenant = true
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .sheet(isPresented: $addsTenant) {
            if let home = lease.home {
                SetupFlow(mode: .tenant(home)) { _ in
                    addsTenant = false
                    dismiss()
                }
            }
        }
    }

    private func save() {
        lease.tenants = tenants.filter { !$0.isBlank }
        lease.start = Day(draft.start)
        lease.dueDay = draft.dueDay
        lease.years = draft.years
        lease.end = hasEnded ? Day(end) : nil
    }
}

private struct RentEditor: View {
    let lease: Lease
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RentDraft

    init(lease: Lease) {
        self.lease = lease
        let step = lease.rentStep(on: Today.day)
        _draft = State(initialValue: RentDraft(
            rent: step?.rent.typed ?? "", charges: step?.charges.typed ?? "", chargesKind: lease.chargesKind,
            receivesAid: lease.housingAid > .zero, aid: lease.housingAid.typed))
    }

    var body: some View {
        EditorPage(title: "Loyer et charges", canSave: draft.amounts != nil) {
            guard let amounts = draft.amounts else { return }
            lease.setRent(amounts.rent, charges: amounts.charges, from: RentPeriod(containing: Today.day))
            lease.chargesKind = draft.chargesKind
            lease.housingAid = amounts.aid
            dismiss()
        } content: {
            RentFields(draft: $draft)
            Text("Les nouveaux montants valent à partir de ce mois-ci. Les mois déjà notés ne changent pas.")
                .font(.footnote).foregroundStyle(Theme.softInk)
        }
    }
}

private struct LandlordEditor: View {
    let landlord: Landlord
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var address: Address

    init(landlord: Landlord) {
        self.landlord = landlord
        _name = State(initialValue: landlord.name)
        _address = State(initialValue: landlord.address)
    }

    var body: some View {
        EditorPage(title: "Bailleur", canSave: !name.isBlank && address.isComplete) {
            landlord.name = name
            landlord.address = address
            dismiss()
        } content: {
            FieldGroup {
                LabeledField("Prénom et nom, ou société", text: $name).textContentType(.name)
                FieldDivider()
                AddressFields(address: $address)
            }
            Text("Les documents déjà établis ne changent pas.").font(.footnote).foregroundStyle(Theme.softInk)
        }
    }
}

private struct SignatureEditor: View {
    let landlord: Landlord
    @Environment(\.dismiss) private var dismiss
    @State private var signature: Signature

    init(landlord: Landlord) {
        self.landlord = landlord
        _signature = State(initialValue: landlord.signature ?? Signature(strokes: []))
    }

    var body: some View {
        EditorPage(title: "Signature", canSave: true, scrolls: false) {
            landlord.signature = signature.isEmpty ? nil : signature
            dismiss()
        } content: { SignaturePad(signature: $signature) }
    }
}

/// Une page de réglages : ses champs, et « Enregistrer » en haut à droite.
struct EditorPage<Content: View>: View {
    let title: String
    let canSave: Bool
    var scrolls = true
    let save: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }.column().padding(.vertical, 20)
        }
        .scrollDisabled(!scrolls)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.ground)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save).disabled(!canSave) } }
    }
}

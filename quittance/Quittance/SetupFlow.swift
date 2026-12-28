import QuittanceData
import QuittanceEngine
import SwiftData
import SwiftUI

struct OnboardingScreen: View {
    var body: some View { SetupFlow(mode: .first) { _ in } }
}

/// Une question par écran. Sert au premier lancement, à l'ajout d'un logement et au changement de locataire.
struct SetupFlow: View {
    enum Mode { case first, home(Landlord), tenant(Home) }
    enum Step: Int { case landlord, home, tenants, rent, lease, signature }

    let mode: Mode
    let done: (Home) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var forward = true
    @State private var name = ""
    @State private var landlordAddress = Address(street: "", postalCode: "", city: "")
    @State private var homeAddress = Address(street: "", postalCode: "", city: "")
    @State private var tenants = [""]
    @State private var rent = RentDraft()
    @State private var lease = LeaseDraft()
    @State private var signature = Signature(strokes: [])

    private var steps: [Step] {
        switch mode {
        case .first: return [.landlord, .home, .tenants, .rent, .lease, .signature]
        case .home: return [.home, .tenants, .rent, .lease]
        case .tenant: return [.tenants, .rent, .lease]
        }
    }

    private var step: Step { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }
    /// Au premier lancement, il n'y a rien derrière la première question.
    private var canGoBack: Bool {
        if case .first = mode { return index > 0 }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {
            progress.column().padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { fields }
                    .column()
                    .padding(.vertical, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollDisabled(step == .signature)
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
        }
        .background(Theme.ground)
        .safeAreaInset(edge: .bottom) { nextButton }
        #if DEBUG
        .onAppear { fillForShot() }
        #endif
    }

    private var progress: some View {
        HStack(spacing: 10) {
            Button { index == 0 ? dismiss() : go(-1) } label: {
                Image(systemName: index == 0 ? "xmark" : "chevron.left").font(.body.weight(.bold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .foregroundStyle(Theme.accent)
            .opacity(canGoBack ? 1 : 0)
            .disabled(!canGoBack)
            .accessibilityLabel(index == 0 ? "Annuler" : "Question précédente")
            HStack(spacing: 4) {
                ForEach(steps.indices, id: \.self) { Capsule().fill($0 <= index ? Theme.accent : Theme.line).frame(height: 4) }
            }
            .accessibilityElement()
            .accessibilityLabel("Question \(index + 1) sur \(steps.count)")
            Color.clear.frame(width: 44, height: 44)
        }
    }

    private var nextButton: some View {
        VStack(spacing: 4) {
            Button(isLast ? "Terminer" : "Continuer") { isLast ? finish() : go(1) }
                .buttonStyle(FilledButtonStyle())
                .disabled(!isComplete)
            if step == .signature, signature.isEmpty {
                Button("Signer plus tard", action: finish).font(.headline).foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        .column()
        .padding(.vertical, 12)
        .background(Theme.ground)
    }

    @ViewBuilder private var fields: some View {
        switch step {
        case .landlord:
            FormTitle("Qui est le bailleur ?", "Son nom et son adresse figurent sur chaque quittance. Tout reste sur cet iPhone, sans compte.")
            FieldGroup {
                LabeledField("Prénom et nom, ou société", text: $name).textContentType(.name).textInputAutocapitalization(.words)
                FieldDivider()
                AddressFields(address: $landlordAddress)
            }
            Text(Legal.notice).font(.footnote).foregroundStyle(Theme.softInk)
        case .home:
            Plaque(address: homeAddress).animation(.default, value: homeAddress.streetNumber)
            FormTitle("Quel logement louez-vous ?")
            FieldGroup { AddressFields(address: $homeAddress) }
        case .tenants:
            FormTitle("Qui est locataire ?", "Ajoutez chaque personne qui a signé le bail.")
            FieldGroup { TenantFields(tenants: $tenants) }
        case .rent:
            FormTitle("Quel est le loyer ?")
            RentFields(draft: $rent)
        case .lease:
            FormTitle("Que dit le bail ?")
            LeaseFields(draft: $lease)
        case .signature:
            FormTitle("Votre signature", "Elle sera ajoutée à chaque document. Vous pourrez la refaire dans les réglages.")
            SignaturePad(signature: $signature)
        }
    }

    private var isComplete: Bool {
        switch step {
        case .landlord: return !name.isBlank && landlordAddress.isComplete
        case .home: return homeAddress.isComplete
        case .tenants: return tenants.contains { !$0.isBlank }
        case .rent: return rent.amounts != nil
        case .lease: return true
        case .signature: return !signature.isEmpty
        }
    }

    private func go(_ offset: Int) {
        forward = offset > 0
        withAnimation(.snappy) { index += offset }
    }

    private func finish() {
        guard let amounts = rent.amounts else { return }
        let start = Day(lease.start)
        let newLease = Lease(
            tenants: tenants.filter { !$0.isBlank }, start: start, trackedFrom: RentPeriod(containing: Today.day).first, rent: amounts.rent,
            charges: amounts.charges, chargesKind: rent.chargesKind, housingAid: amounts.aid, dueDay: lease.dueDay, years: lease.years)
        let home: Home
        switch mode {
        case .first:
            let landlord = Landlord(name: name, address: landlordAddress)
            if !signature.isEmpty { landlord.signature = signature }
            context.insert(landlord)
            home = Home(address: homeAddress)
            landlord.homes.append(home)
        case .home(let landlord):
            home = Home(address: homeAddress)
            landlord.homes.append(home)
        case .tenant(let existing):
            home = existing
        }
        home.leases.append(newLease)
        try? context.save()
        done(home)
    }

    #if DEBUG
    private func fillForShot() {
        guard let shot = Shot.requested, let step = shot.setupStep else { return }
        name = "Dominique Bernard"
        landlordAddress = Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon")
        homeAddress = Address(street: "12 rue des Lilas\n2e étage, porte gauche", postalCode: "69007", city: "Lyon")
        tenants = ["Camille Martin", "Alex Durand"]
        rent = RentDraft(rent: "600", charges: "50", receivesAid: true, aid: "200")
        signature = Shot.sampleSignature
        index = step.rawValue
    }
    #endif
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}

enum Legal {
    static let notice = "Quittance est un outil d'aide à la rédaction. Il ne remplace pas un conseil juridique."
}

import SwiftUI
import UIKit

struct ProofsTab: View {
    let report: Report
    let open: Bool
    let sell: () -> Void
    @Environment(Garage.self) private var garage
    @State private var copied = false
    @State private var whole = false
    /// Lire le message dans la langue de l'appli. Ce qui part reste dans celle de l'annonce.
    @State private var mine = false

    var body: some View {
        let ad = report.listing, message = Proofs.message(ad, report.faults), foreign = ad.tongue != Lang.app
        VStack(alignment: .leading, spacing: 12) {
            Card {
                Text(tr("Le message à envoyer")).font(.headline).foregroundStyle(Theme.ink)
                if foreign {
                    Text(tr("Écrit en {0}, la langue de l'annonce.", ad.tongue.name)).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    Toggle(tr("Me le traduire"), isOn: $mine).font(.subheadline.weight(.semibold)).tint(Theme.blue)
                }
                Text(foreign && mine ? Proofs.message(ad, report.faults, in: Lang.app) : message).font(.subheadline).foregroundStyle(Theme.ink).lineLimit(whole ? nil : 7).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Button(whole ? tr("Réduire") : tr("Lire tout le message")) { withAnimation { whole.toggle() } }.font(.subheadline.weight(.semibold)).frame(minHeight: 32)
                HStack(spacing: 10) {
                    Button { UIPasteboard.general.string = message; copied = true } label: { Label(copied ? tr("Copié") : tr("Copier"), systemImage: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton())
                    ShareLink(item: message) { Label(tr("Envoyer"), systemImage: "paperplane") }.buttonStyle(SoftButton())
                }
            }
            SectionTitle(tr("Vérifier le garage"))
            if let register = Register.of(ad.land) { RegisterCard(ad: ad, register: register) } else { CompanyCard(ad: ad) }
            SectionTitle(tr("Avant de payer")).id("paiement")
            PaymentCard(report: report)
            SectionTitle(tr("Preuves reçues : {0} sur {1}", report.received, report.proofs.count))
            if !open {
                Card {
                    Text(tr("Tacot peut lire les documents reçus et les comparer à l'annonce : kilométrages, dates, plaque, numéro de série.")).font(.subheadline).foregroundStyle(Theme.ink)
                    if garage.freeLeft { Button(tr("L'ouvrir gratuitement pour cette voiture")) { withAnimation { garage.useFree(on: ad.id) } }.buttonStyle(MainButton()) }
                    else { Button(tr("Voir le Pass"), action: sell).buttonStyle(MainButton()) }
                }
            }
            ForEach(report.proofs) { ProofCard(ad: ad, item: $0, open: open) }
            Text(tr("Tacot lit ce qui est écrit sur un document. Il ne peut pas dire si le document est authentique : demandez les originaux sur place.")).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ProofCard: View {
    let ad: Listing
    let item: ProofItem
    let open: Bool
    @Environment(Garage.self) private var garage

    var body: some View {
        let record = ad.proofs[item.id]
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(.headline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Menu {
                    Button(tr("Reçue"), systemImage: "checkmark") { set(.received) }
                    Button(tr("Refusée"), systemImage: "xmark") { set(.refused) }
                    Button(tr("Demandée"), systemImage: "hourglass") { set(.asked) }
                    if record != nil { Button(tr("Effacer"), systemImage: "arrow.uturn.backward", role: .destructive) { garage.update(ad.id) { $0.proofs[item.id] = nil } } }
                } label: {
                    HStack(spacing: 4) { Text(label(record)); Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
                        .font(.footnote.weight(.semibold)).foregroundStyle(color(record)).padding(.horizontal, 10).frame(minHeight: 34).background(color(record).opacity(0.13), in: Capsule())
                }
                .accessibilityLabel(tr("État : {0}", label(record)))
            }
            Text(item.why).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text(item.look).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            if open, let link = item.link, let name = item.linkName, let url = URL(string: link) { Link(destination: url) { Label(name, systemImage: "arrow.up.right.square") }.font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
            if let facts = record?.facts { FactsView(facts: facts, land: ad.land) }
            if open, item.readable {
                DocumentButtons(photo: record?.facts == nil ? tr("Lire la photo") : tr("Autre photo")) { lines in
                    let facts = DocumentReader.read(lines, land: ad.land)
                    garage.update(ad.id) { $0.proofs[item.id] = ProofRecord(state: .received, facts: facts) }
                }
            }
        }
    }

    private func set(_ state: ProofState) { garage.update(ad.id) { $0.proofs[item.id] = ProofRecord(state: state, facts: $0.proofs[item.id]?.facts) } }
    private func label(_ r: ProofRecord?) -> String {
        switch r?.state {
        case .received: return tr("Reçue")
        case .refused: return tr("Refusée")
        case .asked: return tr("Demandée")
        case nil: return tr("À demander")
        }
    }
    private func color(_ r: ProofRecord?) -> Color {
        switch r?.state {
        case .received: return Theme.green
        case .refused: return Theme.red
        case .asked: return Theme.amber
        case nil: return Theme.blue
        }
    }
}

struct FactsView: View {
    let facts: DocumentFacts
    let land: Land
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Lu sur le document : {0}", facts.kind.name(in: land).mid)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
            if let day = facts.latest { Row(tr("Dernière date"), day.text) }
            ForEach(Array(facts.readings.prefix(6).enumerated()), id: \.offset) { Row($0.element.day?.text ?? tr("Kilométrage"), Say.distance($0.element.km, land)) }
            if let plate = facts.plate { Row(tr("Immatriculation"), plate) }
            if let vin = facts.vin { Row(tr("Numéro de série"), vin) }
            if !facts.works.isEmpty { Row(tr("Travaux"), Say.list(facts.works.map(DocumentReader.work))) }
            if facts.critical || facts.major { Row(tr("Défaillance"), facts.critical ? tr("Critique") : tr("Majeure")) }
        }
        .padding(12).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Hors de France : Tacot vérifie le numéro, puis ouvre le registre officiel.
struct RegisterCard: View {
    let ad: Listing
    let register: Register
    @State private var query = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        let text = query.trimmingCharacters(in: .whitespaces), wrong = text.isEmpty ? nil : register.wrong(text)
        Card {
            Text(register.how).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            TextField(register.field, text: $query).autocorrectionDisabled().textInputAutocapitalization(.characters)
                .padding(.horizontal, 12).frame(minHeight: 46).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
            if let wrong { Text(wrong).font(.footnote).foregroundStyle(Theme.red).fixedSize(horizontal: false, vertical: true) }
            Button { if register.paste != nil, !text.isEmpty { UIPasteboard.general.string = text }; if let url = register.url(text) { openURL(url) } } label: { Label(register.button, systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton())
            if let paste = register.paste { Text(paste).font(.footnote).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
            Text(register.look).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { if query.isEmpty { query = ad.siren ?? (ad.sellerKind == .pro ? ad.seller ?? "" : "") } }
    }
}

struct CompanyCard: View {
    let ad: Listing
    @State private var query = ""
    @State private var answer: CompanyAnswer?
    @State private var asked = ""
    @State private var busy = false
    @State private var problem: String?

    private var byNumber: Bool { asked.filter { !$0.isWhitespace }.allSatisfy(\.isASCIIDigit) && !asked.isEmpty }

    var body: some View {
        Card {
            Text(tr("Cherchez le SIRET ou le nom dans l'Annuaire des Entreprises de l'État.")).font(.subheadline).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                TextField(tr("SIRET ou nom"), text: $query).autocorrectionDisabled().submitLabel(.search).onSubmit { Task { await search() } }
                    .padding(.horizontal, 12).frame(minHeight: 46).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
                Button(tr("Chercher")) { Task { await search() } }.buttonStyle(SoftButton()).frame(width: 110).disabled(query.count < 3 || busy)
            }
            if busy { ProgressView() }
            if let problem { Text(problem).font(.footnote).foregroundStyle(Theme.red).fixedSize(horizontal: false, vertical: true) }
            if let answer {
                Text(CompanySearch.sentence(answer, byNumber: byNumber)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                ForEach(answer.companies.prefix(byNumber ? 1 : 5)) { c in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(c.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(c.open ? tr("Ouverte") : tr("Fermée")).font(.footnote.weight(.bold)).foregroundStyle(c.open ? Theme.green : Theme.red)
                        }
                        Text(tr("SIREN {0}", c.siren) + (c.isCarTrade ? tr(" · automobile") : "") + (c.since.map { tr(" · créée en {0}", $0.prefix(4)) } ?? "")).font(.caption).foregroundStyle(Theme.soft)
                        Text(c.address).font(.caption).foregroundStyle(Theme.soft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text(tr("Seul le texte cherché est envoyé, à recherche-entreprises.api.gouv.fr.")).font(.caption).foregroundStyle(Theme.soft)
        }
        .onAppear { if query.isEmpty { query = ad.siren ?? (ad.sellerKind == .pro ? ad.seller ?? "" : "") } }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 3, !busy else { return }
        problem = nil
        answer = nil
        asked = text
        if byNumber, !CompanySearch.validNumber(text) {
            problem = tr("Ce numéro est faux : un SIREN a 9 chiffres, un SIRET 14, et le dernier est une clé de contrôle. Vérifiez la saisie, puis demandez au vendeur.")
            return
        }
        guard let url = CompanySearch.url(byNumber ? text.filter(\.isASCIIDigit) : text) else { return }
        busy = true
        defer { busy = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            answer = try CompanySearch.parse(data)
        } catch {
            problem = tr("L'annuaire ne répond pas. Réessayez dans un moment.")
        }
    }
}

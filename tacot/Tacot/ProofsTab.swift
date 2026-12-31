import PhotosUI
import SwiftUI
import UIKit

struct ProofsTab: View {
    let report: Report
    let open: Bool
    let sell: () -> Void
    @Environment(Garage.self) private var garage
    @State private var copied = false

    var body: some View {
        let ad = report.listing, message = Proofs.message(ad, report.proofs)
        VStack(alignment: .leading, spacing: 12) {
            Card {
                Text("Le message à envoyer").font(.headline).foregroundStyle(Theme.ink)
                Text(message).font(.subheadline).foregroundStyle(Theme.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button { UIPasteboard.general.string = message; copied = true } label: { Label(copied ? "Copié" : "Copier", systemImage: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton())
                    ShareLink(item: message) { Label("Envoyer", systemImage: "paperplane") }.buttonStyle(SoftButton())
                }
            }
            SectionTitle("Vérifier le garage")
            CompanyCard(ad: ad)
            SectionTitle("Preuves reçues : \(report.received) sur \(report.proofs.count)")
            if !open {
                Card {
                    Text("Tacot peut lire les documents reçus et les comparer à l'annonce : kilométrages, dates, plaque, numéro de série.").font(.subheadline).foregroundStyle(Theme.ink)
                    if garage.freeLeft { Button("L'ouvrir gratuitement pour cette voiture") { withAnimation { garage.useFree(on: ad.id) } }.buttonStyle(MainButton()) }
                    else { Button("Voir le Pass", action: sell).buttonStyle(MainButton()) }
                }
            }
            ForEach(report.proofs) { ProofCard(ad: ad, item: $0, open: open) }
            Text("Tacot lit ce qui est écrit sur un document. Il ne peut pas dire si le document est authentique : demandez les originaux sur place.").font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ProofCard: View {
    let ad: Listing
    let item: ProofItem
    let open: Bool
    @Environment(Garage.self) private var garage
    @State private var picked: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var problem = false

    var body: some View {
        let record = ad.proofs[item.id]
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(.headline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Menu {
                    Button("Reçue", systemImage: "checkmark") { set(.received) }
                    Button("Refusée", systemImage: "xmark") { set(.refused) }
                    Button("Demandée", systemImage: "hourglass") { set(.asked) }
                    if record != nil { Button("Effacer", systemImage: "arrow.uturn.backward", role: .destructive) { garage.update(ad.id) { $0.proofs[item.id] = nil } } }
                } label: {
                    HStack(spacing: 4) { Text(label(record)); Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
                        .font(.footnote.weight(.semibold)).foregroundStyle(color(record)).padding(.horizontal, 10).frame(minHeight: 34).background(color(record).opacity(0.13), in: Capsule())
                }
                .accessibilityLabel("État : \(label(record))")
            }
            Text(item.why).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text(item.look).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            if let facts = record?.facts { FactsView(facts: facts) }
            if open, item.readable {
                PhotosPicker(selection: $picked, maxSelectionCount: 5, matching: .images) { Label(record?.facts == nil ? "Lire la photo du document" : "Lire une autre photo", systemImage: "doc.text.viewfinder") }.buttonStyle(SoftButton())
            }
            if busy { ProgressView("Lecture…") }
            if problem { Text("Aucun texte lisible. Demandez une photo plus nette.").font(.footnote).foregroundStyle(Theme.red) }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await read(items) }
        }
    }

    private func read(_ items: [PhotosPickerItem]) async {
        busy = true
        problem = false
        defer { busy = false }
        let images = await Images.load(items)
        let lines = await Task.detached { images.flatMap { (try? TextReading.lines(in: $0)) ?? [] } }.value
        guard lines.joined().count > 12 else { problem = true; return }
        let facts = DocumentReader.read(lines)
        garage.update(ad.id) { $0.proofs[item.id] = ProofRecord(state: .received, facts: facts) }
    }

    private func set(_ state: ProofState) { garage.update(ad.id) { $0.proofs[item.id] = ProofRecord(state: state, facts: $0.proofs[item.id]?.facts) } }
    private func label(_ r: ProofRecord?) -> String {
        switch r?.state {
        case .received: return "Reçue"
        case .refused: return "Refusée"
        case .asked: return "Demandée"
        case nil: return "À demander"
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
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lu sur le document : \(facts.kind.name.lowercasedFirst)").font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
            if let day = facts.latest { Row("Dernière date", day.text) }
            ForEach(Array(facts.readings.prefix(6).enumerated()), id: \.offset) { Row($0.element.day?.text ?? "Kilométrage", Say.km($0.element.km)) }
            if let plate = facts.plate { Row("Immatriculation", plate) }
            if let vin = facts.vin { Row("Numéro de série", vin) }
            if !facts.works.isEmpty { Row("Travaux", Say.list(facts.works)) }
            if facts.critical || facts.major { Row("Défaillance", facts.critical ? "Critique" : "Majeure") }
        }
        .padding(12).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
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
            Text("Cherchez le SIRET ou le nom dans l'Annuaire des Entreprises de l'État.").font(.subheadline).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                TextField("SIRET ou nom", text: $query).autocorrectionDisabled().submitLabel(.search).onSubmit { Task { await search() } }
                    .padding(.horizontal, 12).frame(minHeight: 46).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
                Button("Chercher") { Task { await search() } }.buttonStyle(SoftButton()).frame(width: 110).disabled(query.count < 3 || busy)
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
                            Text(c.open ? "Ouverte" : "Fermée").font(.footnote.weight(.bold)).foregroundStyle(c.open ? Theme.green : Theme.red)
                        }
                        Text("SIREN \(c.siren)" + (c.isCarTrade ? " · automobile" : "") + (c.since.map { " · créée en \($0.prefix(4))" } ?? "")).font(.caption).foregroundStyle(Theme.soft)
                        Text(c.address).font(.caption).foregroundStyle(Theme.soft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Seul le texte cherché est envoyé, à recherche-entreprises.api.gouv.fr.").font(.caption).foregroundStyle(Theme.soft)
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
            problem = "Ce numéro est faux : un SIREN a 9 chiffres, un SIRET 14, et le dernier est une clé de contrôle. Vérifiez la saisie, puis demandez au vendeur."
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
            problem = "L'annuaire ne répond pas. Réessayez dans un moment."
        }
    }
}

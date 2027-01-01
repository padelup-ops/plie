import SwiftUI

/// Avant de payer : le RIB et les messages du vendeur, lus sur l'iPhone. Gratuit pour toutes les voitures.
struct PaymentCard: View {
    let report: Report
    @Environment(Garage.self) private var garage

    var body: some View {
        let ad = report.listing, p = ad.payment, found = report.findings.filter { $0.id.hasPrefix("paie-") }
        VStack(alignment: .leading, spacing: 12) {
            Card {
                Text(p == nil ? tr("Le vendeur vous envoie un RIB, ou vous parle de paiement ? Ajoutez la photo ou la capture. Tacot vérifie l'IBAN, le nom et la façon de payer.") :
                        tr("Un nouveau message ou un autre RIB ? Ajoutez-le : Tacot voit si le compte a changé."))
                    .font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                if let p {
                    ForEach(p.accounts, id: \.self) { Row(tr("Compte"), "\($0.text) · \(PaymentReader.countries[$0.country] ?? $0.country)") }
                    if let holder = p.holder { Row(tr("Au nom de"), holder) }
                    if p.isEmpty { Text(tr("Ni IBAN ni demande inhabituelle dans ce que Tacot a lu.")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink) }
                }
                DocumentButtons(photo: tr("Photo ou capture"), done: add)
                if p != nil { Button(tr("Effacer"), role: .destructive) { withAnimation { garage.update(ad.id) { $0.payment = nil } } }.font(.footnote).frame(minHeight: 32) }
                Text(tr("Gratuit. Tacot ne garde que le début et la fin de l'IBAN.")).font(.caption).foregroundStyle(Theme.soft)
            }
            ForEach(found) { FindingCard(finding: $0) }
        }
    }

    private func add(_ lines: [String]) {
        let new = PaymentReader.read(lines)
        withAnimation { garage.update(report.listing.id) { ad in
            var all = ad.payment ?? PaymentFacts()
            all.add(new)
            ad.payment = all
        } }
    }
}

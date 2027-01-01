import SwiftUI

struct CompareView: View {
    let open: (UUID) -> Void
    @Environment(Garage.self) private var garage
    @Environment(PassStore.self) private var pass
    @State private var chosen: Set<UUID> = []
    @State private var selling = false

    var body: some View {
        let ads = garage.ads.filter { chosen.contains($0.id) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if garage.ads.count > 2 { chooser }
                if ads.count < 2 {
                    Card { Text(tr("Choisissez au moins deux voitures.")).font(.headline).foregroundStyle(Theme.ink) }
                } else if pass.owned || ads.allSatisfy(\.sample) {
                    result(Compare.rank(ads.map(garage.report)))
                } else {
                    Card {
                        Text(tr("Laquelle choisir ?")).font(.sign(.title2)).foregroundStyle(Theme.ink)
                        Text(tr("Le Pass met vos voitures côte à côte et dit laquelle tient le mieux la route. Ou qu'il vaut mieux n'en prendre aucune.")).font(.subheadline).foregroundStyle(Theme.soft)
                        Button(tr("Voir le Pass")) { selling = true }.buttonStyle(MainButton())
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 32)
        }
        .background(Theme.ground)
        .navigationTitle(tr("Comparer")).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $selling) { PassView() }
        .onAppear {
            guard chosen.isEmpty else { return }
            // Exemples et vraies annonces ne se mélangent pas d'office.
            let own = garage.ads.filter { !$0.sample }
            chosen = Set((own.count > 1 ? own : garage.ads).prefix(4).map(\.id))
        }
    }

    private var chooser: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(garage.ads) { ad in
                    let on = chosen.contains(ad.id)
                    Button { if on { chosen.remove(ad.id) } else if chosen.count < 4 { chosen.insert(ad.id) } } label: {
                        Label(ad.carName, systemImage: on ? "checkmark.circle.fill" : "circle").font(.subheadline.weight(.semibold))
                            .foregroundStyle(on ? Theme.blue : Theme.soft).padding(.horizontal, 12).frame(minHeight: 44).background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func result(_ r: Ranking) -> some View {
        Card {
            Text(r.title).font(.sign(.largeTitle)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text(r.detail).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
        // Côte à côte dès que la place le permet.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 262), spacing: 14, alignment: .top)], spacing: 14) {
            ForEach(Array(r.reports.enumerated()), id: \.element.listing.id) { place, report in
                Button { open(report.listing.id) } label: { CompareCard(place: place + 1, report: report, best: report.listing.id == r.best) }.buttonStyle(.plain).modifier(Arrive(order: place + 1))
            }
        }
        Text(tr("Classement : alertes d'abord, puis preuves refusées, points à vérifier, et fiabilité du modèle au contrôle technique. Il change dès qu'une preuve arrive.")).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
    }
}

struct CompareCard: View {
    let place: Int
    let report: Report
    let best: Bool
    var body: some View {
        let ad = report.listing
        Card {
            // La plaque passe à la ligne quand la colonne est étroite.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    rank
                    Plate(name: ad.carName, year: ad.year).fixedSize()
                    Spacer(minLength: 0)
                    RoadSign(verdict: report.verdict, size: 44)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack { rank; Spacer(); RoadSign(verdict: report.verdict, size: 44) }
                    Plate(name: ad.carName, year: ad.year)
                }
            }
            Row(tr("Verdict"), report.verdict.title)
            Row(tr("Prix"), price(ad))
            Row(tr("Kilométrage"), ad.km.map { Say.distance($0, ad.land) })
            Row(tr("Remarques"), report.summary)
            Row(tr("Contrôle technique"), report.reliability.first.map(technical))
            Row(tr("Pannes connues"), report.faults.isEmpty ? tr("Aucune dans la base") : Say.plural(report.faults.count, tr("à surveiller"), tr("à surveiller")))
            Row(tr("Preuves reçues"), tr("{0} sur {1}", report.received, report.proofs.count))
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private var rank: some View { Text("\(place)").font(.sign(.largeTitle)).foregroundStyle(best ? Theme.blue : Theme.soft).frame(minWidth: 26) }

    private func technical(_ r: ReliabilityRow) -> String {
        switch r.level {
        case .better: return tr("{0} % d'échecs en moins", 100 - r.index)
        case .average: return tr("Dans la moyenne")
        case .worse: return tr("{0} % d'échecs en plus", r.index - 100)
        }
    }
    private func price(_ ad: Listing) -> String? {
        guard let p = ad.price else { return nil }
        guard ad.comparables.count >= 3 else { return Say.money(p, ad.land) }
        let mid = Rules.median(ad.comparables), gap = Int((Double(p - mid) / Double(max(mid, 1)) * 100).rounded())
        let sign = Lang.current == .en || Lang.current == .nl ? "%" : "\u{00A0}%"
        return Say.money(p, ad.land) + (gap == 0 ? "" : " (\(gap < 0 ? "−" : "+")\(abs(gap))\(sign))")
    }
}

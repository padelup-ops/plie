import SwiftUI

struct PassView: View {
    @Environment(PassStore.self) private var pass
    @Environment(\.dismiss) private var dismiss
    @State private var page: LegalPage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(pass.owned ? tr("Votre Pass est ouvert") : tr("Le Pass Tacot")).font(.sign(.largeTitle)).foregroundStyle(Theme.ink)
                    Text(pass.owned ? tr("Merci. Toutes vos voitures sont analysées en entier, pour toujours.") : tr("Un seul achat, pour toujours. Pas d'abonnement, pas de crédits à recharger.")).font(.body).foregroundStyle(Theme.ink)
                    Card {
                        Fact(icon: "arrow.left.arrow.right", text: tr("Comparez vos voitures et voyez laquelle tient la route."))
                        Fact(icon: "wrench.adjustable", text: tr("Fiabilité et pannes connues, pour chaque voiture."))
                        Fact(icon: "doc.text.viewfinder", text: tr("Lecture des documents du vendeur : kilométrages, dates, plaque."))
                        Fact(icon: "checklist", text: tr("Liste de contrôle pour la visite, adaptée au modèle."))
                    }
                    Card {
                        Text(tr("Toujours gratuit")).font(.headline).foregroundStyle(Theme.ink)
                        Text(tr("Vérifier autant d'annonces que vous voulez, contrôler un RIB avant de payer, suivre le prix, le message au vendeur, la recherche du garage, le dossier PDF, et une voiture analysée en entier.")).font(.subheadline).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    if !pass.owned {
                        Button { Task { await pass.buy() } } label: {
                            if pass.busy { ProgressView().tint(.white) } else { Text(pass.price.map { tr("Acheter le Pass, {0}", $0) } ?? tr("Acheter le Pass")) }
                        }
                        .buttonStyle(MainButton()).disabled(pass.busy)
                        Button(tr("Restaurer un achat")) { Task { await pass.restore() } }.buttonStyle(SoftButton()).disabled(pass.busy)
                    }
                    if let message = pass.message { Text(message).font(.subheadline).foregroundStyle(Theme.red) }
                    HStack(spacing: 18) {
                        Button(tr("Conditions")) { page = .terms }
                        Button(tr("Confidentialité")) { page = .privacy }
                    }
                    .font(.footnote).frame(minHeight: 32)
                }
                .padding(20)
            }
            .background(Theme.ground)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Label(tr("Fermer"), systemImage: "xmark") } } }
            .sheet(item: $page) { p in NavigationStack { LegalView(page: p).toolbar { ToolbarItem(placement: .cancellationAction) { Button { page = nil } label: { Label(tr("Fermer"), systemImage: "xmark") } } } } }
        }
        .task { await pass.load() }
        .onChange(of: pass.owned) { _, now in if now { dismiss() } }
    }
}

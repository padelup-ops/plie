import ReserveEngine
import SwiftUI

struct HelpView: View {
    @Environment(\.today) private var today

    var body: some View {
        let table = RateBook.bundled.table(on: today)
        List {
            entry("Que veut dire « à mettre de côté » ?",
                  "C'est ce que tu devras payer plus tard sur l'argent encaissé : cotisations sociales, formation professionnelle, taxe de chambre consulaire si elle te concerne, et impôt si tu as le versement libératoire.")
            entry("L'impôt sur le revenu est-il compté ?",
                  "Seulement avec le versement libératoire. Sinon, il dépend de tout ton foyer : Réserve ne peut pas l'estimer, garde une marge.")
            entry("Combien de temps dure l'ACRE ?",
                  "Jusqu'à la fin du troisième trimestre civil qui suit celui de ta création. Réserve revient au taux plein le lendemain.")
            entry("La taxe de chambre consulaire, c'est quoi ?", "\(Copy.consularHelp) Les professions libérales ne la paient pas.")
            entry("Que se passe-t-il au plafond micro ?",
                  "\(euros(table.microCeiling.services)) par an pour les services, \(euros(table.microCeiling.sales)) pour la vente. On quitte le régime micro après deux années de suite au-dessus.")
            entry("Et pour la TVA ?",
                  "Sous \(euros(table.vatExemption.services.base)) de services ou \(euros(table.vatExemption.sales.base)) de vente, tu ne la factures pas. Au-dessus du seuil majoré (\(euros(table.vatExemption.services.raised)) ou \(euros(table.vatExemption.sales.raised))), elle s'applique dès le jour du dépassement.")
            entry("Pourquoi mes seuils sont-ils plus bas la première année ?",
                  "Ils sont réduits au nombre de jours entre ta création et le 31 décembre.")
            entry("Je suis artisan et je vends aussi",
                  "Garde Artisanat comme activité principale, active le mode mixte dans les réglages, puis choisis Vente pour ces encaissements.")
            entry("Comment tenir mon livre des recettes ?",
                  "Note chaque encaissement à la date où tu reçois l'argent, avec le client et le numéro de facture dans le libellé, et le mode de paiement. Réserve Pro l'exporte depuis l'historique.")
            Section {
                Link("Ouvrir autoentrepreneur.urssaf.fr", destination: Copy.urssaf)
            } footer: {
                Text(Copy.disclaimer).foregroundStyle(Theme.secondary)
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Aide")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func euros(_ amount: Int) -> String { Fmt.euros(Money(euros: amount)) }

    private func entry(_ question: String, _ answer: String) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(question).font(.headline)
                Text(answer).foregroundStyle(Theme.secondary)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
        .listRowBackground(Theme.card)
    }
}

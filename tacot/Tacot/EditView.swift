import SwiftUI

/// Corriger ce que Tacot a mal lu, ou trancher une contradiction.
struct EditView: View {
    let ad: Listing
    @Environment(Garage.self) private var garage
    @Environment(\.dismiss) private var dismiss
    @State private var make: String
    @State private var model: String
    @State private var year: String
    @State private var km: String
    @State private var price: String
    @State private var fuel: Fuel?
    @State private var gearbox: Gearbox?
    @State private var seller: SellerKind
    @State private var land: Land

    init(ad: Listing) {
        self.ad = ad
        _make = State(initialValue: ad.make ?? "")
        _model = State(initialValue: ad.model ?? "")
        _year = State(initialValue: ad.year.map(String.init) ?? "")
        _km = State(initialValue: ad.km.map(String.init) ?? "")
        _price = State(initialValue: ad.price.map(String.init) ?? "")
        _fuel = State(initialValue: ad.fuel)
        _gearbox = State(initialValue: ad.gearbox)
        _seller = State(initialValue: ad.sellerKind)
        _land = State(initialValue: ad.land)
    }

    private var models: [String] {
        var seen = Set<String>()
        return Catalog.models.filter { $0.make == make && seen.insert($0.name).inserted }.map(\.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(tr("Pays de l'annonce"), selection: $land) { ForEach(Land.allCases) { Text($0.name).tag($0) } }
                } footer: { Text(tr("Il décide de la monnaie, des papiers et des règles. Si vous le changez, Tacot relit l'annonce.")) }
                Section(tr("La voiture")) {
                    Picker(tr("Marque"), selection: $make) {
                        Text(tr("Inconnue")).tag("")
                        ForEach(Catalog.makes.keys.sorted(), id: \.self) { Text(Catalog.shown(make: $0, in: land)).tag($0) }
                    }
                    .onChange(of: make) { _, _ in if !models.contains(model) { model = "" } }
                    Picker(tr("Modèle"), selection: $model) {
                        Text(tr("Inconnu")).tag("")
                        ForEach(models, id: \.self) { Text(Catalog.shown($0)).tag($0) }
                    }
                    number(tr("Année"), $year)
                    number(land.miles ? tr("Kilométrage en miles") : tr("Kilométrage"), $km)
                    number(tr("Prix en {0}", land.currency), $price)
                }
                Section {
                    Picker(tr("Carburant"), selection: $fuel) {
                        Text(tr("Selon l'annonce")).tag(Fuel?.none)
                        ForEach(Fuel.allCases, id: \.self) { Text($0.name).tag(Fuel?.some($0)) }
                    }
                    Picker(tr("Boîte"), selection: $gearbox) {
                        Text(tr("Selon l'annonce")).tag(Gearbox?.none)
                        ForEach(Gearbox.allCases, id: \.self) { Text($0.name).tag(Gearbox?.some($0)) }
                    }
                    Picker(tr("Vendeur"), selection: $seller) { ForEach(SellerKind.allCases, id: \.self) { Text($0.name).tag($0) } }
                } footer: { Text(tr("Une valeur corrigée remplace celle de l'annonce et lève la contradiction. Corrigez seulement ce qui est prouvé.")) }
            }
            .navigationTitle(tr("Corriger")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Enregistrer"), action: save) }
            }
        }
    }

    private func number(_ name: String, _ value: Binding<String>) -> some View {
        LabeledContent(name) { TextField(tr("Inconnu"), text: value).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
    }

    /// Seul ce qui a changé devient une correction : ouvrir puis enregistrer ne lève aucune alerte.
    private func save() {
        if land != ad.land { garage.move(ad.id, to: land) }
        garage.update(ad.id) { x in
            x.make = make.isEmpty ? nil : make
            x.model = model.isEmpty ? nil : model
            if Int(year) != ad.year { x.fixedYear = Int(year) }
            if Int(km) != ad.km { x.fixedKm = Int(km) }
            if Int(price) != ad.price { x.fixedPrice = Int(price) }
            if fuel != ad.fuel { x.fixedFuel = fuel }
            if gearbox != ad.gearbox { x.fixedGearbox = gearbox }
            x.sellerKind = seller
        }
        dismiss()
    }
}

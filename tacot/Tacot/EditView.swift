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
    }

    private var models: [String] {
        var seen = Set<String>()
        return Catalog.models.filter { $0.make == make && seen.insert($0.name).inserted }.map(\.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("La voiture") {
                    Picker("Marque", selection: $make) {
                        Text("Inconnue").tag("")
                        ForEach(Catalog.makes.keys.sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    .onChange(of: make) { _, _ in if !models.contains(model) { model = "" } }
                    Picker("Modèle", selection: $model) {
                        Text("Inconnu").tag("")
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                    number("Année", $year)
                    number("Kilométrage", $km)
                    number("Prix en €", $price)
                }
                Section {
                    Picker("Carburant", selection: $fuel) {
                        Text("Selon l'annonce").tag(Fuel?.none)
                        ForEach(Fuel.allCases, id: \.self) { Text($0.name).tag(Fuel?.some($0)) }
                    }
                    Picker("Boîte", selection: $gearbox) {
                        Text("Selon l'annonce").tag(Gearbox?.none)
                        ForEach(Gearbox.allCases, id: \.self) { Text($0.name).tag(Gearbox?.some($0)) }
                    }
                    Picker("Vendeur", selection: $seller) { ForEach(SellerKind.allCases, id: \.self) { Text($0.name).tag($0) } }
                } footer: { Text("Une valeur corrigée remplace celle de l'annonce et lève la contradiction. Corrigez seulement ce qui est prouvé.") }
            }
            .navigationTitle("Corriger").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer", action: save) }
            }
        }
    }

    private func number(_ name: String, _ value: Binding<String>) -> some View {
        LabeledContent(name) { TextField("Inconnu", text: value).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
    }

    /// Seul ce qui a changé devient une correction : ouvrir puis enregistrer ne lève aucune alerte.
    private func save() {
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

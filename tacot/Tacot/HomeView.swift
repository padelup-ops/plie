import PhotosUI
import SwiftUI

struct HomeView: View {
    @Environment(Garage.self) private var garage
    @Environment(PassStore.self) private var pass
    @State private var path: [Route] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var waiting: [Data] = []
    @State private var askGrouping = false
    @State private var picking = false
    @State private var pasting = false
    @State private var pasted = ""
    @State private var reading = false
    @State private var problem: String?
    @State private var sheet: Sheet?

    enum Route: Hashable { case car(UUID), compare }
    enum Sheet: String, Identifiable { case settings, pass; var id: String { rawValue } }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    if garage.ads.isEmpty { welcome } else { list }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Theme.ground)
            .navigationTitle("Tacot")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .settings } label: { Image(systemName: "gearshape") }.accessibilityLabel("Réglages")
                }
            }
            .safeAreaInset(edge: .bottom) { bar }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .car(let id): CarView(id: id)
                case .compare: CompareView(open: { path.append(.car($0)) })
                }
            }
        }
        .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: 8, matching: .images)
        .onChange(of: picked) { _, items in if !items.isEmpty { Task { await load(items) } } }
        .confirmationDialog("Ces images montrent-elles la même voiture ?", isPresented: $askGrouping, titleVisibility: .visible) {
            Button("Oui, une seule annonce") { let all = waiting; Task { await read([all]) } }
            Button("Non, une annonce par image") { let all = waiting; Task { await read(all.map { [$0] }) } }
            Button("Annuler", role: .cancel) { waiting = [] }
        }
        .alert("Annonce illisible", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("D'accord", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .sheet(isPresented: $pasting) { paste }
        .sheet(item: $sheet) { which in
            switch which {
            case .settings: SettingsView()
            case .pass: PassView()
            }
        }
        .overlay { if reading { ReadingOverlay() } }
        .onAppear(perform: openForCapture)
    }

    // MARK: Vide

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                RoadSign(verdict: .stop, size: 62)
                RoadSign(verdict: .careful, size: 62)
                RoadSign(verdict: .fine, size: 62)
            }
            .padding(.top, 20)
            Text("Cette annonce de voiture est‑elle fiable ?").font(.sign(.largeTitle)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text("Faites une capture d'écran de l'annonce, où qu'elle soit : Leboncoin, Facebook, TikTok… Tacot la lit et vous dit ce qui cloche.")
                .font(.body).foregroundStyle(Theme.soft)
            Card {
                Fact(icon: "iphone", text: "Tout est lu sur votre iPhone. Aucune image n'est envoyée.")
                Fact(icon: "infinity", text: "Vérifier une annonce est gratuit, sans limite.")
                Fact(icon: "text.book.closed", text: "Chaque remarque dit d'où elle vient.")
            }
            Button("Voir avec 3 annonces d'exemple") { garage.addSamples() }.buttonStyle(SoftButton())
        }
    }

    // MARK: Liste

    @ViewBuilder private var list: some View {
        if garage.ads.count > 1 {
            Button { path.append(.compare) } label: {
                HStack {
                    Image(systemName: "arrow.left.arrow.right")
                    Text("Comparer mes \(garage.ads.count) voitures").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                }
                .foregroundStyle(Theme.blue).padding(16).background(Theme.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.radius))
            }
            .buttonStyle(.plain)
        }
        ForEach(garage.ads) { ad in
            Button { path.append(.car(ad.id)) } label: { AdRow(report: garage.report(ad)) }
                .buttonStyle(.plain)
                .contextMenu { Button("Supprimer", systemImage: "trash", role: .destructive) { withAnimation { garage.delete(ad.id) } } }
        }
        if garage.ads.contains(where: \.sample) {
            Button("Retirer les exemples") { withAnimation { for ad in garage.ads where ad.sample { garage.delete(ad.id) } } }.buttonStyle(SoftButton())
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Button { picking = true } label: { Label("Ajouter une capture", systemImage: "photo.badge.plus") }.buttonStyle(MainButton())
            Button { pasting = true } label: { Image(systemName: "doc.on.clipboard").font(.headline) }
                .frame(width: 56, height: 52).foregroundStyle(Theme.blue).background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Coller le texte d'une annonce")
        }
        .padding(.horizontal, 16).padding(.vertical, 10).background(Theme.ground.opacity(0.94))
    }

    private var paste: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Collez tout le texte de l'annonce, avec le prix et le kilométrage.").font(.subheadline).foregroundStyle(Theme.soft)
                TextEditor(text: $pasted).scrollContentBackground(.hidden).padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12)).accessibilityLabel("Texte de l'annonce")
            }
            .padding(16).background(Theme.ground)
            .navigationTitle("Coller une annonce").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { pasting = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Vérifier") {
                        let id = garage.add(text: pasted)
                        pasted = ""
                        pasting = false
                        path = [.car(id)]
                    }
                    .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).count < 12)
                }
            }
        }
    }

    // MARK: Lire

    private func load(_ items: [PhotosPickerItem]) async {
        picked = []
        reading = true
        var images: [Data] = []
        for item in items { if let data = try? await item.loadTransferable(type: Data.self) { images.append(data) } }
        reading = false
        guard !images.isEmpty else { problem = "Ces images n'ont pas pu être ouvertes."; return }
        waiting = images
        if images.count == 1 { await read([images]) } else { askGrouping = true }
    }

    private func read(_ groups: [[Data]]) async {
        waiting = []
        reading = true
        defer { reading = false }
        var last: UUID?, missed = 0
        for group in groups {
            do { last = try await garage.add(images: group) } catch { missed += 1 }
        }
        if missed > 0 { problem = missed == 1 ? "Tacot n'a pas trouvé de texte sur une image. Essayez une capture plus nette." : "Tacot n'a pas trouvé de texte sur \(missed) images." }
        if groups.count == 1, let last { path = [.car(last)] }
    }

    private func openForCapture() {
        guard let screen = Launch.screen, path.isEmpty, sheet == nil else { return }
        let ids = garage.ads.map(\.id)
        switch screen {
        case "comparer": path = [.compare]
        case "pass": sheet = .pass
        case "reglages": sheet = .settings
        case "annonce", "annonce-bas", "fiabilite", "preuves", "visite": if let id = ids.first { path = [.car(id)] }
        case "annonce-ok", "fiabilite-ok": if let id = ids.last { path = [.car(id)] }
        default: break
        }
    }
}

struct Fact: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.blue).frame(width: 24).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ReadingOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Lecture de l'annonce…").font(.headline)
            }
            .padding(28).background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

struct AdRow: View {
    let report: Report
    var body: some View {
        let ad = report.listing
        Card {
            HStack(spacing: 14) {
                RoadSign(verdict: report.verdict, size: 52)
                VStack(alignment: .leading, spacing: 7) {
                    Plate(name: ad.carName, year: ad.year)
                    Text([ad.price.map(Say.euros), ad.km.map(Say.km)].compactMap { $0 }.joined(separator: " · ")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(report.summary + (ad.sample ? " · exemple" : "")).font(.footnote).foregroundStyle(Theme.soft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.soft)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ad.carName). \(report.verdict.title). \(report.summary)")
    }
}

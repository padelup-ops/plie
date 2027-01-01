import PhotosUI
import SwiftUI

struct HomeView: View {
    var replay: () -> Void = {}
    @Environment(Garage.self) private var garage
    @Environment(PassStore.self) private var pass
    @Environment(Desk.self) private var desk
    @Environment(\.horizontalSizeClass) private var across
    @State private var picked: [PhotosPickerItem] = []
    @State private var waiting: [Data] = []
    @State private var askGrouping = false
    @State private var picking = false
    @State private var pasting = false
    @State private var pasted = ""
    @State private var reading = false
    @State private var problem: String?
    @State private var sheet: Sheet?
    @State private var opened = false

    enum Sheet: String, Identifiable { case settings, pass; var id: String { rawValue } }

    var body: some View {
        @Bindable var desk = desk
        // Une seule mise en page : la liste seule sur un écran étroit, la liste et la fiche de chaque côté du pli sur l'iPhone Duo
        // ouvert. Le système passe de l'une à l'autre quand on plie, et range les boutons sous l'appareil photo.
        GeometryReader { screen in
            let half = (screen.size.width + screen.safeAreaInsets.leading + screen.safeAreaInsets.trailing) / 2
            NavigationSplitView(columnVisibility: $desk.columns, preferredCompactColumn: $desk.column) {
                front.navigationSplitViewColumnWidth(across == .regular ? half : 390)
            } detail: {
                // Sans ce minimum, le système poserait la liste par-dessus la fiche au lieu de les mettre côte à côte.
                back.navigationSplitViewColumnWidth(min: 280, ideal: half)
            }
            .navigationSplitViewStyle(.balanced)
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
            case .settings: SettingsView(replay: replay)
            case .pass: PassView()
            }
        }
        .overlay { if reading { ReadingOverlay() } }
        .onAppear(perform: openForCapture)
        .onChange(of: desk.incoming, initial: true) { _, files in if !files.isEmpty { receive(files) } }
        .onChange(of: across, initial: true) { _, now in
            // Deux pages : celle de droite montre tout de suite une voiture.
            if now == .regular, desk.page == nil, let ad = garage.ads.first { desk.page = .car(ad.id) }
            // Redépliée pendant une comparaison : elle reprend toute la largeur, une fois l'écran posé.
            if now == .regular, desk.page == .compare {
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    guard desk.page == .compare else { return }
                    desk.columns = .doubleColumn
                    try? await Task.sleep(for: .seconds(0.1))
                    withAnimation { desk.columns = .detailOnly }
                }
            }
        }
    }

    private var back: some View {
        @Bindable var desk = desk
        return NavigationStack(path: $desk.deeper) {
            Group {
                switch desk.page {
                case .car(let id): CarView(id: id).id(id)
                case .compare: CompareView(open: { desk.deeper.append($0) })
                case nil: EmptyPage()
                }
            }
            .navigationDestination(for: UUID.self) { CarView(id: $0) }
        }
    }

    // MARK: La liste

    private var front: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {
                    HeroView(title: headline.0, detail: headline.1, gap: geo.safeAreaInsets)
                    if garage.ads.isEmpty { welcome } else { list }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Theme.ground)
        }
        .navigationTitle("Tacot").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { sheet = .settings } label: { Label("Réglages", systemImage: "gearshape") }
            }
        }
        .safeAreaInset(edge: .bottom) { bar }
    }

    private var headline: (String, String) {
        guard !garage.ads.isEmpty else { return ("Cette annonce est‑elle fiable ?", "Une capture d'écran suffit.") }
        let reports = garage.ads.map(garage.report)
        let bad = reports.filter { $0.verdict == .stop }.count, good = reports.filter { $0.verdict == .fine }.count
        let title = Say.plural(reports.count, "voiture suivie", "voitures suivies")
        if good > 0 { return (title, good == 1 ? "Une sans alerte pour l'instant." : "\(good) sans alerte pour l'instant.") }
        if bad == reports.count { return (title, bad == 1 ? "Ne payez rien pour l'instant." : "Aucune à retenir pour l'instant.") }
        return (title, "Il manque encore des preuves.")
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Faites une capture d'écran de l'annonce, où qu'elle soit : Leboncoin, Facebook, TikTok… Tacot la lit et vous dit ce qui cloche.")
                .font(.body).foregroundStyle(Theme.soft)
            Card {
                Fact(icon: "iphone", text: "Tout est lu sur votre iPhone. Aucune image n'est envoyée.")
                Fact(icon: "infinity", text: "Vérifier une annonce est gratuit, sans limite.")
                Fact(icon: "text.book.closed", text: "Chaque remarque dit d'où elle vient.")
            }
            Button("Voir avec 3 annonces d'exemple") { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { garage.addSamples() } }.buttonStyle(SoftButton())
        }
    }

    // MARK: Liste

    @ViewBuilder private var list: some View {
        if garage.ads.count > 1 {
            Button { desk.show(.compare) } label: {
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
            Button { desk.show(.car(ad.id)) } label: { AdRow(report: garage.report(ad), chosen: across == .regular && desk.page == .car(ad.id)) }
                .buttonStyle(.plain)
                .contextMenu { Button("Supprimer", systemImage: "trash", role: .destructive) { withAnimation { desk.close(ad.id); garage.delete(ad.id) } } }
        }
        if garage.ads.contains(where: \.sample) {
            Button("Retirer les exemples") { withAnimation { for ad in garage.ads where ad.sample { desk.close(ad.id); garage.delete(ad.id) } } }.buttonStyle(SoftButton())
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Button { picking = true } label: { Label("Ajouter une capture", systemImage: "photo.badge.plus") }.buttonStyle(MainButton())
            Button { pasting = true } label: { Image(systemName: "doc.on.clipboard").font(.headline) }
                .frame(width: 56, height: 52).foregroundStyle(Theme.blue).background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Coller le texte d'une annonce")
        }
        .padding(.horizontal, 16).padding(.vertical, 10).background(Theme.ground)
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
                        desk.show(.car(id))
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
        if groups.count == 1, let last { desk.show(.car(last)) }
    }

    /// Des captures partagées depuis Photos ou une autre appli.
    private func receive(_ files: [URL]) {
        desk.incoming = []
        sheet = nil
        let images = files.compactMap { file -> Data? in
            let open = file.startAccessingSecurityScopedResource()
            defer { if open { file.stopAccessingSecurityScopedResource() } }
            let data = try? Data(contentsOf: file)
            // iOS dépose une copie dans la boîte de réception de l'appli : elle ne sert plus.
            if file.pathComponents.contains("Inbox") { try? FileManager.default.removeItem(at: file) }
            return data
        }
        guard !images.isEmpty else { problem = "Cette image n'a pas pu être ouverte."; return }
        waiting += images
        if waiting.count == 1 { let all = waiting; Task { await read([all]) } } else { askGrouping = true }
    }

    private func openForCapture() {
        guard let screen = Launch.screen, !opened else { return }
        opened = true
        let ids = garage.ads.map(\.id)
        switch screen {
        case "comparer": Task { try? await Task.sleep(for: .seconds(1)); desk.show(.compare) }
        case "pass": sheet = .pass
        case "reglages": sheet = .settings
        case "paiement":
            if let id = ids.first { garage.update(id) { $0.payment = Samples.payment }; desk.show(.car(id)) }
        case "suivi":
            if let id = ids.dropFirst().first { garage.update(id) { $0 = Samples.watched($0) }; desk.show(.car(id)) }
        case "dossier":
            if let ad = garage.ads.first { try? DossierPDF.data(Dossier.blocks(garage.report(ad), full: true), title: ad.carName).write(to: URL.documentsDirectory.appendingPathComponent("dossier.pdf")) }
        case "annonce", "annonce-bas", "fiabilite", "preuves", "visite": if let id = ids.first { desk.show(.car(id)) }
        case "annonce-ok", "fiabilite-ok": if let id = ids.last { desk.show(.car(id)) }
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

/// La page de droite quand aucune voiture n'est choisie (iPhone Duo ouvert).
struct EmptyPage: View {
    @State private var began = Date()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        VStack(spacing: 14) {
            Painted(paused: calm) { b, size, date in
                var r = Road(width: size.width, height: size.height, focus: 0...Double(size.width), ground: size.height - 40, top: 20)
                r.scale = 1
                r.scenes = false
                r.camera = scheme == .dark ? 3 : 1
                r.clock = calm ? 5 : date.timeIntervalSince(began)
                r.draw(&b)
            }
            .frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 28))
            Text("Votre voiture s'affichera ici").font(.sign(.title2)).foregroundStyle(Theme.ink)
            Text("Ajoutez une capture, ou touchez une annonce de la liste.").font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.ground)
    }
}

struct AdRow: View {
    let report: Report
    var chosen = false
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
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.blue, lineWidth: chosen ? 2.5 : 0))
        .accessibilityElement(children: .combine).accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityLabel("\(ad.carName). \(report.verdict.title). \(report.summary)")
    }
}

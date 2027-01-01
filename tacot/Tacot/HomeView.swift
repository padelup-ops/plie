import PhotosUI
import SwiftUI

struct HomeView: View {
    var replay: () -> Void = {}
    @Environment(Garage.self) private var garage
    @Environment(PassStore.self) private var pass
    @Environment(Desk.self) private var desk
    @Environment(\.horizontalSizeClass) private var across
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var picked: [PhotosPickerItem] = []
    @State private var scanner = Scanner()
    @State private var picking = false
    @State private var pasting = false
    @State private var pasted = ""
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
        .alert(tr("Annonce illisible"), isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(tr("D'accord"), role: .cancel) {}
        } message: { Text(problem ?? "") }
        .sheet(isPresented: $pasting) { paste }
        .sheet(item: $sheet) { which in
            switch which {
            case .settings: SettingsView(replay: replay)
            case .pass: PassView()
            }
        }
        .overlay { if scanner.on { ScanView(scanner: scanner).transition(.opacity.combined(with: .scale(scale: 1.03))) } }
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
                Button { sheet = .settings } label: { Label(tr("Réglages"), systemImage: "gearshape") }
            }
        }
        .safeAreaInset(edge: .bottom) { bar }
    }

    private var headline: (String, String) {
        guard !garage.ads.isEmpty else { return (tr("Cette annonce est‑elle fiable ?"), tr("Une capture d'écran suffit.")) }
        let reports = garage.ads.map(garage.report)
        let bad = reports.filter { $0.verdict == .stop }.count, good = reports.filter { $0.verdict == .fine }.count
        let title = Say.plural(reports.count, tr("voiture suivie"), tr("voitures suivies"))
        if good > 0 { return (title, good == 1 ? tr("Une sans alerte pour l'instant.") : tr("{0} sans alerte pour l'instant.", good)) }
        if bad == reports.count { return (title, bad == 1 ? tr("Ne payez rien pour l'instant.") : tr("Aucune à retenir pour l'instant.")) }
        return (title, tr("Il manque encore des preuves."))
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(tr("Faites une capture d'écran de l'annonce, où qu'elle soit : {0}, Facebook, TikTok… Tacot la lit et vous dit ce qui cloche.", garage.home.site))
                .font(.body).foregroundStyle(Theme.soft)
            Card {
                Fact(icon: "iphone", text: tr("Tout est lu sur votre iPhone. Aucune image n'est envoyée."))
                Fact(icon: "infinity", text: tr("Vérifier une annonce est gratuit, sans limite."))
                Fact(icon: "text.book.closed", text: tr("Chaque remarque dit d'où elle vient."))
            }
            Button(tr("Voir avec 3 annonces d'exemple")) { Task { await demo() } }.buttonStyle(SoftButton())
        }
    }

    // MARK: Liste

    @ViewBuilder private var list: some View {
        if garage.ads.count > 1 {
            Button { desk.show(.compare) } label: {
                HStack {
                    Image(systemName: "arrow.left.arrow.right")
                    Text(tr("Comparer mes {0} voitures", garage.ads.count)).font(.headline)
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
                .contextMenu { Button(tr("Supprimer"), systemImage: "trash", role: .destructive) { withAnimation { desk.close(ad.id); garage.delete(ad.id) } } }
        }
        if garage.ads.contains(where: \.sample) {
            Button(tr("Retirer les exemples")) { withAnimation { for ad in garage.ads where ad.sample { desk.close(ad.id); garage.delete(ad.id) } } }.buttonStyle(SoftButton())
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Button { picking = true } label: { Label(tr("Ajouter une capture"), systemImage: "photo.badge.plus") }.buttonStyle(MainButton())
            Button { pasting = true } label: { Image(systemName: "doc.on.clipboard").font(.headline) }
                .frame(width: 56, height: 52).foregroundStyle(Theme.blue).background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel(tr("Coller le texte d'une annonce"))
        }
        .padding(.horizontal, 16).padding(.vertical, 10).background(Theme.ground)
    }

    private var paste: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Collez tout le texte de l'annonce, avec le prix et le kilométrage.")).font(.subheadline).foregroundStyle(Theme.soft)
                TextEditor(text: $pasted).scrollContentBackground(.hidden).padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12)).accessibilityLabel(tr("Texte de l'annonce"))
            }
            .padding(16).background(Theme.ground)
            .navigationTitle(tr("Coller une annonce")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { pasting = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Vérifier")) {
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
        withAnimation(.easeOut(duration: 0.2)) { scanner.open() }
        var images: [Data] = []
        for item in items { if let data = try? await item.loadTransferable(type: Data.self) { images.append(data) } }
        await read(images)
    }

    /// Lit les captures, les range par voiture, et montre ce qui est trouvé.
    private func read(_ images: [Data]) async {
        scanner.calm = calm
        if !scanner.on { withAnimation(.easeOut(duration: 0.2)) { scanner.open() } }
        guard !images.isEmpty else { scanner.close(); problem = tr("Ces images n'ont pas pu être ouvertes."); return }
        var pages: [Garage.Page] = [], pictures: [Data: UIImage] = [:]
        for data in images {
            let picture = await Task.detached { UIImage(data: data)?.preparingThumbnail(of: Self.fit(UIImage(data: data)?.size)) }.value
            pictures[data] = picture
            scanner.look(at: picture)
            let began = Date()
            let page = await garage.page(data)
            if !page.lines.isEmpty { pages.append(page) }
            // Le trait de lumière a le temps d'un passage : sinon l'écran ne ferait que clignoter.
            await scanner.linger(since: began, images.count > 1 ? 0.5 : 1.0)
        }
        let groups = garage.sorted(pages), missed = images.count - pages.count
        var ads: [UUID] = []
        for group in groups {
            let ad = garage.add(group)
            ads.append(ad.id)
            desk.stamped.insert(ad.id)
            await scanner.tell(garage.report(ad), pages: group.map { (pictures[$0.image], $0.lines) }, quick: groups.count > 1)
        }
        if ads.count == 1 { desk.show(.car(ads[0])) }
        scanner.close()
        if missed > 0 { problem = missed == 1 ? tr("Tacot n'a pas trouvé de texte sur une image. Essayez une capture plus nette.") : tr("Tacot n'a pas trouvé de texte sur {0} images.", missed) }
    }

    /// Une capture de 1 200 points de large suffit à l'écran.
    nonisolated private static func fit(_ size: CGSize?) -> CGSize {
        guard let size, size.width > 1200 else { return size ?? CGSize(width: 1, height: 1) }
        return CGSize(width: 1200, height: size.height * 1200 / size.width)
    }

    /// Les exemples : la première annonce est analysée sous les yeux de l'utilisateur.
    private func demo() async {
        scanner.calm = calm
        withAnimation(.easeOut(duration: 0.2)) { scanner.open() }
        garage.addSamples()
        guard let ad = garage.ads.first else { scanner.close(); return }
        let page = SampleAd.page(Samples.ads(ad.land).first ?? [])
        scanner.look(at: page.image)
        await scanner.linger(since: Date(), 1.5)
        desk.stamped.insert(ad.id)
        await scanner.tell(garage.report(ad), pages: [page], quick: false)
        scanner.close()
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
        guard !images.isEmpty else { problem = tr("Cette image n'a pas pu être ouverte."); return }
        Task { await read(images) }
    }

    private func openForCapture() {
        guard let screen = Launch.screen, !opened else { return }
        opened = true
        let ids = garage.ads.map(\.id)
        switch screen {
        case "comparer": Task { try? await Task.sleep(for: .seconds(1)); desk.show(.compare) }
        case "analyse-1", "analyse-2", "analyse-3":
            if let ad = garage.ads.first { scanner.freeze(Int(screen.suffix(1)) ?? 1, garage.report(ad), SampleAd.page(Samples.ads(ad.land).first ?? [])) }
        case "analyse-film": Task { try? await Task.sleep(for: .seconds(1.5)); await demo() }
        case "pass": sheet = .pass
        case "reglages": sheet = .settings
        case "paiement":
            if let id = ids.first { garage.update(id) { $0.payment = Samples.payment($0.land) }; desk.show(.car(id)) }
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
            Text(tr("Votre voiture s'affichera ici")).font(.sign(.title2)).foregroundStyle(Theme.ink)
            Text(tr("Ajoutez une capture, ou touchez une annonce de la liste.")).font(.subheadline).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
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
                    Text([ad.price.map { Say.money($0, ad.land) }, ad.km.map { Say.distance($0, ad.land) }].compactMap { $0 }.joined(separator: " · ")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(report.summary + (ad.sample ? tr(" · exemple") : "")).font(.footnote).foregroundStyle(Theme.soft)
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

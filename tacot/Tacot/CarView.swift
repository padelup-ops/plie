import PhotosUI
import SwiftUI

struct CarView: View {
    let id: UUID
    @Environment(Garage.self) private var garage
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false
    @State private var selling = false

    private var tab: Desk.Tab { desk.tabs[id] ?? .ad }

    var body: some View {
        if let ad = garage.ad(id) {
            let report = garage.report(ad)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(report)
                        Picker(tr("Rubrique"), selection: .init(get: { tab }, set: { desk.tabs[id] = $0 })) { ForEach(Desk.Tab.allCases, id: \.self) { Text($0.name) } }.pickerStyle(.segmented)
                        switch tab {
                        case .ad: AdTab(report: report, edit: { editing = true })
                        case .reliability: if garage.isOpen(ad) { ReliabilityTab(report: report) } else { locked(ad, tr("la fiabilité de ce modèle et ses pannes connues")) }
                        case .proofs: ProofsTab(report: report, open: garage.isOpen(ad), sell: { selling = true })
                        case .visit: if garage.isOpen(ad) { VisitTab(report: report) } else { locked(ad, tr("la liste de contrôle pour la visite")) }
                        }
                        Color.clear.frame(height: 1).id("bas")
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 16).padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                .onDisappear { desk.stamped.insert(id) }
                .onAppear {
                    switch Launch.screen {
                    case "fiabilite", "fiabilite-ok": desk.tabs[id] = .reliability
                    case "preuves": desk.tabs[id] = .proofs
                    case "paiement":
                        desk.tabs[id] = .proofs
                        Task { try? await Task.sleep(for: .seconds(1)); reader.scrollTo("paiement", anchor: .top) }
                    case "suivi": Task { try? await Task.sleep(for: .seconds(1)); reader.scrollTo("suivi", anchor: .center) }
                    case "visite": desk.tabs[id] = .visit
                    case "annonce-bas": Task { try? await Task.sleep(for: .seconds(1)); reader.scrollTo("bas", anchor: .bottom) }
                    default: break
                    }
                }
            }
            .background(Theme.ground)
            .overlay { if desk.busy { ReadingOverlay() } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: DossierFile(name: tr("Tacot, {0}", ad.carName), blocks: Dossier.blocks(report, full: garage.isOpen(ad))), preview: SharePreview(tr("Dossier : {0}", ad.carName))) {
                            Label(tr("Partager le dossier (PDF)"), systemImage: "square.and.arrow.up")
                        }
                        Button(tr("Corriger les informations"), systemImage: "pencil") { editing = true }
                        Button(tr("Supprimer l'annonce"), systemImage: "trash", role: .destructive) { deleting = true }
                    } label: { Label(tr("Actions"), systemImage: "ellipsis.circle") }
                }
            }
            .sheet(isPresented: $editing) { EditView(ad: ad) }
            .sheet(isPresented: $selling) { PassView() }
            .confirmationDialog(tr("Supprimer cette annonce et ses documents ?"), isPresented: $deleting, titleVisibility: .visible) {
                Button(tr("Supprimer"), role: .destructive) { dismiss(); desk.close(id); garage.delete(id) }
            }
        } else {
            ContentUnavailableView(tr("Annonce supprimée"), systemImage: "car")
        }
    }

    private func header(_ r: Report) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Plate(name: r.listing.carName, year: r.listing.year, large: true)
            HStack(alignment: .center, spacing: 16) {
                StampedSign(verdict: r.verdict, first: !desk.stamped.contains(id))
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.verdict.title).font(.sign(.title)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    Text(r.summary).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
                }
            }
            .accessibilityElement(children: .combine)
            Text(r.verdict.advice).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            // Une seule chose à faire ensuite : demander les preuves. Le message est déjà écrit.
            if tab == .ad, r.listing.proofs.isEmpty {
                Button { withAnimation(.easeInOut(duration: 0.25)) { desk.tabs[id] = .proofs } } label: { Label(tr("Demander les preuves au vendeur"), systemImage: "paperplane.fill") }.buttonStyle(MainButton())
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func locked(_ ad: Listing, _ what: String) -> some View {
        Card {
            Text(tr("Analyse complète")).font(.sign(.title3)).foregroundStyle(Theme.ink)
            Text(tr("Elle ouvre {0}.", what)).font(.subheadline).foregroundStyle(Theme.soft)
            if garage.freeLeft {
                Button(tr("L'ouvrir gratuitement pour cette voiture")) { withAnimation { garage.useFree(on: ad.id) } }.buttonStyle(MainButton())
                Text(tr("Une voiture vous est offerte. Choisissez celle qui vous tente le plus.")).font(.footnote).foregroundStyle(Theme.soft)
            } else {
                Button(tr("Voir le Pass")) { selling = true }.buttonStyle(MainButton())
                Text(tr("Un seul achat, pour toutes vos voitures et pour toujours.")).font(.footnote).foregroundStyle(Theme.soft)
            }
        }
    }
}

// MARK: - Annonce

struct AdTab: View {
    let report: Report
    let edit: () -> Void
    @Environment(Garage.self) private var garage
    @Environment(Desk.self) private var desk
    @State private var picked: [PhotosPickerItem] = []
    @State private var pricePick: [PhotosPickerItem] = []
    @State private var again: [PhotosPickerItem] = []
    @State private var typed = ""
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var typing: Bool

    var body: some View {
        let ad = report.listing
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(report.findings.enumerated()), id: \.element.id) { i, f in FindingCard(finding: f).modifier(Arrive(order: i)) }
            SectionTitle(tr("Ce que Tacot a lu"))
            Card {
                Row(tr("Prix"), ad.price.map { Say.money($0, ad.land) })
                Row(tr("Année"), ad.year.map(String.init))
                Row(tr("Kilométrage"), ad.km.map { Say.distance($0, ad.land) })
                Row(tr("Carburant"), ad.fuel?.name ?? (ad.fuels.isEmpty ? nil : tr("Contradictoire")))
                Row(tr("Boîte"), ad.gearbox?.name ?? (ad.gearboxes.isEmpty ? nil : tr("Contradictoire")))
                Row(tr("Version"), ad.trim)
                Row(tr("Vendeur"), ad.seller ?? ad.sellerKind.name)
                Button(tr("Corriger"), action: edit).buttonStyle(SoftButton())
            }
            SectionTitle(tr("Situer le prix"))
            Card {
                Text(ad.comparables.isEmpty ? tr("Cherchez la même voiture sur un site d'annonces, puis ajoutez une capture des résultats ou tapez les prix.") :
                        tr("{0}, médiane {1}", Say.plural(ad.comparables.count, tr("prix relevé"), tr("prix relevés")), Say.money(Rules.median(ad.comparables), ad.land)))
                    .font(.subheadline).foregroundStyle(Theme.ink)
                if !ad.comparables.isEmpty { PriceStrip(price: ad.price, others: ad.comparables, land: ad.land) }
                HStack(spacing: 10) {
                    TextField(tr("Prix en {0}", ad.land.currency), text: $typed).keyboardType(.numberPad).focused($typing)
                        .padding(.horizontal, 12).frame(minHeight: 46).background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
                    Button(tr("Ajouter")) {
                        if let n = Int(typed), n >= 300 { garage.update(ad.id) { $0.comparables.append(n) } }
                        typed = ""
                        typing = false
                    }
                    .buttonStyle(SoftButton()).frame(width: 110).disabled(Int(typed) == nil)
                }
                PhotosPicker(selection: $pricePick, maxSelectionCount: 4, matching: .images) { Label(tr("Lire une capture de résultats"), systemImage: "photo") }.buttonStyle(SoftButton())
                if !ad.comparables.isEmpty { Button(tr("Effacer les prix relevés"), role: .destructive) { garage.update(ad.id) { $0.comparables = [] } }.font(.footnote).frame(minHeight: 32) }
            }
            SectionTitle(tr("Suivre l'annonce")).id("suivi")
            Card {
                Text(ad.history.isEmpty ? tr("Reprenez une capture dans quelques jours. Tacot vous dira si le prix ou le kilométrage a changé.") : tr("Ce que l'annonce affichait :"))
                    .font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(ad.history.enumerated()), id: \.offset) { _, s in Row(s.day.text, [s.price.map { Say.money($0, ad.land) }, s.km.map { Say.distance($0, ad.land) }].compactMap { $0 }.joined(separator: " · ")) }
                PhotosPicker(selection: $again, maxSelectionCount: 4, matching: .images) { Label(tr("Refaire le point"), systemImage: "arrow.triangle.2.circlepath") }.buttonStyle(SoftButton())
            }
            SectionTitle(tr("L'annonce"))
            Card {
                Text(ad.text).font(.footnote).foregroundStyle(Theme.soft).textSelection(.enabled)
                PhotosPicker(selection: $picked, maxSelectionCount: 4, matching: .images) { Label(tr("Ajouter une page de cette annonce"), systemImage: "photo.badge.plus") }.buttonStyle(SoftButton())
            }
        }
        .onChange(of: picked) { _, items in run(items) { try await garage.extend(ad.id, images: $0) }; picked = [] }
        .onChange(of: again) { _, items in run(items) { try await garage.refresh(ad.id, images: $0) }; again = [] }
        .onChange(of: pricePick) { _, items in
            let land = ad.land
            run(items) { images in
                let found = try await Task.detached { try images.flatMap { PriceReader.read(try TextReading.lines(in: $0), land) } }.value
                guard !found.isEmpty else { throw TextReading.Failure.unreadable }
                garage.update(ad.id) { $0.comparables += found }
            }
            pricePick = []
        }
        .onChange(of: busy) { _, now in withAnimation(.easeOut(duration: 0.2)) { desk.busy = now } }
        .alert(tr("Capture non ajoutée"), isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button(tr("D'accord"), role: .cancel) {} } message: { Text(problem ?? "") }
    }

    private func run(_ items: [PhotosPickerItem], _ work: @escaping ([Data]) async throws -> Void) {
        guard !items.isEmpty else { return }
        Task {
            busy = true
            defer { busy = false }
            do { try await work(await Images.load(items)) } catch Follow.Failure.otherCar(let name) {
                problem = tr("Cette capture montre une autre voiture ({0}). Ajoutez-la depuis la liste.", name)
            } catch { problem = tr("Tacot n'a rien pu lire sur cette image. Essayez une capture plus nette.") }
        }
    }
}

enum Images {
    static func load(_ items: [PhotosPickerItem]) async -> [Data] {
        var out: [Data] = []
        for item in items { if let data = try? await item.loadTransferable(type: Data.self) { out.append(data) } }
        return out
    }
}

struct FindingCard: View {
    let finding: Finding
    var body: some View {
        let color = Theme.color(finding.level)
        Card {
            Label { Text(finding.title).font(.headline).foregroundStyle(Theme.ink) } icon: { Image(systemName: Theme.icon(finding.level)).foregroundStyle(color) }
                .accessibilityLabel("\(Theme.word(finding.level)) : \(finding.title)")
            Text(finding.detail).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if !finding.quotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(finding.quotes.enumerated()), id: \.offset) { Text("« \($0.element) »").font(.footnote.italic()).foregroundStyle(Theme.soft) }
                }
            }
            if let action = finding.action {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "arrow.turn.down.right").font(.footnote.weight(.bold)).foregroundStyle(color).accessibilityHidden(true)
                    Text(action).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let link = finding.link.flatMap(URL.init) { Link(finding.linkName ?? tr("En savoir plus"), destination: link).font(.footnote.weight(.semibold)).frame(minHeight: 28) }
        }
    }
}

struct Row: View {
    let name: String
    let value: String?
    init(_ name: String, _ value: String?) { self.name = name; self.value = value }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.subheadline).foregroundStyle(Theme.soft)
            Spacer()
            Text(value ?? tr("Non trouvé")).font(.subheadline.weight(value == nil ? .regular : .semibold)).foregroundStyle(value == nil ? Theme.soft : Theme.ink).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Les prix relevés sur une ligne, et celui de l'annonce.
struct PriceStrip: View {
    let price: Int?
    let others: [Int]
    let land: Land
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var placed = Launch.screen != nil
    var body: some View {
        let all = others + [price].compactMap { $0 }
        let low = Double(all.min() ?? 0), span = max(Double(all.max() ?? 1) - low, 1)
        VStack(spacing: 6) {
            GeometryReader { g in
                let w = g.size.width - 16
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line).frame(height: 4).frame(maxHeight: .infinity)
                    ForEach(Array(others.enumerated()), id: \.offset) { x in
                        Circle().fill(Theme.soft).frame(width: 10, height: 10).offset(x: 3 + w * (Double(x.element) - low) / span)
                    }
                    if let price {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.blue).frame(width: 16, height: 16).rotationEffect(.degrees(45)).offset(x: placed || calm ? w * (Double(price) - low) / span : w / 2)
                    }
                }
            }
            .frame(height: 24)
            .onAppear { withAnimation(.spring(response: 0.8, dampingFraction: 0.65).delay(0.25)) { placed = true } }
            HStack {
                Text(Say.money(Int(low), land))
                Spacer()
                Text(Say.money(Int(low + span), land))
            }
            .font(.caption).foregroundStyle(Theme.soft)
            if price != nil {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.blue).frame(width: 9, height: 9).rotationEffect(.degrees(45))
                    Text(tr("Cette annonce"))
                    Circle().fill(Theme.soft).frame(width: 8, height: 8).padding(.leading, 10)
                    Text(tr("Vos relevés"))
                    Spacer()
                }
                .font(.caption).foregroundStyle(Theme.soft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Prix relevés de {0} à {1}", Say.money(others.min() ?? 0, land), Say.money(others.max() ?? 0, land)) + (price.map { ". " + tr("Cette annonce : {0}", Say.money($0, land)) } ?? ""))
    }
}

// MARK: - Fiabilité

struct ReliabilityTab: View {
    let report: Report
    @Environment(Garage.self) private var garage

    var body: some View {
        let ad = report.listing
        VStack(alignment: .leading, spacing: 12) {
            if report.reliability.isEmpty {
                Card {
                    Text(tr("Pas de chiffre pour cette voiture")).font(.headline).foregroundStyle(Theme.ink)
                    Text(ad.model == nil || ad.year == nil ? tr("Il faut le modèle et l'année. Complétez-les avec « Corriger ».") : tr("Trop peu de contrôles pour un chiffre sérieux. Tacot préfère ne rien dire."))
                        .font(.subheadline).foregroundStyle(Theme.soft)
                }
            }
            ForEach(Array(report.reliability.enumerated()), id: \.offset) { index, row in ReliabilityCard(row: row, several: report.reliability.count > 1) }
            if !report.faults.isEmpty {
                SectionTitle(tr("Pannes connues"))
                ForEach(report.faults) { FaultCard(match: $0, land: ad.land) }
            } else if ad.model != nil {
                SectionTitle(tr("Pannes connues"))
                Card { Text(tr("Aucune panne de moteur ou de boîte dans la base de Tacot pour cette version. Cela ne veut pas dire qu'elle n'en a pas.")).font(.subheadline).foregroundStyle(Theme.ink) }
            }
            if !report.reliability.isEmpty {
                Text(tr("Source : contrôles techniques passés au Royaume-Uni en 2024 (DVSA), sur {0} voitures.", Say.number(garage.knowledge.tests)) + (ad.land == .gb ? "" : " " + tr("Peu de pays publient ces chiffres par modèle. Mêmes voitures, mais climat et règles différents : lisez-les comme une tendance.")))
                    .font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ReliabilityCard: View {
    let row: ReliabilityRow
    let several: Bool
    var body: some View {
        let color = row.level == .better ? Theme.green : row.level == .worse ? Theme.red : Theme.blue
        Card {
            Text(several ? tr("Au contrôle technique, version {0}", row.fuel.name.mid) : tr("Au contrôle technique")).font(.headline).foregroundStyle(Theme.ink)
            Text(row.sentence.capitalizedFirst + ".").font(.subheadline.weight(.semibold)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            Gauge100(index: row.index, color: color)
            Text(tr("{0} % d'échecs au premier passage, sur {1} contrôles britanniques de voitures de {2} à {3}.", row.failPerMille / 10, Say.number(row.tests), String(row.from), String(row.to))).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            if !row.weak.isEmpty {
                Divider()
                Text(tr("Ses points faibles")).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                ForEach(row.weak, id: \.id) { w in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(w.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Text("× \(Say.tenth(w.times))").font(.sign(.headline)).foregroundStyle(Theme.ink)
                        }
                        Text(w.look).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(tr("{0}, {1} fois plus que les autres. {2}", w.name, Say.tenth(w.times), w.look))
                }
                Text(tr("× 2 : deux fois plus souvent que sur les voitures du même âge et du même kilométrage.")).font(.caption).foregroundStyle(Theme.soft)
            }
        }
    }
}

/// Où se place le modèle autour de la moyenne (100).
struct Gauge100: View {
    let index: Int
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var calm
    /// Le repère part de la moyenne, puis glisse à sa place.
    @State private var placed = Launch.screen != nil
    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                let mid = 60.0 / 140, at = placed || calm ? (min(max(Double(index), 40), 180) - 40) / 140 : mid
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line).frame(height: 6)
                    Rectangle().fill(Theme.soft).frame(width: 2, height: 18).offset(x: g.size.width * mid - 1)
                    Circle().fill(color).frame(width: 18, height: 18).overlay(Circle().stroke(Theme.card, lineWidth: 3)).offset(x: (g.size.width - 18) * at)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 22)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.6).delay(0.25)) { placed = true } }
            HStack { Text(tr("Moins d'échecs")); Spacer(); Text(tr("Plus d'échecs")) }.font(.caption).foregroundStyle(Theme.soft)
        }
        .accessibilityHidden(true)
    }
}

struct FaultCard: View {
    let match: FaultMatch
    let land: Land
    @State private var open = false
    var body: some View {
        let f = match.fault
        Card {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "wrench.adjustable.fill").foregroundStyle(match.serious ? Theme.red : Theme.amber).accessibilityHidden(true)
                Text(f.nom).font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Text(match.named ? tr("Cité dans l'annonce") : tr("Selon la version")).font(.caption.weight(.semibold)).foregroundStyle(Theme.soft)
            }
            Text(f.probleme).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if let note = match.note { Text(note).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
            if open {
                Lines(title: tr("À demander"), items: f.a_demander)
                Lines(title: tr("À vérifier sur place"), items: f.a_verifier_sur_place)
                if let help = f.prise_en_charge(in: land) { Lines(title: tr("Prise en charge du constructeur"), items: [help]) }
                Text(tr("Sources")).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                ForEach(f.sources, id: \.url) { s in if let url = URL(string: s.url) { Link(s.titre, destination: url).font(.footnote).frame(minHeight: 28, alignment: .leading) } }
            }
            Button(open ? tr("Réduire") : tr("Que demander, que vérifier, sources")) { withAnimation { open.toggle() } }.buttonStyle(SoftButton())
        }
    }
}

struct Lines: View {
    let title: String
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
            ForEach(items, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: - Visite

struct VisitTab: View {
    let report: Report
    @Environment(Garage.self) private var garage

    var body: some View {
        let steps = Visit.steps(report.listing, reliability: report.reliability, faults: report.faults)
        let all = steps.flatMap(\.items), done = all.filter { report.listing.visit[$0.id] != nil }.count
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("{0} sur {1} vérifiés", done, all.count)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.soft)
            ProgressView(value: Double(done), total: Double(max(all.count, 1))).tint(Theme.blue)
            ForEach(steps) { step in
                SectionTitle(step.title)
                Card { ForEach(step.items) { item in line(item); if item.id != step.items.last?.id { Divider() } } }
            }
        }
    }

    private func line(_ item: VisitItem) -> some View {
        let answer = report.listing.visit[item.id]
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(item.how).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            mark(item, .ok, "checkmark", Theme.green, answer, tr("Bon"))
            mark(item, .problem, "exclamationmark", Theme.red, answer, tr("Souci"))
        }
    }

    private func mark(_ item: VisitItem, _ value: VisitAnswer, _ icon: String, _ color: Color, _ answer: VisitAnswer?, _ name: String) -> some View {
        Button { garage.update(report.listing.id) { $0.visit[item.id] = answer == value ? nil : value } } label: {
            Image(systemName: icon).font(.subheadline.weight(.heavy)).foregroundStyle(answer == value ? Theme.card : color)
                .frame(width: 44, height: 44).background(answer == value ? color : color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) : \(item.title)").accessibilityAddTraits(answer == value ? .isSelected : [])
    }
}

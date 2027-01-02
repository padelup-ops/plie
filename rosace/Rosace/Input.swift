import SwiftUI
import PhotosUI
import Vision
import VisionKit

// La saisie rapide (une phrase suffit : « dentiste demain 15h ») et le scan d'un document
// (photo ou document scanné : l'image est jointe, le texte lu, la date et l'heure repérées).

struct InputScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = Parser.parse(clean)
        let when = Draft.when(parsed)
        let results = store.search(clean)
        VStack(spacing: 0) {
            ScreenHeader(L("Saisie"))
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "text.cursor").font(.system(size: 16)).foregroundStyle(Theme.ink3).padding(.top, 13)
                    TextField(L("Dentiste demain 15h… ou un mot à chercher"), text: $text, axis: .vertical)
                        .font(Theme.font(16))
                        .lineLimit(1...4)
                        .submitLabel(.done)
                        .focused($focused)
                        .padTarget(tap: { focused = true })
                        .padding(.vertical, 12)
                    if !text.isEmpty {
                        Tap({ text = "" }) {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(Theme.ink3)
                                .frame(width: 30, height: 44)
                        }
                        .accessibilityLabel(L("Effacer"))
                    }
                }
                .padding(.horizontal, 12)
                .card(radius: 12, border: focused ? Theme.accent.opacity(0.6) : Theme.line)

                if !clean.isEmpty {
                    if !when.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold))
                            Text(when).font(Theme.font(13, .semibold))
                        }
                        .foregroundStyle(Theme.accent)
                    }
                    HStack(spacing: 6) {
                        add("calendar", L("RDV"), .event, parsed)
                        add("checklist", L("Tâche"), .todo, parsed)
                        add("note.text", L("Note"), .memo, parsed)
                        add("tray", L("Boîte"), nil, parsed)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 0) {
                    if clean.isEmpty {
                        examples
                    } else if results.isEmpty {
                        Text(L("Rien de tel dans Rosace pour l’instant."))
                            .font(Theme.font(12.5))
                            .foregroundStyle(Theme.ink3)
                            .padding(.top, 8)
                    } else {
                        SectionTitle(text: L("Déjà dans Rosace") + " · " + String(results.count)).padding(.vertical, 6)
                        ForEach(results) { item in
                            SearchRow(item: item)
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .onAppear { if Launch.shot == nil { focused = true } }
        .onChange(of: ui.inputToken) { _, _ in focused = true }
        .onChange(of: text) { _, new in
            // La touche « retour » ferme le clavier.
            guard new.contains(where: \.isNewline) else { return }
            text = new.split(whereSeparator: \.isNewline).joined(separator: " ")
            focused = false
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: L("Essayez")).padding(.top, 6)
            ForEach([L("Dentiste demain 15h"), L("Dîner chez Mamie samedi 19h30-22h"), L("Acheter du pain"),
                     L("Renouveler le passeport 12/03")], id: \.self) { sample in
                Tap({ text = sample }) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.left").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink3)
                        Text(sample).font(Theme.font(14.5)).foregroundStyle(Theme.ink2)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 38)
                }
            }
        }
    }

    private func add(_ icon: String, _ label: String, _ kind: Kind?, _ parsed: Parsed) -> some View {
        Tap({ create(kind, parsed) }) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(label).font(Theme.font(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(kind == nil ? Theme.ink2 : Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(kind == nil ? Theme.seg : Theme.accent))
        }
    }

    private func create(_ kind: Kind?, _ parsed: Parsed) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var item = Item(kind: kind ?? .memo, title: clean)
        if let kind {
            Draft.apply(parsed, kind: kind, to: &item)
            if ui.tagFilter.count == 1, let only = ui.tagFilter.first { item.tagIDs = [only] }
        } else {
            item.inbox = true
        }
        store.upsert(item)
        Haptic.done()
        Sound.noted.play()
        text = ""
        let when = kind == .memo ? "" : Draft.when(parsed)
        ui.say(kind == nil ? L("Ajouté à la boîte") : (when.isEmpty ? L("Ajouté") : L("Ajouté") + " · " + when))
    }
}

/// Un résultat de recherche : n'importe quel élément, avec sa date s'il en a une.
struct SearchRow: View {
    let item: Item
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store

    var body: some View {
        Tap({ ui.open(item) }, hold: { ui.popup = .actions(ItemRef(item)) }) {
            HStack(spacing: 10) {
                Image(systemName: Theme.kindIcon(item.kind))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.kindColor(item.kind))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ItemText.title(item))
                        .font(Theme.font(15, .semibold))
                        .foregroundStyle(Theme.ink)
                        .strikethrough(store.finished(item))
                        .lineLimit(1)
                    if let start = store.due(item) ?? item.start {
                        Text(item.allDay ? Fmt.day(start) : Fmt.day(start) + " " + Fmt.time(start))
                            .font(Theme.font(12))
                            .foregroundStyle(Theme.ink2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink3)
            }
            .frame(minHeight: 48)
        }
        .itemMenu(ItemRef(item))
    }
}

// MARK: - Scan

enum OCR {
    /// Le texte lu sur une image, ligne par ligne.
    static func read(_ image: UIImage) -> String {
        // L'image est redessinée droite, à 2000 points de côté au plus.
        let longest = max(image.size.width, image.size.height)
        let ratio = longest > 2000 ? 2000 / longest : 1
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let flat = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cg = flat.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        switch Lang.current {
        case .ja: request.recognitionLanguages = ["ja-JP", "en-US"]
        case .fr: request.recognitionLanguages = ["fr-FR", "en-US"]
        case .de: request.recognitionLanguages = ["de-DE", "en-US"]
        case .en: request.recognitionLanguages = ["en-US", "fr-FR"]
        }
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}

struct DocumentCamera: UIViewControllerRepresentable {
    let done: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let done: ([UIImage]) -> Void

        init(done: @escaping ([UIImage]) -> Void) {
            self.done = done
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            for index in 0..<min(scan.pageCount, 6) { images.append(scan.imageOfPage(at: index)) }
            done(images)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            done([])
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            done([])
        }
    }
}

struct ScanScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var picked: PhotosPickerItem?
    @State private var choosing = false
    @State private var camera = false
    @State private var busy = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(L("Scan"))
            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("Un billet, une convocation, un mot de l’école : Rosace garde l’image, lit le texte et repère la date et l’heure. Vous vérifiez, puis vous enregistrez."))
                        .font(Theme.font(13.5))
                        .foregroundStyle(Theme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    Tap({
                        ui.need(.scan) {
                            if VNDocumentCameraViewController.isSupported {
                                camera = true
                            } else {
                                ui.say(L("Pas d’appareil photo ici"))
                            }
                        }
                    }) {
                        tile("doc.viewfinder", L("Scanner un document"), L("Avec l’appareil photo"), filled: true)
                    }
                    Tap({ ui.need(.scan) { choosing = true } }) {
                        tile("photo.on.rectangle", L("Choisir une image"), L("Capture d’écran, photo d’un billet"), filled: false)
                    }
                    PassHint(extra: .scan)
                    if busy {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(L("Lecture du texte…")).font(Theme.font(13.5)).foregroundStyle(Theme.ink2)
                        }
                        .padding(.top, 4)
                    }
                    Text(L("La lecture se fait sur l’appareil. Rien n’est envoyé."))
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.ink3)
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
        }
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .fullScreenCover(isPresented: $camera) {
            DocumentCamera { images in
                camera = false
                if !images.isEmpty { handle(images) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: picked) { _, entry in
            guard let entry else { return }
            picked = nil
            busy = true
            entry.loadTransferable(type: Data.self) { result in
                DispatchQueue.main.async {
                    if case .success(let data?) = result, let image = UIImage(data: data) {
                        handle([image])
                    } else {
                        busy = false
                        ui.say(L("Image illisible"))
                    }
                }
            }
        }
    }

    private func tile(_ icon: String, _ title: String, _ subtitle: String, filled: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(filled ? Color.white : Theme.accent)
                .frame(width: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(16, .bold)).foregroundStyle(filled ? Color.white : Theme.ink)
                Text(subtitle).font(Theme.font(12.5)).foregroundStyle(filled ? Color.white.opacity(0.85) : Theme.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 68)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(filled ? Theme.accent : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(filled ? Color.clear : Theme.line, lineWidth: 1))
        .contentShape(Rectangle())
    }

    /// Les images sont enregistrées, le texte lu, puis le détail s'ouvre déjà rempli.
    private func handle(_ images: [UIImage]) {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let names = images.compactMap { ImageStore.save($0) }
            let text = images.map { OCR.read($0) }.joined(separator: "\n")
            DispatchQueue.main.async {
                busy = false
                let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 2 }
                let parsed = Parser.parse(lines.prefix(12).joined(separator: " "))
                var item = Item(kind: .event, title: String((lines.first ?? L("Document scanné")).prefix(60)))
                var when = parsed
                when.title = ""
                Draft.apply(when, kind: parsed.day != nil || parsed.start != nil ? .event : .memo, to: &item)
                item.note = String(text.prefix(1500))
                item.images = names
                ui.present(item, isNew: true)
            }
        }
    }
}

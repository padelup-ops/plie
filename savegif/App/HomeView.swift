// SAVEGIF : l'accueil. Le même geste que sur le site : coller un lien X, le GIF s'ouvre.
import SwiftUI
import UIKit

struct HomeView: View {
    @Bindable private var model = AppModel.shared
    private var library = Library.shared
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var clipboardHasLink = false

    var body: some View {
        NavigationStack(path: $model.homePath) {
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Logo()
                        Spacer()
                    }
                    .padding(.top, 14)
                    Text(tr("Save any GIF from X/Twitter faster", "Enregistre n'importe quel GIF de X en un éclair"))
                        .font(.system(size: 26, weight: .bold, design: .monospaced))
                        .textCase(.uppercase)
                        .tracking(-1)
                        .lineSpacing(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.forest)
                        .padding(.top, library.items.isEmpty ? 80 : 34)
                    inputBox
                        .padding(.top, 20)
                    Text(statusText)
                        .font(.system(size: 13, weight: model.isError ? .semibold : .regular))
                        .foregroundStyle(model.isError ? Theme.red : Theme.gray)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .padding(.top, 6)
                    if library.items.isEmpty { welcome } else { recent }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.white)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkClipboard() }
        }
        .onChange(of: model.link) { _, _ in model.linkChanged() }
        .task { checkClipboard() }
    }

    private var statusText: String {
        if !model.message.isEmpty { return model.message }
        if clipboardHasLink, model.link.isEmpty {
            return tr("There is a link in your clipboard: tap Paste.", "Un lien est dans ton presse-papiers : touche Coller.")
        }
        return ""
    }

    private var inputBox: some View {
        HStack(spacing: 6) {
            TextField(tr("Paste X post link…", "Colle le lien d'un post X…"), text: $model.link)
                .font(.system(size: 15))
                .foregroundStyle(Theme.forest)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit {
                    focused = false
                    Task { await model.find() }
                }
                .padding(.leading, 12)
                .padding(.vertical, 8)
                .accessibilityLabel(tr("X post link", "Lien du post X"))
            if model.link.isEmpty {
                // Le bouton Coller du système : il lit le presse-papiers sans demander la permission à chaque fois.
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.first ?? ""
                    Task { @MainActor in model.paste(text) }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .tint(Theme.forest)
            } else {
                Button {
                    model.clear()
                    focused = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(Theme.gray)
                }
                .accessibilityLabel(tr("Clear", "Effacer"))
                Button {
                    focused = false
                    Task { await model.find() }
                } label: {
                    if model.busy {
                        ProgressView().tint(Theme.forest)
                    } else {
                        Text(tr("Find GIF", "Trouver"))
                    }
                }
                .buttonStyle(PillButtonStyle(kind: .lime, compact: true))
                .disabled(model.busy)
            }
        }
        .padding(5)
        .background(focused ? Color.white : Theme.mist, in: Capsule())
        .overlay(Capsule().stroke(focused ? Theme.lime : Color.clear, lineWidth: 2))
    }

    /// Premier lancement : ce que l'app sait faire, en trois lignes.
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            tip("square.and.arrow.up", tr("From X: Share › SaveGIF. No copy and paste.", "Depuis X : Partager › SaveGIF. Sans copier-coller."))
            tip("keyboard", tr("Your GIFs in every app, from the SaveGIF keyboard.", "Tes GIFs dans toutes tes apps, depuis le clavier SaveGIF."))
            tip("face.smiling", tr("Cut-out stickers for iMessage and WhatsApp.", "Des stickers détourés pour iMessage et WhatsApp."))
            Text(tr("No account. Nothing is collected.", "Sans compte. Rien n'est collecté."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.pale)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
        .padding(.top, 34)
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.forest)
                .frame(width: 40, height: 40)
                .background(Theme.lime, in: Circle())
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.gray)
            Spacer(minLength: 0)
        }
    }

    private var recent: some View {
        let shown = Array(library.items.prefix(9))
        return VStack(spacing: 10) {
            HStack {
                Text(tr("Recent", "Récents"))
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.forest)
                Spacer()
                Button {
                    model.tab = .library
                } label: {
                    HStack(spacing: 4) {
                        Text(tr("See all", "Tout voir"))
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                }
                .buttonStyle(PillButtonStyle(kind: .lime, compact: true))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(shown.indices, id: \.self) { i in
                    Button {
                        model.homePath.append(.detail(ids: shown.map(\.id), index: i))
                    } label: {
                        ThumbCell(item: shown[i])
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("GIF from @\(shown[i].author)", "GIF de @\(shown[i].author)"))
                }
            }
        }
        .padding(.top, 18)
    }

    /// Regarde seulement s'il y a un lien dans le presse-papiers, sans le lire (donc sans alerte du système).
    private func checkClipboard() {
        let wanted: Set<PartialKeyPath<UIPasteboard.DetectedValues>> = [\UIPasteboard.DetectedValues.probableWebURL]
        UIPasteboard.general.detectPatterns(for: wanted) { result in
            let found = (try? result.get())?.isEmpty == false
            Task { @MainActor in clipboardHasLink = found }
        }
    }
}

/// Une case carrée de la grille : la vignette du GIF, et un cœur s'il est en favori.
struct ThumbCell: View {
    var item: LibraryItem

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { ThumbView(id: item.id) }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if item.favorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.forest)
                        .padding(6)
                        .background(Theme.lime, in: Circle())
                        .padding(6)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct RouteView: View {
    var route: Route

    var body: some View {
        switch route {
        case .detail(let ids, let index): DetailView(ids: ids, index: index)
        case .editor(let id): EditorView(id: id)
        case .sticker(let id): StickerView(id: id)
        }
    }
}

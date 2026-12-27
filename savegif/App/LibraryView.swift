// SAVEGIF : la bibliothèque. Tous les GIFs enregistrés, la recherche par contenu, les favoris et les collections.
import SwiftUI

struct LibraryView: View {
    @Bindable private var model = AppModel.shared
    private var library = Library.shared
    @State private var query = Shot.route == "search" ? "bravo" : ""
    /// "all", "fav", ou le nom d'une collection.
    @State private var filter = "all"
    @State private var showStickers = false
    @State private var naming = false
    @State private var name = ""
    @State private var share: ShareItem?
    @State private var deleting: LibraryItem?

    private var shown: [LibraryItem] {
        library.filtered(query: query, favoritesOnly: filter == "fav",
                         collection: filter == "all" || filter == "fav" ? nil : filter)
    }

    var body: some View {
        NavigationStack(path: $model.libraryPath) {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tr("Library", "Bibliothèque"))
                            .font(.system(size: 28, weight: .heavy))
                            .tracking(-0.8)
                            .foregroundStyle(Theme.forest)
                        Spacer()
                        Text("\(library.items.count) GIF" + (library.items.count > 1 ? "s" : ""))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.pale)
                    }
                    .padding(.top, 14)
                    PillToggle(options: [(value: false, label: "GIFs"), (value: true, label: "Stickers (\(library.stickers.count))")],
                               selection: $showStickers)
                    if showStickers { stickers } else { gifs }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.white)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
        .sheet(item: $share) { ActivityView(url: $0.url) }
        .alert(tr("New collection", "Nouvelle collection"), isPresented: $naming) {
            TextField(tr("Name", "Nom"), text: $name)
            Button(tr("Add", "Ajouter")) {
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    library.addCollection(clean)
                    filter = clean
                }
                name = ""
            }
            Button(tr("Cancel", "Annuler"), role: .cancel) { name = "" }
        }
        .confirmationDialog(tr("Delete this GIF from your library?", "Supprimer ce GIF de ta bibliothèque ?"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Delete", "Supprimer"), role: .destructive) {
                if let item = deleting { library.delete(item.id) }
                deleting = nil
            }
            Button(tr("Cancel", "Annuler"), role: .cancel) { deleting = nil }
        }
    }

    @ViewBuilder private var gifs: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.gray)
            TextField(tr("Search: cat, laugh, a word in the GIF…", "Chercher : chat, rire, un mot du GIF…"), text: $query)
                .font(.system(size: 15))
                .foregroundStyle(Theme.forest)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.pale)
                }
                .accessibilityLabel(tr("Clear", "Effacer"))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(Theme.mist, in: Capsule())
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Chip(title: tr("All", "Tous"), selected: filter == "all") { filter = "all" }
                Chip(title: tr("Favorites", "Favoris"), icon: "heart.fill", selected: filter == "fav") { filter = "fav" }
                ForEach(library.collections, id: \.self) { name in
                    Chip(title: name, icon: "folder.fill", selected: filter == name) { filter = name }
                }
                Chip(title: tr("New", "Nouvelle"), icon: "plus", selected: false) { naming = true }
            }
        }
        let list = shown
        if list.isEmpty {
            empty(library.items.isEmpty
                  ? tr("No GIFs yet. Paste an X link on the Save tab.", "Pas encore de GIF. Colle un lien X dans l'onglet Enregistrer.")
                  : tr("No GIF matches.", "Aucun GIF ne correspond."))
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(list.indices, id: \.self) { i in
                    let item = list[i]
                    Button {
                        model.libraryPath.append(.detail(ids: list.map(\.id), index: i))
                    } label: {
                        ThumbCell(item: item)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(item) }
                    .accessibilityLabel(tr("GIF from @\(item.author)", "GIF de @\(item.author)"))
                }
            }
        }
    }

    @ViewBuilder private func menu(_ item: LibraryItem) -> some View {
        Button {
            library.toggleFavorite(item.id)
        } label: {
            Label(item.favorite ? tr("Remove from favorites", "Retirer des favoris") : tr("Add to favorites", "Ajouter aux favoris"),
                  systemImage: item.favorite ? "heart.slash" : "heart")
        }
        if !library.collections.isEmpty {
            Menu {
                ForEach(library.collections, id: \.self) { name in
                    Button {
                        library.toggle(collection: name, on: item.id)
                    } label: {
                        Label(name, systemImage: item.collections.contains(name) ? "checkmark" : "folder")
                    }
                }
            } label: {
                Label(tr("Collections", "Collections"), systemImage: "folder")
            }
        }
        Button(role: .destructive) {
            deleting = item
        } label: {
            Label(tr("Delete", "Supprimer"), systemImage: "trash")
        }
    }

    @ViewBuilder private var stickers: some View {
        if library.stickers.isEmpty {
            empty(tr("No stickers yet. Open a GIF and tap Sticker.", "Pas encore de sticker. Ouvre un GIF et touche Sticker."))
        } else {
            StickerGrid(stickers: library.stickers, share: $share)
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(Theme.pale)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
    }
}

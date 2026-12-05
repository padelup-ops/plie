import PhotosUI
import SwiftUI
import UIKit

/// La page « Photos » du panneau : accrocher des photos aux murs de la pièce, choisir leur cadre, les déplacer,
/// lancer le diaporama.
///
/// Les photos sont choisies dans le sélecteur du système (`PhotosPicker`) : l'app ne demande aucune autorisation et ne
/// voit que ce que l'utilisateur lui donne.
struct PhotosPage: View {
    @Bindable var desk: PhotoDesk
    let shop: Shop
    let arranger: Arranger

    /// La photo qu'on vient de choisir pour un nouveau cadre.
    @State private var picked: PhotosPickerItem?
    /// Les photos qu'on vient de choisir pour la réserve du diaporama.
    @State private var reserve: [PhotosPickerItem] = []
    /// Le cadre dont on voit les réglages.
    @State private var selectedID: String?
    @State private var loading = false
    @State private var note: String?

    private var selected: PhotoDesk.Item? {
        desk.items.first { $0.id == selectedID }
    }

    private var pro: Bool { shop.allows(.pro) }

    var body: some View {
        Form {
            addSection
            if !desk.items.isEmpty {
                framesSection
            }
            if let item = selected {
                styleSection(item)
                actionsSection(item)
            }
            slideshowSection
        }
        .scrollContentBackground(.hidden)
        .onChange(of: picked) { _, new in
            guard let new else { return }
            picked = nil
            note = nil
            loading = true
            let allowed: Bool = desk.canAddFree
            Task { @MainActor in
                var hung = false
                if let data = try? await new.loadTransferable(type: Data.self) {
                    hung = await desk.add(data)
                }
                loading = false
                if hung {
                    selectedID = desk.items.last?.id
                } else if allowed {
                    note = T("Cette photo n'a pas pu être lue.", "This photo could not be read.")
                }
            }
        }
        .onChange(of: reserve) { _, new in
            guard !new.isEmpty else { return }
            reserve = []
            loading = true
            Task { @MainActor in
                for entry in new {
                    if let data = try? await entry.loadTransferable(type: Data.self) {
                        await desk.addToPool(data)
                    }
                }
                loading = false
            }
        }
    }

    // MARK: Ajouter

    private var addSection: some View {
        Section {
            if desk.isFull {
                Label(T("Les murs sont pleins", "The walls are full"), systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            } else if desk.canAddFree {
                PhotosPicker(selection: $picked, matching: .images) {
                    addLabel(locked: false)
                }
                .disabled(loading)
            } else {
                // Au-delà des photos offertes : la page d'achat.
                Button {
                    _ = shop.require(.pro)
                } label: {
                    addLabel(locked: true)
                }
            }
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Ink.warn)
            }
        } footer: {
            if desk.items.isEmpty {
                Text(T("Choisis une photo : elle apparaît encadrée sur un mur de la pièce.",
                       "Pick a photo: it appears framed on a wall of the room."))
            }
        }
    }

    private func addLabel(locked: Bool) -> some View {
        HStack(spacing: 8) {
            Label(T("Ajouter une photo", "Add a photo"), systemImage: locked ? "lock.fill" : "plus.circle.fill")
            Spacer(minLength: 0)
            if loading {
                ProgressView()
            } else if !pro {
                Text(T("\(desk.items.count) sur \(Shop.freePhotos) gratuites", "\(desk.items.count) of \(Shop.freePhotos) free"))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Les cadres

    private var framesSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(desk.items.enumerated()), id: \.element.id) { index, item in
                        let chosen: Bool = item.id == selectedID
                        Button {
                            selectedID = chosen ? nil : item.id
                        } label: {
                            tile(desk.thumbnail(item), side: 60)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(chosen ? Ink.glow : Color.clear, lineWidth: 3)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(T("Photo \(index + 1)", "Photo \(index + 1)"))
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text(T("Sur les murs", "On the walls"))
        } footer: {
            if selected == nil {
                Text(T("Touche une photo pour changer son cadre, la déplacer ou la retirer.",
                       "Tap a photo to change its frame, move it or remove it."))
            }
        }
    }

    private func styleSection(_ item: PhotoDesk.Item) -> some View {
        Section {
            ChoiceGrid(items: FrameStyle.allCases) { style in
                ChoiceTile(title: style.name, symbol: style.symbol, selected: item.style == style,
                           locked: !shop.allows(style.access)) {
                    desk.setStyle(style, for: item)
                }
            }
        } header: {
            Text(T("Le cadre", "The frame"))
        }
    }

    private func actionsSection(_ item: PhotoDesk.Item) -> some View {
        Section {
            Button(T("Déplacer, agrandir", "Move, resize")) {
                arranger.begin(desk.key(item), title: T("La photo", "The photo"))
            }
            Button(T("Retirer", "Remove"), role: .destructive) {
                if arranger.key == desk.key(item) { arranger.done() }
                selectedID = nil
                desk.remove(item)
            }
        } footer: {
            Text(T("Glisse le cadre sur son mur et pince pour changer sa taille. « Autre mur » le fait passer sur le mur voisin.",
                   "Drag the frame along its wall and pinch to resize it. “Other wall” moves it to the next wall."))
        }
    }

    // MARK: Le diaporama

    private var slideshowSection: some View {
        Section {
            Toggle(isOn: $desk.slideshow) {
                HStack(spacing: 6) {
                    Text(T("Diaporama", "Slideshow"))
                    if !pro {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Ink.warn)
                            .accessibilityLabel(T("à débloquer", "locked"))
                    }
                }
            }
            if desk.slideshow {
                Picker(T("Changer toutes les", "Change every"), selection: $desk.slideshowMinutes) {
                    ForEach(PhotoDesk.intervals, id: \.self) { minutes in
                        Text(PhotosPage.intervalText(minutes)).tag(minutes)
                    }
                }
                .pickerStyle(.menu)
                if desk.pool.count < PhotoDesk.maxPool {
                    PhotosPicker(selection: $reserve, maxSelectionCount: PhotoDesk.maxPool - desk.pool.count, matching: .images) {
                        Label(T("Ajouter à la réserve", "Add to the reserve"), systemImage: "rectangle.stack.badge.plus")
                    }
                    .disabled(loading)
                }
                if !desk.pool.isEmpty {
                    poolRow
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if desk.slideshow {
                    Text(T("Les cadres changent de photo l'un après l'autre. La réserve : des photos en plus, qui passent dans les cadres sans avoir le leur.",
                           "The frames change photo one after the other. The reserve: extra photos that pass through the frames without one of their own."))
                }
                Label(T("Tes photos restent sur cet appareil.", "Your photos stay on this device."), systemImage: "lock.shield")
            }
        }
    }

    /// Les photos de la réserve : une rangée de vignettes, chacune avec sa croix pour la retirer.
    private var poolRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(desk.pool, id: \.self) { file in
                    tile(desk.thumbnail(file: file), side: 52)
                        .overlay(alignment: .topTrailing) {
                            Button {
                                desk.removeFromPool(file)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(Color.white, Color.black.opacity(0.65))
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .offset(x: 9, y: -9)
                            .accessibilityLabel(T("Retirer de la réserve", "Remove from the reserve"))
                        }
                }
            }
            .padding(.top, 8)
            .padding(.trailing, 8)
        }
    }

    // MARK: Les briques

    /// Une vignette carrée. Sans image (elle n'est pas encore prête) : un symbole.
    private func tile(_ image: UIImage?, side: CGFloat) -> some View {
        ZStack {
            Color.white.opacity(0.08)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(Ink.dim)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static func intervalText(_ minutes: Int) -> String {
        if minutes >= 60 { return T("1 heure", "1 hour") }
        if minutes == 1 { return T("1 minute", "1 minute") }
        return T("\(minutes) minutes", "\(minutes) minutes")
    }
}

import SwiftUI
import UniformTypeIdentifiers

/// La page « Objets 3D » du panneau : importer ses propres modèles 3D, les poser sur le sol de la pièce, les montrer
/// ou les cacher, les faire tourner sur un présentoir, les déplacer, les supprimer.
///
/// Les fichiers sont choisis dans le sélecteur du système (`fileImporter`) : l'app ne demande aucune autorisation et
/// ne voit que le fichier que l'utilisateur lui donne.
struct ModelsPage: View {
    let desk: ModelDesk
    let shop: Shop
    let arranger: Arranger

    /// Le sélecteur de fichiers est ouvert.
    @State private var picking = false

    private var pro: Bool { shop.allows(.pro) }

    /// Ce que le sélecteur laisse choisir : USDZ, USD et scènes SceneKit, puis OBJ et DAE, que le système ne connaît
    /// que par leur extension.
    private static let types: [UTType] = {
        var all: [UTType] = [UTType.usdz, UTType.usd, UTType.sceneKitScene]
        let extras: [String] = ["usda", "usdc", "scn", "obj", "dae"]
        for name in extras {
            if let type = UTType(filenameExtension: name), !all.contains(type) { all.append(type) }
        }
        return all
    }()

    var body: some View {
        Form {
            addSection
            ForEach(desk.items) { item in
                itemSection(item)
            }
        }
        .scrollContentBackground(.hidden)
        .fileImporter(isPresented: $picking, allowedContentTypes: ModelsPage.types, onCompletion: { result in
            // Sélecteur fermé sans rien choisir : il n'y a rien à faire.
            guard case .success(let url) = result else { return }
            Task { @MainActor in
                _ = await desk.add(from: url)
            }
        })
    }

    // MARK: Importer

    private var addSection: some View {
        Section {
            if desk.isFull {
                Label(T("Le sol est plein", "The floor is full"), systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            } else if desk.canAddFree {
                Button {
                    desk.lastError = nil
                    picking = true
                } label: {
                    addLabel(locked: false)
                }
                .disabled(desk.importing)
            } else {
                // Au-delà de l'objet offert : la page d'achat.
                Button {
                    _ = shop.require(.pro)
                } label: {
                    addLabel(locked: true)
                }
            }
            if let error = desk.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Ink.warn)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if desk.items.isEmpty {
                    Text(T("Choisis un modèle 3D : il apparaît posé sur le sol de la pièce, en relief.",
                           "Pick a 3D model: it appears standing on the floor of the room, in depth."))
                }
                Text(T("Formats : USDZ (le plus sûr), USD, SCN, OBJ, DAE. 60 Mo au plus par fichier.",
                       "Formats: USDZ (the safest), USD, SCN, OBJ, DAE. Up to 60 MB per file."))
                Label(T("Tes fichiers restent sur cet appareil.", "Your files stay on this device."), systemImage: "lock.shield")
                Text(T("Dans la scène vide, tes objets se manipulent au doigt : glisse pour les faire tourner, pince pour les agrandir, appuie un instant puis glisse pour les déplacer, touche deux fois pour les remettre droits.",
                       "In the empty scene you handle your objects with your fingers: drag to turn them, pinch to resize, press for a moment then drag to move them, double-tap to set them upright again."))
            }
        }
    }

    private func addLabel(locked: Bool) -> some View {
        HStack(spacing: 8) {
            Label(T("Importer un modèle 3D", "Import a 3D model"), systemImage: locked ? "lock.fill" : "plus.circle.fill")
            Spacer(minLength: 0)
            if desk.importing {
                ProgressView()
            } else if !pro {
                Text(T("\(desk.items.count) sur \(ModelDesk.freeModels) gratuit", "\(desk.items.count) of \(ModelDesk.freeModels) free"))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Les objets

    /// Un objet de la liste : son nom et son interrupteur, puis ses réglages.
    private func itemSection(_ item: ModelDesk.Item) -> some View {
        let name: String = desk.key(item)
        return Section {
            Toggle(isOn: Binding<Bool>(get: { item.visible }, set: { on in
                if !on, arranger.key == name { arranger.done() }
                desk.setVisible(on, for: item)
            })) {
                HStack(spacing: 8) {
                    Image(systemName: "cube")
                        .foregroundStyle(Ink.glow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .lineLimit(1)
                        Text(item.visible ? T("Dans la pièce", "In the room") : T("Rangé", "Put away"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityLabel(T("Afficher \(item.name)", "Show \(item.name)"))
            if item.visible {
                Toggle(T("Tourne lentement", "Spins slowly"),
                       isOn: Binding<Bool>(get: { item.spins }, set: { on in desk.setSpins(on, for: item) }))
                Button(T("Déplacer, agrandir, tourner", "Move, resize, turn")) {
                    arranger.begin(name, title: T("L'objet", "The object"))
                }
            }
            if item.heavy {
                Label(T("Modèle très détaillé : la pièce peut ralentir.", "Very detailed model: the room may slow down."),
                      systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Ink.warn)
            }
            Button(T("Supprimer", "Delete"), role: .destructive) {
                if arranger.key == name { arranger.done() }
                desk.remove(item)
            }
        }
    }
}

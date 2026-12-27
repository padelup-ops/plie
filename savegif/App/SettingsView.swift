// SAVEGIF : « Clavier et plus ». Comment activer le clavier, partager depuis X, les raccourcis déjà créés,
// la synchro iCloud, et ce que l'app fait (et ne fait pas) de tes données.
import AppIntents
import SwiftUI
import UIKit

struct SettingsView: View {
    private var library = Library.shared
    @State private var icloud = CloudSync.enabled

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text(tr("Keyboard & more", "Clavier et plus"))
                        .font(.system(size: 28, weight: .heavy))
                        .tracking(-0.8)
                        .foregroundStyle(Theme.forest)
                    Spacer()
                }
                .padding(.top, 14)
                proCard
                card("keyboard", tr("SaveGIF keyboard", "Clavier SaveGIF")) {
                    step(1, tr("Settings › General › Keyboard › Keyboards › Add New Keyboard › SaveGIF.",
                               "Réglages › Général › Clavier › Claviers › Ajouter un clavier › SaveGIF."))
                    step(2, tr("Tap SaveGIF in that list and turn on Allow Full Access.",
                               "Touche SaveGIF dans cette liste et active « Autoriser l'accès complet »."))
                    step(3, tr("In any app: hold the globe key, pick SaveGIF, tap a GIF, paste.",
                               "Dans n'importe quelle app : maintiens la touche globe, choisis SaveGIF, touche un GIF, colle."))
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Label(tr("Open Settings", "Ouvrir les réglages"), systemImage: "gear")
                    }
                    .buttonStyle(PillButtonStyle(kind: .lime))
                    if !ProStore.shared.isPro {
                        note(tr("The keyboard is part of SaveGIF Pro.", "Le clavier fait partie de SaveGIF Pro."))
                    }
                    note(tr("Full Access is only used to copy the GIF you tap. The keyboard has no letters: it cannot read what you type, and it sends nothing.",
                            "L'accès complet sert seulement à copier le GIF que tu touches. Le clavier n'a pas de lettres : il ne peut pas lire ce que tu écris, et il n'envoie rien."))
                }
                card("square.and.arrow.up", tr("From X, no copy and paste", "Depuis X, sans copier-coller")) {
                    step(1, tr("On a post, tap Share, then SaveGIF.", "Sur un post, touche Partager, puis SaveGIF."))
                    step(2, tr("Not in the list? Scroll the row of apps to More and turn SaveGIF on.",
                               "Absent de la liste ? Fais défiler la rangée d'apps jusqu'à « Plus » et active SaveGIF."))
                    note(tr("The GIF lands in your library and in your keyboard, without leaving X.",
                            "Le GIF arrive dans ta bibliothèque et dans ton clavier, sans quitter X."))
                }
                card("bolt.fill", tr("Shortcuts, already set up", "Raccourcis, déjà créés")) {
                    bullet("doc.on.clipboard", tr("“Save the copied GIF”: copy a post link on X, run the shortcut.",
                                                  "« Enregistrer le GIF copié » : copie le lien d'un post sur X, lance le raccourci."))
                    bullet("mic.fill", tr("Say “Save a GIF with SaveGIF” to Siri.", "Dis à Siri : « Enregistre un GIF avec SaveGIF »."))
                    bullet("button.programmable", tr("Put it on the Action button or Back Tap, in Settings.",
                                                     "Mets-le sur le bouton Action ou sur « Toucher le dos », dans Réglages."))
                    ShortcutsLink()
                        .shortcutsLinkStyle(.automaticOutline)
                        .frame(maxWidth: .infinity)
                    note(tr("Nothing to build: the shortcuts were added when you installed the app.",
                            "Rien à fabriquer : les raccourcis ont été ajoutés à l'installation de l'app."))
                    if !ProStore.shared.isPro {
                        note(tr("“Save the copied GIF” is free. “Save a GIF from X” and “Get my latest GIF”, which hand the GIF file to your own shortcuts, are part of SaveGIF Pro.",
                                "« Enregistrer le GIF copié » est gratuit. « Enregistrer un GIF de X » et « Obtenir mon dernier GIF », qui donnent le fichier GIF à tes propres raccourcis, font partie de SaveGIF Pro."))
                    }
                }
                card("icloud", "iCloud") {
                    Toggle(isOn: $icloud) {
                        Text(tr("Sync my library", "Synchroniser ma bibliothèque"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.forest)
                    }
                    .tint(Theme.forest)
                    .onChange(of: icloud) { _, on in CloudSync.enabled = on }
                    note(CloudSync.available
                         ? tr("Your GIFs, favorites and collections follow you on your other devices. Each device downloads the videos again from X.",
                              "Tes GIFs, favoris et collections te suivent sur tes autres appareils. Chaque appareil retélécharge les vidéos chez X.")
                         : tr("Sign in to iCloud in Settings to sync between your devices.",
                              "Connecte-toi à iCloud dans Réglages pour synchroniser entre tes appareils."))
                }
                card("lock.shield", tr("Your data", "Tes données")) {
                    note(tr("No account, no ads, no tracking. Your GIFs stay on your iPhone and in your iCloud. Recognizing what is in a GIF happens on the iPhone.",
                            "Pas de compte, pas de publicité, pas de suivi. Tes GIFs restent sur ton iPhone et dans ton iCloud. La reconnaissance du contenu d'un GIF se fait sur l'iPhone."))
                    note(tr("To find a GIF, the app sends the post link to X and, if X does not answer, to fxtwitter.com or vxtwitter.com.",
                            "Pour trouver un GIF, l'app envoie le lien du post à X et, si X ne répond pas, à fxtwitter.com ou vxtwitter.com."))
                    note(tr("Only save content you have the right to use.", "N'enregistre que des contenus que tu as le droit d'utiliser."))
                }
                Text("SaveGIF " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") +
                     " · \(library.items.count) GIF" + (library.items.count > 1 ? "s" : "") + " · \(library.stickers.count) sticker" + (library.stickers.count > 1 ? "s" : ""))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.pale)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .background(Color.white)
    }

    /// SaveGIF Pro : ce qui est gratuit, ce que l'achat débloque, et où en sont les essais.
    @ViewBuilder private var proCard: some View {
        let store = ProStore.shared
        card("star.fill", "SaveGIF Pro") {
            if store.isPro {
                bullet("checkmark.seal.fill", tr("Unlocked. Thank you!", "Débloqué. Merci !"))
            } else {
                note(tr("Free: save GIFs from X as GIF or MP4, your library, sharing from X. Pro: the keyboard, stickers, the editor, target size, Live Photo and automation shortcuts.",
                        "Gratuit : enregistrer les GIFs de X en GIF ou MP4, ta bibliothèque, le partage depuis X. Pro : le clavier, les stickers, l'éditeur, la taille cible, la Live Photo et les raccourcis d'automatisation."))
                bullet("gift", store.triesLeft == 0
                       ? tr("Your free tries are used.", "Tes essais gratuits sont utilisés.")
                       : tr("Free tries left for the Pro tools: \(store.triesLeft).", "Essais gratuits restants pour les outils Pro : \(store.triesLeft)."))
                Button {
                    store.showPaywall()
                } label: {
                    Label(tr("Unlock SaveGIF Pro", "Débloquer SaveGIF Pro"), systemImage: "lock.open")
                }
                .buttonStyle(PillButtonStyle())
                note(tr("One purchase. No subscription.", "Un seul achat. Pas d'abonnement."))
            }
            // Versions de test (Xcode, TestFlight) : voir les deux modes sans payer.
            if store.isTestBuild && Shot.route.isEmpty {
                Toggle(isOn: Binding(get: { store.simulated }, set: { store.setSimulated($0) })) {
                    Text(tr("Test build: pretend Pro is bought", "Version de test : faire comme si Pro était acheté"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.gray)
                }
                .tint(Theme.forest)
                Button(tr("Test build: give the free tries back", "Version de test : rendre les essais gratuits")) { store.resetTries() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.gray)
            }
        }
    }

    private func card<Content: View>(_ icon: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.forest)
                    .frame(width: 32, height: 32)
                    .background(Theme.lime, in: Circle())
                Text(title)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.forest)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.mist, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(Theme.forest)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.forest)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.forest)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.forest)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.gray)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Aperçus des extensions (captures d'écran)

/// Le clavier tel qu'il apparaît dans une app de messages. L'extension affiche exactement ce panneau.
struct KeyboardPreviewScreen: View {
    private var library = Library.shared

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Spacer()
                bubble(tr("Did you see the match last night?", "T'as vu le match hier soir ?"), mine: false)
                bubble(tr("Wait, I have the perfect GIF", "Attends, j'ai le GIF parfait"), mine: true)
                HStack(spacing: 8) {
                    Text(tr("Message", "Message"))
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.pale)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .overlay(Capsule().stroke(Theme.mist, lineWidth: 2))
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(Theme.pale)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .frame(maxHeight: .infinity)
            .background(Color.white)
            KeyboardPanel(items: library.items, stickers: library.stickers, fullAccess: true, pro: true, showsGlobe: true,
                          onCopy: { _ in true }, onGlobe: {}, onBackspace: {})
                .frame(height: 290)
                .background(Color(red: 0.82, green: 0.83, blue: 0.85).ignoresSafeArea(edges: .bottom))
        }
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(text)
            .font(.system(size: 16))
            .foregroundStyle(mine ? Color.white : Theme.forest)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(mine ? Theme.forest : Theme.mist, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }
}

/// La fiche de partage telle qu'elle s'ouvre au-dessus d'une autre app. L'extension affiche exactement cette fiche.
struct SharePreviewScreen: View {
    @StateObject private var model = ShareFlowModel()

    var body: some View {
        ZStack {
            // Un post quelconque derrière la fiche, pour situer la scène.
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Circle().fill(Theme.mist).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(Theme.mist).frame(width: 130, height: 12)
                        Capsule().fill(Theme.mist).frame(width: 80, height: 10)
                    }
                }
                Capsule().fill(Theme.mist).frame(height: 12)
                Capsule().fill(Theme.mist).frame(width: 220, height: 12)
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.mist).frame(height: 260)
                Spacer()
            }
            .padding(18)
            .background(Color.white)
            ShareFlowView(model: model, onClose: {})
        }
        .task { await model.run(text: Shot.example) }
    }
}

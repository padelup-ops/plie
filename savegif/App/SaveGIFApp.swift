// SAVEGIF : l'app iOS du site save-gif (coller un lien X, enregistrer le GIF), avec ce que le site ne fait pas :
// clavier GIF, stickers détourés, taille cible, éditeur, recherche par contenu, partage depuis X, Live Photo.
import AVFoundation
import Observation
import SwiftUI
import UIKit

enum Route: Hashable {
    case detail(ids: [String], index: Int)
    case editor(id: String)
    case sticker(id: String)
}

enum AppTab: Hashable { case home, library, settings }

/// Écran demandé au lancement par `-shot <écran>` (captures et auto-test sur le simulateur).
enum Shot {
    static let route = UserDefaults.standard.string(forKey: "shot") ?? ""
    static let example = "https://x.com/ASHxy240113/status/2130368465982964207"

    /// Sur le simulateur seulement : `-pro 1` fait comme si SaveGIF Pro était acheté.
    static var pro: Bool {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.bool(forKey: "pro")
        #else
        return false
        #endif
    }

    /// Sur le simulateur seulement : `-demo 1` ne garde que les GIFs de démonstration. C'est le mode des captures
    /// de la fiche App Store, où le GIF d'un tiers n'a rien à faire.
    static var demoOnly: Bool {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.bool(forKey: "demo")
        #else
        return false
        #endif
    }

    /// Captures de la fiche : la collection de démonstration prend le nom de la langue de la capture
    /// (l'auto-test l'a créée en français).
    @MainActor static func localizeDemo() {
        guard demoOnly, !route.isEmpty, route != "selftest" else { return }
        let name = tr("Reactions", "Réactions")
        for var item in Library.shared.items where !item.collections.isEmpty && item.collections != [name] {
            item.collections = [name]
            LibraryFiles.shared.save(item)
        }
        Library.shared.reload()
    }

    /// Sur le simulateur seulement : `-price "0,99 €"` donne un prix à l'écran d'achat (pas d'App Store en test).
    static var price: String? {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: "price")
        #else
        return nil
        #endif
    }
}

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    var tab: AppTab = .home
    var homePath: [Route] = []
    var libraryPath: [Route] = []
    var link = ""
    var message = ""
    var isError = false
    var busy = false

    private var lastLink = ""
    private var auto: Task<Void, Never>?

    func show(_ text: String, error: Bool = false) {
        message = text
        isError = error
    }

    /// Cherche le GIF du lien saisi, le range dans la bibliothèque et l'ouvre.
    func find(force: Bool = true) async {
        let cleaned = XLink.clean(link)
        guard XLink.looksValid(cleaned) else {
            show(XError.badLink.errorDescription ?? "", error: true)
            return
        }
        if busy || (!force && cleaned == lastLink) { return }
        busy = true
        lastLink = cleaned
        show(tr("Finding your GIF…", "Recherche du GIF…"))
        defer { busy = false }
        do {
            let post = try await XResolver.resolve(cleaned)
            show(tr("Downloading…", "Téléchargement…"))
            let items = try await Library.shared.add(post)
            show("")
            tab = .home
            homePath = [.detail(ids: items.map(\.id), index: 0)]
        } catch {
            lastLink = ""
            show((error as? LocalizedError)?.errorDescription ?? error.localizedDescription, error: true)
        }
    }

    /// Comme sur le site : un lien valide tapé ou collé lance la recherche tout seul.
    func linkChanged() {
        auto?.cancel()
        guard XLink.looksValid(link), XLink.clean(link) != lastLink else { return }
        auto = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !Task.isCancelled { await find(force: false) }
        }
    }

    func paste(_ text: String) {
        let cleaned = XLink.clean(text)
        guard XLink.looksValid(cleaned) else {
            show(tr("Clipboard has no X post link. Copy one on X first.",
                    "Le presse-papiers ne contient pas de lien de post X. Copie-en un sur X d'abord."), error: true)
            return
        }
        auto?.cancel()
        link = cleaned
        Task { await find() }
    }

    /// Raccourci « Enregistrer le GIF copié » : dès que l'app est à l'écran, prend le lien du presse-papiers.
    func pasteFromClipboard() {
        Task {
            // Le presse-papiers ne se lit que lorsque l'app est au premier plan.
            for _ in 0..<30 where UIApplication.shared.applicationState != .active {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            tab = .home
            homePath = []
            paste(UIPasteboard.general.string ?? "")
        }
    }

    func clear() {
        auto?.cancel()
        lastLink = ""
        link = ""
        show("")
    }

    /// Ouvre un ou plusieurs GIFs de la bibliothèque dans l'onglet où l'on se trouve.
    func open(_ route: Route) {
        if tab == .library { libraryPath.append(route) } else { tab = .home; homePath.append(route) }
    }
}

@main
struct SaveGIFApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Les aperçus sont muets : ils ne coupent pas la musique de l'utilisateur.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        // SaveGIF Pro : le prix, et ce qui est déjà acheté (aussi quand un raccourci lance l'app en arrière-plan).
        Task { @MainActor in
            ProStore.shared.start()
            Shot.localizeDemo()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.light)
                .tint(Theme.forest)
                .onOpenURL { url in
                    // savegif://find?url=<lien du post>
                    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    if let link = items.first(where: { $0.name == "url" })?.value { AppModel.shared.paste(link) }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active, Shot.route.isEmpty else { return }
                    // Au retour dans l'app : ce que le partage ou un autre appareil a ajouté entre-temps.
                    Library.shared.reload()
                    Library.shared.catchUp()
                    CloudSync.pull()
                }
        }
    }
}

struct RootView: View {
    @Bindable private var model = AppModel.shared
    @Bindable private var store = ProStore.shared

    var body: some View {
        switch Shot.route {
        case "selftest": SelfTestView()
        case "keyboard": KeyboardPreviewScreen()
        case "share": SharePreviewScreen()
        default: tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $model.tab) {
            HomeView()
                .tabItem { Label(tr("Save", "Enregistrer"), systemImage: "square.and.arrow.down") }
                .tag(AppTab.home)
            LibraryView()
                .tabItem { Label(tr("Library", "Bibliothèque"), systemImage: "square.grid.2x2") }
                .tag(AppTab.library)
            SettingsView()
                .tabItem { Label(tr("Keyboard & more", "Clavier et plus"), systemImage: "keyboard") }
                .tag(AppTab.settings)
        }
        .sheet(isPresented: $store.paywall) { PaywallView(reason: store.paywallReason) }
        .task {
            if Shot.route.isEmpty {
                CloudSync.start()
                Library.shared.catchUp()
            } else {
                applyShot()
            }
        }
    }

    /// Place l'app sur l'écran demandé, avec ce que l'auto-test a mis dans la bibliothèque.
    private func applyShot() {
        let items = Library.shared.items
        // De préférence le vrai GIF trouvé sur X, sinon un GIF de démonstration.
        let first = items.first { !$0.id.hasPrefix("demo") } ?? items.first
        switch Shot.route {
        case "library", "search": model.tab = .library
        case "settings": model.tab = .settings
        case "paywall": store.showPaywall()
        case "detail": if let first { model.homePath = [.detail(ids: [first.id] + items.filter { $0.id != first.id }.prefix(2).map(\.id), index: 0)] }
        case "editor": if let demo = items.first(where: { $0.id == "demo-2" }) ?? first { model.homePath = [.editor(id: demo.id)] }
        case "sticker": if let first { model.homePath = [.sticker(id: first.id)] }
        case "find":
            model.link = Shot.example
            Task { await model.find() }
        default: break
        }
    }
}

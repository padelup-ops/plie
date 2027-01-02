import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Les réglages : langue, calendrier, bouton rond, tags, rappels, sauvegarde.

enum Share {
    /// Ouvre la feuille de partage du système pour un fichier.
    static func file(_ url: URL) {
        guard var top = PadScroll.window?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(sheet, animated: true)
    }
}

/// Afficher le calendrier de l'iPhone : la demande d'accès, puis la suite selon la réponse.
enum PhoneAsk {
    static func run(_ ui: UI) {
        // Déjà affiché : il le reste, avec ou sans Pass.
        if !Launch.store.settings.phoneOn, !Pass.shared.owned { ui.need(.phone) { run(ui) }; return }
        let refused = PhoneCalendar.currentAccess == .denied
        PhoneCalendar.shared.turnOn { granted in
            if granted {
                ui.say(L("Calendrier de l’iPhone affiché"))
            } else {
                ui.say(L("Accès au calendrier refusé"))
                // Déjà refusé une fois : iOS ne redemande pas, cela se change dans l'app Réglages.
                if refused, let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }
}

/// Copier les rendez-vous de Rosace dans le calendrier de l'iPhone : même accès, même Pass que l'affichage.
enum PhoneCopyAsk {
    static func run(_ ui: UI) {
        if !Pass.shared.owned { ui.need(.phone) { run(ui) }; return }
        let refused = PhoneCalendar.currentAccess == .denied
        PhoneCalendar.shared.startCopying { done in
            if done {
                ui.say(L("Vos rendez-vous sont dans Calendrier"))
            } else if PhoneCalendar.currentAccess == .granted {
                ui.say(L("Copie impossible : aucun calendrier n’accepte d’ajout"))
            } else {
                ui.say(L("Accès au calendrier refusé"))
                if refused, let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }
}

struct SettingsScreen: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    @State private var importing = false
    /// L'action qui remplace ou efface tout, touchée une première fois.
    @State private var armed: String?
    private let phone = PhoneCalendar.shared
    private let pass = Pass.shared

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(L("Réglages"))
            Scroller(bottom: screen.listBottom) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: L("Pass Rosace")).padding(.top, 2)
                    block {
                        action(pass.owned ? "checkmark.seal.fill" : "lock.open", pass.owned ? L("Tout est débloqué") : L("Voir ce qu’il débloque"),
                               value: pass.owned ? nil : pass.price) { ui.showPass() }
                    }

                    SectionTitle(text: L("Langue")).padding(.top, 8)
                    block {
                        Segmented(options: [("auto", L("Auto")), ("fr", "Français"), ("en", "English"), ("de", "Deutsch"), ("ja", "日本語")],
                                  selected: store.settings.language, stretch: true) { value in
                            store.settings.language = value
                            refresh()
                        }
                        .padding(.vertical, 10)
                    }

                    SectionTitle(text: L("Calendrier")).padding(.top, 8)
                    block {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("La semaine commence")).font(Theme.font(15)).foregroundStyle(Theme.ink)
                            Segmented(options: [(0, L("Auto")), (2, L("Lundi")), (1, L("Dimanche"))],
                                      selected: store.settings.firstWeekday, stretch: true) { value in
                                store.settings.firstWeekday = value
                                refresh()
                            }
                        }
                        .padding(.vertical, 10)
                        divider
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Jours fériés")).font(Theme.font(15)).foregroundStyle(Theme.ink)
                            Segmented(options: [("auto", L("Auto")), ("FR", "🇫🇷"), ("DE", "🇩🇪"), ("US", "🇺🇸"), ("JP", "🇯🇵"), ("none", L("Aucun"))],
                                      selected: store.settings.holidays, stretch: true) { value in
                                store.settings.holidays = value
                                refresh()
                            }
                        }
                        .padding(.vertical, 10)
                        divider
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Rendez-vous sur toute la journée")).font(Theme.font(15)).foregroundStyle(Theme.ink)
                            Segmented(options: [("group", L("Regroupés")), ("all", L("Tous")), ("hide", L("Masqués"))],
                                      selected: store.settings.wholeDays, stretch: true) { value in
                                store.settings.wholeDays = value
                                store.touch()
                            }
                            Text(L("Regroupés : une seule ligne dès qu’un jour en a plusieurs. Masqués : on ne les voit qu’en ouvrant le jour."))
                                .font(Theme.font(12.5))
                                .foregroundStyle(Theme.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 10)
                        divider
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Ouvrir Rosace sur")).font(Theme.font(15)).foregroundStyle(Theme.ink)
                            Segmented(options: [("home", L("Accueil")), ("month", L("Mois")), ("week", L("Semaine")), ("list", L("Liste"))],
                                      selected: store.settings.opening, stretch: true) { value in
                                store.settings.opening = value
                                store.touch()
                            }
                        }
                        .padding(.vertical, 10)
                    }

                    SectionTitle(text: L("Calendrier de l’iPhone")).padding(.top, 8)
                    if !store.settings.phoneOn && !store.settings.phoneCopy { PassHint(extra: .phone) }
                    block {
                        line(L("Afficher mes rendez-vous")) {
                            Switch(L("Afficher mes rendez-vous"), on: store.settings.phoneOn) {
                                if store.settings.phoneOn { phone.turnOff() } else { PhoneAsk.run(ui) }
                            }
                        }
                        if store.settings.phoneOn {
                            if phone.access == .granted {
                                ForEach(phone.calendars) { calendar in
                                    divider
                                    calendarLine(calendar)
                                }
                            } else {
                                divider
                                action("lock.open", L("Autoriser l’accès au calendrier")) { PhoneAsk.run(ui) }
                            }
                        }
                    }
                    Text(L("Rosace lit ces calendriers et suit leurs changements, sans les modifier. Les alertes restent celles de l’app Calendrier."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                    block {
                        line(L("Copier mes rendez-vous dans Calendrier")) {
                            Switch(L("Copier mes rendez-vous dans Calendrier"), on: store.settings.phoneCopy) {
                                if store.settings.phoneCopy { phone.stopCopying() } else { PhoneCopyAsk.run(ui) }
                            }
                        }
                        if store.settings.phoneCopy, phone.access != .granted {
                            divider
                            action("lock.open", L("Autoriser l’accès au calendrier")) { PhoneCopyAsk.run(ui) }
                        }
                    }
                    .padding(.top, 4)
                    Text(L("Les rendez-vous créés dans Rosace vont dans un calendrier à part, nommé « Rosace », et suivent vos changements. Modifiez-les ici : ce que vous changez dans l’app Calendrier ne revient pas."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    SectionTitle(text: L("Affichage et sons")).padding(.top, 8)
                    block {
                        line(L("Mode gaucher")) {
                            Switch(L("Mode gaucher"), on: store.settings.fabLeft) {
                                store.settings.fabLeft.toggle()
                                store.touch()
                            }
                        }
                        divider
                        line(L("Texte plus grand")) {
                            Switch(L("Texte plus grand"), on: store.settings.bigText) {
                                store.settings.bigText.toggle()
                                Theme.scale = store.settings.bigText ? 1.14 : 1
                                refresh()
                            }
                        }
                        divider
                        line(L("Sons")) {
                            Switch(L("Sons"), on: store.settings.sounds) {
                                store.settings.sounds.toggle()
                                Sound.on = store.settings.sounds
                                store.touch()
                                Sound.chosen.play()
                            }
                        }
                        divider
                        action("tag", L("Gérer les tags")) { ui.popup = .tagManager }
                        divider
                        action("play.circle", L("Revoir la présentation")) { ui.intro = true }
                    }
                    Text(L("En mode gaucher, le bouton +, la rosace et la navigation passent à gauche. Les sons se taisent quand l’iPhone est en silencieux."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    SectionTitle(text: L("Rappels")).padding(.top, 8)
                    block {
                        action("bell", L("Autoriser les notifications")) {
                            Notify.ask { granted, before in
                                ui.say(granted ? L("Rappels autorisés") : L("Rappels refusés : à autoriser dans l’app Réglages"))
                                // Déjà refusé une fois : iOS ne redemande pas, cela se change dans l'app Réglages.
                                if !granted, before, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                        }
                    }

                    SectionTitle(text: L("Données")).padding(.top, 8)
                    block {
                        action("square.and.arrow.up", L("Exporter une sauvegarde")) { export() }
                        divider
                        risky("square.and.arrow.down", L("Importer une sauvegarde"), L("Toucher encore : remplace tout ce qui est ici")) {
                            importing = true
                        }
                        divider
                        risky("sparkles", L("Charger les exemples"), L("Toucher encore : remplace tout ce qui est ici")) {
                            ui.leave {
                                store.loadSamples()
                                ui.say(L("Exemples chargés"))
                            }
                        }
                        divider
                        risky("trash", L("Tout effacer"), L("Toucher encore pour tout effacer"), color: Theme.red) {
                            ui.leave {
                                store.clearAll()
                                ui.say(L("Tout est effacé"))
                            }
                        }
                    }

                    Text(L("Tout reste sur cet appareil : ni compte, ni serveur, ni publicité."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(Theme.ink3)
                        .padding(.top, 8)
                    Text("Rosace " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"))
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.ink3)
                }
                .padding(.horizontal, 16)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), store.restore(from: data) {
                Theme.scale = store.settings.bigText ? 1.14 : 1
                ui.closeEditor()
                ui.tagFilter = []
                ui.lookToken += 1
                ui.say(L("Sauvegarde importée"))
            } else {
                ui.say(L("Fichier illisible"))
            }
        }
    }

    private func calendarLine(_ calendar: PhoneCalendarInfo) -> some View {
        HStack(spacing: 10) {
            Circle().fill(Theme.tagColor(calendar.color)).frame(width: 11, height: 11)
            VStack(alignment: .leading, spacing: 1) {
                Text(calendar.title).font(Theme.font(15)).foregroundStyle(Theme.ink).lineLimit(1)
                if !calendar.account.isEmpty {
                    Text(calendar.account).font(Theme.font(12)).foregroundStyle(Theme.ink3).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Switch(calendar.title, on: store.showsPhone(calendar)) { phone.choose(calendar, !store.showsPhone(calendar)) }
        }
        .frame(minHeight: 52)
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    /// La langue, le calendrier ou la taille du texte ont changé : tout est redessiné.
    private func refresh() {
        store.applySettings()
        store.touch()
        ui.lookToken += 1
    }

    private func export() {
        guard let data = store.archiveData(images: true) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rosace-sauvegarde.json")
        do {
            try data.write(to: url, options: [.atomic])
            Share.file(url)
        } catch {
            ui.say(L("Export impossible"))
        }
    }

    private func block<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 14)
    }

    private func line<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.font(15)).foregroundStyle(Theme.ink).lineLimit(2)
            Spacer(minLength: 4)
            content()
        }
        .frame(minHeight: 52)
    }

    /// Ce qui remplace ou efface le carnet demande un second toucher, sauf s'il est encore vide.
    private func risky(_ icon: String, _ label: String, _ again: String, color: Color = Theme.accent,
                       _ run: @escaping () -> Void) -> some View {
        action(icon, armed == label ? again : label, color: armed == label ? Theme.red : color) {
            if armed == label || store.items.isEmpty {
                armed = nil
                run()
            } else {
                armed = label
                DispatchQueue.main.asyncAfter(deadline: .now() + Launch.patience) { if armed == label { armed = nil } }
            }
        }
    }

    private func action(_ icon: String, _ label: String, value: String? = nil, color: Color = Theme.accent, _ run: @escaping () -> Void) -> some View {
        Tap(run) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 16)).frame(width: 24)
                Text(label).font(Theme.font(15, .medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let value { Text(value).font(Theme.font(15, .bold)) }
            }
            .foregroundStyle(color)
            .frame(minHeight: 50)
        }
    }
}

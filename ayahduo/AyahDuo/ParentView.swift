import SwiftUI
import UserNotifications

// L'espace parent, derrière sa porte : écouter et donner les étoiles, les enfants, la progression, la durée des
// séances, les dates du Ramadan, le lien entre deux appareils, l'abonnement, les sources et la confidentialité.
// Tout achat, tout lien vers l'extérieur et tout réglage de l'appli se trouvent ici, et nulle part ailleurs.
//
// C'est le monde du parent : un plâtre clair et calme. Des titres en grand, des groupes annoncés en petites
// capitales, des lignes séparées par un filet ; les panneaux blancs sont réservés à ce qui se règle ou s'écoute.

struct ParentArea: View {
    @Environment(Nav.self) private var nav
    var start: ParentPage
    @State private var open = false

    var body: some View {
        if open || nav.gateOpen {
            ParentView(start: start)
        } else {
            ParentGate(reason: tr("This area is for parents", "Cet espace est pour les parents")) {
                withAnimation(.smooth(duration: 0.25)) { open = true }
            } cancel: {
                nav.parent = nil
            }
        }
    }
}

/// L'en-tête d'une page de l'espace parent : un carreau pour revenir, puis le titre en grand. La première page n'a
/// rien à gauche : on la quitte par « Terminé », à droite.
struct ParentHeader: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var done: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if done == nil {
                    IconTile(icon: "chevron.left", label: tr("Back", "Retour"), size: 46) { dismiss() }
                }
                Spacer(minLength: 0)
                if let done {
                    Button(tr("Done", "Terminé"), action: done)
                        .buttonStyle(Quiet(color: Look.cobalt))
                        .padding(.trailing, -14)
                }
            }
            .frame(height: 46)
            Text(title)
                .font(Look.display(38))
                .foregroundStyle(Look.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Une page de l'espace parent : son en-tête, puis ce qu'elle contient, sur le plâtre.
struct ParentPageFrame<Content: View>: View {
    var title: String
    var spacing: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                ParentHeader(title: title)
                    .padding(.bottom, 4)
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .plaster()
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Un choix parmi quelques valeurs : des carreaux côte à côte, celui qui est pris en cobalt.
struct ChoiceTiles<Value: Hashable>: View {
    var options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { i in
                let on = options[i].value == selection
                Button {
                    Feel.tick()
                    selection = options[i].value
                } label: {
                    Text(options[i].label)
                        .font(Look.font(14, .bold))
                        .foregroundStyle(on ? Color.white : Look.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? Look.cobalt : Look.plaster))
                        .contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct ParentView: View {
    enum Route: Hashable {
        case children, report, ramadan, family, sources, privacy
    }

    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Environment(Nav.self) private var nav
    var start: ParentPage

    @State private var path: [Route]
    @State private var paywall: Bool
    @State private var erasing = false

    init(start: ParentPage) {
        self.start = start
        let first: [Route] = start == .family && Launch.nav.parentPath.isEmpty ? [.family] : []
        _path = State(initialValue: Launch.nav.parentPath + first)
        _paywall = State(initialValue: start == .paywall || Launch.nav.paywall)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    ParentHeader(title: tr("Parents", "Espace parent")) { nav.parent = nil }
                        .padding(.bottom, -6)
                    ListenSection()
                    CheerSection()
                    TimeSection()
                    menu
                    SettingsSection()
                    VStack(spacing: 4) {
                        Button(tr("Erase everything", "Tout effacer"), role: .destructive) { erasing = true }
                            .buttonStyle(Quiet(color: Look.brick))
                        Text(Brand.privacy)
                            .font(Look.font(12, .medium))
                            .foregroundStyle(Look.faint)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .plaster()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .children: ChildrenPage(paywall: $paywall)
                case .report: ReportPage(paywall: $paywall)
                case .ramadan: RamadanPage()
                case .family: FamilyPage(paywall: $paywall)
                case .sources: SourcesPage()
                case .privacy: PrivacyPage()
                }
            }
        }
        .tint(Look.cobalt)
        .sheet(isPresented: $paywall) { PaywallView().environment(\.colorScheme, .light) }
        .confirmationDialog(tr("Erase everything on this device?", "Tout effacer sur cet appareil ?"), isPresented: $erasing, titleVisibility: .visible) {
            Button(tr("Erase children, progress and recordings", "Effacer les enfants, la progression et les enregistrements"), role: .destructive) {
                duo.leave()
                store.startOver()
                nav.parent = nil
            }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        } message: {
            Text(tr("This can't be undone. A subscription stays attached to your Apple Account.", "C'est définitif. Un abonnement reste attaché à votre compte Apple."))
        }
    }

    /// Les pages de l'espace parent : des lignes, séparées par un filet.
    private var menu: some View {
        VStack(spacing: 0) {
            NavigationLink(value: Route.children) {
                MenuRow(icon: "figure.and.child.holdinghands", title: tr("Children", "Enfants"),
                        detail: store.state.kids.map(\.name).joined(separator: ", "), glaze: .emerald)
            }
            NavigationLink(value: Route.report) {
                MenuRow(icon: "chart.bar.fill", title: tr("Progress", "Progression"), detail: tr("Surahs, stars, practice days", "Sourates, étoiles, jours de pratique"))
            }
            NavigationLink(value: Route.ramadan) {
                MenuRow(icon: "moon.stars.fill", title: "Ramadan", detail: tr("Dates and calendar", "Dates et calendrier"), glaze: .saffron)
            }
            NavigationLink(value: Route.family) {
                MenuRow(icon: "person.2.fill", title: tr("Family link", "Lien familial"),
                        detail: store.state.duo == nil ? tr("Use a second device", "Utiliser un deuxième appareil")
                            : count(store.state.duo?.members.count ?? 0, "other device", "autre appareil", ens: "other devices", frs: "autres appareils"),
                        glaze: .brick)
            }
            Button {
                paywall = true
            } label: {
                MenuRow(icon: "heart.fill", title: Brand.family,
                        detail: store.state.premium ? tr("Active", "Actif") : tr("7-day free trial", "7 jours d'essai gratuit"), glaze: .saffron)
            }
            NavigationLink(value: Route.sources) {
                MenuRow(icon: "books.vertical.fill", title: tr("Sources", "Sources"), detail: tr("Text, translations, recitation", "Texte, traductions, récitation"), glaze: .emerald)
            }
            NavigationLink(value: Route.privacy) {
                MenuRow(icon: "lock.shield.fill", title: tr("Privacy", "Confidentialité"), detail: tr("Nothing is collected", "Rien n'est collecté"), glaze: .ink)
            }
        }
        .buttonStyle(Press())
    }
}

/// Une ligne du menu : une image sur un petit carreau émaillé, deux lignes de texte, un chevron, un filet dessous.
struct MenuRow: View {
    var icon: String
    var title: String
    var detail: String
    var glaze: Tile.Glaze = .cobalt

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(glaze.ink)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(glaze.face))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                Text(detail).font(Look.font(14, .medium)).foregroundStyle(Look.ash).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .heavy)).foregroundStyle(Look.faint)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}

// MARK: - Écouter et donner l'étoile

struct ListenSection: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        let waiting = store.state.waiting()
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("To listen", "À écouter"))
            if waiting.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(Look.emerald)
                    Text(tr("Nothing is waiting. Recordings appear here after each session.", "Rien n'attend. Les enregistrements arrivent ici après chaque séance."))
                        .font(Look.font(15, .semibold)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(waiting) { clip in PendingRow(clip: clip) }
            }
        }
    }
}

struct PendingRow: View {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Environment(Sound.self) private var sound
    var clip: Clip

    /// Pourquoi il n'y a rien à écouter.
    private var missing: String {
        if clip.seconds <= 0 { return tr("Recited out loud, without a recording.", "Récité à voix haute, sans enregistrement.") }
        if clip.device == store.state.device { return tr("The recording is no longer on this device.", "L'enregistrement n'est plus sur cet appareil.") }
        return tr("The recording is on its way from the other device…", "L'enregistrement arrive de l'autre appareil…")
    }

    var body: some View {
        let child = store.state.kid(clip.child)
        // Le fichier d'une récitation faite sur un autre appareil arrive après elle : la ligne se redessine alors.
        let _ = duo.heard
        let here = Tapes.has(clip)
        let title = (child?.name ?? "") + " · " + store.label(clip.portion)
        let kind = clip.review ? tr("Review", "Révision") + " · " : ""
        let length = here || Launch.shot != nil ? " · " + Say.clock(clip.seconds) : ""
        let when = kind + Say.ago(clip.at, Clock.now) + length
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    EmblemView(emblem: child?.emblem ?? 0, tint: child?.tint ?? 0, size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(Look.font(18, .heavy)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(when).font(Look.font(14, .medium)).foregroundStyle(Look.ash)
                    }
                    Spacer(minLength: 0)
                }
                if !here, Launch.shot == nil {
                    Text(missing)
                        .font(Look.font(13, .medium)).foregroundStyle(Look.ash)
                }
                HStack(spacing: 10) {
                    if here || Launch.shot != nil {
                        Button {
                            if sound.playing == clip.id { sound.stop() } else { Task { await sound.play(Tapes.url(clip), tag: clip.id) } }
                        } label: {
                            Image(systemName: sound.playing == clip.id ? "stop.fill" : "play.fill").frame(width: 22)
                        }
                        .buttonStyle(Tile(glaze: .ink, height: 52, radius: 14, wide: false))
                        .accessibilityLabel(tr("Listen", "Écouter"))
                    }
                    Button {
                        sound.stop()
                        Feel.success()
                        store.update { $0.star(clip.id, Clock.now) }
                        if store.state.has(.reports) { Tapes.keep(clip) } else { Tapes.drop(clip) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "star.fill")
                            Text(tr("Star", "Étoile"))
                        }
                        .frame(minWidth: 84)
                    }
                    .buttonStyle(Tile(glaze: .saffron, height: 52, radius: 14, wide: false))
                    Spacer(minLength: 0)
                    Button(tr("Once more", "Encore une fois")) {
                        sound.stop()
                        store.update { $0.again(clip.id, Clock.now) }
                        Tapes.drop(clip)
                    }
                    .buttonStyle(Quiet(color: Look.cobalt))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.trailing, -10)
                    .padding(.bottom, 6)
                }
            }
        }
    }
}

/// Un encouragement tout fait pour l'enfant : quatre phrases au choix, rien à écrire.
struct CheerSection: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        if let child = store.child {
            let can = store.state.canCheer(to: child.id, Clock.now)
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow(text: tr("Encourage \(child.name)", "Encourager \(child.name)"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Cheer.kinds.indices, id: \.self) { i in
                        Button {
                            Feel.success()
                            store.update { $0.cheer(kind: i, from: $0.companion, to: child.id, Clock.now) }
                        } label: {
                            HStack(spacing: 9) {
                                // Chaque phrase a son émail.
                                Khatam().fill(Look.glaze(i)).frame(width: 18, height: 18)
                                Text(tr(Cheer.kinds[i].en, Cheer.kinds[i].fr)).font(Look.font(15, .bold)).foregroundStyle(Look.ink)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 13)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.white))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(Press())
                        .disabled(!can)
                        .opacity(can ? 1 : 0.5)
                    }
                }
            }
        }
    }
}

// MARK: - Le temps des séances

struct TimeSection: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        let now = Clock.now
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: tr("Today", "Aujourd'hui"))
            VStack(spacing: 0) {
                ForEach(store.state.kids) { kid in
                    let used = store.state.secondsToday(kid.id, now)
                    let left = store.state.timeLeft(kid.id, now)
                    HStack(spacing: 12) {
                        EmblemView(emblem: kid.emblem, tint: kid.tint, size: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(kid.name).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                            Text(Say.minutes(used) + (left.map { " · " + tr("\(Say.minutes($0)) left", "reste \(Say.minutes($0))") } ?? ""))
                                .font(Look.font(14, .medium)).foregroundStyle(left == 0 ? Look.brick : Look.ash)
                        }
                        Spacer(minLength: 0)
                        if left != nil {
                            Button("+5 min") {
                                Feel.tick()
                                store.update { $0.grant(minutes: 5, child: kid.id, Clock.now) }
                            }
                            .buttonStyle(Quiet(color: Look.cobalt))
                            .padding(.trailing, -14)
                        }
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) { Hairline() }
                }
            }
        }
    }
}

// MARK: - Les réglages

struct SettingsSection: View {
    @Environment(FamilyStore.self) private var store

    private func setting<T>(_ get: @escaping (Settings) -> T, _ set: @escaping (inout Settings, T) -> Void) -> Binding<T> {
        Binding(get: { get(store.state.settings) }, set: { value in store.update { s in s.set({ set(&$0, value) }, Clock.now) } })
    }

    private var reminderOn: Binding<Bool> {
        Binding(get: { store.state.reminder != nil }, set: { on in
            let minutes: Int? = on ? 18 * 60 : nil
            store.update { $0.reminder = minutes }
            Reminder.set(minutes)
        })
    }

    private var reminderTime: Binding<Date> {
        Binding(get: {
            let m = store.state.reminder ?? 18 * 60
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minutes = (c.hour ?? 18) * 60 + (c.minute ?? 0)
            store.update { $0.reminder = minutes }
            Reminder.set(minutes)
        })
    }

    var body: some View {
        // Les choix et leurs liaisons, typés ici pour ne rien laisser à deviner plus bas.
        let minutes: [(value: Int, label: String)] = Settings.sessionChoices.map { m in
            (value: m, label: m == 0 ? tr("No limit", "Sans limite") : String(m) + " min")
        }
        let session: Binding<Int> = setting({ $0.sessionMinutes }, { $0.sessionMinutes = $1 })
        let tongues: [(value: Lang, label: String)] = Lang.allCases.map { one in (value: one, label: one.name) }
        let tongue = Binding<Lang>(get: { store.state.lang ?? .en }, set: { chosen in store.update { $0.lang = chosen } })
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("Settings", "Réglages"))
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Session time per day", "Temps de séance par jour")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                        ChoiceTiles(options: minutes, selection: session)
                    }
                    Hairline()
                    Toggle(isOn: setting({ $0.weekly }, { $0.weekly = $1 })) {
                        SettingLabel(title: tr("One new surah a week", "Une nouvelle sourate par semaine"),
                                     detail: tr("Off: the next surah opens as soon as one is finished.", "Éteint : la sourate suivante s'ouvre dès qu'une est finie."))
                    }
                    Toggle(isOn: setting({ $0.gateStar }, { $0.gateStar = $1 })) {
                        SettingLabel(title: tr("A question before the star", "Une question avant l'étoile"),
                                     detail: tr("Off: hold the button to give the star.", "Éteint : il suffit de maintenir le bouton."))
                    }
                    Toggle(isOn: Binding(get: { store.state.sounds }, set: { on in store.update { $0.sounds = on } })) {
                        SettingLabel(title: tr("Spoken instructions", "Consignes à voix haute"),
                                     detail: tr("The device's voice says “Listen”, “Your turn”. It never recites the Quran.", "La voix de l'appareil dit « Écoute », « À toi ». Elle ne récite jamais le Coran."))
                    }
                    Toggle(isOn: reminderOn) {
                        SettingLabel(title: tr("Daily reminder", "Rappel quotidien"), detail: tr("A notification on this device.", "Une notification sur cet appareil."))
                    }
                    if store.state.reminder != nil {
                        DatePicker(tr("Time", "Heure"), selection: reminderTime, displayedComponents: .hourAndMinute)
                            .font(Look.font(16, .semibold))
                            .foregroundStyle(Look.ink)
                    }
                    Hairline()
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Language", "Langue")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                        ChoiceTiles(options: tongues, selection: tongue)
                    }
                }
                .tint(Look.cobalt)
            }
        }
    }
}

struct SettingLabel: View {
    var title: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
            Text(detail).font(Look.font(13, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Le rappel du jour : une notification de l'appareil, réglée par le parent. Rien ne passe par un serveur.
enum Reminder {
    static func set(_ minutes: Int?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily"])
        guard let minutes, Launch.shot == nil else { return }
        let title = Brand.name, body = tr("Five minutes together?", "Cinq minutes ensemble ?")
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            var when = DateComponents()
            when.hour = minutes / 60
            when.minute = minutes % 60
            center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
    }
}

// MARK: - Les enfants

struct Editing: Identifiable {
    var child: String?
    var id: String { child ?? "new" }
}

struct ChildrenPage: View {
    @Environment(FamilyStore.self) private var store
    @Binding var paywall: Bool
    @State private var editing: Editing?

    var body: some View {
        ParentPageFrame(title: tr("Children", "Enfants")) {
            VStack(spacing: 0) {
                ForEach(store.state.kids) { kid in
                    Button {
                        editing = Editing(child: kid.id)
                    } label: {
                        HStack(spacing: 14) {
                            EmblemView(emblem: kid.emblem, tint: kid.tint, size: 50)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(kid.name).font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                                Text(count(kid.age, "year", "an") + " · " + count(store.state.track(kid.id).stars, "star", "étoile"))
                                    .font(Look.font(14, .medium)).foregroundStyle(Look.ash)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "pencil").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.faint)
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) { Hairline() }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                }
            }
            Button {
                if store.state.canAddChild { editing = Editing(child: nil) } else { paywall = true }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: store.state.canAddChild ? "plus" : "lock.fill")
                    Text(tr("Add a child", "Ajouter un enfant"))
                }
            }
            .buttonStyle(Tile(glaze: .cobalt, height: 56))
            .disabled(store.state.kids.count >= FamilyState.childLimit)
            .padding(.top, 6)
            Text(store.state.has(.children) ? tr("Up to 4 children, each with their own path.", "Jusqu'à 4 enfants, chacun son parcours.")
                 : tr("One child for free. Up to 4 with \(Brand.family).", "Un enfant gratuitement. Jusqu'à 4 avec \(Brand.family)."))
                .font(Look.font(13, .medium)).foregroundStyle(Look.ash)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .sheet(item: $editing) { target in
            ChildEditor(target: target).environment(\.colorScheme, .light)
        }
    }
}

struct ChildEditor: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var target: Editing

    @State private var name = ""
    @State private var age = 7
    @State private var emblem = 0
    @State private var tint = 0
    @State private var removing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(target.child == nil ? tr("New child", "Nouvel enfant") : tr("Edit", "Modifier")).font(Look.display(28)).foregroundStyle(Look.ink)
                Spacer()
                IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 44) { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 18) {
                    ChildForm(name: $name, age: $age, emblem: $emblem, tint: $tint)
                    if let id = target.child, store.state.kids.count > 1 {
                        Button(tr("Remove \(name)", "Retirer \(name)"), role: .destructive) { removing = true }
                            .buttonStyle(Quiet(color: Look.brick))
                            .confirmationDialog(tr("Remove this child and their progress?", "Retirer cet enfant et sa progression ?"), isPresented: $removing, titleVisibility: .visible) {
                                Button(tr("Remove", "Retirer"), role: .destructive) {
                                    var gone: [Clip] = []
                                    store.update { gone = $0.removeChild(id, Clock.now) }
                                    for clip in gone { Tapes.drop(clip) }
                                    Tapes.dropKept(child: id)
                                    dismiss()
                                }
                                Button(tr("Cancel", "Annuler"), role: .cancel) {}
                            }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            Button(tr("Save", "Enregistrer")) {
                let now = Clock.now
                if let id = target.child {
                    store.update { $0.editChild(id, name: name, age: age, emblem: emblem, tint: tint, now) }
                } else {
                    store.update { $0.addChild(name: name, age: age, emblem: emblem, tint: tint, now) }
                }
                dismiss()
            }
            .buttonStyle(Tile(glaze: .cobalt))
            .disabled(FamilyState.clean(name).isEmpty)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .plaster()
        .onAppear {
            if let id = target.child, let kid = store.state.kid(id) {
                name = kid.name
                age = kid.age
                emblem = kid.emblem
                tint = kid.tint
            } else {
                emblem = store.state.kids.count % Look.emblems.count
                tint = store.state.kids.count % Look.tints.count
            }
        }
    }
}

// MARK: - La progression

struct ReportPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Sound.self) private var sound
    @Binding var paywall: Bool
    @State private var chosen: String?

    var body: some View {
        let kid = store.state.kid(chosen ?? "") ?? store.child
        ParentPageFrame(title: tr("Progress", "Progression")) {
            if store.state.kids.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.state.kids) { k in
                            let on = k.id == kid?.id
                            Button {
                                chosen = k.id
                            } label: {
                                Text(k.name).font(Look.font(15, .bold)).foregroundStyle(on ? Look.tintInk(k.tint) : Look.ink)
                                    .padding(.horizontal, 16).frame(height: 40)
                                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? Look.tint(k.tint) : Look.white))
                                    .overlay {
                                        if !on { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5) }
                                    }
                            }
                            .buttonStyle(Press())
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
            if let kid {
                let track = store.state.track(kid.id)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    StatTile(value: "\(store.state.surahsDone(kid.id))/\(Journey.path.count)", label: tr("surahs known", "sourates sues"), icon: "book.fill", tint: Look.cobalt)
                    StatTile(value: "\(track.stars)", label: tr("stars", "étoiles"), icon: "star.fill", tint: Look.saffronDeep)
                    StatTile(value: "\(track.practiceDays)", label: tr("days of practice", "jours de pratique"), icon: "calendar", tint: Look.emerald)
                    StatTile(value: "\(track.together.count)", label: tr("days together", "jours ensemble"), icon: "heart.fill", tint: Look.brick)
                }
                if store.state.has(.reports) {
                    WeekBars(track: track)
                    Eyebrow(text: tr("Surah by surah", "Sourate par sourate"))
                        .padding(.top, 8)
                    VStack(spacing: 0) {
                        ForEach(Journey.path.filter { store.state.progress($0, kid.id) > 0 }, id: \.self) { id in
                            SurahReport(surah: id, child: kid)
                        }
                    }
                } else {
                    Button {
                        paywall = true
                    } label: {
                        MenuRow(icon: "chart.bar.fill", title: tr("Detailed reports", "Rapports détaillés"),
                                detail: tr("Week by week, and kept recordings, with \(Brand.family)", "Semaine par semaine, et enregistrements gardés, avec \(Brand.family)"))
                    }
                    .buttonStyle(Press())
                }
            }
        }
        .onDisappear { sound.stop() }
    }
}

/// Un chiffre de la progression : un panneau blanc cerné d'un filet.
struct StatTile: View {
    var value: String
    var label: String
    var icon: String
    var tint: Color = Look.saffronDeep

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(tint)
            Text(value).font(Look.display(32)).foregroundStyle(Look.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(Look.font(14, .medium)).foregroundStyle(Look.ash)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }
}

/// Les minutes de pratique des sept derniers jours.
struct WeekBars: View {
    var track: Track

    var body: some View {
        let today = Day.key(Clock.now)
        let days = (0..<7).reversed().map { Day.shift(today, by: -$0) }
        let seconds = days.map { track.days[$0] ?? 0 }
        let top = max(seconds.max() ?? 0, 300)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("The last 7 days", "Les 7 derniers jours") + " · " + Say.minutes(seconds.reduce(0, +)))
                    .font(Look.font(16, .heavy)).foregroundStyle(Look.ink)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(days.indices, id: \.self) { i in
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(seconds[i] > 0 ? Look.cobalt : Look.biscuit)
                                .frame(height: max(6, 70 * CGFloat(seconds[i]) / CGFloat(top)))
                            Text(String(Say.weekday(days[i]).prefix(1)).uppercased()).font(Look.font(12, .bold)).foregroundStyle(Look.ash)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 96, alignment: .bottom)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Une sourate dans le rapport : sa frise de mosaïque, un carreau par verset, et les enregistrements gardés.
struct SurahReport: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Sound.self) private var sound
    var surah: Int
    var child: Child

    /// Les enregistrements gardés de cette sourate : ses morceaux, puis la sourate entière.
    private var kept: [Portion] {
        var all = Journey.portions(surah)
        let whole = Journey.whole(surah)
        if !all.contains(whole) { all.append(whole) }
        return all.filter { Tapes.hasKept($0, child: child.id) }
    }

    var body: some View {
        let total = Journey.counts[surah] ?? 0
        let known = Int((store.state.progress(surah, child.id) * Double(total)).rounded())
        let tapes = self.kept
        VStack(alignment: .leading, spacing: 8) {
            Text(store.name(surah)).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
            // Un carreau par verset, émaillé quand il a son étoile.
            MosaicStrip(total: total, got: store.state.stars(surah, child.id), seed: surah, size: total > 16 ? 9 : 12)
            Text(tr("\(known) of \(total) verses recited", "\(known) versets récités sur \(total)")).font(Look.font(14, .medium)).foregroundStyle(Look.ash)
            ForEach(tapes, id: \.self) { portion in
                let tag = "kept-\(portion.surah)-\(portion.from)-\(portion.to)"
                Button {
                    if sound.playing == tag { sound.stop() } else { Task { await sound.play(Tapes.kept(portion, child: child.id), tag: tag) } }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: sound.playing == tag ? "stop.fill" : "play.fill").font(.system(size: 12, weight: .bold))
                        Text(store.label(portion)).font(Look.font(14, .bold))
                    }
                    .foregroundStyle(Look.cobalt)
                    .padding(.vertical, 3)
                }
                .buttonStyle(Press())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

// MARK: - Les dates du Ramadan

struct RamadanPage: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        let now = Clock.now
        let settings = store.state.settings
        let season = Ramadan.season(settings, now)
        let mine = settings.ramadanYear == season.year && (settings.ramadanStart != nil || settings.ramadanDays != nil)
        let start = Binding<Date>(get: { Day.date(season.start) ?? now }, set: { date in
            store.update { $0.setRamadan(start: Day.key(date), days: mine ? settings.ramadanDays : nil, year: season.year, Clock.now) }
        })
        let days = Binding<Int>(get: { season.days }, set: { n in
            store.update { $0.setRamadan(start: mine ? settings.ramadanStart : nil, days: n, year: season.year, Clock.now) }
        })
        let lengths: [(value: Int, label: String)] = [(value: 29, label: tr("29 days", "29 jours")), (value: 30, label: tr("30 days", "30 jours"))]
        ParentPageFrame(title: "Ramadan") {
            Card {
                Toggle(isOn: Binding(get: { !settings.ramadanOff }, set: { on in store.update { s in s.set({ $0.ramadanOff = !on }, Clock.now) } })) {
                    SettingLabel(title: tr("Ramadan calendar", "Calendrier du Ramadan"),
                                 detail: tr("30 lanterns, one a day, with a good deed.", "30 lanternes, une par jour, avec une bonne action."))
                }
                .tint(Look.cobalt)
            }
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    // L'année de l'hégire s'écrit telle quelle, sans séparateur de milliers.
                    Text("Ramadan " + String(season.year)).font(Look.display(24)).foregroundStyle(Look.ink)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("First day: ", "Premier jour : ") + Say.long(season.start)).font(Look.font(16, .semibold)).foregroundStyle(Look.ink)
                        Text(mine ? tr("Set by you.", "Réglé par vous.") : tr("Calculated (Umm al-Qura calendar).", "Calculé (calendrier d'Umm al-Qura)."))
                            .font(Look.font(14, .medium)).foregroundStyle(Look.ash)
                    }
                    Hairline()
                    DatePicker(tr("Change the first day", "Changer le premier jour"), selection: start, displayedComponents: .date)
                        .font(Look.font(16, .bold))
                        .foregroundStyle(Look.ink)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Length of the month", "Durée du mois")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                        ChoiceTiles(options: lengths, selection: days)
                    }
                    if mine {
                        Button(tr("Back to the calculated dates", "Revenir aux dates calculées")) {
                            store.update { $0.setRamadan(start: nil, days: nil, year: season.year, Clock.now) }
                        }
                        .buttonStyle(Quiet(color: Look.cobalt))
                        .padding(.leading, -14)
                    }
                }
                .tint(Look.cobalt)
            }
            Text(tr("The start of Ramadan depends on the sighting of the moon and can differ by a day from one country to another. Set it to the announcement your family follows.",
                    "Le début du Ramadan dépend de l'observation de la lune et peut varier d'un jour selon les pays. Réglez-le sur l'annonce que suit votre famille."))
                .font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Les sources et la confidentialité

struct SourcesPage: View {
    @Environment(FamilyStore.self) private var store

    private struct Source: Identifiable {
        var id: String { title }
        var title: String
        var detail: String
        var link: String
    }

    private var sources: [Source] {
        [
            Source(title: tr("Quran text", "Texte du Coran"), detail: "Tanzil Project · Uthmani · Creative Commons Attribution 3.0", link: "https://tanzil.net"),
            Source(title: tr("English translation", "Traduction anglaise"), detail: "Translation by Talal Itani, ClearQuran.com · CC BY-ND 4.0", link: "https://clearquran.com"),
            Source(title: tr("French translation", "Traduction française"), detail: "Rachid Maach · QuranEnc.com · " + store.library.frenchEdition, link: "https://quranenc.com"),
            Source(title: tr("Transliteration", "Translittération"), detail: "quran-json · CC BY-SA 4.0", link: "https://github.com/risan/quran-json"),
            Source(title: tr("Recitation", "Récitation"), detail: Recitation.reciter + " · Quran data provided by Quran Foundation.", link: "https://quran.foundation"),
            Source(title: tr("Arabic typeface", "Police arabe"), detail: "Amiri Quran · SIL Open Font License 1.1", link: "https://www.amirifont.org"),
            Source(title: tr("Interface typeface", "Police de l'interface"), detail: "Bricolage Grotesque · Mathieu Triay · SIL Open Font License 1.1", link: "https://github.com/ateliertriay/bricolage"),
        ]
    }

    var body: some View {
        ParentPageFrame(title: tr("Sources", "Sources"), spacing: 12) {
            Text(tr("Nothing here is generated or rewritten by \(Brand.name): the Arabic text, the translations and the recitation come as they are from these sources.",
                    "Rien ici n'est généré ni réécrit par \(Brand.name) : le texte arabe, les traductions et la récitation viennent tels quels de ces sources."))
                .font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(sources) { source in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(source.title).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                        Text(source.detail).font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                        if let url = URL(string: source.link) {
                            Link(source.link.replacingOccurrences(of: "https://", with: ""), destination: url)
                                .font(Look.font(14, .bold))
                                .foregroundStyle(Look.cobalt)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 13)
                    .overlay(alignment: .bottom) { Hairline() }
                }
            }
            Text(tr("The recitations are not stored in the app: they play from Quran Foundation's servers, and a copy is kept on the device for at most seven days.",
                    "Les récitations ne sont pas dans l'appli : elles s'écoutent depuis les serveurs de Quran Foundation, et une copie reste sur l'appareil au plus sept jours."))
                .font(Look.font(13, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
            Text(Brand.freeText).font(Look.font(13, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PrivacyPage: View {
    private var points: [(String, String, String)] {
        [
            ("hand.raised.fill", tr("Nothing is collected", "Rien n'est collecté"),
             tr("No ads, no analytics, no account, no third-party tracker. \(Brand.name) has no server of its own.",
                "Aucune pub, aucune mesure d'audience, aucun compte, aucun traceur. \(Brand.name) n'a aucun serveur à lui.")),
            ("iphone", tr("Everything stays on the device", "Tout reste sur l'appareil"),
             tr("First names, ages, progress and recordings are stored on this device only.",
                "Les prénoms, les âges, la progression et les enregistrements sont gardés sur cet appareil seulement.")),
            ("icloud.fill", tr("The family link", "Le lien familial"),
             tr("If you link a second device, progress and the recordings waiting for a parent travel through your family's own iCloud. \(Brand.name) cannot read it.",
                "Si vous reliez un deuxième appareil, la progression et les enregistrements qui attendent un parent passent par l'iCloud de votre famille. \(Brand.name) ne peut pas le lire.")),
            ("mic.fill", tr("The microphone", "Le micro"),
             tr("It is used only while your child records a recitation. A starred recording is deleted, or kept on the device if you use the parent reports.",
                "Il ne sert que pendant que votre enfant enregistre sa récitation. Un enregistrement étoilé est effacé, ou gardé sur l'appareil si vous utilisez les rapports parent.")),
            ("antenna.radiowaves.left.and.right", tr("The recitations", "Les récitations"),
             tr("They are downloaded from Quran Foundation's servers. The request carries no identifier; like any web server, theirs sees the device's IP address.",
                "Elles sont téléchargées depuis les serveurs de Quran Foundation. La demande ne porte aucun identifiant ; comme tout serveur web, le leur voit l'adresse IP de l'appareil.")),
            ("creditcard.fill", tr("Purchases", "Les achats"),
             tr("The subscription is handled by Apple. \(Brand.name) never sees your payment details.",
                "L'abonnement est géré par Apple. \(Brand.name) ne voit jamais vos moyens de paiement.")),
            ("trash.fill", tr("Erasing", "Effacer"),
             tr("“Erase everything”, in the parent area, deletes the children, the progress and the recordings from this device.",
                "« Tout effacer », dans l'espace parent, supprime de cet appareil les enfants, la progression et les enregistrements.")),
        ]
    }

    var body: some View {
        ParentPageFrame(title: tr("Privacy", "Confidentialité"), spacing: 0) {
            ForEach(points, id: \.1) { point in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: point.0)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Look.cobalt))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(point.1).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                        Text(point.2).font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}

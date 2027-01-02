import SwiftUI
import UserNotifications

// L'espace parent, derrière sa porte : écouter et donner les étoiles, les enfants, la progression, la durée des
// séances, les dates du Ramadan, le lien entre deux appareils, l'abonnement, les sources et la confidentialité.
// Tout achat, tout lien vers l'extérieur et tout réglage de l'appli se trouvent ici, et nulle part ailleurs.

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
                VStack(spacing: 20) {
                    ListenSection()
                    CheerSection()
                    TimeSection()
                    menu
                    SettingsSection()
                    Button(tr("Erase everything", "Tout effacer"), role: .destructive) { erasing = true }
                        .font(Look.font(15, .bold))
                        .padding(.top, 6)
                    Text(Brand.privacy).font(Look.font(12, .medium)).foregroundStyle(Look.faint)
                }
                .padding(18)
            }
            .background(Look.paper.ignoresSafeArea())
            .navigationTitle(tr("Parents", "Espace parent"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("Done", "Terminé")) { nav.parent = nil }.font(Look.font(17, .bold))
                }
            }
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
        .tint(Look.tealDeep)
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

    private var menu: some View {
        VStack(spacing: 10) {
            NavigationLink(value: Route.children) {
                MenuRow(icon: "figure.and.child.holdinghands", title: tr("Children", "Enfants"),
                        detail: store.state.kids.map(\.name).joined(separator: ", "))
            }
            NavigationLink(value: Route.report) {
                MenuRow(icon: "chart.bar.fill", title: tr("Progress", "Progression"), detail: tr("Surahs, stars, practice days", "Sourates, étoiles, jours de pratique"))
            }
            NavigationLink(value: Route.ramadan) {
                MenuRow(icon: "moon.stars.fill", title: "Ramadan", detail: tr("Dates and calendar", "Dates et calendrier"))
            }
            NavigationLink(value: Route.family) {
                MenuRow(icon: "person.2.fill", title: tr("Family link", "Lien familial"),
                        detail: store.state.duo == nil ? tr("Use a second device", "Utiliser un deuxième appareil")
                            : count(store.state.duo?.members.count ?? 0, "other device", "autre appareil", ens: "other devices", frs: "autres appareils"))
            }
            Button {
                paywall = true
            } label: {
                MenuRow(icon: "heart.circle.fill", title: Brand.family,
                        detail: store.state.premium ? tr("Active", "Actif") : tr("7-day free trial", "7 jours d'essai gratuit"))
            }
            NavigationLink(value: Route.sources) {
                MenuRow(icon: "books.vertical.fill", title: tr("Sources", "Sources"), detail: tr("Text, translations, recitation", "Texte, traductions, récitation"))
            }
            NavigationLink(value: Route.privacy) {
                MenuRow(icon: "lock.shield.fill", title: tr("Privacy", "Confidentialité"), detail: tr("Nothing is collected", "Rien n'est collecté"))
            }
        }
        .buttonStyle(Press())
    }
}

struct MenuRow: View {
    var icon: String
    var title: String
    var detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.teal))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Look.font(17, .bold)).foregroundStyle(Look.ink)
                Text(detail).font(Look.font(14, .medium)).foregroundStyle(Look.grey).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .heavy)).foregroundStyle(Look.faint)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.card))
        .contentShape(Rectangle())
    }
}

// MARK: - Écouter et donner l'étoile

struct ListenSection: View {
    @Environment(FamilyStore.self) private var store

    var body: some View {
        let waiting = store.state.waiting()
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("To listen", "À écouter"))
            if waiting.isEmpty {
                Card {
                    Label(tr("Nothing is waiting. Recordings appear here after each session.", "Rien n'attend. Les enregistrements arrivent ici après chaque séance."), systemImage: "checkmark.circle.fill")
                        .font(Look.font(15, .semibold)).foregroundStyle(Look.grey)
                }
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
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    EmblemView(emblem: child?.emblem ?? 0, tint: child?.tint ?? 0, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(Look.font(17, .bold)).foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(when).font(Look.font(14, .medium)).foregroundStyle(Look.grey)
                    }
                    Spacer(minLength: 0)
                }
                if !here, Launch.shot == nil {
                    Text(missing)
                        .font(Look.font(13, .medium)).foregroundStyle(Look.grey)
                }
                HStack(spacing: 10) {
                    if here || Launch.shot != nil {
                        Button {
                            if sound.playing == clip.id { sound.stop() } else { Task { await sound.play(Tapes.url(clip), tag: clip.id) } }
                        } label: {
                            Image(systemName: sound.playing == clip.id ? "stop.fill" : "play.fill")
                        }
                        .buttonStyle(Chunky(color: Look.dusk, deep: Look.night, height: 50, radius: 18))
                        .frame(width: 76)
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
                        .foregroundStyle(Look.nightDeep)
                    }
                    .buttonStyle(Chunky(color: Look.gold, deep: Look.goldDeep, height: 50, radius: 18))
                    Button(tr("Once more", "Encore une fois")) {
                        sound.stop()
                        store.update { $0.again(clip.id, Clock.now) }
                        Tapes.drop(clip)
                    }
                    .buttonStyle(Quiet(color: Look.tealDeep))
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
                SectionTitle(text: tr("Encourage \(child.name)", "Encourager \(child.name)"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Cheer.kinds.indices, id: \.self) { i in
                        Button {
                            Feel.success()
                            store.update { $0.cheer(kind: i, from: $0.companion, to: child.id, Clock.now) }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: Cheer.kinds[i].icon).font(.system(size: 15, weight: .bold)).foregroundStyle(Look.goldDeep)
                                Text(tr(Cheer.kinds[i].en, Cheer.kinds[i].fr)).font(Look.font(14, .bold)).foregroundStyle(Look.ink)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.card))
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
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("Today", "Aujourd'hui"))
            ForEach(store.state.kids) { kid in
                let used = store.state.secondsToday(kid.id, now)
                let left = store.state.timeLeft(kid.id, now)
                Card(padding: 14) {
                    HStack(spacing: 12) {
                        EmblemView(emblem: kid.emblem, tint: kid.tint, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kid.name).font(Look.font(17, .bold)).foregroundStyle(Look.ink)
                            Text(Say.minutes(used) + (left.map { " · " + tr("\(Say.minutes($0)) left", "reste \(Say.minutes($0))") } ?? ""))
                                .font(Look.font(14, .medium)).foregroundStyle(left == 0 ? Look.rose : Look.grey)
                        }
                        Spacer(minLength: 0)
                        if left != nil {
                            Button("+5 min") {
                                Feel.tick()
                                store.update { $0.grant(minutes: 5, child: kid.id, Clock.now) }
                            }
                            .buttonStyle(Quiet(color: Look.tealDeep))
                        }
                    }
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
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("Settings", "Réglages"))
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Session time per day", "Temps de séance par jour")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                        Picker("", selection: setting({ $0.sessionMinutes }, { $0.sessionMinutes = $1 })) {
                            ForEach(Settings.sessionChoices, id: \.self) { m in
                                Text(m == 0 ? tr("No limit", "Sans limite") : "\(m) min").tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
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
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Language", "Langue")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                        Picker("", selection: Binding(get: { store.state.lang ?? .en }, set: { lang in store.update { $0.lang = lang } })) {
                            ForEach(Lang.allCases, id: \.self) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .tint(Look.teal)
            }
        }
    }
}

struct SettingLabel: View {
    var title: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
            Text(detail).font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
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
        ScrollView {
            VStack(spacing: 12) {
                ForEach(store.state.kids) { kid in
                    Button {
                        editing = Editing(child: kid.id)
                    } label: {
                        HStack(spacing: 14) {
                            EmblemView(emblem: kid.emblem, tint: kid.tint, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kid.name).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                                Text(count(kid.age, "year", "an") + " · " + count(store.state.track(kid.id).stars, "star", "étoile"))
                                    .font(Look.font(14, .medium)).foregroundStyle(Look.grey)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "pencil").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.faint)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card))
                    }
                    .buttonStyle(Press())
                }
                Button {
                    if store.state.canAddChild { editing = Editing(child: nil) } else { paywall = true }
                } label: {
                    Label(tr("Add a child", "Ajouter un enfant"), systemImage: store.state.canAddChild ? "plus" : "lock.fill")
                }
                .buttonStyle(Chunky(height: 56))
                .disabled(store.state.kids.count >= FamilyState.childLimit)
                .padding(.top, 6)
                Text(store.state.has(.children) ? tr("Up to 4 children, each with their own path.", "Jusqu'à 4 enfants, chacun son parcours.")
                     : tr("One child for free. Up to 4 with \(Brand.family).", "Un enfant gratuitement. Jusqu'à 4 avec \(Brand.family)."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.grey)
            }
            .padding(18)
        }
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle(tr("Children", "Enfants"))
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
                Text(target.child == nil ? tr("New child", "Nouvel enfant") : tr("Edit", "Modifier")).font(Look.font(24, .heavy)).foregroundStyle(Look.ink)
                Spacer()
                RoundIcon(icon: "xmark", label: tr("Close", "Fermer"), size: 44, color: Look.card, ink: Look.grey) { dismiss() }
            }
            .padding(18)
            ScrollView {
                VStack(spacing: 18) {
                    ChildForm(name: $name, age: $age, emblem: $emblem, tint: $tint)
                    if let id = target.child, store.state.kids.count > 1 {
                        Button(tr("Remove \(name)", "Retirer \(name)"), role: .destructive) { removing = true }
                            .font(Look.font(15, .bold))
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
                .padding(18)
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
            .buttonStyle(Chunky())
            .disabled(FamilyState.clean(name).isEmpty)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
        .background(Look.paper.ignoresSafeArea())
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.state.kids.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.state.kids) { k in
                                Button {
                                    chosen = k.id
                                } label: {
                                    Text(k.name).font(Look.font(15, .bold)).foregroundStyle(k.id == kid?.id ? .white : Look.ink)
                                        .padding(.horizontal, 16).frame(height: 40)
                                        .background(Capsule().fill(k.id == kid?.id ? Look.tint(k.tint) : Look.card))
                                }
                                .buttonStyle(Press())
                            }
                        }
                    }
                }
                if let kid {
                    let track = store.state.track(kid.id)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        StatTile(value: "\(store.state.surahsDone(kid.id))/\(Journey.path.count)", label: tr("surahs known", "sourates sues"), icon: "book.fill")
                        StatTile(value: "\(track.stars)", label: tr("stars", "étoiles"), icon: "star.fill")
                        StatTile(value: "\(track.practiceDays)", label: tr("days of practice", "jours de pratique"), icon: "calendar")
                        StatTile(value: "\(track.together.count)", label: tr("days together", "jours ensemble"), icon: "heart.fill")
                    }
                    if store.state.has(.reports) {
                        WeekBars(track: track)
                        SectionTitle(text: tr("Surah by surah", "Sourate par sourate"))
                        ForEach(Journey.path.filter { store.state.progress($0, kid.id) > 0 }, id: \.self) { id in
                            SurahReport(surah: id, child: kid)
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
            .padding(18)
        }
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle(tr("Progress", "Progression"))
        .onDisappear { sound.stop() }
    }
}

struct StatTile: View {
    var value: String
    var label: String
    var icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(Look.goldDeep)
            Text(value).font(Look.font(28, .heavy)).foregroundStyle(Look.ink).monospacedDigit()
            Text(label).font(Look.font(14, .medium)).foregroundStyle(Look.grey)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card))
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
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("The last 7 days", "Les 7 derniers jours") + " · " + Say.minutes(seconds.reduce(0, +)))
                    .font(Look.font(15, .bold)).foregroundStyle(Look.ink)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(days.indices, id: \.self) { i in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(seconds[i] > 0 ? Look.teal : Look.hair)
                                .frame(height: max(6, 70 * CGFloat(seconds[i]) / CGFloat(top)))
                            Text(String(Say.weekday(days[i]).prefix(1)).uppercased()).font(Look.font(12, .bold)).foregroundStyle(Look.grey)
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
        let kept = kept
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(store.name(surah)).font(Look.font(17, .bold)).foregroundStyle(Look.ink)
                    Spacer()
                    Image(systemName: "star.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Look.gold)
                    Text("\(store.state.stars(surah, child.id))/\(total)").font(Look.font(14, .bold)).foregroundStyle(Look.grey)
                }
                Text(tr("\(known) of \(total) verses recited", "\(known) versets récités sur \(total)")).font(Look.font(14, .medium)).foregroundStyle(Look.grey)
                ForEach(kept, id: \.self) { portion in
                    let tag = "kept-\(portion.surah)-\(portion.from)-\(portion.to)"
                    Button {
                        if sound.playing == tag { sound.stop() } else { Task { await sound.play(Tapes.kept(portion, child: child.id), tag: tag) } }
                    } label: {
                        Label(store.label(portion), systemImage: sound.playing == tag ? "stop.fill" : "play.fill")
                            .font(Look.font(14, .bold)).foregroundStyle(Look.tealDeep)
                    }
                    .buttonStyle(Press())
                }
            }
        }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card {
                    Toggle(isOn: Binding(get: { !settings.ramadanOff }, set: { on in store.update { s in s.set({ $0.ramadanOff = !on }, Clock.now) } })) {
                        SettingLabel(title: tr("Ramadan calendar", "Calendrier du Ramadan"),
                                     detail: tr("30 lanterns, one a day, with a good deed.", "30 lanternes, une par jour, avec une bonne action."))
                    }
                    .tint(Look.teal)
                }
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Ramadan \(season.year)").font(Look.font(20, .heavy)).foregroundStyle(Look.ink)
                        Text(tr("First day: ", "Premier jour : ") + Say.long(season.start)).font(Look.font(16, .semibold)).foregroundStyle(Look.ink)
                        Text(mine ? tr("Set by you.", "Réglé par vous.") : tr("Calculated (Umm al-Qura calendar).", "Calculé (calendrier d'Umm al-Qura)."))
                            .font(Look.font(14, .medium)).foregroundStyle(Look.grey)
                        DatePicker(tr("Change the first day", "Changer le premier jour"), selection: start, displayedComponents: .date)
                            .font(Look.font(16, .semibold))
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("Length of the month", "Durée du mois")).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                            Picker("", selection: days) {
                                Text(tr("29 days", "29 jours")).tag(29)
                                Text(tr("30 days", "30 jours")).tag(30)
                            }
                            .pickerStyle(.segmented)
                        }
                        if mine {
                            Button(tr("Back to the calculated dates", "Revenir aux dates calculées")) {
                                store.update { $0.setRamadan(start: nil, days: nil, year: season.year, Clock.now) }
                            }
                            .buttonStyle(Quiet(color: Look.tealDeep))
                        }
                    }
                    .tint(Look.teal)
                }
                Text(tr("The start of Ramadan depends on the sighting of the moon and can differ by a day from one country to another. Set it to the announcement your family follows.",
                        "Le début du Ramadan dépend de l'observation de la lune et peut varier d'un jour selon les pays. Réglez-le sur l'annonce que suit votre famille."))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
        }
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle("Ramadan")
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
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Nothing here is generated or rewritten by \(Brand.name): the Arabic text, the translations and the recitation come as they are from these sources.",
                        "Rien ici n'est généré ni réécrit par \(Brand.name) : le texte arabe, les traductions et la récitation viennent tels quels de ces sources."))
                    .font(Look.font(15, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                ForEach(sources) { source in
                    Card(padding: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(source.title).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                            Text(source.detail).font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                            if let url = URL(string: source.link) {
                                Link(source.link.replacingOccurrences(of: "https://", with: ""), destination: url).font(Look.font(14, .bold))
                            }
                        }
                    }
                }
                Text(tr("The recitations are not stored in the app: they play from Quran Foundation's servers, and a copy is kept on the device for at most seven days.",
                        "Les récitations ne sont pas dans l'appli : elles s'écoutent depuis les serveurs de Quran Foundation, et une copie reste sur l'appareil au plus sept jours."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                Text(Brand.freeText).font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
        }
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle(tr("Sources", "Sources"))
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(points, id: \.1) { point in
                    Card(padding: 14) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: point.0).font(.system(size: 17, weight: .bold)).foregroundStyle(Look.tealDeep).frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(point.1).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                                Text(point.2).font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .padding(18)
        }
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle(tr("Privacy", "Confidentialité"))
    }
}

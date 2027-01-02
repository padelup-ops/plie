import CloudKit
import SwiftUI
import UIKit

// L'appli : un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour, et pendant le
// Ramadan ils allument une lanterne par jour. Aucune pub, aucun compte, rien n'est collecté : la progression et les
// enregistrements restent sur l'appareil, et ne passent par l'iCloud de la famille que si le parent relie un
// deuxième appareil.

final class AppDelegate: NSObject, UIApplicationDelegate {
    // Un iPhone classique reste droit. L'iPhone Duo et l'iPad suivent l'appareil.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        guard let size = window?.bounds.size, size.width > 0 else { return .allButUpsideDown }
        return Screen.looksLikeDuo(size) ? .all : .portrait
    }

    /// La scène a son délégué : c'est lui que l'iPhone prévient quand un lien de famille est ouvert.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication { configuration.delegateClass = SceneDelegate.self }
        return configuration
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Launch.duo.pushed(true)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Launch.duo.pushed(false)
    }

    /// iCloud réveille l'appli (notification silencieuse) : un autre appareil de la famille vient d'écrire.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in
            await Launch.duo.refresh()
            completionHandler(.newData)
        }
    }
}

/// Le lien de famille, ouvert depuis Messages : au lancement ou pendant que l'appli tourne.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        Launch.sceneSeen = true
        if let metadata = connectionOptions.cloudKitShareMetadata { Launch.duo.arrive(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Launch.duo.arrive(cloudKitShareMetadata)
    }
}

// MARK: - Où l'on est dans l'appli

enum Tab: String, CaseIterable {
    case home, ramadan, read
}

/// Les pages de l'espace parent. On n'y entre que par la porte (ParentGate).
enum ParentPage: String, Identifiable {
    case home, listen, paywall, family, time
    var id: String { rawValue }
}

/// Une séance : un morceau à apprendre, ou une sourate entière à réviser, pour un enfant.
struct LessonPlan: Identifiable, Equatable {
    var child: String
    var portion: Portion
    /// Une révision : la sourate est déjà sue, on l'écoute en entier puis on la récite.
    var review = false
    /// Le jour du Ramadan dont cette séance allume la lanterne.
    var lantern: Int?
    var id: String { "\(child)|\(portion.surah):\(portion.from)-\(portion.to)|\(review)|\(lantern ?? 0)" }
}

enum LessonStep: Equatable {
    case listen, words, recall, record, parent, done
}

@Observable
final class Nav {
    var tab = Tab.home
    /// La séance ouverte, par-dessus tout.
    var lesson: LessonPlan?
    /// L'espace parent ouvert (derrière sa porte).
    var parent: ParentPage?
    /// La sourate ouverte dans « Lire ».
    var reading: Int?
    /// La lanterne regardée de près.
    var lanternDay: Int?
    /// L'accueil de l'installation : l'étape affichée.
    var onboarding = 0

    // Pour les captures d'écran seulement.
    @ObservationIgnored var lessonStep: LessonStep?
    @ObservationIgnored var lessonOutcome: LessonView.Outcome?
    @ObservationIgnored var gateOpen = false
    @ObservationIgnored var paywall = false
    @ObservationIgnored var parentPath: [ParentView.Route] = []
}

// MARK: - Le lancement

enum Launch {
    static let store = FamilyStore()
    static let nav = Nav()
    static let sound = Sound()
    static let recorder = Recorder()
    static let recitations = Recitations()

    /// Capture demandée au lancement (`-shot nom`) : une famille d'exemple, rien n'est enregistré.
    /// Seulement dans la version de mise au point (celle du simulateur, pour les captures) : la version envoyée à
    /// Apple et aux familles ne peut jamais afficher de données d'exemple.
    static let shot: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }()
    /// Le lien de famille : iCloud sur un appareil, un deuxième appareil d'exemple pour les captures.
    static let duo = FamilyEngine(store: store, demo: shot != nil)
    /// L'abonnement : l'App Store sur un appareil, des formules d'exemple pour les captures.
    static let shop = Shop(store: store, demo: shot != nil)
    /// Le délégué de scène a bien été branché par le système (dit dans la sonde des captures).
    static var sceneSeen = false
    /// L'écran tel qu'il vient d'être mesuré (dit dans la sonde des captures).
    static var screen = Screen()

    static func start() {
        if let shot {
            store.persists = false
            Feel.silent = true
            pose(shot)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { probe(shot) }
        } else {
            store.load()
            Recitations.sweep()
            Tapes.sweep(keeping: store.state.pending)
        }
        Voice.shared.enabled = store.state.sounds
        Fx.enabled = store.state.effects
        Fx.prepare()
        Feel.prepare()
    }

    /// Ce que le simulateur a en place, pour savoir ce que valent les captures.
    private static func probe(_ shot: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sonde.txt")
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let s = store.state
        let faces = ["AmiriQuran-Regular", "Nunito-SemiBold", "Nunito-Bold", "Nunito-ExtraBold", "Nunito-Black", "Fredoka-SemiBold"]
        let fonts = faces.map { UIFont(name: $0, size: 12) == nil ? "MANQUE " + $0 : "ok" }.joined(separator: ",")
        let line = "\(shot) : \(store.library.surahs.count) sourates, police [\(fonts)], \(s.kids.count) enfant(s), onglet \(nav.tab.rawValue), "
            + "séance \(nav.lesson?.id ?? "aucune"), parent \(nav.parent?.rawValue ?? "fermé"), lien \(s.duo == nil ? "non" : "\(s.duo?.members.count ?? 0) appareil(s)"), "
            + "scène \(sceneSeen ? "branchée" : "absente"), écran \(Int(screen.size.width)) x \(Int(screen.size.height))"
            + (screen.duo ? " duo" : "") + (screen.wide ? " large" : "") + (screen.book ? " livre" : "")
            + (screen.camera.map { " appareil photo \(Int($0.minX)),\(Int($0.minY))" } ?? "")
        try? (before + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Place l'heure de l'appli au jour `day` du Ramadan (ou de l'Aïd, au-delà de 30), vers dix heures du matin.
    private static func ramadan(day: Int) {
        let season = Ramadan.season(Settings(), Date())
        guard let start = Day.date(season.start) else { return }
        let target = start.addingTimeInterval(Double(day - 1) * 86_400 + 10 * 3600)
        Clock.shift = target.timeIntervalSinceNow
    }

    /// Les écrans des captures. `accueil+fr` : le même écran en français.
    private static func pose(_ name: String) {
        let parts = name.split(separator: "+").map(String.init)
        let shot = parts.first ?? name
        let lang: Lang = parts.contains("fr") ? .fr : .en
        Lang.app = lang
        func family(plus: Bool = true, lanterns: Int = 0, today: Bool = false, pending: Bool = true) {
            store.replace(Demo.family(Clock.now, lang: lang, plus: plus, lanterns: lanterns, today: today, pending: pending))
        }
        let yanis = Demo.first
        switch shot {
        case "bienvenue":
            var s = FamilyState()
            s.lang = lang
            store.replace(s)
        case "onb-parent", "onb-enfant", "onb-fin":
            var s = FamilyState()
            s.lang = lang
            store.replace(s)
            nav.onboarding = shot == "onb-parent" ? 1 : shot == "onb-enfant" ? 2 : 3
        case "accueil": family()
        case "accueil-repos": family(today: true)
        case "accueil-gratuit": family(plus: false)
        case "lecon-ecoute", "lecon-mots", "lecon-micro", "lecon-parent", "lecon-bravo", "lecon-encore":
            family()
            nav.lesson = LessonPlan(child: yanis, portion: Portion(surah: 113, from: 1, to: 3))
            nav.lessonStep = ["lecon-ecoute": .listen, "lecon-mots": .words, "lecon-micro": .record, "lecon-parent": .parent][shot] ?? .done
            nav.lessonOutcome = shot == "lecon-encore" ? .again : .star
        case "revision":
            family()
            nav.lesson = LessonPlan(child: yanis, portion: Journey.whole(112), review: true)
            nav.lessonStep = .recall
        case "ramadan-avant":
            family()
            nav.tab = .ramadan
        case "ramadan", "ramadan-accueil", "ramadan-jour", "ramadan-bravo":
            ramadan(day: 12)
            family(lanterns: 11)
            if shot != "ramadan-accueil" { nav.tab = .ramadan }
            if shot == "ramadan-jour" { nav.lanternDay = 12 }
            if shot == "ramadan-bravo" {
                let item = Ramadan.item(12)
                nav.lesson = LessonPlan(child: yanis, portion: item.portion, review: item.review, lantern: 12)
                nav.lessonStep = .done
                nav.lessonOutcome = .star
            }
        case "ramadan-gratuit":
            ramadan(day: 9)
            family(plus: false, lanterns: 7)
            nav.tab = .ramadan
        case "aid":
            ramadan(day: 31)
            family(lanterns: 30)
            nav.tab = .ramadan
        case "lire":
            family()
            nav.tab = .read
        case "sourate", "fatiha":
            family()
            nav.tab = .read
            nav.reading = shot == "fatiha" ? 1 : 112
        case "porte":
            family()
            nav.parent = .home
        case "parent", "parent-ecoute", "parent-temps":
            family()
            nav.gateOpen = true
            nav.parent = shot == "parent-temps" ? .time : .home
        case "rapport", "parent-ramadan", "enfants", "sources", "confidentialite", "famille", "famille-invite", "famille-liee":
            family()
            nav.gateOpen = true
            nav.parent = .home
            switch shot {
            case "rapport": nav.parentPath = [.report]
            case "parent-ramadan": nav.parentPath = [.ramadan]
            case "enfants": nav.parentPath = [.children]
            case "sources": nav.parentPath = [.sources]
            case "confidentialite": nav.parentPath = [.privacy]
            default:
                nav.parentPath = [.family]
                if shot != "famille" {
                    store.update { $0.duo = Demo.link(Clock.now, linked: shot == "famille-liee", lang: lang) }
                    if shot == "famille-liee" { (duo.cloud as? DemoCloud)?.others = [Demo.other(Clock.now, lang: lang)] }
                }
            }
        case "famille-gratuit":
            family(plus: false)
            nav.gateOpen = true
            nav.parent = .home
            nav.parentPath = [.family]
        case "plus", "plus-actif":
            family(plus: shot == "plus-actif")
            shop.pose(active: shot == "plus-actif")
            nav.gateOpen = true
            nav.parent = .home
            nav.paywall = true
        // Un encouragement arrive de l'autre appareil : le bandeau se montre sur l'accueil.
        case "bravo":
            family()
            store.update { $0.duo = Demo.link(Clock.now, linked: true, lang: lang) }
            var other = Demo.other(Clock.now, lang: lang)
            (duo.cloud as? DemoCloud)?.others = [other]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                var cheer = Cheer()
                cheer.id = "demo-cheer"
                cheer.from = other.companion
                cheer.device = other.device
                cheer.to = yanis
                cheer.kind = 1
                cheer.at = Clock.now
                other.cheers = [cheer]
                other.at = Clock.now
                (duo.cloud as? DemoCloud)?.others = [other]
                Task { @MainActor in await duo.refresh() }
            }
        default: family()
        }
    }
}

// MARK: - La famille d'exemple des captures

enum Demo {
    static let first = "demo-yanis"
    static let second = "demo-lina"
    static let invite = DuoInvite.prefix + "0c9K7m2QXr4TX9BdPz3A#AyahDuo"

    /// Une séance d'exemple, passée par les vraies fonctions de l'appli.
    private static func learn(_ s: inout FamilyState, _ child: String, _ portion: Portion, _ at: Date, star: Bool = true,
                              lantern: String? = nil, review: Bool = false) {
        var clip = Clip()
        clip.id = "demo-\(child)-\(portion.surah)-\(portion.from)-\(Int(at.timeIntervalSince1970))"
        clip.child = child
        clip.surah = portion.surah
        clip.from = portion.from
        clip.to = portion.to
        clip.at = at
        clip.seconds = 21
        clip.device = s.device
        clip.review = review
        for key in portion.keys {
            s.heard(key, child: child, at)
            s.said(key, child: child, at)
        }
        s.practiced(330, child: child, at)
        s.tape(clip, verses: Journey.counts[portion.surah] ?? 0, lantern: lantern, at)
        if star { s.star(clip.id, at) }
    }

    /// Yanis (7 ans) et Lina (5 ans). Hors Ramadan : deux sourates sues, la troisième ouverte aujourd'hui.
    /// `lanterns` : le nombre de lanternes déjà allumées ce Ramadan. `today` : la séance du jour est faite.
    static func family(_ now: Date, lang: Lang, plus: Bool = true, lanterns: Int = 0, today: Bool = false, pending: Bool = true) -> FamilyState {
        var s = FamilyState()
        s.onboarded = true
        s.device = "demo-device"
        s.lang = lang
        s.companion = lang == .fr ? "Maman" : "Mom"
        s.plus = true
        let born = now.addingTimeInterval(-40 * 86_400)
        s.addChild(name: "Yanis", age: 7, emblem: 0, tint: 0, id: first, born)
        // Sans l'abonnement, un seul enfant.
        if plus { s.addChild(name: "Lina", age: 5, emblem: 5, tint: 2, id: second, born.addingTimeInterval(60)) }
        s.current = first
        func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

        if lanterns > 0 {
            // Le Ramadan : une lanterne par jour, en suivant le plan.
            let season = Ramadan.season(s.settings, now)
            for day in 1...min(lanterns, season.days) {
                let item = Ramadan.item(day)
                let at = (Day.date(season.date(of: day)) ?? now).addingTimeInterval(18 * 3600)
                learn(&s, first, item.portion, min(at, now.addingTimeInterval(-3600)), lantern: season.key(day), review: item.review)
                if day % 3 != 0 { learn(&s, second, item.portion, min(at, now.addingTimeInterval(-3000)), lantern: season.key(day), review: item.review) }
            }
        } else {
            // Al-Fatiha en deux morceaux, puis Al-Ikhlas : une sourate par semaine.
            learn(&s, first, Portion(surah: 1, from: 1, to: 4), ago(16))
            learn(&s, first, Portion(surah: 1, from: 5, to: 7), ago(15))
            learn(&s, first, Journey.whole(1), ago(13), review: true)
            learn(&s, first, Journey.whole(112), ago(8))
            learn(&s, first, Journey.whole(112), ago(6), review: true)
            learn(&s, first, Journey.whole(1), ago(4), review: true)
            learn(&s, first, Journey.whole(112), ago(2), review: true)
            learn(&s, first, Journey.whole(1), ago(1), review: true)
            learn(&s, second, Portion(surah: 1, from: 1, to: 4), ago(5))
            learn(&s, second, Portion(surah: 1, from: 5, to: 7), ago(1), star: false)
            if today { learn(&s, first, Portion(surah: 113, from: 1, to: 3), now.addingTimeInterval(-1200), star: !pending) }
        }
        if !pending { s.pending = [] }
        s.plus = plus
        return s
    }

    /// L'autre appareil de la famille : le téléphone de papa.
    static func other(_ now: Date, lang: Lang) -> Snapshot {
        var o = Snapshot()
        o.device = "demo-other"
        o.companion = lang == .fr ? "Papa" : "Dad"
        o.at = now.addingTimeInterval(-40)
        return o
    }

    static func link(_ now: Date, linked: Bool, lang: Lang) -> DuoLink {
        var link = DuoLink(host: true, seat: DuoSeat(zone: "demo", owner: "demo"), invite: invite, since: now.addingTimeInterval(linked ? -9 * 86_400 : -600))
        if linked { link.members["demo-other"] = lang == .fr ? "Papa" : "Dad" }
        return link
    }
}

// MARK: - La racine

struct RootView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Environment(Shop.self) private var shop
    @Environment(Nav.self) private var nav
    @Environment(\.scenePhase) private var phase

    /// L'écran du moment est-il sur la nuit du Ramadan (et non sur le blanc du jour) ?
    private var onNight: Bool { store.state.onboarded && nav.tab == .ramadan }

    var body: some View {
        @Bindable var nav = nav
        Group {
            // La langue change : les écrans se redessinent dans la nouvelle langue.
            if store.state.onboarded {
                MainView().stage().id(store.state.lang).transition(.opacity)
            } else {
                OnboardingView().stage().id(store.state.lang).transition(.opacity)
            }
        }
        .background(Look.white.ignoresSafeArea())
        .animation(.smooth(duration: 0.4), value: store.state.onboarded)
        .fullScreenCover(item: $nav.lesson) { plan in
            LessonView(plan: plan).stage().environment(\.colorScheme, .light)
        }
        .fullScreenCover(item: $nav.parent) { page in
            ParentArea(start: page).stage().environment(\.colorScheme, .light).preferredColorScheme(.light)
        }
        // Ce qui arrive d'un autre appareil de la famille (une étoile, un encouragement) s'annonce en haut de l'écran.
        .overlay(alignment: .top) {
            if let news = duo.news, store.state.onboarded, nav.lesson == nil, nav.parent == nil {
                NewsBanner(news: news) { duo.news = nil }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .task(id: duo.news) {
            // Le bandeau se retire tout seul (sauf pour une capture d'écran).
            guard duo.news != nil, Launch.shot == nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { withAnimation(.smooth(duration: 0.3)) { duo.news = nil } }
        }
        .onChange(of: phase, initial: true) { _, new in
            if new == .active {
                duo.wake()
                // L'abonnement a pu changer ailleurs (autre appareil, réglages de l'iPhone).
                Task { await shop.start() }
            } else {
                duo.rest()
                Launch.sound.stop()
                Voice.shared.stop()
            }
        }
        // La famille change : ma copie part vers les autres appareils.
        .onChange(of: store.state) { _, new in
            Voice.shared.enabled = new.sounds
            Fx.enabled = new.effects
            duo.changed()
        }
        // Un lien de famille vient d'être ouvert : l'espace parent montre où en est la liaison.
        // Rien n'est relié ici : le parent passe la porte, puis dit oui ou non.
        .onChange(of: duo.arrivals, initial: true) { _, count in
            if count > 0, store.state.onboarded {
                nav.lesson = nil
                nav.parent = .family
            }
        }
        // Tout effacé : ce qui était ouvert se ferme, l'accueil revient.
        .onChange(of: store.state.onboarded) { _, on in
            if !on {
                nav.lesson = nil
                nav.parent = nil
                nav.reading = nil
                nav.lanternDay = nil
                nav.tab = .home
                nav.onboarding = 0
            }
        }
        // Les pièces de l'appli ont leurs propres couleurs, toujours claires. Seule l'heure en haut de l'écran suit le
        // fond : blanche sur la nuit du Ramadan, sombre partout ailleurs.
        .environment(\.colorScheme, .light)
        .preferredColorScheme(onNight ? .dark : .light)
        .environment(\.locale, Locale(identifier: store.state.lang == .fr ? "fr_FR" : "en_US"))
        // L'écran est mesuré ici, une fois, pour tout ce qui s'affiche (la séance et l'espace parent compris).
        .measured()
    }
}

/// Les trois écrans de l'enfant et leurs onglets : en bas d'un écran étroit, en colonne à gauche d'un écran large.
struct MainView: View {
    @Environment(Nav.self) private var nav
    @Environment(\.screen) private var screen

    var body: some View {
        Group {
            switch nav.tab {
            case .home: HomeView()
            case .ramadan: RamadanView()
            case .read: ReaderView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !screen.wide { TabBar() } }
        .safeAreaInset(edge: .leading, spacing: 0) { if screen.wide { TabBar() } }
    }
}

struct TabBar: View {
    @Environment(Nav.self) private var nav
    @Environment(\.screen) private var screen

    private func item(_ tab: Tab) -> (icon: String, text: String) {
        switch tab {
        case .home: return ("map.fill", tr("Path", "Chemin"))
        case .ramadan: return ("moon.fill", "Ramadan")
        case .read: return ("book.fill", tr("Read", "Lire"))
        }
    }

    var body: some View {
        let night = nav.tab == .ramadan
        // Écran large : les onglets l'un sous l'autre, dans une colonne.
        let rail = screen.wide
        let layout = rail ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Tab.allCases, id: \.self) { tab in
                let on = nav.tab == tab, look = item(tab)
                let quiet = night ? Look.nightMute : Look.mute
                let lit = night ? Look.gold : Look.skyDeep
                Button {
                    Feel.press(0.5)
                    if tab == .read, nav.tab == .read { nav.reading = nil }
                    nav.lanternDay = nil
                    nav.tab = tab
                } label: {
                    // L'onglet où l'on est : posé sur un cartouche cerné.
                    VStack(spacing: 2) {
                        Image(systemName: look.icon).font(.system(size: 22, weight: .bold))
                        Text(look.text.uppercased()).font(Look.caps(11)).tracking(0.6).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(on ? lit : quiet)
                    .frame(width: rail ? 76 : 96, height: rail ? 62 : 54)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(night ? Look.nightLift : Look.skySoft)
                            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(night ? Look.gold : Color(hex: 0x8CCBFF), lineWidth: 2)
                        }
                    }
                    .frame(maxWidth: rail ? nil : .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityLabel(look.text)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, rail ? 8 : 14)
        .padding(.top, rail ? 14 : 10)
        .padding(.bottom, 2)
        .frame(maxHeight: rail ? .infinity : nil, alignment: .top)
        .background((night ? Look.night : Look.white).ignoresSafeArea(edges: rail ? [.leading, .top, .bottom] : .bottom))
        .overlay(alignment: rail ? .trailing : .top) {
            Rectangle().fill(night ? Look.nightLine : Look.line)
                .frame(width: rail ? 2 : nil, height: rail ? nil : 2)
                .ignoresSafeArea(edges: rail ? [.top, .bottom] : [])
        }
    }
}

/// Le bandeau qui annonce ce qui arrive d'un autre appareil de la famille.
struct NewsBanner: View {
    @Environment(FamilyStore.self) private var store
    var news: FamilyNews
    var close: () -> Void

    var body: some View {
        let look = news.look(store)
        Button(action: close) {
            HStack(spacing: 12) {
                Image(systemName: look.icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Look.ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Look.gold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(look.title).font(Look.font(17, .heavy)).foregroundStyle(Look.ink)
                    Text(look.detail).font(Look.font(14, .medium)).foregroundStyle(Look.ash)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.white))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.gold, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.goldDeep).offset(y: 4))
        }
        .buttonStyle(Press())
    }
}

@main
struct AyahDuoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() { Launch.start() }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(Launch.store)
                .environment(Launch.nav)
                .environment(Launch.duo)
                .environment(Launch.shop)
                .environment(Launch.sound)
                .environment(Launch.recorder)
                .environment(Launch.recitations)
        }
    }
}

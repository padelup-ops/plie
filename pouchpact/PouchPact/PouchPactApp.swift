import CloudKit
import CoreMotion
import SwiftUI
import UIKit

// L'appli : un porte-monnaie qui se remplit avec l'argent des sachets qu'on ne prend plus.
// Le suivi reste sur l'appareil, aucun compte ; seul le duo, si on s'en sert, passe par iCloud entre les deux
// partenaires. Outil d'auto-suivi, pas un avis médical.

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { .portrait }

    /// La scène a son délégué : c'est lui que l'iPhone prévient quand un lien d'invitation au duo est ouvert.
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

    /// iCloud réveille l'appli (notification silencieuse) : le partenaire vient d'écrire sa fiche.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in
            await Launch.duo.refresh()
            completionHandler(.newData)
        }
    }
}

/// Le lien d'invitation d'un duo, ouvert depuis Messages : au lancement ou pendant que l'appli tourne.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        Launch.sceneSeen = true
        if let metadata = connectionOptions.cloudKitShareMetadata { Launch.duo.arrive(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Launch.duo.arrive(cloudKitShareMetadata)
    }
}

enum Launch {
    static let store = PactStore()
    static let stage = Stage()

    /// Capture demandée au lancement (`-shot nom`) : l'exemple chargé, rien n'est enregistré.
    /// Seulement dans la version de mise au point (celle du simulateur, pour les captures) : la version envoyée à
    /// Apple et aux utilisateurs ne peut jamais afficher de données d'exemple.
    static let shot: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }()
    /// Le duo : iCloud sur un iPhone, un partenaire d'exemple pour les captures.
    static let duo = DuoEngine(store: store, demo: shot != nil)
    private static var demo: DemoDuo? { duo.cloud as? DemoDuo }
    /// L'abonnement : l'App Store sur un iPhone, des formules d'exemple pour les captures.
    static let shop = Shop(store: store, demo: shot != nil)
    /// Le délégué de scène a bien été branché par le système (dit dans la sonde des captures).
    static var sceneSeen = false
    static var sheet: Sheet?
    static var sos = false
    static var sosDone = false
    static var step = 0

    static func start() {
        if let shot {
            store.persists = false
            Feel.silent = true
            stage.slowest = 1
            pose(shot)
            later(shot.contains("@") ? 4.5 : 6) { probe(shot) }
        } else {
            store.load()
        }
        Feel.sounds = UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true
        Feel.prepare()
    }

    private static func later(_ s: Double, _ action: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: action) }

    /// Ce que le simulateur a dessiné, pour savoir ce que valent les captures.
    private static func probe(_ shot: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sonde.txt")
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let duoLine = "duo \(store.state.duo.map { $0.partner == nil ? "en attente" : "lié" } ?? "non"), nouvelle \(duo.news.map { "\($0)" } ?? "aucune"), scène \(sceneSeen ? "branchée" : "absente")"
        try? (before + "\(shot) : \(stage.state) ; \(duoLine)\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Un geste, puis la scène figée tant de centièmes de seconde après.
    private static func freeze(_ hundredths: Double, _ action: @escaping () -> Void) {
        later(2) { stage.budget = hundredths / 100; action() }
    }

    /// Les écrans des captures. `billet@70` : l'image figée 0,70 s après l'arrivée du billet.
    private static func pose(_ name: String) {
        let parts = name.split(separator: "@").map(String.init)
        let shot = parts[0], at = parts.count > 1 ? Double(parts[1]) ?? 60 : 60
        let now = Date()
        switch shot {
        case "bienvenue": store.replace(PactState())
        case "onb-sachets": step = 1
        case "onb-prix": step = 2
        case "onb-objectif": step = 3
        case "onb-mode": step = 4
        case "vide": store.replace(Demo.state(now, days: 0.0004))
        case "plan": store.replace(Demo.state(now, taper: true))
        case "plein": store.replace(Demo.state(now, days: 150))
        // Un billet de 20 $ glisse par la fermeture éclair, suivi de sa monnaie.
        case "billet":
            store.replace(Demo.state(now))
            freeze(at) {
                Clock.shift += 20.25 / store.state.dailySpend * 86_400
                stage.show(store.state.purse(Clock.now), full: store.state.billsToGoal + 2, animated: true)
            }
        // L'écart honnête : un sachet déclaré, ses pièces ressortent.
        case "ecart":
            store.replace(Demo.state(now))
            freeze(at) { store.log(1) }
        case "annuler":
            store.replace(Demo.state(now))
            later(1.5) { store.log(1) }
        case "menu":
            store.replace(Demo.state(now, taper: true))
            later(1.5) { withAnimation { stage.menu = true } }
        case "sos": store.replace(Demo.state(now)); sos = true
        case "sos-fin": store.replace(Demo.state(now)); sos = true; sosDone = true
        case "pacte": store.replace(Demo.state(now)); sheet = .pact
        // Sans l'abonnement : les portes de PouchPact Premium se voient.
        case "pacte-gratuit": store.replace(Demo.state(now, taper: true, plus: false)); sheet = .pact
        case "duo-gratuit": store.replace(Demo.state(now, plus: false)); sheet = .duo
        case "plus": store.replace(Demo.state(now, plus: false)); shop.pose(active: false); sheet = .plus
        case "plus-actif": store.replace(Demo.state(now)); shop.pose(active: true); sheet = .plus
        case "confidentialite": store.replace(Demo.state(now)); sheet = .privacy
        case "pacte-plan": store.replace(Demo.state(now, taper: true)); sheet = .pact
        case "objectif": store.replace(Demo.state(now)); sheet = .goal
        case "duo": store.replace(Demo.state(now)); sheet = .duo
        case "duo-invite": store.replace(Demo.state(now, duo: .waiting)); sheet = .duo
        case "duo-lie":
            store.replace(Demo.state(now, duo: .linked))
            demo?.partner = Demo.partner(now)
            sheet = .duo
        // Le partenaire envoie un encouragement : le bandeau arrive sur l'accueil.
        case "duo-nudge":
            store.replace(Demo.state(now, duo: .linked))
            demo?.partner = Demo.partner(now)
            later(2.5) {
                var card = Demo.partner(now)
                card.nudges += 1
                card.lastNudge = Date()
                demo?.partner = card
                Task { @MainActor in await duo.refresh() }
            }
        case "plus": store.replace(Demo.state(now)); sheet = .plus
        case "widgets": store.replace(Demo.state(now)); sheet = .widgets
        case "reglages": store.replace(Demo.state(now)); sheet = .settings
        default: store.replace(Demo.state(now))
        }
    }
}

/// Un pacte d'exemple, pour les captures : douze jours, quelques écarts, un objectif à 400 $.
enum Demo {
    enum Duo { case waiting, linked }
    static let invite = DuoInvite.prefix + "0c9K7m2QXr4TX9BdPz3A#PouchPact_duo"

    /// Le partenaire d'exemple : neuf jours de pacte, un écart il y a quatre jours, une envie surmontée à l'instant.
    static func partner(_ now: Date) -> DuoCard {
        var c = DuoCard()
        c.id = "demo-partner"
        c.name = "Alex"
        c.start = now.addingTimeInterval(-9.3 * 86_400)
        c.freeSince = now.addingTimeInterval(-4.6 * 86_400)
        c.perDay = 2.64
        c.saved = 2.64 * 9.3 - 3 * 0.33
        c.goalName = "New sneakers"
        c.goalAmount = 150
        c.used = 3
        c.cravings = 6
        c.lastCraving = now.addingTimeInterval(-14 * 60)
        c.lastSlip = c.freeSince
        c.nudges = 2
        c.lastNudge = now.addingTimeInterval(-3 * 3600)
        c.at = now.addingTimeInterval(-20)
        return c
    }

    static func state(_ now: Date, days: Double = 12.42, taper: Bool = false, duo: Duo? = nil, plus: Bool = true) -> PactState {
        var s = PactState()
        s.plus = plus
        s.pouchesPerDay = 8
        s.canPrice = 5.5
        s.pouchesPerCan = 15
        s.goalName = "Weekend trip"
        s.goalAmount = 400
        s.mode = taper ? .taper : .coldTurkey
        s.weekly = [6, 4, 2, 1]
        let start = now.addingTimeInterval(-days * 86_400)
        s.begin(start)
        if days > 3 {
            if taper {
                // Le plan suivi jour après jour, avec un jour au-dessus.
                for d in 0..<Int(days) {
                    let day = start.addingTimeInterval(Double(d) * 86_400 + 3600)
                    let n = d == 4 ? s.limit(on: day) + 2 : max(0, s.limit(on: day) - (d % 3 == 0 ? 1 : 0))
                    if n > 0 { s.log(n, day) }
                }
                s.log(2, now.addingTimeInterval(-5 * 3600))
            } else {
                s.log(1, start.addingTimeInterval(2.3 * 86_400))
                s.log(2, start.addingTimeInterval(5.6 * 86_400))
                s.log(1, now.addingTimeInterval(-3.18 * 86_400))
            }
            for k in 0..<9 { s.beatCraving(start.addingTimeInterval(Double(k) * 1.1 * 86_400)) }
        }
        if let duo {
            s.name = "Sam"
            var link = DuoLink(role: .host, seat: DuoSeat(zone: "demo", owner: "demo"), invite: invite,
                               since: now.addingTimeInterval(duo == .linked ? -6.2 * 86_400 : -900), me: "demo-me")
            if duo == .linked {
                let other = partner(now)
                link.partner = other
                link.nudgesSeen = other.nudges
                link.nudgesSent = 4
                link.lastNudgeSent = now.addingTimeInterval(-26 * 3600)
            }
            s.duo = link
        }
        return s
    }
}

struct RootView: View {
    @Environment(PactStore.self) private var store
    @Environment(Stage.self) private var stage
    @Environment(DuoEngine.self) private var duo
    @Environment(Shop.self) private var shop
    @Environment(\.scenePhase) private var phase
    @State private var sheet: Sheet? = Launch.sheet
    @State private var sos = Launch.sos
    @State private var tilt = Tilt()

    var body: some View {
        Group {
            if store.state.onboarded {
                GeometryReader { outer in
                    GeometryReader { full in
                        HomeView(sheet: $sheet, sos: $sos, size: full.size, insets: outer.safeAreaInsets)
                    }
                    .ignoresSafeArea()
                }
                .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .background(Look.paper.ignoresSafeArea())
        .animation(.smooth(duration: 0.45), value: store.state.onboarded)
        .sheet(item: $sheet, onDismiss: { stage.wake() }) { Sheets(sheet: $0) }
        .fullScreenCover(isPresented: $sos, onDismiss: { stage.wake() }) { SOSView().environment(\.colorScheme, .light) }
        // Ce qui arrive du partenaire (un encouragement, un écart) s'annonce en haut de l'écran.
        .overlay(alignment: .top) {
            if let news = duo.news, store.state.onboarded {
                NewsBanner(news: news) {
                    duo.news = nil
                    sheet = .duo
                }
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
                stage.wake()
                duo.wake()
                // L'abonnement a pu changer ailleurs (autre appareil, réglages de l'iPhone).
                Task { await shop.start() }
                if Launch.shot == nil { tilt.start { stage.lean($0) } }
            } else {
                tilt.stop()
                duo.rest()
            }
        }
        // Mon pacte change : ma fiche part chez mon partenaire.
        .onChange(of: store.state) { _, _ in duo.changed() }
        // Un lien d'invitation vient d'être ouvert : l'écran du duo se montre.
        .onChange(of: duo.arrivals, initial: true) { _, count in
            if count > 0, store.state.onboarded {
                sos = false
                sheet = .duo
            }
        }
        // Tout effacé : les volets ouverts se ferment, l'accueil revient. Installation finie : le lien qui attendait s'ouvre.
        .onChange(of: store.state.onboarded) { _, on in
            if on { duo.resume() } else { sheet = nil; sos = false }
        }
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: "en_US"))
    }
}

/// L'inclinaison du téléphone : les pièces glissent du côté où l'on penche.
final class Tilt {
    private let motion = CMMotionManager()
    func start(_ send: @escaping (Double) -> Void) {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive, !UIAccessibility.isReduceMotionEnabled else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 12
        motion.startDeviceMotionUpdates(to: .main) { data, _ in if let g = data?.gravity { send(g.x) } }
    }
    func stop() { if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() } }
}

@main
struct PouchPactApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() { Launch.start() }
    var body: some Scene {
        WindowGroup {
            RootView().environment(Launch.store).environment(Launch.stage).environment(Launch.duo).environment(Launch.shop)
        }
    }
}

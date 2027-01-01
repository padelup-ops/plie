import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Un iPhone classique reste droit. L'iPhone Duo suit l'appareil : ses deux écrans sont presque carrés.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard let size = window?.bounds.size, size.width > 0 else { return .allButUpsideDown }
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return short >= 430 && long / short < 1.75 ? .all : .portrait
    }
}

@main
struct TacotApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var garage = Garage.shared
    @State private var pass = PassStore.shared
    @State private var desk = Desk.shared
    @State private var intro = Launch.screen != nil ? Launch.intro != nil : !UserDefaults.standard.bool(forKey: "introSeen")

    var body: some Scene {
        WindowGroup {
            ZStack {
                if intro {
                    IntroView {
                        UserDefaults.standard.set(true, forKey: "introSeen")
                        withAnimation(.easeInOut(duration: 0.35)) { intro = false }
                    }
                    .transition(.opacity)
                } else {
                    HomeView(replay: { withAnimation(.easeInOut(duration: 0.35)) { intro = true } }).transition(.opacity)
                }
            }
            .environment(garage)
            .environment(pass)
            .environment(desk)
            .tint(Theme.blue)
            .onAppear { Launch.note("premier écran") }
            .task { pass.start() }
            .onOpenURL { if $0.isFileURL { desk.incoming.append($0) } }
            .onChange(of: phase) { _, now in if now == .active { garage.load() } }
        }
    }
}

/// `-shot <écran>` ouvre un écran précis avec les annonces d'exemple, pour les captures. Sans effet pour l'utilisateur.
enum Launch {
    static let screen: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }()

    /// Le temps passé depuis le lancement, noté pendant les captures seulement.
    static func note(_ step: String) {
        #if DEBUG
        guard screen != nil else { return }
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return }
        let start = info.kp_proc.p_un.__p_starttime
        let spent = Date().timeIntervalSince1970 - Double(start.tv_sec) - Double(start.tv_usec) / 1_000_000
        let file = URL.documentsDirectory.appendingPathComponent("depart.txt")
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (old + "\(screen ?? "") \(step) : \(Int(spent * 1000)) ms\n").write(to: file, atomically: true, encoding: .utf8)
        #endif
    }

    /// La langue de l'appli et le pays où l'on cherche, posés avant de lire la première annonce.
    static func settle() {
        // La première langue de l'iPhone que Tacot parle ; sinon, l'anglais.
        Lang.app = Locale.preferredLanguages.lazy.compactMap { Lang(rawValue: String($0.prefix(2)).lowercased()) }.first ?? .en
        Land.home = UserDefaults.standard.string(forKey: "land").flatMap(Land.init) ?? Land.guess(region: Locale.current.region?.identifier, lang: Lang.app)
    }

    /// `intro-2-230` : l'arrêt 2, figé à 2,30 secondes. `intro-film` : la présentation se déroule toute seule.
    static let intro: (page: Int, at: Double?, film: Bool)? = {
        guard let parts = screen?.split(separator: "-"), parts.first == "intro" else { return nil }
        guard parts.count == 3, let page = Int(parts[1]), let at = Double(parts[2]) else { return (0, nil, true) }
        return (min(max(page, 0), 3), at / 100, false)
    }()
}

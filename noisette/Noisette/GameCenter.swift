import GameKit
import SwiftUI

// MARK: - Les classements (Game Center)
//
// Les temps du contre-la-montre partent dans les classements Game Center d'Apple : pas de serveur à nous,
// le pseudo Game Center du joueur, et Apple gère la vie privée. La connexion est discrète : on ne montre
// jamais d'écran de connexion au lancement, seulement quand le joueur touche « Classement ».

/// Un contre-la-montre : des poêles enchaînées sur un seul chrono, au beurre, avec son classement mondial.
struct Course: Identifiable {
    let id: String
    let fr: String
    let en: String
    let levels: [Level]
    /// Jouable sans le Pass.
    let free: Bool

    var name: String { Lang.text(fr, en) }
    /// L'identifiant du classement dans Game Center (créé par tools/gamecenter.py).
    var board: String { "butterpanic." + id }
}

enum Courses {
    static let all: [Course] = [
        Course(id: "sprint", fr: "Le coup de feu", en: "The rush", levels: Array(Levels.all.prefix(Levels.freeCount)), free: true),
        Course(id: "marathon", fr: "Le grand service", en: "The full service", levels: Levels.all, free: false),
    ]

    static func named(_ id: String?) -> Course? { all.first { $0.id == id } }
}

@Observable
final class GameCenter {
    static let shared = GameCenter()

    private(set) var signedIn = false
    /// L'écran de connexion d'Apple, gardé pour le moment où le joueur touche « Classement ».
    @ObservationIgnored private var loginController: UIViewController?

    func start() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.loginController = controller
                self.signedIn = GKLocalPlayer.local.isAuthenticated
                // Le petit bouton flottant de Game Center : jamais.
                GKAccessPoint.shared.isActive = false
            }
        }
    }

    /// Un temps, en secondes : envoyé au centième (Game Center garde le meilleur, c'est-à-dire le plus petit).
    func submit(_ seconds: Double, to board: String) {
        guard signedIn, seconds > 0 else { return }
        let hundredths = Int((seconds * 100).rounded())
        Task {
            try? await GKLeaderboard.submitScore(hundredths, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board])
        }
    }

    /// Un score en points (les crêpes sautées) : Game Center garde le plus grand.
    func submit(points: Int, to board: String) {
        guard signedIn, points > 0 else { return }
        Task {
            try? await GKLeaderboard.submitScore(points, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board])
        }
    }

    /// Le rang mondial du joueur sur un classement, s'il y figure.
    func rank(_ board: String) async -> Int? {
        guard signedIn, let boards = try? await GKLeaderboard.loadLeaderboards(IDs: [board]), let found = boards.first else { return nil }
        if let entry = try? await found.loadEntries(for: [GKLocalPlayer.local], timeScope: .allTime).0, entry.rank > 0 {
            return entry.rank
        }
        return nil
    }

    /// Ouvre un classement (ou l'écran de connexion d'Apple si le joueur n'est pas connecté).
    /// Renvoie faux quand il n'y a rien à montrer : Game Center est coupé dans Réglages.
    @discardableResult
    func show(_ board: String) -> Bool {
        if signedIn {
            let screen = GKGameCenterViewController(leaderboardID: board, playerScope: .global, timeScope: .allTime)
            screen.gameCenterDelegate = Dismisser.shared
            present(screen)
            return true
        }
        if let login = loginController {
            present(login)
            return true
        }
        return false
    }

    private func present(_ screen: UIViewController) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              var top = scene.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene.windows.first?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        top.present(screen, animated: true)
    }

    private final class Dismisser: NSObject, GKGameCenterControllerDelegate {
        static let shared = Dismisser()
        func gameCenterViewControllerDidFinish(_ controller: GKGameCenterViewController) {
            controller.dismiss(animated: true)
        }
    }
}

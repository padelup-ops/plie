import GameKit
import UIKit

/// Le jeu à deux, par Game Center : trouver un adversaire, inviter un ami, porter les messages de la partie,
/// tenir le classement et ajouter des amis.
///
/// Pas de serveur à nous : Game Center met les deux joueurs en relation et transporte leurs messages. Les règles sont
/// dans la page du jeu ; ici on ne fait que passer ses messages à l'autre joueur, tels quels. La connexion est discrète :
/// l'écran de connexion d'Apple n'est montré que lorsque le joueur touche « En ligne », « Classé » ou « Classement ».
///
/// Depuis la page (messages « online ») : `find` (avec `mode` : « casual » ou « ranked »), `invite`, `cancel`, `send`
/// (avec `text`), `leave`, `score` (avec `rating`), `board`, `addFriend`.
/// Vers la page (`onEvent`, donné à `FoldNavy.online(…)`) : `player` (le pseudo et le classement du joueur), `matched`
/// (un adversaire, avec son pseudo), `data` (un message de lui), `left` (il est parti), `stopped` (la recherche s'arrête :
/// « cancelled », « failed », « signin », « offline »), `back` (l'app revient au premier plan, avec la durée de l'absence).
final class Online: NSObject, GKMatchDelegate, GKMatchmakerViewControllerDelegate, GKLocalPlayerListener, GKGameCenterControllerDelegate {
    /// Le classement des parties classées (créé par tools/gamecenter.py) : le dernier score envoyé est le classement du joueur.
    static let board = "foldnavy.rating"
    /// Deux apps ne se rencontrent que si elles parlent la même version des messages (`NET_V` dans la page).
    private static let version = 1

    var onEvent: (([String: Any]) -> Void)?

    private var match: GKMatch?
    /// Les deux joueurs sont reliés, et la page le sait.
    private var announced = false
    /// Une recherche d'adversaire est en cours ; son numéro, pour ne pas écouter la réponse d'une recherche abandonnée.
    private var seeking = false
    private var search = 0
    /// Les messages arrivés avant que la page ne sache qu'un adversaire est là.
    private var early: [String] = []
    /// L'écran de connexion d'Apple, gardé pour le moment où le joueur veut jouer en ligne.
    private var login: UIViewController?
    private var started = false
    private var registered = false
    /// Depuis quand l'app est à l'arrière-plan, et ce qui est arrivé pendant ce temps.
    private var awaySince: Date?
    private var held: [[String: Any]] = []

    private var signedIn: Bool { GKLocalPlayer.local.isAuthenticated }

    // MARK: La connexion

    func start() {
        guard !started else { tellPlayer(); return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.login = controller
                // Le petit bouton flottant de Game Center : jamais.
                GKAccessPoint.shared.isActive = false
                guard self.signedIn else { return }
                if !self.registered {
                    self.registered = true
                    // Pour recevoir les invitations des amis.
                    GKLocalPlayer.local.register(self)
                }
                self.tellPlayer()
            }
        }
    }

    /// Dit à la page qui joue : son pseudo tout de suite, son classement dès que Game Center le donne.
    private func tellPlayer() {
        guard signedIn else { return }
        emit(["type": "player", "name": GKLocalPlayer.local.displayName])
        Task { [weak self] in
            guard let found = try? await GKLeaderboard.loadLeaderboards(IDs: [Online.board]).first,
                  let entry = try? await found.loadEntries(for: [GKLocalPlayer.local], timeScope: .allTime).0 else { return }
            let name = GKLocalPlayer.local.displayName, rating = entry.score
            DispatchQueue.main.async { self?.emit(["type": "player", "name": name, "rating": rating]) }
        }
    }

    /// Vrai si le joueur est connecté. Sinon montre l'écran de connexion d'Apple s'il y en a un, et dit à la page pourquoi rien ne se passe.
    private func ready() -> Bool {
        if signedIn { return true }
        if let login { present(login) }
        emit(["type": "stopped", "reason": "signin"])
        return false
    }

    // MARK: Ce que demande la page

    func handle(_ action: String, _ body: [String: Any]) {
        switch action {
        case "find": find(ranked: (body["mode"] as? String) == "ranked")
        case "invite": invite()
        case "cancel": cancel()
        case "send": if let text = body["text"] as? String { send(text) }
        case "leave": leave()
        case "score": if let rating = body["rating"] as? NSNumber { submit(rating.intValue) }
        case "board": showBoard()
        case "addFriend": addFriend()
        default: break
        }
    }

    /// Une partie à deux ; les parties classées et les parties amicales ne se mélangent pas.
    private func request(ranked: Bool) -> GKMatchRequest {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.playerGroup = Online.version * 10 + (ranked ? 2 : 1)
        return request
    }

    private func find(ranked: Bool) {
        guard ready() else { return }
        leave()
        seeking = true
        search += 1
        let asked = search
        GKMatchmaker.shared().findMatch(for: request(ranked: ranked)) { [weak self] found, error in
            DispatchQueue.main.async {
                guard let self, self.seeking, self.search == asked else {
                    // La recherche a été annulée entre-temps : la partie trouvée est rendue.
                    found?.disconnect()
                    return
                }
                if let found {
                    self.adopt(found)
                } else {
                    self.seeking = false
                    self.emit(["type": "stopped", "reason": Online.reason(error)])
                }
            }
        }
    }

    /// La feuille d'Apple pour inviter un ami à une partie amicale.
    private func invite() {
        guard ready() else { return }
        leave()
        let wanted = request(ranked: false)
        wanted.inviteMessage = Lang.french ? "Une bataille navale sur FoldNavy ?" : "A sea battle on FoldNavy?"
        guard let screen = GKMatchmakerViewController(matchRequest: wanted) else {
            emit(["type": "stopped", "reason": "failed"])
            return
        }
        screen.matchmakerDelegate = self
        screen.matchmakingMode = .inviteOnly
        seeking = true
        search += 1
        present(screen)
    }

    private func cancel() {
        guard seeking else { return }
        seeking = false
        search += 1
        GKMatchmaker.shared().cancel()
        if !announced { drop() }
    }

    private func send(_ text: String) {
        guard let match, announced else { return }
        try? match.sendData(toAllPlayers: Data(text.utf8), with: .reliable)
    }

    private func leave() {
        if seeking { cancel() }
        drop()
    }

    private func drop() {
        match?.delegate = nil
        match?.disconnect()
        match = nil
        announced = false
        early.removeAll()
    }

    private func submit(_ rating: Int) {
        guard signedIn, rating > 0 else { return }
        Task {
            try? await GKLeaderboard.submitScore(rating, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [Online.board])
        }
    }

    private func showBoard() {
        guard ready() else { return }
        let screen = GKGameCenterViewController(leaderboardID: Online.board, playerScope: .global, timeScope: .allTime)
        screen.gameCenterDelegate = self
        present(screen)
    }

    /// La feuille d'Apple pour demander un joueur en ami.
    private func addFriend() {
        guard ready(), let top = Online.top() else { return }
        try? GKLocalPlayer.local.presentFriendRequestCreator(from: top)
    }

    // MARK: L'app quitte le premier plan

    /// Pendant que l'app est à l'arrière-plan, la page ne tourne plus : ce qui arrive est gardé, et rendu au retour
    /// après lui avoir dit combien de temps elle est restée absente (trop longtemps, la partie est perdue).
    func setAway(_ away: Bool) {
        if away {
            if awaySince == nil { awaySince = Date() }
            return
        }
        guard let since = awaySince else { return }
        awaySince = nil
        if match != nil || !held.isEmpty {
            onEvent?(["type": "back", "away": Date().timeIntervalSince(since)])
        }
        let waiting = held
        held.removeAll()
        waiting.forEach { onEvent?($0) }
    }

    private func emit(_ event: [String: Any]) {
        if awaySince != nil { held.append(event) } else { onEvent?(event) }
    }

    // MARK: La partie

    private func adopt(_ found: GKMatch) {
        drop()
        match = found
        found.delegate = self
        announceIfFull()
    }

    /// Prévient la page dès que les deux joueurs sont reliés.
    private func announceIfFull() {
        guard let match, !announced, match.expectedPlayerCount == 0, let other = match.players.first else { return }
        announced = true
        seeking = false
        GKMatchmaker.shared().finishMatchmaking(for: match)
        emit(["type": "matched", "name": other.displayName])
        let waiting = early
        early.removeAll()
        waiting.forEach { emit(["type": "data", "text": $0]) }
    }

    func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        DispatchQueue.main.async {
            guard match === self.match else { return }
            if self.announced {
                self.emit(["type": "data", "text": text])
            } else {
                self.early.append(text)
                self.announceIfFull()
            }
        }
    }

    func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        DispatchQueue.main.async {
            guard match === self.match else { return }
            if state == .connected {
                self.announceIfFull()
            } else if state == .disconnected {
                self.lost()
            }
        }
    }

    func match(_ match: GKMatch, didFailWithError error: Error?) {
        DispatchQueue.main.async {
            guard match === self.match else { return }
            self.lost()
        }
    }

    /// L'autre joueur n'est plus là.
    private func lost() {
        let known = announced
        drop()
        if known {
            emit(["type": "left"])
        } else if seeking {
            seeking = false
            emit(["type": "stopped", "reason": "failed"])
        }
    }

    // MARK: Les invitations

    /// Le joueur a accepté l'invitation d'un ami (dans l'app ou depuis une notification). Une partie en cours
    /// continue tant que celle de l'ami n'est pas rejointe ; une recherche d'adversaire, elle, s'arrête.
    func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        DispatchQueue.main.async {
            guard let screen = GKMatchmakerViewController(invite: invite) else { return }
            screen.matchmakerDelegate = self
            if self.seeking {
                self.cancel()
                self.emit(["type": "stopped", "reason": "cancelled"])
            }
            self.present(screen)
        }
    }

    func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        viewController.dismiss(animated: true)
        let asked = seeking
        seeking = false
        if asked { emit(["type": "stopped", "reason": "cancelled"]) }
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        let asked = seeking
        seeking = false
        if asked { emit(["type": "stopped", "reason": Online.reason(error)]) }
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        viewController.dismiss(animated: true)
        adopt(match)
    }

    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true)
    }

    // MARK: Les écrans d'Apple

    private static func reason(_ error: Error?) -> String {
        guard let code = (error as? GKError)?.code else { return "failed" }
        switch code {
        case .cancelled: return "cancelled"
        case .notAuthenticated: return "signin"
        case .communicationsFailure, .connectionTimeout: return "offline"
        default: return "failed"
        }
    }

    private static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene?.windows.first?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    private func present(_ screen: UIViewController) {
        Online.top()?.present(screen, animated: true)
    }
}

/// La langue du joueur, pour les rares phrases que l'app écrit elle-même (la page du jeu a les siennes).
enum Lang {
    static var french: Bool { (Locale.preferredLanguages.first ?? "en").hasPrefix("fr") }
}

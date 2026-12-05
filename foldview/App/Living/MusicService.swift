import Foundation
import MediaPlayer
import UIKit

/// Le morceau en cours dans l'app Musique : son titre, son artiste, sa pochette, et s'il joue ou non.
/// Lecture seule ; rien ne sort de l'appareil. Tout se passe sur le fil principal.
///
/// On ne voit que ce que joue le lecteur de musique du système. Sans autorisation ou sans morceau : rien.
final class MusicService {
    struct Track {
        var title: String
        var artist: String
        var artwork: UIImage?
        var isPlaying: Bool
    }

    enum Permission {
        /// Pas encore demandée.
        case unknown
        case granted
        /// Refusée : il faut passer par Réglages.
        case denied
    }

    /// Appelé quand le morceau, son état ou l'autorisation change.
    var onChange: (() -> Void)?
    private(set) var track: Track?
    private(set) var permission: Permission = .unknown

    /// L'accès à la musique n'a encore jamais été demandé.
    static var notAsked: Bool { MPMediaLibrary.authorizationStatus() == .notDetermined }

    private var player: MPMusicPlayerController?
    private var observers: [NSObjectProtocol] = []
    private var running = false
    /// La demande d'accès est affichée : on attend la réponse.
    private var pending = false
    /// De quel morceau vient la pochette gardée.
    private var artworkKey: String = ""
    private var artwork: UIImage?

    /// Met le service en marche. `asking` : on peut demander l'accès (l'utilisateur vient d'allumer l'interrupteur) ;
    /// sinon on se contente de ce qui est déjà accordé.
    func start(asking: Bool = true) {
        running = true
        let status: MPMediaLibraryAuthorizationStatus = MPMediaLibrary.authorizationStatus()
        if status == .authorized {
            begin()
        } else if status == .notDetermined {
            guard asking, !pending else { return }
            pending = true
            MPMediaLibrary.requestAuthorization { [weak self] answer in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pending = false
                    guard self.running else { return }
                    if answer == .authorized {
                        self.begin()
                    } else {
                        self.set(.denied)
                    }
                }
            }
        } else {
            set(.denied)
        }
    }

    func stop() {
        guard running else { return }
        running = false
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        player?.endGeneratingPlaybackNotifications()
        player = nil
    }

    private func set(_ new: Permission) {
        guard new != permission else { return }
        permission = new
        onChange?()
    }

    private func begin() {
        set(.granted)
        if player == nil {
            let system: MPMusicPlayerController = MPMusicPlayerController.systemMusicPlayer
            player = system
            system.beginGeneratingPlaybackNotifications()
            let center = NotificationCenter.default
            let item = center.addObserver(forName: .MPMusicPlayerControllerNowPlayingItemDidChange, object: system, queue: .main) { [weak self] _ in
                self?.read()
            }
            let state = center.addObserver(forName: .MPMusicPlayerControllerPlaybackStateDidChange, object: system, queue: .main) { [weak self] _ in
                self?.read()
            }
            observers = [item, state]
        }
        read()
    }

    /// Relit le lecteur. Appelé à chaque changement, et de temps en temps au cas où un changement aurait été manqué
    /// (une pochette arrivée après coup, par exemple).
    func read() {
        guard running, let player else { return }
        var new: Track?
        if let item = player.nowPlayingItem {
            let title: String = item.title ?? ""
            let artist: String = item.artist ?? ""
            if !title.isEmpty || !artist.isEmpty {
                let key: String = title + "\n" + artist + "\n" + String(item.persistentID)
                if key != artworkKey || artwork == nil {
                    artworkKey = key
                    artwork = item.artwork?.image(at: CGSize(width: 512, height: 512))
                }
                new = Track(title: title, artist: artist, artwork: artwork, isPlaying: player.playbackState == .playing)
            }
        }
        if new == nil {
            artworkKey = ""
            artwork = nil
        }
        guard MusicService.differ(new, track) else { return }
        track = new
        onChange?()
    }

    private static func differ(_ a: Track?, _ b: Track?) -> Bool {
        guard let a, let b else { return (a == nil) != (b == nil) }
        return a.title != b.title || a.artist != b.artist || a.isPlaying != b.isPlaying || a.artwork !== b.artwork
    }
}

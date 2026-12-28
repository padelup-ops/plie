import Foundation
import WatchConnectivity

/// Envoie à l'Apple Watch jumelée ce qu'elle affiche (lib/watch_data.dart). Directement d'un appareil à l'autre :
/// rien ne passe par un serveur. Sans montre, ou sans l'app de la montre, rien ne part.
final class WatchLink: NSObject, WCSessionDelegate {
  static let shared = WatchLink()

  /// La dernière fiche, gardée pour répondre à la montre même quand l'app n'a pas été ouverte.
  private static let key = "subflip.watch"
  private var sent: String?

  /// À l'ouverture de l'app, et quand la montre la réveille.
  func start() {
    guard WCSession.isSupported() else { return }
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  func send(_ text: String) {
    UserDefaults.standard.set(text, forKey: WatchLink.key)
    push()
  }

  private func push() {
    DispatchQueue.main.async {
      guard WCSession.isSupported(), let text = UserDefaults.standard.string(forKey: WatchLink.key), text != self.sent
      else { return }
      let session = WCSession.default
      guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
      do {
        // Chaque envoi remplace le précédent : la montre n'a jamais que la fiche la plus récente.
        try session.updateApplicationContext(["s": text])
        self.sent = text
      } catch {
        // Il repartira au prochain changement, ou quand la montre le demandera.
      }
    }
  }

  // MARK: - WCSessionDelegate

  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    push()
  }

  func sessionWatchStateDidChange(_ session: WCSession) {
    // L'app vient peut-être d'être installée sur la montre.
    DispatchQueue.main.async {
      if !session.isWatchAppInstalled { self.sent = nil }
      self.push()
    }
  }

  func session(
    _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
  ) {
    let text = UserDefaults.standard.string(forKey: WatchLink.key)
    replyHandler(text.map { ["s": $0] } ?? [:])
  }

  func sessionDidBecomeInactive(_ session: WCSession) {}

  func sessionDidDeactivate(_ session: WCSession) {
    // Changement de montre : on reprend avec la nouvelle.
    DispatchQueue.main.async { self.sent = nil }
    session.activate()
  }
}

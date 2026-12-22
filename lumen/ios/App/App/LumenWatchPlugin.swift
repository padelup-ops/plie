import Foundation
import WatchConnectivity
import Capacitor

// Apple Watch : le radar du jeu au poignet.
// Côté page : window.Capacitor.nativePromise('LumenWatch', 'status' | 'update' | 'event' | 'idle') et l'évènement « state ».
// L'iPhone parle, la montre affiche : rien ne revient de la montre. Les messages ne partent que si l'app est
// ouverte au poignet (isReachable) : un radar vieux de dix secondes ne sert à rien, on ne met donc rien en file.
// Aucune méthode ne rejette : sans montre, la réponse dit simplement que rien n'est parti.
@objc(LumenWatchPlugin)
public class LumenWatchPlugin: CAPPlugin, CAPBridgedPlugin, WCSessionDelegate {
    public let identifier = "LumenWatchPlugin"
    public let jsName = "LumenWatch"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "update", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "event", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "idle", returnType: CAPPluginReturnPromise)
    ]

    private var session: WCSession?

    override public func load() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        s.delegate = self
        s.activate()
        session = s
    }

    private func ready() -> WCSession? {
        guard let s = session, s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return nil }
        return s
    }

    private func state() -> [String: Any] {
        guard let s = session, s.activationState == .activated else {
            return ["supported": session != nil, "paired": false, "installed": false, "reachable": false]
        }
        return ["supported": true, "paired": s.isPaired, "installed": s.isWatchAppInstalled, "reachable": s.isReachable]
    }

    private func announce() {
        notifyListeners("state", data: state())
    }

    // MARK: - Méthodes appelées par la page

    @objc func status(_ call: CAPPluginCall) {
        call.resolve(state())
    }

    // Le radar : un texte JSON que la montre décode (voir public/js/watch.js, fonction packet).
    @objc func update(_ call: CAPPluginCall) {
        guard let s = ready(), s.isReachable, let p = call.getString("p") else {
            call.resolve(["sent": false])
            return
        }
        s.sendMessage(["p": p], replyHandler: nil, errorHandler: nil)
        call.resolve(["sent": true])
    }

    // Un coup au poignet : hit, down, kill, wave, end.
    @objc func event(_ call: CAPPluginCall) {
        guard let s = ready(), s.isReachable, let name = call.getString("name") else {
            call.resolve(["sent": false])
            return
        }
        s.sendMessage(["e": name], replyHandler: nil, errorHandler: nil)
        call.resolve(["sent": true])
    }

    // Retour au menu : la montre repasse à l'écran d'attente, même si elle n'est rouverte que plus tard.
    @objc func idle(_ call: CAPPluginCall) {
        guard let s = ready() else {
            call.resolve(["sent": false])
            return
        }
        if s.isReachable {
            s.sendMessage(["p": "{\"v\":1,\"s\":\"idle\"}"], replyHandler: nil, errorHandler: nil)
        }
        try? s.updateApplicationContext(["s": "idle", "at": Date().timeIntervalSince1970])
        call.resolve(["sent": true])
    }

    // MARK: - WCSessionDelegate

    public func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        announce()
    }

    public func sessionDidBecomeInactive(_ session: WCSession) {}

    // Changement de montre : la session se ferme, il faut la rouvrir pour la nouvelle.
    public func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    public func sessionReachabilityDidChange(_ session: WCSession) {
        announce()
    }

    public func sessionWatchStateDidChange(_ session: WCSession) {
        announce()
    }
}

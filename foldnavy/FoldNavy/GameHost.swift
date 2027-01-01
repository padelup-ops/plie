import SwiftUI
import UIKit
import WebKit
import simd

/// Tient la page du jeu et fait le lien entre elle et l'appareil.
///
/// Vers la page : `FoldNavy.setPose(état, angle)` quand la charnière bouge, `FoldNavy.setEye(x, y, z)` quand la tête bouge.
/// Depuis la page (messages « foldnavy ») : `ready` quand elle est prête, `haptic` pour une vibration.
final class GameHost: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    let webView: WKWebView
    private let tracker = HeadTracker()
    private var ready = false
    private var active = true
    private var tracking = false
    private var status = "none"
    private var angle: Double?
    private var sentAngle: Double?
    private var sentStatus = ""
    private var lastEye = Date.distantPast

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Ce que demandent les arguments de lancement, donné à la page avant qu'elle ne démarre.
        var launch: [String: Any] = [:]
        if let shot = Launch.shot { launch["shot"] = shot }
        if let fold = Launch.fold { launch["fold"] = fold }
        if let data = try? JSONSerialization.data(withJSONObject: launch), let json = String(data: data, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(source: "window.FoldNavyLaunch = \(json);", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(Relay(self), name: "foldnavy")
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        if Launch.fold != nil { status = "partial"; angle = Launch.fold }
        tracker.onEye = { [weak self] eye in self?.send(eye: eye) }
        load()
    }

    private func load() {
        guard let folder = Bundle.main.url(forResource: "Web", withExtension: nil) else { return }
        ready = false
        webView.loadFileURL(folder.appendingPathComponent("index.html"), allowingReadAccessTo: folder)
    }

    // MARK: La charnière

    func setHinge(_ newStatus: String, _ newAngle: Double?) {
        guard Launch.fold == nil else { return }
        status = newStatus
        angle = newAngle
        sendPose()
        updateTracking()
    }

    private func sendPose() {
        guard ready else { return }
        // Inutile de prévenir la page pour moins d'un degré.
        if status == sentStatus, let a = angle, let b = sentAngle, abs(a - b) < 1 { return }
        if status == sentStatus, angle == nil, sentAngle == nil { return }
        sentStatus = status
        sentAngle = angle
        let value = angle.map { String(format: "%.1f", $0) } ?? "null"
        webView.evaluateJavaScript("window.FoldNavy && FoldNavy.setPose('\(status)', \(value));", completionHandler: nil)
    }

    // MARK: La tête

    /// La caméra ne sert que sur un écran qui se plie, ouvert : c'est là que la perspective suit le regard.
    /// Ailleurs elle n'est jamais allumée, et l'autorisation jamais demandée.
    private func updateTracking() {
        let wanted = ready && active && Launch.shot == nil && Launch.fold == nil && (status == "partial" || status == "open")
        guard wanted != tracking else { return }
        tracking = wanted
        if wanted { tracker.start() } else { tracker.stop() }
    }

    /// `eye` : décalage des yeux vers la droite et vers le haut depuis le premier regard, puis distance à l'écran, en mètres.
    private func send(eye: SIMD3<Float>?) {
        guard ready else { return }
        guard let eye else {
            webView.evaluateJavaScript("window.FoldNavy && FoldNavy.setEye(null);", completionHandler: nil)
            return
        }
        let now = Date()
        guard now.timeIntervalSince(lastEye) > 1.0 / 70 else { return }
        lastEye = now
        let js = String(format: "window.FoldNavy && FoldNavy.setEye(%.4f, %.4f, %.4f);", eye.x, eye.y, eye.z)
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func setActive(_ now: Bool) {
        active = now
        updateTracking()
    }

    // MARK: Les messages de la page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            ready = true
            sentStatus = ""
            sentAngle = nil
            sendPose()
            updateTracking()
        case "haptic":
            if let kind = body["kind"] as? String { Haptics.play(kind) }
        default:
            break
        }
    }

    /// Le système a fermé le moteur de la page (mémoire) : on la rouvre, la partie en cours est enregistrée.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }
}

/// La vue web retient ceux qui l'écoutent : ce relais évite qu'elle retienne `GameHost` pour toujours.
private final class Relay: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

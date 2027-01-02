import AVFoundation
import SwiftUI
import UIKit
import WebKit
import simd

/// Tient la page du jeu et fait le lien entre elle et l'appareil.
///
/// Vers la page : `FoldNavy.setPose(état, angle)` quand la charnière bouge, `FoldNavy.setEye(x, y, z)` quand la tête
/// bouge, `FoldNavy.setPass(…)` quand la boutique change, `FoldNavy.quiet(…)` quand une autre app joue déjà sa musique
/// (celle du jeu se tait alors, ses bruitages restent). C'est la page qui vérifie la pliure : tant que l'angle reçu
/// n'est pas celui d'un téléphone à demi plié, elle montre comment le plier au lieu de la bataille.
/// Depuis la page (messages « foldnavy ») : `ready` quand elle est prête, `stage` pour dire ce qu'elle montre (l'accueil,
/// la vérification de la pliure ou le jeu), `haptic` pour une vibration, `pass` pour acheter ou restaurer le Pass,
/// `online` pour le jeu à deux (voir `Online`), dont les nouvelles repartent vers la page par `FoldNavy.online(…)`,
/// `still` quand, pour une capture (`-still`), elle a figé son image.
@MainActor
final class GameHost: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    let webView: WKWebView
    private let tracker = HeadTracker()
    private let shop: Shop
    private let online = Online()
    private var ready = false
    /// Ce que la page montre : « intro », « check » ou « game ». Inconnu tant qu'elle n'a pas reçu la charnière.
    private var stage: String?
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
        // La page et ses fichiers (le modèle 3D du téléphone, la musique, les bruitages, la police) sont servis depuis le dossier Web de l'app.
        config.setURLSchemeHandler(BundleFiles(root: Bundle.main.url(forResource: "Web", withExtension: nil)), forURLScheme: BundleFiles.scheme)
        // Ce que demandent les arguments de lancement et ce qu'on sait déjà du Pass, donnés à la page avant qu'elle ne démarre.
        let shop = Shop()
        self.shop = shop
        var launch: [String: Any] = ["pass": shop.owned]
        if let shot = Launch.shot { launch["shot"] = shot }
        if let fold = Launch.fold { launch["fold"] = fold }
        if let intro = Launch.intro { launch["intro"] = intro }
        if let check = Launch.check { launch["check"] = check }
        if let still = Launch.still { launch["still"] = still }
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
        shop.onChange = { [weak self] in self?.sendPass() }
        online.onEvent = { [weak self] event in self?.send(online: event) }
        load()
    }

    private func load() {
        guard let page = URL(string: BundleFiles.scheme + "://app/index.html") else { return }
        ready = false
        webView.load(URLRequest(url: page))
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

    /// La caméra ne sert que sur un écran qui se plie, ouvert, une fois la pliure vérifiée et la bataille à l'écran :
    /// c'est là que la perspective suit le regard. Ailleurs elle n'est jamais allumée, et l'autorisation jamais demandée.
    private func updateTracking() {
        let staged = Launch.shot == nil && Launch.fold == nil && Launch.intro == nil && Launch.check == nil
        let wanted = ready && active && staged && stage == "game" && (status == "partial" || status == "open")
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
        if now { sendQuiet() }
    }

    // MARK: La musique

    /// La musique du jeu se tait quand une autre app joue déjà la sienne ; les bruitages, eux, restent.
    private func sendQuiet() {
        guard ready else { return }
        let quiet = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        webView.evaluateJavaScript("window.FoldNavy && FoldNavy.quiet && FoldNavy.quiet(\(quiet));", completionHandler: nil)
    }

    // MARK: Le jeu à deux

    /// L'app passe à l'arrière-plan ou en revient : une partie en ligne quittée trop longtemps est perdue.
    func setAway(_ away: Bool) {
        online.setAway(away)
    }

    private func send(online event: [String: Any]) {
        guard ready, let data = try? JSONSerialization.data(withJSONObject: event), let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.FoldNavy && FoldNavy.online(\(json));", completionHandler: nil)
    }

    // MARK: Le Pass

    private func sendPass() {
        guard ready else { return }
        var state: [String: Any] = ["owned": shop.owned, "busy": shop.working]
        if let price = shop.price { state["price"] = price } else { state["price"] = NSNull() }
        if let message = shop.message { state["message"] = message } else { state["message"] = NSNull() }
        guard let data = try? JSONSerialization.data(withJSONObject: state), let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.FoldNavy && FoldNavy.setPass(\(json));", completionHandler: nil)
    }

    // MARK: Les messages de la page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            ready = true
            stage = nil
            sentStatus = ""
            sentAngle = nil
            sendPose()
            updateTracking()
            sendPass()
            sendQuiet()
            Task { await shop.start() }
            // Une page qui redémarre n'a plus de partie : celle que Game Center tenait est quittée.
            online.handle("leave", [:])
            // Game Center : pas pendant les captures automatiques, qui n'ont personne contre qui jouer.
            if Launch.shot == nil && Launch.intro == nil && Launch.check == nil { online.start() }
        case "stage":
            stage = body["name"] as? String
            updateTracking()
        case "still":
            // Captures : la page dit que son image est prête et figée. Le script de capture attend ce fichier.
            if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
                try? "ok".write(to: caches.appendingPathComponent("foldnavy-still.txt"), atomically: true, encoding: .utf8)
            }
        case "haptic":
            if let kind = body["kind"] as? String { Haptics.play(kind) }
        case "pass":
            let restore = (body["action"] as? String) == "restore"
            Task { if restore { await shop.restore() } else { await shop.buy() } }
        case "online":
            if let action = body["action"] as? String { online.handle(action, body) }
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

/// Sert le dossier Web de l'app à la page, sous `foldnavy://app/…`. Une page ouverte comme un simple fichier n'a pas
/// le droit de lire d'autres fichiers (le modèle 3D) ; servie ainsi, elle le peut. Rien ne sort de l'app.
private final class BundleFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "foldnavy"
    private static let types = [
        "html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8",
        "json": "application/json", "glb": "model/gltf-binary", "png": "image/png", "jpg": "image/jpeg", "svg": "image/svg+xml",
        "mp3": "audio/mpeg", "woff2": "font/woff2"
    ]
    private let root: URL?

    init(root: URL?) { self.root = root?.standardizedFileURL }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let root else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let path = url.path.isEmpty || url.path == "/" ? "/index.html" : url.path
        let file = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        // Jamais rien en dehors du dossier Web.
        guard file.path.hasPrefix(root.path + "/"), let data = try? Data(contentsOf: file),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                  "Content-Type": BundleFiles.types[file.pathExtension.lowercased()] ?? "application/octet-stream",
                  "Content-Length": String(data.count),
                  "Cache-Control": "no-cache"
              ]) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

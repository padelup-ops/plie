import Foundation
import UIKit
import WebKit
import AVFoundation
import ARKit
import SceneKit
import simd
import Capacitor

// Cadre qui rogne l'image de la caméra : le zoom agrandit la vue AR sans jamais déborder du rectangle demandé.
private final class LumenARContainerView: UIView {
    weak var content: UIView?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let inner = content else { return }
        // bounds + center plutôt que frame : frame n'a plus de sens dès qu'un transform (le zoom) est posé.
        inner.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        inner.center = CGPoint(x: bounds.width / 2, y: bounds.height / 2)
    }
}

// Réalité augmentée : ARKit tient la caméra, son image est dessinée SOUS la page (rendue transparente),
// et la pose de l'appareil est envoyée à la page pour que la scène three.js suive les vrais déplacements.
// Côté page : window.Capacitor.nativePromise('LumenAR', 'supported' | 'start' | 'layout' | 'zoom' | 'stop')
// et les évènements « pose » et « state ».
@objc(LumenARPlugin)
public class LumenARPlugin: CAPPlugin, CAPBridgedPlugin, ARSessionDelegate {
    public let identifier = "LumenARPlugin"
    public let jsName = "LumenAR"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "supported", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "layout", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "zoom", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise)
    ]

    // ARKit sort 60 images par seconde au plus : ce seuil ne retient que d'éventuels doublons.
    private static let minPoseInterval: TimeInterval = 1.0 / 75.0

    // Tout ce qui suit n'est lu et modifié que sur le fil principal.
    private var container: LumenARContainerView?
    private var arView: ARSCNView?
    private weak var hostWebView: WKWebView?
    private var webViewPatched = false
    private var savedOpaque = true
    private var savedBackground: UIColor?
    private var savedScrollBackground: UIColor?
    private var zoomValue: CGFloat = 1
    private var lastPoseTime: TimeInterval = 0
    // Change à chaque stop() : un démarrage resté en attente (demande d'accès à la caméra) est alors abandonné.
    private var startToken = 0

    // MARK: - Méthodes appelées par la page

    @objc func supported(_ call: CAPPluginCall) {
        call.resolve(["supported": ARWorldTrackingConfiguration.isSupported])
    }

    @objc func start(_ call: CAPPluginCall) {
        let rect = LumenARPlugin.readRect(call)
        DispatchQueue.main.async {
            if !ARWorldTrackingConfiguration.isSupported {
                call.resolve(["started": false, "error": "unsupported"])
                return
            }
            if self.arView != nil {
                // Déjà en route : on replace seulement la vue, sans casser le repère en cours.
                self.applyLayout(rect)
                call.resolve(["started": true])
                return
            }
            let token = self.startToken
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            if status == .authorized {
                self.beginSession(rect, call)
            } else if status == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    DispatchQueue.main.async {
                        if !granted {
                            call.resolve(["started": false, "error": "camera-denied"])
                        } else if token != self.startToken {
                            call.resolve(["started": false, "error": "cancelled"])
                        } else {
                            self.beginSession(rect, call)
                        }
                    }
                }
            } else {
                call.resolve(["started": false, "error": "camera-denied"])
            }
        }
    }

    @objc func layout(_ call: CAPPluginCall) {
        let rect = LumenARPlugin.readRect(call)
        DispatchQueue.main.async {
            if self.arView == nil {
                call.resolve(["ok": false, "error": "not-started"])
                return
            }
            self.applyLayout(rect)
            call.resolve(["ok": true])
        }
    }

    @objc func zoom(_ call: CAPPluginCall) {
        let requested: Double = call.getDouble("value", 1.0)
        let value: Double = requested.isFinite ? min(4.0, max(1.0, requested)) : 1.0
        DispatchQueue.main.async {
            // Gardé même sans session : un zoom demandé pendant le démarrage est appliqué à la création de la vue.
            self.zoomValue = CGFloat(value)
            if let view = self.arView {
                view.transform = CGAffineTransform(scaleX: self.zoomValue, y: self.zoomValue)
            }
            call.resolve(["value": value])
        }
    }

    @objc func stop(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.teardown()
            call.resolve(["stopped": true])
        }
    }

    // MARK: - Abonnements

    // Capacitor range les abonnés dans un dictionnaire non protégé, modifié depuis sa propre file. Ici il est lu
    // 60 fois par seconde sur le fil principal (envoi des poses) : on fait donc aussi les ajouts et retraits sur
    // le fil principal, pour qu'une lecture ne tombe jamais au milieu d'une écriture.
    override public func addListener(_ call: CAPPluginCall) {
        // Posé tout de suite : au retour de cette méthode, le pont ne conserve l'appel que s'il est déjà marqué.
        call.keepAlive = true
        DispatchQueue.main.async {
            super.addListener(call)
        }
    }

    override public func removeListener(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            super.removeListener(call)
        }
    }

    // MARK: - Session

    private func beginSession(_ rect: CGRect?, _ call: CAPPluginCall) {
        if arView != nil {
            applyLayout(rect)
            call.resolve(["started": true])
            return
        }
        guard let webView = self.bridge?.webView, let parent = webView.superview else {
            call.resolve(["started": false, "error": "no-webview"])
            return
        }

        // Sans rectangle valable, la caméra occupe toute la page.
        let target = rect ?? webView.bounds
        let box = LumenARContainerView(frame: webView.convert(target, to: parent))
        box.clipsToBounds = true
        box.backgroundColor = UIColor.black
        box.isUserInteractionEnabled = false
        // Suit la rotation de l'écran en attendant que la page envoie son nouveau rectangle.
        box.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let view = ARSCNView(frame: box.bounds)
        view.scene = SCNScene()
        // Scène vide : seule l'image de la caméra nous intéresse, inutile de laisser SceneKit gérer des lumières.
        view.automaticallyUpdatesLighting = false
        view.isUserInteractionEnabled = false
        // File du délégué laissée à nil : ARKit rappelle sur le fil principal.
        view.session.delegate = self
        box.content = view
        box.addSubview(view)
        view.transform = CGAffineTransform(scaleX: zoomValue, y: zoomValue)

        // Sous la page : les touches et le rendu three.js restent ceux de la web view.
        parent.insertSubview(box, belowSubview: webView)

        // La page doit laisser voir à travers ; on retient l'état d'origine pour le remettre à stop().
        savedOpaque = webView.isOpaque
        savedBackground = webView.backgroundColor
        savedScrollBackground = webView.scrollView.backgroundColor
        webViewPatched = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor.clear
        webView.scrollView.backgroundColor = UIColor.clear

        hostWebView = webView
        container = box
        arView = view
        lastPoseTime = 0

        let config = ARWorldTrackingConfiguration()
        // Repère : y vers le haut (gravité), origine et cap = là où l'appareil se trouve au démarrage.
        config.worldAlignment = .gravity
        config.planeDetection = []
        config.isLightEstimationEnabled = true
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        call.resolve(["started": true])
    }

    // Sans effet si rien n'est lancé : stop() peut être appelé à tout moment.
    private func teardown() {
        startToken += 1
        if let view = arView {
            view.session.pause()
            view.session.delegate = nil
            view.removeFromSuperview()
        }
        arView = nil
        if let box = container {
            box.removeFromSuperview()
        }
        container = nil
        if webViewPatched, let webView = hostWebView {
            webView.isOpaque = savedOpaque
            webView.backgroundColor = savedBackground
            webView.scrollView.backgroundColor = savedScrollBackground
        }
        webViewPatched = false
        hostWebView = nil
        zoomValue = 1
        lastPoseTime = 0
    }

    private func applyLayout(_ rect: CGRect?) {
        guard let box = container, let webView = hostWebView, let parent = box.superview else { return }
        let target = rect ?? webView.bounds
        // Le rectangle vient de la page (points de la web view) ; le cadre vit dans la vue parente.
        box.frame = webView.convert(target, to: parent)
        box.setNeedsLayout()
        box.layoutIfNeeded()
    }

    private func currentOrientation() -> UIInterfaceOrientation {
        guard let scene = hostWebView?.window?.windowScene else { return .portrait }
        var orientation = UIInterfaceOrientation.unknown
        if #available(iOS 16.0, *) {
            orientation = scene.effectiveGeometry.interfaceOrientation
        } else {
            // Seule source avant iOS 16 (dépréciée depuis iOS 26, d'où la branche ci-dessus).
            orientation = scene.interfaceOrientation
        }
        if orientation == .unknown {
            return .portrait
        }
        return orientation
    }

    // Rectangle en px CSS (= points) relatif à la web view ; nil si absent ou invalide.
    private static func readRect(_ call: CAPPluginCall) -> CGRect? {
        guard let width = call.getDouble("width"), let height = call.getDouble("height") else { return nil }
        let originX: Double = call.getDouble("x", 0.0)
        let originY: Double = call.getDouble("y", 0.0)
        if !width.isFinite || !height.isFinite || !originX.isFinite || !originY.isFinite {
            return nil
        }
        if width <= 0 || height <= 0 {
            return nil
        }
        return CGRect(x: originX, y: originY, width: width, height: height)
    }

    private static func allFinite(_ values: [Double]) -> Bool {
        for value in values {
            if !value.isFinite {
                return false
            }
        }
        return true
    }

    // MARK: - ARSessionDelegate

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard let view = arView, view.session === session else { return }
        // Capacitor remet l'opacité d'origine à la fin du tout premier chargement de la page : si start() est
        // arrivé avant, la page redeviendrait opaque et cacherait la caméra. On retient alors cette valeur-là.
        if let webView = hostWebView, webView.isOpaque {
            savedOpaque = true
            webView.isOpaque = false
        }
        // Personne n'écoute : inutile de calculer et de sérialiser 60 poses par seconde.
        guard hasListeners("pose") else { return }
        let stamp = frame.timestamp
        if stamp - lastPoseTime < LumenARPlugin.minPoseInterval {
            return
        }
        lastPoseTime = stamp

        // bounds (et non frame) : la taille reste celle du rectangle, zoom ou pas.
        let size = view.bounds.size
        if size.width <= 0 || size.height <= 0 {
            return
        }
        let cam = frame.camera
        // Pose et focale sont déduites des données brutes de la caméra (transform, intrinsics, imageResolution)
        // plutôt que de viewMatrix(for:) / projectionMatrix(for:viewportSize:…) : ces deux aides sont dépréciées
        // dans le SDK iOS 27 et leurs remplaçantes (viewRotationAngle) n'existent pas avant iOS 27.
        // Le résultat est le même : inverse de la matrice de vue, et focale de la projection « image qui remplit ».
        let world: simd_float4x4 = cam.transform
        let axisX: SIMD4<Float> = world.columns.0
        let axisY: SIMD4<Float> = world.columns.1
        let back: SIMD4<Float> = world.columns.2
        let position: SIMD4<Float> = world.columns.3

        // Repère brut du capteur = appareil en paysage, bouton principal à droite (x vers ce bouton, y vers le
        // haut, z vers le joueur). Pour les autres tenues, on tourne autour de l'axe de visée pour que
        // « droite » et « haut » soient ceux de l'écran tel qu'il est affiché.
        var right: SIMD4<Float> = axisX
        var up: SIMD4<Float> = axisY
        var quarterTurn = false
        switch currentOrientation() {
        case .portrait:
            right = axisY
            up = -axisX
            quarterTurn = true
        case .portraitUpsideDown:
            right = -axisY
            up = axisX
            quarterTurn = true
        case .landscapeLeft:
            right = -axisX
            up = -axisY
        default:
            break
        }

        let translation: [Double] = [Double(position.x), Double(position.y), Double(position.z)]
        // La caméra regarde vers −z : l'avant est l'opposé de la troisième colonne.
        let rotation: [Double] = [
            Double(right.x), Double(right.y), Double(right.z),
            Double(up.x), Double(up.y), Double(up.z),
            Double(-back.x), Double(-back.y), Double(-back.z)
        ]

        // Focale verticale en points pour ce rectangle. ARSCNView agrandit l'image du capteur jusqu'à remplir
        // la vue en gardant ses proportions : la focale (en pixels du capteur) subit la même échelle.
        let intrinsics: simd_float3x3 = cam.intrinsics
        let resolution: CGSize = cam.imageResolution
        var imageWidth = Double(resolution.width)
        var imageHeight = Double(resolution.height)
        var focalPixels = Double(intrinsics.columns.1.y)
        if quarterTurn {
            // Écran en portrait : l'image est affichée tournée d'un quart de tour, largeur et hauteur s'échangent.
            imageWidth = Double(resolution.height)
            imageHeight = Double(resolution.width)
            focalPixels = Double(intrinsics.columns.0.x)
        }
        if imageWidth <= 0 || imageHeight <= 0 {
            return
        }
        let fill: Double = max(Double(size.width) / imageWidth, Double(size.height) / imageHeight)
        let focal: Double = focalPixels * fill

        // Un NaN rendrait tout le message illisible en JSON : on saute plutôt cette image.
        if !focal.isFinite || !LumenARPlugin.allFinite(translation) || !LumenARPlugin.allFinite(rotation) {
            return
        }

        var tracking = false
        if case .normal = cam.trackingState {
            tracking = true
        }
        var light: Double = 1000
        if let estimate = frame.lightEstimate {
            light = Double(estimate.ambientIntensity)
        }

        let payload: [String: Any] = [
            "t": translation,
            "r": rotation,
            "f": focal,
            "w": Double(size.width),
            "h": Double(size.height),
            "ok": tracking,
            "light": light,
            "z": Double(zoomValue)
        ]
        notifyListeners("pose", data: payload)
    }

    public func sessionWasInterrupted(_ session: ARSession) {
        // Appel, passage en arrière-plan… : ARKit se met en pause tout seul et reprendra de lui-même.
        guard let view = arView, view.session === session else { return }
        notifyListeners("state", data: ["running": false, "reason": "interrupted"])
    }

    public func sessionInterruptionEnded(_ session: ARSession) {
        guard let view = arView, view.session === session else { return }
        notifyListeners("state", data: ["running": true, "reason": "resumed"])
    }

    public func session(_ session: ARSession, didFailWithError error: Error) {
        let message = error.localizedDescription
        // Hors du rappel d'ARKit : on ne détruit pas la session pendant qu'elle nous parle.
        DispatchQueue.main.async {
            guard let view = self.arView, view.session === session else { return }
            self.teardown()
            self.notifyListeners("state", data: ["running": false, "reason": "failed", "error": message])
        }
    }
}

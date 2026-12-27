import Capacitor
import SwiftUI
import UIKit

// La charnière de l'iPhone Duo, pour la page (public/js/display.js).
//
//   Hinge.status()        -> { status: "closed" | "partial" | "open" | "none", angle?: degrés }
//   évènement « change »  -> la même chose, quand l'état change ou que l'angle bouge de 5 degrés
//
// « none » : un iPhone sans charnière, ou une app compilée sans le SDK du Duo. La page se met alors en
// forme d'après la taille de la fenêtre, ce qui suffit à un iPhone classique. Rien dans l'app ne dépend
// de la charnière pour fonctionner : elle ne sert qu'à choisir la mise en page (posé à moitié plié ou à plat).
//
// La charnière se lit avec onHingeChange de SwiftUI, derrière la condition de compilation DUO_SDK
// (Xcode 27.1 ou plus récent) et iOS 27.1. L'écran de Capacitor est en UIKit : une vue SwiftUI
// transparente d'un point, glissée dans le contrôleur du pont, écoute pour lui.

private struct HingeProbe: View {
    let action: (String, Double?) -> Void

    var body: some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            Color.clear.onHingeChange { _, context in
                guard let hinge = context.hinge else { action("none", nil); return }
                let degrees = hinge.angle.degrees
                if hinge.status == .closed {
                    action("closed", 0)
                } else if hinge.status == .fullyOpen {
                    action("open", degrees)
                } else if hinge.status == .partiallyOpen {
                    action("partial", degrees)
                } else {
                    action("none", nil)
                }
            }
        } else {
            Color.clear
        }
        #else
        Color.clear
        #endif
    }
}

@objc(HingePlugin)
public class HingePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "HingePlugin"
    public let jsName = "Hinge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise)
    ]

    private var lastStatus = "none"
    private var angle: Double?
    private var host: UIViewController?

    override public func load() {
        DispatchQueue.main.async { [weak self] in self?.attach() }
    }

    private func attach() {
        guard host == nil, let parent = bridge?.viewController else { return }
        let probe = UIHostingController(rootView: HingeProbe { [weak self] status, angle in
            DispatchQueue.main.async { self?.take(status, angle) }
        })
        probe.view.backgroundColor = .clear
        probe.view.isUserInteractionEnabled = false
        probe.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        parent.addChild(probe)
        parent.view.addSubview(probe.view)
        probe.didMove(toParent: parent)
        host = probe
    }

    private func payload() -> [String: Any] {
        var data: [String: Any] = ["status": lastStatus]
        if let angle = angle { data["angle"] = angle }
        return data
    }

    private func take(_ next: String, _ degrees: Double?) {
        // La charnière parle en continu pendant qu'elle bouge. La page ne s'intéresse qu'à la posture :
        // un évènement part quand l'état change, ou quand l'angle a franchi 5 degrés de plus.
        let step: (Double?) -> Int? = { $0.map { Int(($0 / 5).rounded()) } }
        let changed = next != lastStatus || step(degrees) != step(angle)
        lastStatus = next
        angle = degrees
        if changed { notifyListeners("change", data: payload()) }
    }

    @objc func status(_ call: CAPPluginCall) {
        call.resolve(payload())
    }
}

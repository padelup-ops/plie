import Capacitor
import SwiftUI
import UIKit

// The iPhone Duo's hinge, for the web layer (src/lib/display.js).
//
//   Hinge.status()            -> { status: "closed" | "partial" | "open" | "none", angle?: degrees }
//   Hinge "change" listener   -> the same, each time the hinge moves to another 5 degrees
//
// "none" is every device without a hinge, and every build without the Duo SDK: the web layer then
// lays the page out from the window's size alone, which is all an iPhone or an iPad needs.
//
// The hinge is read the way the other apps of this repository read it: SwiftUI's onHingeChange,
// behind the DUO_SDK compilation condition (Xcode 27.1 or later) and iOS 27.1. Capacitor's screen
// is UIKit, so a 1 pt transparent SwiftUI view rides in the bridge's view controller to listen.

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
        if let angle { data["angle"] = angle }
        return data
    }

    private func take(_ next: String, _ degrees: Double?) {
        // The hinge reports continuously while it moves: the page only cares about the posture, so
        // an event goes out when the status changes or the angle crosses another 5 degrees.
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

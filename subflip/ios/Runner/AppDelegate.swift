import CoreMotion
import Flutter
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Mesure la façon dont le téléphone est tenu, pour que les pièces tombent du bon côté.
  private let motion = CMMotionManager()

  /// Gardé tant que l'app vit : c'est par lui que l'inclinaison part vers l'app. Rien d'autre ne le retient.
  private var phone: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Les rappels de paiement : un rappel qui tombe pendant que l'app est ouverte s'affiche quand même.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    WatchLink.shared.start()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Les widgets : l'app leur dépose sa fiche (lib/widget_data.dart) dans le trousseau qu'elle partage avec eux,
    // puis leur demande de se redessiner.
    let widgets = FlutterMethodChannel(
      name: "subflip/widget",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    widgets.setMethodCallHandler { call, result in
      guard let snapshot = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "save":
        WidgetStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "watch":
        WatchLink.shared.send(snapshot)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // Le téléphone (lib/phone.dart) : ouvrir un lien, dire la version, et donner l'inclinaison.
    let phone = FlutterMethodChannel(
      name: "subflip/phone",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    self.phone = phone
    phone.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "open":
        guard let text = call.arguments as? String, let url = URL(string: text),
          ["https", "mailto"].contains(url.scheme ?? "")
        else {
          result(false)
          return
        }
        UIApplication.shared.open(url) { result($0) }
      case "about":
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let device = UIDevice.current
        result("\(version) (\(build)), \(device.systemName) \(device.systemVersion)")
      case "tilt":
        if call.arguments as? Bool == true {
          self?.watchTilt { x, y in self?.phone?.invokeMethod("gravity", arguments: [x, y]) }
        } else {
          self?.motion.stopDeviceMotionUpdates()
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Rend la direction du bas dans le repère de l'écran (x vers la droite, y vers le bas), trente fois par seconde.
  private func watchTilt(_ tell: @escaping (Double, Double) -> Void) {
    guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
    motion.deviceMotionUpdateInterval = 1.0 / 30.0
    motion.startDeviceMotionUpdates(to: .main) { data, _ in
      guard let g = data?.gravity else { return }
      // Le capteur mesure dans le repère de l'appareil tenu debout : sur un iPad ou un iPhone Duo couché, le bas de
      // l'écran est ailleurs.
      switch AppDelegate.orientation {
      case .landscapeLeft: tell(g.y, g.x)
      case .landscapeRight: tell(-g.y, -g.x)
      case .portraitUpsideDown: tell(-g.x, g.y)
      default: tell(g.x, -g.y)
      }
    }
  }

  /// Dans quel sens l'app est affichée.
  private static var orientation: UIInterfaceOrientation {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
      return .portrait
    }
    if #available(iOS 26.0, *) { return scene.effectiveGeometry.interfaceOrientation }
    return scene.interfaceOrientation
  }
}

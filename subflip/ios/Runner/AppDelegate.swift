import Flutter
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Les rappels de paiement : un rappel qui tombe pendant que l'app est ouverte s'affiche quand même.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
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
      guard call.method == "save", let snapshot = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      WidgetStore.save(snapshot)
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    }
  }
}

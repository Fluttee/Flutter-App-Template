import AppTrackingTransparency
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Local notifications (reminders) show while the app is open, and
    // taps reach the app.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The tracking prompt before ads start (google_ads.dart): no ATT
    // package builds with Swift Package Manager. An app without ads
    // removes it (FEATURES.md).
    attachTrackingChannel(engineBridge.applicationRegistrar.messenger())
  }

  private func attachTrackingChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "app/att", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "requestTrackingAuthorization" else {
        result(FlutterMethodNotImplemented)
        return
      }
      if ATTrackingManager.trackingAuthorizationStatus != .notDetermined {
        result(Int(ATTrackingManager.trackingAuthorizationStatus.rawValue))
        return
      }
      ATTrackingManager.requestTrackingAuthorization { status in
        DispatchQueue.main.async { result(Int(status.rawValue)) }
      }
    }
  }
}

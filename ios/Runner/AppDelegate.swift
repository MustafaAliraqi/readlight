import UIKit
import Flutter
import ARKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let sensorChannelName = "com.mustafa.readlight/sensors"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: sensorChannelName,
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "keepScreenOn" {
          let enabled = (call.arguments as? Bool) ?? false
          UIApplication.shared.isIdleTimerDisabled = enabled
          result(nil)
          return
        }
        guard call.method == "getCapabilities" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let supported = ARFaceTrackingConfiguration.isSupported
        result([
          "platform": "ios",
          "trueDepthFaceTracking": supported,
          "frontDepthOutput": false,
          "depthFormats": [],
          "rgbCameraFallback": true,
          "note": supported
            ? "ARKit face tracking is supported on this device; live ARKit eye transforms are not yet connected."
            : "ARKit face tracking is unavailable; RGB camera fallback can be used."
        ] as [String: Any])
      }
    }

    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }
}

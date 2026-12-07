import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let skyOrientation = SkyOrientation()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = registrar(forPlugin: "AstrSkyOrientation") {
      FlutterEventChannel(name: "astr/sky_orientation", binaryMessenger: registrar.messenger())
        .setStreamHandler(skyOrientation)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private final class SkyOrientation: NSObject, FlutterStreamHandler {
  private let motion = CMMotionManager()

  func onListen(withArguments arguments: Any?, eventSink emit: @escaping FlutterEventSink)
    -> FlutterError? {
    guard motion.isDeviceMotionAvailable,
          CMMotionManager.availableAttitudeReferenceFrames().contains(.xTrueNorthZVertical) else {
      return FlutterError(code: "unavailable", message: "True north device motion is unavailable.", details: nil)
    }
    motion.deviceMotionUpdateInterval = 1.0 / 60
    motion.startDeviceMotionUpdates(using: .xTrueNorthZVertical, to: .main) { [weak self] sample, _ in
      guard self?.motion.isDeviceMotionActive == true, let sample else { return }
      let m = sample.attitude.rotationMatrix
      // Core Motion coordinates use north, west, up in this reference frame.
      let x = [-m.m12, m.m11, m.m13]
      let y = [-m.m22, m.m21, m.m23]
      let forward = [m.m32, -m.m31, -m.m33]
      let orientation = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }.first(where: { $0.activationState == .foregroundActive })?
        .interfaceOrientation
      let up: [Double]
      switch orientation {
      case .landscapeLeft: up = x
      case .landscapeRight: up = x.map { -$0 }
      case .portraitUpsideDown: up = y.map { -$0 }
      default: up = y
      }
      emit(forward.map { $0 as Any } + up.map { $0 as Any } + [sample.magneticField.accuracy.rawValue >= 1])
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    motion.stopDeviceMotionUpdates()
    return nil
  }
}

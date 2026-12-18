import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterPluginRegistrant {
  private let skyOrientation = SkyOrientation()

  override func application(
    _ application: UIApplication,
    willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    pluginRegistrant = self
    return super.application(application, willFinishLaunchingWithOptions: launchOptions)
  }

  func register(with registry: FlutterPluginRegistry) {
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "AstrSkyOrientation") {
      FlutterEventChannel(name: "astr/sky_orientation", binaryMessenger: registrar.messenger())
        .setStreamHandler(skyOrientation)
    }
    // Free bytes on the volume that holds the catalogue releases (D-08).
    if let registrar = registry.registrar(forPlugin: "AstrCatalogueStorage") {
      FlutterMethodChannel(name: "astr/catalogue_storage", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "freeBytes" else {
            result(FlutterMethodNotImplemented)
            return
          }
          guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
            result(FlutterError(code: "bad_arguments", message: "A path is required.", details: nil))
            return
          }
          let url = URL(fileURLWithPath: path)
          do {
            let values = try url.resourceValues(forKeys: [
              .volumeAvailableCapacityForImportantUsageKey,
              .volumeAvailableCapacityKey,
            ])
            if let important = values.volumeAvailableCapacityForImportantUsage {
              result(NSNumber(value: important))
            } else if let available = values.volumeAvailableCapacity {
              result(NSNumber(value: available))
            } else {
              result(FlutterError(code: "unreadable", message: "The volume could not be read.", details: nil))
            }
          } catch {
            result(FlutterError(code: "unreadable", message: "The volume could not be read.", details: nil))
          }
        }
    }
  }
}

private final class SkyOrientation: NSObject, FlutterStreamHandler {
  private let motion = CMMotionManager()

  func onListen(withArguments arguments: Any?, eventSink emit: @escaping FlutterEventSink)
    -> FlutterError? {
    guard motion.isDeviceMotionAvailable,
          CMMotionManager.availableAttitudeReferenceFrames().contains(.xTrueNorthZVertical) else {
      emit(FlutterError(code: "unavailable", message: "True north device motion is unavailable.", details: nil))
      return nil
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
      let rotation = sample.rotationRate
      let up: [Double]
      let gyro: [Double]
      let screen: Int
      switch orientation {
      case .landscapeLeft:
        up = x
        gyro = [-rotation.y, rotation.x, rotation.z]
        screen = 1
      case .landscapeRight:
        up = x.map { -$0 }
        gyro = [rotation.y, -rotation.x, rotation.z]
        screen = 3
      case .portraitUpsideDown:
        up = y.map { -$0 }
        gyro = [-rotation.x, -rotation.y, rotation.z]
        screen = 2
      default:
        up = y
        gyro = [rotation.x, rotation.y, rotation.z]
        screen = 0
      }
      var event: [Any] = (forward + up).map { $0 as Any }
      event.append(sample.magneticField.accuracy.rawValue >= 1)
      event.append(contentsOf: gyro.map { $0 as Any })
      event.append(sample.timestamp)
      event.append(screen)
      emit(event)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    motion.stopDeviceMotionUpdates()
    return nil
  }
}

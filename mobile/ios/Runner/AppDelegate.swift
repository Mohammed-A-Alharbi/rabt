import CoreImage
import ImageIO
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "RabtEncoder") {
      FrameEncoder.register(messenger: registrar.messenger())
    }
  }
}

/// Native JPEG encoding of camera frames (hardware-accelerated Core Image),
/// so the camera can stream at 30 fps.
enum FrameEncoder {
  private static let context = CIContext(options: [.useSoftwareRenderer: false])
  private static let queue = DispatchQueue(
    label: "rabt.encoder", qos: .userInteractive, attributes: .concurrent)

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "rabt/encoder", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "bgra", let a = call.arguments as? [String: Any],
        let data = (a["bytes"] as? FlutterStandardTypedData)?.data,
        let width = a["width"] as? Int, let height = a["height"] as? Int,
        let stride = a["stride"] as? Int
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      let rotation = a["rotation"] as? Int ?? 0
      let mirror = a["mirror"] as? Bool ?? false
      let downscale = max(1, a["downscale"] as? Int ?? 1)
      let quality = Double(a["quality"] as? Int ?? 70) / 100.0
      let aspect = a["aspect"] as? Double ?? 0
      queue.async {
        let jpeg = encode(
          data, width: width, height: height, stride: stride, rotation: rotation,
          mirror: mirror, downscale: downscale, quality: quality, aspect: aspect)
        DispatchQueue.main.async {
          if let jpeg = jpeg {
            result(FlutterStandardTypedData(bytes: jpeg))
          } else {
            result(FlutterError(code: "encode", message: "JPEG encoding failed", details: nil))
          }
        }
      }
    }
  }

  private static func encode(
    _ data: Data, width: Int, height: Int, stride: Int, rotation: Int, mirror: Bool,
    downscale: Int, quality: Double, aspect: Double
  ) -> Data? {
    var image = CIImage(
      bitmapData: data, bytesPerRow: stride, size: CGSize(width: width, height: height),
      format: .BGRA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    if downscale > 1 {
      let k = 1.0 / CGFloat(downscale)
      image = image.transformed(by: CGAffineTransform(scaleX: k, y: k))
    }
    // CIImage rotates counter-clockwise for positive angles.
    if rotation % 360 != 0 {
      image = image.transformed(by: CGAffineTransform(rotationAngle: -CGFloat(rotation) * .pi / 180))
    }
    if mirror {
      image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
    }
    // Move back to the origin after the transforms.
    image = image.transformed(
      by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
    // Centered crop to the wanted aspect ratio (no black bars on the computer).
    if aspect > 0 {
      let e = image.extent
      var cw = e.width, ch = e.height
      if cw / ch > CGFloat(aspect) { cw = ch * CGFloat(aspect) } else { ch = cw / CGFloat(aspect) }
      let crop = CGRect(x: e.midX - cw / 2, y: e.midY - ch / 2, width: cw, height: ch).integral
      image = image.cropped(to: crop)
      image = image.transformed(
        by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
    }
    return context.jpegRepresentation(
      of: image, colorSpace: CGColorSpaceCreateDeviceRGB(),
      options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality])
  }
}

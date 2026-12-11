import 'package:flutter/services.dart';

/// The native Android camera (android/.../NativeCamera.kt): CameraX preview
/// on a GPU texture, frames encoded to JPEG off the UI thread. Dart only
/// ever receives finished JPEG frames.
abstract final class AndroidCamera {
  static const _methods = MethodChannel('rabt/camera');
  static const _frames = BasicMessageChannel<ByteData?>('rabt/camera/frames', BinaryCodec());

  static Future<({bool front, bool back})> info() async {
    final m = await _methods.invokeMapMethod<String, Object?>('info') ?? const {};
    return (front: m['front'] == true, back: m['back'] == true);
  }

  static Future<NativeCameraSession> start({required bool front, required bool hd}) async {
    final m =
        await _methods.invokeMapMethod<String, Object?>('start', {'front': front, 'hd': hd}) ??
        const {};
    return NativeCameraSession(
      textureId: m['textureId'] as int,
      width: m['width'] as int,
      height: m['height'] as int,
      sensor: m['sensor'] as int? ?? 0,
      front: m['front'] as bool? ?? front,
    );
  }

  static Future<void> configure({
    required int rotation,
    required bool mirror,
    required int quality,
    required double aspect,
    required bool hidden,
    required bool sending,
    int fps = 30,
  }) => _methods.invokeMethod('configure', {
    'rotation': rotation,
    'mirror': mirror,
    'quality': quality,
    'aspect': aspect,
    'hidden': hidden,
    'sending': sending,
    'fps': fps,
  });

  static Future<void> stop() => _methods.invokeMethod('stop');

  /// The preview texture's own transform, reported once the camera runs.
  static void onPreviewTransform(void Function(bool cameraTransform, bool mirroring) handler) {
    _methods.setMethodCallHandler((call) async {
      if (call.method == 'previewTransform') {
        final m = (call.arguments as Map).cast<String, Object?>();
        handler(m['cameraTransform'] == true, m['mirroring'] == true);
      }
    });
  }

  /// Called for every encoded frame. Returning lets the camera send the
  /// next one, so frames never pile up between native code and the socket.
  static void onFrame(void Function(Uint8List jpeg) handler) {
    _frames.setMessageHandler((data) async {
      if (data != null) {
        handler(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      }
      return null;
    });
  }
}

class NativeCameraSession {
  NativeCameraSession({
    required this.textureId,
    required this.width,
    required this.height,
    required this.sensor,
    required this.front,
  });

  final int textureId;

  /// Preview buffer size, in the sensor's (landscape) orientation.
  final int width;
  final int height;
  final int sensor;
  final bool front;

  /// The camera wrote its orientation (and, for the front camera, a selfie
  /// mirror) into the texture, which Flutter applies when drawing it.
  bool cameraTransform = false;
  bool mirroring = false;
}

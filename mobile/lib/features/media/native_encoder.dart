import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'frame_encoder.dart';

/// Encodes camera frames to JPEG with the phone's native encoder
/// (Android YuvImage / iOS Core Image) — several times faster than Dart,
/// which is what makes 30 fps possible. Falls back to the Dart encoder.
abstract final class NativeEncoder {
  static const _channel = MethodChannel('rabt/encoder');
  static bool _available = true;

  static Future<Uint8List> encode(RawFrame f) async {
    if (_available) {
      try {
        final args = f.isBgra
            ? {'bytes': f.planes[0], 'stride': f.rowStrides[0]}
            : {
                'y': f.planes[0],
                'u': f.planes[1],
                'v': f.planes[2],
                'yStride': f.rowStrides[0],
                'uvStride': f.rowStrides[1],
                'uvPixelStride': f.uvPixelStride,
              };
        final out = await _channel.invokeMethod<Uint8List>(f.isBgra ? 'bgra' : 'yuv420', {
          ...args,
          'width': f.width,
          'height': f.height,
          'rotation': f.rotation,
          'mirror': f.mirror,
          'downscale': f.downscale,
          'quality': f.quality,
          'aspect': f.aspect,
        });
        if (out != null) return out;
      } on MissingPluginException {
        _available = false;
      } on PlatformException catch (e) {
        debugPrint('native encoder failed: ${e.message}');
      }
    }
    return compute(encodeFrame, f);
  }

  static bool get supported => Platform.isAndroid || Platform.isIOS;
}

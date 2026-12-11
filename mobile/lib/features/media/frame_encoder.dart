import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A raw camera frame copied out of the platform buffer so it can be sent
/// to a background isolate.
class RawFrame {
  RawFrame({
    required this.width,
    required this.height,
    required this.isBgra,
    required this.planes,
    required this.rowStrides,
    required this.uvPixelStride,
    required this.rotation,
    required this.mirror,
    required this.downscale,
    required this.quality,
    this.aspect = 0,
  });

  final int width;
  final int height;

  /// true = single BGRA plane (iOS), false = YUV 4:2:0 three planes.
  final bool isBgra;
  final List<Uint8List> planes;
  final List<int> rowStrides;
  final int uvPixelStride;
  final int rotation;
  final bool mirror;
  final int downscale;
  final int quality;

  /// Crop to this width/height ratio after rotating (0 = no crop).
  final double aspect;
}

/// Converts a frame to an upright, downscaled JPEG. Runs in an isolate.
Uint8List encodeFrame(RawFrame f) {
  final s = f.downscale;
  final ow = f.width ~/ s;
  final oh = f.height ~/ s;
  final rgb = Uint8List(ow * oh * 3);

  if (f.isBgra) {
    final p = f.planes[0];
    final stride = f.rowStrides[0];
    var o = 0;
    for (var y = 0; y < oh; y++) {
      final row = y * s * stride;
      for (var x = 0; x < ow; x++) {
        final i = row + x * s * 4;
        rgb[o++] = p[i + 2];
        rgb[o++] = p[i + 1];
        rgb[o++] = p[i];
      }
    }
  } else {
    final yp = f.planes[0], up = f.planes[1], vp = f.planes[2];
    final yStride = f.rowStrides[0], uvStride = f.rowStrides[1];
    final ps = f.uvPixelStride;
    var o = 0;
    for (var y = 0; y < oh; y++) {
      final sy = y * s;
      final yRow = sy * yStride;
      final uvRow = (sy >> 1) * uvStride;
      for (var x = 0; x < ow; x++) {
        final sx = x * s;
        final yy = yp[yRow + sx];
        final uvi = uvRow + (sx >> 1) * ps;
        final u = (uvi < up.length ? up[uvi] : 128) - 128;
        final v = (uvi < vp.length ? vp[uvi] : 128) - 128;
        rgb[o++] = (yy + 1.402 * v).round().clamp(0, 255);
        rgb[o++] = (yy - 0.344136 * u - 0.714136 * v).round().clamp(0, 255);
        rgb[o++] = (yy + 1.772 * u).round().clamp(0, 255);
      }
    }
  }

  var image = img.Image.fromBytes(width: ow, height: oh, bytes: rgb.buffer, numChannels: 3);
  if (f.rotation % 360 != 0) image = img.copyRotate(image, angle: f.rotation);
  if (f.aspect > 0) {
    var cw = image.width, ch = image.height;
    if (cw / ch > f.aspect) {
      cw = (ch * f.aspect).round();
    } else {
      ch = (cw / f.aspect).round();
    }
    image = img.copyCrop(
      image,
      x: (image.width - cw) ~/ 2,
      y: (image.height - ch) ~/ 2,
      width: cw,
      height: ch,
    );
  }
  if (f.mirror) image = img.flipHorizontal(image);
  return img.encodeJpg(image, quality: f.quality);
}

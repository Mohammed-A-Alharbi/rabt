import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Turns on Android's low-latency Wi-Fi mode only while it helps: a Wi-Fi
/// link is up and the trackpad, keyboard, microphone or camera is in use.
///
/// The phone's Wi-Fi radio normally dozes between packets; anything the
/// computer sends then waits for the next wake-up (measured on a Pixel 7:
/// 60 ms on average, up to 180 ms). Battery use is unchanged when Rabt is
/// idle because the mode is released as soon as nothing needs it.
class WifiLatency {
  WifiLatency(this._wifiUp, this._mediaActive);

  static const _channel = MethodChannel('rabt/wifi');

  final bool Function() _wifiUp;
  final bool Function() _mediaActive;
  int _screens = 0;
  bool _held = false;

  /// An interactive screen (trackpad, keyboard) opened or closed.
  void screen(bool open) {
    _screens += open ? 1 : -1;
    if (_screens < 0) _screens = 0;
    update();
  }

  void update() {
    if (!Platform.isAndroid) return;
    final want = _wifiUp() && (_screens > 0 || _mediaActive());
    if (want == _held) return;
    _held = want;
    _channel.invokeMethod('lowLatency', want).catchError((Object e) {
      debugPrint('low-latency Wi-Fi: $e');
    });
  }
}

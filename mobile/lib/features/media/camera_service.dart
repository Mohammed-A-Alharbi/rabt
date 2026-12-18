import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../../core/connection.dart';
import '../../core/protocol.dart';
import '../../core/storage.dart';
import 'android_camera.dart';
import 'frame_encoder.dart';
import 'native_encoder.dart';
import '../../l10n/l10n.dart';

/// Streams the phone camera to the computer as JPEG frames. Lives for the
/// whole app so the stream keeps going while you use other screens (the
/// OS stops the camera when Rabt goes to the background).
class CameraService extends ChangeNotifier {
  CameraService(this.connection, this.settings) {
    connection.addListener(_syncRoute);
    if (native) {
      AndroidCamera.onFrame(_onNativeFrame);
      AndroidCamera.onPreviewTransform((cameraTransform, mirroring) {
        final ses = session;
        if (ses == null) return;
        ses.cameraTransform = cameraTransform;
        ses.mirroring = mirroring;
        notifyListeners();
      });
    }
  }

  /// Android captures and encodes natively (NativeCamera.kt); iOS uses the
  /// camera plugin's image stream and the native encoder.
  static final bool native = Platform.isAndroid;

  /// The native camera session (Android), while the camera is on.
  NativeCameraSession? session;
  bool _front = true;
  ({bool front, bool back})? _nativeInfo;

  final Settings settings;

  /// Frames being encoded at once (pipelining keeps 30 fps steady).
  static const _maxInFlight = 2;

  final RabtConnection connection;

  List<CameraDescription> _cameras = [];
  CameraController? controller;
  int _camIndex = 0;

  bool active = false;

  /// Video hidden: the stream stays connected but only black frames are
  /// sent, like turning a webcam's privacy shutter.
  bool hidden = false;
  String? error;

  // Remembered between sessions.
  bool get hd => settings.cameraHd;
  bool get mirror => settings.cameraMirror;
  int get targetFps => settings.cameraFps;
  bool get landscape => settings.cameraLandscape;
  int get extraRotation => settings.cameraRotation;

  /// Output aspect ratio (width / height). The picture is cropped to fill it,
  /// so the computer never gets black bars.
  double get aspect => landscape ? 16 / 9 : 9 / 16;
  int fps = 0;

  int _inFlight = 0;
  int _seq = 0;
  int _lastSentSeq = 0;
  bool _busy = false;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  int _framesThisSecond = 0;
  Timer? _fpsTimer;
  Transport? _transport;

  bool get canSwitch =>
      native ? (_nativeInfo?.front ?? false) && (_nativeInfo?.back ?? false) : _cameras.length > 1;
  bool get isFront => native
      ? (session?.front ?? _front)
      : _cameras.isNotEmpty && _cameras[_camIndex].lensDirection == CameraLensDirection.front;

  Future<void> toggle() => active ? stop() : start();

  Future<void> start() async {
    if (active || _busy) return;
    _busy = true;
    error = null;
    try {
      if (native) {
        _nativeInfo ??= await AndroidCamera.info();
        session = await AndroidCamera.start(front: _front, hd: hd);
        active = true;
        _startFpsTimer();
        _syncRoute();
        await _configureNative();
        return;
      }
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        _camIndex = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
        if (_camIndex < 0) _camIndex = 0;
      }
      if (_cameras.isEmpty) {
        error = tr.camNotFound;
        return;
      }
      await _open();
      await controller?.startImageStream(_onFrame);
      active = true;
      _startFpsTimer();
      _syncRoute();
    } catch (e) {
      error = tr.camStartFailed('$e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _startFpsTimer() {
    _fpsTimer?.cancel();
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (fps == _framesThisSecond) {
        _framesThisSecond = 0;
        return; // no visible change: skip the redraw
      }
      fps = _framesThisSecond;
      _framesThisSecond = 0;
      notifyListeners();
    });
  }

  /// Sends the current settings to the native camera.
  Future<void> _configureNative() async {
    if (!native || !active) return;
    await AndroidCamera.configure(
      rotation: extraRotation % 360,
      mirror: mirror,
      quality: hd ? 78 : 72,
      fps: targetFps,
      aspect: aspect,
      hidden: hidden,
      sending: _transport != null,
    );
  }

  void _onNativeFrame(Uint8List jpeg) {
    if (!active || _transport == null) return;
    if (connection.sendMedia(MediaKind.videoJpeg, jpeg, feature: Feature.camera)) {
      _framesThisSecond++;
    }
  }

  Future<void> stop() async {
    if (!active) return;
    active = false;
    _fpsTimer?.cancel();
    fps = 0;
    final t = _transport;
    if (t != null) connection.sendVia(t, Msg.cameraStop);
    _transport = null;
    if (native) {
      session = null;
      notifyListeners();
      await AndroidCamera.stop();
      return;
    }
    final c = controller;
    controller = null;
    notifyListeners();
    try {
      await c?.stopImageStream();
    } catch (_) {}
    await c?.dispose();
  }

  Future<void> switchCamera() async {
    if (!canSwitch || _busy) return;
    if (native) {
      _front = !isFront;
      if (!active) return notifyListeners();
      return _reopen();
    }
    _camIndex = (_camIndex + 1) % _cameras.length;
    if (!active) return notifyListeners();
    await _reopen();
  }

  Future<void> _reopen() async {
    if (_busy) return;
    _busy = true;
    try {
      if (native) {
        session = null;
        notifyListeners();
        session = await AndroidCamera.start(front: _front, hd: hd);
        await _configureNative();
        return;
      }
      final old = controller;
      controller = null;
      notifyListeners();
      try {
        await old?.stopImageStream();
      } catch (_) {}
      await old?.dispose();
      await _open();
      await controller?.startImageStream(_onFrame);
    } catch (e) {
      error = tr.camRestartFailed('$e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void toggleHidden() {
    hidden = !hidden;
    _configureNative();
    notifyListeners();
  }

  /// Cached black JPEG per output size.
  final Map<(int, int), Uint8List> _black = {};

  Uint8List _blackFrame(int w, int h) =>
      _black.putIfAbsent((w, h), () => img.encodeJpg(img.Image(width: w, height: h), quality: 50));

  /// HD captures 1080p instead of 720p; reopens the camera if it is on.
  Future<void> setHd(bool v) async {
    settings.cameraHd = v;
    _black.clear();
    notifyListeners();
    if (active) await _reopen();
  }

  /// Takes effect at once, without reopening the camera.
  void setFps(int v) {
    settings.cameraFps = v;
    _configureNative();
    notifyListeners();
  }

  void setMirror(bool v) {
    settings.cameraMirror = v;
    _configureNative();
    notifyListeners();
  }

  void setLandscape(bool v) {
    settings.cameraLandscape = v;
    _black.clear();
    _configureNative();
    notifyListeners();
  }

  /// Rotates the picture 90° clockwise without turning the phone.
  void rotate() {
    settings.cameraRotation = extraRotation + 90;
    _configureNative();
    notifyListeners();
  }

  Future<void> _open() async {
    final c = CameraController(
      _cameras[_camIndex],
      hd ? ResolutionPreset.veryHigh : ResolutionPreset.high,
      enableAudio: false,
      fps: 30,
      imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
    );
    await c.initialize();
    // The stream ignores how the phone is held; keep the preview the same.
    try {
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } catch (_) {}
    controller = c;
  }

  /// Announces the stream on whichever link the camera is routed over.
  void _syncRoute() {
    if (!active) return;
    final t = connection.transportFor(Feature.camera);
    if (t == _transport) return;
    _transport = t;
    if (t != null) connection.sendVia(t, Msg.cameraStart);
    _configureNative();
    notifyListeners();
  }

  Transport? get transport => _transport;

  /// Full sensor resolution (720p standard, 1080p HD); only shrink anything
  /// larger than 1080p.
  int _downscale(int w, int h) {
    final long = w > h ? w : h;
    const target = 1920;
    var s = 1;
    while (long ~/ (s + 1) >= target) {
      s++;
    }
    return s;
  }

  /// Size of the frames the computer receives (after rotate + crop).
  (int, int) outputSize(int w, int h, int rotation) {
    final s = _downscale(w, h);
    var (rw, rh) = rotation % 180 == 0 ? (w ~/ s, h ~/ s) : (h ~/ s, w ~/ s);
    if (rw / rh > aspect) {
      rw = (rh * aspect).round();
    } else {
      rh = (rw / aspect).round();
    }
    return (rw & ~1, rh & ~1);
  }

  void _onFrame(CameraImage image) {
    if (_inFlight >= _maxInFlight || _transport == null) return;
    final now = DateTime.now();
    // Small tolerance so a 30 fps camera isn't throttled to 15 by jitter.
    if (now.difference(_lastSent).inMilliseconds < 1000 ~/ targetFps - 4) return;
    _lastSent = now;

    final cam = _cameras[_camIndex];
    final rotation = (cam.sensorOrientation + extraRotation) % 360;
    if (hidden) {
      // Keep the stream alive with black frames (at a low rate).
      _lastSent = now.add(const Duration(milliseconds: 150));
      final (w, h) = outputSize(image.width, image.height, rotation);
      connection.sendMedia(MediaKind.videoJpeg, _blackFrame(w, h), feature: Feature.camera);
      _framesThisSecond++;
      return;
    }
    final isBgra = image.format.group == ImageFormatGroup.bgra8888;
    final frame = RawFrame(
      width: image.width,
      height: image.height,
      isBgra: isBgra,
      // No copy: the platform channel serializes the bytes immediately.
      planes: [for (final p in image.planes) p.bytes],
      rowStrides: [for (final p in image.planes) p.bytesPerRow],
      uvPixelStride: isBgra
          ? 4
          : (image.planes.length > 1 ? image.planes[1].bytesPerPixel ?? 1 : 1),
      rotation: rotation,
      mirror: mirror,
      downscale: _downscale(image.width, image.height),
      quality: hd ? 78 : 72,
      aspect: aspect,
    );
    _inFlight++;
    final seq = ++_seq;
    NativeEncoder.encode(frame)
        .then((jpeg) {
          // Two frames encode in parallel; never send an older one after a newer one.
          if (seq < _lastSentSeq) return;
          _lastSentSeq = seq;
          connection.sendMedia(MediaKind.videoJpeg, jpeg, feature: Feature.camera);
          _framesThisSecond++;
        })
        .whenComplete(() => _inFlight--);
  }
}

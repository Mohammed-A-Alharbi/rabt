import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../../core/connection.dart';
import '../../core/storage.dart';
import '../../core/protocol.dart';
import '../../l10n/l10n.dart';

/// Streams the phone microphone to the computer as 16-bit PCM.
class MicService extends ChangeNotifier {
  MicService(this.connection, this.settings) {
    connection.addListener(_onConnection);
  }

  static const int sampleRate = 48000;

  final RabtConnection connection;
  final Settings settings;
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;

  bool active = false;
  bool muted = false;
  String? error;

  /// 0..1 input level for the meter.
  double level = 0;

  Future<void> toggle() => active ? stop() : start();

  bool _starting = false;

  Future<void> start() async {
    // A double tap must not open two recorder streams.
    if (active || _starting) return;
    _starting = true;
    try {
      await _start();
    } finally {
      _starting = false;
    }
  }

  Future<void> _start() async {
    error = null;
    if (!connection.isConnectedFor(Feature.microphone)) {
      error = tr.micNeedsConnection;
      notifyListeners();
      return;
    }
    if (!await _recorder.hasPermission()) {
      error = tr.micPermission;
      notifyListeners();
      return;
    }
    try {
      final stream = await _recorder.startStream(
        RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: sampleRate,
          numChannels: 1,
          echoCancel: settings.micEchoCancel,
          noiseSuppress: settings.micNoiseSuppress,
          autoGain: settings.micAutoGain,
        ),
      );
      _sub = stream.listen(_onChunk);
      active = true;
      _syncRoute();
    } catch (e) {
      error = tr.micStartFailed('$e');
    }
    notifyListeners();
  }

  Future<void> stop() async {
    if (!active) return;
    active = false;
    level = 0;
    await _sub?.cancel();
    _sub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    final t = _transport;
    if (t != null) connection.sendVia(t, Msg.audioStop);
    _transport = null;
    notifyListeners();
  }

  void toggleMute() {
    muted = !muted;
    notifyListeners();
  }

  int _meterTick = 0;

  void _onChunk(Uint8List chunk) {
    final data = muted ? Uint8List(chunk.length) : chunk;
    connection.sendMedia(MediaKind.audioPcm16, data, feature: Feature.microphone);
    // Update the meter ~10 times a second.
    if (++_meterTick % 5 == 0) {
      level = muted ? 0 : _rms(chunk);
      notifyListeners();
    }
  }

  static double _rms(Uint8List bytes) {
    final view = ByteData.sublistView(bytes);
    var sum = 0.0;
    final n = bytes.length ~/ 2;
    for (var i = 0; i < n; i++) {
      final s = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += s * s;
    }
    if (n == 0) return 0;
    // Map to a perceptual-ish 0..1 range.
    return (sqrt(sum / n) * 4).clamp(0.0, 1.0);
  }

  /// Link currently carrying the audio.
  Transport? _transport;

  /// Which link the audio goes over, or null when none is up.
  Transport? get transport => _transport;

  void _onConnection() => _syncRoute();

  /// (Re)announces the stream whenever its link changes: after a reconnect,
  /// when the user switches Wi-Fi/USB, or on fallback to the other link.
  void _syncRoute() {
    if (!active) return;
    final t = connection.transportFor(Feature.microphone);
    if (t == _transport) return;
    _transport = t;
    if (t != null) connection.sendVia(t, Msg.audioStart(sampleRate));
    notifyListeners();
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/connection.dart';
import 'core/discovery.dart';
import 'core/protocol.dart';
import 'core/storage.dart';
import 'core/target_os.dart';
import 'core/wifi_latency.dart';
import 'features/media/camera_service.dart';
import 'features/media/mic_service.dart';

/// App-wide services, created once in `main`.
class Services {
  Services._(
    this.storage,
    this.settings,
    this.connection,
    this.discovery,
    this.mic,
    this.camera,
    this.modifiers,
  );

  static late final Services instance;

  final Storage storage;
  final Settings settings;
  final RabtConnection connection;
  final Discovery discovery;
  final MicService mic;
  final CameraService camera;
  final ModifierState modifiers;

  static Future<void> init() async {
    final storage = await Storage.open();
    final settings = Settings(storage.prefs);
    final connection = RabtConnection(storage, settings);
    final discovery = Discovery(onBeacon: connection.onBeacon);
    instance = Services._(
      storage,
      settings,
      connection,
      discovery,
      MicService(connection, settings),
      CameraService(connection, settings),
      ModifierState(),
    );
    connection.addListener(instance.updateDiscovery);
    final s = instance;
    s.wifiLatency = WifiLatency(
      () => connection.wifi.isConnected,
      () => s.mic.active || s.camera.active,
    );
    connection.addListener(s.wifiLatency.update);
    s.mic.addListener(s.wifiLatency.update);
    s.camera.addListener(s.wifiLatency.update);
  }

  late final WifiLatency wifiLatency;

  int _pairScreens = 0;

  /// Pairing screens open now; they list nearby computers.
  void pairScreenOpen(bool open) {
    _pairScreens += open ? 1 : -1;
    updateDiscovery();
  }

  /// Listens for computers' network announcements only while they are
  /// useful: when pairing, or while a wanted link is still looking for its
  /// computer. Once connected the phone stops waking up for them.
  void updateDiscovery() {
    final c = connection;
    final needed =
        _pairScreens > 0 ||
        c.current == null ||
        c.links.values.any((l) => l.wanted && !l.isConnected);
    if (needed) {
      discovery.start();
    } else {
      discovery.stop();
    }
  }

  void haptic() {
    if (settings.haptics) HapticFeedback.selectionClick();
  }

  /// Sends a key combo, adding any modifiers toggled in the modifier bar.
  void sendCombo(KeyCombo combo) {
    final mods = {...combo.mods, ...modifiers.consume()};
    connection.send(Msg.key(combo.key, mods: mods));
    haptic();
  }
}

/// Sticky modifiers: tap = applies to the next key or click, long-press =
/// locked until tapped again.
class ModifierState extends ChangeNotifier {
  final Set<Modifier> _oneShot = {};
  final Set<Modifier> _locked = {};

  bool isActive(Modifier m) => _oneShot.contains(m) || _locked.contains(m);
  bool isLocked(Modifier m) => _locked.contains(m);
  bool get any => _oneShot.isNotEmpty || _locked.isNotEmpty;

  void tap(Modifier m) {
    if (_locked.remove(m) || _oneShot.remove(m)) {
      // turned off
    } else {
      _oneShot.add(m);
    }
    notifyListeners();
  }

  void lock(Modifier m) {
    _oneShot.remove(m);
    _locked.add(m);
    notifyListeners();
  }

  /// Returns active modifiers and clears the one-shot ones.
  Set<Modifier> consume() {
    final all = {..._oneShot, ..._locked};
    if (_oneShot.isNotEmpty) {
      _oneShot.clear();
      notifyListeners();
    }
    return all;
  }

  /// Peek without consuming (for clicks while dragging, etc.).
  Set<Modifier> get active => {..._oneShot, ..._locked};

  void reset() {
    _oneShot.clear();
    _locked.clear();
    notifyListeners();
  }
}

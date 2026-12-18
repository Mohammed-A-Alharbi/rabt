import 'package:flutter/material.dart' show Locale, ThemeMode;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'routing.dart';
import 'target_os.dart';

/// A computer this phone has paired with.
class SavedComputer {
  SavedComputer({
    required this.fingerprint,
    required this.name,
    required this.hosts,
    required this.port,
    required this.token,
    required this.os,
    this.lastHost,
  });

  /// SHA-256 of the computer's TLS certificate (hex). Identity of the PC.
  final String fingerprint;
  String name;
  List<String> hosts;
  int port;
  String token;
  TargetOs os;
  String? lastHost;

  Map<String, Object?> toJson() => {
    'fp': fingerprint,
    'name': name,
    'hosts': hosts,
    'port': port,
    'token': token,
    'os': os.name,
    'last_host': lastHost,
  };

  static SavedComputer fromJson(Map<String, Object?> j) => SavedComputer(
    fingerprint: j['fp'] as String,
    name: j['name'] as String? ?? 'Computer',
    hosts: [for (final h in (j['hosts'] as List? ?? const [])) h as String],
    port: j['port'] as int? ?? 47800,
    token: j['token'] as String,
    os: TargetOs.parse(j['os'] as String?),
    lastHost: j['last_host'] as String?,
  );
}

/// User preferences.
enum TextSize {
  small(0.88),
  medium(1.0),
  large(1.15),
  extraLarge(1.3);

  const TextSize(this.factor);
  final double factor;

  static TextSize parse(String? s) =>
      TextSize.values.firstWhere((t) => t.name == s, orElse: () => TextSize.medium);
}

class Settings extends ChangeNotifier {
  Settings(this._prefs);

  final SharedPreferences _prefs;

  double get pointerSpeed => _prefs.getDouble('pointer_speed') ?? 1.0;
  set pointerSpeed(double v) => _set(() => _prefs.setDouble('pointer_speed', v));

  double get scrollSpeed => _prefs.getDouble('scroll_speed') ?? 1.0;
  set scrollSpeed(double v) => _set(() => _prefs.setDouble('scroll_speed', v));

  /// Natural scrolling = content follows the fingers (like a phone).
  bool get naturalScroll => _prefs.getBool('natural_scroll') ?? true;
  set naturalScroll(bool v) => _set(() => _prefs.setBool('natural_scroll', v));

  bool get haptics => _prefs.getBool('haptics') ?? true;
  set haptics(bool v) => _set(() => _prefs.setBool('haptics', v));

  bool get keepScreenOn => _prefs.getBool('keep_screen_on') ?? true;
  set keepScreenOn(bool v) => _set(() => _prefs.setBool('keep_screen_on', v));

  bool get tapToClick => _prefs.getBool('tap_to_click') ?? true;
  set tapToClick(bool v) => _set(() => _prefs.setBool('tap_to_click', v));

  /// App text size. One factor scales every style, so titles keep their
  /// ratio to body text.
  TextSize get textSize => TextSize.parse(_prefs.getString('text_size'));
  set textSize(TextSize v) => _set(() => _prefs.setString('text_size', v.name));

  /// Light, dark, or follow the phone.
  ThemeMode get themeMode => switch (_prefs.getString('theme')) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  set themeMode(ThemeMode v) => _set(() => _prefs.setString('theme', v.name));

  /// UI language: null follows the phone, otherwise 'en' or 'ar'.
  Locale? get locale => switch (_prefs.getString('language')) {
    'en' => const Locale('en'),
    'ar' => const Locale('ar'),
    _ => null,
  };
  set locale(Locale? v) => _set(
    () => v == null ? _prefs.remove('language') : _prefs.setString('language', v.languageCode),
  );

  // ---- Keyboard
  /// Open the phone keyboard as soon as the Keyboard screen opens.
  bool get keyboardAutoOpen => _prefs.getBool('keyboard_auto_open') ?? false;
  set keyboardAutoOpen(bool v) => _set(() => _prefs.setBool('keyboard_auto_open', v));

  // ---- Camera
  /// Output shape: landscape (16:9, like a webcam) or portrait (9:16).
  bool get cameraLandscape => _prefs.getBool('camera_landscape') ?? true;
  set cameraLandscape(bool v) => _set(() => _prefs.setBool('camera_landscape', v));

  /// Extra rotation of the output, in degrees (0, 90, 180, 270).
  int get cameraRotation => _prefs.getInt('camera_rotation') ?? 0;
  set cameraRotation(int v) => _set(() => _prefs.setInt('camera_rotation', v % 360));

  bool get cameraHd => _prefs.getBool('camera_hd') ?? true;
  set cameraHd(bool v) => _set(() => _prefs.setBool('camera_hd', v));

  /// Frames per second sent to the computer: 15, 24 or 30. Fewer frames
  /// keep video smooth on a slow link or a busy phone.
  int get cameraFps => _prefs.getInt('camera_fps') ?? 30;
  set cameraFps(int v) => _set(() => _prefs.setInt('camera_fps', v));

  bool get cameraMirror => _prefs.getBool('camera_mirror') ?? false;
  set cameraMirror(bool v) => _set(() => _prefs.setBool('camera_mirror', v));

  // ---- Microphone
  bool get micNoiseSuppress => _prefs.getBool('mic_noise') ?? true;
  set micNoiseSuppress(bool v) => _set(() => _prefs.setBool('mic_noise', v));

  bool get micEchoCancel => _prefs.getBool('mic_echo') ?? true;
  set micEchoCancel(bool v) => _set(() => _prefs.setBool('mic_echo', v));

  bool get micAutoGain => _prefs.getBool('mic_gain') ?? true;
  set micAutoGain(bool v) => _set(() => _prefs.setBool('mic_gain', v));

  /// Which link each feature uses (Auto / Wi-Fi / USB).
  LinkRoute route(Feature f) => LinkRoute.parse(_prefs.getString('route_${f.name}'));
  void setRoute(Feature f, LinkRoute r) => _set(() => _prefs.setString('route_${f.name}', r.name));

  /// Restores every preference to its default. Paired computers, this
  /// phone's identity and custom buttons are kept.
  Future<void> resetToDefaults() async {
    const keys = [
      'pointer_speed',
      'scroll_speed',
      'natural_scroll',
      'haptics',
      'keep_screen_on',
      'tap_to_click',
      'text_size',
      'theme',
      'language',
      'keyboard_auto_open',
      'camera_landscape',
      'camera_rotation',
      'camera_hd',
      'camera_mirror',
      'camera_fps',
      'mic_noise',
      'mic_echo',
      'mic_gain',
    ];
    for (final k in [...keys, ..._prefs.getKeys().where((k) => k.startsWith('route_'))]) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  void _set(Future<bool> Function() write) {
    write();
    notifyListeners();
  }
}

class Storage {
  Storage._(this.prefs, this.deviceId, this.deviceName);

  final SharedPreferences prefs;
  final String deviceId;
  final String deviceName;

  static Future<Storage> open() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('device_id');
    if (id == null) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('device_id', id);
    }
    return Storage._(prefs, id, await _deviceName());
  }

  static Future<String> _deviceName() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        return '${a.manufacturer} ${a.model}'.trim();
      }
      if (Platform.isIOS) {
        final i = await info.iosInfo;
        return i.name.isNotEmpty ? i.name : i.model;
      }
    } catch (_) {}
    return 'Phone';
  }

  static String get platform => Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : 'other');

  List<SavedComputer> loadComputers() {
    final raw = prefs.getString('computers');
    if (raw == null) return [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          SavedComputer.fromJson((j as Map).cast<String, Object?>()),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> saveComputers(List<SavedComputer> list) =>
      prefs.setString('computers', jsonEncode([for (final c in list) c.toJson()]));

  String? get lastFingerprint => prefs.getString('last_fp');
  set lastFingerprint(String? fp) =>
      fp == null ? prefs.remove('last_fp') : prefs.setString('last_fp', fp);

  /// Links (Wi-Fi / USB) to reopen on launch.
  Set<Transport> get enabledLinks {
    final raw = prefs.getStringList('enabled_links');
    if (raw == null) return {Transport.wifi};
    return {for (final n in raw) ...Transport.values.where((t) => t.name == n)};
  }

  set enabledLinks(Set<Transport> v) =>
      prefs.setStringList('enabled_links', [for (final t in v) t.name]);

  List<CustomButton> customButtons(TargetOs os) {
    final raw = prefs.getString('buttons_${os.name}');
    if (raw == null) return os.defaultButtons;
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          CustomButton.fromJson((j as Map).cast<String, Object?>()),
      ];
    } catch (_) {
      return os.defaultButtons;
    }
  }

  Future<void> saveCustomButtons(TargetOs os, List<CustomButton> list) =>
      prefs.setString('buttons_${os.name}', jsonEncode([for (final b in list) b.toJson()]));
}

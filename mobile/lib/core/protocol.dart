/// Wire protocol shared with Rabt Desktop. See `docs/protocol.md`.
library;

const int protocolVersion = 1;
const int defaultPort = 47800;
const int discoveryPort = 47801;

/// First byte of a binary WebSocket frame.
abstract final class MediaKind {
  static const int audioPcm16 = 1;
  static const int videoJpeg = 2;
}

enum Modifier {
  ctrl,
  shift,
  alt,

  /// Windows key on Windows, Command on macOS, Super on Linux.
  meta,
}

enum MouseButton { left, right, middle }

enum PressAction { click, down, up }

/// Builders for control messages (JSON objects tagged with `t`).
abstract final class Msg {
  static Map<String, Object?> hello({
    required String deviceId,
    required String name,
    required String platform,
    String? token,
    String? code,
    String? via,
  }) => {
    't': 'hello',
    'v': protocolVersion,
    'device_id': deviceId,
    'name': name,
    'platform': platform,
    'token': ?token,
    'code': ?code,
    'via': ?via,
  };

  static Map<String, Object?> move(int dx, int dy) => {'t': 'move', 'dx': dx, 'dy': dy};

  static Map<String, Object?> button(
    MouseButton b, {
    PressAction action = PressAction.click,
    Iterable<Modifier> mods = const [],
  }) => {
    't': 'button',
    'b': b.name,
    'action': action.name,
    if (mods.isNotEmpty) 'mods': [for (final m in mods) m.name],
  };

  /// Positive [dy] scrolls down, positive [dx] scrolls right (wheel notches).
  static Map<String, Object?> scroll({int dx = 0, int dy = 0}) => {
    't': 'scroll',
    'dx': dx,
    'dy': dy,
  };

  static Map<String, Object?> key(
    String k, {
    Iterable<Modifier> mods = const [],
    PressAction action = PressAction.click,
  }) => {
    't': 'key',
    'k': k,
    'action': action.name,
    if (mods.isNotEmpty) 'mods': [for (final m in mods) m.name],
  };

  static Map<String, Object?> text(String s) => {'t': 'text', 's': s};

  static Map<String, Object?> ping(int ts, int? rtt) => {'t': 'ping', 'ts': ts, 'rtt': ?rtt};

  static Map<String, Object?> audioStart(int rate) => {'t': 'audio_start', 'rate': rate, 'ch': 1};

  static const Map<String, Object?> audioStop = {'t': 'audio_stop'};
  static const Map<String, Object?> cameraStart = {'t': 'camera_start'};
  static const Map<String, Object?> cameraStop = {'t': 'camera_stop'};
  static const Map<String, Object?> bye = {'t': 'bye'};
}

/// A pairing link read from the desktop's QR code:
/// `rabt://pair?v=1&n=NAME&h=IP1,IP2&p=PORT&fp=SHA256&c=CODE`
class PairingLink {
  PairingLink({
    required this.name,
    required this.hosts,
    required this.port,
    required this.fingerprint,
    required this.code,
  });

  final String name;
  final List<String> hosts;
  final int port;
  final String fingerprint;
  final String code;

  static PairingLink? tryParse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'rabt' || uri.host != 'pair') return null;
    final q = uri.queryParameters;
    final fp = q['fp'] ?? '';
    final code = q['c'] ?? '';
    final hosts = (q['h'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (fp.length != 64 || code.length != 6 || hosts.isEmpty) return null;
    return PairingLink(
      name: q['n'] ?? 'Computer',
      hosts: hosts,
      port: int.tryParse(q['p'] ?? '') ?? defaultPort,
      fingerprint: fp.toLowerCase(),
      code: code,
    );
  }
}

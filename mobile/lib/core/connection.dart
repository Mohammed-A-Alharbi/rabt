import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'protocol.dart';
import 'routing.dart';
import 'storage.dart';
import 'target_os.dart';
import 'usb_net.dart';
import '../l10n/l10n.dart';

export 'routing.dart';

enum LinkState { disconnected, connecting, connected }

/// The user-facing text for an error the computer sent. Known codes are
/// shown in the app's language; anything else keeps the computer's text.
String serverErrorText(String code, String? message) => switch (code) {
  'version' => tr.errVersion,
  'denied' => tr.errDenied,
  'not_trusted' => tr.errNotTrusted,
  'pair_required' => tr.errPairRequired,
  'locked' => tr.errLocked,
  'bad_code' => tr.errBadCode,
  'busy' => tr.errBusy,
  'revoked' => tr.errRevoked,
  _ => message ?? tr.errGeneric,
};

class RabtError implements Exception {
  RabtError(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Manages the session with one computer over up to two simultaneous links
/// (Wi-Fi and USB), and routes each feature over the link the user chose.
///
/// Security model: the desktop has a self-signed certificate. The phone
/// pins its SHA-256 fingerprint (from the QR code, or trust-on-first-use
/// for manual pairing), then proves it is trusted with a per-device token.
/// Every link is authenticated independently.
class RabtConnection extends ChangeNotifier {
  RabtConnection(this.storage, this.settings) : computers = storage.loadComputers() {
    links = {for (final t in Transport.values) t: Link._(this, t)};
    settings.addListener(notifyListeners);
  }

  final Storage storage;
  final Settings settings;
  final List<SavedComputer> computers;
  late final Map<Transport, Link> links;

  SavedComputer? current;
  String? lastError;
  bool? audioSinkOk;
  String? audioSink;

  /// Ticks when a link's latency reading changes. Kept apart from the main
  /// notifier so a reading every 2 s only redraws the latency labels, not
  /// every screen listening to the connection.
  final ValueNotifier<int> latency = ValueNotifier(0);

  /// Hosts seen in discovery beacons, keyed by fingerprint prefix.
  final Map<String, String> discoveredHosts = {};

  /// Every address each computer's beacons came from, with when: a computer
  /// can be on Wi-Fi and on the USB cable network at the same time.
  final Map<String, Map<String, DateTime>> _beaconAddrs = {};
  DateTime _lastScan = DateTime(2000);

  /// USB works through the cable network (USB tethering / Personal Hotspot),
  /// and on Android also through adb.
  static bool get usbSupported => Platform.isAndroid || Platform.isIOS;

  Link get wifi => links[Transport.wifi]!;
  Link get usb => links[Transport.usb]!;

  TargetOs get os => current?.os ?? TargetOs.windows;

  /// True when at least one link is up.
  bool get isConnected => links.values.any((l) => l.isConnected);

  LinkState get state {
    if (isConnected) return LinkState.connected;
    if (links.values.any((l) => l.state == LinkState.connecting)) return LinkState.connecting;
    return LinkState.disconnected;
  }

  /// The link a feature's traffic currently goes over, or null if none is up.
  /// Falls back to any connected link so features keep working when the
  /// preferred one drops.
  Transport? transportFor(Feature f) {
    final route = settings.route(f);
    final preferred = switch (route) {
      LinkRoute.usb => [Transport.usb, Transport.wifi],
      LinkRoute.wifi => [Transport.wifi, Transport.usb],
      LinkRoute.auto => [Transport.usb, Transport.wifi],
    };
    for (final t in preferred) {
      if (links[t]!.isConnected) return t;
    }
    return null;
  }

  bool isConnectedFor(Feature f) => transportFor(f) != null;

  /// True when a feature runs on a link other than the one the user chose.
  bool isFallback(Feature f) {
    final t = transportFor(f);
    final r = settings.route(f);
    return t != null && r != LinkRoute.auto && t.name != r.name;
  }

  // Convenience for the touchpad/keyboard (the most common feature).
  Transport get transport => transportFor(Feature.input) ?? Transport.wifi;
  String? get host => links[transport]!.host;
  int? get rttMs => links[transport]!.rttMs;

  // ------------------------------------------------------------ public API

  /// Pair using the data from the desktop's QR code.
  Future<void> pairWithLink(PairingLink link) => _pair(
    hosts: link.hosts,
    port: link.port,
    code: link.code,
    verify: (fp) => fp == link.fingerprint,
  );

  /// Pair by typing the address and code. If [fingerprintPrefix] is known
  /// (from a discovery beacon) the certificate must match it; otherwise the
  /// certificate is trusted on first use and pinned from then on.
  Future<void> pairManually({
    required String host,
    int port = defaultPort,
    required String code,
    String? fingerprintPrefix,
  }) async => _pair(
    hosts: host == '127.0.0.1' ? await _usbHosts(null, port) : [host],
    port: port,
    code: code,
    verify: (fp) => fingerprintPrefix == null || fp.startsWith(fingerprintPrefix),
  );

  /// Opens the given link to a paired computer. The other link is kept, so
  /// Wi-Fi and USB can be used at the same time.
  Future<void> connect(SavedComputer c, {Transport via = Transport.wifi}) async {
    if (current?.fingerprint != c.fingerprint) {
      await disconnect();
      current = c;
      storage.lastFingerprint = c.fingerprint;
    }
    await links[via]!.start();
  }

  /// Opens a link to the current (or last used) computer.
  Future<void> connectVia(Transport t) async {
    final c = current ?? _lastComputer;
    if (c != null) await connect(c, via: t);
  }

  Future<void> disconnectVia(Transport t) => links[t]!.stop();

  /// Reopens the links that were in use last time.
  Future<void> resume() async {
    final c = current ?? _lastComputer;
    if (c == null) return;
    current ??= c;
    final wanted = storage.enabledLinks;
    // In parallel: USB must not wait behind an unreachable Wi-Fi link.
    await Future.wait([
      for (final t in Transport.values)
        if (wanted.contains(t) && (t != Transport.usb || usbSupported) && !links[t]!.isConnected)
          links[t]!.start(),
    ]);
  }

  Future<void> disconnect() async {
    for (final l in links.values) {
      await l.stop(remember: false);
    }
    storage.enabledLinks = {};
    notifyListeners();
  }

  Future<void> forget(SavedComputer c) async {
    if (current?.fingerprint == c.fingerprint) {
      await disconnect();
      current = null;
      storage.lastFingerprint = null;
    }
    computers.removeWhere((x) => x.fingerprint == c.fingerprint);
    await storage.saveComputers(computers);
    notifyListeners();
  }

  /// Sends a control message over the link chosen for [feature].
  void send(Map<String, Object?> msg, {Feature feature = Feature.input}) {
    final t = transportFor(feature);
    if (t != null) links[t]!.send(msg);
  }

  /// Sends a control message over one specific link.
  void sendVia(Transport t, Map<String, Object?> msg) => links[t]!.send(msg);

  void sendMedia(int kind, Uint8List payload, {required Feature feature}) {
    final t = transportFor(feature);
    if (t == null) return;
    final frame = Uint8List(payload.length + 1)
      ..[0] = kind
      ..setRange(1, payload.length + 1, payload);
    links[t]!._ws?.add(frame);
  }

  void _changed() => notifyListeners();

  /// Called by discovery when a beacon arrives.
  void onBeacon(String fpPrefix, String address) {
    discoveredHosts[fpPrefix] = address;
    (_beaconAddrs[fpPrefix] ??= {})[address] = DateTime.now();
  }

  /// Where to look for the computer over the cable: `adb reverse` (Android
  /// developers), then the USB tethering / Personal Hotspot network.
  Future<List<String>> _usbHosts(SavedComputer? c, int port) async {
    final cable = await UsbNet.localAddresses();
    if (cable.isEmpty) return const ['127.0.0.1'];
    final fresh = DateTime.now().subtract(const Duration(seconds: 10));
    final beacons = c == null
        ? _beaconAddrs.values.expand((m) => m.entries)
        : (_beaconAddrs[c.fingerprint.substring(0, 16)] ?? const {}).entries;
    final found = <String>{
      for (final e in beacons)
        if (e.value.isAfter(fresh)) e.key,
      ...?c?.hosts,
      ?c?.lastHost,
    }.where((h) => UsbNet.onCable(h, cable)).toList();
    if (found.isEmpty && DateTime.now().difference(_lastScan).inSeconds >= 15) {
      _lastScan = DateTime.now();
      found.addAll(await UsbNet.scan(cable, port));
    }
    return ['127.0.0.1', ...found];
  }

  // ------------------------------------------------------------ internals

  SavedComputer? get _lastComputer {
    final fp = storage.lastFingerprint;
    return computers.where((c) => c.fingerprint == fp).firstOrNull ?? computers.firstOrNull;
  }

  void _rememberLinks() {
    storage.enabledLinks = {
      for (final l in links.values)
        if (l.wanted) l.transport,
    };
  }

  Future<void> _pair({
    required List<String> hosts,
    required int port,
    required String code,
    required bool Function(String fp) verify,
  }) async {
    lastError = null;
    final cable = await UsbNet.localAddresses();
    final transport = hosts.every((h) => h == '127.0.0.1' || UsbNet.onCable(h, cable))
        ? Transport.usb
        : Transport.wifi;
    final link = links[transport]!;
    await link.stop(remember: false);
    link._setState(LinkState.connecting);
    try {
      final opened = await _openAny(hosts, port, verify);
      final welcome = await _handshake(opened, code: code, via: transport);
      final token = welcome['token'] as String?;
      if (token == null) throw RabtError('protocol', tr.errNoToken);
      if (current != null && current!.fingerprint != opened.fingerprint) {
        await disconnect(); // switching to a different computer
      }
      final previous = computers.where((c) => c.fingerprint == opened.fingerprint).firstOrNull;
      computers.removeWhere((c) => c.fingerprint == opened.fingerprint);
      final c = SavedComputer(
        fingerprint: opened.fingerprint,
        name: welcome['name'] as String? ?? 'Computer',
        // Keep known Wi-Fi addresses when pairing over USB, and vice versa.
        hosts: {...hosts, ...?previous?.hosts}.where((h) => h != '127.0.0.1').toList(),
        port: port,
        token: token,
        os: TargetOs.parse(welcome['os'] as String?),
        lastHost: transport == Transport.wifi ? opened.host : previous?.lastHost,
      );
      computers.insert(0, c);
      await storage.saveComputers(computers);
      storage.lastFingerprint = c.fingerprint;
      current = c;
      link.wanted = true;
      _rememberLinks();
      link._attach(opened);
    } catch (e) {
      lastError = e.toString();
      link.error = lastError;
      link._setState(LinkState.disconnected);
      rethrow;
    }
  }

  /// Opens TLS+WebSocket to the first host that answers with an acceptable
  /// certificate. The pairing code is only sent after this, to one host.
  Future<_Opened> _openAny(List<String> hosts, int port, bool Function(String fp) verify) async {
    if (hosts.isEmpty) throw RabtError('no_host', tr.errNoHost);
    final done = Completer<_Opened>();
    var failures = 0;
    Object? lastErr;
    for (final h in hosts) {
      _open(h, port, verify).then(
        (o) {
          if (done.isCompleted) {
            o.ws.close();
          } else {
            done.complete(o);
          }
        },
        onError: (Object e) {
          lastErr = e;
          if (++failures == hosts.length && !done.isCompleted) done.completeError(e);
        },
      );
    }
    return done.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => throw lastErr ?? TimeoutException('connect'),
    );
  }

  Future<_Opened> _open(String host, int port, bool Function(String fp) verify) async {
    String? seen;
    // No public CAs are trusted: every certificate goes through the
    // fingerprint check below.
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 4)
      ..badCertificateCallback = (cert, _, _) {
        final fp = sha256.convert(cert.der).toString();
        seen = fp;
        return verify(fp);
      };
    final ws = await WebSocket.connect(
      'wss://${host.contains(':') ? '[$host]' : host}:$port',
      customClient: client,
      compression: CompressionOptions.compressionOff,
    ).timeout(const Duration(seconds: 6));
    if (seen == null) {
      await ws.close();
      throw RabtError('tls', tr.errTls);
    }
    return _Opened(ws, host, seen!);
  }

  Future<Map<String, Object?>> _handshake(
    _Opened o, {
    String? token,
    String? code,
    required Transport via,
  }) async {
    final reply = Completer<Map<String, Object?>>();
    o.onData = (data) {
      if (data is String && !reply.isCompleted) {
        reply.complete((jsonDecode(data) as Map).cast<String, Object?>());
      }
    };
    o.onDone = () {
      if (!reply.isCompleted) {
        reply.completeError(RabtError('closed', tr.errClosed));
      }
    };
    o.ws.add(
      jsonEncode(
        Msg.hello(
          deviceId: storage.deviceId,
          name: storage.deviceName,
          platform: Storage.platform,
          token: token,
          code: code,
          via: via.name,
        ),
      ),
    );
    // A new pairing waits for the person at the computer to click "Allow".
    final Map<String, Object?> m;
    try {
      m = await reply.future.timeout(Duration(seconds: code != null ? 75 : 6));
    } catch (_) {
      await o.ws.close();
      rethrow;
    }
    if (m['t'] == 'error') {
      await o.ws.close();
      final code = m['code'] as String? ?? 'error';
      throw RabtError(code, serverErrorText(code, m['message'] as String?));
    }
    if (m['t'] != 'welcome') {
      await o.ws.close();
      throw RabtError('protocol', tr.errUnexpectedReply);
    }
    return m;
  }
}

/// One authenticated connection to the computer (over Wi-Fi or USB), with
/// its own reconnect loop and latency measurement.
class Link {
  Link._(this._owner, this.transport);

  final RabtConnection _owner;
  final Transport transport;

  LinkState state = LinkState.disconnected;
  String? host;
  int? rttMs;
  String? error;

  /// The user wants this link up; it reconnects by itself while true.
  bool wanted = false;

  WebSocket? _ws;
  Timer? _pingTimer;
  Timer? _retryTimer;
  int _attempt = 0;
  int _generation = 0;
  DateTime _lastPong = DateTime.now();

  /// Monotonic microsecond clock for round-trip times (not wall time, which
  /// can jump).
  static final Stopwatch _clock = Stopwatch()..start();

  /// Latency-test pings waiting for their pong, by timestamp.
  final Map<int, Completer<int>> _probes = {};

  bool get isConnected => state == LinkState.connected;

  Future<void> start() async {
    wanted = true;
    _owner._rememberLinks();
    _attempt = 0;
    _cancelRetry();
    if (isConnected || state == LinkState.connecting) return;
    await _reconnect();
  }

  Future<void> stop({bool remember = true}) async {
    wanted = false;
    _generation++;
    if (remember) _owner._rememberLinks();
    _cancelRetry();
    send(Msg.bye);
    await _closeSocket();
    _setState(LinkState.disconnected);
  }

  void send(Map<String, Object?> msg) {
    final ws = _ws;
    if (ws == null || !isConnected) return;
    ws.add(jsonEncode(msg));
  }

  Future<void> _reconnect() async {
    final c = _owner.current;
    if (c == null || !wanted) return;
    final gen = ++_generation;
    error = null;
    _setState(LinkState.connecting);
    final discovered = _owner.discoveredHosts[c.fingerprint.substring(0, 16)];
    final cable = await UsbNet.localAddresses();
    final hosts = transport == Transport.usb
        ? await _owner._usbHosts(c, c.port)
        : {
            ?c.lastHost,
            ?discovered,
            ...c.hosts,
          }.where((h) => h != '127.0.0.1' && !UsbNet.onCable(h, cable)).toList();
    // Still the newest attempt, still wanted, still the same computer?
    bool stale() => gen != _generation || !wanted || _owner.current?.fingerprint != c.fingerprint;
    _Opened? opened;
    try {
      opened = await _owner._openAny(hosts, c.port, (fp) => fp == c.fingerprint);
      if (stale()) {
        await opened.ws.close();
        return;
      }
      final welcome = await _owner._handshake(opened, token: c.token, via: transport);
      if (stale()) {
        await opened.ws.close();
        return;
      }
      c.os = TargetOs.parse(welcome['os'] as String?);
      c.name = welcome['name'] as String? ?? c.name;
      if (transport == Transport.wifi) c.lastHost = opened.host;
      _attempt = 0;
      _attach(opened);
      opened = null; // owned by the link now
      await _owner.storage.saveComputers(_owner.computers);
    } on RabtError catch (e) {
      if (gen != _generation) return;
      error = e.message;
      _owner.lastError = e.message;
      if (e.code == 'not_trusted') wanted = false;
      _setState(LinkState.disconnected);
      _scheduleRetry();
    } catch (e) {
      if (gen != _generation) return;
      error = _friendly(e);
      _owner.lastError = error;
      _setState(LinkState.disconnected);
      _scheduleRetry();
    } finally {
      // A socket that never got attached must not stay open.
      if (opened != null) unawaited(opened.ws.close());
    }
  }

  String _friendly(Object e) {
    if (e is TimeoutException || e is SocketException) {
      return transport == Transport.usb ? tr.errNoUsb : tr.errUnreachable;
    }
    if (e is HandshakeException) return tr.errIdentityMismatch;
    return e.toString();
  }

  void _scheduleRetry() {
    if (!wanted) return;
    _cancelRetry();
    final secs = [1, 2, 3, 5, 8, 10][_attempt.clamp(0, 5)];
    _attempt++;
    _retryTimer = Timer(Duration(seconds: secs), _reconnect);
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _attach(_Opened o) {
    final ws = o.ws;
    _ws = ws;
    host = o.host;
    rttMs = null;
    error = null;
    _lastPong = DateTime.now();
    o.onData = _onMessage;
    o.onDone = () => _onClosed(ws);
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 2), (_) => _ping());
    _setState(LinkState.connected);
    _ping();
  }

  void _ping() {
    if (DateTime.now().difference(_lastPong) > const Duration(seconds: 7)) {
      // Link is dead even if the socket has not noticed yet.
      _ws?.close();
      return;
    }
    send(Msg.ping(_clock.elapsedMicroseconds, rttMs));
  }

  /// Measures round-trip time precisely: [count] pings, [gap] apart, on
  /// this link. Returns each round trip in microseconds; lost pings are
  /// left out (the caller compares the length with [count]).
  Future<List<int>> measureRtt({
    int count = 200,
    Duration gap = const Duration(milliseconds: 20),
  }) async {
    final waits = <Future<int?>>[];
    for (var i = 0; i < count && isConnected; i++) {
      final ts = _clock.elapsedMicroseconds;
      final c = Completer<int>();
      _probes[ts] = c;
      send(Msg.ping(ts, null));
      waits.add(
        c.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            _probes.remove(ts);
            return -1;
          },
        ),
      );
      await Future<void>.delayed(gap);
    }
    final all = await Future.wait(waits);
    return [
      for (final us in all)
        if (us != null && us >= 0) us,
    ];
  }

  void _onMessage(dynamic data) {
    if (data is! String) return;
    final m = (jsonDecode(data) as Map).cast<String, Object?>();
    switch (m['t']) {
      case 'pong':
        _lastPong = DateTime.now();
        final ts = m['ts'] as int? ?? 0;
        final us = _clock.elapsedMicroseconds - ts;
        final probe = _probes.remove(ts);
        if (probe != null) {
          probe.complete(us);
          return;
        }
        final ms = (us / 1000).round();
        // Redraw only for a visible change, not for every bit of jitter.
        final shown = rttMs;
        if (shown == null || (ms - shown).abs() >= max(2, shown ~/ 5)) {
          rttMs = ms;
          _owner.latency.value++;
        }
      case 'hosts':
        // The computer's Wi-Fi addresses (sent on every connection). With
        // enable_wifi, "Connect via Wi-Fi" was clicked on the computer.
        final c = _owner.current;
        if (c != null) {
          final hosts = [
            for (final h in (m['hosts'] as List? ?? const []))
              if (h is String && h != '127.0.0.1') h,
          ];
          if (hosts.isNotEmpty) {
            // The computer's current addresses replace old ones (DHCP
            // changes would otherwise make the list grow forever).
            c.hosts = hosts.take(8).toList();
            c.port = (m['port'] as int?) ?? c.port;
            _owner.storage.saveComputers(_owner.computers);
          }
          if (m['enable_wifi'] == true) _owner.connectVia(Transport.wifi);
        }
      case 'audio_status':
        _owner.audioSinkOk = m['ok'] as bool?;
        _owner.audioSink = m['sink'] as String?;
        _owner._changed();
      case 'error':
        error = serverErrorText(m['code'] as String? ?? 'error', m['message'] as String?);
        _owner.lastError = error;
        // "Disconnect" clicked on the computer: don't reconnect this link.
        if (m['code'] == 'revoked') {
          wanted = false;
          _owner._rememberLinks();
        }
        _owner._changed();
    }
  }

  void _onClosed(WebSocket ws) {
    if (!identical(ws, _ws)) return;
    _ws = null;
    _pingTimer?.cancel();
    _setState(LinkState.disconnected);
    _scheduleRetry();
  }

  Future<void> _closeSocket() async {
    _pingTimer?.cancel();
    final ws = _ws;
    _ws = null;
    if (ws != null) {
      try {
        await ws.close().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
  }

  void _setState(LinkState s) {
    state = s;
    _owner._changed();
  }
}

/// An open, verified socket. One subscription for its whole life (a
/// WebSocket can only be listened to once); handlers are swapped from the
/// handshake to the session.
class _Opened {
  _Opened(this.ws, this.host, this.fingerprint) {
    ws.listen(
      (d) => onData(d),
      onDone: () => onDone(),
      onError: (_) => onDone(),
      cancelOnError: true,
    );
  }

  final WebSocket ws;
  final String host;
  final String fingerprint;
  void Function(dynamic data) onData = _ignore;
  void Function() onDone = _noop;

  static void _ignore(dynamic _) {}
  static void _noop() {}
}

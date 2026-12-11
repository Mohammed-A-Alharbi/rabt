import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'protocol.dart';
import 'target_os.dart';

class DiscoveredComputer {
  DiscoveredComputer({
    required this.name,
    required this.os,
    required this.address,
    required this.port,
    required this.fingerprintPrefix,
    required this.seen,
  });

  final String name;
  final TargetOs os;
  final String address;
  final int port;
  final String fingerprintPrefix;
  final DateTime seen;
}

/// Listens for the beacons Rabt Desktop broadcasts on the local network.
///
/// Note: on iOS, receiving broadcasts requires the multicast networking
/// entitlement. Without it the list stays empty and QR pairing is used.
class Discovery extends ChangeNotifier {
  Discovery({this.onBeacon});

  final void Function(String fpPrefix, String address)? onBeacon;
  final Map<String, DiscoveredComputer> _found = {};
  RawDatagramSocket? _socket;
  Timer? _prune;

  /// What the caller asked for last. Binding is async, so a stop() can
  /// arrive while start() is still binding; this makes the latest call win.
  bool _wanted = false;
  bool _binding = false;

  List<DiscoveredComputer> get computers =>
      _found.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  Future<void> start() async {
    _wanted = true;
    if (_socket != null || _binding) return;
    _binding = true;
    try {
      final s = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _binding = false;
      if (!_wanted) {
        s.close(); // stopped while binding
        return;
      }
      s.broadcastEnabled = true;
      _socket = s;
      s.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = s.receive();
        if (dg != null) _handle(dg);
      });
      _prune = Timer.periodic(const Duration(seconds: 2), (_) {
        final cutoff = DateTime.now().subtract(const Duration(seconds: 5));
        final before = _found.length;
        _found.removeWhere((_, c) => c.seen.isBefore(cutoff));
        if (_found.length != before) notifyListeners();
      });
    } catch (e) {
      _binding = false;
      debugPrint('discovery unavailable: $e');
    }
  }

  void stop() {
    _wanted = false;
    _prune?.cancel();
    _prune = null;
    _socket?.close();
    _socket = null;
  }

  void _handle(Datagram dg) {
    try {
      final j = (jsonDecode(utf8.decode(dg.data)) as Map).cast<String, Object?>();
      if (j['rabt'] != protocolVersion) return;
      final fp = j['fp'] as String;
      final addr = dg.address.address;
      final isNew = !_found.containsKey(fp);
      _found[fp] = DiscoveredComputer(
        name: j['name'] as String? ?? 'Computer',
        os: TargetOs.parse(j['os'] as String?),
        address: addr,
        port: j['port'] as int? ?? defaultPort,
        fingerprintPrefix: fp,
        seen: DateTime.now(),
      );
      onBeacon?.call(fp, addr);
      if (isNew) notifyListeners();
    } catch (_) {
      // Not a Rabt beacon.
    }
  }
}

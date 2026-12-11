import 'dart:async';
import 'dart:io';

/// The network a USB cable creates when the phone shares its connection
/// over it: "USB tethering" on Android, "Personal Hotspot" on iPhone.
///
/// Rabt treats that network as its USB link. It needs no adb, no developer
/// settings and no software on the computer: the computer just sees a new
/// network adapter.
abstract final class UsbNet {
  /// Interface names the cable network gets on the phone.
  static bool isCableInterface(String name) {
    final n = name.toLowerCase();
    if (Platform.isAndroid) return RegExp(r'^(rndis|usb|ncm)\d').hasMatch(n);
    if (Platform.isIOS) return RegExp(r'^bridge\d').hasMatch(n);
    return false;
  }

  /// This phone's own IPv4 addresses on cable networks (empty when off).
  static Future<List<String>> localAddresses() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4);
      return [
        for (final i in ifs)
          if (isCableInterface(i.name))
            for (final a in i.addresses) a.address,
      ];
    } catch (_) {
      return const [];
    }
  }

  static String? _prefix(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.';
  }

  /// Whether [host] is on one of the cable networks in [local]. These
  /// networks are /24 or smaller (iPhone: 172.20.10.0/28).
  static bool onCable(String host, List<String> local) {
    final p = _prefix(host);
    return p != null && local.any((a) => _prefix(a) == p);
  }

  /// Finds computers listening on [port] on the cable networks, for when no
  /// discovery beacon has arrived yet. The network only holds the phone and
  /// the computer, so this finishes in under a second.
  static Future<List<String>> scan(List<String> local, int port) async {
    final found = <String>[];
    final tries = <Future<void>>[];
    for (final own in local) {
      final p = _prefix(own);
      if (p == null) continue;
      for (var i = 1; i < 255; i++) {
        final h = '$p$i';
        if (h == own) continue;
        tries.add(
          Socket.connect(h, port, timeout: const Duration(milliseconds: 800)).then((s) {
            s.destroy();
            found.add(h);
          }, onError: (Object _) {}),
        );
      }
    }
    await Future.wait(tries);
    return found;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rabt_mobile/core/usb_net.dart';

void main() {
  test('hosts on the cable network are told apart from Wi-Fi ones', () {
    const cable = ['192.168.42.129', '172.20.10.1'];
    expect(UsbNet.onCable('192.168.42.57', cable), isTrue);
    expect(UsbNet.onCable('172.20.10.3', cable), isTrue);
    expect(UsbNet.onCable('192.168.8.20', cable), isFalse);
    expect(UsbNet.onCable('127.0.0.1', cable), isFalse);
    expect(UsbNet.onCable('fe80::1', cable), isFalse);
    expect(UsbNet.onCable('192.168.42.57', const []), isFalse);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rabt_mobile/core/protocol.dart';
import 'package:rabt_mobile/core/target_os.dart';
import 'package:rabt_mobile/core/text_diff.dart';
import 'package:rabt_mobile/features/trackpad/trackpad_surface.dart';

void main() {
  group('PairingLink', () {
    final fp = 'a' * 64;

    test('parses a desktop QR payload', () {
      final link = PairingLink.tryParse(
        'rabt://pair?v=1&n=Mo%27s%20PC&h=192.168.1.42,10.0.0.5&p=47800&fp=$fp&c=123456',
      )!;
      expect(link.name, "Mo's PC");
      expect(link.hosts, ['192.168.1.42', '10.0.0.5']);
      expect(link.port, 47800);
      expect(link.fingerprint, fp);
      expect(link.code, '123456');
    });

    test('rejects other QR codes', () {
      expect(PairingLink.tryParse('https://example.com'), isNull);
      expect(PairingLink.tryParse('rabt://pair?h=1.2.3.4&fp=short&c=123456'), isNull);
    });
  });

  group('diffText', () {
    test('append', () {
      final d = diffText('hel', 'hello');
      expect(d.backspaces, 0);
      expect(d.insert, 'lo');
    });

    test('delete', () {
      final d = diffText('hello', 'he');
      expect(d.backspaces, 3);
      expect(d.insert, '');
    });

    test('autocorrect replacement', () {
      final d = diffText('teh ', 'the ');
      expect(d.backspaces, 3);
      expect(d.insert, 'he ');
    });

    test('non-latin text', () {
      final d = diffText('مرح', 'مرحبا');
      expect(d.backspaces, 0);
      expect(d.insert, 'با');
    });
  });

  group('TargetOs', () {
    test('Windows shows Win, never Cmd', () {
      final labels = TargetOs.windows.modifierOrder.map(TargetOs.windows.modifierLabel);
      expect(labels, contains('Win'));
      expect(labels.any((l) => l.contains('Cmd')), isFalse);
    });

    test('macOS uses Command as primary and for app switching', () {
      expect(TargetOs.macos.primary, Modifier.meta);
      expect(TargetOs.macos.switchApp.mods, {Modifier.meta});
      expect(TargetOs.windows.switchApp.mods, {Modifier.alt});
    });

    test('copy uses the right modifier per OS', () {
      KeyCombo copy(TargetOs os) => os.shortcuts.firstWhere((s) => s.label == 'Copy').combo;
      expect(copy(TargetOs.windows).mods, {Modifier.ctrl});
      expect(copy(TargetOs.macos).mods, {Modifier.meta});
      expect(copy(TargetOs.linux).mods, {Modifier.ctrl});
    });
  });

  group('ScrollAccumulator', () {
    test('natural scrolling: finger up scrolls down', () {
      final acc = ScrollAccumulator();
      final (_, dy) = acc.add(0, -50, speed: 1, natural: true);
      expect(dy, greaterThan(0));
    });

    test('keeps the remainder between events', () {
      final acc = ScrollAccumulator();
      expect(acc.add(0, 15, speed: 1, natural: false).$2, 0);
      expect(acc.add(0, 15, speed: 1, natural: false).$2, 1);
    });
  });

  test('message builders omit empty modifiers', () {
    expect(Msg.key('c'), {'t': 'key', 'k': 'c', 'action': 'click'});
    expect(Msg.key('c', mods: {Modifier.ctrl})['mods'], ['ctrl']);
  });
}

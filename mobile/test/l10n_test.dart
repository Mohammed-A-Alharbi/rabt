import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rabt_mobile/app.dart';
import 'package:rabt_mobile/core/storage.dart';
import 'package:rabt_mobile/features/home/home_screen.dart';
import 'package:rabt_mobile/features/keyboard/keyboard_screen.dart';
import 'package:rabt_mobile/features/media/media_screen.dart';
import 'package:rabt_mobile/features/pair/pair_screen.dart';
import 'package:rabt_mobile/features/settings/diagnostics_screen.dart';
import 'package:rabt_mobile/features/settings/settings_screen.dart';
import 'package:rabt_mobile/features/trackpad/trackpad_screen.dart';
import 'package:rabt_mobile/l10n/l10n.dart';
import 'package:rabt_mobile/services.dart';
import 'package:rabt_mobile/widgets/connection_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _arb(String lang) =>
    jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync()) as Map<String, Object?>;

Set<String> _placeholders(String message) =>
    RegExp(r'\{(\w+)\}').allMatches(message).map((m) => m.group(1)!).toSet();

void main() {
  group('translations', () {
    final en = _arb('en');
    final ar = _arb('ar');
    Iterable<String> keys(Map<String, Object?> m) => m.keys.where((k) => !k.startsWith('@'));

    test('English and Arabic have the same strings', () {
      expect(keys(ar).toSet(), keys(en).toSet());
    });

    test('placeholders match', () {
      for (final k in keys(en)) {
        expect(_placeholders(ar[k]! as String), _placeholders(en[k]! as String), reason: k);
      }
    });

    test('no Arabic string is empty or left in English', () {
      final latinOnly = RegExp(r'^[\x00-\x7F…·–—→←°«»’]*$');
      // Brand and product names that stay as they are.
      const same = {'scSpotlight', 'scMissionControl'};
      for (final k in keys(ar)) {
        final v = ar[k]! as String;
        expect(v.trim(), isNotEmpty, reason: k);
        if (!same.contains(k)) expect(latinOnly.hasMatch(v), isFalse, reason: '$k: "$v"');
      }
    });

    test('the Arabic name of the app is not used', () {
      for (final k in keys(ar)) {
        expect((ar[k]! as String).contains('ربط'), isFalse, reason: k);
      }
    });

    test('unknown phone languages fall back to English', () {
      expect(resolveLocale(const Locale('fr')), const Locale('en'));
      expect(resolveLocale(const Locale('ar', 'SA')), const Locale('ar'));
      expect(resolveLocale(null), const Locale('en'));
    });
  });

  group('screens lay out in both languages', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // No plugins in tests: the recorder gets a stand-in, and the wake lock
      // stays off.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'),
        (_) async => null,
      );
      SharedPreferences.setMockInitialValues({'keep_screen_on': false});
      await Services.init();
    });

    final screens = <String, Widget Function()>{
      'home': () => const HomeScreen(),
      'trackpad': () => const TrackpadScreen(),
      'keyboard': () => const KeyboardScreen(),
      'mic & camera': () => const MediaScreen(),
      'settings': () => const SettingsScreen(),
      'diagnostics': () => const DiagnosticsScreen(),
      'pairing (manual)': () => const PairScreen(manualHost: '127.0.0.1'),
      'connection sheet': () => const Scaffold(body: ConnectionSheet()),
    };

    for (final lang in ['ar', 'en']) {
      for (final size in [TextSize.small, TextSize.medium, TextSize.extraLarge]) {
        for (final MapEntry(key: name, value: build) in screens.entries) {
          testWidgets('$name · $lang · ${size.name}', (tester) async {
            // A Pixel 7 sized screen.
            tester.view.physicalSize = const Size(1080, 2400);
            tester.view.devicePixelRatio = 2.625;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              MaterialApp(
                locale: Locale(lang),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                theme: rabtTheme(Brightness.light),
                builder: (context, child) {
                  setActiveLocalizations(AppLocalizations.of(context));
                  return MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(size.factor)),
                    child: child!,
                  );
                },
                home: build(),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            final ctx = tester.element(find.byType(Scaffold).first);
            expect(Directionality.of(ctx), lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
            // Layout overflows are reported as test failures by the framework.
            expect(tester.takeException(), isNull);
            // Close the screen, and stop listening for computers (pairing).
            await tester.pumpWidget(const SizedBox());
            Services.instance.discovery.stop();
          });
        }
      }
    }
  });
}

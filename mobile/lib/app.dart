import 'package:flutter/material.dart';

import 'l10n/l10n.dart';
import 'services.dart';

import 'features/home/home_screen.dart';

/// Brand colors shared with Rabt Desktop.
abstract final class RabtColors {
  static const green = Color(0xFF2E9E5B);
  static const greenDark = Color(0xFF3DBE74);
}

/// The app palette, light or dark. The desktop app uses the same values so
/// both feel like one product. Read it with `context.pal`.
@immutable
class Pal extends ThemeExtension<Pal> {
  const Pal({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.accentSoft,
    required this.micTint,
    required this.cameraTint,
    required this.trackpadTint,
    required this.keyboardTint,
  });

  /// Screen background.
  final Color bg;

  /// Cards, the trackpad, text fields.
  final Color surface;

  /// Buttons and chips on a surface.
  final Color surfaceHigh;
  final Color line;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color accentSoft;
  final Color micTint, cameraTint, trackpadTint, keyboardTint;

  static const light = Pal(
    bg: Color(0xFFF5F8F6),
    surface: Colors.white,
    surfaceHigh: Color(0xFFEEF2EF),
    line: Color(0xFFE1E7E3),
    ink: Color(0xFF16221C),
    muted: Color(0xFF5E6B64),
    accent: RabtColors.green,
    accentSoft: Color(0xFFDDF3E4),
    micTint: Color(0xFFDDF3E4),
    cameraTint: Color(0xFFDCE8FB),
    trackpadTint: Color(0xFFE9E3FA),
    keyboardTint: Color(0xFFFBEFD5),
  );

  static const dark = Pal(
    bg: Color(0xFF0E1512),
    surface: Color(0xFF17201C),
    surfaceHigh: Color(0xFF22302A),
    line: Color(0xFF2B3933),
    ink: Color(0xFFE8EFEA),
    muted: Color(0xFF93A39A),
    accent: RabtColors.greenDark,
    accentSoft: Color(0xFF1B3A28),
    micTint: Color(0xFF1B3A28),
    cameraTint: Color(0xFF1C2A3F),
    trackpadTint: Color(0xFF2A2340),
    keyboardTint: Color(0xFF3A3020),
  );

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(Pal? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PalContext on BuildContext {
  Pal get pal => Theme.of(this).extension<Pal>() ?? Pal.light;
}

ThemeData rabtTheme(Brightness brightness) {
  final pal = brightness == Brightness.dark ? Pal.dark : Pal.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: RabtColors.green,
    brightness: brightness,
    primary: pal.accent,
    surface: pal.surface,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: pal.bg,
    extensions: [pal],
    appBarTheme: AppBarTheme(
      backgroundColor: pal.bg,
      foregroundColor: pal.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: pal.bg),
    cardTheme: CardThemeData(color: pal.surface, elevation: 0),
    textTheme:
        (brightness == Brightness.dark
                ? Typography.whiteMountainView
                : Typography.blackMountainView)
            .apply(bodyColor: pal.ink, displayColor: pal.ink),
  );
}

class RabtApp extends StatelessWidget {
  const RabtApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Rabt',
        debugShowCheckedModeBanner: false,
        theme: rabtTheme(Brightness.light),
        darkTheme: rabtTheme(Brightness.dark),
        themeMode: settings.themeMode,
        // English and Arabic. Arabic flips the whole layout right-to-left;
        // "System" follows the phone and falls back to English.
        locale: settings.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        localeResolutionCallback: (locale, _) => resolveLocale(locale),
        home: const HomeScreen(),
        // Apply the in-app text size on top of the phone's own setting.
        // A linear scaler multiplies every style by the same factor, so
        // titles, labels and body text keep their proportions.
        builder: (context, child) => ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            setActiveLocalizations(AppLocalizations.of(context));
            final mq = MediaQuery.of(context);
            final system = mq.textScaler.scale(14) / 14;
            final scale = (system * settings.textSize.factor).clamp(0.8, 1.8);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            );
          },
        ),
      ),
    );
  }
}

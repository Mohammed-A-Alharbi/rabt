import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

/// The app's UI languages. English is the fallback for any other phone
/// language.
const supportedLanguages = ['en', 'ar'];

/// Picks the UI language for the phone's [locale]: Arabic for any Arabic
/// locale, English otherwise.
Locale resolveLocale(Locale? locale) =>
    locale?.languageCode == 'ar' ? const Locale('ar') : const Locale('en');

AppLocalizations _current = lookupAppLocalizations(const Locale('en'));

/// Strings for code that has no [BuildContext] (connection errors, service
/// status). Widgets use `context.l10n` so they rebuild when the language
/// changes; this one follows the language the app last built with.
AppLocalizations get tr => _current;

/// Called by the app root whenever the active language changes.
void setActiveLocalizations(AppLocalizations l) => _current = l;

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  /// Whether the UI is in Arabic.
  bool get isArabic => Localizations.localeOf(this).languageCode == 'ar';

  /// Letter spacing for small-caps style labels. Arabic letters join, so
  /// spacing them apart would break the words.
  double letterSpacing(double latin) => isArabic ? 0 : latin;
}

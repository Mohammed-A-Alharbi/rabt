import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/storage.dart';
import '../../services.dart';
import 'diagnostics_screen.dart';
import 'feature_settings.dart';
import '../../l10n/l10n.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final settings = s.settings;
    final t = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(t.appSettings)),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, s.camera]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            _Header(t.appearance),
            const _LanguageTile(),
            const _ThemeTile(),
            const _TextSizeTile(),
            for (final section in SettingsSection.values) ...[
              if (section != SettingsSection.media) _Header(section.title(t)),
              ...sectionTiles(section),
            ],
            _Header(t.general),
            SwitchListTile(
              title: Text(t.vibration),
              subtitle: Text(t.vibrationHint),
              value: settings.haptics,
              onChanged: (v) => settings.haptics = v,
            ),
            SwitchListTile(
              title: Text(t.keepScreenOn),
              subtitle: Text(t.keepScreenOnHint),
              value: settings.keepScreenOn,
              onChanged: (v) => settings.keepScreenOn = v,
            ),
            ListTile(
              leading: const Icon(Icons.speed),
              title: Text(t.diagnostics),
              subtitle: Text(t.diagnosticsHint),
              onTap: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const DiagnosticsScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.restart_alt),
              title: Text(t.resetSettings),
              subtitle: Text(t.resetSettingsHint),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(t.resetTitle),
                    content: Text(t.resetBody),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(t.cancel),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(t.reset),
                      ),
                    ],
                  ),
                );
                if (ok == true) await settings.resetToDefaults();
              },
            ),
            _Header(t.about),
            ListTile(
              title: Text(t.thisPhone),
              subtitle: Text(
                t.phoneIdLine(s.storage.deviceName, s.storage.deviceId.substring(0, 8)),
              ),
            ),
            ListTile(
              title: Text(t.licenses),
              subtitle: Text(t.licensesHint),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Rabt',
                applicationLegalese: t.licenseLegalese,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: TextStyle(color: context.pal.accent, fontWeight: FontWeight.w700),
    ),
  );
}

class _TextSizeTile extends StatelessWidget {
  const _TextSizeTile();

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.textSize, style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<TextSize>(
              showSelectedIcon: false,
              segments: [
                for (final t in TextSize.values)
                  ButtonSegment(
                    value: t,
                    tooltip: textSizeLabel(context.l10n, t),
                    // Fixed-size "A"s so the picker itself doesn't jump around.
                    label: Text(
                      'A',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 12 + 3.5 * TextSize.values.indexOf(t)),
                    ),
                  ),
              ],
              selected: {settings.textSize},
              onSelectionChanged: (v) => settings.textSize = v.first,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  textSizeLabel(context.l10n, settings.textSize),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(context.l10n.textSizeHint, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The name of a text size in the app's language.
String textSizeLabel(AppLocalizations t, TextSize size) => switch (size) {
  TextSize.small => t.textSizeSmall,
  TextSize.medium => t.textSizeMedium,
  TextSize.large => t.textSizeLarge,
  TextSize.extraLarge => t.textSizeExtraLarge,
};

/// System / English / العربية. Each language is named in its own script so
/// it can be found whatever the current language is.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final t = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.language, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'system',
                  icon: const Icon(Icons.language),
                  label: Text(t.languageSystem),
                ),
                const ButtonSegment(value: 'en', label: Text('English')),
                const ButtonSegment(value: 'ar', label: Text('العربية')),
              ],
              selected: {settings.locale?.languageCode ?? 'system'},
              onSelectionChanged: (v) => settings.locale = switch (v.first) {
                'system' => null,
                final code => Locale(code),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile();

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final t = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.theme, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined),
                  label: Text(t.themeSystem),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined),
                  label: Text(t.themeLight),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined),
                  label: Text(t.themeDark),
                ),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (v) => settings.themeMode = v.first,
            ),
          ),
        ],
      ),
    );
  }
}

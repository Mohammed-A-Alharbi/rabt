import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/connection.dart';
import '../../services.dart';
import '../../widgets/connection_sheet.dart';
import 'settings_screen.dart';
import '../../l10n/l10n.dart';

/// Settings that belong to one feature. The gear in a feature screen shows
/// only its own section; the app-wide Settings screen shows all of them.
enum SettingsSection {
  touchpad([Feature.input]),
  keyboard([Feature.input]),
  media([Feature.microphone, Feature.camera]);

  const SettingsSection(this.features);
  final List<Feature> features;

  String title(AppLocalizations t) => switch (this) {
    SettingsSection.touchpad => t.trackpad,
    SettingsSection.keyboard => t.keyboard,
    SettingsSection.media => t.micAndCamera,
  };
}

/// App-bar gear for a feature screen.
class FeatureSettingsButton extends StatelessWidget {
  const FeatureSettingsButton({super.key, required this.section});

  final SettingsSection section;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.sectionSettings(section.title(context.l10n)),
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => showFeatureSettings(context, section),
  );
}

Future<void> showFeatureSettings(BuildContext context, SettingsSection section) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListenableBuilder(
        listenable: Listenable.merge([Services.instance.settings, Services.instance.connection]),
        builder: (context, _) => ListView(
          controller: scroll,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                context.l10n.sectionSettings(section.title(context.l10n)),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ...sectionTiles(section),
            SettingsHeader(context.l10n.connection),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [for (final f in section.features) RouteRow(feature: f)]),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(context.l10n.linksAndComputers),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showConnectionSheet(context, feature: section.features.first),
            ),
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(context.l10n.allAppSettings),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The tiles of one section (used by the sheet and the Settings screen).
List<Widget> sectionTiles(SettingsSection section) => switch (section) {
  SettingsSection.touchpad => const [_TouchpadTiles()],
  SettingsSection.keyboard => const [_KeyboardTiles()],
  SettingsSection.media => const [_MicTiles(), _CameraTiles()],
};

class SettingsHeader extends StatelessWidget {
  const SettingsHeader(this.text, {super.key});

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

class _TouchpadTiles extends StatelessWidget {
  const _TouchpadTiles();

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final t = context.l10n;
    return Column(
      children: [
        ListTile(
          title: Text(t.pointerSpeed),
          subtitle: Slider(
            value: settings.pointerSpeed,
            min: 0.3,
            max: 3,
            divisions: 27,
            label: settings.pointerSpeed.toStringAsFixed(1),
            onChanged: (v) => settings.pointerSpeed = v,
          ),
        ),
        ListTile(
          title: Text(t.scrollSpeed),
          subtitle: Slider(
            value: settings.scrollSpeed,
            min: 0.3,
            max: 3,
            divisions: 27,
            label: settings.scrollSpeed.toStringAsFixed(1),
            onChanged: (v) => settings.scrollSpeed = v,
          ),
        ),
        SwitchListTile(
          title: Text(t.naturalScrolling),
          subtitle: Text(t.naturalScrollingHint),
          value: settings.naturalScroll,
          onChanged: (v) => settings.naturalScroll = v,
        ),
        SwitchListTile(
          title: Text(t.tapToClick),
          value: settings.tapToClick,
          onChanged: (v) => settings.tapToClick = v,
        ),
      ],
    );
  }
}

class _KeyboardTiles extends StatelessWidget {
  const _KeyboardTiles();

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final t = context.l10n;
    return Column(
      children: [
        SwitchListTile(
          title: Text(t.keyboardAutoOpen),
          subtitle: Text(t.keyboardAutoOpenHint),
          value: settings.keyboardAutoOpen,
          onChanged: (v) => settings.keyboardAutoOpen = v,
        ),
        SwitchListTile(
          title: Text(t.vibrateOnKey),
          value: settings.haptics,
          onChanged: (v) => settings.haptics = v,
        ),
      ],
    );
  }
}

class _MicTiles extends StatelessWidget {
  const _MicTiles();

  Future<void> _restartIfOn() async {
    final mic = Services.instance.mic;
    if (!mic.active) return;
    await mic.stop();
    await mic.start();
  }

  @override
  Widget build(BuildContext context) {
    final settings = Services.instance.settings;
    final t = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsHeader(t.featureMicrophone),
        SwitchListTile(
          title: Text(t.noiseSuppression),
          value: settings.micNoiseSuppress,
          onChanged: (v) {
            settings.micNoiseSuppress = v;
            _restartIfOn();
          },
        ),
        SwitchListTile(
          title: Text(t.echoCancellation),
          value: settings.micEchoCancel,
          onChanged: (v) {
            settings.micEchoCancel = v;
            _restartIfOn();
          },
        ),
        SwitchListTile(
          title: Text(t.automaticVolume),
          value: settings.micAutoGain,
          onChanged: (v) {
            settings.micAutoGain = v;
            _restartIfOn();
          },
        ),
      ],
    );
  }
}

class _CameraTiles extends StatelessWidget {
  const _CameraTiles();

  @override
  Widget build(BuildContext context) {
    final cam = Services.instance.camera;
    final t = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsHeader(t.featureCamera),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.crop_landscape),
                  label: Text(t.landscape),
                ),
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.crop_portrait),
                  label: Text(t.portrait),
                ),
              ],
              selected: {cam.landscape},
              onSelectionChanged: (v) => cam.setLandscape(v.first),
            ),
          ),
        ),
        SwitchListTile(
          title: const Text('HD (1080p)'),
          subtitle: Text(t.hdHint),
          value: cam.hd,
          onChanged: cam.setHd,
        ),
        ListTile(title: Text(t.frameRate), subtitle: Text(t.frameRateHint)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final f in const [15, 24, 30])
                  ButtonSegment(value: f, label: Text(t.fpsValue(f))),
              ],
              selected: {cam.targetFps},
              onSelectionChanged: (v) => cam.setFps(v.first),
            ),
          ),
        ),
        SwitchListTile(
          title: Text(t.mirror),
          subtitle: Text(t.mirrorHint),
          value: cam.mirror,
          onChanged: cam.setMirror,
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/target_os.dart';
import '../../core/connection.dart';
import '../../services.dart';
import '../settings/feature_settings.dart';
import '../../widgets/connection_sheet.dart';
import '../trackpad/control_widgets.dart';
import 'live_typing_field.dart';
import '../../l10n/l10n.dart';

class KeyboardScreen extends StatefulWidget {
  const KeyboardScreen({super.key});

  @override
  State<KeyboardScreen> createState() => _KeyboardScreenState();
}

class _KeyboardScreenState extends State<KeyboardScreen> with KeepAwake {
  final s = Services.instance;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: ConnectionTitle(title: t.keyboard, feature: Feature.input),
        actions: const [FeatureSettingsButton(section: SettingsSection.keyboard)],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s.connection,
          builder: (context, _) {
            final os = s.connection.os;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const NotConnectedBanner(feature: Feature.input),
                    LiveTypingField(
                      autofocus: s.settings.keyboardAutoOpen,
                      hint: t.tapToTypeOnComputer,
                    ),
                    const SizedBox(height: 14),
                    const ModifierBar(),
                    const SizedBox(height: 18),
                    _Label(t.keysHeader),
                    const _SpecialKeys(),
                    const SizedBox(height: 18),
                    _Label(t.functionKeys),
                    SizedBox(
                      height: 46,
                      // F1…F12 keep the keyboard's left-to-right order.
                      child: ListView.separated(
                        reverse: Directionality.of(context) == TextDirection.rtl,
                        scrollDirection: Axis.horizontal,
                        itemCount: 12,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (_, i) => _KeyCap(
                          label: 'F${i + 1}',
                          width: 58,
                          onTap: () => s.sendCombo(KeyCombo('f${i + 1}', const {})),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _Label(t.shortcutsFor(os.label.toUpperCase())),
                    _ShortcutGrid(os: os),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: 8, start: 2),
    child: Text(
      text,
      style: TextStyle(
        letterSpacing: context.letterSpacing(2.2),
        color: context.pal.muted,
        fontSize: 12.5,
      ),
    ),
  );
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({required this.label, required this.onTap, this.icon, this.width});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 46,
      child: Material(
        color: context.pal.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.pal.line),
            ),
            child: icon != null
                ? Icon(icon, size: 20, color: context.pal.ink)
                : Text(
                    label,
                    style: TextStyle(fontWeight: FontWeight.w600, color: context.pal.ink),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SpecialKeys extends StatelessWidget {
  const _SpecialKeys();

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    Widget key(String k, String label, {IconData? icon}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: _KeyCap(label: label, icon: icon, onTap: () => s.sendCombo(KeyCombo(k, const {}))),
      ),
    );
    // A computer keyboard's layout: the same left-to-right order in Arabic.
    return Column(
      children: [
        Row(
          textDirection: TextDirection.ltr,
          children: [
            key('escape', 'Esc'),
            key('tab', 'Tab'),
            key('backspace', 'Bksp', icon: Icons.backspace_outlined),
            key('delete', 'Del'),
            key('enter', 'Enter', icon: Icons.keyboard_return),
          ],
        ),
        Row(
          textDirection: TextDirection.ltr,
          children: [
            key('home', 'Home'),
            key('end', 'End'),
            key('pageup', 'PgUp'),
            key('pagedown', 'PgDn'),
            key('space', 'Space', icon: Icons.space_bar),
          ],
        ),
        Row(
          children: [
            const Spacer(),
            key('up', '↑', icon: Icons.keyboard_arrow_up),
            const Spacer(),
          ],
        ),
        Row(
          textDirection: TextDirection.ltr,
          children: [
            key('left', '←', icon: Icons.keyboard_arrow_left),
            key('down', '↓', icon: Icons.keyboard_arrow_down),
            key('right', '→', icon: Icons.keyboard_arrow_right),
          ],
        ),
      ],
    );
  }
}

class _ShortcutGrid extends StatelessWidget {
  const _ShortcutGrid({required this.os});

  final TargetOs os;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final items = os.shortcuts;
    final cols = MediaQuery.sizeOf(context).width >= 700 ? 4 : 2;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisExtent: 64,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (_, i) {
        final sc = items[i];
        return Material(
          color: context.pal.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => s.sendCombo(sc.combo),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(sc.icon, color: context.pal.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sc.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600, color: context.pal.ink),
                        ),
                        Text(
                          os.describe(sc.combo),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: context.pal.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

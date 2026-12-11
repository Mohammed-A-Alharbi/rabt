import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/protocol.dart';
import '../../core/connection.dart';
import '../../services.dart';
import '../../widgets/connection_sheet.dart';
import '../keyboard/live_typing_field.dart';
import '../settings/feature_settings.dart';
import 'control_widgets.dart';
import 'trackpad_surface.dart';
import '../../l10n/l10n.dart';

class TrackpadScreen extends StatefulWidget {
  const TrackpadScreen({super.key});

  @override
  State<TrackpadScreen> createState() => _TrackpadScreenState();
}

class _TrackpadScreenState extends State<TrackpadScreen> with KeepAwake {
  final s = Services.instance;
  bool _leftHeld = false;

  void _typeSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.pal.bg,
      builder: (context) => Theme(
        data: Theme.of(context),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [ModifierBar(), SizedBox(height: 12), LiveTypingField(autofocus: true)],
          ),
        ),
      ),
    );
  }

  Widget _clickButtons() {
    final style = FilledButton.styleFrom(
      backgroundColor: context.pal.surfaceHigh,
      foregroundColor: context.pal.ink,
      minimumSize: const Size.fromHeight(56),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
    );
    // Left click stays on the left and right click on the right in Arabic
    // too, like the buttons of a real trackpad.
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        Expanded(
          // Press-and-hold works like a physical button: hold here and move
          // on the trackpad to drag.
          child: Listener(
            onPointerDown: (_) {
              if (s.modifiers.any) {
                s.connection.send(Msg.button(MouseButton.left, mods: s.modifiers.consume()));
              } else {
                _leftHeld = true;
                s.connection.send(Msg.button(MouseButton.left, action: PressAction.down));
              }
              s.haptic();
              setState(() {});
            },
            onPointerUp: (_) => _releaseLeft(),
            onPointerCancel: (_) => _releaseLeft(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              height: 56,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: _leftHeld
                    ? context.pal.accent.withValues(alpha: 0.55)
                    : context.pal.surfaceHigh,
              ),
              child: Text(
                context.l10n.leftClick,
                style: TextStyle(fontSize: 18, color: context.pal.ink),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: FilledButton(
            style: style,
            onPressed: () {
              s.connection.send(Msg.button(MouseButton.right, mods: s.modifiers.consume()));
              s.haptic();
            },
            child: Text(context.l10n.rightClick),
          ),
        ),
      ],
    );
  }

  void _releaseLeft() {
    if (!_leftHeld) return;
    _leftHeld = false;
    s.connection.send(Msg.button(MouseButton.left, action: PressAction.up));
    setState(() {});
  }

  Widget _typeButton() => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      foregroundColor: context.pal.accent,
      minimumSize: const Size.fromHeight(56),
      shape: const StadiumBorder(),
      side: BorderSide(color: context.pal.line),
    ),
    onPressed: _typeSheet,
    icon: const Icon(Icons.keyboard_outlined),
    label: ListenableBuilder(
      listenable: s.connection,
      builder: (_, _) => Text(
        context.l10n.typeOn(s.connection.current?.name ?? context.l10n.computerLower),
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 17),
      ),
    ),
  );

  /// The scroll strip stays on the right, where it is on a laptop.
  Widget _pad() => Row(
    textDirection: TextDirection.ltr,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        // Claims vertical drags so moving a finger on the pad never scrolls
        // the page (the page scrolls only when large text needs it).
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) {},
          onVerticalDragUpdate: (_) {},
          child: const TrackpadSurface(),
        ),
      ),
      const SizedBox(width: 12),
      const ScrollStrip(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: ConnectionTitle(title: context.l10n.trackpad, feature: Feature.input),
        actions: const [FeatureSettingsButton(section: SettingsSection.touchpad)],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 700 && c.maxWidth > c.maxHeight;
            if (wide) {
              // Tablet / landscape: big pad on the start side, controls on the other.
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: _pad()),
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 380,
                      child: ListView(
                        children: [
                          const NotConnectedBanner(feature: Feature.input),
                          const CustomButtonsRow(),
                          const SizedBox(height: 12),
                          const MediaRow(),
                          const SizedBox(height: 12),
                          _clickButtons(),
                          const SizedBox(height: 16),
                          const ModifierBar(),
                          const SizedBox(height: 16),
                          _typeButton(),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            // The pad takes the space left by the controls. With very large
            // text the controls can need more than the screen, so the page
            // scrolls; the pad itself always keeps a usable size.
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 12),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      const NotConnectedBanner(feature: Feature.input),
                      const CustomButtonsRow(),
                      const SizedBox(height: 4),
                      const MediaRow(),
                      const SizedBox(height: 6),
                      _clickButtons(),
                      const SizedBox(height: 14),
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 260),
                          child: _pad(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const ModifierBar(),
                      const SizedBox(height: 12),
                      _typeButton(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

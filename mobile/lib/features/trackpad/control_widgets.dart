import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app.dart';
import '../../core/connection.dart';
import '../../core/protocol.dart';
import '../../core/target_os.dart';
import '../../l10n/l10n.dart';
import '../../services.dart';
import '../../widgets/connection_sheet.dart';

/// Keeps the screen awake while a control screen is open (if enabled).
mixin KeepAwake<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    if (Services.instance.settings.keepScreenOn) WakelockPlus.enable();
    Services.instance.wifiLatency.screen(true);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    Services.instance.wifiLatency.screen(false);
    super.dispose();
  }
}

/// App bar title showing the computer and the live latency.
class ConnectionTitle extends StatelessWidget {
  const ConnectionTitle({super.key, required this.title, required this.feature});

  final String title;
  final Feature feature;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    return ListenableBuilder(
      listenable: Listenable.merge([conn, conn.latency]),
      builder: (context, _) {
        final t = conn.transportFor(feature);
        final rtt = t == null ? null : conn.links[t]!.rttMs;
        final color = t == null
            ? Colors.orange
            : (rtt == null || rtt < 30)
            ? context.pal.accent
            : rtt < 80
            ? Colors.amber
            : Colors.redAccent;
        final status = t != null
            ? '${conn.current?.name ?? ''} · ${t.label}${rtt != null ? ' · $rtt ms' : ''}'
            : conn.state == LinkState.connecting
            ? (conn.current != null
                  ? context.l10n.lookingFor(conn.current!.name)
                  : context.l10n.connecting)
            : context.l10n.notConnectedTapToConnect;
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showConnectionSheet(context, feature: feature),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              Row(
                children: [
                  Icon(Icons.circle, size: 8, color: color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      status,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: context.pal.muted),
                    ),
                  ),
                  Icon(Icons.expand_more, size: 16, color: context.pal.muted),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// App-bar button that opens the connection panel for [feature].
class ConnectionAction extends StatelessWidget {
  const ConnectionAction({super.key, required this.feature});

  final Feature feature;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        final t = conn.transportFor(feature);
        return IconButton(
          tooltip: context.l10n.connection,
          onPressed: () => showConnectionSheet(context, feature: feature),
          icon: Icon(
            t == null ? Icons.link_off : (t == Transport.usb ? Icons.usb : Icons.wifi),
            color: t == null ? Colors.orange : context.pal.accent,
          ),
        );
      },
    );
  }
}

/// Media keys: previous, play/pause, next, mute, volume down/up.
///
/// Media controls keep their left-to-right order in Arabic too, like the
/// keys on a computer keyboard.
class MediaRow extends StatelessWidget {
  const MediaRow({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final t = context.l10n;
    final keys = <(String, IconData, String)>[
      ('prev', Icons.skip_previous, t.previousTrack),
      ('play_pause', Icons.play_arrow, t.playPause),
      ('next', Icons.skip_next, t.nextTrack),
      ('mute', Icons.volume_off, t.muteSound),
      ('vol_down', Icons.volume_down, t.volumeDown),
      ('vol_up', Icons.volume_up, t.volumeUp),
    ];
    return Row(
      textDirection: TextDirection.ltr,
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (final (key, icon, tip) in keys)
          IconButton(
            tooltip: tip,
            iconSize: 28,
            icon: Icon(icon),
            onPressed: () {
              s.connection.send(Msg.key(key));
              s.haptic();
            },
          ),
      ],
    );
  }
}

/// Ctrl / Shift / Alt / Win (or ⌘ ⌥ ⌃ ⇧ on a Mac). Tap = next key only,
/// long-press = lock. Keeps the computer's left-to-right key order in
/// Arabic too.
class ModifierBar extends StatelessWidget {
  const ModifierBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([s.modifiers, s.connection]),
      builder: (context, _) {
        final os = s.connection.os;
        return Row(
          textDirection: TextDirection.ltr,
          children: [
            for (final m in os.modifierOrder)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _ModifierKey(
                    label: os.modifierLabel(m),
                    active: s.modifiers.isActive(m),
                    locked: s.modifiers.isLocked(m),
                    onTap: () {
                      s.modifiers.tap(m);
                      s.haptic();
                    },
                    onLongPress: () {
                      s.modifiers.lock(m);
                      s.haptic();
                    },
                  ),
                ),
              ),
            IconButton(
              tooltip: context.l10n.releaseModifiers,
              icon: const Icon(Icons.refresh),
              onPressed: s.modifiers.reset,
            ),
          ],
        );
      },
    );
  }
}

class _ModifierKey extends StatelessWidget {
  const _ModifierKey({
    required this.label,
    required this.active,
    required this.locked,
    required this.onTap,
    required this.onLongPress,
  });

  final String label;
  final bool active;
  final bool locked;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? context.pal.accent : context.pal.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? context.pal.accent : context.pal.line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (locked)
                Icon(Icons.lock, size: 12, color: active ? Colors.white : context.pal.ink),
              Flexible(
                child: Text(
                  label.toUpperCase(),
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: active ? Colors.white : context.pal.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// User-defined key-combo buttons ("Switch app", arrows, …), per target OS.
class CustomButtonsRow extends StatefulWidget {
  const CustomButtonsRow({super.key});

  @override
  State<CustomButtonsRow> createState() => _CustomButtonsRowState();
}

class _CustomButtonsRowState extends State<CustomButtonsRow> {
  final s = Services.instance;

  TargetOs get os => s.connection.os;
  List<CustomButton> get buttons => s.storage.customButtons(os);

  Future<void> _save(List<CustomButton> list) async {
    await s.storage.saveCustomButtons(os, list);
    setState(() {});
  }

  Future<void> _edit({int? index}) async {
    final existing = index != null ? buttons[index] : null;
    final result = await showModalBottomSheet<CustomButton>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Theme(
        data: Theme.of(context),
        child: CustomButtonEditor(os: os, initial: existing),
      ),
    );
    if (result == null) return;
    final list = [...buttons];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    await _save(list);
  }

  Future<void> _actions(int index) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => Theme(
        data: Theme.of(context),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: Text(context.l10n.edit),
                onTap: () => Navigator.pop(context, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(context.l10n.delete),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
              ListTile(
                leading: const Icon(Icons.restore),
                title: Text(context.l10n.restoreDefaults),
                onTap: () => Navigator.pop(context, 'reset'),
              ),
            ],
          ),
        ),
      ),
    );
    switch (action) {
      case 'edit':
        await _edit(index: index);
      case 'delete':
        await _save([...buttons]..removeAt(index));
      case 'reset':
        await _save(os.defaultButtons);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s.connection,
      builder: (context, _) {
        final list = buttons;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  context.l10n.customButtons,
                  style: TextStyle(
                    letterSpacing: context.letterSpacing(2.5),
                    color: context.pal.muted,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add),
                  label: Text(context.l10n.add),
                ),
              ],
            ),
            // The buttons keep their order (e.g. ← SPACE →) in Arabic too.
            SizedBox(
              height: 48,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pal.accent,
                      side: BorderSide(color: context.pal.line),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                    ),
                    onPressed: () => s.sendCombo(list[i].combo),
                    onLongPress: () => _actions(i),
                    child: Text(list[i].label, style: const TextStyle(fontSize: 16)),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class CustomButtonEditor extends StatefulWidget {
  const CustomButtonEditor({super.key, required this.os, this.initial});

  final TargetOs os;
  final CustomButton? initial;

  @override
  State<CustomButtonEditor> createState() => _CustomButtonEditorState();
}

class _CustomButtonEditorState extends State<CustomButtonEditor> {
  late final TextEditingController _label = TextEditingController(
    text: widget.initial?.label ?? '',
  );
  late Set<Modifier> _mods = {...?widget.initial?.combo.mods};
  late String _key = widget.initial?.combo.key ?? 'c';

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final os = widget.os;
    final combo = KeyCombo(_key, _mods);
    final t = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.initial == null ? t.newButton : t.editButton,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _label,
            decoration: InputDecoration(
              labelText: t.buttonLabel,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(t.modifiersFor(os.label), style: TextStyle(color: context.pal.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final m in os.modifierOrder)
                FilterChip(
                  label: Text(os.modifierLabel(m)),
                  selected: _mods.contains(m),
                  onSelected: (v) =>
                      setState(() => _mods = v ? ({..._mods, m}) : ({..._mods}..remove(m))),
                ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _key,
            decoration: InputDecoration(labelText: t.keyField, border: const OutlineInputBorder()),
            items: [
              for (final k in selectableKeys) DropdownMenuItem(value: k, child: Text(keyLabel(k))),
            ],
            onChanged: (v) => setState(() => _key = v ?? _key),
          ),
          const SizedBox(height: 12),
          Text(t.sends(os.describe(combo)), style: TextStyle(color: context.pal.accent)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final label = _label.text.trim().isEmpty ? os.describe(combo) : _label.text.trim();
                Navigator.pop(context, CustomButton(label, combo));
              },
              child: Text(t.save),
            ),
          ),
        ],
      ),
    );
  }
}

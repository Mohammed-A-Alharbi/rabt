import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'protocol.dart';

/// The operating system of the connected computer. The phone UI adapts to
/// it: modifier names, their order, and the shortcut list.
enum TargetOs {
  windows,
  macos,
  linux;

  static TargetOs parse(String? s) => switch (s) {
    'macos' => TargetOs.macos,
    'linux' => TargetOs.linux,
    _ => TargetOs.windows,
  };

  String get label => switch (this) {
    TargetOs.windows => 'Windows',
    TargetOs.macos => 'macOS',
    TargetOs.linux => 'Linux',
  };

  IconData get icon => switch (this) {
    TargetOs.windows => Icons.window,
    TargetOs.macos => Icons.laptop_mac,
    TargetOs.linux => Icons.terminal,
  };

  /// Modifiers in the order people expect on that platform.
  List<Modifier> get modifierOrder => switch (this) {
    TargetOs.macos => const [Modifier.meta, Modifier.alt, Modifier.ctrl, Modifier.shift],
    _ => const [Modifier.ctrl, Modifier.shift, Modifier.alt, Modifier.meta],
  };

  String modifierLabel(Modifier m) => switch ((this, m)) {
    (TargetOs.macos, Modifier.meta) => '⌘ Cmd',
    (TargetOs.macos, Modifier.alt) => '⌥ Opt',
    (TargetOs.macos, Modifier.ctrl) => '⌃ Ctrl',
    (TargetOs.macos, Modifier.shift) => '⇧ Shift',
    (TargetOs.windows, Modifier.meta) => 'Win',
    (TargetOs.linux, Modifier.meta) => 'Super',
    (_, Modifier.ctrl) => 'Ctrl',
    (_, Modifier.shift) => 'Shift',
    (_, Modifier.alt) => 'Alt',
  };

  /// The "primary" shortcut modifier: Cmd on macOS, Ctrl elsewhere.
  Modifier get primary => this == TargetOs.macos ? Modifier.meta : Modifier.ctrl;

  String describe(KeyCombo c) {
    final parts = [
      for (final m in modifierOrder)
        if (c.mods.contains(m)) modifierLabel(m).split(' ').last,
      keyLabel(c.key),
    ];
    return parts.join(' + ');
  }

  /// Built-in shortcut buttons for the keyboard screen.
  List<Shortcut> get shortcuts {
    final p = primary;
    final common = <Shortcut>[
      Shortcut(tr.scCopy, Icons.copy, KeyCombo('c', {p})),
      Shortcut(tr.scPaste, Icons.paste, KeyCombo('v', {p})),
      Shortcut(tr.scCut, Icons.content_cut, KeyCombo('x', {p})),
      Shortcut(tr.scUndo, Icons.undo, KeyCombo('z', {p})),
      Shortcut(
        tr.scRedo,
        Icons.redo,
        this == TargetOs.windows
            ? KeyCombo('y', {Modifier.ctrl})
            : KeyCombo('z', {p, Modifier.shift}),
      ),
      Shortcut(tr.scSelectAll, Icons.select_all, KeyCombo('a', {p})),
      Shortcut(tr.scSave, Icons.save_outlined, KeyCombo('s', {p})),
      Shortcut(tr.scFind, Icons.search, KeyCombo('f', {p})),
      Shortcut(tr.scNewTab, Icons.add_box_outlined, KeyCombo('t', {p})),
      Shortcut(tr.scCloseTab, Icons.tab_unselected, KeyCombo('w', {p})),
      Shortcut(tr.scReopenTab, Icons.restore_page_outlined, KeyCombo('t', {p, Modifier.shift})),
      Shortcut(tr.scSwitchApp, Icons.swap_horiz, switchApp),
    ];
    final specific = switch (this) {
      TargetOs.windows => <Shortcut>[
        Shortcut(tr.scShowDesktop, Icons.desktop_windows_outlined, KeyCombo('d', {Modifier.meta})),
        Shortcut(tr.scTaskView, Icons.view_carousel_outlined, KeyCombo('tab', {Modifier.meta})),
        Shortcut(tr.scExplorer, Icons.folder_open, KeyCombo('e', {Modifier.meta})),
        Shortcut(
          tr.scScreenshot,
          Icons.screenshot_monitor,
          KeyCombo('s', {Modifier.meta, Modifier.shift}),
        ),
        Shortcut(
          tr.scTaskManager,
          Icons.monitor_heart_outlined,
          KeyCombo('escape', {Modifier.ctrl, Modifier.shift}),
        ),
        Shortcut(tr.scCloseWindow, Icons.close, KeyCombo('f4', {Modifier.alt})),
        Shortcut(tr.scLock, Icons.lock_outline, KeyCombo('l', {Modifier.meta})),
        Shortcut(tr.scRefresh, Icons.refresh, KeyCombo('f5', {})),
      ],
      TargetOs.macos => <Shortcut>[
        Shortcut(tr.scSpotlight, Icons.search, KeyCombo('space', {Modifier.meta})),
        Shortcut(
          tr.scMissionControl,
          Icons.view_carousel_outlined,
          KeyCombo('up', {Modifier.ctrl}),
        ),
        Shortcut(tr.scSwitchWindow, Icons.flip_to_front, KeyCombo('`', {Modifier.meta})),
        Shortcut(
          tr.scScreenshot,
          Icons.screenshot_monitor,
          KeyCombo('4', {Modifier.meta, Modifier.shift}),
        ),
        Shortcut(
          tr.scForceQuit,
          Icons.monitor_heart_outlined,
          KeyCombo('escape', {Modifier.meta, Modifier.alt}),
        ),
        Shortcut(tr.scQuitApp, Icons.close, KeyCombo('q', {Modifier.meta})),
        Shortcut(tr.scLock, Icons.lock_outline, KeyCombo('q', {Modifier.meta, Modifier.ctrl})),
        Shortcut(tr.scRefresh, Icons.refresh, KeyCombo('r', {Modifier.meta})),
      ],
      TargetOs.linux => <Shortcut>[
        Shortcut(tr.scActivities, Icons.apps, KeyCombo('meta', {})),
        Shortcut(tr.scShowDesktop, Icons.desktop_windows_outlined, KeyCombo('d', {Modifier.meta})),
        Shortcut(tr.scTerminal, Icons.terminal, KeyCombo('t', {Modifier.ctrl, Modifier.alt})),
        Shortcut(tr.scScreenshot, Icons.screenshot_monitor, KeyCombo('printscreen', {})),
        Shortcut(tr.scCloseWindow, Icons.close, KeyCombo('f4', {Modifier.alt})),
        Shortcut(tr.scLock, Icons.lock_outline, KeyCombo('l', {Modifier.meta})),
        Shortcut(tr.scRefresh, Icons.refresh, KeyCombo('f5', {})),
      ],
    };
    return [...common, ...specific];
  }

  KeyCombo get switchApp =>
      this == TargetOs.macos ? KeyCombo('tab', {Modifier.meta}) : KeyCombo('tab', {Modifier.alt});

  /// Default custom buttons above the trackpad.
  List<CustomButton> get defaultButtons => [
    CustomButton(tr.scSwitchApp, switchApp),
    CustomButton('←', KeyCombo('left', {})),
    CustomButton('SPACE', KeyCombo('space', {})),
    CustomButton('→', KeyCombo('right', {})),
  ];
}

class KeyCombo {
  const KeyCombo(this.key, this.mods);

  final String key;
  final Set<Modifier> mods;

  Map<String, Object?> toJson() => {
    'k': key,
    'mods': [for (final m in mods) m.name],
  };

  static KeyCombo fromJson(Map<String, Object?> j) => KeyCombo(j['k'] as String? ?? 'space', {
    for (final m in (j['mods'] as List? ?? const []))
      Modifier.values.firstWhere((e) => e.name == m, orElse: () => Modifier.ctrl),
  });
}

class Shortcut {
  const Shortcut(this.label, this.icon, this.combo);

  final String label;
  final IconData icon;
  final KeyCombo combo;
}

class CustomButton {
  const CustomButton(this.label, this.combo);

  final String label;
  final KeyCombo combo;

  Map<String, Object?> toJson() => {'label': label, ...combo.toJson()};

  static CustomButton fromJson(Map<String, Object?> j) =>
      CustomButton(j['label'] as String? ?? '?', KeyCombo.fromJson(j));
}

/// Keys offered when creating a custom button.
const List<String> selectableKeys = [
  'a',
  'b',
  'c',
  'd',
  'e',
  'f',
  'g',
  'h',
  'i',
  'j',
  'k',
  'l',
  'm',
  'n',
  'o',
  'p',
  'q',
  'r',
  's',
  't',
  'u',
  'v',
  'w',
  'x',
  'y',
  'z',
  '0',
  '1',
  '2',
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  'space',
  'enter',
  'tab',
  'escape',
  'backspace',
  'delete',
  'up',
  'down',
  'left',
  'right',
  'home',
  'end',
  'pageup',
  'pagedown',
  'f1',
  'f2',
  'f3',
  'f4',
  'f5',
  'f6',
  'f7',
  'f8',
  'f9',
  'f10',
  'f11',
  'f12',
  'play_pause',
  'next',
  'prev',
  'mute',
  'vol_up',
  'vol_down',
];

String keyLabel(String k) => switch (k) {
  'space' => 'Space',
  'enter' => 'Enter',
  'tab' => 'Tab',
  'escape' => 'Esc',
  'backspace' => 'Backspace',
  'delete' => 'Del',
  'up' => '↑',
  'down' => '↓',
  'left' => '←',
  'right' => '→',
  'home' => 'Home',
  'end' => 'End',
  'pageup' => 'PgUp',
  'pagedown' => 'PgDn',
  'play_pause' => tr.keyPlayPause,
  'next' => tr.keyNextTrack,
  'prev' => tr.keyPrevTrack,
  'mute' => tr.keyMute,
  'vol_up' => tr.keyVolUp,
  'vol_down' => tr.keyVolDown,
  'meta' => 'Meta',
  'printscreen' => 'PrtSc',
  _ when k.length == 1 => k.toUpperCase(),
  _ => k.toUpperCase(),
};

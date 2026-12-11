import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show Bidi;

import '../../app.dart';
import '../../core/protocol.dart';
import '../../core/text_diff.dart';
import '../../l10n/l10n.dart';
import '../../services.dart';

/// A text field that types on the computer as you type on the phone.
///
/// The field starts with an invisible sentinel character so that pressing
/// backspace on an "empty" field still produces an event we can forward.
class LiveTypingField extends StatefulWidget {
  const LiveTypingField({super.key, this.autofocus = false, this.hint});

  final bool autofocus;

  /// Placeholder text; "Type here…" in the app's language when null.
  final String? hint;

  @override
  State<LiveTypingField> createState() => _LiveTypingFieldState();
}

class _LiveTypingFieldState extends State<LiveTypingField> {
  static const _sentinel = '​';

  final s = Services.instance;
  final _focus = FocusNode();
  late final TextEditingController _ctrl = TextEditingController(text: _sentinel)
    ..selection = const TextSelection.collapsed(offset: 1);
  String _last = _sentinel;

  /// Follows what is typed: Arabic text runs right-to-left even in the
  /// English UI, and English text left-to-right in the Arabic UI.
  TextDirection? _dir;

  void _updateDirection(String text) {
    final TextDirection? dir = Bidi.startsWithRtl(text)
        ? TextDirection.rtl
        : Bidi.startsWithLtr(text)
        ? TextDirection.ltr
        : null;
    if (dir != _dir) setState(() => _dir = dir);
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _reset([String rest = '']) {
    _last = _sentinel + rest;
    _updateDirection(rest);
    _ctrl.value = TextEditingValue(
      text: _last,
      selection: TextSelection.collapsed(offset: _last.length),
    );
  }

  void _backspaces(int n) {
    for (var i = 0; i < n; i++) {
      s.connection.send(Msg.key('backspace', mods: s.modifiers.active));
    }
  }

  void _changed(String v) {
    if (!v.startsWith(_sentinel)) {
      // Backspace on an empty field: forward it and restore the sentinel.
      _backspaces(1);
      _reset(v);
      return;
    }
    final d = diffText(_last.substring(1), v.substring(1));
    if (s.modifiers.any && d.backspaces == 0 && d.insert.runes.length == 1) {
      // A modifier is active: send a shortcut (e.g. Ctrl+C), not text.
      s.connection.send(Msg.key(d.insert, mods: s.modifiers.consume()));
      _reset(_last.substring(1));
      return;
    }
    _backspaces(d.backspaces);
    if (d.insert.isNotEmpty) s.connection.send(Msg.text(d.insert));
    _last = v;
    _updateDirection(v);
  }

  void _submitted(String _) {
    s.connection.send(Msg.key('enter', mods: s.modifiers.consume()));
    _reset();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      focusNode: _focus,
      autofocus: widget.autofocus,
      textDirection: _dir,
      autocorrect: false,
      enableSuggestions: true,
      textInputAction: TextInputAction.send,
      onChanged: _changed,
      onSubmitted: _submitted,
      style: TextStyle(fontSize: 18, color: context.pal.ink),
      decoration: InputDecoration(
        hintText: widget.hint ?? context.l10n.typeHere,
        filled: true,
        fillColor: context.pal.surface,
        prefixIcon: Icon(Icons.keyboard_outlined, color: context.pal.accent),
        suffixIcon: IconButton(
          tooltip: context.l10n.clearField,
          icon: const Icon(Icons.clear),
          onPressed: _reset,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

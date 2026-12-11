import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app.dart';
import '../../core/protocol.dart';
import '../../services.dart';
import '../../l10n/l10n.dart';

/// Converts finger movement into whole wheel notches, keeping the remainder.
class ScrollAccumulator {
  double _x = 0, _y = 0;

  /// [dx]/[dy] are finger deltas in logical pixels.
  (int, int) add(double dx, double dy, {required double speed, required bool natural}) {
    final step = 22 / speed;
    final sign = natural ? -1 : 1;
    _x += dx;
    _y += dy;
    final nx = (_x / step).truncate();
    final ny = (_y / step).truncate();
    _x -= nx * step;
    _y -= ny * step;
    return (nx * sign, ny * sign);
  }

  void reset() => _x = _y = 0;
}

/// The touchpad:
/// * one finger moves the pointer
/// * tap = left click, two-finger tap = right click, three-finger tap = middle
/// * two fingers = scroll (vertical and horizontal)
/// * hold still, then move = drag
class TrackpadSurface extends StatefulWidget {
  const TrackpadSurface({super.key});

  @override
  State<TrackpadSurface> createState() => _TrackpadSurfaceState();
}

class _TrackpadSurfaceState extends State<TrackpadSurface> {
  final s = Services.instance;
  final Map<int, Offset> _pointers = {};
  final _scroll = ScrollAccumulator();
  int _maxPointers = 0;
  DateTime _downAt = DateTime.now();
  double _travel = 0;
  bool _dragging = false;
  Timer? _holdTimer;
  double _fracX = 0, _fracY = 0;

  static const _tapSlop = 12.0;
  static const _tapTime = Duration(milliseconds: 260);
  static const _holdTime = Duration(milliseconds: 420);

  @override
  void dispose() {
    _holdTimer?.cancel();
    if (_dragging) s.connection.send(Msg.button(MouseButton.left, action: PressAction.up));
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      _downAt = DateTime.now();
      _maxPointers = 1;
      _travel = 0;
      _holdTimer?.cancel();
      _holdTimer = Timer(_holdTime, () {
        if (_pointers.length == 1 && _travel < _tapSlop) {
          _dragging = true;
          s.connection.send(Msg.button(MouseButton.left, action: PressAction.down));
          if (s.settings.haptics) HapticFeedback.mediumImpact();
          setState(() {});
        }
      });
    } else {
      _maxPointers = max(_maxPointers, _pointers.length);
      _holdTimer?.cancel();
      _scroll.reset();
    }
  }

  void _move(PointerMoveEvent e) {
    final prev = _pointers[e.pointer];
    if (prev == null) return;
    _pointers[e.pointer] = e.localPosition;
    final d = e.localPosition - prev;
    _travel += d.distance;
    if (_travel > _tapSlop && !_dragging) _holdTimer?.cancel();

    if (_pointers.length == 1) {
      _movePointer(d);
    } else if (_pointers.length == 2) {
      // Each of the two fingers reports its own move: average them.
      final (nx, ny) = _scroll.add(
        d.dx / 2,
        d.dy / 2,
        speed: s.settings.scrollSpeed,
        natural: s.settings.naturalScroll,
      );
      if (nx != 0 || ny != 0) s.connection.send(Msg.scroll(dx: nx, dy: ny));
    }
  }

  void _movePointer(Offset d) {
    // Mild acceleration: slow moves stay precise, fast flicks go far.
    final speed = d.distance;
    final accel = 1.0 + ((speed - 2).clamp(0, 25) * 0.06);
    final factor = 1.6 * s.settings.pointerSpeed * accel;
    final x = d.dx * factor + _fracX;
    final y = d.dy * factor + _fracY;
    final ix = x.truncate(), iy = y.truncate();
    _fracX = x - ix;
    _fracY = y - iy;
    if (ix != 0 || iy != 0) s.connection.send(Msg.move(ix, iy));
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty) return;
    _holdTimer?.cancel();
    _scroll.reset();
    if (_dragging) {
      _dragging = false;
      s.connection.send(Msg.button(MouseButton.left, action: PressAction.up));
      setState(() {});
      return;
    }
    if (cancelled || !s.settings.tapToClick) return;
    final quick = DateTime.now().difference(_downAt) < _tapTime;
    if (quick && _travel < _tapSlop * _maxPointers) {
      final b = switch (_maxPointers) {
        1 => MouseButton.left,
        2 => MouseButton.right,
        _ => MouseButton.middle,
      };
      s.connection.send(Msg.button(b, mods: s.modifiers.consume()));
      s.haptic();
    }
  }

  @override
  Widget build(BuildContext context) {
    final os = s.connection.os;
    final t = context.l10n;
    final noun = switch (os.name) {
      'macos' => 'Mac',
      'windows' => 'PC',
      _ => t.computerLower,
    };
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (e) => _up(e, cancelled: true),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: context.pal.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: _dragging ? context.pal.accent : context.pal.line,
            width: _dragging ? 2 : 1,
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _dragging ? Icons.pan_tool_alt : Icons.touch_app_outlined,
                  color: context.pal.accent,
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  _dragging ? t.dragging : t.trackpadHero(noun),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, color: context.pal.ink),
                ),
                const SizedBox(height: 10),
                Text(
                  t.trackpadHelp,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.pal.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Vertical strip on the side of the touchpad: drag to scroll.
class ScrollStrip extends StatefulWidget {
  const ScrollStrip({super.key});

  @override
  State<ScrollStrip> createState() => _ScrollStripState();
}

class _ScrollStripState extends State<ScrollStrip> {
  final s = Services.instance;
  final _acc = ScrollAccumulator();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _acc.reset(),
      onVerticalDragUpdate: (d) {
        final (_, ny) = _acc.add(
          0,
          d.delta.dy,
          speed: s.settings.scrollSpeed * 1.4,
          natural: s.settings.naturalScroll,
        );
        if (ny != 0) {
          s.connection.send(Msg.scroll(dy: ny));
          if (s.settings.haptics) HapticFeedback.selectionClick();
        }
      },
      child: Container(
        width: 52,
        decoration: BoxDecoration(
          color: context.pal.surfaceHigh,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Center(
          child: RotatedBox(
            quarterTurns: 3,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.scrollStrip,
                  style: TextStyle(
                    letterSpacing: context.letterSpacing(3),
                    color: context.pal.muted,
                  ),
                ),
                SizedBox(width: 8),
                RotatedBox(
                  quarterTurns: 1,
                  child: Icon(Icons.unfold_more, color: context.pal.accent, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

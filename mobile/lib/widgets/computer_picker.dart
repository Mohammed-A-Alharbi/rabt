import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/connection.dart';
import '../core/storage.dart';
import '../features/pair/pair_screen.dart';
import '../l10n/l10n.dart';
import '../services.dart';

/// Before a feature starts: with more than one paired computer, asks which
/// one to use and switches to it. Returns false if the sheet was dismissed.
///
/// With one computer (or none) nothing is asked: the feature screen
/// connects, or offers pairing, by itself.
Future<bool> chooseComputer(BuildContext context) async {
  final conn = Services.instance.connection;
  if (conn.computers.length < 2) {
    final only = conn.computers.firstOrNull;
    if (only != null && !conn.isConnected) unawaited(conn.use(only));
    return true;
  }
  final picked = await showModalBottomSheet<SavedComputer>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const ComputerPicker(),
  );
  if (picked == null) return false;
  // Not awaited: the feature opens at once and shows "Connecting…" until
  // a link is up.
  unawaited(conn.use(picked));
  return true;
}

class ComputerPicker extends StatefulWidget {
  const ComputerPicker({super.key});

  @override
  State<ComputerPicker> createState() => _ComputerPickerState();
}

class _ComputerPickerState extends State<ComputerPicker> {
  final s = Services.instance;

  @override
  void initState() {
    super.initState();
    // Listen for beacons while the sheet is open, to mark computers nearby.
    s.pairScreenOpen(true);
  }

  @override
  void dispose() {
    s.pairScreenOpen(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([s.connection, s.discovery]),
      builder: (context, _) {
        final conn = s.connection;
        final nearby = {for (final d in s.discovery.computers) d.fingerprintPrefix};
        // The computer in use first, then the order they were last paired.
        final list = [...conn.computers]
          ..sort((a, b) => (_isCurrent(b) ? 1 : 0) - (_isCurrent(a) ? 1 : 0));
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.chooseComputerTitle,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(t.chooseComputerHint, style: TextStyle(color: context.pal.muted)),
                const SizedBox(height: 12),
                for (final c in list)
                  _ComputerOption(
                    computer: c,
                    current: _isCurrent(c),
                    nearby: nearby.contains(c.fingerprint.substring(0, 16)),
                  ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context)
                      ..pop()
                      ..push(MaterialPageRoute<void>(builder: (_) => const PairScreen()));
                  },
                  icon: const Icon(Icons.add),
                  label: Text(t.pairAnotherComputer),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isCurrent(SavedComputer c) => s.connection.current?.fingerprint == c.fingerprint;
}

class _ComputerOption extends StatelessWidget {
  const _ComputerOption({required this.computer, required this.current, required this.nearby});

  final SavedComputer computer;
  final bool current;
  final bool nearby;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    final t = context.l10n;
    final live = current
        ? [
            for (final l in conn.links.values)
              if (l.isConnected) l.transport.label,
          ]
        : const <String>[];
    final connecting = current && live.isEmpty && conn.state == LinkState.connecting;
    final (String status, Color dot) = live.isNotEmpty
        ? ('${t.connectedLower} · ${live.join(' + ')}', context.pal.accent)
        : connecting
        ? (t.connecting, Colors.orange)
        : nearby
        ? (t.computerNearby, context.pal.accent)
        : (t.computerNotSeen, context.pal.muted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.pal.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).pop(computer),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: current ? context.pal.accent : context.pal.line,
                width: current ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(computer.os.icon, size: 30, color: context.pal.ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        computer.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${computer.os.label} · $status',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: context.pal.muted, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (current) Icon(Icons.check_circle, color: context.pal.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

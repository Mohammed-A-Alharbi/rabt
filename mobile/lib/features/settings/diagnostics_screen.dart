import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/connection.dart';
import '../../services.dart';
import '../../l10n/l10n.dart';

/// Measures each link's round trip precisely (200 pings, 20 ms apart) and
/// shows the percentiles. This is the time for a message to reach the
/// computer and come back, so one-way input latency is about half of it.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class RttResult {
  RttResult(List<int> samplesUs, this.sent)
    : received = samplesUs.length,
      sorted = [...samplesUs]..sort();

  final int sent;
  final int received;
  final List<int> sorted;

  int pct(double p) {
    if (sorted.isEmpty) return 0;
    final i = ((sorted.length * p).ceil() - 1).clamp(0, sorted.length - 1);
    return sorted[i];
  }

  static String ms(int us) => '${(us / 1000).toStringAsFixed(1)} ms';
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  final Map<Transport, RttResult> _results = {};
  Transport? _running;

  Future<void> _test(Link link) async {
    setState(() => _running = link.transport);
    const count = 200;
    final samples = await link.measureRtt(count: count);
    if (!mounted) return;
    setState(() {
      _results[link.transport] = RttResult(samples, count);
      _running = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.diagnostics)),
      body: ListenableBuilder(
        listenable: conn,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              context.l10n.diagnosticsIntro,
              style: TextStyle(color: context.pal.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            for (final link in conn.links.values) _linkCard(context, link),
          ],
        ),
      ),
    );
  }

  Widget _linkCard(BuildContext context, Link link) {
    final r = _results[link.transport];
    final busy = _running == link.transport;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(link.transport == Transport.usb ? Icons.usb : Icons.wifi),
                const SizedBox(width: 10),
                Text(
                  link.transport.label,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  FilledButton.tonal(
                    onPressed: link.isConnected && _running == null ? () => _test(link) : null,
                    child: Text(context.l10n.test),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (!link.isConnected)
              Text(context.l10n.notConnected, style: TextStyle(color: context.pal.muted))
            else if (r == null)
              Text(context.l10n.tapTest, style: TextStyle(color: context.pal.muted))
            else
              _table(context, r),
          ],
        ),
      ),
    );
  }

  Widget _table(BuildContext context, RttResult r) {
    final t = context.l10n;
    final rows = [
      (t.median, RttResult.ms(r.pct(0.50))),
      ('P95', RttResult.ms(r.pct(0.95))),
      ('P99', RttResult.ms(r.pct(0.99))),
      (t.worst, RttResult.ms(r.sorted.isEmpty ? 0 : r.sorted.last)),
      (t.lost, t.lostOf(r.sent - r.received, r.sent)),
    ];
    return Column(
      children: [
        for (final (k, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text(k, style: TextStyle(color: context.pal.muted)),
                const Spacer(),
                Text(
                  v,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

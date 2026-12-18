import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/connection.dart';
import '../features/pair/pair_screen.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import 'computer_picker.dart';

/// Opens Android's USB tethering settings (the cable network Rabt uses for
/// its USB link). Falls back to the network settings on phones that hide
/// that page.
Future<void> openUsbTethering() async {
  if (!Platform.isAndroid) return;
  try {
    await const MethodChannel('rabt/system').invokeMethod<void>('usbTethering');
  } catch (_) {}
}

/// Opens the connection panel. With [feature], it also lets the user pick
/// which link that feature uses; without it, it shows the routes of all
/// features.
Future<void> showConnectionSheet(BuildContext context, {Feature? feature}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ConnectionSheet(feature: feature),
  );
}

class ConnectionSheet extends StatelessWidget {
  const ConnectionSheet({super.key, this.feature});

  final Feature? feature;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final conn = s.connection;
    return ListenableBuilder(
      listenable: Listenable.merge([conn, conn.latency]),
      builder: (context, _) {
        final c = conn.current ?? conn.computers.firstOrNull;
        final scheme = Theme.of(context).colorScheme;
        final t = context.l10n;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (c == null) ...[
                  Text(
                    t.noComputerPaired,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(t.openDesktopPairQr),
                  const SizedBox(height: 16),
                  _PairButton(),
                ] else ...[
                  Row(
                    children: [
                      Icon(c.os.icon, color: scheme.primary, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                            ),
                            Text(c.os.label, style: TextStyle(color: scheme.outline)),
                          ],
                        ),
                      ),
                      if (conn.computers.length > 1)
                        TextButton.icon(
                          onPressed: () => chooseComputer(context),
                          icon: const Icon(Icons.swap_horiz),
                          label: Text(t.changeComputer),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(t.links, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(t.linksHint, style: TextStyle(color: scheme.outline, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  _LinkTile(transport: Transport.wifi),
                  if (RabtConnection.usbSupported) _LinkTile(transport: Transport.usb),
                  if (Platform.isAndroid && conn.usb.wanted && !conn.usb.isConnected)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: openUsbTethering,
                        icon: const Icon(Icons.settings_ethernet),
                        label: Text(t.openUsbTethering),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(t.useFor, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final f in feature != null ? [feature!] : Feature.values)
                    RouteRow(feature: f),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _PairButton(outlined: true)),
                      const SizedBox(width: 10),
                      if (conn.isConnected)
                        Expanded(
                          child: TextButton.icon(
                            onPressed: conn.disconnect,
                            icon: const Icon(Icons.link_off),
                            label: Text(t.disconnectAll),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PairButton extends StatelessWidget {
  const _PairButton({this.outlined = false});

  final bool outlined;

  @override
  Widget build(BuildContext context) {
    void open() =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PairScreen()));
    const icon = Icon(Icons.qr_code_scanner);
    return outlined
        ? OutlinedButton.icon(onPressed: open, icon: icon, label: Text(context.l10n.pairComputer))
        : SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: open,
              icon: icon,
              label: Text(context.l10n.pairComputer),
            ),
          );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.transport});

  final Transport transport;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    final l = conn.links[transport]!;
    final scheme = Theme.of(context).colorScheme;
    final t = context.l10n;
    final status = switch (l.state) {
      LinkState.connected =>
        '${t.connectedHost(l.host ?? '')}${l.rttMs != null ? ' · ${l.rttMs} ms' : ''}',
      LinkState.connecting => t.connecting,
      LinkState.disconnected when l.wanted => l.error ?? t.retrying,
      LinkState.disconnected => transport == Transport.usb ? t.offNeedsCable : t.off,
    };
    final color = switch (l.state) {
      LinkState.connected => context.pal.accent,
      LinkState.connecting => Colors.orange,
      LinkState.disconnected => l.wanted ? Colors.orange : scheme.outline,
    };
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      margin: const EdgeInsets.only(bottom: 8),
      child: SwitchListTile(
        secondary: Icon(transport == Transport.usb ? Icons.usb : Icons.wifi, color: color),
        title: Text(transport.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(status, maxLines: 2, overflow: TextOverflow.ellipsis),
        value: l.wanted || l.isConnected,
        onChanged: (on) => on ? conn.connectVia(transport) : conn.disconnectVia(transport),
      ),
    );
  }
}

class RouteRow extends StatelessWidget {
  const RouteRow({super.key, required this.feature});

  final Feature feature;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final conn = s.connection;
    final route = s.settings.route(feature);
    final now = conn.transportFor(feature);
    final routes = RabtConnection.usbSupported
        ? LinkRoute.values
        : [LinkRoute.auto, LinkRoute.wifi];
    final scheme = Theme.of(context).colorScheme;
    final t = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(feature.label)),
              Text(
                now == null
                    ? t.notConnectedLower
                    : conn.isFallback(feature)
                    ? t.usingLinkFallback(now.label)
                    : t.usingLink(now.label),
                style: TextStyle(
                  fontSize: 12,
                  color: now == null || conn.isFallback(feature) ? Colors.orange : scheme.outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<LinkRoute>(
              showSelectedIcon: false,
              segments: [for (final r in routes) ButtonSegment(value: r, label: Text(r.label))],
              selected: {routes.contains(route) ? route : LinkRoute.auto},
              onSelectionChanged: (sel) {
                final r = sel.first;
                s.settings.setRoute(feature, r);
                // Choosing a link turns it on.
                if (r == LinkRoute.usb) conn.connectVia(Transport.usb);
                if (r == LinkRoute.wifi) conn.connectVia(Transport.wifi);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner shown at the top of a feature screen when it has no link.
class NotConnectedBanner extends StatelessWidget {
  const NotConnectedBanner({super.key, required this.feature});

  final Feature feature;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    return ListenableBuilder(
      listenable: Listenable.merge([conn, conn.latency]),
      builder: (context, _) {
        if (conn.isConnectedFor(feature)) return const SizedBox.shrink();
        final connecting = conn.state == LinkState.connecting;
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              connecting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link_off, color: Colors.orange),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  connecting
                      ? context.l10n.connectingToComputer
                      : conn.computers.isEmpty
                      ? context.l10n.noComputerPairedDot
                      : context.l10n.notConnectedDot,
                ),
              ),
              FilledButton.tonal(
                onPressed: () => showConnectionSheet(context, feature: feature),
                child: Text(conn.computers.isEmpty ? context.l10n.pair : context.l10n.connect),
              ),
            ],
          ),
        );
      },
    );
  }
}

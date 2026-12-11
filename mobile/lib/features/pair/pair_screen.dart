import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app.dart';
import '../../core/discovery.dart';
import '../../core/protocol.dart';
import '../../services.dart';
import '../../l10n/l10n.dart';

/// Pair with a computer: scan its QR code, pick it from the local network,
/// or type its address and code.
class PairScreen extends StatefulWidget {
  const PairScreen({super.key, this.manualHost});

  /// Pre-fills the manual tab (e.g. `127.0.0.1` for Android USB).
  final String? manualHost;

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final s = Services.instance;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    s.pairScreenOpen(true);
  }

  @override
  void dispose() {
    s.pairScreenOpen(false);
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.connectedTo(s.connection.current?.name ?? context.l10n.computerLower),
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pairDiscovered(DiscoveredComputer c) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => _CodeDialog(name: c.name),
    );
    if (code == null) return;
    await _run(
      () => s.connection.pairManually(
        host: c.address,
        port: c.port,
        code: code,
        fingerprintPrefix: c.fingerprintPrefix,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.manualHost != null ? 2 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.pairAComputer),
          bottom: TabBar(
            tabs: [
              Tab(icon: const Icon(Icons.qr_code_scanner), text: t.tabScan),
              Tab(icon: const Icon(Icons.wifi_find), text: t.tabNearby),
              Tab(icon: const Icon(Icons.edit_outlined), text: t.tabManual),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_busy) ...[
              const LinearProgressIndicator(),
              Material(
                color: context.pal.accentSoft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(Icons.computer, color: context.pal.accent),
                      const SizedBox(width: 10),
                      Expanded(child: Text(t.approveOnComputer)),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null)
              MaterialBanner(
                content: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                ),
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                actions: [
                  TextButton(onPressed: () => setState(() => _error = null), child: Text(t.ok)),
                ],
              ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _ScanTab(onLink: (link) => _run(() => s.connection.pairWithLink(link))),
                  _NearbyTab(onPick: _pairDiscovered),
                  _ManualTab(
                    initialHost: widget.manualHost,
                    onSubmit: (host, port, code) =>
                        _run(() => s.connection.pairManually(host: host, port: port, code: code)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScanTab extends StatefulWidget {
  const _ScanTab({required this.onLink});

  final void Function(PairingLink link) onLink;

  @override
  State<_ScanTab> createState() => _ScanTabState();
}

class _ScanTabState extends State<_ScanTab> {
  bool _handled = false;

  // Rabt Desktop shows a white-on-black code in dark mode. Android's
  // scanner only reads dark-on-light codes, so alternate between normal
  // and inverted reading until a code is found. iOS reads both natively.
  bool _invert = false;
  Timer? _flip;
  late MobileScannerController _controller = MobileScannerController();

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _flip = Timer.periodic(const Duration(milliseconds: 2500), (_) => _toggleInvert());
    }
  }

  Future<void> _toggleInvert() async {
    if (_handled || !mounted) return;
    final old = _controller;
    _invert = !_invert;
    setState(() => _controller = MobileScannerController(invertImage: _invert));
    await old.dispose();
  }

  @override
  void dispose() {
    _flip?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            context.l10n.scanHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: context.pal.muted),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: MobileScanner(
                key: ValueKey(_controller),
                controller: _controller,
                onDetect: (capture) {
                  if (_handled) return;
                  for (final b in capture.barcodes) {
                    final link = PairingLink.tryParse(b.rawValue ?? '');
                    if (link != null) {
                      _handled = true;
                      widget.onLink(link);
                      // Allow another scan if pairing fails.
                      Future.delayed(const Duration(seconds: 3), () => _handled = false);
                      break;
                    }
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyTab extends StatelessWidget {
  const _NearbyTab({required this.onPick});

  final void Function(DiscoveredComputer c) onPick;

  @override
  Widget build(BuildContext context) {
    final discovery = Services.instance.discovery;
    return ListenableBuilder(
      listenable: discovery,
      builder: (context, _) {
        final list = discovery.computers;
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 20),
                  Text(
                    context.l10n.nearbySearching,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.pal.muted, height: 1.4),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final c in list)
              Card(
                elevation: 0,
                color: context.pal.surface,
                child: ListTile(
                  leading: Icon(c.os.icon, color: context.pal.accent),
                  title: Text(c.name),
                  subtitle: Text('${c.os.label} · ${c.address}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onPick(c),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ManualTab extends StatefulWidget {
  const _ManualTab({required this.onSubmit, this.initialHost});

  final String? initialHost;
  final void Function(String host, int port, String code) onSubmit;

  @override
  State<_ManualTab> createState() => _ManualTabState();
}

class _ManualTabState extends State<_ManualTab> {
  late final _host = TextEditingController(text: widget.initialHost ?? '');
  final _port = TextEditingController(text: '$defaultPort');
  final _code = TextEditingController();

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.initialHost == '127.0.0.1')
          Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              context.l10n.usbManualHint,
              style: TextStyle(color: context.pal.muted, height: 1.4),
            ),
          ),
        TextField(
          controller: _host,
          keyboardType: TextInputType.url,
          // Addresses, ports and codes are always written left to right.
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: t.computerAddress,
            hintText: '192.168.1.42',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _port,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: t.port, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: t.pairingCode,
            hintText: t.pairingCodeHint,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Text(t.tofuNote, style: TextStyle(color: context.pal.muted, fontSize: 12.5)),
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => widget.onSubmit(
            _host.text.trim(),
            int.tryParse(_port.text.trim()) ?? defaultPort,
            _code.text.replaceAll(' ', ''),
          ),
          child: Text(t.pair),
        ),
      ],
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.name});

  final String name;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.pairWith(widget.name)),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(
          labelText: context.l10n.codeOnComputer,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (v) => Navigator.pop(context, v.replaceAll(' ', '')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.replaceAll(' ', '')),
          child: Text(context.l10n.pair),
        ),
      ],
    );
  }
}

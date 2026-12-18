import 'dart:io';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/connection.dart';
import '../../core/storage.dart';
import '../../l10n/l10n.dart';
import '../../services.dart';
import '../../widgets/computer_picker.dart';
import '../../widgets/connection_sheet.dart' show openUsbTethering;
import '../../widgets/feature_card.dart';
import '../keyboard/keyboard_screen.dart';
import '../media/media_screen.dart';
import '../pair/pair_screen.dart';
import '../settings/settings_screen.dart';
import '../trackpad/trackpad_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final s = Services.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) s.connection.resume();
  }

  /// Feature screens open even when disconnected; each one can connect
  /// from its own top bar.
  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Opens a feature after asking which computer to use (when there are
  /// several).
  Future<void> _openFeature(Widget screen) async {
    if (await chooseComputer(context) && mounted) _open(screen);
  }

  Future<void> _pair({String? manualHost}) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => PairScreen(manualHost: manualHost)));

  /// Turns a link on or off. Wi-Fi and USB can both be on at once.
  Future<void> _toggleLink(Transport t) async {
    final conn = s.connection;
    if (conn.current == null && conn.computers.isEmpty) {
      await _pair(manualHost: t == Transport.usb ? '127.0.0.1' : null);
      return;
    }
    final l = conn.links[t]!;
    if (l.wanted || l.isConnected) {
      await conn.disconnectVia(t);
      return;
    }
    await conn.connectVia(t);
    if (t != Transport.usb || !mounted || l.isConnected) return;
    final atCable = await conn.cableFingerprints();
    if (!mounted) return;
    if (atCable.isEmpty) {
      // The cable works through adb (USB debugging) or USB tethering. Only
      // when neither got through, point to the tethering switch.
      if (Platform.isAndroid) _showUsbHelp();
      return;
    }
    // The cable goes to another paired computer: offer to switch to it.
    final other = conn.computers.where((c) => atCable.contains(c.fingerprint)).firstOrNull;
    final tr = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(l.error ?? tr.usbOtherComputer(other?.name ?? tr.anotherComputer)),
        action: other == null
            ? null
            : SnackBarAction(label: tr.switchComputer, onPressed: () => conn.use(other)),
      ),
    );
  }

  void _showUsbHelp() {
    final t = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(t.usbTetheringOff),
        action: SnackBarAction(label: t.openSettings, onPressed: openUsbTethering),
      ),
    );
  }

  String _linkSubtitle(Transport t) {
    final l = s.connection.links[t]!;
    final t10n = context.l10n;
    if (t == Transport.usb && !RabtConnection.usbSupported) return t10n.usbAndroidOnly;
    return switch (l.state) {
      LinkState.connected => l.rttMs != null ? t10n.onWithMs(l.rttMs!) : t10n.on,
      LinkState.connecting => t10n.connecting,
      LinkState.disconnected when l.wanted => t10n.retrying,
      LinkState.disconnected => t == Transport.usb ? t10n.tapToUseCable : t10n.tapToConnect,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('Rabt', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 24)),
        actions: [
          IconButton(
            tooltip: t.pairAComputer,
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _pair,
          ),
          IconButton(
            tooltip: t.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.connection, s.mic, s.camera]),
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _ConnectionCard(onPair: _pair),
                  const SizedBox(height: 26),
                  // Wraps onto two lines when large text doesn't fit on one.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 12,
                    children: [
                      Text(
                        t.availableFeatures,
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                      ),
                      Text(t.useYourPhoneAs, style: TextStyle(color: context.pal.muted)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _MediaCard(onOpen: () => _openFeature(const MediaScreen())),
                  const SizedBox(height: 14),
                  // Two cards side by side, as tall as their content needs at
                  // any text size, in either language.
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _features()[0]),
                        const SizedBox(width: 14),
                        Expanded(child: _features()[1]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  _SectionTitle(
                    icon: Icons.link,
                    title: t.connectionMethod,
                    subtitle: t.connectionMethodHint,
                  ),
                  const SizedBox(height: 12),
                  ListenableBuilder(
                    listenable: s.connection.latency,
                    builder: (context, _) => Row(
                      children: [
                        Expanded(
                          child: _MethodTile(
                            icon: Icons.usb,
                            title: 'USB',
                            subtitle: _linkSubtitle(Transport.usb),
                            selected: s.connection.usb.isConnected,
                            onTap: () => _toggleLink(Transport.usb),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _MethodTile(
                            icon: Icons.wifi,
                            title: 'Wi-Fi',
                            subtitle: _linkSubtitle(Transport.wifi),
                            selected: s.connection.wifi.isConnected,
                            onTap: () => _toggleLink(Transport.wifi),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (s.connection.computers.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _SectionTitle(
                      icon: Icons.computer,
                      title: t.yourComputers,
                      subtitle: t.yourComputersHint,
                    ),
                    const SizedBox(height: 8),
                    for (final c in s.connection.computers) _ComputerTile(computer: c),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _features() {
    final connected = s.connection.isConnectedFor(Feature.input);
    final t = context.l10n;
    return [
      FeatureCard(
        icon: Icons.touch_app_outlined,
        title: t.trackpad,
        subtitle: t.trackpadSubtitle,
        blobColor: context.pal.trackpadTint,
        enabled: connected,
        actionIcon: Icons.near_me_outlined,
        actionLabel: t.start,
        onAction: () => _openFeature(const TrackpadScreen()),
        onOpen: () => _openFeature(const TrackpadScreen()),
      ),
      FeatureCard(
        icon: Icons.keyboard,
        title: t.keyboard,
        subtitle: t.keyboardSubtitle,
        blobColor: context.pal.keyboardTint,
        enabled: connected,
        actionIcon: Icons.keyboard_outlined,
        actionLabel: t.start,
        onAction: () => _openFeature(const KeyboardScreen()),
        onOpen: () => _openFeature(const KeyboardScreen()),
      ),
    ];
  }
}

/// One card for microphone + camera, each with its own on/off toggle.
class _MediaCard extends StatelessWidget {
  const _MediaCard({required this.onOpen});

  /// Opens the media screen (asking which computer first).
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = Services.instance;
    final t = context.l10n;
    // Asks which computer first; if that one isn't connected yet, the
    // media screen opens and shows the connection progress.
    Future<void> needLink(Feature f, VoidCallback start) async {
      if (!await chooseComputer(context)) return;
      if (s.connection.isConnectedFor(f)) {
        start();
      } else if (context.mounted) {
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaScreen()));
      }
    }

    return Material(
      color: context.pal.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: context.pal.line),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Blob(
                    color: context.pal.micTint,
                    size: 46,
                    child: Icon(Icons.mic, size: 30, color: context.pal.ink),
                  ),
                  const SizedBox(width: 4),
                  Blob(
                    color: context.pal.cameraTint,
                    size: 46,
                    child: Icon(Icons.photo_camera, size: 28, color: context.pal.ink),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.micAndCamera,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          t.micAndCameraSubtitle,
                          style: TextStyle(color: context.pal.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Toggle(
                      on: s.mic.active,
                      icon: s.mic.muted ? Icons.mic_off : Icons.mic,
                      label: !s.mic.active ? t.micOff : (s.mic.muted ? t.micMuted : t.micOn),
                      onTap: () =>
                          s.mic.active ? s.mic.stop() : needLink(Feature.microphone, s.mic.start),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Toggle(
                      on: s.camera.active,
                      icon: s.camera.hidden ? Icons.videocam_off : Icons.videocam,
                      label: !s.camera.active
                          ? t.cameraOff
                          : (s.camera.hidden ? t.cameraHidden : t.cameraOn),
                      onTap: () => s.camera.active
                          ? s.camera.stop()
                          : needLink(Feature.camera, s.camera.start),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.on, required this.icon, required this.label, required this.onTap});

  final bool on;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? Colors.white : context.pal.ink;
    return Material(
      color: on ? context.pal.accent : context.pal.surfaceHigh,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.onPair});

  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Only this card redraws when a latency reading arrives.
    listenable: Services.instance.connection.latency,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final conn = Services.instance.connection;
    final c = conn.current;
    final t = context.l10n;

    final (String title, String subtitle, Widget action) = switch (conn.state) {
      LinkState.connected => (
        c?.name ?? t.computer,
        [
          for (final l in conn.links.values)
            if (l.isConnected) '${l.transport.label}${l.rttMs != null ? ' ${l.rttMs} ms' : ''}',
        ].join('  ·  '),
        _PillButton(icon: Icons.link_off, label: t.disconnect, onTap: conn.disconnect),
      ),
      LinkState.connecting => (
        t.connecting,
        c != null ? t.lookingFor(c.name) : t.pairing,
        _PillButton(icon: Icons.close, label: t.cancel, onTap: conn.disconnect),
      ),
      LinkState.disconnected when c != null => (
        t.notConnected,
        conn.lastError ?? t.lastUsed(c.name),
        _PillButton(icon: Icons.refresh, label: t.reconnect, onTap: () => conn.use(c)),
      ),
      LinkState.disconnected => (
        t.connectYourComputer,
        conn.lastError ?? t.installDesktopHint,
        _PillButton(icon: Icons.qr_code_scanner, label: t.pairComputer, onTap: onPair),
      ),
    };

    final dot = switch (conn.state) {
      LinkState.connected => context.pal.accent,
      LinkState.connecting => Colors.orange,
      LinkState.disconnected => context.pal.muted,
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.pal.accentSoft, context.pal.surface],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(subtitle, style: TextStyle(color: context.pal.muted, height: 1.3)),
                const SizedBox(height: 16),
                action,
              ],
            ),
          ),
          const SizedBox(width: 12),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(c?.os.icon ?? Icons.laptop, size: 72, color: context.pal.ink),
              PositionedDirectional(
                end: -10,
                bottom: 0,
                child: Icon(Icons.smartphone, size: 36, color: context.pal.accent),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.pal.surface,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: context.pal.accent, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text(subtitle, style: TextStyle(color: context.pal.muted, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.pal.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? context.pal.accent : context.pal.line,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? context.pal.accent : context.pal.ink, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    Text(
                      subtitle,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.pal.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComputerTile extends StatelessWidget {
  const _ComputerTile({required this.computer});

  final SavedComputer computer;

  @override
  Widget build(BuildContext context) {
    final conn = Services.instance.connection;
    final isCurrent = conn.current?.fingerprint == computer.fingerprint;
    final t = context.l10n;
    return Card(
      elevation: 0,
      color: context.pal.surface,
      margin: const EdgeInsets.only(top: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: Icon(computer.os.icon, color: context.pal.accent),
        title: Text(computer.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${computer.os.label} · ${computer.lastHost ?? computer.hosts.firstOrNull ?? ''}'
          '${isCurrent && conn.isConnected ? ' · ${t.connectedLower}' : ''}',
        ),
        onTap: () => conn.use(computer),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'forget') {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(t.forgetTitle(computer.name)),
                  content: Text(t.forgetBody),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t.forget)),
                  ],
                ),
              );
              if (ok ?? false) await conn.forget(computer);
            } else {
              await conn.use(computer);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'connect', child: Text(t.connect)),
            PopupMenuItem(value: 'forget', child: Text(t.forget)),
          ],
        ),
      ),
    );
  }
}

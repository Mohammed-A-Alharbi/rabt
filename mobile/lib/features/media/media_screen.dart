import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../core/connection.dart';
import '../../l10n/l10n.dart';
import '../../services.dart';
import '../../widgets/connection_sheet.dart';
import '../settings/feature_settings.dart';
import '../trackpad/control_widgets.dart';
import 'camera_service.dart';

/// Microphone and camera in one place: turn on either one, or both.
class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> with KeepAwake {
  final s = Services.instance;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: ConnectionTitle(title: t.micAndCamera, feature: Feature.camera),
        actions: const [FeatureSettingsButton(section: SettingsSection.media)],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([s.mic, s.camera, s.connection]),
          builder: (context, _) {
            final mic = s.mic;
            final cam = s.camera;
            final wide = MediaQuery.sizeOf(context).width >= 700;
            final toggles = IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _ToggleCard(
                      icon: mic.active ? (mic.muted ? Icons.mic_off : Icons.mic) : Icons.mic_none,
                      title: t.featureMicrophone,
                      on: mic.active,
                      status: _status(mic.active, mic.transport, Feature.microphone),
                      level: mic.active && !mic.muted ? mic.level : 0,
                      showLevel: true,
                      onChanged: (_) => _toggleMic(),
                      muteLabel: mic.muted ? t.unmute : t.mute,
                      muted: mic.muted,
                      onMute: mic.active ? () => _tap(mic.toggleMute) : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ToggleCard(
                      icon: cam.active ? Icons.videocam : Icons.videocam_off_outlined,
                      title: t.featureCamera,
                      on: cam.active,
                      status: _status(cam.active, cam.transport, Feature.camera),
                      onChanged: (_) => _toggleCamera(),
                      muteLabel: cam.hidden ? t.showVideo : t.hideVideo,
                      muted: cam.hidden,
                      onMute: cam.active ? () => _tap(cam.toggleHidden) : null,
                    ),
                  ),
                ],
              ),
            );
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                const NotConnectedBanner(feature: Feature.camera),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 760 : double.infinity),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        toggles,
                        if (mic.error != null) _Error(mic.error!),
                        if (cam.error != null) _Error(cam.error!),
                        const SizedBox(height: 16),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (cam.active) _cameraPanel(),
                              if (mic.active) _micPanel(),
                              if (!mic.active && !cam.active) _hint(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _tap(VoidCallback f) {
    f();
    s.haptic();
  }

  String _status(bool on, Transport? t, Feature f) {
    final l = context.l10n;
    if (!on) return l.off;
    if (f == Feature.microphone && s.mic.muted) return l.mutedStillConnected;
    if (f == Feature.camera && s.camera.hidden) return l.hiddenSendingBlack;
    if (t == null) return l.waitingForConnection;
    return l.onVia(t.label);
  }

  void _toggleMic() {
    if (!s.mic.active && !s.connection.isConnectedFor(Feature.microphone)) {
      showConnectionSheet(context, feature: Feature.microphone);
      return;
    }
    s.mic.toggle();
    s.haptic();
  }

  void _toggleCamera() {
    if (!s.camera.active && !s.connection.isConnectedFor(Feature.camera)) {
      showConnectionSheet(context, feature: Feature.camera);
      return;
    }
    s.camera.toggle();
    s.haptic();
  }

  Widget _cameraPanel() {
    final cam = s.camera;
    final t = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 440),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: AspectRatio(
                key: ValueKey(cam.landscape),
                aspectRatio: cam.aspect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: ColoredBox(color: Colors.black, child: _preview(cam)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.crop_landscape),
                label: Text(t.landscape),
              ),
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.crop_portrait),
                label: Text(t.portrait),
              ),
            ],
            selected: {cam.landscape},
            onSelectionChanged: (v) => _tap(() => cam.setLandscape(v.first)),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _CamAction(
              icon: Icons.cameraswitch_outlined,
              label: cam.isFront ? t.cameraFront : t.cameraBack,
              onTap: cam.canSwitch ? () => _tap(cam.switchCamera) : null,
            ),
            _CamAction(
              icon: Icons.rotate_90_degrees_cw_outlined,
              label: t.rotateDegrees(cam.extraRotation),
              onTap: () => _tap(cam.rotate),
            ),
            _CamAction(
              icon: Icons.flip,
              label: t.mirror,
              selected: cam.mirror,
              onTap: () => _tap(() => cam.setMirror(!cam.mirror)),
            ),
            _CamAction(
              icon: Icons.hd_outlined,
              label: 'HD',
              selected: cam.hd,
              onTap: () => _tap(() => cam.setHd(!cam.hd)),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  /// Android: shows the native camera's GPU texture turned and mirrored to
  /// match the stream exactly; the cover fit crops like the stream.
  ///
  /// The stream turns the raw sensor image by `sensor` degrees. When the
  /// camera writes its orientation into the texture (cameraTransform),
  /// Flutter draws it already upright, and the front camera's texture is
  /// selfie-mirrored, which is undone here so the preview matches the
  /// stream. Verified on a Pixel 7 with the front (270°) and back (90°)
  /// cameras against the picture the computer receives.
  Widget _nativePreview(CameraService cam) {
    final ses = cam.session;
    if (ses == null) return const Center(child: CircularProgressIndicator());
    final base = ses.cameraTransform ? 0 : ses.sensor;
    final turns = ((base + cam.extraRotation) % 360) ~/ 90;
    final flip = ses.mirroring != cam.mirror;
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(flip ? -1 : 1, 1, 1),
            child: RotatedBox(
              quarterTurns: turns,
              child: SizedBox(
                width: ses.width.toDouble(),
                height: ses.height.toDouble(),
                child: Texture(textureId: ses.textureId),
              ),
            ),
          ),
        ),
        _fpsBadge(cam),
      ],
    );
  }

  Widget _fpsBadge(CameraService cam) => PositionedDirectional(
    start: 10,
    top: 10,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
      child: Text(
        '${cam.fps} fps · ${cam.landscape ? '16:9' : '9:16'}',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    ),
  );

  /// Shows exactly what the computer receives: same rotation, crop and mirror.
  Widget _preview(CameraService cam) {
    final ctrl = cam.controller;
    if (cam.hidden) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off, size: 44, color: Colors.white54),
            SizedBox(height: 8),
            Text(
              context.l10n.videoHidden,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            Text(
              context.l10n.computerSeesBlack,
              style: TextStyle(color: context.pal.muted, fontSize: 12.5),
            ),
          ],
        ),
      );
    }
    if (CameraService.native) return _nativePreview(cam);
    final size = ctrl?.value.previewSize;
    if (ctrl == null || !ctrl.value.isInitialized || size == null) {
      return const Center(child: CircularProgressIndicator());
    }
    // The preview is drawn upright (portrait); sensor sizes are landscape.
    final upright = Size(size.shortestSide, size.longestSide);
    // Front previews are mirrored by the OS; match what is actually sent.
    final flip = cam.isFront != cam.mirror;
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: RotatedBox(
            quarterTurns: cam.extraRotation ~/ 90,
            child: SizedBox(
              width: upright.width,
              height: upright.height,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(flip ? -1 : 1, 1, 1),
                child: CameraPreview(ctrl),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          start: 10,
          top: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${cam.fps} fps · ${cam.landscape ? '16:9' : '9:16'}',
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _micPanel() {
    final mic = s.mic;
    final conn = s.connection;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.pal.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq, color: context.pal.accent),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: mic.muted ? 0 : mic.level,
                    minHeight: 10,
                    backgroundColor: context.pal.line,
                    color: context.pal.accent,
                  ),
                ),
              ),
            ],
          ),
          if (conn.audioSinkOk == true) ...[
            const SizedBox(height: 8),
            Text(
              context.l10n.playingInto(conn.audioSink ?? ''),
              style: TextStyle(color: context.pal.muted, fontSize: 12.5),
            ),
          ],
          if (conn.audioSinkOk == false)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.l10n.noAudioOutput,
                // Amber is readable on dark surfaces; a deep orange on light ones.
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.amber
                      : Colors.orange.shade900,
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hint() => Padding(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 24),
    child: Text(
      context.l10n.mediaHint,
      textAlign: TextAlign.center,
      style: TextStyle(color: context.pal.muted, height: 1.5),
    ),
  );
}

class _ToggleCard extends StatelessWidget {
  const _ToggleCard({
    required this.icon,
    required this.title,
    required this.on,
    required this.status,
    required this.onChanged,
    this.level,
    this.showLevel = false,
    required this.muteLabel,
    this.muted = false,
    this.onMute,
  });

  final IconData icon;
  final String title;
  final bool on;
  final String status;
  final ValueChanged<bool> onChanged;
  final double? level;
  final bool showLevel;
  final String muteLabel;
  final bool muted;
  final VoidCallback? onMute;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: on ? context.pal.accent.withValues(alpha: 0.16) : context.pal.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onChanged(!on),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? context.pal.accent : context.pal.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 30, color: on ? context.pal.accent : context.pal.muted),
                  const Spacer(),
                  Switch(value: on, onChanged: onChanged),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.pal.ink),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: context.pal.muted),
              ),
              // Every part is always laid out (just dimmed when unused), so
              // the cards never change size when something is toggled.
              const SizedBox(height: 8),
              Opacity(
                opacity: showLevel && on ? 1 : 0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: level ?? 0,
                    minHeight: 4,
                    backgroundColor: context.pal.line,
                    color: context.pal.accent,
                  ),
                ),
              ),
              const Spacer(),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: muted ? Colors.redAccent.withValues(alpha: 0.25) : null,
                  ),
                  onPressed: onMute,
                  icon: Icon(muted ? Icons.visibility_off : Icons.block, size: 18),
                  label: Text(muteLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(text, style: const TextStyle(color: Colors.redAccent)),
  );
}

class _CamAction extends StatelessWidget {
  const _CamAction({required this.icon, required this.label, this.onTap, this.selected = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null
        ? context.pal.line
        : selected
        ? context.pal.bg
        : context.pal.ink;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: selected ? context.pal.accent : context.pal.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              height: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

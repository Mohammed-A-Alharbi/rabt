import 'package:flutter/material.dart';

import '../app.dart';

/// Soft, organic blob behind feature icons.
class Blob extends StatelessWidget {
  const Blob({super.key, required this.color, required this.child, this.size = 96});

  final Color color;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size * 1.35,
      height: size * 0.85,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.only(
          topLeft: Radius.elliptical(size * 0.7, size * 0.5),
          topRight: Radius.elliptical(size * 0.5, size * 0.6),
          bottomLeft: Radius.elliptical(size * 0.55, size * 0.45),
          bottomRight: Radius.elliptical(size * 0.75, size * 0.4),
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class FeatureCard extends StatelessWidget {
  const FeatureCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.blobColor,
    required this.actionIcon,
    required this.actionLabel,
    required this.onAction,
    this.onOpen,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color blobColor;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onOpen;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final buttonColor = active ? context.pal.accent : context.pal.surfaceHigh;
    final fg = active ? Colors.white : context.pal.ink;
    return Material(
      color: context.pal.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: context.pal.line),
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.55,
            child: Column(
              children: [
                Blob(
                  color: blobColor,
                  size: 64,
                  child: Icon(icon, size: 44, color: context.pal.ink),
                ),
                const SizedBox(height: 10),
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.pal.muted, fontSize: 13, height: 1.3),
                ),
                const Spacer(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: buttonColor,
                        borderRadius: BorderRadius.circular(30),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: onAction,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(actionIcon, size: 18, color: fg),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    actionLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (onOpen != null) ...[
                      const SizedBox(width: 6),
                      Material(
                        color: active ? context.pal.micTint : context.pal.surfaceHigh,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onOpen,
                          child: const Padding(
                            padding: EdgeInsets.all(9),
                            child: Icon(Icons.chevron_right, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

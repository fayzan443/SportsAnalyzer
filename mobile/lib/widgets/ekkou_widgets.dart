import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/ekkou_theme.dart';

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = 12,
    this.borderColor,
    this.tint,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? borderColor;
  final Color? tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // No BackdropFilter — blur on every card makes taps/scrolls feel laggy on phones.
    final panel = Container(
      padding: padding ?? const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tint ?? EkkoUColors.surfaceContainer.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? EkkoUColors.outlineMuted),
      ),
      child: child,
    );

    if (onTap == null) return panel;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        borderRadius: BorderRadius.circular(borderRadius),
        splashColor: EkkoUColors.voltGreen.withValues(alpha: 0.18),
        highlightColor: EkkoUColors.voltGreen.withValues(alpha: 0.08),
        child: panel,
      ),
    );
  }
}

class VoltButton extends StatelessWidget {
  const VoltButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.outlined = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool enabled;
  final bool outlined;
  final bool expand;

  void _handlePress() {
    if (!enabled || onPressed == null) return;
    HapticFeedback.lightImpact();
    onPressed!();
  }

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, style: EkkoUText.labelMd(color: outlined ? EkkoUColors.onSurface : EkkoUColors.onPrimary)),
        if (icon != null) ...[
          const SizedBox(width: 8),
          Icon(icon, size: 20, color: outlined ? EkkoUColors.onSurface : EkkoUColors.onPrimary),
        ],
      ],
    );

    if (outlined) {
      return SizedBox(
        width: expand ? double.infinity : null,
        child: OutlinedButton(
          onPressed: enabled ? _handlePress : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: EkkoUColors.onSurface,
            side: const BorderSide(color: EkkoUColors.outline),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            splashFactory: InkRipple.splashFactory,
          ),
          child: child,
        ),
      );
    }

    return SizedBox(
      width: expand ? double.infinity : null,
      child: ElevatedButton(
        onPressed: enabled ? _handlePress : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: enabled ? EkkoUColors.voltGreen : EkkoUColors.voltGreen.withValues(alpha: 0.5),
          foregroundColor: EkkoUColors.onPrimary,
          disabledBackgroundColor: EkkoUColors.voltGreen.withValues(alpha: 0.5),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          elevation: enabled ? 6 : 0,
          shadowColor: EkkoUColors.voltGreen.withValues(alpha: 0.45),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          splashFactory: InkRipple.splashFactory,
        ),
        child: child,
      ),
    );
  }
}

class EkkoUHeader extends StatelessWidget implements PreferredSizeWidget {
  const EkkoUHeader({
    super.key,
    this.stepLabel,
    this.progress,
    this.showAvatar = false,
  });

  final String? stepLabel;
  final double? progress;
  final bool showAvatar;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: EkkoUColors.surfaceContainer,
        border: Border(bottom: BorderSide(color: EkkoUColors.outlineMuted)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.analytics_outlined, color: EkkoUColors.voltGreen, size: 22),
                  const SizedBox(width: 8),
                  Text('EkkoU', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
                ],
              ),
              if (stepLabel != null)
                Row(
                  children: [
                    Text(stepLabel!.toUpperCase(), style: EkkoUText.labelSm()),
                    if (progress != null) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            backgroundColor: EkkoUColors.surfaceVariant,
                            color: EkkoUColors.voltGreen,
                            minHeight: 4,
                          ),
                        ),
                      ),
                    ],
                  ],
                )
              else if (showAvatar)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      context.push('/profile');
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: EkkoUColors.dataBlue.withValues(alpha: 0.5)),
                        color: EkkoUColors.surfaceVariant,
                      ),
                      child: const Icon(Icons.person, color: EkkoUColors.dataBlue, size: 22),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class EkkoUTextField extends StatelessWidget {
  const EkkoUTextField({
    super.key,
    required this.label,
    required this.controller,
    this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.suffix,
  });

  final String label;
  final TextEditingController controller;
  final IconData? icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
        const SizedBox(height: 8),
        Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: EkkoUColors.outlineMuted)),
          ),
          child: Row(
            children: [
              if (icon != null) Icon(icon, color: EkkoUColors.onSurfaceVariant, size: 20),
              if (icon != null) const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscureText,
                  keyboardType: keyboardType,
                  style: EkkoUText.bodyMd(),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintStyle: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.4)),
                  ),
                ),
              ),
              if (suffix != null) suffix!,
            ],
          ),
        ),
      ],
    );
  }
}

class MeshBackground extends StatelessWidget {
  const MeshBackground({super.key, required this.child, this.showGrid = false});

  final Widget child;
  final bool showGrid;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: EkkoUColors.surface,
      child: Stack(
        children: [
          if (showGrid) CustomPaint(painter: _GridPainter(), size: Size.infinite),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topLeft,
                  radius: 1.15,
                  colors: [EkkoUColors.voltGreen.withValues(alpha: 0.14), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomRight,
                  radius: 1.1,
                  colors: [EkkoUColors.dataBlue.withValues(alpha: 0.12), Colors.transparent],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = EkkoUColors.outline.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    const step = 40.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class EkkoUBottomNav extends StatelessWidget {
  const EkkoUBottomNav({super.key, required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.home_outlined, 'Home', EkkoUColors.voltGreen),
    (Icons.query_stats_outlined, 'Analysis', EkkoUColors.dataBlue),
    (Icons.videocam_outlined, 'Record', EkkoUColors.warmOrange),
    (Icons.assessment_outlined, 'Reports', EkkoUColors.softTeal),
    (Icons.person_outline, 'Profile', EkkoUColors.violet),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: EkkoUColors.surfaceContainer,
        border: const Border(top: BorderSide(color: EkkoUColors.outlineMuted)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: List.generate(_items.length, (i) {
              final active = i == currentIndex;
              final color = _items[i].$3;
              return Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTap(i);
                    },
                    splashColor: color.withValues(alpha: 0.2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: active ? color.withValues(alpha: 0.18) : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(
                            _items[i].$1,
                            color: active ? color : EkkoUColors.onSurfaceVariant,
                            size: active ? 26 : 24,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _items[i].$2.toUpperCase(),
                          style: EkkoUText.labelSm(
                            color: active ? color : EkkoUColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// Colored section label used across screens for clearer hierarchy.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color = EkkoUColors.voltGreen});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 8),
        Text(text, style: EkkoUText.labelMd(color: color)),
      ],
    );
  }
}

/// Compact colored metric tile.
class ColorStatCard extends StatelessWidget {
  const ColorStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      borderColor: color.withValues(alpha: 0.4),
      tint: color.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 6),
              ],
              Expanded(child: Text(label, style: EkkoUText.labelSm(color: color))),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: EkkoUText.headlineMd(color: Colors.white)),
        ],
      ),
    );
  }
}

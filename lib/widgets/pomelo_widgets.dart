import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../desktop/desktop_theme.dart';
import '../theme/pomelo_theme.dart';

List<BoxShadow> pomeloCardShadows(
  PomeloColors c, {
  double blur = 20,
  double offsetY = 6,
}) {
  return [
    BoxShadow(
      color: c.shadowCard,
      blurRadius: blur,
      offset: Offset(0, offsetY),
    ),
  ];
}

class PomeloCard extends StatelessWidget {
  const PomeloCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 20,
    this.borderWidth = 1.2,
    this.shadows,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;
  final double borderWidth;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final interactive = onTap != null || onLongPress != null;
    final radius = BorderRadius.circular(borderRadius);
    final effectiveBorder = borderColor != null
        ? Border.all(color: borderColor!, width: borderWidth)
        : (c.isDark ? Border.all(color: c.borderSubtle, width: 0.8) : null);
    final content = Padding(padding: padding, child: child);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.bgCard,
        borderRadius: radius,
        border: effectiveBorder,
        boxShadow: shadows ?? pomeloCardShadows(c),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: interactive
            ? InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: radius,
                child: content,
              )
            : content,
      ),
    );
  }
}

class PomeloSheet extends StatelessWidget {
  const PomeloSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 24),
    this.height,
    this.showGrabber = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? height;
  final bool showGrabber;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final resolvedPadding = padding.add(EdgeInsets.only(bottom: bottomSafe));

    final sheet = Container(
      height: height,
      padding: resolvedPadding,
      decoration: BoxDecoration(
        color: c.bgSheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: c.isDark
            ? Border(top: BorderSide(color: c.borderSubtle, width: 0.8))
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.45 : 0.10),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showGrabber)
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.borderSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          if (height == null) child else Expanded(child: child),
        ],
      ),
    );

    return sheet;
  }
}

class PomeloDialog extends StatelessWidget {
  const PomeloDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Dialog(
      backgroundColor: c.bgCard,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: c.isDark
            ? BorderSide(color: c.borderSubtle, width: 0.8)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
              child: title,
            ),
            const SizedBox(height: 10),
            DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: c.textSecondary,
              ),
              child: content,
            ),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
          ],
        ),
      ),
    );
  }
}

class PomeloSegmentedControl<T> extends StatelessWidget {
  const PomeloSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 44,
    this.compact = false,
  });

  final List<(T value, String label)> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final selectedIndex = segments
        .indexWhere((item) => item.$1 == selected)
        .clamp(0, segments.length - 1);
    final pad = compact ? 3.0 : 4.0;

    return Container(
      height: height,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: c.bgCardSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = constraints.maxWidth / segments.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: selectedIndex * itemWidth,
                top: 0,
                bottom: 0,
                width: itemWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.bgCard,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: c.shadowCard,
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final item in segments)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (item.$1 != selected) {
                            onChanged(item.$1);
                          }
                        },
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 8 : 6,
                            ),
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              style: DefaultTextStyle.of(context).style.merge(
                                TextStyle(
                                  fontSize: compact ? 12 : 13,
                                  fontWeight: item.$1 == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: item.$1 == selected
                                      ? c.accentPrimaryText
                                      : c.textSecondary,
                                ),
                              ),
                              child: Text(
                                item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class PomeloSwitch extends StatelessWidget {
  const PomeloSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final isZh = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    const width = 58.0;
    const height = 30.0;
    const thumbSize = 22.0;
    final offTrack = c.isDark
        ? const Color(0xFF2D3240)
        : const Color(0xFFE6E8EE);

    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: width,
          height: height,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: value ? c.accentMint : offTrack,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: value ? (isZh ? 7 : 5) : null,
                right: value ? null : (isZh ? 7 : 4),
                child: Text(
                  value ? (isZh ? '开' : 'On') : (isZh ? '关' : 'Off'),
                  style: TextStyle(
                    fontSize: isZh ? 10 : 10.5,
                    fontWeight: FontWeight.w700,
                    color: value ? Colors.white : c.textSecondary,
                    height: 1.0,
                  ),
                ),
              ),
              AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: thumbSize,
                  height: thumbSize,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 4,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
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

class PomeloIconButton extends StatelessWidget {
  const PomeloIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.size = 38,
    this.iconSize = 19,
    this.floating = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final double size;
  final double iconSize;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final bg = active
        ? c.accentPrimaryBg
        : (floating ? c.bgCard : c.bgCardSoft);
    final fg = active ? c.accentPrimaryText : c.textPrimary;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        border: floating && c.isDark
            ? Border.all(color: c.borderSubtle, width: 0.8)
            : null,
        boxShadow: floating ? pomeloCardShadows(c, blur: 14, offsetY: 4) : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}

class PomeloCloseButton extends StatelessWidget {
  const PomeloCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Material(
      color: c.bgCardSoft,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(Icons.close_rounded, size: 17, color: c.textSecondary),
        ),
      ),
    );
  }
}

class PomeloPillButton extends StatelessWidget {
  const PomeloPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.backgroundColor,
    this.foregroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.expanded = false,
    this.trailingIcon,
  });

  final String label;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final EdgeInsetsGeometry padding;
  final bool expanded;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final bg = backgroundColor ?? c.accentPrimaryBg;
    final fg = foregroundColor ?? c.accentPrimaryText;
    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      strutStyle: const StrutStyle(
        fontSize: 12,
        height: 1.15,
        forceStrutHeight: true,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      textHeightBehavior: const TextHeightBehavior(
        applyHeightToFirstAscent: false,
        applyHeightToLastDescent: false,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      style: TextStyle(
        fontSize: 12,
        height: 1.15,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    );

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: padding,
          alignment: expanded ? Alignment.center : null,
          child: trailingIcon == null
              ? textWidget
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    textWidget,
                    const SizedBox(width: 2),
                    Icon(trailingIcon, size: 15, color: fg),
                  ],
                ),
        ),
      ),
    );
  }
}

class PomeloPrimaryButton extends StatelessWidget {
  const PomeloPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final bg = backgroundColor ?? c.accentPrimary;
    final fg = foregroundColor ?? c.onAccentPrimary;
    final enabled = onTap != null;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: bg.withValues(alpha: c.isDark ? 0.34 : 0.24),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ]
            : null,
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg.withValues(alpha: 0.55),
          disabledForegroundColor: fg.withValues(alpha: 0.8),
          elevation: 0,
          minimumSize: const Size(double.infinity, 50),
          shape: const StadiumBorder(),
        ),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DefaultTextStyle.of(context).style.merge(
                  TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: enabled ? fg : fg.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Latency status pill (`42 ms` / `148 ms` / `超时` / `测速中...`).
class PomeloLeadingIcon extends StatelessWidget {
  const PomeloLeadingIcon({
    super.key,
    required this.icon,
    this.color,
    this.backgroundColor,
    this.size = 34,
    this.iconSize = 18,
  });

  final IconData icon;
  final Color? color;
  final Color? backgroundColor;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.bgCardSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: color ?? c.textPrimary),
    );
  }
}

class PomeloInfoRow extends StatelessWidget {
  const PomeloInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 17, color: iconColor ?? c.textPrimary),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: c.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LatencyPill extends StatelessWidget {
  const LatencyPill({
    super.key,
    required this.delayMs,
    this.testing = false,
    this.isEn = false,
  });

  final int? delayMs;
  final bool testing;
  final bool isEn;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final Color bg;
    final Color fg;
    final String text;

    if (testing) {
      bg = c.bgCardSoft;
      fg = c.textMuted;
      text = isEn ? 'Testing...' : '测速中...';
    } else if (delayMs == null) {
      bg = c.bgCardSoft;
      fg = c.textMuted;
      text = '-- ms';
    } else if (delayMs! < 0) {
      bg = c.accentCoralBg;
      fg = c.accentCoral;
      text = isEn ? 'Timeout' : '超时';
    } else if (delayMs! > 120) {
      bg = c.accentYellowBg;
      fg = c.accentYellowText;
      text = '$delayMs ms';
    } else {
      bg = c.accentMintBg;
      fg = c.accentMintDark;
      text = '$delayMs ms';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        strutStyle: const StrutStyle(
          fontSize: 12,
          height: 1.15,
          forceStrutHeight: true,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        textHeightBehavior: const TextHeightBehavior(
          applyHeightToFirstAscent: false,
          applyHeightToLastDescent: false,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        style: TextStyle(
          fontSize: 12,
          height: 1.15,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Protocol badge (`HY2`, `VLESS`, `Trojan`, `SS`, `AUTO`, ...).
class ProtoTag extends StatelessWidget {
  const ProtoTag({super.key, required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final upper = tag.toUpperCase();

    final (Color bg, Color fg) = switch (upper) {
      'HY2' || 'HY' || 'TUIC' => (c.accentPurpleBg, c.accentPurple),
      'VLESS' || 'VMESS' || 'WG' => (c.accentBlueBg, c.accentBlue),
      'TROJAN' => (c.accentYellowBg, c.accentYellowText),
      'SS' || 'SSR' || 'DIRECT' => (c.accentMintBg, c.accentMintDark),
      'REJECT' => (c.accentCoralBg, c.accentCoral),
      _ => (c.bgCardSoft, c.textSecondary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        tag,
        strutStyle: const StrutStyle(
          fontSize: 10,
          height: 1.15,
          forceStrutHeight: true,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        textHeightBehavior: const TextHeightBehavior(
          applyHeightToFirstAscent: false,
          applyHeightToLastDescent: false,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        style: TextStyle(
          fontSize: 10,
          height: 1.15,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: fg,
        ),
      ),
    );
  }
}

class SpeedSparkline extends StatelessWidget {
  const SpeedSparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 24,
  });

  final List<double> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _SparklinePainter(values: values, color: color),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxVal = values.fold<double>(1.0, (prev, e) => e > prev ? e : prev);
    final stepX = size.width / (values.length - 1);

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = i * stepX;
      final normalized = (values[i] / maxVal).clamp(0.0, 1.0);
      final y = size.height - 2 - normalized * (size.height - 4);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.color != color;
  }
}

class PomeloToast {
  static OverlayEntry? _currentEntry;

  static void show(BuildContext context, String message) {
    _currentEntry?.remove();
    _currentEntry = null;

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    final c = context.pomelo;
    final isDesktop = Platform.isWindows;
    final entry = OverlayEntry(
      builder: (ctx) {
        if (isDesktop) {
          final p = DesktopPalette.of(ctx);
          return Positioned(
            bottom: 24,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: p.isDark ? 0.36 : 0.12,
                          ),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? const Color(0xEE23262E)
                                : const Color(0xF5FFFFFF),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: p.isDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : Colors.black.withValues(alpha: 0.08),
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: p.accentPrimary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  message,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final topPadding = MediaQuery.of(ctx).padding.top;
        return Positioned(
          top: topPadding + 14,
          left: 24,
          right: 24,
          child: IgnorePointer(
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.bgCard,
                    borderRadius: BorderRadius.circular(999),
                    border: c.isDark
                        ? Border.all(color: c.borderSubtle, width: 0.8)
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: c.isDark ? 0.42 : 0.12,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: c.accentPrimary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    _currentEntry = entry;
    overlay.insert(entry);
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (_currentEntry == entry) {
        entry.remove();
        _currentEntry = null;
      }
    });
  }
}

/// Formats bytes into B/s, KB/s, MB/s, GB/s or storage units.
String formatBytes(int bytes, {bool perSecond = false}) {
  final suffix = perSecond ? '/s' : '';
  if (bytes <= 0) return perSecond ? '0.0 KB/s' : '0 B';
  const kb = 1024.0;
  const mb = kb * 1024;
  const gb = mb * 1024;

  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GB$suffix';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB$suffix';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(1)} KB$suffix';
  }
  return '$bytes B$suffix';
}

String formatDuration(Duration duration) {
  final h = duration.inHours.toString().padLeft(2, '0');
  final m = (duration.inMinutes % 60).toString().padLeft(2, '0');
  final s = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

Future<void> showGithubUpdateDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String laterLabel,
  required String downloadLabel,
  required Future<void> Function() onDownload,
}) async {
  final c = context.pomelo;
  final shouldDownload = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x4D000000),
    builder: (ctx) => PomeloDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(laterLabel, style: TextStyle(color: c.textSecondary)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            downloadLabel,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentPrimaryText,
            ),
          ),
        ),
      ],
    ),
  );
  if (shouldDownload == true) {
    await onDownload();
  }
}

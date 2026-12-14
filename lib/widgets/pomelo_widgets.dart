import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../desktop/desktop_theme.dart';
import '../theme/pomelo_theme.dart';

/// Shared pill-shaped action button (e.g., connectivity check, test all, import).
class PomeloPillButton extends StatelessWidget {
  const PomeloPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.backgroundColor,
    this.foregroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final EdgeInsetsGeometry padding;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final child = Container(
      padding: padding,
      alignment: expanded ? Alignment.center : null,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.accentYellowBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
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
          fontWeight: FontWeight.w600,
          color: foregroundColor ?? c.accentYellowText,
        ),
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: child,
      ),
    );
  }
}

/// Elevated soft-bordered card matching PRD.html `.card`.
class PomeloCard extends StatelessWidget {
  const PomeloCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 18,
    this.borderWidth = 1,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final interactive = onTap != null || onLongPress != null;
    final radius = BorderRadius.circular(borderRadius);
    final content = Padding(padding: padding, child: child);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: backgroundColor ?? c.bgCard,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? c.borderSubtle,
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: c.shadowCard,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: interactive
          ? Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: radius,
                child: content,
              ),
            )
          : content,
    );
  }
}

/// Custom candy-style switch matching PRD.html `.switch`.
class PomeloSwitch extends StatelessWidget {
  const PomeloSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 44,
        height: 26,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value ? c.accentMint : c.bgCardSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: value ? c.accentMint : c.borderSubtle,
            width: 1,
          ),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Latency status pill (`42 ms` / `148 ms` / `超时` / `测速中...`).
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

/// Lightweight CustomPainter sparkline matching PRD.html `.speed-sparkline`.
class SpeedSparkline extends StatelessWidget {
  const SpeedSparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 26,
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

/// Floating pill toast matching PRD.html `.toast`.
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
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: c.textPrimary,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.bgPage,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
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
  required String releaseNotes,
  required String laterLabel,
  required String downloadLabel,
  required Future<void> Function() onDownload,
}) async {
  final c = context.pomelo;
  final shouldDownload = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.bgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: c.textPrimary,
        ),
      ),
      content: SingleChildScrollView(
        child: Text(
          releaseNotes,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: c.textSecondary,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(laterLabel, style: TextStyle(color: c.textMuted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(
            downloadLabel,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentYellowText,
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

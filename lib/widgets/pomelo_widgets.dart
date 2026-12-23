import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/models/proxy_models.dart';
import '../desktop/desktop_theme.dart';
import '../theme/pomelo_theme.dart';
import 'liquid_glass.dart';

/// Quiet mobile canvas. Android uses a flat zinc surface rather than a
/// decorative gradient so content hierarchy comes from spacing and borders.
class PomeloAmbientCanvas extends StatelessWidget {
  const PomeloAmbientCanvas({
    super.key,
    required this.isConnected,
    required this.child,
  });

  final bool isConnected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    if (!Platform.isWindows) {
      return ColoredBox(color: c.bgPage, child: child);
    }
    final topGlow = isConnected
        ? c.accentMint.withValues(alpha: c.isDark ? 0.24 : 0.22)
        : c.accentPrimary.withValues(alpha: c.isDark ? 0.22 : 0.19);
    final midGlow = isConnected
        ? const Color(0xFF30B0C7).withValues(alpha: c.isDark ? 0.14 : 0.13)
        : const Color(0xFF5856D6).withValues(alpha: c.isDark ? 0.14 : 0.11);
    final bottomGlow = isConnected
        ? c.accentMint.withValues(alpha: c.isDark ? 0.16 : 0.15)
        : c.accentBlue.withValues(alpha: c.isDark ? 0.18 : 0.15);

    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: c.isDark
                    ? const [Color(0xFF000000), Color(0xFF0A0D16)]
                    : const [Color(0xFFF3F5FB), Color(0xFFE6ECF7)],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.25, -0.78),
                  radius: 0.90,
                  colors: [topGlow, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.82, -0.18),
                  radius: 0.78,
                  colors: [midGlow, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.55, 0.86),
                  radius: 0.85,
                  colors: [bottomGlow, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

/// Diagonal specular rim painter used by Liquid Glass surfaces.
class SpecularGlassBorderPainter extends CustomPainter {
  SpecularGlassBorderPainter({
    required this.borderRadius,
    required this.topColor,
    required this.midColor,
    required this.bottomColor,
    this.strokeWidth = 1.0,
    this.isTopOnly = false,
  });

  final BorderRadius borderRadius;
  final Color topColor;
  final Color midColor;
  final Color bottomColor;
  final double strokeWidth;
  final bool isTopOnly;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      (size.width - strokeWidth).clamp(0.0, size.width),
      (size.height - strokeWidth).clamp(0.0, size.height),
    );
    final rrect = borderRadius.toRRect(rect);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topColor, midColor, bottomColor],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(Offset.zero & size);

    if (isTopOnly) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.42));
      canvas.drawRRect(rrect, paint);
      canvas.restore();
      return;
    }

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant SpecularGlassBorderPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.topColor != topColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.bottomColor != bottomColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.isTopOnly != isTopOnly;
  }
}

/// Real optical Liquid Glass surface running the `bilalgursen/liquid-glass`
/// GLSL shader via Impeller `ImageFilter.shader` (with automatic blur fallback).
class PomeloGlassSurface extends StatelessWidget {
  const PomeloGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.blurSigma = 9,
    this.tintColor,
    this.tintAlpha,
    this.refractAmp = 16.0,
    this.bevelWidth = 16.0,
    this.chromatic = 0.14,
    this.saturation = 1.58,
    this.magnify = 0.025,
    this.rimIntensity = 0.70,
    this.topReflection = 0.10,
    this.innerShading = 0.045,
    this.causticStrength = 0.10,
    this.bezelShine = 0.82,
    this.padding,
    this.shadows,
    this.borderWidth = 1.0,
    this.topBorderOnly = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final double? tintAlpha;
  final double refractAmp;
  final double bevelWidth;
  final double chromatic;
  final double saturation;
  final double magnify;
  final double rimIntensity;
  final double topReflection;
  final double innerShading;
  final double causticStrength;
  final double bezelShine;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow>? shadows;
  final double borderWidth;
  final bool topBorderOnly;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    if (!Platform.isWindows) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: c.bgCard,
          borderRadius: borderRadius,
          border: Border.all(color: c.borderSubtle, width: borderWidth),
          boxShadow: shadows ?? const <BoxShadow>[],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      );
    }
    final resolvedTint =
        tintColor ?? (c.isDark ? const Color(0xFF1C1C1E) : Colors.white);
    final resolvedAlpha = tintAlpha ?? (c.isDark ? 0.24 : 0.28);
    final cornerRadius = borderRadius.topLeft.x;

    return LiquidGlassLens(
      borderRadius: cornerRadius,
      clipBorderRadius: borderRadius,
      blurSigma: blurSigma,
      refractAmp: refractAmp,
      bevelWidth: bevelWidth,
      dispersion: chromatic,
      magnify: magnify,
      saturation: saturation,
      frost: 0.0,
      tintColor: resolvedTint,
      tintAlpha: resolvedAlpha,
      rimIntensity: rimIntensity,
      topReflection: topReflection,
      innerShading: innerShading,
      causticStrength: causticStrength,
      bezelShine: bezelShine,
      padding: padding,
      shadows: shadows,
      child: child,
    );
  }
}

/// Shared frosted-glass modal bottom sheet container with capsule grabber.
class PomeloGlassSheet extends StatelessWidget {
  const PomeloGlassSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(18, 12, 18, 24),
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
    const radius = BorderRadius.vertical(top: Radius.circular(16));
    final content = Column(
      mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showGrabber)
          Center(
            child: Container(
              width: 38,
              height: 4.5,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: c.textMuted.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        if (height == null) child else Expanded(child: child),
      ],
    );

    final wrapped = PomeloGlassSurface(
      borderRadius: radius,
      blurSigma: 20,
      tintColor: c.isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF6F7FB),
      tintAlpha: c.isDark ? 0.50 : 0.64,
      refractAmp: 12,
      bevelWidth: 16,
      chromatic: 0.08,
      saturation: 1.48,
      magnify: 0.015,
      topReflection: 0.06,
      innerShading: 0.03,
      rimIntensity: 0.56,
      causticStrength: 0.06,
      bezelShine: 0.70,
      padding: resolvedPadding,
      borderWidth: 1.0,
      topBorderOnly: true,
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: c.isDark ? 0.45 : 0.12),
          blurRadius: 32,
          offset: const Offset(0, -8),
        ),
      ],
      child: content,
    );

    if (height != null) {
      return SizedBox(height: height, child: wrapped);
    }
    return wrapped;
  }
}

/// Shared frosted-glass AlertDialog surface matching modal sheets.
class PomeloGlassDialog extends StatelessWidget {
  const PomeloGlassDialog({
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
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: PomeloGlassSurface(
        borderRadius: BorderRadius.circular(24),
        blurSigma: 20,
        tintColor: c.isDark ? const Color(0xFF1C1C1E) : Colors.white,
        tintAlpha: c.isDark ? 0.54 : 0.68,
        refractAmp: 14,
        bevelWidth: 16,
        chromatic: 0.10,
        saturation: 1.50,
        magnify: 0.02,
        topReflection: 0.06,
        innerShading: 0.03,
        rimIntensity: 0.60,
        causticStrength: 0.06,
        bezelShine: 0.74,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.48 : 0.16),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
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
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
          ],
        ),
      ),
    );
  }
}

/// Draggable, damped-spring Liquid Glass segmented control ported from the
/// `bilalgursen/liquid-glass` optics & physics model (`Rule` / `Global` / `Direct`).
class PomeloLiquidModeControl extends StatefulWidget {
  const PomeloLiquidModeControl({
    super.key,
    required this.selectedMode,
    required this.isConnected,
    required this.isEn,
    required this.onSelect,
  });

  final ProxyMode selectedMode;
  final bool isConnected;
  final bool isEn;
  final ValueChanged<ProxyMode> onSelect;

  @override
  State<PomeloLiquidModeControl> createState() =>
      _PomeloLiquidModeControlState();
}

class _PomeloLiquidModeControlState extends State<PomeloLiquidModeControl>
    with SingleTickerProviderStateMixin {
  static const _modes = ProxyMode.values;
  static const double _trackPadding = 4.0;
  static const double _trackHeight = 46.0;

  final GlobalKey _trackKey = GlobalKey();
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  late ProxyMode _displayedMode;
  late GlassSpring _posSpring;
  final GlassSpring _pressSpring = GlassSpring(0.0);

  bool _pressed = false;
  double? _dragPos; // normalized 0..(_modes.length - 1)
  double _dragStartPos = 0.0;
  double _dragStartLocalX = 0.0;
  Offset? _cachedTrackOrigin;

  @override
  void initState() {
    super.initState();
    _displayedMode = widget.selectedMode;
    final idx = _modes.indexOf(_displayedMode).clamp(0, _modes.length - 1);
    _posSpring = GlassSpring(idx.toDouble());
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant PomeloLiquidModeControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragPos == null && widget.selectedMode != _displayedMode) {
      _displayedMode = widget.selectedMode;
      _wakeTicker();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _refreshTrackOrigin() {
    final ro = _trackKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize && ro.attached) {
      _cachedTrackOrigin = ro.localToGlobal(Offset.zero);
    }
  }

  void _wakeTicker() {
    _refreshTrackOrigin();
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.032);
    _lastElapsed = elapsed;

    final targetIdx = _modes.indexOf(_displayedMode).toDouble();
    final targetPos = _dragPos ?? targetIdx;
    final posDelta = targetPos - _posSpring.x;
    final travelling =
        _dragPos == null &&
        posDelta.abs() > 0.12 &&
        (posDelta.sign == _posSpring.v.sign || _posSpring.v.abs() < 0.05);

    final a = _dragPos != null
        ? _posSpring.step(targetPos, 40.0, 0.999, dt)
        : _posSpring.step(targetPos, 15.0, 0.84, dt);
    final b = _pressSpring.step(
      _pressed || travelling ? 1.0 : 0.0,
      18.0,
      0.84,
      dt,
    );

    _refreshTrackOrigin();
    if (mounted) setState(() {});
    if (!a && !b) {
      _ticker.stop();
    }
  }

  double _rubberBand(double v, double maxV) {
    if (v < 0) return -((-v) / (1 + (-v) / 0.35)) * 0.42;
    if (v > maxV) {
      final d = v - maxV;
      return maxV + (d / (1 + d / 0.35)) * 0.42;
    }
    return v;
  }

  void _commitIndex(int idx) {
    final target = _modes[idx.clamp(0, _modes.length - 1)];
    setState(() {
      _pressed = false;
      _dragPos = null;
      _displayedMode = target;
    });
    _wakeTicker();
    if (target != widget.selectedMode) {
      widget.onSelect(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final count = _modes.length;

    return SizedBox(
      key: _trackKey,
      height: _trackHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final innerWidth = (width - _trackPadding * 2).clamp(0.0, width);
          final segmentWidth = innerWidth / count;
          final restH = height - _trackPadding * 2;
          final p = _pressSpring.x.clamp(0.0, 1.05);
          final pc = p.clamp(0.0, 1.0);
          final frost = 1.0 - pc;
          final clear = 1.0 - frost;

          // Swell slightly beyond the track edges as press spring rises.
          final lensW = segmentWidth + 14.0 * p;
          final lensH = restH + 16.0 * p;
          final centerX =
              _trackPadding + _posSpring.x * segmentWidth + segmentWidth / 2;
          final centerY = height / 2;
          final lensLeft = centerX - lensW / 2;
          final lensTop = centerY - lensH / 2;

          final selectedIdx = _modes
              .indexOf(_displayedMode)
              .clamp(0, count - 1);
          final isLifted = pc > 0.02;

          final restPillBg = widget.isConnected
              ? Color.alphaBlend(
                  c.accentMint.withValues(alpha: c.isDark ? 0.24 : 0.16),
                  c.isDark ? c.glassFillStrong : const Color(0xDEFFFFFF),
                )
              : (c.isDark ? c.glassFillStrong : const Color(0xDEFFFFFF));

          final overrideRect = _cachedTrackOrigin != null
              ? Rect.fromLTWH(
                  _cachedTrackOrigin!.dx + lensLeft,
                  _cachedTrackOrigin!.dy + lensTop,
                  lensW,
                  lensH,
                )
              : null;

          final k = (lensH / 120.0);
          final optics = const GlassOptics(
            refraction: 36,
            restRefraction: 5,
            bevelWidth: 56,
            dispersion: 0.14,
            rimIntensity: 0.68,
            topReflection: 0.12,
            innerShading: 0.045,
            causticStrength: 0.10,
            bezelShine: 0.85,
          ).scaled(k);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              _pressed = true;
              _wakeTicker();
            },
            onTapCancel: () {
              _pressed = false;
              _wakeTicker();
            },
            onTapUp: (details) {
              if (segmentWidth <= 0) return;
              final relX = details.localPosition.dx - _trackPadding;
              final idx = (relX / segmentWidth).floor().clamp(0, count - 1);
              _commitIndex(idx);
            },
            onHorizontalDragStart: (details) {
              _pressed = true;
              _dragStartLocalX = details.localPosition.dx;
              _dragStartPos = _posSpring.x;
              _dragPos = _posSpring.x;
              _wakeTicker();
            },
            onHorizontalDragUpdate: (details) {
              if (segmentWidth <= 0) return;
              final dx = details.localPosition.dx - _dragStartLocalX;
              _dragPos = _rubberBand(
                _dragStartPos + dx / segmentWidth,
                (count - 1).toDouble(),
              );
              _wakeTicker();
            },
            onHorizontalDragEnd: (_) {
              final idx = (_dragPos ?? _posSpring.x).round().clamp(
                0,
                count - 1,
              );
              _commitIndex(idx);
            },
            onHorizontalDragCancel: () {
              _pressed = false;
              _dragPos = null;
              _wakeTicker();
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Recessed capsule track
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.isDark
                          ? const Color(0x661C1C1E)
                          : const Color(0x14767680),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: c.isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : Colors.black.withValues(alpha: 0.06),
                        width: 0.7,
                      ),
                    ),
                  ),
                ),

                // Subtle dividers hidden adjacent to resting active pill
                for (var idx = 1; idx < count; idx++)
                  Positioned(
                    left: _trackPadding + segmentWidth * idx - 0.5,
                    top: (height - 15) / 2,
                    child: Opacity(
                      opacity:
                          (!isLifted &&
                              (idx == selectedIdx || idx == selectedIdx + 1))
                          ? 0.0
                          : 1.0,
                      child: Container(
                        width: 1,
                        height: 15,
                        decoration: BoxDecoration(
                          color: c.isDark
                              ? Colors.white.withValues(alpha: 0.16)
                              : Colors.black.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),

                // Resting frosted pill (fades out cleanly as crystal lens rises)
                if (frost > 0.02)
                  Positioned(
                    left: lensLeft,
                    top: lensTop,
                    width: lensW,
                    height: lensH,
                    child: Opacity(
                      opacity: frost,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: restPillBg,
                          border: Border.all(
                            color: c.isDark
                                ? Colors.white.withValues(alpha: 0.18)
                                : Colors.white.withValues(alpha: 0.90),
                            width: 0.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: c.isDark ? 0.28 : 0.08,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Sharp labels strictly behind the lifted optical lens
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _trackPadding,
                    ),
                    child: Row(
                      children: [
                        for (final mode in _modes)
                          Expanded(
                            child: Center(
                              child: Text(
                                mode.modeLabel(widget.isEn),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: mode == _displayedMode
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: mode == _displayedMode
                                      ? c.textPrimary
                                      : c.textSecondary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Lifted optical Liquid Glass lens using bilalgursen/liquid-glass math
                if (isLifted)
                  Positioned(
                    left: lensLeft,
                    top: lensTop,
                    width: lensW,
                    height: lensH,
                    child: IgnorePointer(
                      child: LiquidGlassLens(
                        overrideGlobalRect: overrideRect,
                        borderRadius: lensH / 2,
                        blurSigma: 0.0,
                        bevelWidth: math.max(optics.bevelWidth, 8.0),
                        refractAmp: optics.refraction * clear,
                        dispersion: optics.dispersion * clear,
                        magnify: 0.06 * pc,
                        saturation: 1.48,
                        frost: frost * 0.65,
                        tintColor: widget.isConnected
                            ? c.accentMint
                            : (c.isDark
                                  ? const Color(0xFF2C2C2E)
                                  : Colors.white),
                        tintAlpha: widget.isConnected ? 0.08 : 0.02,
                        rimIntensity: optics.rimIntensity * clear,
                        topReflection: optics.topReflection * clear,
                        innerShading: optics.innerShading * clear,
                        causticStrength: optics.causticStrength * clear,
                        bezelShine: optics.bezelShine * clear,
                        shadows: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha:
                                  optics.shadowOpacity *
                                  clear *
                                  (c.isDark ? 1.6 : 1.2),
                            ),
                            blurRadius: math.max(optics.shadowSoftness, 6.0),
                            offset: Offset(0, optics.shadowOffset * 0.45),
                          ),
                        ],
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Shared pill-shaped action button (e.g., connectivity check, test all, import).
class PomeloPillButton extends StatelessWidget {
  const PomeloPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.backgroundColor,
    this.foregroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
        color: backgroundColor ?? c.accentPrimaryBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.borderSubtle, width: 0.6),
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
          color: foregroundColor ?? c.accentPrimaryText,
        ),
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: child,
      ),
    );
  }
}

/// Elevated translucent grouped card with specular top-edge highlight.
class PomeloCard extends StatelessWidget {
  const PomeloCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 12,
    this.borderWidth = 0.9,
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
    final hasCustomBorder = borderColor != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: backgroundColor ?? c.bgCard,
        borderRadius: radius,
        boxShadow: Platform.isWindows
            ? [
                BoxShadow(
                  color: c.shadowCard,
                  blurRadius: c.isDark ? 16 : 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: CustomPaint(
        foregroundPainter: SpecularGlassBorderPainter(
          borderRadius: radius,
          topColor: hasCustomBorder ? borderColor! : c.glassBorderTop,
          midColor: hasCustomBorder ? borderColor! : c.borderSubtle,
          bottomColor: hasCustomBorder ? borderColor! : c.borderSubtle,
          strokeWidth: borderWidth,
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
      ),
    );
  }
}

/// Interactive Liquid Glass Switch ported verbatim in geometry, damped-spring
/// physics, flick velocity, and frost-to-clear optical lens morph from
/// `bilalgursen/liquid-glass` (`controls/Switch.tsx`, MIT).
class PomeloSwitch extends StatefulWidget {
  const PomeloSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<PomeloSwitch> createState() => _PomeloSwitchState();
}

class _PomeloSwitchState extends State<PomeloSwitch>
    with SingleTickerProviderStateMixin {
  // Exact Switch.tsx design units: TRACK 137x60, KNOB 81x51, lensScale 1.55.
  static const double _designTrackW = 137.0;
  static const double _designTrackH = 60.0;
  static const double _designKnobW = 81.0;
  static const double _designKnobH = 51.0;
  static const double _designPad = (_designTrackH - _designKnobH) / 2.0;
  static const double _designTravel =
      _designTrackW - _designKnobW - _designPad * 2.0;
  static const double _lensScale = 1.55;
  static const double _refraction = 22.0;
  static const double _knobBounce = 0.18;
  static const double _flickSpeed = 0.11; // px/ms
  static const int _flickWindowMs = 80;
  static const double _targetHeight = 28.0;

  static const double _unit = _targetHeight / _designTrackH;
  static const double _trackW = _designTrackW * _unit;
  static const double _trackH = _targetHeight;

  final GlobalKey _trackKey = GlobalKey();
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  late GlassSpring _posSpring;
  final GlassSpring _pressSpring = GlassSpring(0.0);

  bool _pressed = false;
  double? _dragPos;
  double _dragStartX = 0.0;
  double _dragStartPos = 0.0;
  bool _dragMoved = false;
  final List<({double x, int tMs})> _trail = [];
  Offset? _cachedTrackOrigin;

  @override
  void initState() {
    super.initState();
    _posSpring = GlassSpring(widget.value ? 1.0 : 0.0);
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant PomeloSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _dragPos == null) {
      _wakeTicker();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _refreshTrackOrigin() {
    final ro = _trackKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize && ro.attached) {
      _cachedTrackOrigin = ro.localToGlobal(Offset.zero);
    }
  }

  void _wakeTicker() {
    _refreshTrackOrigin();
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastElapsed == Duration.zero
        ? 1 / 60
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.032);
    _lastElapsed = elapsed;

    final target = _dragPos ?? (widget.value ? 1.0 : 0.0);
    final delta = target - _posSpring.x;
    final travelling =
        _dragPos == null &&
        delta.abs() > 0.14 &&
        (delta.sign == _posSpring.v.sign || _posSpring.v.abs() < 0.05);

    final a = _dragPos != null
        ? _posSpring.step(target, 40.0, 1.0, dt)
        : _posSpring.step(target, 16.0, 1.0 - _knobBounce, dt);
    final b = _pressSpring.step(
      _pressed || travelling ? 1.0 : 0.0,
      18.0,
      0.86,
      dt,
    );

    _refreshTrackOrigin();
    if (mounted) setState(() {});
    if (!a && !b) {
      _ticker.stop();
    }
  }

  void _recordTrail(double x, int tMs) {
    _trail.add((x: x, tMs: tMs));
    while (_trail.length > 2 && tMs - _trail.first.tMs > _flickWindowMs) {
      _trail.removeAt(0);
    }
  }

  void _commitValue(bool next) {
    _pressed = false;
    _dragPos = null;
    _dragMoved = false;
    _trail.clear();
    _wakeTicker();
    if (next != widget.value) {
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final p = _pressSpring.x.clamp(0.0, 1.04);
    final pc = p.clamp(0.0, 1.0);
    final pos = _posSpring.x;
    final posClamped = pos.clamp(0.0, 1.0);

    // Exact pressedLens() morph from physics.ts with frostAtRest = 1.0.
    final frost = 1.0 - pc;
    final clear = 1.0 - frost;
    final knobW =
        (_designKnobW + (_designKnobW * _lensScale - _designKnobW) * p) * _unit;
    final knobH =
        (_designKnobH + (_designKnobH * _lensScale - _designKnobH) * p) * _unit;
    final cx = (_designPad + _designKnobW / 2.0 + pos * _designTravel) * _unit;
    final cy = (_designTrackH / 2.0) * _unit;
    final knobLeft = cx - knobW / 2.0;
    final knobTop = cy - knobH / 2.0;

    final k = (_designKnobH * _lensScale) / 120.0;
    final optics = const GlassOptics().scaled(
      k,
      refractionOverride: _refraction * _unit,
    );
    final bevel = math.max(
      (_designKnobH * 0.42 + (optics.bevelWidth - _designKnobH * 0.42) * pc) *
          _unit,
      2.0,
    );
    final refract =
        (optics.restRefraction * _unit +
            (_refraction * _unit - optics.restRefraction * _unit) * pc) *
        (0.06 + 0.94 * clear);

    final offTrack = c.isDark
        ? const Color(0xFF3A3A3C)
        : const Color(0xFFC6C5C9);
    final trackColor = Color.lerp(offTrack, c.accentMint, posClamped)!;
    final showLens = clear > 0.03;

    final overrideRect = _cachedTrackOrigin != null
        ? Rect.fromLTWH(
            _cachedTrackOrigin!.dx + knobLeft,
            _cachedTrackOrigin!.dy + knobTop,
            knobW,
            knobH,
          )
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (details) {
        _pressed = true;
        _dragStartX = details.localPosition.dx;
        _dragStartPos = widget.value ? 1.0 : 0.0;
        _dragMoved = false;
        _trail.clear();
        _recordTrail(
          details.localPosition.dx,
          DateTime.now().millisecondsSinceEpoch,
        );
        _wakeTicker();
      },
      onTapCancel: () {
        if (_dragPos == null) {
          _pressed = false;
          _wakeTicker();
        }
      },
      onTapUp: (_) {
        _commitValue(!widget.value);
      },
      onHorizontalDragStart: (details) {
        _pressed = true;
        _dragStartX = details.localPosition.dx;
        _dragStartPos = widget.value ? 1.0 : 0.0;
        _dragMoved = true;
        _dragPos = _dragStartPos;
        _trail.clear();
        _recordTrail(
          details.localPosition.dx,
          DateTime.now().millisecondsSinceEpoch,
        );
        _wakeTicker();
      },
      onHorizontalDragUpdate: (details) {
        final travelPx = _designTravel * _unit;
        final nextPos =
            (_dragStartPos +
                    (details.localPosition.dx - _dragStartX) / travelPx)
                .clamp(0.0, 1.0);
        _dragPos = nextPos;
        _recordTrail(
          details.localPosition.dx,
          DateTime.now().millisecondsSinceEpoch,
        );
        _wakeTicker();
      },
      onHorizontalDragEnd: (details) {
        if (!_dragMoved) {
          _commitValue(!widget.value);
          return;
        }
        double speed = 0.0;
        if (_trail.length >= 2) {
          final dtMs = _trail.last.tMs - _trail.first.tMs;
          if (dtMs > 0) speed = (_trail.last.x - _trail.first.x) / dtMs;
        }
        final vPxMs = (details.primaryVelocity ?? 0.0) / 1000.0;
        if (vPxMs.abs() > speed.abs()) speed = vPxMs;
        final next = speed.abs() >= _flickSpeed
            ? speed > 0
            : (_dragPos ?? 0.0) > 0.5;
        _commitValue(next);
      },
      onHorizontalDragCancel: () {
        _pressed = false;
        _dragPos = null;
        _dragMoved = false;
        _trail.clear();
        _wakeTicker();
      },
      child: RepaintBoundary(
        child: SizedBox(
          key: _trackKey,
          width: _trackW,
          height: _trackH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Flat iOS recessed pill track
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: trackColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),

              // Resting pure white pill knob (exact Switch.tsx frostCenter/frostEdge)
              if (frost > 0.02)
                Positioned(
                  left: knobLeft,
                  top: knobTop,
                  width: knobW,
                  height: knobH,
                  child: Opacity(
                    opacity: frost,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFFFFF), Color(0xFFE9EBEF)],
                        ),
                      ),
                    ),
                  ),
                ),

              // Swollen clear refractive Liquid Glass droplet (bilalgursen optics)
              if (showLens)
                Positioned(
                  left: knobLeft,
                  top: knobTop,
                  width: knobW,
                  height: knobH,
                  child: IgnorePointer(
                    child: LiquidGlassLens(
                      overrideGlobalRect: overrideRect,
                      borderRadius: knobH / 2.0,
                      blurSigma: 0.0,
                      bevelWidth: bevel,
                      refractAmp: refract,
                      dispersion: optics.dispersion * clear,
                      magnify: 0.04 * pc,
                      saturation: 1.38,
                      frost: frost * 0.40,
                      tintColor: Colors.white,
                      tintAlpha: c.isDark ? 0.10 : 0.04,
                      rimIntensity: optics.rimIntensity * clear,
                      topReflection: optics.topReflection * clear,
                      innerShading: optics.innerShading * clear,
                      causticStrength: optics.causticStrength * clear,
                      bezelShine: optics.bezelShine * clear,
                      shadows: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha:
                                optics.shadowOpacity *
                                (0.55 + 0.45 * pc) *
                                clear *
                                (c.isDark ? 1.45 : 1.0),
                          ),
                          blurRadius: math.max(
                            optics.shadowSoftness * (0.6 + 0.4 * pc) * _unit,
                            4.0,
                          ),
                          offset: Offset(
                            0,
                            optics.shadowOffset *
                                (0.5 + 0.5 * pc) *
                                _unit *
                                0.45,
                          ),
                        ),
                      ],
                      child: const SizedBox.expand(),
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
                child: PomeloGlassSurface(
                  borderRadius: BorderRadius.circular(999),
                  blurSigma: 14,
                  tintColor: c.isDark ? const Color(0xFF1C1C1E) : Colors.white,
                  tintAlpha: c.isDark ? 0.42 : 0.54,
                  refractAmp: 12,
                  bevelWidth: 12,
                  chromatic: 0.12,
                  saturation: 1.55,
                  topReflection: 0.06,
                  innerShading: 0.03,
                  rimIntensity: 0.62,
                  causticStrength: 0.08,
                  bezelShine: 0.78,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 9,
                  ),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: c.isDark ? 0.42 : 0.14,
                      ),
                      blurRadius: 20,
                      offset: const Offset(0, 7),
                    ),
                  ],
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
    builder: (ctx) => PomeloGlassDialog(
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

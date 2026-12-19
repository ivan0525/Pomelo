import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/pomelo_theme.dart';
import 'pomelo_widgets.dart';

/// Analytic damped harmonic oscillator ported from `bilalgursen/liquid-glass`
/// (`controls/glass/physics.ts`).
class GlassSpring {
  GlassSpring(this.x, [this.v = 0.0]);

  double x;
  double v;

  /// Advances the spring toward [target] by [dt] seconds.
  /// Returns `true` while still moving, `false` once settled.
  bool step(double target, double omega, double zeta, double dt) {
    final d = x - target;
    if (zeta > 0.9995) {
      final b = v + omega * d;
      final e = math.exp(-omega * dt);
      x = target + (d + b * dt) * e;
      v = (v - omega * b * dt) * e;
    } else {
      final wd = omega * math.sqrt(1 - zeta * zeta);
      final b = (v + zeta * omega * d) / wd;
      final e = math.exp(-zeta * omega * dt);
      final cosT = math.cos(wd * dt);
      final sinT = math.sin(wd * dt);
      final nx = (d * cosT + b * sinT) * e;
      x = target + nx;
      v = e * wd * (b * cosT - d * sinT) - zeta * omega * nx;
    }
    final threshold = 5e-4 * math.max(1.0, target.abs());
    final settled = (x - target).abs() < threshold && v.abs() < 0.005;
    if (settled) {
      x = target;
      v = 0.0;
    }
    return !settled;
  }
}

/// Optical parameters matching `sliderOptics` in `bilalgursen/liquid-glass`.
class GlassOptics {
  const GlassOptics({
    this.refraction = 37.0,
    this.restRefraction = 6.0,
    this.bevelWidth = 62.0,
    this.magnification = 0.0,
    this.dispersion = 0.12,
    this.rimIntensity = 0.55,
    this.topReflection = 0.30,
    this.innerShading = 0.10,
    this.causticStrength = 0.08,
    this.bezelShine = 0.72,
    this.shadowOpacity = 0.12,
    this.shadowSoftness = 34.0,
    this.shadowOffset = 22.0,
  });

  final double refraction;
  final double restRefraction;
  final double bevelWidth;
  final double magnification;
  final double dispersion;
  final double rimIntensity;
  final double topReflection;
  final double innerShading;
  final double causticStrength;
  final double bezelShine;
  final double shadowOpacity;
  final double shadowSoftness;
  final double shadowOffset;

  GlassOptics scaled(double k, {double? refractionOverride}) {
    return GlassOptics(
      refraction: refractionOverride ?? (refraction * k),
      restRefraction: restRefraction * k,
      bevelWidth: bevelWidth * k,
      magnification: magnification,
      dispersion: dispersion,
      rimIntensity: rimIntensity,
      topReflection: topReflection,
      innerShading: innerShading,
      causticStrength: causticStrength,
      bezelShine: bezelShine,
      shadowOpacity: shadowOpacity,
      shadowSoftness: shadowSoftness * k,
      shadowOffset: shadowOffset * k,
    );
  }
}

/// Singleton loader for `shaders/liquid_glass.frag`.
/// Safely no-ops on non-Impeller backends (such as widget tests or Skia).
class LiquidGlassShader {
  LiquidGlassShader._();

  static ui.FragmentProgram? _program;
  static bool _loadStarted = false;
  static final ValueNotifier<bool> ready = ValueNotifier<bool>(false);

  static bool get isSupported => ui.ImageFilter.isShaderFilterSupported;
  static ui.FragmentProgram? get program => _program;

  static void ensureLoaded() {
    if (_loadStarted || !isSupported) return;
    _loadStarted = true;
    ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag').then(
      (program) {
        _program = program;
        ready.value = true;
      },
      onError: (_) {
        // Gracefully stay on frosted blur fallback if shader fails to compile.
      },
    );
  }
}

/// Real optical Liquid Glass surface powered by Flutter/Impeller's
/// `ui.ImageFilter.shader` running the `bilalgursen/liquid-glass` optics model:
/// 7-tap Glisse bezel refraction, 3-layer inner thickness shading, studio rim
/// light + Fresnel, warm bottom caustic, and diagonal 1.22dp bezel shine.
class LiquidGlassLens extends StatefulWidget {
  const LiquidGlassLens({
    super.key,
    required this.child,
    required this.borderRadius,
    this.clipBorderRadius,
    this.blurSigma = 0.0,
    this.bevelWidth = 18.0,
    this.refractAmp = 14.0,
    this.dispersion = 0.14,
    this.magnify = 0.04,
    this.saturation = 1.40,
    this.frost = 0.0,
    this.tintColor,
    this.tintAlpha = 0.0,
    this.rimIntensity = 0.55,
    this.topReflection = 0.30,
    this.innerShading = 0.10,
    this.causticStrength = 0.08,
    this.bezelShine = 0.72,
    this.shadows,
    this.padding,
    this.enabled = true,
    this.overrideGlobalRect,
  });

  final Widget child;
  final double borderRadius;
  final BorderRadius? clipBorderRadius;
  final double blurSigma;
  final double bevelWidth;
  final double refractAmp;
  final double dispersion;
  final double magnify;
  final double saturation;
  final double frost;
  final Color? tintColor;
  final double tintAlpha;
  final double rimIntensity;
  final double topReflection;
  final double innerShading;
  final double causticStrength;
  final double bezelShine;
  final List<BoxShadow>? shadows;
  final EdgeInsetsGeometry? padding;
  final bool enabled;
  final Rect? overrideGlobalRect;

  @override
  State<LiquidGlassLens> createState() => _LiquidGlassLensState();
}

class _LiquidGlassLensState extends State<LiquidGlassLens> {
  final GlobalKey _key = GlobalKey();
  ui.FragmentShader? _shader;
  Rect? _lastGlobalRect;
  double _lastDpr = 0.0;
  bool _updateScheduled = false;

  @override
  void initState() {
    super.initState();
    LiquidGlassShader.ensureLoaded();
    LiquidGlassShader.ready.addListener(_onShaderReady);
    if (widget.overrideGlobalRect == null) {
      _scheduleRectUpdate();
    }
  }

  @override
  void didUpdateWidget(covariant LiquidGlassLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.overrideGlobalRect == null) {
      _scheduleRectUpdate();
    }
  }

  @override
  void dispose() {
    LiquidGlassShader.ready.removeListener(_onShaderReady);
    _shader?.dispose();
    super.dispose();
  }

  void _onShaderReady() {
    if (mounted) {
      setState(() {});
      if (widget.overrideGlobalRect == null) {
        _scheduleRectUpdate();
      }
    }
  }

  void _scheduleRectUpdate() {
    if (_updateScheduled || !widget.enabled) return;
    _updateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScheduled = false;
      if (!mounted) return;
      final ro = _key.currentContext?.findRenderObject();
      if (ro is! RenderBox || !ro.hasSize || !ro.attached) return;
      final origin = ro.localToGlobal(Offset.zero);
      final rect = origin & ro.size;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final changed = _lastGlobalRect == null ||
          (rect.left - _lastGlobalRect!.left).abs() > 0.5 ||
          (rect.top - _lastGlobalRect!.top).abs() > 0.5 ||
          (rect.width - _lastGlobalRect!.width).abs() > 0.5 ||
          (rect.height - _lastGlobalRect!.height).abs() > 0.5 ||
          (dpr - _lastDpr).abs() > 0.01;
      if (changed) {
        setState(() {
          _lastGlobalRect = rect;
          _lastDpr = dpr;
        });
      }
    });
  }

  ui.ImageFilter _buildFilter(PomeloColors c, Rect rect, double dpr) {
    final program = LiquidGlassShader.program;
    if (!LiquidGlassShader.isSupported || program == null) {
      return ui.ImageFilter.blur(
        sigmaX: widget.blurSigma > 0 ? widget.blurSigma : 14,
        sigmaY: widget.blurSigma > 0 ? widget.blurSigma : 14,
      );
    }

    _shader?.dispose();
    final shader = program.fragmentShader();
    _shader = shader;

    final tint =
        widget.tintColor ?? (c.isDark ? const Color(0xFF1C1C1E) : Colors.white);

    // Floats 0, 1 are auto-populated with u_size by Impeller.
    shader
      ..setFloat(2, rect.left * dpr)
      ..setFloat(3, rect.top * dpr)
      ..setFloat(4, rect.width * dpr)
      ..setFloat(5, rect.height * dpr)
      ..setFloat(6, widget.borderRadius * dpr)
      ..setFloat(7, widget.bevelWidth * dpr)
      ..setFloat(8, widget.refractAmp * dpr)
      ..setFloat(9, widget.dispersion)
      ..setFloat(10, widget.magnify)
      ..setFloat(11, widget.saturation)
      ..setFloat(12, widget.frost.clamp(0.0, 1.0))
      ..setFloat(13, tint.r)
      ..setFloat(14, tint.g)
      ..setFloat(15, tint.b)
      ..setFloat(16, c.isDark ? 1.0 : 0.0)
      ..setFloat(17, widget.tintAlpha.clamp(0.0, 0.75))
      ..setFloat(18, widget.rimIntensity)
      ..setFloat(19, widget.topReflection)
      ..setFloat(20, widget.innerShading)
      ..setFloat(21, widget.causticStrength)
      ..setFloat(22, widget.bezelShine)
      ..setFloat(23, dpr);

    final shaderFilter = ui.ImageFilter.shader(shader);
    if (widget.blurSigma > 0.15) {
      return ui.ImageFilter.compose(
        outer: shaderFilter,
        inner: ui.ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
          tileMode: TileMode.clamp,
        ),
      );
    }
    return shaderFilter;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final radius =
        widget.clipBorderRadius ?? BorderRadius.circular(widget.borderRadius);
    final paddedChild = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    final effectiveRect = widget.overrideGlobalRect ?? _lastGlobalRect;
    final effectiveDpr = widget.overrideGlobalRect != null
        ? MediaQuery.devicePixelRatioOf(context)
        : _lastDpr;

    if (widget.enabled && widget.overrideGlobalRect == null) {
      _scheduleRectUpdate();
    }

    if (!widget.enabled) {
      return Container(
        key: _key,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: widget.shadows,
        ),
        child: paddedChild,
      );
    }

    final useShader = LiquidGlassShader.isSupported &&
        LiquidGlassShader.program != null &&
        effectiveRect != null;

    final filter = useShader
        ? _buildFilter(c, effectiveRect, effectiveDpr)
        : ui.ImageFilter.blur(
            sigmaX: widget.blurSigma > 0.15 ? widget.blurSigma : 10,
            sigmaY: widget.blurSigma > 0.15 ? widget.blurSigma : 10,
          );

    return Container(
      key: _key,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: widget.shadows,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: filter,
          child: useShader
              ? paddedChild
              : DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: (widget.tintColor ??
                            (c.isDark ? const Color(0xFF1C1C1E) : Colors.white))
                        .withValues(
                          alpha: math.max(widget.frost, widget.tintAlpha)
                              .clamp(0.18, 0.92),
                        ),
                  ),
                  child: CustomPaint(
                    foregroundPainter: SpecularGlassBorderPainter(
                      borderRadius: radius,
                      topColor: c.glassBorderTop,
                      midColor: c.borderSubtle,
                      bottomColor: c.glassBorderBottom,
                      strokeWidth: 0.9,
                    ),
                    child: paddedChild,
                  ),
                ),
        ),
      ),
    );
  }
}

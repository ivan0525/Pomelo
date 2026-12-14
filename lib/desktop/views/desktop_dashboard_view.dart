import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/vpn_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_destination.dart';
import '../desktop_theme.dart';

class DesktopDashboardView extends ConsumerStatefulWidget {
  const DesktopDashboardView({
    super.key,
    required this.onNavigate,
    required this.isActivePage,
  });

  final ValueChanged<DesktopDestination> onNavigate;
  final bool isActivePage;

  @override
  ConsumerState<DesktopDashboardView> createState() =>
      _DesktopDashboardViewState();
}

class _DesktopDashboardViewState extends ConsumerState<DesktopDashboardView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  bool _orbHovered = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final runtime = ref.watch(pomeloControllerProvider);
    final settings = ref.watch(settingsProvider);
    final profilesState = ref.watch(profilesProvider);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);

    final shouldPulse = runtime.isConnected && widget.isActivePage;
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0;
    }

    final activeProfile = profilesState.activeProfile;
    final outbound = runtime.primaryOutbound;
    final leafName = runtime.activeLeafNodeName ?? outbound?.nodeName ?? 'DIRECT';
    final leafNode = runtime.proxies[leafName];
    final leafDelay = leafNode?.latestDelay ?? outbound?.delay;
    final chainParts = <String>[
      ...(outbound?.chain.map(s.localizeGroupName) ?? const []),
      if (leafName.isNotEmpty) leafName,
    ];
    final chainText = chainParts.isNotEmpty
        ? chainParts.join(' → ')
        : (activeProfile?.name ?? s.noProfilesTitle);

    final isConnected = runtime.isConnected;
    final isConnecting = runtime.isConnecting;
    final isError = runtime.vpnStatus == VpnStatus.error;
    final orbAccent = isConnected
        ? p.accentMint
        : (isError ? p.accentCoral : p.accentPrimary);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              const SizedBox(height: 8),
              SizedBox(
                width: 196,
                height: 196,
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    final scale = isConnected
                        ? 0.96 + _pulseController.value * 0.11
                        : 0.96;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 196,
                            height: 196,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: orbAccent.withValues(
                                  alpha: isConnected ? 0.28 : 0.15,
                                ),
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        Container(
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: orbAccent.withValues(
                                alpha: isConnected ? 0.42 : 0.24,
                              ),
                              width: 2,
                            ),
                          ),
                        ),
                        child!,
                      ],
                    );
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _orbHovered = true),
                    onExit: (_) => setState(() => _orbHovered = false),
                    child: GestureDetector(
                      onTap: () async {
                        final msg = await controller.toggleConnection();
                        if (context.mounted) PomeloToast.show(context, msg);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        width: 148,
                        height: 148,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isConnected
                                ? [
                                    p.accentMint.withValues(
                                      alpha: p.isDark ? 0.34 : 0.28,
                                    ),
                                    p.accentMint.withValues(
                                      alpha: p.isDark ? 0.20 : 0.16,
                                    ),
                                  ]
                                : [
                                    orbAccent.withValues(
                                      alpha: p.isDark
                                          ? (_orbHovered ? 0.26 : 0.18)
                                          : (_orbHovered ? 0.24 : 0.17),
                                    ),
                                    orbAccent.withValues(
                                      alpha: p.isDark ? 0.10 : 0.08,
                                    ),
                                  ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: p.isDark ? 0.20 : 0.78,
                            ),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: orbAccent.withValues(
                                alpha: isConnected ? 0.28 : 0.16,
                              ),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isConnecting)
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.8,
                                  color: p.textPrimary,
                                ),
                              )
                            else
                              Icon(
                                Icons.power_settings_new_rounded,
                                size: 34,
                                color: isConnected
                                    ? p.accentMintDark
                                    : p.textPrimary,
                              ),
                            const SizedBox(height: 8),
                            Text(
                              isConnected
                                  ? s.connected
                                  : (isConnecting
                                        ? s.connecting
                                        : s.tapToConnect),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: isConnected
                                    ? p.accentMintDark
                                    : p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Consumer(
                              builder: (context, ref, _) {
                                final elapsed = isConnected
                                    ? ref.watch(
                                        pomeloTelemetryProvider.select(
                                          (t) => t.elapsed,
                                        ),
                                      )
                                    : Duration.zero;
                                final sub = isConnected
                                    ? formatDuration(elapsed)
                                    : (activeProfile?.name ?? s.noProfilesTitle);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: p.textSecondary,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (isConnected && settings.adBlock.enabled) ...[
                const SizedBox(height: 12),
                DesktopGlassButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  onPressed: () =>
                      widget.onNavigate(DesktopDestination.connections),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        size: 14,
                        color: p.accentCoral,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.desktopAdBlockBlockedMetric,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${runtime.adBlockBlockedCount}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: p.accentCoral,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (isError &&
                  runtime.errorMessage != null &&
                  runtime.errorMessage!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentCoralBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    runtime.errorMessage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.accentCoral,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              DesktopLiquidModeControl(
                selectedMode: settings.mode,
                isConnected: isConnected,
                isEn: s.isEn,
                onSelect: (mode) async {
                  final msg = await controller.setProxyMode(mode);
                  if (context.mounted) PomeloToast.show(context, msg);
                },
              ),
              const SizedBox(height: 22),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.accentPrimaryBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.near_me_rounded,
                        size: 20,
                        color: p.accentPrimary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.activeOutbound,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  profilesState.profiles.isEmpty
                                      ? s.noProfilesTitle
                                      : leafName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              if (leafNode != null) ...[
                                const SizedBox(width: 8),
                                Builder(
                                  builder: (_) {
                                    final colors = p.protocolColors(
                                      leafNode.shortProtocolTag,
                                    );
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.bg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        leafNode.shortProtocolTag,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: colors.fg,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            chainText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isConnected) ...[
                      const SizedBox(width: 10),
                      DesktopGlassButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        onPressed: runtime.testingNodes.contains(leafName)
                            ? null
                            : () async {
                                final msg = await controller
                                    .testSingleNodeDelay(leafName);
                                if (context.mounted) {
                                  PomeloToast.show(context, msg);
                                }
                              },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (runtime.testingNodes.contains(leafName))
                              SizedBox(
                                width: 11,
                                height: 11,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: p.accentPrimary,
                                ),
                              )
                            else
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: p.delayColor(leafDelay),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            const SizedBox(width: 6),
                            Text(
                              leafDelay == null
                                  ? s.desktopUntested
                                  : (leafDelay > 0
                                        ? '$leafDelay ms'
                                        : s.timeout),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: p.delayColor(leafDelay),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    DesktopGlassButton(
                      borderRadius: 10,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      onPressed: () {
                        if (profilesState.profiles.isEmpty) {
                          widget.onNavigate(DesktopDestination.profiles);
                        } else {
                          widget.onNavigate(DesktopDestination.proxies);
                        }
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            profilesState.profiles.isEmpty
                                ? s.importProfile
                                : s.desktopSwitchShort,
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, size: 15),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Consumer(
                builder: (context, ref, _) {
                  final telemetry = ref.watch(pomeloTelemetryProvider);
                  return Row(
                    children: [
                      Expanded(
                        child: _DesktopSparklineCard(
                          title: s.downloadSpeed,
                          icon: Icons.arrow_circle_down_rounded,
                          accent: p.accentMint,
                          currentRate: telemetry.downBytesPerSec,
                          sessionTotal: telemetry.downTotalBytes,
                          samples: telemetry.downHistory,
                          sessionPrefix: s.sessionUsed,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _DesktopSparklineCard(
                          title: s.uploadSpeed,
                          icon: Icons.arrow_circle_up_rounded,
                          accent: p.accentBlue,
                          currentRate: telemetry.upBytesPerSec,
                          sessionTotal: telemetry.upTotalBytes,
                          samples: telemetry.upHistory,
                          sessionPrefix: s.sessionUsed,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSparklineCard extends StatelessWidget {
  const _DesktopSparklineCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.currentRate,
    required this.sessionTotal,
    required this.samples,
    required this.sessionPrefix,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final int currentRate;
  final int sessionTotal;
  final List<double> samples;
  final String sessionPrefix;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return DesktopSurfaceCard(
      cornerRadius: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$sessionPrefix ${formatBytes(sessionTotal)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            formatBytes(currentRate, perSecond: true),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 52,
            width: double.infinity,
            child: CustomPaint(
              painter: _SparklineAreaPainter(samples: samples, accent: accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklineAreaPainter extends CustomPainter {
  const _SparklineAreaPainter({required this.samples, required this.accent});

  final List<double> samples;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = samples.length >= 2 ? samples : const [0.0, 0.0];
    final maxVal = pts.fold<double>(0.0, math.max);
    final ceiling = maxVal > 0 ? maxVal * 1.15 : 1.0;

    final coords = <Offset>[];
    for (var i = 0; i < pts.length; i++) {
      final x = size.width * (i / (pts.length - 1));
      final normalized = (pts[i] / ceiling).clamp(0.0, 1.0);
      final y = size.height - 2 - normalized * (size.height - 8);
      coords.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final curr = coords[i];
      final next = coords[i + 1];
      final mid = Offset((curr.dx + next.dx) / 2, (curr.dy + next.dy) / 2);
      linePath.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    linePath.lineTo(coords.last.dx, coords.last.dy);

    final areaPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withValues(alpha: 0.28),
          accent.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(areaPath, areaPaint);

    final strokePaint = Paint()
      ..color = accent
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklineAreaPainter oldDelegate) {
    return oldDelegate.samples != samples || oldDelegate.accent != accent;
  }
}

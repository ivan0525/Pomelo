import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/vpn_models.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/pomelo_widgets.dart';
import 'profiles_page.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pulseController;
  bool _isAppForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_isAppForeground != active && mounted) {
      setState(() => _isAppForeground = active);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final runtime = ref.watch(pomeloControllerProvider);
    final isDashboardVisible = ref.watch(activeTabProvider.select((i) => i == 0));
    final settings = ref.watch(settingsProvider);
    final profilesState = ref.watch(profilesProvider);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);
    final outbound = runtime.primaryOutbound;
    final activeProfile = profilesState.activeProfile;
    final activeNodeName = runtime.activeLeafNodeName;
    final activeNode = activeNodeName != null
        ? (runtime.proxies[activeNodeName] ??
            (activeProfile != null
                ? runtime.profileNodes[activeProfile.id]
                    ?.where((n) => n.name == activeNodeName)
                    .firstOrNull
                : null))
        : null;
    final activeDelay = activeNode?.latestDelay ?? outbound?.delay;
    final activeSubtitle = activeProfile != null
        ? (activeNode != null
            ? '${activeProfile.name} · ${activeNode.shortProtocolTag}'
            : activeProfile.name)
        : s.tapToChooseGroup;
    final isTestingActiveNode = activeNodeName != null &&
        (runtime.testingNodes.contains(activeNodeName) ||
            (activeProfile != null &&
                runtime.testingNodes
                    .contains('${activeProfile.id}::$activeNodeName')));
    final hasProfile = profilesState.profiles.isNotEmpty;

    final shouldPulse =
        runtime.isConnected && isDashboardVisible && _isAppForeground;
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat();
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(18, 24, 18, Platform.isWindows ? 28 : 112),
      children: [
        // Power Hero
        Center(
          child: Column(
            children: [
              RepaintBoundary(
                child: SizedBox(
                  width: 196,
                  height: 196,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (runtime.isConnected)
                        RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: _pulseController,
                            builder: (context, _) {
                              final t = _pulseController.value;
                              final scale = 0.92 + t * 0.20;
                              final opacity = (1.0 - t) * 0.55;
                              return Transform.scale(
                                scale: scale,
                                child: Container(
                                  width: 178,
                                  height: 178,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: c.accentMint.withValues(
                                        alpha: opacity,
                                      ),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        width: 184,
                        height: 184,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: runtime.isConnected
                              ? [
                                  c.accentMint.withValues(
                                    alpha: c.isDark ? 0.22 : 0.18,
                                  ),
                                  c.accentMint.withValues(
                                    alpha: c.isDark ? 0.06 : 0.05,
                                  ),
                                ]
                              : (runtime.isConnecting
                                    ? [
                                        c.accentPrimary.withValues(alpha: 0.20),
                                        c.accentPrimary.withValues(alpha: 0.06),
                                      ]
                                    : [
                                        Colors.white.withValues(
                                          alpha: c.isDark ? 0.14 : 0.62,
                                        ),
                                        Colors.white.withValues(
                                          alpha: c.isDark ? 0.04 : 0.16,
                                        ),
                                      ]),
                        ),
                        border: Border.all(
                          color: runtime.isConnected
                              ? c.accentMint.withValues(alpha: 0.42)
                              : (runtime.isConnecting
                                    ? c.accentPrimary.withValues(alpha: 0.42)
                                    : Colors.white.withValues(
                                        alpha: c.isDark ? 0.22 : 0.85,
                                      )),
                          width: 1.0,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (runtime.isConnecting)
                            RepaintBoundary(
                              child: SizedBox(
                                width: 176,
                                height: 176,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: c.accentPrimary,
                                  backgroundColor: c.accentPrimary.withValues(
                                    alpha: 0.12,
                                  ),
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: () async {
                              final msg = await controller.toggleConnection();
                              if (context.mounted) {
                                PomeloToast.show(context, msg);
                              }
                            },
                            child: LiquidGlassLens(
                              enabled: !runtime.isConnected,
                              borderRadius: 74,
                              blurSigma: 6,
                              refractAmp: 16,
                              bevelWidth: 22,
                              dispersion: 0.15,
                              magnify: 0.035,
                              saturation: 1.55,
                              frost: 0.0,
                              tintColor: runtime.isConnecting
                                  ? c.accentPrimary
                                  : (c.isDark
                                        ? const Color(0xFF1C1C1E)
                                        : Colors.white),
                              tintAlpha: runtime.isConnecting
                                  ? 0.16
                                  : (c.isDark ? 0.18 : 0.24),
                              rimIntensity: 0.72,
                              topReflection: 0.10,
                              innerShading: 0.045,
                              causticStrength: 0.11,
                              bezelShine: 0.88,
                              shadows: [
                                BoxShadow(
                                  color: runtime.isConnected
                                      ? c.accentMint.withValues(
                                          alpha: c.isDark ? 0.42 : 0.36,
                                        )
                                      : (runtime.isConnecting
                                            ? c.accentPrimary.withValues(
                                                alpha: 0.26,
                                              )
                                            : Colors.black.withValues(
                                                alpha: c.isDark ? 0.28 : 0.10,
                                              )),
                                  blurRadius: runtime.isConnected ? 28 : 22,
                                  offset: Offset(
                                    0,
                                    runtime.isConnected ? 10 : 8,
                                  ),
                                ),
                              ],
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                                width: 148,
                                height: 148,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: runtime.isConnected
                                      ? LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: c.isDark
                                              ? const [
                                                  Color(0xFF34D85E),
                                                  Color(0xFF1EA843),
                                                ]
                                              : const [
                                                  Color(0xFF3CD161),
                                                  Color(0xFF24B249),
                                                ],
                                        )
                                      : null,
                                  border: runtime.isConnected
                                      ? Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.45,
                                          ),
                                          width: 1.1,
                                        )
                                      : null,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (runtime.isConnected)
                                      Positioned(
                                        top: 6,
                                        left: 20,
                                        right: 20,
                                        height: 54,
                                        child: IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                    top: Radius.circular(999),
                                                    bottom: Radius.elliptical(
                                                      120,
                                                      42,
                                                    ),
                                                  ),
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  Colors.white.withValues(
                                                    alpha: 0.34,
                                                  ),
                                                  Colors.white.withValues(
                                                    alpha: 0,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.power_settings_new_rounded,
                                          size: 36,
                                          color: runtime.isConnected
                                              ? Colors.white
                                              : (runtime.isConnecting
                                                    ? c.accentPrimaryText
                                                    : c.accentPrimary),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          runtime.isConnected
                                              ? s.connected
                                              : (runtime.isConnecting
                                                    ? s.connecting
                                                    : s.tapToConnect),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: runtime.isConnected
                                                ? Colors.white
                                                : (runtime.isConnecting
                                                      ? c.accentPrimaryText
                                                      : c.textPrimary),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Consumer(
                                          builder: (context, ref, _) {
                                            final elapsed = runtime.isConnected
                                                ? ref.watch(
                                                    pomeloTelemetryProvider
                                                        .select(
                                                          (t) => t.elapsed,
                                                        ),
                                                  )
                                                : Duration.zero;
                                            return Text(
                                              runtime.isConnected
                                                  ? formatDuration(elapsed)
                                                  : (runtime.isConnecting
                                                        ? s.creatingTun
                                                        : s.vpnStopped),
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                                color:
                                                    (runtime.isConnected
                                                            ? Colors.white
                                                            : c.textSecondary)
                                                        .withValues(
                                                          alpha: 0.90,
                                                        ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ),
              ),
              if (runtime.isConnected && settings.adBlock.enabled)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GestureDetector(
                    onTap: () =>
                        ref.read(activeTabProvider.notifier).state = 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.accentMintBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: c.accentMint.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shield_rounded,
                            size: 14,
                            color: c.accentMintDark,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            s.adBlockDashboardPill(
                              runtime.adBlockBlockedCount,
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: c.accentMintDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (runtime.vpnStatus == VpnStatus.error &&
                  runtime.errorMessage != null &&
                  runtime.errorMessage!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.accentCoralBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      runtime.errorMessage!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.accentCoral,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // Draggable Liquid Glass Segmented Proxy Mode Selector
        PomeloLiquidModeControl(
          selectedMode: settings.mode,
          isConnected: runtime.isConnected,
          isEn: s.isEn,
          onSelect: (mode) async {
            final msg = await controller.setProxyMode(mode);
            if (context.mounted) PomeloToast.show(context, msg);
          },
        ),

        const SizedBox(height: 14),

        // Active Outbound Node Card (or Empty Profile CTA)
        PomeloCard(
          onTap: () {
            if (!hasProfile) {
              ref.read(activeTabProvider.notifier).state = 2;
              ProfilesPage.openImportSubscriptionSheet(context, ref);
            } else {
              ref.read(activeTabProvider.notifier).state = 1;
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasProfile
                            ? Icons.public_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 15,
                        color: hasProfile
                            ? c.accentPrimaryText
                            : c.accentMintDark,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        hasProfile ? s.activeOutbound : s.getStarted,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    hasProfile ? s.switchAction : s.importAction,
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasProfile
                              ? (activeNodeName ?? s.noNodeSelected)
                              : s.noProfilesTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          !hasProfile ? s.noProfilesSubtitle : activeSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: activeNodeName == null
                        ? null
                        : () async {
                            final msg = await controller
                                .testSingleNodeDelay(activeNodeName);
                            if (context.mounted) PomeloToast.show(context, msg);
                          },
                    child: LatencyPill(
                      delayMs: activeDelay,
                      testing: isTestingActiveNode,
                      isEn: s.isEn,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Dual real-time speed cards
        Consumer(
          builder: (context, ref, _) {
            final telemetry = ref.watch(pomeloTelemetryProvider);
            return Row(
              children: [
                Expanded(
                  child: _SpeedCard(
                    label: s.downloadSpeed,
                    icon: Icons.arrow_downward_rounded,
                    accentColor: c.accentMintDark,
                    lineColor: c.accentMint,
                    speedText: formatBytes(
                      telemetry.downBytesPerSec,
                      perSecond: true,
                    ),
                    totalText:
                        '${s.sessionUsed} ${formatBytes(telemetry.downTotalBytes)}',
                    history: telemetry.downHistory,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SpeedCard(
                    label: s.uploadSpeed,
                    icon: Icons.arrow_upward_rounded,
                    accentColor: c.accentBlue,
                    lineColor: c.accentBlue,
                    speedText: formatBytes(
                      telemetry.upBytesPerSec,
                      perSecond: true,
                    ),
                    totalText:
                        '${s.sessionUsed} ${formatBytes(telemetry.upTotalBytes)}',
                    history: telemetry.upHistory,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.lineColor,
    required this.speedText,
    required this.totalText,
    required this.history,
  });

  final String label;
  final IconData icon;
  final Color accentColor;
  final Color lineColor;
  final String speedText;
  final String totalText;
  final List<double> history;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return PomeloCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            speedText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          SpeedSparkline(values: history, color: lineColor),
          const SizedBox(height: 4),
          Text(
            totalText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

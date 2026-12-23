import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/proxy_models.dart';
import '../core/models/vpn_models.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/pomelo_widgets.dart';
import 'profiles_page.dart';
import 'settings_page.dart';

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
    final isDashboardVisible =
        ref.watch(activeTabProvider.select((i) => i == 0));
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
    final hasProfile = profilesState.profiles.isNotEmpty;
    final isTestingActiveNode = activeNodeName != null &&
        (runtime.testingNodes.contains(activeNodeName) ||
            (activeProfile != null &&
                runtime.testingNodes
                    .contains('${activeProfile.id}::$activeNodeName')));

    final shouldPulse =
        runtime.isConnected && isDashboardVisible && _isAppForeground;
    if (shouldPulse && !_pulseController.isAnimating) {
      _pulseController.repeat();
    } else if (!shouldPulse && _pulseController.isAnimating) {
      _pulseController.stop();
    }

    final statusDotColor = runtime.isConnected
        ? c.accentMint
        : (runtime.isConnecting ? c.accentPrimary : c.textMuted);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: statusDotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Pomelo',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        PomeloIconButton(
                          icon: Icons.settings_outlined,
                          floating: true,
                          size: 36,
                          iconSize: 18,
                          onTap: () =>
                              ref.read(activeTabProvider.notifier).state = 3,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    PomeloCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      onTap: () {
                        if (!hasProfile) {
                          ref.read(activeTabProvider.notifier).state = 2;
                          ProfilesPage.openImportSubscriptionSheet(
                            context,
                            ref,
                          );
                        } else {
                          ref.read(activeTabProvider.notifier).state = 1;
                        }
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: hasProfile
                                  ? c.accentPrimaryBg
                                  : c.accentMintBg,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              hasProfile
                                  ? Icons.public_rounded
                                  : Icons.add_rounded,
                              size: 19,
                              color: hasProfile
                                  ? c.accentPrimary
                                  : c.accentMintDark,
                            ),
                          ),
                          const SizedBox(width: 12),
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
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        !hasProfile
                                            ? s.noProfilesSubtitle
                                            : (activeProfile?.name ??
                                                  s.tapToChooseGroup),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ),
                                    if (activeNode != null) ...[
                                      const SizedBox(width: 6),
                                      ProtoTag(
                                        tag: activeNode.shortProtocolTag,
                                      ),
                                    ],
                                  ],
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
                                    if (context.mounted) {
                                      PomeloToast.show(context, msg);
                                    }
                                  },
                            child: LatencyPill(
                              delayMs: activeDelay,
                              testing: isTestingActiveNode,
                              isEn: s.isEn,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: 12),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RepaintBoundary(
                            child: SizedBox(
                              width: 192,
                              height: 192,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (runtime.isConnected)
                                    RepaintBoundary(
                                      child: AnimatedBuilder(
                                        animation: _pulseController,
                                        builder: (context, _) {
                                          final t = _pulseController.value;
                                          final scale = 0.88 + t * 0.24;
                                          final opacity = (1.0 - t) * 0.42;
                                          return Transform.scale(
                                            scale: scale,
                                            child: Container(
                                              width: 162,
                                              height: 162,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: c.accentMint
                                                      .withValues(
                                                        alpha: opacity,
                                                      ),
                                                  width: 2.5,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  if (runtime.isConnecting)
                                    RepaintBoundary(
                                      child: SizedBox(
                                        width: 172,
                                        height: 172,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: c.accentPrimary,
                                          backgroundColor: c.accentPrimary
                                              .withValues(alpha: 0.14),
                                        ),
                                      ),
                                    ),
                                  GestureDetector(
                                    onTap: () async {
                                      final msg = await controller
                                          .toggleConnection();
                                      if (context.mounted) {
                                        PomeloToast.show(context, msg);
                                      }
                                    },
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 260,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      width: 156,
                                      height: 156,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: runtime.isConnected
                                            ? c.accentMint
                                            : (runtime.isConnecting
                                                  ? c.accentPrimaryBg
                                                  : c.bgCard),
                                        border:
                                            (!runtime.isConnected && c.isDark)
                                            ? Border.all(
                                                color: c.borderSubtle,
                                                width: 1.0,
                                              )
                                            : null,
                                        boxShadow: [
                                          BoxShadow(
                                            color: runtime.isConnected
                                                ? c.accentMint.withValues(
                                                    alpha: c.isDark
                                                        ? 0.36
                                                        : 0.30,
                                                  )
                                                : (runtime.isConnecting
                                                      ? c.accentPrimary
                                                            .withValues(
                                                              alpha: 0.18,
                                                            )
                                                      : c.shadowCard),
                                            blurRadius: runtime.isConnected
                                                ? 28
                                                : 22,
                                            offset: Offset(
                                              0,
                                              runtime.isConnected ? 10 : 7,
                                            ),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.bolt_rounded,
                                            size: 44,
                                            color: runtime.isConnected
                                                ? Colors.white
                                                : (runtime.isConnecting
                                                      ? c.accentPrimary
                                                      : c.accentMint),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            runtime.isConnected
                                                ? s.connected
                                                : (runtime.isConnecting
                                                      ? s.connecting
                                                      : s.tapToConnect),
                                            style: TextStyle(
                                              fontSize: 15.5,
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
                                              final elapsed =
                                                  runtime.isConnected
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
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                  fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                  color: runtime.isConnected
                                                      ? Colors.white.withValues(
                                                          alpha: 0.88,
                                                        )
                                                      : c.textSecondary,
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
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
                                    ref.read(activeTabProvider.notifier).state =
                                        3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.accentMintBg,
                                    borderRadius: BorderRadius.circular(999),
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
                                          fontWeight: FontWeight.w700,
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
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: c.accentCoralBg,
                                  borderRadius: BorderRadius.circular(14),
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
                    const SizedBox(height: 12),
                    const Spacer(),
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
                                accentColor: c.accentPrimaryText,
                                lineColor: c.accentPrimary,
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
                    const SizedBox(height: 12),
                    PomeloSegmentedControl<ProxyMode>(
                      height: 42,
                      segments: [
                        for (final mode in ProxyMode.values)
                          (mode, mode.modeLabel(s.isEn)),
                      ],
                      selected: settings.mode,
                      onChanged: (mode) async {
                        final msg = await controller.setProxyMode(mode);
                        if (context.mounted) PomeloToast.show(context, msg);
                      },
                    ),
                    const SizedBox(height: 12),
                    PomeloPrimaryButton(
                      icon: runtime.isConnected
                          ? Icons.insights_rounded
                          : (hasProfile
                                ? Icons.public_rounded
                                : Icons.add_rounded),
                      label: runtime.isConnected
                          ? s.connectionDetailsBtn
                          : (hasProfile ? s.chooseProxyBtn : s.goImportProfile),
                      onTap: () {
                        if (runtime.isConnected) {
                          showConnectionsAndLogsSheet(context);
                        } else if (hasProfile) {
                          ref.read(activeTabProvider.notifier).state = 1;
                        } else {
                          ref.read(activeTabProvider.notifier).state = 2;
                          ProfilesPage.openImportSubscriptionSheet(
                            context,
                            ref,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
          const SizedBox(height: 5),
          Text(
            speedText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          SpeedSparkline(values: history, color: lineColor, height: 20),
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

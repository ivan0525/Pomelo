import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/proxy_models.dart';
import '../core/models/vpn_models.dart';
import '../core/platform/desktop_bridge.dart';
import '../core/services/app_update_service.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/pomelo_widgets.dart';
import '../widgets/windows_ota_dialog.dart';
import 'dashboard_page.dart';
import 'profiles_page.dart';
import 'proxies_page.dart';
import 'settings_page.dart';

/// Windows desktop shell featuring a persistent left navigation sidebar,
/// responsive centered content pane, and Win32 system tray synchronization.
class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({super.key, required this.onDeepLinkReceived});

  final void Function(String rawUri) onDeepLinkReceived;

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  late final DesktopBridge _desktopBridge;
  bool _isElevated = false;

  @override
  void initState() {
    super.initState();
    _desktopBridge = ref.read(desktopBridgeProvider);
    _desktopBridge.setHandlers(
      onTrayAction: _handleTrayAction,
      onQuitRequested: _handleQuitRequested,
      onDeepLinkReceived: widget.onDeepLinkReceived,
    );
    unawaited(_syncInitialDesktopState());
  }

  @override
  void dispose() {
    _desktopBridge.setHandlers();
    super.dispose();
  }

  Future<void> _syncInitialDesktopState() async {
    final settings = ref.read(settingsProvider);
    await _desktopBridge.setMinimizeToTray(settings.minimizeToTray);
    final elevated = await _desktopBridge.isElevated();
    if (mounted) {
      setState(() => _isElevated = elevated);
    }
    _pushTrayState();
  }

  Future<void> _handleTrayAction(String action) async {
    if (!mounted) return;
    final controller = ref.read(pomeloControllerProvider.notifier);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);

    switch (action) {
      case 'toggle_connect':
        final msg = await controller.toggleConnection();
        if (mounted) PomeloToast.show(context, msg);
        break;
      case 'mode_rule':
        final msg = await controller.setProxyMode(ProxyMode.rule);
        if (mounted) PomeloToast.show(context, msg);
        break;
      case 'mode_global':
        final msg = await controller.setProxyMode(ProxyMode.global);
        if (mounted) PomeloToast.show(context, msg);
        break;
      case 'mode_direct':
        final msg = await controller.setProxyMode(ProxyMode.direct);
        if (mounted) PomeloToast.show(context, msg);
        break;
      case 'toggle_sysproxy':
        final next = !ref.read(settingsProvider).systemProxyEnabled;
        await settingsNotifier.setSystemProxyEnabled(next);
        await controller.setSystemProxyLive(next);
        if (mounted) PomeloToast.show(context, s.systemProxyToggled(next));
        break;
    }
  }

  Future<void> _handleQuitRequested() async {
    await ref.read(pomeloControllerProvider.notifier).shutdownForExit();
    await _desktopBridge.quitApp();
  }

  void _pushTrayState() {
    if (!mounted) return;
    final runtime = ref.read(pomeloControllerProvider);
    final settings = ref.read(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final statusText = runtime.isConnected
        ? s.connected
        : (runtime.isConnecting ? s.connecting : s.vpnStopped);

    unawaited(
      _desktopBridge.updateTrayState(
        connected: runtime.isConnected,
        mode: settings.mode.apiValue,
        systemProxy: settings.systemProxyEnabled,
        tooltip: 'Pomelo · $statusText',
        showLabel: s.trayShowHide,
        connectLabel: s.trayConnect,
        disconnectLabel: s.trayDisconnect,
        modeRuleLabel: s.trayModeRule,
        modeGlobalLabel: s.trayModeGlobal,
        modeDirectLabel: s.trayModeDirect,
        sysProxyLabel: s.traySystemProxy,
        quitLabel: s.trayQuit,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final activeIndex = ref.watch(activeTabProvider);
    final settings = ref.watch(settingsProvider);
    final runtime = ref.watch(pomeloControllerProvider);
    final availableUpdate = ref.watch(availableWindowsUpdateProvider);
    final s = AppStrings.of(context, settings.locale);

    ref.listen<PomeloRuntimeState>(pomeloControllerProvider, (_, _) {
      _pushTrayState();
    });
    ref.listen<AppSettingsStateCompat>(
      settingsProvider.select(
        (v) => (v.mode, v.systemProxyEnabled, v.locale, v.minimizeToTray),
      ),
      (_, next) {
        unawaited(_desktopBridge.setMinimizeToTray(next.$4));
        _pushTrayState();
      },
    );

    final tabs = [
      (icon: Icons.bolt_rounded, label: s.tabConnect),
      (icon: Icons.public_rounded, label: s.tabProxies),
      (icon: Icons.description_outlined, label: s.tabProfiles),
      (icon: Icons.settings_outlined, label: s.tabSettings),
    ];

    final statusColor = runtime.isConnected
        ? c.accentMint
        : (runtime.vpnStatus == VpnStatus.error ? c.accentCoral : c.textMuted);

    return Scaffold(
      backgroundColor: c.bgPage,
      body: Row(
        children: [
          Container(
            width: 224,
            decoration: BoxDecoration(
              color: c.bgCard,
              border: Border(right: BorderSide(color: c.borderSubtle)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header (uses 'Pomelo Desktop' so Settings About test remains unique)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.accentYellowBg,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: c.accentYellow.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Icon(
                          Icons.shield_rounded,
                          size: 19,
                          color: c.accentYellowText,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pomelo Desktop',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isElevated ? s.adminBadge : s.standardUserBadge,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: _isElevated
                                    ? c.accentMintDark
                                    : c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                for (var i = 0; i < tabs.length; i++) ...[
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () =>
                          ref.read(activeTabProvider.notifier).state = i,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: activeIndex == i
                              ? c.accentYellowBg
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: activeIndex == i
                                ? c.accentYellow.withValues(alpha: 0.4)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              tabs[i].icon,
                              size: 19,
                              color: activeIndex == i
                                  ? c.accentYellowText
                                  : c.textSecondary,
                            ),
                            const SizedBox(width: 11),
                            Text(
                              tabs[i].label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: activeIndex == i
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: activeIndex == i
                                    ? c.accentYellowText
                                    : c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],

                const Spacer(),

                if (availableUpdate != null) ...[
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        if (AppUpdateService.isWindowsInstallerUpdate(
                          availableUpdate,
                        )) {
                          unawaited(
                            showWindowsOtaUpdateDialog(
                              context,
                              ref,
                              release: availableUpdate,
                              strings: s,
                            ),
                          );
                        } else {
                          final url =
                              availableUpdate.downloadUrl ??
                              availableUpdate.releaseUrl ??
                              '';
                          if (url.isEmpty) return;
                          final notes =
                              (availableUpdate.releaseNotes ?? '')
                                  .trim()
                                  .isNotEmpty
                              ? availableUpdate.releaseNotes!.trim()
                              : s.releaseNotesEmpty;
                          unawaited(
                            showGithubUpdateDialog(
                              context,
                              title: s.newVersionFoundTitle(
                                availableUpdate.latestVersion ?? '',
                              ),
                              releaseNotes: notes,
                              laterLabel: s.laterBtn,
                              downloadLabel: s.downloadUpdateBtn,
                              onDownload: () => ref
                                  .read(vpnBridgeProvider)
                                  .openExternalUrl(url),
                            ),
                          );
                        }
                      },
                      child: Ink(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: c.accentYellowBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: c.accentYellow.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.system_update_alt_rounded,
                              size: 16,
                              color: c.accentYellowText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.sidebarUpdateAvailable(
                                  availableUpdate.latestVersion ?? '',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: c.accentYellowText,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: c.accentYellowText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Live Desktop Status Card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.bgCardSoft,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              runtime.isConnected
                                  ? s.connected
                                  : (runtime.isConnecting
                                        ? s.connecting
                                        : s.vpnStopped),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${settings.mode.modeLabel(s.isEn)} · ${settings.tunEnabled ? "TUN" : (settings.systemProxyEnabled ? s.systemProxyTitle : "HTTP")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: c.textSecondary),
                      ),
                      if (runtime.isConnected) ...[
                        const SizedBox(height: 8),
                        Consumer(
                          builder: (context, ref, _) {
                            final down = ref.watch(
                              pomeloTelemetryProvider.select(
                                (t) => t.downBytesPerSec,
                              ),
                            );
                            final up = ref.watch(
                              pomeloTelemetryProvider.select(
                                (t) => t.upBytesPerSec,
                              ),
                            );
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '↓ ${formatBytes(down, perSecond: true)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: c.accentMintDark,
                                  ),
                                ),
                                Text(
                                  '↑ ${formatBytes(up, perSecond: true)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: IndexedStack(
                  index: activeIndex,
                  children: const [
                    DashboardPage(),
                    ProxiesPage(),
                    ProfilesPage(),
                    SettingsPage(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef AppSettingsStateCompat = (ProxyMode, bool, dynamic, bool);

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/vpn_bridge.dart';
import '../core/services/app_update_service.dart';
import '../desktop/views/desktop_profiles_view.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/android_ota_dialog.dart';
import '../widgets/pomelo_widgets.dart';
import '../widgets/windows_ota_dialog.dart';
import 'dashboard_page.dart';
import 'desktop_shell.dart';
import 'profiles_page.dart';
import 'proxies_page.dart';
import 'qr_scanner_page.dart';
import 'settings_page.dart';

class PomeloShell extends ConsumerStatefulWidget {
  const PomeloShell({super.key});

  @override
  ConsumerState<PomeloShell> createState() => _PomeloShellState();
}

class _PomeloShellState extends ConsumerState<PomeloShell>
    with WidgetsBindingObserver {
  late final VpnBridge _vpnBridge;
  bool _handlingShortcut = false;
  bool _showingUpdateDialog = false;
  Timer? _updateCheckTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vpnBridge = ref.read(vpnBridgeProvider);
    _vpnBridge.setShortcutActionHandler(_handleShortcutAction);
    _vpnBridge.setUpdateDownloadedHandler(_promptCompleteUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkDeepLink();
      _checkShortcutAction();
      _runAutoRefresh();
    });
    _updateCheckTimer = Timer(
      const Duration(seconds: 2),
      _checkForUpdateSilently,
    );
  }

  @override
  void dispose() {
    _updateCheckTimer?.cancel();
    _vpnBridge.setShortcutActionHandler(null);
    _vpnBridge.setUpdateDownloadedHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _checkForUpdateSilently() async {
    if (!mounted) return;
    try {
      if (!Platform.isWindows && AppUpdateService.isPlayChannel) {
        final info = await _vpnBridge.checkForAppUpdate();
        if (!mounted) return;
        final status = info['status'];
        if (status == 'downloaded') {
          await _promptCompleteUpdate();
        } else if (status == 'available' && info['flexibleAllowed'] == true) {
          await _vpnBridge.startFlexibleUpdate();
        }
        return;
      }

      final ver = await _vpnBridge.getAppVersion();
      final abi = await _vpnBridge.getDeviceAbi();
      if (!mounted || ver == null) return;
      final res = await ref
          .read(appUpdateServiceProvider)
          .checkGithubRelease(
            currentVersion: ver.versionName,
            preferredAbi: abi,
            targetPlatform: Platform.isWindows
                ? GithubReleaseTarget.windows
                : GithubReleaseTarget.android,
          );
      if (!mounted || res.status != GithubUpdateStatus.updateAvailable) return;
      if (Platform.isWindows) {
        ref.read(availableWindowsUpdateProvider.notifier).state = res;
      }
      if (_showingUpdateDialog || !mounted) return;
      final s = AppStrings.of(context, ref.read(settingsProvider).locale);
      final targetUrl = res.downloadUrl ?? res.releaseUrl;
      if (targetUrl == null || targetUrl.isEmpty) return;
      _showingUpdateDialog = true;
      try {
        if (Platform.isWindows &&
            AppUpdateService.isWindowsInstallerUpdate(res)) {
          await showWindowsOtaUpdateDialog(
            context,
            ref,
            release: res,
            strings: s,
          );
        } else if (Platform.isAndroid &&
            AppUpdateService.isAndroidApkUpdate(res)) {
          await showAndroidOtaUpdateDialog(
            context,
            ref,
            release: res,
            strings: s,
          );
        } else {
          await showGithubUpdateDialog(
            context,
            title: s.newVersionFoundTitle(res.latestVersion ?? ''),
            message: s.updateAvailablePromptBody,
            laterLabel: s.laterBtn,
            downloadLabel: s.downloadUpdateBtn,
            onDownload: () => _vpnBridge.openExternalUrl(targetUrl),
          );
        }
      } finally {
        _showingUpdateDialog = false;
      }
    } catch (_) {
      // Ignore silently on unsupported installs or unit test environments
    }
  }

  Future<void> _promptCompleteUpdate() async {
    if (!mounted || _showingUpdateDialog) return;
    _showingUpdateDialog = true;
    final c = context.pomelo;
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);
    try {
      final shouldRestart = await showDialog<bool>(
        context: context,
        barrierColor: const Color(0x4D000000),
        builder: (ctx) => PomeloGlassDialog(
          title: Text(s.updateReadyTitle),
          content: Text(s.updateReadyBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(s.laterBtn, style: TextStyle(color: c.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                s.restartNowBtn,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: c.accentPrimaryText,
                ),
              ),
            ),
          ],
        ),
      );
      if (shouldRestart == true) {
        await _vpnBridge.completeFlexibleUpdate();
      }
    } finally {
      _showingUpdateDialog = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(pomeloControllerProvider.notifier);
    if (state == AppLifecycleState.resumed) {
      controller.setForegroundActive(true);
      unawaited(controller.syncOnAppResume());
      _checkDeepLink();
      _checkShortcutAction();
      _runAutoRefresh();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      controller.setForegroundActive(false);
    }
  }

  Future<void> _checkShortcutAction() async {
    try {
      final action = await _vpnBridge.consumePendingShortcutAction();
      if (action == null || action.isEmpty || !mounted) return;
      await _handleShortcutAction(action);
    } catch (_) {
      // Ignore on unsupported platforms or tests
    }
  }

  Future<void> _handleShortcutAction(String action) async {
    if (!mounted || _handlingShortcut) return;
    _handlingShortcut = true;
    try {
      if (action == 'toggle_vpn') {
        ref.read(activeTabProvider.notifier).state = 0;
        final msg = await ref
            .read(pomeloControllerProvider.notifier)
            .toggleConnection();
        if (mounted) PomeloToast.show(context, msg);
      } else if (action == 'scan_qr') {
        final scanned = await Navigator.of(context).push<String>(
          MaterialPageRoute(builder: (_) => const QrScannerPage()),
        );
        if (scanned != null && scanned.isNotEmpty && mounted) {
          final s = AppStrings.of(context, ref.read(settingsProvider).locale);
          ref.read(activeTabProvider.notifier).state = 2;
          ProfilesPage.openImportSubscriptionSheet(
            context,
            ref,
            initialUrl: scanned,
          );
          PomeloToast.show(context, s.qrRecognized);
        }
      }
    } finally {
      _handlingShortcut = false;
    }
  }

  Future<void> _runAutoRefresh() async {
    try {
      final activeUpdated = await ref
          .read(profilesProvider.notifier)
          .autoRefreshDueProfiles();
      if (activeUpdated && mounted) {
        await ref.read(pomeloControllerProvider.notifier).reloadActiveProfile();
      }
    } catch (_) {}
  }

  Future<void> _checkDeepLink() async {
    try {
      final raw = await ref.read(vpnBridgeProvider).consumePendingDeepLink();
      if (raw == null || raw.isEmpty || !mounted) return;
      _handleDeepLinkUri(raw);
    } catch (_) {
      // Ignore on unsupported platforms or tests
    }
  }

  void _handleDeepLinkUri(String raw) {
    if (!mounted) return;
    final url = extractSubscriptionUrl(raw);
    if (url == null) return;
    final uri = Uri.tryParse(raw);
    final name = uri?.queryParameters['name'];
    ref.read(activeTabProvider.notifier).state = 2;
    if (Platform.isWindows) {
      DesktopProfilesView.openImportUrlDialog(
        context,
        ref,
        initialUrl: url,
        initialName: name,
      );
      return;
    }
    ProfilesPage.openImportSubscriptionSheet(
      context,
      ref,
      initialUrl: url,
      initialName: name,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return DesktopShell(onDeepLinkReceived: _handleDeepLinkUri);
    }
    final c = context.pomelo;
    final activeIndex = ref.watch(activeTabProvider);
    final isConnected = ref.watch(
      pomeloControllerProvider.select((r) => r.isConnected),
    );
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final tabs = [
      (
        icon: Icons.bolt_outlined,
        activeIcon: Icons.bolt_rounded,
        label: s.tabConnect,
      ),
      (
        icon: Icons.public_outlined,
        activeIcon: Icons.public_rounded,
        label: s.tabProxies,
      ),
      (
        icon: Icons.description_outlined,
        activeIcon: Icons.description_rounded,
        label: s.tabProfiles,
      ),
      (
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        label: s.tabSettings,
      ),
    ];
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: c.bgPage,
      resizeToAvoidBottomInset: false,
      body: PomeloAmbientCanvas(
        isConnected: isConnected,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              IndexedStack(
                index: activeIndex,
                children: const [
                  DashboardPage(),
                  ProxiesPage(),
                  ProfilesPage(),
                  SettingsPage(),
                ],
              ),

              // Subtle bottom edge scrim so content softly transitions behind dock
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: bottomInset + 96,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          c.bgPageBottom.withValues(alpha: 0.0),
                          c.bgPageBottom.withValues(
                            alpha: c.isDark ? 0.26 : 0.08,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Floating Liquid Glass capsule tab bar with live GLSL refraction
              Positioned(
                left: 18,
                right: 18,
                bottom: bottomInset + 14,
                child: PomeloGlassSurface(
                  borderRadius: BorderRadius.circular(999),
                  blurSigma: 10,
                  tintColor: c.isDark
                      ? const Color(0xFF1C1C22)
                      : Colors.white,
                  tintAlpha: c.isDark ? 0.22 : 0.26,
                  refractAmp: 18,
                  bevelWidth: 14,
                  chromatic: 0.16,
                  saturation: 1.65,
                  magnify: 0.03,
                  rimIntensity: 0.72,
                  topReflection: 0.10,
                  innerShading: 0.045,
                  causticStrength: 0.10,
                  bezelShine: 0.86,
                  padding: const EdgeInsets.all(5),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: c.isDark ? 0.45 : 0.14,
                      ),
                      blurRadius: 26,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: c.isDark ? 0.20 : 0.04,
                      ),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                  child: SizedBox(
                    height: 56,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final itemWidth = constraints.maxWidth / tabs.length;
                        return Stack(
                          children: [
                            // Sliding clear glass pill indicator
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutBack,
                              left: activeIndex * itemWidth,
                              top: 0,
                              bottom: 0,
                              width: itemWidth,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: c.isDark
                                        ? [
                                            Colors.white.withValues(alpha: 0.22),
                                            Colors.white.withValues(alpha: 0.09),
                                          ]
                                        : [
                                            Colors.white.withValues(alpha: 0.76),
                                            Colors.white.withValues(alpha: 0.44),
                                          ],
                                  ),
                                  border: Border.all(
                                    color: c.isDark
                                        ? Colors.white.withValues(alpha: 0.26)
                                        : Colors.white.withValues(alpha: 0.94),
                                    width: 0.85,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: c.isDark ? 0.28 : 0.07,
                                      ),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            Row(
                              children: [
                                for (var i = 0; i < tabs.length; i++)
                                  Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => ref
                                          .read(activeTabProvider.notifier)
                                          .state = i,
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            activeIndex == i
                                                ? tabs[i].activeIcon
                                                : tabs[i].icon,
                                            size: 21,
                                            color: activeIndex == i
                                                ? c.accentPrimary
                                                : c.textSecondary,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            tabs[i].label,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: activeIndex == i
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: activeIndex == i
                                                  ? c.accentPrimary
                                                  : c.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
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

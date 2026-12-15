import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/vpn_bridge.dart';
import '../core/services/app_update_service.dart';
import '../desktop/views/desktop_profiles_view.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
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
        } else {
          final notes = (res.releaseNotes ?? '').trim().isNotEmpty
              ? res.releaseNotes!.trim()
              : s.releaseNotesEmpty;
          await showGithubUpdateDialog(
            context,
            title: s.newVersionFoundTitle(res.latestVersion ?? ''),
            releaseNotes: notes,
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
        builder: (ctx) => AlertDialog(
          backgroundColor: c.bgCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            s.updateReadyTitle,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          content: Text(
            s.updateReadyBody,
            style: TextStyle(fontSize: 13.5, color: c.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(s.laterBtn, style: TextStyle(color: c.textMuted)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                s.restartNowBtn,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: c.accentYellowText,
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
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final tabs = [
      (icon: Icons.bolt_rounded, label: s.tabConnect),
      (icon: Icons.public_rounded, label: s.tabProxies),
      (icon: Icons.description_outlined, label: s.tabProfiles),
      (icon: Icons.settings_outlined, label: s.tabSettings),
    ];

    return Scaffold(
      backgroundColor: c.bgPage,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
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

            // Floating frosted-glass capsule navigation bar matching PRD.html `.bottom-nav`
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 14,
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: c.shadowNav,
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: c.bgNav,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    ref.read(activeTabProvider.notifier).state =
                                        i,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: activeIndex == i
                                        ? c.accentYellowBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        tabs[i].icon,
                                        size: 20,
                                        color: activeIndex == i
                                            ? c.accentYellowText
                                            : c.textSecondary,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tabs[i].label,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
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
                        ],
                      ),
                    ),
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

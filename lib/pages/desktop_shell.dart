import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/proxy_models.dart';
import '../core/models/settings_models.dart';
import '../core/models/vpn_models.dart';
import '../core/platform/desktop_bridge.dart';
import '../core/services/app_update_service.dart';
import '../desktop/desktop_destination.dart';
import '../desktop/desktop_theme.dart';
import '../desktop/views/desktop_connections_view.dart';
import '../desktop/views/desktop_dashboard_view.dart';
import '../desktop/views/desktop_logs_view.dart';
import '../desktop/views/desktop_profiles_view.dart';
import '../desktop/views/desktop_proxies_view.dart';
import '../desktop/views/desktop_rules_view.dart';
import '../desktop/views/desktop_settings_view.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../widgets/pomelo_widgets.dart';
import '../widgets/windows_ota_dialog.dart';

class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({super.key, required this.onDeepLinkReceived});

  final void Function(String rawUri) onDeepLinkReceived;

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  late final DesktopBridge _desktopBridge;
  late final PomeloController _controller;
  bool _isElevated = false;
  bool _inspectingTelemetry = false;

  @override
  void initState() {
    super.initState();
    _desktopBridge = ref.read(desktopBridgeProvider);
    _controller = ref.read(pomeloControllerProvider.notifier);
    _desktopBridge.setHandlers(
      onTrayAction: _handleTrayAction,
      onQuitRequested: _handleQuitRequested,
      onDeepLinkReceived: widget.onDeepLinkReceived,
    );
    unawaited(_syncInitialDesktopState());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncTelemetryInspection(_destinationForIndex(ref.read(activeTabProvider)));
    });
  }

  @override
  void dispose() {
    if (_inspectingTelemetry) {
      _inspectingTelemetry = false;
      _controller.endInspectingTelemetry();
    }
    _desktopBridge.setHandlers();
    super.dispose();
  }

  DesktopDestination _destinationForIndex(int index) {
    final clamped = index.clamp(0, DesktopDestination.values.length - 1);
    return DesktopDestination.values[clamped];
  }

  void _selectDestination(DesktopDestination destination) {
    ref.read(activeTabProvider.notifier).state = destination.index;
  }

  void _syncTelemetryInspection(DesktopDestination destination) {
    final needsTelemetry =
        destination == DesktopDestination.connections ||
        destination == DesktopDestination.logs;
    if (needsTelemetry && !_inspectingTelemetry) {
      _inspectingTelemetry = true;
      _controller.beginInspectingTelemetry();
    } else if (!needsTelemetry && _inspectingTelemetry) {
      _inspectingTelemetry = false;
      _controller.endInspectingTelemetry();
    }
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

  void _openUpdateDialog(GithubReleaseUpdateResult release, AppStrings s) {
    if (AppUpdateService.isWindowsInstallerUpdate(release)) {
      unawaited(
        showWindowsOtaUpdateDialog(
          context,
          ref,
          release: release,
          strings: s,
        ),
      );
      return;
    }
    final url = release.downloadUrl ?? release.releaseUrl ?? '';
    if (url.isEmpty) return;
    final notes = (release.releaseNotes ?? '').trim().isNotEmpty
        ? release.releaseNotes!.trim()
        : s.releaseNotesEmpty;
    unawaited(
      showGithubUpdateDialog(
        context,
        title: s.newVersionFoundTitle(release.latestVersion ?? ''),
        releaseNotes: notes,
        laterLabel: s.laterBtn,
        downloadLabel: s.downloadUpdateBtn,
        onDownload: () => ref.read(vpnBridgeProvider).openExternalUrl(url),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final activeIndex = ref.watch(activeTabProvider);
    final destination = _destinationForIndex(activeIndex);
    final settings = ref.watch(settingsProvider);
    final runtime = ref.watch(pomeloControllerProvider);
    final profilesCount = ref.watch(
      profilesProvider.select((v) => v.profiles.length),
    );
    final connectionsCount = ref.watch(
      pomeloConnectionsProvider.select((v) => v.length),
    );
    final availableUpdate = ref.watch(availableWindowsUpdateProvider);
    final s = AppStrings.of(context, settings.locale);

    ref.listen<int>(activeTabProvider, (_, next) {
      _syncTelemetryInspection(_destinationForIndex(next));
    });
    ref.listen<PomeloRuntimeState>(pomeloControllerProvider, (_, _) {
      _pushTrayState();
    });
    ref.listen<(ProxyMode, bool, AppLocalePreference, bool)>(
      settingsProvider.select(
        (v) => (v.mode, v.systemProxyEnabled, v.locale, v.minimizeToTray),
      ),
      (_, next) {
        unawaited(_desktopBridge.setMinimizeToTray(next.$4));
        _pushTrayState();
      },
    );

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
          _selectDestination(DesktopDestination.connect),
      const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
          _selectDestination(DesktopDestination.proxies),
      const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
          _selectDestination(DesktopDestination.profiles),
      const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
          _selectDestination(DesktopDestination.connections),
      const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
          _selectDestination(DesktopDestination.logs),
      const SingleActivator(LogicalKeyboardKey.digit6, control: true): () =>
          _selectDestination(DesktopDestination.rules),
      const SingleActivator(LogicalKeyboardKey.digit7, control: true): () =>
          _selectDestination(DesktopDestination.settings),
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
          unawaited(_handleTrayAction('toggle_connect')),
      const SingleActivator(
        LogicalKeyboardKey.keyP,
        control: true,
        shift: true,
      ): () => unawaited(_handleTrayAction('toggle_sysproxy')),
    };

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: p.bgPageTop,
          body: Row(
            children: [
              _DesktopSidebar(
                destination: destination,
                onSelect: _selectDestination,
                runtime: runtime,
                mode: settings.mode,
                profilesCount: profilesCount,
                connectionsCount: connectionsCount,
                availableUpdate: availableUpdate,
                onOpenUpdate: availableUpdate == null
                    ? null
                    : () => _openUpdateDialog(availableUpdate, s),
                strings: s,
              ),
              Expanded(
                child: DesktopAmbientCanvas(
                  isConnected: runtime.isConnected,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DesktopTopBar(title: destination.title(s)),
                      Expanded(
                        child: IndexedStack(
                          index: destination.index,
                          children: [
                            DesktopDashboardView(
                              onNavigate: _selectDestination,
                              isActivePage:
                                  destination == DesktopDestination.connect,
                            ),
                            DesktopProxiesView(onNavigate: _selectDestination),
                            const DesktopProfilesView(),
                            const DesktopConnectionsView(),
                            const DesktopLogsView(),
                            DesktopRulesView(
                              isActivePage:
                                  destination == DesktopDestination.rules,
                            ),
                            DesktopSettingsView(isElevated: _isElevated),
                          ],
                        ),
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

class _DesktopTopBar extends StatelessWidget {
  const _DesktopTopBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: p.borderSubtle.withValues(alpha: 0.7)),
        ),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.destination,
    required this.onSelect,
    required this.runtime,
    required this.mode,
    required this.profilesCount,
    required this.connectionsCount,
    required this.availableUpdate,
    required this.onOpenUpdate,
    required this.strings,
  });

  final DesktopDestination destination;
  final ValueChanged<DesktopDestination> onSelect;
  final PomeloRuntimeState runtime;
  final ProxyMode mode;
  final int profilesCount;
  final int connectionsCount;
  final GithubReleaseUpdateResult? availableUpdate;
  final VoidCallback? onOpenUpdate;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final s = strings;

    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: p.bgSidebar,
        border: Border(right: BorderSide(color: p.borderSubtle)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SidebarNavItem(
            destination: DesktopDestination.connect,
            label: DesktopDestination.connect.title(s),
            selected: destination == DesktopDestination.connect,
            onTap: () => onSelect(DesktopDestination.connect),
            trailing: runtime.isConnected
                ? Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: destination == DesktopDestination.connect
                          ? Colors.white
                          : p.accentMint,
                      shape: BoxShape.circle,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 2),
          _SidebarNavItem(
            destination: DesktopDestination.proxies,
            label: DesktopDestination.proxies.title(s),
            selected: destination == DesktopDestination.proxies,
            onTap: () => onSelect(DesktopDestination.proxies),
          ),
          const SizedBox(height: 2),
          _SidebarNavItem(
            destination: DesktopDestination.profiles,
            label: DesktopDestination.profiles.title(s),
            selected: destination == DesktopDestination.profiles,
            onTap: () => onSelect(DesktopDestination.profiles),
            trailing: profilesCount > 0
                ? _SidebarCountBadge(
                    count: profilesCount,
                    selected: destination == DesktopDestination.profiles,
                  )
                : null,
          ),
          const SizedBox(height: 18),
          _SidebarSectionLabel(label: s.sidebarSectionMonitor),
          const SizedBox(height: 6),
          _SidebarNavItem(
            destination: DesktopDestination.connections,
            label: DesktopDestination.connections.title(s),
            selected: destination == DesktopDestination.connections,
            onTap: () => onSelect(DesktopDestination.connections),
            trailing: connectionsCount > 0
                ? _SidebarCountBadge(
                    count: connectionsCount,
                    selected: destination == DesktopDestination.connections,
                  )
                : null,
          ),
          const SizedBox(height: 2),
          _SidebarNavItem(
            destination: DesktopDestination.logs,
            label: DesktopDestination.logs.title(s),
            selected: destination == DesktopDestination.logs,
            onTap: () => onSelect(DesktopDestination.logs),
          ),
          const SizedBox(height: 2),
          _SidebarNavItem(
            destination: DesktopDestination.rules,
            label: DesktopDestination.rules.title(s),
            selected: destination == DesktopDestination.rules,
            onTap: () => onSelect(DesktopDestination.rules),
          ),
          const SizedBox(height: 18),
          _SidebarSectionLabel(label: s.sidebarSectionSystem),
          const SizedBox(height: 6),
          _SidebarNavItem(
            destination: DesktopDestination.settings,
            label: DesktopDestination.settings.title(s),
            selected: destination == DesktopDestination.settings,
            onTap: () => onSelect(DesktopDestination.settings),
            trailing: availableUpdate != null
                ? Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: destination == DesktopDestination.settings
                          ? Colors.white
                          : p.accentMint,
                      shape: BoxShape.circle,
                    ),
                  )
                : null,
          ),
          const Spacer(),
          if (availableUpdate != null && onOpenUpdate != null) ...[
            _SidebarUpdateBanner(
              label: s.sidebarUpdateAvailable(
                availableUpdate!.latestVersion ?? '',
              ),
              onTap: onOpenUpdate!,
            ),
            const SizedBox(height: 10),
          ],
          _SidebarStatusCapsule(
            runtime: runtime,
            mode: mode,
            strings: s,
          ),
        ],
      ),
    );
  }
}

class _SidebarSectionLabel extends StatelessWidget {
  const _SidebarSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: p.textMuted,
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.destination,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final DesktopDestination destination;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final bgColor = widget.selected
        ? p.accentPrimary
        : (_hovered
              ? p.bgCardSoft.withValues(alpha: p.isDark ? 0.65 : 0.85)
              : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                widget.destination.icon,
                size: 17,
                color: widget.selected ? Colors.white : p.accentPrimary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: widget.selected ? Colors.white : p.textPrimary,
                  ),
                ),
              ),
              if (widget.trailing != null) ...[
                const SizedBox(width: 6),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarCountBadge extends StatelessWidget {
  const _SidebarCountBadge({required this.count, required this.selected});

  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: selected
            ? Colors.white.withValues(alpha: 0.22)
            : p.bgCardSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : p.textSecondary,
        ),
      ),
    );
  }
}

class _SidebarUpdateBanner extends StatefulWidget {
  const _SidebarUpdateBanner({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_SidebarUpdateBanner> createState() => _SidebarUpdateBannerState();
}

class _SidebarUpdateBannerState extends State<_SidebarUpdateBanner> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? p.accentPrimary.withValues(alpha: p.isDark ? 0.28 : 0.16)
                : p.accentPrimaryBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: p.accentPrimary.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.arrow_circle_down_rounded,
                size: 16,
                color: p.accentPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.accentPrimary,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: p.accentPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarStatusCapsule extends StatelessWidget {
  const _SidebarStatusCapsule({
    required this.runtime,
    required this.mode,
    required this.strings,
  });

  final PomeloRuntimeState runtime;
  final ProxyMode mode;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final s = strings;
    final statusColor = runtime.isConnected
        ? p.accentMint
        : (runtime.isConnecting
              ? p.accentYellow
              : (runtime.vpnStatus == VpnStatus.error
                    ? p.accentCoral
                    : p.textMuted));
    final statusLabel = runtime.isConnected
        ? s.connected
        : (runtime.isConnecting ? s.connecting : s.vpnStopped);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.22 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: p.accentPrimaryBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  mode.modeLabel(s.isEn),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: p.accentPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (runtime.isConnected) ...[
            const SizedBox(height: 7),
            Consumer(
              builder: (context, ref, _) {
                final down = ref.watch(
                  pomeloTelemetryProvider.select((t) => t.downBytesPerSec),
                );
                final up = ref.watch(
                  pomeloTelemetryProvider.select((t) => t.upBytesPerSec),
                );
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '↓ ${formatBytes(down, perSecond: true)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: p.accentMint,
                      ),
                    ),
                    Text(
                      '↑ ${formatBytes(up, perSecond: true)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: p.accentPrimary,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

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
  bool _isMaximized = false;
  bool _inspectingTelemetry = false;
  bool? _lastSyncedDark;

  @override
  void initState() {
    super.initState();
    _desktopBridge = ref.read(desktopBridgeProvider);
    _controller = ref.read(pomeloControllerProvider.notifier);
    _desktopBridge.setHandlers(
      onTrayAction: _handleTrayAction,
      onQuitRequested: _handleQuitRequested,
      onDeepLinkReceived: widget.onDeepLinkReceived,
      onWindowMaximizedChanged: (maximized) {
        if (mounted && _isMaximized != maximized) {
          setState(() => _isMaximized = maximized);
        }
      },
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
    final results = await Future.wait<bool>([
      _desktopBridge.isElevated(),
      _desktopBridge.isWindowMaximized(),
    ]);
    if (mounted) {
      setState(() {
        _isElevated = results[0];
        _isMaximized = results[1];
      });
    }
    _pushTrayState();
  }

  Future<void> _toggleMaximize() async {
    final maximized = await _desktopBridge.toggleMaximizeWindow();
    if (mounted && _isMaximized != maximized) {
      setState(() => _isMaximized = maximized);
    }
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
    if (_lastSyncedDark != p.isDark) {
      _lastSyncedDark = p.isDark;
      unawaited(_desktopBridge.setWindowTheme(isDark: p.isDark));
    }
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
                onStartDrag: () => unawaited(_desktopBridge.startWindowDrag()),
                onToggleMaximize: () => unawaited(_toggleMaximize()),
                strings: s,
              ),
              Expanded(
                child: DesktopAmbientCanvas(
                  isConnected: runtime.isConnected,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DesktopTopBar(
                        title: destination.title(s),
                        isMaximized: _isMaximized,
                        strings: s,
                        onStartDrag: () =>
                            unawaited(_desktopBridge.startWindowDrag()),
                        onMinimize: () =>
                            unawaited(_desktopBridge.minimizeWindow()),
                        onToggleMaximize: () => unawaited(_toggleMaximize()),
                        onClose: () => unawaited(_desktopBridge.closeWindow()),
                      ),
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
  const _DesktopTopBar({
    required this.title,
    required this.isMaximized,
    required this.strings,
    required this.onStartDrag,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
  });

  final String title;
  final bool isMaximized;
  final AppStrings strings;
  final VoidCallback onStartDrag;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return SizedBox(
      height: 48,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => onStartDrag(),
              onDoubleTap: onToggleMaximize,
              child: Padding(
                padding: const EdgeInsets.only(left: 24, right: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _WindowCaptionButton(
                kind: _CaptionButtonKind.minimize,
                tooltip: strings.windowMinimizeTooltip,
                onPressed: onMinimize,
              ),
              _WindowCaptionButton(
                kind: isMaximized
                    ? _CaptionButtonKind.restore
                    : _CaptionButtonKind.maximize,
                tooltip: isMaximized
                    ? strings.windowRestoreTooltip
                    : strings.windowMaximizeTooltip,
                onPressed: onToggleMaximize,
              ),
              _WindowCaptionButton(
                kind: _CaptionButtonKind.close,
                tooltip: strings.windowCloseTooltip,
                onPressed: onClose,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _CaptionButtonKind { minimize, maximize, restore, close }

class _WindowCaptionButton extends StatefulWidget {
  const _WindowCaptionButton({
    required this.kind,
    required this.tooltip,
    required this.onPressed,
  });

  final _CaptionButtonKind kind;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_WindowCaptionButton> createState() => _WindowCaptionButtonState();
}

class _WindowCaptionButtonState extends State<_WindowCaptionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final isClose = widget.kind == _CaptionButtonKind.close;

    final baseHover = isClose
        ? const Color(0xFFE81123)
        : (p.isDark ? Colors.white : Colors.black);
    Color bg = baseHover.withValues(alpha: 0.0);
    if (isClose) {
      if (_pressed) {
        bg = const Color(0xFFC42B1C).withValues(alpha: 0.9);
      } else if (_hovered) {
        bg = const Color(0xFFE81123);
      }
    } else if (_pressed) {
      bg = baseHover.withValues(alpha: p.isDark ? 0.12 : 0.09);
    } else if (_hovered) {
      bg = baseHover.withValues(alpha: p.isDark ? 0.08 : 0.055);
    }

    final fg = (isClose && (_hovered || _pressed))
        ? Colors.white
        : p.textPrimary.withValues(alpha: _hovered ? 1.0 : 0.82);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        hitTestBehavior: HitTestBehavior.opaque,
        cursor: SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 46,
            height: 36,
            color: bg,
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size(10, 10),
              painter: _CaptionGlyphPainter(kind: widget.kind, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptionGlyphPainter extends CustomPainter {
  const _CaptionGlyphPainter({required this.kind, required this.color});

  final _CaptionButtonKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.05
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;

    switch (kind) {
      case _CaptionButtonKind.minimize:
        final y = size.height * 0.52;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        break;
      case _CaptionButtonKind.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
            const Radius.circular(1.5),
          ),
          paint,
        );
        break;
      case _CaptionButtonKind.restore:
        final front = Rect.fromLTWH(0.5, 2.5, size.width - 3, size.height - 3);
        canvas.drawRRect(
          RRect.fromRectAndRadius(front, const Radius.circular(1.3)),
          paint,
        );
        final back = Path()
          ..moveTo(2.5, 2.5)
          ..lineTo(2.5, 1.3)
          ..quadraticBezierTo(2.5, 0.5, 3.3, 0.5)
          ..lineTo(size.width - 1.3, 0.5)
          ..quadraticBezierTo(size.width - 0.5, 0.5, size.width - 0.5, 1.3)
          ..lineTo(size.width - 0.5, size.height - 3.3)
          ..quadraticBezierTo(
            size.width - 0.5,
            size.height - 2.5,
            size.width - 1.3,
            size.height - 2.5,
          )
          ..lineTo(size.width - 2.5, size.height - 2.5);
        canvas.drawPath(back, paint);
        break;
      case _CaptionButtonKind.close:
        canvas.drawLine(
          const Offset(0.5, 0.5),
          Offset(size.width - 0.5, size.height - 0.5),
          paint,
        );
        canvas.drawLine(
          Offset(size.width - 0.5, 0.5),
          Offset(0.5, size.height - 0.5),
          paint,
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _CaptionGlyphPainter oldDelegate) {
    return oldDelegate.kind != kind || oldDelegate.color != color;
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
    required this.onStartDrag,
    required this.onToggleMaximize,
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
  final VoidCallback onStartDrag;
  final VoidCallback onToggleMaximize;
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
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => onStartDrag(),
            onDoubleTap: onToggleMaximize,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: p.isDark ? 0.28 : 0.10,
                            ),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5.5),
                        child: Image.asset(
                          'assets/images/pomelo_icon.png',
                          width: 22,
                          height: 22,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Pomelo',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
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
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final hoverInk = p.isDark ? Colors.white : const Color(0xFF0F172A);
    final bgColor = widget.selected
        ? p.accentPrimary
        : (_pressed
              ? hoverInk.withValues(alpha: p.isDark ? 0.13 : 0.11)
              : (_hovered
                    ? hoverInk.withValues(alpha: p.isDark ? 0.08 : 0.072)
                    : hoverInk.withValues(alpha: 0.0)));

    return MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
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
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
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
                  s.isEn ? mode.enLabel : mode.zhLabel,
                  style: TextStyle(
                    fontSize: 11,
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
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: p.accentMint,
                      ),
                    ),
                    Text(
                      '↑ ${formatBytes(up, perSecond: true)}',
                      style: TextStyle(
                        fontSize: 11,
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

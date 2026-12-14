import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/settings_models.dart';
import '../../core/services/app_update_service.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../../widgets/windows_ota_dialog.dart';
import '../desktop_components.dart';
import '../desktop_theme.dart';

class DesktopSettingsView extends ConsumerStatefulWidget {
  const DesktopSettingsView({super.key, required this.isElevated});

  final bool isElevated;

  @override
  ConsumerState<DesktopSettingsView> createState() =>
      _DesktopSettingsViewState();
}

class _DesktopSettingsViewState extends ConsumerState<DesktopSettingsView> {
  late final TextEditingController _portCtrl;
  late final TextEditingController _delayUrlCtrl;
  String _appVersionName = '1.1.1';
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _portCtrl = TextEditingController(text: '${settings.mixedPort}');
    _delayUrlCtrl = TextEditingController(text: settings.delayTestUrl);
    unawaited(_loadVersion());
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _delayUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await ref.read(vpnBridgeProvider).getAppVersion();
      if (info != null && mounted) {
        setState(() => _appVersionName = info.versionName);
      }
    } catch (_) {}
  }

  Future<void> _reconnectIfActive(String label) async {
    final runtime = ref.read(pomeloControllerProvider);
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);
    if (!runtime.isConnected) {
      if (mounted) PomeloToast.show(context, label);
      return;
    }
    if (mounted) PomeloToast.show(context, s.reconnectingWithLabel(label));
    final msg = await ref.read(pomeloControllerProvider.notifier).reconnect();
    if (mounted) PomeloToast.show(context, msg);
  }

  Future<void> _promptAdminElevation(AppStrings s) async {
    final p = DesktopPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.isDark ? const Color(0xFF202227) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.borderSubtle),
        ),
        title: Text(
          s.tunAdminRequiredTitle,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
          ),
        ),
        content: Text(
          s.tunAdminRequiredBody,
          style: TextStyle(fontSize: 13, color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
          ),
          DesktopGlassButton(
            prominent: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.relaunchAsAdminBtn),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await ref.read(desktopBridgeProvider).relaunchAsAdmin();
    if (!ok && mounted) {
      PomeloToast.show(context, s.relaunchAsAdminFailed);
    }
  }

  Future<void> _commitPort(AppStrings s) async {
    final parsed = int.tryParse(_portCtrl.text.trim());
    if (parsed == null || parsed < 1024 || parsed > 65535) {
      _portCtrl.text = '${ref.read(settingsProvider).mixedPort}';
      PomeloToast.show(context, s.portRangeInvalid);
      return;
    }
    await ref.read(settingsProvider.notifier).setMixedPort(parsed);
    await _reconnectIfActive(s.overridesSaved);
  }

  Future<void> _commitDelayUrl(AppStrings s) async {
    final trimmed = _delayUrlCtrl.text.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      _delayUrlCtrl.text = ref.read(settingsProvider).delayTestUrl;
      PomeloToast.show(context, s.delayUrlInvalid);
      return;
    }
    await ref.read(settingsProvider.notifier).setDelayTestUrl(trimmed);
    if (mounted) PomeloToast.show(context, s.delayUrlUpdated);
  }

  Future<void> _checkUpdates(AppStrings s) async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final abi = await ref.read(vpnBridgeProvider).getDeviceAbi();
      final res = await ref
          .read(appUpdateServiceProvider)
          .checkGithubRelease(
            currentVersion: _appVersionName,
            preferredAbi: abi,
          );
      if (!mounted) return;
      if (res.status == GithubUpdateStatus.updateAvailable) {
        ref.read(availableWindowsUpdateProvider.notifier).state = res;
        if (AppUpdateService.isWindowsInstallerUpdate(res)) {
          await showWindowsOtaUpdateDialog(
            context,
            ref,
            release: res,
            strings: s,
          );
        } else {
          final target = res.downloadUrl ?? res.releaseUrl ?? '';
          if (target.isNotEmpty) {
            await ref.read(vpnBridgeProvider).openExternalUrl(target);
          }
        }
      } else if (res.status == GithubUpdateStatus.upToDate) {
        PomeloToast.show(context, s.alreadyLatestVersion(_appVersionName));
      } else {
        PomeloToast.show(context, s.checkUpdateFailed);
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _openAllowlistDialog(AppStrings s) async {
    final draftCtrl = TextEditingController();
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final p = DesktopPalette.of(ctx);
          final adBlock = dialogRef.watch(
            settingsProvider.select((v) => v.adBlock),
          );
          final recent = dialogRef
              .watch(
                pomeloControllerProvider.select((v) => v.recentBlockedDomains),
              )
              .where((d) => !adBlock.allowlist.contains(d))
              .toList();

          return StatefulBuilder(
            builder: (ctx, setDlgState) => AlertDialog(
              backgroundColor: p.isDark
                  ? const Color(0xFF202227)
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: p.borderSubtle),
              ),
              title: Text(
                s.adBlockAllowlistTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              content: SizedBox(
                width: 440,
                height: 360,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: draftCtrl,
                            style: TextStyle(
                              fontSize: 13,
                              color: p.textPrimary,
                            ),
                            decoration: _inlineFieldDecoration(
                              p,
                              s.adBlockDomainHint,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DesktopGlassButton(
                          prominent: true,
                          onPressed: () async {
                            final raw = draftCtrl.text.trim();
                            final normalized = AdBlockConfig.normalizeDomain(
                              raw,
                            );
                            if (normalized == null) {
                              setDlgState(
                                () => errorMsg = s.adBlockInvalidDomain,
                              );
                              return;
                            }
                            setDlgState(() => errorMsg = null);
                            draftCtrl.clear();
                            final msg = await dialogRef
                                .read(pomeloControllerProvider.notifier)
                                .addAdBlockAllowlistDomain(normalized);
                            if (mounted) PomeloToast.show(context, msg);
                          },
                          child: Text(s.adBlockAddBtn),
                        ),
                      ],
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        errorMsg!,
                        style: TextStyle(fontSize: 12, color: p.accentCoral),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView(
                        children: [
                          if (adBlock.allowlist.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  s.adBlockAllowlistEmpty,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                            )
                          else
                            for (final domain in adBlock.allowlist)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: p.bgCardSoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        domain,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontFamily: 'Consolas',
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ),
                                    MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        onTap: () async {
                                          final msg = await dialogRef
                                              .read(
                                                pomeloControllerProvider
                                                    .notifier,
                                              )
                                              .removeAdBlockAllowlistDomain(
                                                domain,
                                              );
                                          if (mounted) {
                                            PomeloToast.show(context, msg);
                                          }
                                        },
                                        child: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 16,
                                          color: p.accentCoral,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          if (recent.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              s.adBlockRecentBlockedSection.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final domain in recent)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: p.bgCardSoft.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        domain,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontFamily: 'Consolas',
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ),
                                    DesktopGlassButton(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      onPressed: () async {
                                        final msg = await dialogRef
                                            .read(
                                              pomeloControllerProvider.notifier,
                                            )
                                            .addAdBlockAllowlistDomain(domain);
                                        if (mounted) {
                                          PomeloToast.show(context, msg);
                                        }
                                      },
                                      child: Text(
                                        s.adBlockAllowBtn,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                DesktopGlassButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(s.otaCloseBtn),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final settings = ref.watch(settingsProvider);
    final runtime = ref.watch(pomeloControllerProvider);
    final availableUpdate = ref.watch(availableWindowsUpdateProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);
    final proxyEnvCmd =
        'set HTTP_PROXY=http://127.0.0.1:${settings.mixedPort} && set HTTPS_PROXY=http://127.0.0.1:${settings.mixedPort}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 10, 26, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeader(p, s.desktopSecNetworkRouting),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _toggleRow(
                      p,
                      title: s.systemProxyTitle,
                      subtitle: s.systemProxySubtitle,
                      value: settings.systemProxyEnabled,
                      onChanged: (v) async {
                        await settingsNotifier.setSystemProxyEnabled(v);
                        await controller.setSystemProxyLive(v);
                        if (context.mounted) {
                          PomeloToast.show(context, s.systemProxyToggled(v));
                        }
                      },
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      s.tunTitle,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: widget.isElevated
                                            ? p.accentMintBg
                                            : p.bgCardSoft,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        widget.isElevated
                                            ? s.desktopElevatedReady
                                            : s.desktopNeedsAdmin,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: widget.isElevated
                                              ? p.accentMintDark
                                              : p.textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  s.tunWindowsAdminSubtitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!widget.isElevated) ...[
                            DesktopGlassButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              onPressed: () => _promptAdminElevation(s),
                              child: Text(
                                s.relaunchAsAdminBtn,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          DesktopSwitch(
                            value: settings.tunEnabled,
                            onChanged: (v) async {
                              if (v && !widget.isElevated) {
                                await _promptAdminElevation(s);
                                return;
                              }
                              await settingsNotifier.setTunEnabled(v);
                              await _reconnectIfActive(s.tunToggled(v));
                            },
                          ),
                        ],
                      ),
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.bypassLanTitle,
                      subtitle: s.bypassLanSubtitle,
                      value: settings.bypassLan,
                      onChanged: (v) async {
                        await settingsNotifier.setBypassLan(v);
                        await _reconnectIfActive(s.bypassLanToggled(v));
                      },
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          s.adBlockTitle,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                        if (runtime.isAdBlockBusy) ...[
                                          const SizedBox(width: 8),
                                          SizedBox(
                                            width: 13,
                                            height: 13,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 1.8,
                                              color: p.accentPrimary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      settings.adBlock.enabled
                                          ? s.adBlockSubtitleOn(
                                              s.adBlockPresetLabel(
                                                settings.adBlock.preset,
                                              ),
                                              settings.adBlock.allowlist.length,
                                            )
                                          : s.adBlockSubtitleOff,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              DesktopSwitch(
                                value: settings.adBlock.enabled,
                                onChanged: runtime.isAdBlockBusy
                                    ? null
                                    : (v) async {
                                        final msg = await controller
                                            .toggleAdBlock(v);
                                        if (context.mounted) {
                                          PomeloToast.show(context, msg);
                                        }
                                      },
                              ),
                            ],
                          ),
                          if (settings.adBlock.enabled) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                SizedBox(
                                  width: 196,
                                  child: DesktopSegmentedControl<AdBlockPreset>(
                                    items: [
                                      (
                                        value: AdBlockPreset.balanced,
                                        label: s.adBlockPresetBalanced,
                                      ),
                                      (
                                        value: AdBlockPreset.strict,
                                        label: s.adBlockPresetStrict,
                                      ),
                                    ],
                                    selected: settings.adBlock.preset,
                                    onSelected: (preset) async {
                                      final msg = await controller
                                          .changeAdBlockPreset(preset);
                                      if (context.mounted) {
                                        PomeloToast.show(context, msg);
                                      }
                                    },
                                  ),
                                ),
                                const Spacer(),
                                DesktopGlassButton(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  onPressed: () => _openAllowlistDialog(s),
                                  child: Text(
                                    '${s.adBlockAllowlistTitle} (${settings.adBlock.allowlist.length})',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.mixedPortLabel,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'HTTP / HTTPS / SOCKS5 · 127.0.0.1:${settings.mixedPort}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 88,
                            height: 34,
                            child: TextField(
                              controller: _portCtrl,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 13,
                                color: p.textPrimary,
                              ),
                              decoration: _inlineFieldDecoration(p, '7890'),
                              onSubmitted: (_) => _commitPort(s),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DesktopGlassButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            onPressed: () => _commitPort(s),
                            child: Text(s.desktopSave),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _sectionHeader(p, s.desktopSecCoreEngine),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.dnsModeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 210,
                            child: DesktopSegmentedControl<DnsEnhancedMode>(
                              items: const [
                                (
                                  value: DnsEnhancedMode.fakeIp,
                                  label: 'Fake-IP',
                                ),
                                (
                                  value: DnsEnhancedMode.redirHost,
                                  label: 'Redir-Host',
                                ),
                              ],
                              selected: settings.dnsEnhancedMode,
                              onSelected: (mode) async {
                                await settingsNotifier.setDnsEnhancedMode(mode);
                                await _reconnectIfActive(s.overridesSaved);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.snifferTitle,
                      subtitle: s.snifferSubtitle,
                      value: settings.snifferEnabled,
                      onChanged: (v) async {
                        await settingsNotifier.setSnifferEnabled(v);
                        await _reconnectIfActive(s.overridesSaved);
                      },
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.unifiedDelayTitle,
                      subtitle: s.unifiedDelaySubtitle,
                      value: settings.unifiedDelay,
                      onChanged: (v) async {
                        await settingsNotifier.setUnifiedDelay(v);
                        await _reconnectIfActive(s.overridesSaved);
                      },
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.closeOldConnTitle,
                      subtitle: null,
                      value: settings.closeConnectionsOnSwitch,
                      onChanged: (v) =>
                          settingsNotifier.setCloseConnectionsOnSwitch(v),
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.ipv6Title,
                      subtitle: s.ipv6Subtitle,
                      value: settings.ipv6Enabled,
                      onChanged: (v) async {
                        await settingsNotifier.setIpv6Enabled(v);
                        await _reconnectIfActive(s.overridesSaved);
                      },
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.geoAutoUpdateTitle,
                      subtitle: null,
                      value: settings.geoAutoUpdate,
                      onChanged: (v) => settingsNotifier.setGeoAutoUpdate(v),
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.delayUrlTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: 260,
                                minHeight: 34,
                                maxHeight: 34,
                              ),
                              child: TextField(
                                controller: _delayUrlCtrl,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.textPrimary,
                                ),
                                decoration: _inlineFieldDecoration(
                                  p,
                                  'http://www.gstatic.com/generate_204',
                                ),
                                onSubmitted: (_) => _commitDelayUrl(s),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DesktopGlassButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            onPressed: () => _commitDelayUrl(s),
                            child: Text(s.desktopSave),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _sectionHeader(p, s.desktopSecAppearance),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Text(
                            s.themeRowTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          _dropdownBox<ThemePreference>(
                            p,
                            value: settings.theme,
                            items: [
                              DropdownMenuItem(
                                value: ThemePreference.system,
                                child: Text(s.desktopThemeSystem),
                              ),
                              DropdownMenuItem(
                                value: ThemePreference.light,
                                child: Text(s.desktopThemeLight),
                              ),
                              DropdownMenuItem(
                                value: ThemePreference.dark,
                                child: Text(s.desktopThemeDark),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) settingsNotifier.setTheme(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Text(
                            s.languageTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          _dropdownBox<AppLocalePreference>(
                            p,
                            value: settings.locale,
                            items: [
                              DropdownMenuItem(
                                value: AppLocalePreference.system,
                                child: Text(s.themeSystem),
                              ),
                              const DropdownMenuItem(
                                value: AppLocalePreference.zh,
                                child: Text('简体中文'),
                              ),
                              const DropdownMenuItem(
                                value: AppLocalePreference.en,
                                child: Text('English'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) settingsNotifier.setLocale(v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _sectionHeader(p, s.desktopSecWindowsIntegration),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _toggleRow(
                      p,
                      title: s.launchAtStartupTitle,
                      subtitle: s.launchAtStartupSubtitle,
                      value: settings.launchAtStartup,
                      onChanged: (v) async {
                        final ok = await ref
                            .read(desktopBridgeProvider)
                            .setLaunchAtStartup(v);
                        if (ok) {
                          await settingsNotifier.setLaunchAtStartup(v);
                        }
                        if (context.mounted) {
                          PomeloToast.show(
                            context,
                            s.launchAtStartupToggled(v),
                          );
                        }
                      },
                    ),
                    _divider(p),
                    _toggleRow(
                      p,
                      title: s.minimizeToTrayTitle,
                      subtitle: s.minimizeToTraySubtitle,
                      value: settings.minimizeToTray,
                      onChanged: (v) async {
                        await settingsNotifier.setMinimizeToTray(v);
                        await ref
                            .read(desktopBridgeProvider)
                            .setMinimizeToTray(v);
                        if (context.mounted) {
                          PomeloToast.show(context, s.minimizeToTrayToggled(v));
                        }
                      },
                    ),
                    _divider(p),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.desktopCopyProxyEnv,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  proxyEnvCmd,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontFamily: 'Consolas',
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          DesktopGlassButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: proxyEnvCmd),
                              );
                              PomeloToast.show(context, s.desktopCopiedProxyEnv);
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.copy_rounded, size: 14),
                                const SizedBox(width: 5),
                                Text(s.copyBtn),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _sectionHeader(p, s.desktopSecAboutUpdates),
              DesktopSurfaceCard(
                cornerRadius: 18,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pomelo for Windows',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'v$_appVersionName · Core ${runtime.coreVersion}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontFamily: 'Consolas',
                                  color: p.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DesktopGlassButton(
                          prominent: availableUpdate != null,
                          onPressed: _checkingUpdate
                              ? null
                              : () => _checkUpdates(s),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_checkingUpdate)
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: availableUpdate != null
                                        ? Colors.white
                                        : p.accentPrimary,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.arrow_circle_down_rounded,
                                  size: 15,
                                ),
                              const SizedBox(width: 6),
                              Text(s.checkUpdateTitle),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1, color: p.borderSubtle),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              _linkText(
                                p,
                                'GitHub (ivan0525/Pomelo)',
                                () => ref
                                    .read(vpnBridgeProvider)
                                    .openExternalUrl(
                                      'https://github.com/ivan0525/Pomelo',
                                    ),
                              ),
                              Text('·', style: TextStyle(color: p.textMuted)),
                              _linkText(
                                p,
                                s.privacyPolicyTitle,
                                () => ref
                                    .read(vpnBridgeProvider)
                                    .openExternalUrl(
                                      'https://ivan0525.github.io/Pomelo/privacy.html',
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'GPL-3.0',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(DesktopPalette p, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: p.textSecondary,
        ),
      ),
    );
  }

  Widget _divider(DesktopPalette p) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Divider(height: 1, color: p.borderSubtle),
    );
  }

  Widget _toggleRow(
    DesktopPalette p, {
    required String title,
    required String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          DesktopSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _dropdownBox<T>(
    DesktopPalette p, {
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.bgCardSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.borderSubtle, width: 0.85),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          dropdownColor: p.isDark ? const Color(0xFF24262C) : Colors.white,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: p.textPrimary,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _linkText(DesktopPalette p, String text, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: p.accentPrimary,
          ),
        ),
      ),
    );
  }

  InputDecoration _inlineFieldDecoration(DesktopPalette p, String hint) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: TextStyle(fontSize: 12.5, color: p.textMuted),
      filled: true,
      fillColor: p.bgCardSoft,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.accentPrimary, width: 1.3),
      ),
    );
  }
}

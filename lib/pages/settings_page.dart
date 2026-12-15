import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/settings_models.dart';
import '../core/models/telemetry_models.dart';
import '../core/models/vpn_models.dart';
import '../core/services/app_update_service.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/pomelo_widgets.dart';
import '../widgets/windows_ota_dialog.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with WidgetsBindingObserver {
  bool? _batteryWhitelisted;
  bool _updatingGeo = false;
  String _appVersionName = '1.0.5';
  String _appVersionLabel = 'v1.0.5';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBatteryStatus();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await ref.read(vpnBridgeProvider).getAppVersion();
      if (info != null && mounted) {
        setState(() {
          _appVersionName = info.versionName;
          _appVersionLabel = 'v${info.versionName}';
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkBatteryStatus();
    }
  }

  Future<void> _checkBatteryStatus() async {
    if (!Platform.isAndroid) return;
    try {
      final ignored = await ref
          .read(vpnBridgeProvider)
          .isIgnoringBatteryOptimizations();
      if (mounted) setState(() => _batteryWhitelisted = ignored);
    } catch (_) {}
  }

  Future<void> _reconnectIfActive(BuildContext context, String label) async {
    final runtime = ref.read(pomeloControllerProvider);
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);
    if (!runtime.isConnected) {
      if (context.mounted) PomeloToast.show(context, label);
      return;
    }
    if (context.mounted) {
      PomeloToast.show(context, s.reconnectingWithLabel(label));
    }
    final msg = await ref.read(pomeloControllerProvider.notifier).reconnect();
    if (context.mounted) PomeloToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final settings = ref.watch(settingsProvider);
    final isAdBlockBusy = ref.watch(
      pomeloControllerProvider.select((r) => r.isAdBlockBusy),
    );
    final s = AppStrings.of(context, settings.locale);
    final settingsNotifier = ref.read(settingsProvider.notifier);

    final themeLabel = switch (settings.theme) {
      ThemePreference.light => s.themeLight,
      ThemePreference.dark => s.themeDark,
      ThemePreference.system => s.themeSystem,
    };

    final localeLabel = switch (settings.locale) {
      AppLocalePreference.system => s.localeSystemLabel,
      AppLocalePreference.zh => '简体中文 ▾',
      AppLocalePreference.en => 'English ▾',
    };

    return ListView(
      padding: EdgeInsets.fromLTRB(18, 8, 18, Platform.isWindows ? 28 : 112),
      children: [
        SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              s.settingsTitle,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: c.textPrimary,
              ),
            ),
          ),
        ),

        const SizedBox(height: 10),
        _SettingsCardGroup(
          children: [
            if (Platform.isWindows)
              _SettingsRow(
                title: s.systemProxyTitle,
                subtitle: s.systemProxySubtitle,
                trailing: PomeloSwitch(
                  value: settings.systemProxyEnabled,
                  onChanged: (v) async {
                    await settingsNotifier.setSystemProxyEnabled(v);
                    await ref
                        .read(pomeloControllerProvider.notifier)
                        .setSystemProxyLive(v);
                    if (context.mounted) {
                      PomeloToast.show(context, s.systemProxyToggled(v));
                    }
                  },
                ),
              ),
            _SettingsRow(
              title: s.tunTitle,
              subtitle: Platform.isWindows ? s.tunWindowsAdminSubtitle : null,
              trailing: PomeloSwitch(
                value: settings.tunEnabled,
                onChanged: (v) async {
                  if (v && Platform.isWindows) {
                    final elevated = await ref
                        .read(desktopBridgeProvider)
                        .isElevated();
                    if (!elevated) {
                      if (context.mounted) {
                        await _promptAdminElevationForTun(context, s);
                      }
                      return;
                    }
                  }
                  await settingsNotifier.setTunEnabled(v);
                  if (context.mounted) {
                    await _reconnectIfActive(context, s.tunToggled(v));
                  }
                },
              ),
            ),
            if (Platform.isAndroid)
              _SettingsRow(
                title: s.perAppTitle,
                trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                onTap: () => _openPerAppSheet(context),
              ),
            _SettingsRow(
              title: s.bypassLanTitle,
              trailing: PomeloSwitch(
                value: settings.bypassLan,
                onChanged: (v) async {
                  await settingsNotifier.setBypassLan(v);
                  if (context.mounted) {
                    await _reconnectIfActive(context, s.bypassLanToggled(v));
                  }
                },
              ),
            ),
            if (Platform.isWindows) ...[
              _SettingsRow(
                title: s.launchAtStartupTitle,
                subtitle: s.launchAtStartupSubtitle,
                trailing: PomeloSwitch(
                  value: settings.launchAtStartup,
                  onChanged: (v) async {
                    final ok = await ref
                        .read(desktopBridgeProvider)
                        .setLaunchAtStartup(v);
                    if (ok) {
                      await settingsNotifier.setLaunchAtStartup(v);
                    }
                    if (context.mounted) {
                      PomeloToast.show(context, s.launchAtStartupToggled(v));
                    }
                  },
                ),
              ),
              _SettingsRow(
                title: s.minimizeToTrayTitle,
                subtitle: s.minimizeToTraySubtitle,
                trailing: PomeloSwitch(
                  value: settings.minimizeToTray,
                  onChanged: (v) async {
                    await settingsNotifier.setMinimizeToTray(v);
                    await ref.read(desktopBridgeProvider).setMinimizeToTray(v);
                    if (context.mounted) {
                      PomeloToast.show(context, s.minimizeToTrayToggled(v));
                    }
                  },
                ),
              ),
            ],
            if (Platform.isAndroid)
              _SettingsRow(
                title: s.batteryTitle,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _batteryWhitelisted == true
                        ? c.accentMintBg
                        : c.accentYellowBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _batteryWhitelisted == true
                        ? s.batteryWhitelistedBadge
                        : s.batteryEnableBadge,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _batteryWhitelisted == true
                          ? c.accentMintDark
                          : c.accentYellowText,
                    ),
                  ),
                ),
                onTap: () async {
                  if (_batteryWhitelisted == true) {
                    PomeloToast.show(context, s.batteryAlreadyWhitelisted);
                    return;
                  }
                  await ref
                      .read(vpnBridgeProvider)
                      .requestIgnoreBatteryOptimizations();
                  await _checkBatteryStatus();
                },
              ),
          ],
        ),

        const SizedBox(height: 14),
        _SettingsCardGroup(
          children: [
            _SettingsRow(
              title: s.connLogsTitle,
              trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              onTap: () => _openConnectionsAndLogsSheet(context),
            ),
            _SettingsRow(
              title: s.rulesProvidersTitle,
              trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              onTap: () => _openRulesAndProvidersSheet(context),
            ),
            _SettingsRow(
              title: s.adBlockTitle,
              subtitle: settings.adBlock.enabled
                  ? s.adBlockSubtitleOn(
                      s.adBlockPresetLabel(settings.adBlock.preset),
                      settings.adBlock.allowlist.length,
                    )
                  : s.adBlockSubtitleOff,
              trailing: isAdBlockBusy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accentYellow,
                      ),
                    )
                  : PomeloSwitch(
                      value: settings.adBlock.enabled,
                      onChanged: (v) async {
                        final msg = await ref
                            .read(pomeloControllerProvider.notifier)
                            .toggleAdBlock(v);
                        if (context.mounted) PomeloToast.show(context, msg);
                      },
                    ),
            ),
            if (settings.adBlock.enabled) ...[
              _SettingsRow(
                title: s.adBlockPresetTitle,
                trailing: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: c.bgCardSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.borderSubtle),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final preset in AdBlockPreset.values)
                        GestureDetector(
                          onTap: isAdBlockBusy
                              ? null
                              : () async {
                                  final msg = await ref
                                      .read(pomeloControllerProvider.notifier)
                                      .changeAdBlockPreset(preset);
                                  if (context.mounted) {
                                    PomeloToast.show(context, msg);
                                  }
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: settings.adBlock.preset == preset
                                  ? c.bgCard
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(7.5),
                            ),
                            child: Text(
                              s.adBlockPresetLabel(preset),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: settings.adBlock.preset == preset
                                    ? c.textPrimary
                                    : c.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              _SettingsRow(
                title: s.adBlockAllowlistTitle,
                subtitle: s.adBlockAllowlistSubtitle(
                  settings.adBlock.allowlist.length,
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                onTap: () => _openAdBlockAllowlistSheet(context),
              ),
            ],
            _SettingsRow(
              title: s.advancedOverrides,
              trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              onTap: () => _openAdvancedOverridesSheet(context),
            ),
            _SettingsRow(
              title: s.closeOldConnTitle,
              trailing: PomeloSwitch(
                value: settings.closeConnectionsOnSwitch,
                onChanged: (v) async {
                  await settingsNotifier.setCloseConnectionsOnSwitch(v);
                  if (context.mounted) {
                    PomeloToast.show(context, s.closeOldConnToggled(v));
                  }
                },
              ),
            ),
            _SettingsRow(
              title: s.geoAutoUpdateTitle,
              trailing: PomeloSwitch(
                value: settings.geoAutoUpdate,
                onChanged: (v) async {
                  await settingsNotifier.setGeoAutoUpdate(v);
                  if (context.mounted) {
                    PomeloToast.show(context, s.geoAutoUpdateToggled(v));
                  }
                },
              ),
            ),
            _SettingsRow(
              title: s.updateGeoNowTitle,
              trailing: _updatingGeo
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accentYellow,
                      ),
                    )
                  : Icon(Icons.sync_rounded, size: 18, color: c.textMuted),
              onTap: _updatingGeo
                  ? null
                  : () async {
                      setState(() => _updatingGeo = true);
                      final msg = await ref
                          .read(pomeloControllerProvider.notifier)
                          .updateGeoDatabases();
                      if (mounted) setState(() => _updatingGeo = false);
                      if (context.mounted) PomeloToast.show(context, msg);
                    },
            ),
          ],
        ),

        const SizedBox(height: 14),
        _SettingsCardGroup(
          children: [
            _SettingsRow(
              title: s.themeRowTitle,
              trailing: PomeloPillButton(
                label: themeLabel,
                onTap: () => _openThemePickerSheet(context, settings.theme, s),
              ),
              onTap: () => _openThemePickerSheet(context, settings.theme, s),
            ),
            _SettingsRow(
              title: s.languageTitle,
              trailing: PomeloPillButton(
                label: localeLabel,
                onTap: () =>
                    _openLanguagePickerSheet(context, settings.locale, s),
              ),
              onTap: () =>
                  _openLanguagePickerSheet(context, settings.locale, s),
            ),
            _SettingsRow(
              title: s.delayUrlTitle,
              trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              onTap: () =>
                  _openDelayUrlSheet(context, settings.delayTestUrl, s),
            ),
            _SettingsRow(
              title: s.aboutTitle,
              trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              onTap: () => _openAboutSheet(context),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _promptAdminElevationForTun(
    BuildContext context,
    AppStrings s,
  ) async {
    final c = context.pomelo;
    final relaunch = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          s.tunAdminRequiredTitle,
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
          ),
        ),
        content: Text(
          s.tunAdminRequiredBody,
          style: TextStyle(fontSize: 13.5, color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancelBtn, style: TextStyle(color: c.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              s.relaunchAsAdminBtn,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: c.accentYellowText,
              ),
            ),
          ),
        ],
      ),
    );
    if (relaunch != true) return;
    final bridge = ref.read(desktopBridgeProvider);
    final launched = await bridge.relaunchAsAdmin();
    if (launched) {
      await ref.read(pomeloControllerProvider.notifier).shutdownForExit();
      await bridge.quitApp();
    } else if (context.mounted) {
      PomeloToast.show(context, s.relaunchAsAdminFailed);
    }
  }

  void _openAboutSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AboutSheet(
        appVersionName: _appVersionName,
        appVersionLabel: _appVersionLabel,
      ),
    );
  }

  void _openThemePickerSheet(
    BuildContext context,
    ThemePreference current,
    AppStrings s,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.pomelo;
        final options = <(ThemePreference, String, String, IconData)>[
          (
            ThemePreference.light,
            s.themeLightName,
            s.themeLightDesc,
            Icons.light_mode_rounded,
          ),
          (
            ThemePreference.dark,
            s.themeDarkName,
            s.themeDarkDesc,
            Icons.dark_mode_rounded,
          ),
          (
            ThemePreference.system,
            s.themeSystemName,
            s.themeSystemDesc,
            Icons.brightness_auto_rounded,
          ),
        ];

        return Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          decoration: BoxDecoration(
            color: c.bgSheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: c.borderSubtle)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: c.borderSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.themeRowTitle,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  _CloseCircle(onTap: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 14),
              for (final opt in options) ...[
                PomeloCard(
                  onTap: () async {
                    await ref.read(settingsProvider.notifier).setTheme(opt.$1);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      PomeloToast.show(context, s.themeSwitched(opt.$2));
                    }
                  },
                  borderRadius: 16,
                  borderWidth: 1.4,
                  borderColor: current == opt.$1
                      ? c.accentYellow
                      : c.borderSubtle,
                  backgroundColor: current == opt.$1
                      ? c.accentYellowBg
                      : c.bgCard,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        opt.$4,
                        size: 20,
                        color: current == opt.$1
                            ? c.accentYellowText
                            : c.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              opt.$2,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            Text(
                              opt.$3,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (current == opt.$1)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: c.accentYellow,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  void _openDelayUrlSheet(
    BuildContext context,
    String currentUrl,
    AppStrings s,
  ) {
    final ctrl = TextEditingController(text: currentUrl);
    const presets = <(String, String)>[
      ('Google 204', 'http://www.gstatic.com/generate_204'),
      ('Cloudflare', 'http://cp.cloudflare.com/generate_204'),
      ('Apple', 'http://captive.apple.com/hotspot-detect.html'),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final c = sheetCtx.pomelo;
        final bottomInset = MediaQuery.of(sheetCtx).viewInsets.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + bottomInset),
          decoration: BoxDecoration(
            color: c.bgSheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: c.borderSubtle)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: c.borderSubtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.delayUrlTitle,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  _CloseCircle(onTap: () => Navigator.pop(sheetCtx)),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.url,
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'http://www.gstatic.com/generate_204',
                  hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                  filled: true,
                  fillColor: c.bgCard,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: c.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: c.accentYellow, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final preset in presets)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: PomeloPillButton(
                          label: preset.$1,
                          expanded: true,
                          backgroundColor: c.bgCardSoft,
                          foregroundColor: c.textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          onTap: () => ctrl.text = preset.$2,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accentYellow,
                    foregroundColor: const Color(0xFF2D2A24),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    final next = ctrl.text.trim();
                    if (next.startsWith('http://') ||
                        next.startsWith('https://')) {
                      await ref
                          .read(settingsProvider.notifier)
                          .setDelayTestUrl(next);
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      if (context.mounted) {
                        PomeloToast.show(context, s.delayUrlUpdated);
                      }
                    } else {
                      PomeloToast.show(context, s.delayUrlInvalid);
                    }
                  },
                  child: Text(
                    s.saveUrlBtn,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openConnectionsAndLogsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => const _ConnectionsAndLogsSheet(),
    );
  }

  void _openRulesAndProvidersSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => const _RulesAndProvidersSheet(),
    );
  }

  void _openAdBlockAllowlistSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => const _AdBlockAllowlistSheet(),
    );
  }

  void _openLanguagePickerSheet(
    BuildContext context,
    AppLocalePreference current,
    AppStrings s,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.pomelo;
        final options = <(AppLocalePreference, String, String)>[
          (
            AppLocalePreference.system,
            s.localeSystemTitle,
            s.localeSystemSubtitle,
          ),
          (AppLocalePreference.zh, '简体中文', 'Simplified Chinese'),
          (AppLocalePreference.en, 'English', 'English UI'),
        ];

        return Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          decoration: BoxDecoration(
            color: c.bgSheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: c.borderSubtle)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: c.borderSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.languageTitle,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  _CloseCircle(onTap: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 14),
              for (final opt in options) ...[
                PomeloCard(
                  onTap: () async {
                    await ref.read(settingsProvider.notifier).setLocale(opt.$1);
                    final nextStrings = AppStrings.current(opt.$1);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      PomeloToast.show(
                        context,
                        nextStrings.languageSwitched(opt.$2),
                      );
                    }
                  },
                  borderRadius: 16,
                  borderWidth: 1.4,
                  borderColor: current == opt.$1
                      ? c.accentYellow
                      : c.borderSubtle,
                  backgroundColor: current == opt.$1
                      ? c.accentYellowBg
                      : c.bgCard,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              opt.$2,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            Text(
                              opt.$3,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (current == opt.$1)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: c.accentYellow,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openAdvancedOverridesSheet(BuildContext context) async {
    final before = ref.read(settingsProvider);
    final portCtrl = TextEditingController(text: before.mixedPort.toString());

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final c = ctx.pomelo;
            final s = sheetRef.watch(settingsProvider);
            final l = AppStrings.of(ctx, s.locale);
            final notifier = sheetRef.read(settingsProvider.notifier);
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;

            return Container(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + bottomInset),
              decoration: BoxDecoration(
                color: c.bgSheet,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                border: Border(top: BorderSide(color: c.borderSubtle)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: c.borderSubtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l.advancedOverrides,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        _CloseCircle(onTap: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _SettingsCardGroup(
                      children: [
                        _SettingsRow(
                          title: l.snifferTitle,
                          subtitle: l.snifferSubtitle,
                          trailing: PomeloSwitch(
                            value: s.snifferEnabled,
                            onChanged: notifier.setSnifferEnabled,
                          ),
                        ),
                        _SettingsRow(
                          title: l.unifiedDelayTitle,
                          subtitle: l.unifiedDelaySubtitle,
                          trailing: PomeloSwitch(
                            value: s.unifiedDelay,
                            onChanged: notifier.setUnifiedDelay,
                          ),
                        ),
                        _SettingsRow(
                          title: l.ipv6Title,
                          subtitle: l.ipv6Subtitle,
                          trailing: PomeloSwitch(
                            value: s.ipv6Enabled,
                            onChanged: notifier.setIpv6Enabled,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 6),
                      child: Text(
                        l.dnsModeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: c.bgCardSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          for (final item in [
                            (DnsEnhancedMode.fakeIp, l.dnsFakeIpOption),
                            (DnsEnhancedMode.redirHost, l.dnsRedirHostOption),
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    notifier.setDnsEnhancedMode(item.$1),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: s.dnsEnhancedMode == item.$1
                                        ? c.bgCard
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    item.$2,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: s.dnsEnhancedMode == item.$1
                                          ? c.textPrimary
                                          : c.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 6),
                      child: Text(
                        l.mixedPortLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(fontSize: 13, color: c.textPrimary),
                      decoration: InputDecoration(
                        hintText: '7890',
                        filled: true,
                        fillColor: c.bgCard,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: c.borderSubtle),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: c.accentYellow,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.accentYellow,
                          foregroundColor: const Color(0xFF2D2A24),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          final port = int.tryParse(portCtrl.text.trim());
                          if (port == null || port < 1024 || port > 65535) {
                            PomeloToast.show(context, l.portRangeInvalid);
                            return;
                          }
                          await notifier.setMixedPort(port);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text(
                          l.saveOverridesBtn,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (!context.mounted) return;
    final after = ref.read(settingsProvider);
    final changed =
        after.ipv6Enabled != before.ipv6Enabled ||
        after.snifferEnabled != before.snifferEnabled ||
        after.unifiedDelay != before.unifiedDelay ||
        after.dnsEnhancedMode != before.dnsEnhancedMode ||
        after.mixedPort != before.mixedPort;
    if (changed) {
      final l = AppStrings.of(context, after.locale);
      await _reconnectIfActive(context, l.overridesSaved);
    }
  }

  Future<void> _openPerAppSheet(BuildContext context) async {
    final beforeSettings = ref.read(settingsProvider);
    final beforeMode = beforeSettings.perAppMode;
    final beforePkgs = Set<String>.from(beforeSettings.perAppPackages);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => const _PerAppSheet(),
    );

    if (!context.mounted) return;
    final after = ref.read(settingsProvider);
    final changed =
        after.perAppMode != beforeMode ||
        after.perAppPackages.length != beforePkgs.length ||
        !after.perAppPackages.containsAll(beforePkgs);
    if (changed && ref.read(pomeloControllerProvider).isConnected) {
      final l = AppStrings.of(context, after.locale);
      await _reconnectIfActive(context, l.perAppUpdated);
    }
  }
}

class _CloseCircle extends StatelessWidget {
  const _CloseCircle({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: c.bgCardSoft, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(Icons.close_rounded, size: 16, color: c.textSecondary),
      ),
    );
  }
}

class _SettingsCardGroup extends StatelessWidget {
  const _SettingsCardGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Container(
      decoration: BoxDecoration(
        color: c.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: c.shadowCard,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Divider(height: 1, thickness: 1, color: c.borderSubtle),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final sub = subtitle;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                      color: c.textPrimary,
                    ),
                  ),
                  if (sub != null && sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: c.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _ConnectionsAndLogsSheet extends ConsumerStatefulWidget {
  const _ConnectionsAndLogsSheet();

  @override
  ConsumerState<_ConnectionsAndLogsSheet> createState() =>
      _ConnectionsAndLogsSheetState();
}

class _ConnectionsAndLogsSheetState
    extends ConsumerState<_ConnectionsAndLogsSheet> {
  int _tabIndex = 0;
  String _connQuery = '';
  String _logLevelFilter = 'all';
  PomeloController? _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(pomeloControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller?.beginInspectingTelemetry();
      }
    });
  }

  @override
  void dispose() {
    _controller?.endInspectingTelemetry();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final connections = ref.watch(pomeloConnectionsProvider);
    final logs = ref.watch(pomeloLogsProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final adBlockAllowlist = settings.adBlock.allowlist;

    final filteredConnections = _connQuery.isEmpty
        ? connections
        : connections.where((conn) {
            final q = _connQuery.toLowerCase();
            final localizedChain = conn.chains.reversed
                .map(s.localizeGroupName)
                .join(' → ');
            return conn.metadata.displayTarget.toLowerCase().contains(q) ||
                conn.displayRule.toLowerCase().contains(q) ||
                conn.displayChain.toLowerCase().contains(q) ||
                localizedChain.toLowerCase().contains(q);
          }).toList();

    final filteredLogs = _logLevelFilter == 'all'
        ? logs
        : logs.where((l) => l.type.toLowerCase() == _logLevelFilter).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      decoration: BoxDecoration(
        color: c.bgSheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: c.borderSubtle)),
      ),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: c.borderSubtle,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _tabIndex == 0
                    ? s.activeConnectionsTab(filteredConnections.length)
                    : s.coreLogsTab(filteredLogs.length),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              Row(
                children: [
                  if (_tabIndex == 0 && connections.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PomeloPillButton(
                        label: s.closeAllBtn,
                        backgroundColor: c.accentCoralBg,
                        foregroundColor: c.accentCoral,
                        onTap: () async {
                          final msg = await controller.closeAllConnections();
                          if (context.mounted) PomeloToast.show(context, msg);
                        },
                      ),
                    ),
                  if (_tabIndex == 1 && logs.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PomeloPillButton(
                        label: s.clearLogsBtn,
                        backgroundColor: c.bgCardSoft,
                        foregroundColor: c.textSecondary,
                        onTap: () {
                          controller.clearLogs();
                          PomeloToast.show(context, s.logsCleared);
                        },
                      ),
                    ),
                  _CloseCircle(onTap: () => Navigator.pop(context)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.bgCardSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.borderSubtle),
            ),
            child: Row(
              children: [
                for (final pair in [
                  (0, s.activeConnectionsShort),
                  (1, s.liveLogsShort),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tabIndex = pair.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _tabIndex == pair.$1
                              ? c.bgCard
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pair.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _tabIndex == pair.$1
                                ? c.textPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_tabIndex == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                onChanged: (v) => setState(() => _connQuery = v.trim()),
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: s.filterConnHint,
                  hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                  filled: true,
                  fillColor: c.bgCard,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.accentYellow),
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  for (final item in [
                    ('all', s.allFilter),
                    ('info', 'INFO'),
                    ('warning', 'WARN'),
                    ('error', 'ERROR'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: PomeloPillButton(
                        label: item.$2,
                        backgroundColor: _logLevelFilter == item.$1
                            ? c.accentYellowBg
                            : c.bgCardSoft,
                        foregroundColor: _logLevelFilter == item.$1
                            ? c.accentYellowText
                            : c.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        onTap: () => setState(() => _logLevelFilter = item.$1),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _tabIndex == 0
                ? (filteredConnections.isEmpty
                      ? Center(
                          child: Text(
                            s.noMatchingConns,
                            style: TextStyle(fontSize: 13, color: c.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filteredConnections.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final conn = filteredConnections[i];
                            final isAdBlocked =
                                PomeloController.isAdBlockConnection(conn);
                            final blockHost = isAdBlocked
                                ? AdBlockConfig.normalizeDomain(
                                    conn.metadata.host,
                                  )
                                : null;
                            final canAllow =
                                blockHost != null &&
                                !adBlockAllowlist.contains(blockHost);
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: c.bgCard,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: c.borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          conn.metadata.displayTarget,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${conn.displayRule} · ${formatBytes(conn.totalBytes)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: c.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          conn.chains.isEmpty
                                              ? 'DIRECT'
                                              : conn.chains.reversed
                                                    .map(s.localizeGroupName)
                                                    .join(' → '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isAdBlocked
                                                ? c.accentCoral
                                                : c.accentMintDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canAllow) ...[
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: () async {
                                        final msg = await controller
                                            .addAdBlockAllowlistDomain(
                                              blockHost,
                                            );
                                        if (context.mounted) {
                                          PomeloToast.show(context, msg);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.accentMintBg,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          s.adBlockAllowBtn,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: c.accentMintDark,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () async {
                                      final msg = await controller
                                          .closeConnection(conn.id);
                                      if (context.mounted) {
                                        PomeloToast.show(context, msg);
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.accentCoralBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        s.disconnectBtn,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: c.accentCoral,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ))
                : (filteredLogs.isEmpty
                      ? Center(
                          child: Text(
                            s.noLogs,
                            style: TextStyle(fontSize: 13, color: c.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filteredLogs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, i) {
                            final entry = filteredLogs[i];
                            return Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: c.bgCard,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c.borderSubtle),
                              ),
                              child: Text(
                                '[${entry.type.toUpperCase()}] ${entry.payload}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                  color: c.textSecondary,
                                ),
                              ),
                            );
                          },
                        )),
          ),
        ],
      ),
    );
  }
}

class _PerAppSheet extends ConsumerStatefulWidget {
  const _PerAppSheet();

  @override
  ConsumerState<_PerAppSheet> createState() => _PerAppSheetState();
}

class _PerAppSheetState extends ConsumerState<_PerAppSheet> {
  List<InstalledApp> _apps = const [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    try {
      final list = await ref.read(vpnBridgeProvider).getInstalledApps();
      if (mounted) {
        setState(() {
          _apps = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _apps = const [];
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final notifier = ref.read(settingsProvider.notifier);

    final filtered = _query.isEmpty
        ? _apps
        : _apps
              .where(
                (a) =>
                    a.name.toLowerCase().contains(_query.toLowerCase()) ||
                    a.packageName.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      decoration: BoxDecoration(
        color: c.bgSheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: c.borderSubtle)),
      ),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: c.borderSubtle,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.perAppSheetTitle,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              _CloseCircle(onTap: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.bgCardSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.borderSubtle),
            ),
            child: Row(
              children: [
                for (final pair in [
                  (PerAppMode.bypass, s.perAppBlacklistTab),
                  (PerAppMode.proxyOnly, s.perAppWhitelistTab),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => notifier.setPerAppMode(pair.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: settings.perAppMode == pair.$1
                              ? c.bgCard
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pair.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: settings.perAppMode == pair.$1
                                ? c.textPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _query = v.trim()),
            style: TextStyle(fontSize: 13, color: c.textPrimary),
            decoration: InputDecoration(
              hintText: s.searchAppsHint,
              hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 18,
                color: c.textMuted,
              ),
              filled: true,
              fillColor: c.bgCard,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.accentYellow),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : Container(
                    decoration: BoxDecoration(
                      color: c.bgCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: c.borderSubtle),
                      itemBuilder: (context, i) {
                        final app = filtered[i];
                        final checked = settings.perAppPackages.contains(
                          app.packageName,
                        );
                        return ListTile(
                          dense: true,
                          title: Text(
                            app.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            app.packageName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textSecondary,
                            ),
                          ),
                          trailing: PomeloSwitch(
                            value: checked,
                            onChanged: (_) =>
                                notifier.togglePerAppPackage(app.packageName),
                          ),
                          onTap: () =>
                              notifier.togglePerAppPackage(app.packageName),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RulesAndProvidersSheet extends ConsumerStatefulWidget {
  const _RulesAndProvidersSheet();

  @override
  ConsumerState<_RulesAndProvidersSheet> createState() =>
      _RulesAndProvidersSheetState();
}

class _RulesAndProvidersSheetState
    extends ConsumerState<_RulesAndProvidersSheet> {
  int _tabIndex = 0;
  bool _loading = true;
  String _query = '';
  List<RuleProviderItem> _providers = const [];
  List<RoutingRuleItem> _rules = const [];
  final Set<String> _refreshingNames = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final controller = ref.read(pomeloControllerProvider.notifier);
    try {
      final results = await Future.wait([
        controller.fetchRuleProviders(),
        controller.fetchRules(),
      ]);
      if (mounted) {
        setState(() {
          _providers = results[0] as List<RuleProviderItem>;
          _rules = results[1] as List<RoutingRuleItem>;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final runtime = ref.watch(pomeloControllerProvider);
    final s = AppStrings.of(context, ref.watch(settingsProvider).locale);
    final controller = ref.read(pomeloControllerProvider.notifier);

    final filteredRules = _query.isEmpty
        ? _rules
        : _rules.where((r) {
            final q = _query.toLowerCase();
            return r.displayText.toLowerCase().contains(q) ||
                r.proxy.toLowerCase().contains(q);
          }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      decoration: BoxDecoration(
        color: c.bgSheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: c.borderSubtle)),
      ),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: c.borderSubtle,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _tabIndex == 0
                    ? s.ruleProvidersHeader(_providers.length)
                    : s.activeRulesHeader(filteredRules.length),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              Row(
                children: [
                  if (_tabIndex == 0 && _providers.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PomeloPillButton(
                        label: s.updateAllBtn,
                        onTap: () async {
                          PomeloToast.show(context, s.syncingAllProviders);
                          for (final item in _providers) {
                            await controller.refreshRuleProvider(item.name);
                          }
                          await _loadData();
                          if (context.mounted) {
                            PomeloToast.show(context, s.providersSynced);
                          }
                        },
                      ),
                    ),
                  _CloseCircle(onTap: () => Navigator.pop(context)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.bgCardSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.borderSubtle),
            ),
            child: Row(
              children: [
                for (final pair in [
                  (0, s.ruleProvidersTab),
                  (1, s.activeRulesTab),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tabIndex = pair.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: _tabIndex == pair.$1
                              ? c.bgCard
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pair.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _tabIndex == pair.$1
                                ? c.textPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_tabIndex == 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: s.searchRulesHint,
                  hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                  filled: true,
                  fillColor: c.bgCard,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.accentYellow),
                  ),
                ),
              ),
            ),
          Expanded(
            child: !runtime.isConnected
                ? Center(
                    child: Text(
                      s.connectToViewRules,
                      style: TextStyle(fontSize: 13, color: c.textMuted),
                    ),
                  )
                : _loading
                ? const Center(child: CircularProgressIndicator())
                : _tabIndex == 0
                ? (_providers.isEmpty
                      ? Center(
                          child: Text(
                            s.noRuleProviders,
                            style: TextStyle(fontSize: 13, color: c.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _providers.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final p = _providers[i];
                            final busy = _refreshingNames.contains(p.name);
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: c.bgCard,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: c.borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          s.ruleProviderMeta(
                                            p.behavior,
                                            p.ruleCount,
                                            p.vehicleType,
                                          ),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: c.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PomeloPillButton(
                                    label: busy ? s.updating : s.updateBtn,
                                    onTap: busy
                                        ? null
                                        : () async {
                                            setState(
                                              () =>
                                                  _refreshingNames.add(p.name),
                                            );
                                            final msg = await controller
                                                .refreshRuleProvider(p.name);
                                            await _loadData();
                                            if (mounted) {
                                              setState(
                                                () => _refreshingNames.remove(
                                                  p.name,
                                                ),
                                              );
                                            }
                                            if (context.mounted) {
                                              PomeloToast.show(context, msg);
                                            }
                                          },
                                  ),
                                ],
                              ),
                            );
                          },
                        ))
                : (filteredRules.isEmpty
                      ? Center(
                          child: Text(
                            s.noMatchingRules,
                            style: TextStyle(fontSize: 13, color: c.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filteredRules.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, i) {
                            final r = filteredRules[i];
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: c.bgCard,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c.borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r.displayText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontFamily: 'monospace',
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.accentYellowBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      r.proxy,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: c.accentYellowText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        )),
          ),
        ],
      ),
    );
  }
}

class _AboutSheet extends ConsumerStatefulWidget {
  const _AboutSheet({
    required this.appVersionName,
    required this.appVersionLabel,
  });

  final String appVersionName;
  final String appVersionLabel;

  @override
  ConsumerState<_AboutSheet> createState() => _AboutSheetState();
}

class _AboutSheetState extends ConsumerState<_AboutSheet> {
  bool _checkingUpdate = false;

  Future<void> _handleCheckUpdate(BuildContext context, AppStrings s) async {
    setState(() => _checkingUpdate = true);
    final bridge = ref.read(vpnBridgeProvider);
    if (!Platform.isWindows && AppUpdateService.isPlayChannel) {
      final res = await bridge.checkForAppUpdate();
      if (!mounted) return;
      setState(() => _checkingUpdate = false);
      if (!context.mounted) return;
      switch (res['status']) {
        case 'downloaded':
          await bridge.completeFlexibleUpdate();
        case 'available':
          PomeloToast.show(context, s.updateAvailableStarting);
          await bridge.startFlexibleUpdate();
        case 'up_to_date':
          PomeloToast.show(
            context,
            s.alreadyLatestVersion(widget.appVersionLabel),
          );
        default:
          PomeloToast.show(context, s.playUpdateUnavailable);
      }
      return;
    }

    final abi = await bridge.getDeviceAbi();
    final res = await ref
        .read(appUpdateServiceProvider)
        .checkGithubRelease(
          currentVersion: widget.appVersionName,
          preferredAbi: abi,
          targetPlatform: Platform.isWindows
              ? GithubReleaseTarget.windows
              : GithubReleaseTarget.android,
        );
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (!context.mounted) return;
    switch (res.status) {
      case GithubUpdateStatus.updateAvailable:
        if (Platform.isWindows) {
          ref.read(availableWindowsUpdateProvider.notifier).state = res;
          if (AppUpdateService.isWindowsInstallerUpdate(res)) {
            await showWindowsOtaUpdateDialog(
              context,
              ref,
              release: res,
              strings: s,
            );
            return;
          }
        }
        final targetUrl = res.downloadUrl ?? res.releaseUrl ?? '';
        if (targetUrl.isEmpty) {
          PomeloToast.show(context, s.checkUpdateFailed);
          return;
        }
        final notes = (res.releaseNotes ?? '').trim().isNotEmpty
            ? res.releaseNotes!.trim()
            : s.releaseNotesEmpty;
        await showGithubUpdateDialog(
          context,
          title: s.newVersionFoundTitle(res.latestVersion ?? ''),
          releaseNotes: notes,
          laterLabel: s.laterBtn,
          downloadLabel: s.downloadUpdateBtn,
          onDownload: () => bridge.openExternalUrl(targetUrl),
        );
      case GithubUpdateStatus.upToDate:
        PomeloToast.show(
          context,
          s.alreadyLatestVersion(widget.appVersionLabel),
        );
      case GithubUpdateStatus.noReleases:
        PomeloToast.show(context, s.noGithubReleaseYet);
      case GithubUpdateStatus.error:
        PomeloToast.show(context, s.checkUpdateFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final settings = ref.watch(settingsProvider);
    final runtime = ref.watch(pomeloControllerProvider);
    final s = AppStrings.of(context, settings.locale);
    final coreVersion = runtime.coreVersion;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        decoration: BoxDecoration(
          color: c.bgSheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: c.borderSubtle)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: c.borderSubtle,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.aboutTitle,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                _CloseCircle(onTap: () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 14),
            _SettingsCardGroup(
              children: [
                _AboutInfoRow(label: s.appNameLabel, value: 'Pomelo'),
                _AboutInfoRow(
                  label: s.appVersionLabel,
                  value: widget.appVersionLabel,
                ),
                _AboutInfoRow(label: s.coreVersionLabel, value: coreVersion),
                _AboutInfoRow(label: s.licenseLabel, value: 'GPL-3.0'),
              ],
            ),
            const SizedBox(height: 12),
            _SettingsCardGroup(
              children: [
                if (Platform.isAndroid || Platform.isWindows)
                  _SettingsRow(
                    title: s.checkUpdateTitle,
                    subtitle: s.checkUpdateChannelSubtitle(
                      Platform.isWindows
                          ? 'GitHub'
                          : AppUpdateService.channelDisplayName,
                    ),
                    trailing: _checkingUpdate
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: c.accentYellow,
                            ),
                          )
                        : Icon(
                            Icons.system_update_rounded,
                            size: 18,
                            color: c.textMuted,
                          ),
                    onTap: _checkingUpdate
                        ? null
                        : () => _handleCheckUpdate(context, s),
                  ),
                _SettingsRow(
                  title: s.openSourceLicensesTitle,
                  subtitle: s.openSourceLicensesSubtitle,
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: () {
                    showLicensePage(
                      context: context,
                      applicationName: 'Pomelo',
                      applicationVersion:
                          '${widget.appVersionLabel} ($coreVersion)',
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdBlockAllowlistSheet extends ConsumerStatefulWidget {
  const _AdBlockAllowlistSheet();

  @override
  ConsumerState<_AdBlockAllowlistSheet> createState() =>
      _AdBlockAllowlistSheetState();
}

class _AdBlockAllowlistSheetState
    extends ConsumerState<_AdBlockAllowlistSheet> {
  final TextEditingController _domainCtrl = TextEditingController();

  @override
  void dispose() {
    _domainCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDomain() async {
    final raw = _domainCtrl.text.trim();
    final normalized = AdBlockConfig.normalizeDomain(raw);
    final before = ref.read(settingsProvider).adBlock.allowlist;
    final msg = await ref
        .read(pomeloControllerProvider.notifier)
        .addAdBlockAllowlistDomain(raw);
    if (!mounted) return;
    if (normalized != null && !before.contains(normalized)) {
      _domainCtrl.clear();
    }
    PomeloToast.show(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final settings = ref.watch(settingsProvider);
    final recentBlocked = ref.watch(
      pomeloControllerProvider.select((r) => r.recentBlockedDomains),
    );
    final s = AppStrings.of(context, settings.locale);
    final allowlist = settings.adBlock.allowlist;
    final filteredRecent = recentBlocked
        .where((d) => !allowlist.contains(d))
        .toList();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + bottomInset),
      decoration: BoxDecoration(
        color: c.bgSheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: c.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: c.borderSubtle,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.adBlockAllowlistSheetTitle,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              _CloseCircle(onTap: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _domainCtrl,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submitDomain(),
                  style: TextStyle(fontSize: 13, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: s.adBlockDomainHint,
                    hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                    filled: true,
                    fillColor: c.bgCard,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.borderSubtle),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.accentYellow, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accentYellow,
                  foregroundColor: const Color(0xFF2D2A24),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _submitDomain,
                child: Text(
                  s.adBlockAddBtn,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: [
                Text(
                  '${s.adBlockAllowedSection} (${allowlist.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                if (allowlist.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: c.bgCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Text(
                      s.adBlockAllowlistEmpty,
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  )
                else
                  _SettingsCardGroup(
                    children: [
                      for (final domain in allowlist)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  domain,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () async {
                                  final msg = await ref
                                      .read(pomeloControllerProvider.notifier)
                                      .removeAdBlockAllowlistDomain(domain);
                                  if (context.mounted) {
                                    PomeloToast.show(context, msg);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: c.accentCoralBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: c.accentCoral,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                Text(
                  '${s.adBlockRecentBlockedSection} (${filteredRecent.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                if (filteredRecent.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: c.bgCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Text(
                      s.adBlockRecentBlockedEmpty,
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  )
                else
                  _SettingsCardGroup(
                    children: [
                      for (final domain in filteredRecent)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  domain,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () async {
                                  final msg = await ref
                                      .read(pomeloControllerProvider.notifier)
                                      .addAdBlockAllowlistDomain(domain);
                                  if (context.mounted) {
                                    PomeloToast.show(context, msg);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.accentMintBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    s.adBlockAllowBtn,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.accentMintDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

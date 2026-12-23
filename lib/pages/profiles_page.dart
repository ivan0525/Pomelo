import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/share_link_converter.dart';
import '../core/models/profile_models.dart';
import '../core/models/vpn_models.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/pomelo_widgets.dart';
import 'qr_scanner_page.dart';

class ProfilesPage extends ConsumerStatefulWidget {
  const ProfilesPage({super.key});

  @override
  ConsumerState<ProfilesPage> createState() => _ProfilesPageState();

  static void openImportSubscriptionSheet(
    BuildContext context,
    WidgetRef ref, {
    String? initialUrl,
    String? initialName,
  }) {
    final nameCtrl = TextEditingController(text: initialName ?? '');
    final urlCtrl = TextEditingController(text: initialUrl ?? '');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final c = sheetCtx.pomelo;
        final s = AppStrings.of(sheetCtx, ref.read(settingsProvider).locale);
        var submitting = false;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return PomeloSheet(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.importSheetTitle,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      PomeloCloseButton(onTap: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                    decoration: InputDecoration(hintText: s.profileNameHint),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.multiline,
                    minLines: 1,
                    maxLines: 4,
                    style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                    decoration: InputDecoration(hintText: s.profileUrlHint),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: PomeloPillButton(
                          label: s.pasteLinkBtn,
                          expanded: true,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onTap: () async {
                            final data = await Clipboard.getData('text/plain');
                            final raw = data?.text?.trim() ?? '';
                            final extracted = extractSubscriptionUrl(raw);
                            if (extracted != null) {
                              urlCtrl.text = extracted;
                              if (context.mounted) {
                                PomeloToast.show(context, s.pastedSubLink);
                              }
                            } else if (ShareLinkConverter.looksLikeShareLinks(
                              raw,
                            )) {
                              urlCtrl.text = raw;
                              if (context.mounted) {
                                PomeloToast.show(context, s.pastedShareLinks);
                              }
                            } else if (context.mounted) {
                              PomeloToast.show(
                                context,
                                s.noValidClipboardLink,
                              );
                            }
                          },
                        ),
                      ),
                      if (!Platform.isWindows) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: PomeloPillButton(
                            label: s.scanQrBtn,
                            expanded: true,
                            backgroundColor: c.bgCardSoft,
                            foregroundColor: c.textPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            onTap: () async {
                              final scanned = await Navigator.of(ctx)
                                  .push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => const QrScannerPage(),
                                    ),
                                  );
                              if (scanned != null && scanned.isNotEmpty) {
                                urlCtrl.text = scanned;
                                if (context.mounted) {
                                  PomeloToast.show(context, s.qrRecognized);
                                }
                              }
                            },
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Expanded(
                        child: PomeloPillButton(
                          label: s.localFileBtn,
                          expanded: true,
                          backgroundColor: c.bgCardSoft,
                          foregroundColor: c.textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onTap: () async {
                            try {
                              final picked = await ref
                                  .read(vpnBridgeProvider)
                                  .pickLocalYamlFile();
                              if (picked == null) return;
                              final created = await ref
                                  .read(profilesProvider.notifier)
                                  .importLocalYaml(
                                    name: nameCtrl.text.trim().isNotEmpty
                                        ? nameCtrl.text.trim()
                                        : picked.name,
                                    rawYaml: picked.content,
                                  );
                              await ref
                                  .read(pomeloControllerProvider.notifier)
                                  .reloadActiveProfile();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                PomeloToast.show(
                                  context,
                                  s.importedLocal(created.name),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                PomeloToast.show(context, '$e');
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PomeloPrimaryButton(
                    label: submitting
                        ? s.downloadingValidating
                        : s.confirmDownloadApply,
                    onTap: submitting
                        ? null
                        : () async {
                            if (urlCtrl.text.trim().isEmpty) {
                              PomeloToast.show(context, s.enterSubLinkFirst);
                              return;
                            }
                            setSheetState(() => submitting = true);
                            final rawInput = urlCtrl.text.trim();
                            try {
                              final Profile created;
                              if (ShareLinkConverter.looksLikeShareLinks(
                                rawInput,
                              )) {
                                created = await ref
                                    .read(profilesProvider.notifier)
                                    .importLocalYaml(
                                      name: nameCtrl.text.trim().isNotEmpty
                                          ? nameCtrl.text.trim()
                                          : s.shareNodeImportName,
                                      rawYaml: rawInput,
                                    );
                              } else {
                                created = await ref
                                    .read(profilesProvider.notifier)
                                    .importUrl(
                                      url: rawInput,
                                      name: nameCtrl.text.trim(),
                                    );
                              }
                              await ref
                                  .read(pomeloControllerProvider.notifier)
                                  .reloadActiveProfile();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                PomeloToast.show(
                                  context,
                                  s.importedAndEnabled(created.name),
                                );
                              }
                            } catch (e) {
                              setSheetState(() => submitting = false);
                              if (context.mounted) {
                                PomeloToast.show(context, '$e');
                              }
                            }
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ProfilesPageState extends ConsumerState<ProfilesPage> {
  final Set<String> _refreshingIds = {};

  Future<void> _refreshProfile(
    BuildContext context,
    Profile profile,
    bool isActive,
    AppStrings s,
  ) async {
    if (_refreshingIds.contains(profile.id)) return;
    setState(() => _refreshingIds.add(profile.id));
    try {
      await ref.read(profilesProvider.notifier).refreshProfile(profile.id);
      if (isActive) {
        await ref.read(pomeloControllerProvider.notifier).reloadActiveProfile();
      }
      if (context.mounted) {
        PomeloToast.show(context, s.subUpdated);
      }
    } catch (e) {
      if (context.mounted) PomeloToast.show(context, '$e');
    } finally {
      if (mounted) {
        setState(() => _refreshingIds.remove(profile.id));
      }
    }
  }

  Future<void> _deleteProfile(
    BuildContext context,
    Profile profile,
    bool isActive,
    AppStrings s,
  ) async {
    final notifier = ref.read(profilesProvider.notifier);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final vpnStatus = ref.read(pomeloControllerProvider).vpnStatus;
    final wasRunning =
        vpnStatus == VpnStatus.connected || vpnStatus == VpnStatus.connecting;

    await notifier.deleteProfile(profile.id);
    if (isActive && wasRunning) {
      if (ref.read(profilesProvider).activeProfile != null) {
        await controller.reloadActiveProfile();
      } else {
        await controller.disconnect();
      }
    }
    if (context.mounted) {
      PomeloToast.show(context, s.deletedProfile(profile.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final notifier = ref.read(profilesProvider.notifier);
    final controller = ref.read(pomeloControllerProvider.notifier);

    final activeProfile = profilesState.activeProfile;
    final otherProfiles = activeProfile == null
        ? const <Profile>[]
        : profilesState.profiles
              .where((p) => p.id != activeProfile.id)
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.profilesTitle,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (!Platform.isWindows)
                PomeloIconButton(
                  icon: Icons.qr_code_scanner_rounded,
                  floating: true,
                  size: 36,
                  iconSize: 18,
                  onTap: () async {
                    final scanned = await Navigator.of(context).push<String>(
                      MaterialPageRoute(builder: (_) => const QrScannerPage()),
                    );
                    if (scanned != null && scanned.isNotEmpty && context.mounted) {
                      ProfilesPage.openImportSubscriptionSheet(
                        context,
                        ref,
                        initialUrl: scanned,
                      );
                    }
                  },
                ),
            ],
          ),
        ),
        if (activeProfile == null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PomeloLeadingIcon(
                      icon: Icons.description_outlined,
                      size: 64,
                      iconSize: 30,
                      color: c.accentPrimary,
                      backgroundColor: c.accentPrimaryBg,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.noProfilesEmptyTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.noProfilesEmptySubtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                    const SizedBox(height: 18),
                    PomeloPrimaryButton(
                      icon: Icons.add_rounded,
                      label: s.importProfileAction,
                      onTap: () => ProfilesPage.openImportSubscriptionSheet(
                        context,
                        ref,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                _ActiveProfileHeroCard(
                  profile: activeProfile,
                  isRefreshing: _refreshingIds.contains(activeProfile.id),
                  strings: s,
                  onRefresh: () =>
                      _refreshProfile(context, activeProfile, true, s),
                  onEdit: () =>
                      _openEditProfileSheet(context, activeProfile, true),
                  onViewYaml: () =>
                      _openYamlViewerSheet(context, activeProfile),
                  onDelete: () =>
                      _deleteProfile(context, activeProfile, true, s),
                ),
                if (otherProfiles.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Text(
                      s.otherProfilesSection,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                  for (var i = 0; i < otherProfiles.length; i++) ...[
                    () {
                      final profile = otherProfiles[i];
                      return _CompactProfileCard(
                        profile: profile,
                        isRefreshing: _refreshingIds.contains(profile.id),
                        strings: s,
                        onSelect: () async {
                          await notifier.activate(profile.id);
                          final msg = await controller.reloadActiveProfile();
                          if (context.mounted) PomeloToast.show(context, msg);
                        },
                        onRefresh: () =>
                            _refreshProfile(context, profile, false, s),
                        onEdit: () =>
                            _openEditProfileSheet(context, profile, false),
                        onViewYaml: () =>
                            _openYamlViewerSheet(context, profile),
                        onDelete: () =>
                            _deleteProfile(context, profile, false, s),
                      );
                    }(),
                    if (i < otherProfiles.length - 1)
                      const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: PomeloPrimaryButton(
              icon: Icons.add_rounded,
              label: s.importProfileAction,
              onTap: () =>
                  ProfilesPage.openImportSubscriptionSheet(context, ref),
            ),
          ),
        ],
      ],
    );
  }

  void _openEditProfileSheet(
    BuildContext context,
    Profile profile,
    bool isActive,
  ) {
    final nameCtrl = TextEditingController(text: profile.name);
    final urlCtrl = TextEditingController(text: profile.url ?? '');
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final c = sheetCtx.pomelo;
        var saving = false;
        int? selectedInterval = profile.autoUpdateIntervalHours;
        final intervalOptions = <(int?, String)>[
          (null, s.autoUpdateOff),
          (6, '6h'),
          (12, '12h'),
          (24, '24h'),
          (72, '72h'),
        ];

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return PomeloSheet(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.editSheetTitle,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      PomeloCloseButton(onTap: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 6),
                    child: Text(
                      s.profileNameLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                    decoration: InputDecoration(
                      hintText: s.profileNameInputHint,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 6),
                    child: Text(
                      s.subUrlLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                    decoration: InputDecoration(hintText: s.subUrlInputHint),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: PomeloPillButton(
                          label: s.pasteNewLinkBtn,
                          expanded: true,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          onTap: () async {
                            final data = await Clipboard.getData('text/plain');
                            final raw = data?.text?.trim() ?? '';
                            final extracted = extractSubscriptionUrl(raw);
                            if (extracted != null) {
                              urlCtrl.text = extracted;
                              if (context.mounted) {
                                PomeloToast.show(context, s.pastedNewLink);
                              }
                            } else if (context.mounted) {
                              PomeloToast.show(context, s.noValidLink);
                            }
                          },
                        ),
                      ),
                      if (!Platform.isWindows) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: PomeloPillButton(
                            label: s.scanReplaceBtn,
                            expanded: true,
                            backgroundColor: c.bgCardSoft,
                            foregroundColor: c.textPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            onTap: () async {
                              final scanned = await Navigator.of(ctx)
                                  .push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => const QrScannerPage(),
                                    ),
                                  );
                              if (scanned != null && scanned.isNotEmpty) {
                                urlCtrl.text = scanned;
                                if (context.mounted) {
                                  PomeloToast.show(
                                    context,
                                    s.recognizedNewLink,
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 6),
                    child: Text(
                      s.autoUpdateLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final opt in intervalOptions)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: PomeloPillButton(
                              label: opt.$2,
                              expanded: true,
                              backgroundColor: selectedInterval == opt.$1
                                  ? c.accentPrimaryBg
                                  : c.bgCardSoft,
                              foregroundColor: selectedInterval == opt.$1
                                  ? c.accentPrimaryText
                                  : c.textSecondary,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              onTap: () =>
                                  setSheetState(() => selectedInterval = opt.$1),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PomeloPrimaryButton(
                    label: saving ? s.saving : s.saveChanges,
                    onTap: saving
                        ? null
                        : () async {
                            final newName = nameCtrl.text.trim();
                            final newUrl = urlCtrl.text.trim();
                            if (newName.isEmpty) {
                              PomeloToast.show(context, s.nameCannotBeEmpty);
                              return;
                            }
                            setSheetState(() => saving = true);
                            final urlChanged =
                                newUrl.isNotEmpty &&
                                newUrl != (profile.url ?? '');
                            try {
                              await ref
                                  .read(profilesProvider.notifier)
                                  .updateProfileMetadata(
                                    id: profile.id,
                                    name: newName,
                                    url: newUrl,
                                    autoUpdateIntervalHours: selectedInterval,
                                    updateInterval: true,
                                  );
                              if (urlChanged) {
                                await ref
                                    .read(profilesProvider.notifier)
                                    .refreshProfile(profile.id);
                                if (isActive) {
                                  await ref
                                      .read(pomeloControllerProvider.notifier)
                                      .reloadActiveProfile();
                                }
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                PomeloToast.show(
                                  context,
                                  urlChanged
                                      ? s.savedAndSynced
                                      : s.savedProfileInfo,
                                );
                              }
                            } catch (e) {
                              setSheetState(() => saving = false);
                              if (context.mounted) {
                                PomeloToast.show(context, '$e');
                              }
                            }
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openYamlViewerSheet(
    BuildContext context,
    Profile profile,
  ) async {
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);
    String content = s.yamlReadFailed;
    try {
      final file = File(profile.filePath);
      if (await file.exists()) {
        content = await file.readAsString();
      }
    } catch (e) {
      content = s.yamlReadError(e);
    }
    if (!context.mounted) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.pomelo;
        return PomeloSheet(
          height: MediaQuery.of(ctx).size.height * 0.78,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      s.yamlViewerTitle(profile.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PomeloPillButton(
                      label: s.copyBtn,
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: content));
                        if (context.mounted) {
                          PomeloToast.show(context, s.copiedYaml);
                        }
                      },
                    ),
                  ),
                  PomeloCloseButton(onTap: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.bgCardSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      content,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: c.textSecondary,
                      ),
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
}

class _ActiveProfileHeroCard extends StatelessWidget {
  const _ActiveProfileHeroCard({
    required this.profile,
    required this.isRefreshing,
    required this.strings,
    required this.onRefresh,
    required this.onEdit,
    required this.onViewYaml,
    required this.onDelete,
  });

  final Profile profile;
  final bool isRefreshing;
  final AppStrings strings;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onViewYaml;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final info = profile.userInfo;
    final hasQuota = info != null && info.totalBytes > 0;
    final ratio = hasQuota ? info.usedRatio.clamp(0.0, 1.0) : 0.0;
    final pct = (ratio * 100).round();
    final isWarning = info?.isExpired == true || (hasQuota && ratio >= 0.9);
    final expireText = info?.expireAt != null
        ? '${info!.expireAt!.year}-${info.expireAt!.month.toString().padLeft(2, '0')}-${info.expireAt!.day.toString().padLeft(2, '0')}'
        : strings.longTermValid;

    return PomeloCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PomeloLeadingIcon(
                icon: Icons.cloud_done_rounded,
                size: 44,
                iconSize: 22,
                color: c.accentMintDark,
                backgroundColor: c.accentMintBg,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _StatusBadge(
                          label: strings.inUseBadge,
                          color: c.accentMintDark,
                          backgroundColor: c.accentMintBg,
                        ),
                        if (info?.isExpired == true)
                          _StatusBadge(
                            label: strings.expiredBadge,
                            color: c.accentCoral,
                            backgroundColor: c.accentCoralBg,
                          )
                        else if (hasQuota && ratio >= 0.9)
                          _StatusBadge(
                            label: strings.quotaLowBadge,
                            color: c.accentCoral,
                            backgroundColor: c.accentCoralBg,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _ProfileOverflowMenu(
                strings: strings,
                onEdit: onEdit,
                onViewYaml: onViewYaml,
                onConfirmDelete: () =>
                    _confirmDeleteSheet(context, profile, strings, onDelete),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.bgCardSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasQuota
                            ? strings.usedQuota(
                                formatBytes(info.usedBytes),
                                formatBytes(info.totalBytes),
                              )
                            : strings.quotaUnknown,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (hasQuota)
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isWarning ? c.accentCoral : c.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 8,
                    width: double.infinity,
                    color: c.bgCard,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: hasQuota ? ratio.clamp(0.03, 1.0) : 0.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            colors: isWarning
                                ? [c.accentYellow, c.accentCoral]
                                : [c.accentMint, c.accentPrimary],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          PomeloInfoRow(
            icon: Icons.dns_outlined,
            label: strings.nodesCountLabel,
            value: '${profile.nodeCount}',
          ),
          Divider(
            height: 1,
            thickness: 0.8,
            indent: 14,
            endIndent: 14,
            color: c.separator,
          ),
          PomeloInfoRow(
            icon: Icons.event_outlined,
            label: strings.expiresLabel,
            value: expireText,
          ),
          Divider(
            height: 1,
            thickness: 0.8,
            indent: 14,
            endIndent: 14,
            color: c.separator,
          ),
          PomeloInfoRow(
            icon: Icons.schedule_rounded,
            label: strings.updatedLabel,
            value: strings.relativeTime(profile.updatedAt),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Material(
                  color: c.accentPrimaryBg,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: isRefreshing ? null : onRefresh,
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isRefreshing)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.accentPrimaryText,
                              ),
                            )
                          else
                            Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: c.accentPrimaryText,
                            ),
                          const SizedBox(width: 6),
                          Text(
                            isRefreshing ? strings.updating : strings.updateBtn,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: c.accentPrimaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _SoftActionPill(
                  icon: Icons.edit_outlined,
                  label: strings.editBtnShort,
                  onTap: onEdit,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _SoftActionPill(
                  icon: Icons.code_rounded,
                  label: strings.yamlBtnShort,
                  onTap: onViewYaml,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactProfileCard extends StatelessWidget {
  const _CompactProfileCard({
    required this.profile,
    required this.isRefreshing,
    required this.strings,
    required this.onSelect,
    required this.onRefresh,
    required this.onEdit,
    required this.onViewYaml,
    required this.onDelete,
  });

  final Profile profile;
  final bool isRefreshing;
  final AppStrings strings;
  final VoidCallback onSelect;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onViewYaml;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final info = profile.userInfo;
    final expireText = info?.expireAt != null
        ? '${info!.expireAt!.year}-${info.expireAt!.month.toString().padLeft(2, '0')}-${info.expireAt!.day.toString().padLeft(2, '0')}'
        : strings.longTermValid;

    return PomeloCard(
      onTap: onSelect,
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          PomeloLeadingIcon(
            icon: Icons.description_outlined,
            size: 38,
            iconSize: 19,
            color: c.textSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  strings.expireAndNodes(expireText, profile.nodeCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: c.accentPrimaryBg,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: isRefreshing ? null : onRefresh,
              child: SizedBox(
                width: 32,
                height: 32,
                child: isRefreshing
                    ? Center(
                        child: SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: c.accentPrimaryText,
                          ),
                        ),
                      )
                    : Icon(
                        Icons.refresh_rounded,
                        size: 16,
                        color: c.accentPrimaryText,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _ProfileOverflowMenu(
            strings: strings,
            onEdit: onEdit,
            onViewYaml: onViewYaml,
            onConfirmDelete: () =>
                _confirmDeleteSheet(context, profile, strings, onDelete),
          ),
        ],
      ),
    );
  }
}

class _SoftActionPill extends StatelessWidget {
  const _SoftActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Material(
      color: c.bgCardSoft,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: c.textSecondary),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ProfileOverflowMenu extends StatelessWidget {
  const _ProfileOverflowMenu({
    required this.strings,
    required this.onEdit,
    required this.onViewYaml,
    required this.onConfirmDelete,
  });

  final AppStrings strings;
  final VoidCallback onEdit;
  final VoidCallback onViewYaml;
  final VoidCallback onConfirmDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return SizedBox(
      width: 32,
      height: 32,
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: c.bgCard,
        onSelected: (value) {
          if (value == 'edit') onEdit();
          if (value == 'yaml') onViewYaml();
          if (value == 'delete') onConfirmDelete();
        },
        itemBuilder: (context) => [
          PopupMenuItem(value: 'edit', child: Text(strings.menuEdit)),
          PopupMenuItem(value: 'yaml', child: Text(strings.menuViewYaml)),
          PopupMenuItem(
            value: 'delete',
            child: Text(
              strings.menuDelete,
              style: TextStyle(color: c.accentCoral),
            ),
          ),
        ],
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: c.bgCardSoft,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.more_horiz_rounded,
            size: 18,
            color: c.textSecondary,
          ),
        ),
      ),
    );
  }
}

void _confirmDeleteSheet(
  BuildContext context,
  Profile profile,
  AppStrings strings,
  VoidCallback onDelete,
) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final c = ctx.pomelo;
      return PomeloSheet(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.deleteSheetTitle,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.deleteSheetBody(profile.name),
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.bgCardSoft,
                      foregroundColor: c.textPrimary,
                      elevation: 0,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      strings.cancelBtn,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accentCoral,
                      foregroundColor: Colors.white,
                      elevation: 0,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onDelete();
                    },
                    child: Text(
                      strings.confirmDeleteBtn,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

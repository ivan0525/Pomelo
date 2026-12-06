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
            return Container(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + bottomInset),
              decoration: BoxDecoration(
                color: c.bgSheet,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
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
                        s.importSheetTitle,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      _SheetCloseButton(onTap: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _StyledInput(
                    controller: nameCtrl,
                    hint: s.profileNameHint,
                  ),
                  const SizedBox(height: 10),
                  _StyledInput(
                    controller: urlCtrl,
                    hint: s.profileUrlHint,
                    keyboardType: TextInputType.multiline,
                    minLines: 1,
                    maxLines: 4,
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
                            } else if (ShareLinkConverter.looksLikeShareLinks(raw)) {
                              urlCtrl.text = raw;
                              if (context.mounted) {
                                PomeloToast.show(context, s.pastedShareLinks);
                              }
                            } else if (context.mounted) {
                              PomeloToast.show(context, s.noValidClipboardLink);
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
                              final scanned = await Navigator.of(ctx).push<String>(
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
                      onPressed: submitting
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
                                    rawInput)) {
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
                      child: Text(
                        submitting
                            ? s.downloadingValidating
                            : s.confirmDownloadApply,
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
      },
    );
  }
}

class _ProfilesPageState extends ConsumerState<ProfilesPage> {
  final Set<String> _refreshingIds = {};

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final notifier = ref.read(profilesProvider.notifier);
    final controller = ref.read(pomeloControllerProvider.notifier);

    return ListView(
      padding: EdgeInsets.fromLTRB(18, 8, 18, Platform.isWindows ? 28 : 112),
      children: [
        SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.profilesTitle,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: c.textPrimary,
                ),
              ),
              PomeloPillButton(
                label: s.importProfile,
                onTap: () =>
                    ProfilesPage.openImportSubscriptionSheet(context, ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (profilesState.profiles.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 72),
            child: Column(
              children: [
                Icon(Icons.description_outlined, size: 44, color: c.textMuted),
                const SizedBox(height: 12),
                Text(
                  s.noProfilesEmptyTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.noProfilesEmptySubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
                const SizedBox(height: 16),
                PomeloPillButton(
                  label: s.importFirstProfile,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  onTap: () =>
                      ProfilesPage.openImportSubscriptionSheet(context, ref),
                ),
              ],
            ),
          )
        else
          ...profilesState.profiles.map((profile) {
            final isActive = profile.id == profilesState.activeProfileId;
            final isRefreshing = _refreshingIds.contains(profile.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ProfileCard(
                profile: profile,
                isActive: isActive,
                isRefreshing: isRefreshing,
                strings: s,
                onSelect: () async {
                  if (isActive) return;
                  await notifier.activate(profile.id);
                  final msg = await controller.reloadActiveProfile();
                  if (context.mounted) PomeloToast.show(context, msg);
                },
                onRefresh: () async {
                  if (isRefreshing) return;
                  setState(() => _refreshingIds.add(profile.id));
                  try {
                    await notifier.refreshProfile(profile.id);
                    if (isActive) {
                      await controller.reloadActiveProfile();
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
                },
                onEdit: () => _openEditProfileSheet(context, profile, isActive),
                onViewYaml: () => _openYamlViewerSheet(context, profile),
                onDelete: () async {
                  final wasActive = isActive;
                  final vpnStatus =
                      ref.read(pomeloControllerProvider).vpnStatus;
                  final wasRunning = vpnStatus == VpnStatus.connected ||
                      vpnStatus == VpnStatus.connecting;

                  await notifier.deleteProfile(profile.id);
                  if (wasActive && wasRunning) {
                    if (ref.read(profilesProvider).activeProfile != null) {
                      await controller.reloadActiveProfile();
                    } else {
                      await controller.disconnect();
                    }
                  }
                  if (context.mounted) {
                    PomeloToast.show(context, s.deletedProfile(profile.name));
                  }
                },
              ),
            );
          }),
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
            return Container(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 24 + bottomInset),
              decoration: BoxDecoration(
                color: c.bgSheet,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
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
                        s.editSheetTitle,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      _SheetCloseButton(onTap: () => Navigator.pop(ctx)),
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
                  _StyledInput(
                    controller: nameCtrl,
                    hint: s.profileNameInputHint,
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
                  _StyledInput(
                    controller: urlCtrl,
                    hint: s.subUrlInputHint,
                    keyboardType: TextInputType.url,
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
                              final scanned = await Navigator.of(ctx).push<String>(
                                MaterialPageRoute(
                                  builder: (_) => const QrScannerPage(),
                                ),
                              );
                              if (scanned != null && scanned.isNotEmpty) {
                                urlCtrl.text = scanned;
                                if (context.mounted) {
                                  PomeloToast.show(context, s.recognizedNewLink);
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
                                  ? c.accentYellowBg
                                  : c.bgCardSoft,
                              foregroundColor: selectedInterval == opt.$1
                                  ? c.accentYellowText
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
                      onPressed: saving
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
                                  newUrl.isNotEmpty && newUrl != (profile.url ?? '');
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
                      child: Text(
                        saving ? s.saving : s.saveChanges,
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
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.78,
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
                  _SheetCloseButton(onTap: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.bgCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.borderSubtle),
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

class _SheetCloseButton extends StatelessWidget {
  const _SheetCloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: c.bgCardSoft,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.close_rounded,
          size: 16,
          color: c.textSecondary,
        ),
      ),
    );
  }
}

class _StyledInput extends StatelessWidget {
  const _StyledInput({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.minLines = 1,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final int minLines;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      style: TextStyle(fontSize: 13, color: c.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
        filled: true,
        fillColor: c.bgCard,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.accentYellow, width: 1.5),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.isActive,
    required this.isRefreshing,
    required this.strings,
    required this.onSelect,
    required this.onRefresh,
    required this.onEdit,
    required this.onViewYaml,
    required this.onDelete,
  });

  final Profile profile;
  final bool isActive;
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
    final ratio = info?.usedRatio ?? 0.0;
    final expireText = info?.expireAt != null
        ? '${info!.expireAt!.year}-${info.expireAt!.month.toString().padLeft(2, '0')}-${info.expireAt!.day.toString().padLeft(2, '0')}'
        : strings.longTermValid;

    return PomeloCard(
      onTap: onSelect,
      borderWidth: 1.5,
      borderColor: isActive ? c.accentYellow : c.borderSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isActive ? c.accentYellow : c.textMuted,
                    width: 2,
                  ),
                ),
                child: isActive
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.accentYellow,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (info?.isExpired == true)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.accentCoralBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      strings.expiredBadge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: c.accentCoral,
                      ),
                    ),
                  ),
                )
              else if (info != null && info.totalBytes > 0 && ratio >= 0.9)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.accentCoralBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      strings.quotaLowBadge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: c.accentCoral,
                      ),
                    ),
                  ),
                ),
              if (isActive)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.accentMintBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    strings.inUseBadge,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.accentMintDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                strings.updatedAt(strings.relativeTime(profile.updatedAt)),
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: isRefreshing ? null : onRefresh,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: c.accentYellowBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isRefreshing)
                              SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: c.accentYellowText,
                                ),
                              )
                            else
                              Icon(
                                Icons.refresh_rounded,
                                size: 14,
                                color: c.accentYellowText,
                              ),
                            const SizedBox(width: 4),
                            Text(
                              isRefreshing ? strings.updating : strings.updateBtn,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.accentYellowText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      color: c.bgCard,
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'yaml') onViewYaml();
                        if (value == 'delete') _confirmDelete(context);
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(strings.menuEdit),
                        ),
                        PopupMenuItem(
                          value: 'yaml',
                          child: Text(strings.menuViewYaml),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            strings.menuDelete,
                            style: TextStyle(color: c.accentCoral),
                          ),
                        ),
                      ],
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: c.bgCardSoft,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.more_horiz_rounded,
                          size: 17,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 7,
              width: double.infinity,
              color: c.bgCardSoft,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: ratio.clamp(0.02, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [c.accentMint, c.accentYellow],
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                info != null && info.totalBytes > 0
                    ? strings.usedQuota(
                        formatBytes(info.usedBytes),
                        formatBytes(info.totalBytes),
                      )
                    : strings.quotaUnknown,
                style: TextStyle(fontSize: 11, color: c.textSecondary),
              ),
              Text(
                strings.expireAndNodes(expireText, profile.nodeCount),
                style: TextStyle(fontSize: 11, color: c.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = ctx.pomelo;
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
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
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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
}

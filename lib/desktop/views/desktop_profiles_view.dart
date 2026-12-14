import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/share_link_converter.dart';
import '../../core/models/profile_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_theme.dart';

class DesktopProfilesView extends ConsumerStatefulWidget {
  const DesktopProfilesView({super.key});

  @override
  ConsumerState<DesktopProfilesView> createState() =>
      _DesktopProfilesViewState();

  static Future<void> openImportUrlDialog(
    BuildContext context,
    WidgetRef ref, {
    String? initialUrl,
    String? initialName,
  }) async {
    final urlCtrl = TextEditingController(text: initialUrl ?? '');
    final nameCtrl = TextEditingController(text: initialName ?? '');
    final s = AppStrings.of(context, ref.read(settingsProvider).locale);
    var submitting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) {
        final p = DesktopPalette.of(dlgCtx);
        return StatefulBuilder(
          builder: (ctx, setDlgState) => AlertDialog(
            backgroundColor: p.isDark ? const Color(0xFF202227) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: p.borderSubtle),
            ),
            title: Text(
              s.desktopImportFromUrl,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: urlCtrl,
                    autofocus: true,
                    style: TextStyle(fontSize: 13, color: p.textPrimary),
                    decoration: _desktopInputDecoration(
                      p,
                      hintText: s.subUrlInputHint,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(fontSize: 13, color: p.textPrimary),
                    decoration: _desktopInputDecoration(
                      p,
                      hintText: s.profileNameHint,
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(fontSize: 12, color: p.accentCoral),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
              ),
              DesktopGlassButton(
                prominent: true,
                onPressed: submitting
                    ? null
                    : () async {
                        final raw = urlCtrl.text.trim();
                        if (raw.isEmpty) return;
                        setDlgState(() {
                          submitting = true;
                          errorMsg = null;
                        });
                        try {
                          final Profile created;
                          if (ShareLinkConverter.looksLikeShareLinks(raw)) {
                            created = await ref
                                .read(profilesProvider.notifier)
                                .importLocalYaml(
                                  name: nameCtrl.text.trim().isNotEmpty
                                      ? nameCtrl.text.trim()
                                      : s.shareNodeImportName,
                                  rawYaml: raw,
                                );
                          } else {
                            created = await ref
                                .read(profilesProvider.notifier)
                                .importUrl(
                                  url: raw,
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
                          setDlgState(() {
                            submitting = false;
                            errorMsg = '$e';
                          });
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(s.confirmDownloadApply),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopProfilesViewState extends ConsumerState<DesktopProfilesView> {
  bool _isUpdatingAll = false;
  final Set<String> _updatingIds = {};

  Future<void> _importLocalFile(AppStrings s) async {
    try {
      final picked = await ref.read(vpnBridgeProvider).pickLocalYamlFile();
      if (picked == null) return;
      final created = await ref
          .read(profilesProvider.notifier)
          .importLocalYaml(name: picked.name, rawYaml: picked.content);
      await ref.read(pomeloControllerProvider.notifier).reloadActiveProfile();
      if (mounted) {
        PomeloToast.show(context, s.importedLocal(created.name));
      }
    } catch (e) {
      if (mounted) PomeloToast.show(context, '$e');
    }
  }

  Future<void> _openPasteDialog(AppStrings s) async {
    final nameCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    var submitting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) {
        final p = DesktopPalette.of(dlgCtx);
        return StatefulBuilder(
          builder: (ctx, setDlgState) => AlertDialog(
            backgroundColor: p.isDark ? const Color(0xFF202227) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: p.borderSubtle),
            ),
            title: Text(
              s.desktopPasteShareLinks,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(fontSize: 13, color: p.textPrimary),
                    decoration: _desktopInputDecoration(
                      p,
                      hintText: s.profileNameHint,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: contentCtrl,
                    maxLines: 10,
                    minLines: 8,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontFamily: 'Consolas',
                      color: p.textPrimary,
                    ),
                    decoration: _desktopInputDecoration(
                      p,
                      hintText: s.profileUrlHint,
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(fontSize: 12, color: p.accentCoral),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
              ),
              DesktopGlassButton(
                prominent: true,
                onPressed: submitting
                    ? null
                    : () async {
                        final raw = contentCtrl.text.trim();
                        if (raw.isEmpty) return;
                        setDlgState(() {
                          submitting = true;
                          errorMsg = null;
                        });
                        try {
                          final created = await ref
                              .read(profilesProvider.notifier)
                              .importLocalYaml(
                                name: nameCtrl.text.trim().isNotEmpty
                                    ? nameCtrl.text.trim()
                                    : s.shareNodeImportName,
                                rawYaml: raw,
                              );
                          await ref
                              .read(pomeloControllerProvider.notifier)
                              .reloadActiveProfile();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            PomeloToast.show(
                              context,
                              s.importedAndEnabled(created.name),
                            );
                          }
                        } catch (e) {
                          setDlgState(() {
                            submitting = false;
                            errorMsg = '$e';
                          });
                        }
                      },
                child: Text(s.saveChanges),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openEditYamlDialog(Profile profile, AppStrings s) async {
    String initial = '';
    try {
      initial = await File(profile.filePath).readAsString();
    } catch (e) {
      if (mounted) PomeloToast.show(context, s.yamlReadError(e));
      return;
    }
    if (!mounted) return;
    final ctrl = TextEditingController(text: initial);
    var saving = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) {
        final p = DesktopPalette.of(dlgCtx);
        return StatefulBuilder(
          builder: (ctx, setDlgState) => AlertDialog(
            backgroundColor: p.isDark ? const Color(0xFF202227) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: p.borderSubtle),
            ),
            title: Text(
              s.yamlViewerTitle(profile.name),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            content: SizedBox(
              width: 640,
              height: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontFamily: 'Consolas',
                        color: p.textPrimary,
                      ),
                      decoration: _desktopInputDecoration(p, hintText: ''),
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(fontSize: 12, color: p.accentCoral),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ctrl.text));
                  PomeloToast.show(context, s.copiedYaml);
                },
                child: Text(s.copyBtn, style: TextStyle(color: p.textSecondary)),
              ),
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
              ),
              DesktopGlassButton(
                prominent: true,
                onPressed: saving
                    ? null
                    : () async {
                        setDlgState(() {
                          saving = true;
                          errorMsg = null;
                        });
                        try {
                          final preview = await ref
                              .read(configGeneratorProvider)
                              .parseProxiesPreviewAsync(
                                ctrl.text,
                                isEn: s.isEn,
                              );
                          if (preview.proxies.isEmpty) {
                            throw Exception(s.yamlReadFailed);
                          }
                          await File(profile.filePath).writeAsString(ctrl.text);
                          if (profile.id ==
                              ref.read(profilesProvider).activeProfileId) {
                            await ref
                                .read(pomeloControllerProvider.notifier)
                                .reloadActiveProfile();
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            PomeloToast.show(context, s.savedProfileInfo);
                          }
                        } catch (e) {
                          setDlgState(() {
                            saving = false;
                            errorMsg = '$e';
                          });
                        }
                      },
                child: Text(s.desktopSave),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openEditMetaDialog(Profile profile, AppStrings s) async {
    final nameCtrl = TextEditingController(text: profile.name);
    final urlCtrl = TextEditingController(text: profile.url ?? '');

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) {
        final p = DesktopPalette.of(dlgCtx);
        return AlertDialog(
          backgroundColor: p.isDark ? const Color(0xFF202227) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: p.borderSubtle),
          ),
          title: Text(
            s.editSheetTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: TextStyle(fontSize: 13, color: p.textPrimary),
                  decoration: _desktopInputDecoration(
                    p,
                    hintText: s.profileNameInputHint,
                  ),
                ),
                if (profile.isRemote) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: urlCtrl,
                    style: TextStyle(fontSize: 13, color: p.textPrimary),
                    decoration: _desktopInputDecoration(
                      p,
                      hintText: s.subUrlInputHint,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: Text(s.cancelBtn, style: TextStyle(color: p.textSecondary)),
            ),
            DesktopGlassButton(
              prominent: true,
              onPressed: () async {
                final trimmed = nameCtrl.text.trim();
                if (trimmed.isEmpty) return;
                await ref
                    .read(profilesProvider.notifier)
                    .updateProfileMetadata(
                      id: profile.id,
                      name: trimmed,
                      url: profile.isRemote ? urlCtrl.text.trim() : null,
                    );
                if (dlgCtx.mounted) Navigator.pop(dlgCtx);
                if (mounted) PomeloToast.show(context, s.savedProfileInfo);
              },
              child: Text(s.desktopSave),
            ),
          ],
        );
      },
    );
  }

  Future<void> _updateSingle(Profile profile, AppStrings s) async {
    if (_updatingIds.contains(profile.id)) return;
    setState(() => _updatingIds.add(profile.id));
    try {
      await ref.read(profilesProvider.notifier).refreshProfile(profile.id);
      if (profile.id == ref.read(profilesProvider).activeProfileId) {
        await ref.read(pomeloControllerProvider.notifier).reloadActiveProfile();
      }
      if (mounted) PomeloToast.show(context, s.subUpdated);
    } catch (e) {
      if (mounted) PomeloToast.show(context, s.updateFailed(e));
    } finally {
      if (mounted) setState(() => _updatingIds.remove(profile.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final hasRemote = profilesState.profiles.any((prof) => prof.isRemote);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Spacer(),
              if (hasRemote) ...[
                DesktopGlassButton(
                  onPressed: _isUpdatingAll
                      ? null
                      : () async {
                          setState(() => _isUpdatingAll = true);
                          try {
                            for (final prof in profilesState.profiles.where(
                              (e) => e.isRemote,
                            )) {
                              await _updateSingle(prof, s);
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _isUpdatingAll = false);
                            }
                          }
                        },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isUpdatingAll)
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: p.accentPrimary,
                          ),
                        )
                      else
                        const Icon(Icons.sync_rounded, size: 15),
                      const SizedBox(width: 6),
                      Text(s.updateAllBtn),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
              ],
              PopupMenuButton<String>(
                offset: const Offset(0, 40),
                color: p.isDark ? const Color(0xFF24262C) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: p.borderSubtle),
                ),
                onSelected: (choice) {
                  if (choice == 'url') {
                    DesktopProfilesView.openImportUrlDialog(context, ref);
                  } else if (choice == 'file') {
                    _importLocalFile(s);
                  } else if (choice == 'paste') {
                    _openPasteDialog(s);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'url',
                    child: Row(
                      children: [
                        Icon(Icons.link_rounded, size: 16, color: p.textPrimary),
                        const SizedBox(width: 8),
                        Text(s.desktopImportFromUrl),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'file',
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 16,
                          color: p.textPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(s.desktopImportLocalFile),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'paste',
                    child: Row(
                      children: [
                        Icon(
                          Icons.content_paste_rounded,
                          size: 16,
                          color: p.textPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(s.desktopPasteShareLinks),
                      ],
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentPrimary,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.accentPrimary.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        s.desktopImport,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (profilesState.profiles.isEmpty)
            DesktopEmptyState(
              icon: Icons.note_add_outlined,
              title: s.noProfilesEmptyTitle,
              description: s.noProfilesEmptySubtitle,
              action: Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  DesktopGlassButton(
                    prominent: true,
                    onPressed: () =>
                        DesktopProfilesView.openImportUrlDialog(context, ref),
                    child: Text(s.desktopImportFromUrl),
                  ),
                  DesktopGlassButton(
                    onPressed: () => _importLocalFile(s),
                    child: Text(s.desktopImportLocalFile),
                  ),
                ],
              ),
            )
          else
            for (final profile in profilesState.profiles) ...[
              _DesktopProfileCard(
                profile: profile,
                isActive: profile.id == profilesState.activeProfileId,
                isUpdating: _updatingIds.contains(profile.id),
                strings: s,
                onActivate: () async {
                  if (profile.id == profilesState.activeProfileId) return;
                  await ref
                      .read(profilesProvider.notifier)
                      .activate(profile.id);
                  final msg = await ref
                      .read(pomeloControllerProvider.notifier)
                      .reloadActiveProfile();
                  if (context.mounted) PomeloToast.show(context, msg);
                },
                onUpdate: () => _updateSingle(profile, s),
                onEditYaml: () => _openEditYamlDialog(profile, s),
                onEditMeta: () => _openEditMetaDialog(profile, s),
                onCopyUrl: () {
                  if (profile.url == null || profile.url!.isEmpty) return;
                  Clipboard.setData(ClipboardData(text: profile.url!));
                  PomeloToast.show(context, s.desktopUrlCopied);
                },
                onDelete: () async {
                  final wasActive =
                      profile.id == ref.read(profilesProvider).activeProfileId;
                  await ref
                      .read(profilesProvider.notifier)
                      .deleteProfile(profile.id);
                  if (wasActive) {
                    final nextActive = ref.read(profilesProvider).activeProfile;
                    final ctrl = ref.read(pomeloControllerProvider.notifier);
                    if (nextActive != null) {
                      await ctrl.reloadActiveProfile();
                    } else if (ref.read(pomeloControllerProvider).isConnected) {
                      await ctrl.disconnect();
                    }
                  }
                  if (context.mounted) {
                    PomeloToast.show(context, s.deletedProfile(profile.name));
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _DesktopProfileCard extends StatelessWidget {
  const _DesktopProfileCard({
    required this.profile,
    required this.isActive,
    required this.isUpdating,
    required this.strings,
    required this.onActivate,
    required this.onUpdate,
    required this.onEditYaml,
    required this.onEditMeta,
    required this.onCopyUrl,
    required this.onDelete,
  });

  final Profile profile;
  final bool isActive;
  final bool isUpdating;
  final AppStrings strings;
  final VoidCallback onActivate;
  final VoidCallback onUpdate;
  final VoidCallback onEditYaml;
  final VoidCallback onEditMeta;
  final VoidCallback onCopyUrl;
  final VoidCallback onDelete;

  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _relativeTime(DateTime? dt) {
    if (dt == null) return strings.isEn ? 'Just now' : '刚刚';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return strings.isEn ? 'Just now' : '刚刚';
    if (diff.inHours < 1) {
      return strings.isEn ? '${diff.inMinutes}m ago' : '${diff.inMinutes} 分钟前';
    }
    if (diff.inDays < 1) {
      return strings.isEn ? '${diff.inHours}h ago' : '${diff.inHours} 小时前';
    }
    return strings.isEn ? '${diff.inDays}d ago' : '${diff.inDays} 天前';
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final info = profile.userInfo;

    return DesktopSurfaceCard(
      cornerRadius: 16,
      padding: const EdgeInsets.all(16),
      highlightedBorderColor: isActive
          ? p.accentPrimary.withValues(alpha: 0.75)
          : null,
      onTap: isActive ? null : onActivate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isActive
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: isActive ? p.accentPrimary : p.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: p.accentPrimaryBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              strings.activeInUseBadge,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: p.accentPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_relativeTime(profile.updatedAt)} · ${profile.nodeCount} ${strings.desktopNodesUnit}',
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              if (profile.isRemote) ...[
                DesktopGlassButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  onPressed: isUpdating ? null : onUpdate,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isUpdating)
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: p.accentPrimary,
                          ),
                        )
                      else
                        const Icon(Icons.refresh_rounded, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        strings.desktopUpdate,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
              ],
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 18,
                  color: p.textSecondary,
                ),
                color: p.isDark ? const Color(0xFF24262C) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: p.borderSubtle),
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'yaml':
                      onEditYaml();
                    case 'meta':
                      onEditMeta();
                    case 'copy':
                      onCopyUrl();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'yaml', child: Text(strings.desktopEditYaml)),
                  PopupMenuItem(
                    value: 'meta',
                    child: Text(strings.desktopRenameEdit),
                  ),
                  if (profile.isRemote)
                    PopupMenuItem(
                      value: 'copy',
                      child: Text(strings.desktopCopyUrl),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      strings.confirmDeleteBtn,
                      style: TextStyle(color: p.accentCoral),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (info != null && info.totalBytes > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 6,
                width: double.infinity,
                color: p.bgCardSoft,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: info.usedRatio.clamp(0.02, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [p.accentPrimary, p.accentBlue],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '${strings.desktopUsedTraffic} ${formatBytes(info.usedBytes)} / ${formatBytes(info.totalBytes)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.textSecondary,
                  ),
                ),
                const Spacer(),
                if (info.expireAt != null)
                  Text(
                    '${strings.desktopExpiresPrefix}: ${_formatDate(info.expireAt!)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: info.isExpired ? p.accentCoral : p.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

InputDecoration _desktopInputDecoration(
  DesktopPalette p, {
  required String hintText,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
    filled: true,
    fillColor: p.bgCardSoft,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: p.borderSubtle),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: p.accentPrimary, width: 1.4),
    ),
  );
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/app_update_service.dart';
import '../desktop/desktop_components.dart';
import '../desktop/desktop_theme.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import 'pomelo_widgets.dart';

Future<void> showWindowsOtaUpdateDialog(
  BuildContext context,
  WidgetRef ref, {
  required GithubReleaseUpdateResult release,
  required AppStrings strings,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) =>
        WindowsOtaUpdateDialog(release: release, strings: strings),
  );
}

enum _OtaStage { prompt, downloading, verifying, installing, error }

@visibleForTesting
class WindowsOtaUpdateDialog extends ConsumerStatefulWidget {
  const WindowsOtaUpdateDialog({
    super.key,
    required this.release,
    required this.strings,
  });

  final GithubReleaseUpdateResult release;
  final AppStrings strings;

  @override
  ConsumerState<WindowsOtaUpdateDialog> createState() =>
      _WindowsOtaUpdateDialogState();
}

class _WindowsOtaUpdateDialogState
    extends ConsumerState<WindowsOtaUpdateDialog> {
  _OtaStage _stage = _OtaStage.prompt;
  int _received = 0;
  int _total = 0;
  String? _errorText;
  File? _verifiedInstallerFile;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    final token = _cancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel();
    }
    super.dispose();
  }

  Future<void> _startDownloadAndInstall() async {
    final downloadUrl = widget.release.downloadUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      setState(() {
        _stage = _OtaStage.error;
        _errorText = widget.strings.checkUpdateFailed;
      });
      return;
    }

    final assetName =
        widget.release.assetName ??
        'Pomelo-${widget.release.latestVersion ?? 'update'}-windows-x64-setup.exe';
    final token = CancelToken();
    _cancelToken = token;

    setState(() {
      _stage = _OtaStage.downloading;
      _received = 0;
      _total = widget.release.assetSize ?? 0;
      _errorText = null;
      _verifiedInstallerFile = null;
    });

    try {
      final file = await ref
          .read(appUpdateServiceProvider)
          .downloadWindowsInstaller(
            downloadUrl: downloadUrl,
            assetName: assetName,
            checksumUrl: widget.release.checksumUrl,
            expectedSha256: widget.release.expectedSha256,
            cancelToken: token,
            onProgress: (received, total) {
              if (!mounted) return;
              setState(() {
                _received = received;
                if (total > 0) {
                  _total = total;
                }
              });
            },
            onVerifying: () {
              if (!mounted) return;
              setState(() => _stage = _OtaStage.verifying);
            },
          );
      if (!mounted) return;
      _verifiedInstallerFile = file;
      await _launchVerifiedInstaller(file);
    } on UpdateVerificationException {
      if (!mounted) return;
      setState(() {
        _stage = _OtaStage.error;
        _errorText = widget.strings.otaChecksumMismatch;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _OtaStage.error;
        _errorText = e.type == DioExceptionType.cancel
            ? widget.strings.otaDownloadCancelled
            : (e.message ?? widget.strings.checkUpdateFailed);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _OtaStage.error;
        _errorText = '$e';
      });
    }
  }

  Future<void> _launchVerifiedInstaller(File file) async {
    if (!mounted) return;
    setState(() {
      _stage = _OtaStage.installing;
      _errorText = null;
    });

    try {
      await ref.read(pomeloControllerProvider.notifier).shutdownForExit();
      final launched = await ref
          .read(desktopBridgeProvider)
          .launchInstaller(file.path, silent: true);
      if (launched) {
        await ref.read(desktopBridgeProvider).quitApp();
        return;
      }
      if (mounted) {
        setState(() {
          _stage = _OtaStage.error;
          _errorText = widget.strings.otaLaunchFailed;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _stage = _OtaStage.error;
          _errorText = widget.strings.otaLaunchFailed;
        });
      }
    }
  }

  Future<void> _openInBrowser() async {
    final target =
        widget.release.releaseUrl ?? widget.release.downloadUrl ?? '';
    if (target.isNotEmpty) {
      await ref.read(vpnBridgeProvider).openExternalUrl(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final s = widget.strings;
    final canDismiss = _stage == _OtaStage.prompt || _stage == _OtaStage.error;
    final notes = (widget.release.releaseNotes ?? '').trim().isNotEmpty
        ? widget.release.releaseNotes!.trim()
        : s.releaseNotesEmpty;
    final sizeBytes = widget.release.assetSize ?? 0;

    return PopScope(
      canPop: canDismiss,
      child: DesktopDialog(
        width: 440,
        title: switch (_stage) {
          _OtaStage.prompt => s.newVersionFoundTitle(
            widget.release.latestVersion ?? '',
          ),
          _OtaStage.downloading ||
          _OtaStage.verifying ||
          _OtaStage.installing => s.otaDownloadingTitle,
          _OtaStage.error => s.otaFailedTitle,
        },
        content: switch (_stage) {
          _OtaStage.prompt => ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sizeBytes > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.accentPrimaryBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        s.otaInstallerSize(formatBytes(sizeBytes)),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.accentPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    notes,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _OtaStage.downloading => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _total > 0
                      ? (_received / _total).clamp(0.0, 1.0)
                      : null,
                  minHeight: 7,
                  backgroundColor: p.bgCardSoft,
                  valueColor: AlwaysStoppedAnimation<Color>(p.accentPrimary),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _total > 0
                    ? '${((_received / _total).clamp(0.0, 1.0) * 100).toStringAsFixed(0)}% · ${s.otaDownloadingProgress(formatBytes(_received), formatBytes(_total))}'
                    : s.otaDownloadingUnknown(formatBytes(_received)),
                style: TextStyle(fontSize: 13, color: p.textSecondary),
              ),
            ],
          ),
          _OtaStage.verifying || _OtaStage.installing => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  backgroundColor: p.bgCardSoft,
                  valueColor: AlwaysStoppedAnimation<Color>(p.accentPrimary),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _stage == _OtaStage.verifying
                    ? s.otaVerifyingText
                    : s.otaInstallingText,
                style: TextStyle(fontSize: 13, color: p.textSecondary),
              ),
            ],
          ),
          _OtaStage.error => Text(
            _errorText ?? s.checkUpdateFailed,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: p.accentCoral,
            ),
          ),
        },
        actions: switch (_stage) {
          _OtaStage.prompt => [
            DesktopGlassButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(s.laterBtn),
            ),
            DesktopGlassButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await _openInBrowser();
              },
              child: Text(s.openInBrowserBtn),
            ),
            DesktopGlassButton(
              prominent: true,
              onPressed: _startDownloadAndInstall,
              child: Text(s.updateNowBtn),
            ),
          ],
          _OtaStage.downloading => [
            DesktopGlassButton(
              onPressed: () => _cancelToken?.cancel(),
              child: Text(s.cancelBtn),
            ),
          ],
          _OtaStage.verifying || _OtaStage.installing => const [],
          _OtaStage.error => [
            DesktopGlassButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(s.otaCloseBtn),
            ),
            DesktopGlassButton(
              onPressed: _openInBrowser,
              child: Text(s.openInBrowserBtn),
            ),
            DesktopGlassButton(
              prominent: true,
              onPressed: () {
                final cached = _verifiedInstallerFile;
                if (cached != null) {
                  _launchVerifiedInstaller(cached);
                } else {
                  _startDownloadAndInstall();
                }
              },
              child: Text(
                _verifiedInstallerFile != null
                    ? s.otaRetryInstallBtn
                    : s.otaRetryBtn,
              ),
            ),
          ],
        },
      ),
    );
  }
}

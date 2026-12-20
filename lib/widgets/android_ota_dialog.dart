import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/services/app_update_service.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import 'pomelo_widgets.dart';

Future<void> showAndroidOtaUpdateDialog(
  BuildContext context,
  WidgetRef ref, {
  required GithubReleaseUpdateResult release,
  required AppStrings strings,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x4D000000),
    builder: (ctx) =>
        AndroidOtaUpdateDialog(release: release, strings: strings),
  );
}

enum _AndroidOtaStage {
  prompt,
  downloading,
  verifying,
  permissionRequired,
  installing,
  launched,
  error,
}

@visibleForTesting
class AndroidOtaUpdateDialog extends ConsumerStatefulWidget {
  const AndroidOtaUpdateDialog({
    super.key,
    required this.release,
    required this.strings,
  });

  final GithubReleaseUpdateResult release;
  final AppStrings strings;

  @override
  ConsumerState<AndroidOtaUpdateDialog> createState() =>
      _AndroidOtaUpdateDialogState();
}

class _AndroidOtaUpdateDialogState extends ConsumerState<AndroidOtaUpdateDialog>
    with WidgetsBindingObserver {
  _AndroidOtaStage _stage = _AndroidOtaStage.prompt;
  int _received = 0;
  int _total = 0;
  String? _errorText;
  File? _verifiedApkFile;
  CancelToken? _cancelToken;
  bool _awaitingInstallPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final token = _cancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _awaitingInstallPermission &&
        _verifiedApkFile != null &&
        mounted) {
      _checkPermissionAndResumeInstall();
    }
  }

  Future<void> _checkPermissionAndResumeInstall() async {
    final file = _verifiedApkFile;
    if (file == null || !mounted) return;
    final allowed = await ref.read(vpnBridgeProvider).canRequestPackageInstalls();
    if (!mounted || !allowed) return;
    _awaitingInstallPermission = false;
    await _installVerifiedApk(file);
  }

  String _resolveAssetName(String downloadUrl) {
    final explicit = widget.release.assetName?.trim() ?? '';
    if (explicit.isNotEmpty && explicit.toLowerCase().endsWith('.apk')) {
      return explicit;
    }
    final fromUri = p.posix.basename(Uri.tryParse(downloadUrl)?.path ?? '');
    if (fromUri.isNotEmpty && fromUri.toLowerCase().endsWith('.apk')) {
      return fromUri;
    }
    return 'Pomelo-${widget.release.latestVersion ?? 'update'}.apk';
  }

  Future<void> _startDownloadAndInstall() async {
    final downloadUrl = widget.release.downloadUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      setState(() {
        _stage = _AndroidOtaStage.error;
        _errorText = widget.strings.checkUpdateFailed;
      });
      return;
    }

    final assetName = _resolveAssetName(downloadUrl);
    final token = CancelToken();
    _cancelToken = token;

    setState(() {
      _stage = _AndroidOtaStage.downloading;
      _received = 0;
      _total = widget.release.assetSize ?? 0;
      _errorText = null;
      _verifiedApkFile = null;
      _awaitingInstallPermission = false;
    });

    try {
      final file = await ref.read(appUpdateServiceProvider).downloadAndroidApk(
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
          setState(() => _stage = _AndroidOtaStage.verifying);
        },
      );
      if (!mounted) return;
      _verifiedApkFile = file;
      await _installVerifiedApk(file);
    } on UpdateVerificationException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _AndroidOtaStage.error;
        _errorText = e.message.startsWith('Missing SHA-256')
            ? widget.strings.otaMissingChecksumError
            : widget.strings.otaChecksumMismatch;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _AndroidOtaStage.error;
        _errorText = e.type == DioExceptionType.cancel
            ? widget.strings.otaDownloadCancelled
            : (e.message ?? widget.strings.checkUpdateFailed);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _AndroidOtaStage.error;
        _errorText = widget.strings.checkUpdateFailed;
      });
    }
  }

  Future<void> _installVerifiedApk(File file) async {
    if (!mounted) return;
    setState(() {
      _stage = _AndroidOtaStage.installing;
      _errorText = null;
    });

    final status = await ref.read(vpnBridgeProvider).installApk(file.path);
    if (!mounted) return;
    switch (status) {
      case 'launched':
        _awaitingInstallPermission = false;
        setState(() => _stage = _AndroidOtaStage.launched);
      case 'permission_required':
        _awaitingInstallPermission = true;
        setState(() => _stage = _AndroidOtaStage.permissionRequired);
      default:
        _awaitingInstallPermission = false;
        setState(() {
          _stage = _AndroidOtaStage.error;
          _errorText = widget.strings.otaLaunchFailed;
        });
    }
  }

  void _cancelDownload() {
    final token = _cancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel();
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
    final c = context.pomelo;
    final s = widget.strings;
    final canDismiss = _stage != _AndroidOtaStage.downloading &&
        _stage != _AndroidOtaStage.verifying &&
        _stage != _AndroidOtaStage.installing;
    final sizeBytes = widget.release.assetSize ?? 0;

    final title = switch (_stage) {
      _AndroidOtaStage.prompt => s.newVersionFoundTitle(
        widget.release.latestVersion ?? '',
      ),
      _AndroidOtaStage.downloading ||
      _AndroidOtaStage.verifying ||
      _AndroidOtaStage.installing => s.otaDownloadingTitle,
      _AndroidOtaStage.permissionRequired => s.otaInstallPermissionTitle,
      _AndroidOtaStage.launched => s.otaInstallerOpenedTitle,
      _AndroidOtaStage.error => s.otaFailedTitle,
    };

    final Widget content = switch (_stage) {
      _AndroidOtaStage.prompt => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sizeBytes > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: c.accentPrimaryBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                s.otaInstallerSize(formatBytes(sizeBytes)),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.accentPrimaryText,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(s.androidOtaPromptBody),
        ],
      ),
      _AndroidOtaStage.downloading => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: _total > 0 ? (_received / _total).clamp(0.0, 1.0) : null,
              minHeight: 7,
              backgroundColor: c.bgCardSoft,
              valueColor: AlwaysStoppedAnimation<Color>(c.accentPrimary),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _total > 0
                ? '${((_received / _total).clamp(0.0, 1.0) * 100).toStringAsFixed(0)}% · ${s.otaDownloadingProgress(formatBytes(_received), formatBytes(_total))}'
                : s.otaDownloadingUnknown(formatBytes(_received)),
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
        ],
      ),
      _AndroidOtaStage.verifying || _AndroidOtaStage.installing => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 7,
              backgroundColor: c.bgCardSoft,
              valueColor: AlwaysStoppedAnimation<Color>(c.accentPrimary),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _stage == _AndroidOtaStage.verifying
                ? s.otaVerifyingText
                : s.otaInstallingText,
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
        ],
      ),
      _AndroidOtaStage.permissionRequired => Text(s.otaInstallPermissionBody),
      _AndroidOtaStage.launched => Text(s.otaInstallerOpenedText),
      _AndroidOtaStage.error => Text(_errorText ?? s.checkUpdateFailed),
    };

    final List<Widget> actions = switch (_stage) {
      _AndroidOtaStage.prompt => [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.laterBtn, style: TextStyle(color: c.textSecondary)),
        ),
        TextButton(
          onPressed: _openInBrowser,
          child: Text(
            s.openInBrowserBtn,
            style: TextStyle(color: c.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _startDownloadAndInstall,
          child: Text(
            s.updateNowBtn,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentPrimaryText,
            ),
          ),
        ),
      ],
      _AndroidOtaStage.downloading => [
        TextButton(
          onPressed: _cancelDownload,
          child: Text(s.otaCancelBtn, style: TextStyle(color: c.textSecondary)),
        ),
      ],
      _AndroidOtaStage.verifying || _AndroidOtaStage.installing => const [],
      _AndroidOtaStage.permissionRequired => [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.laterBtn, style: TextStyle(color: c.textSecondary)),
        ),
        TextButton(
          onPressed: () {
            final file = _verifiedApkFile;
            if (file != null) _installVerifiedApk(file);
          },
          child: Text(
            s.otaContinueInstallBtn,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentPrimaryText,
            ),
          ),
        ),
      ],
      _AndroidOtaStage.launched => [
        TextButton(
          onPressed: () {
            final file = _verifiedApkFile;
            if (file != null) _installVerifiedApk(file);
          },
          child: Text(
            s.otaReinstallBtn,
            style: TextStyle(color: c.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            s.otaCloseBtn,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentPrimaryText,
            ),
          ),
        ),
      ],
      _AndroidOtaStage.error => [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.otaCloseBtn, style: TextStyle(color: c.textSecondary)),
        ),
        TextButton(
          onPressed: _openInBrowser,
          child: Text(
            s.openInBrowserBtn,
            style: TextStyle(color: c.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () {
            final file = _verifiedApkFile;
            if (file != null) {
              _installVerifiedApk(file);
            } else {
              _startDownloadAndInstall();
            }
          },
          child: Text(
            _verifiedApkFile != null ? s.otaRetryInstallBtn : s.otaRetryBtn,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: c.accentPrimaryText,
            ),
          ),
        ),
      ],
    };

    return PopScope(
      canPop: canDismiss,
      child: PomeloGlassDialog(
        title: Text(title),
        content: content,
        actions: actions,
      ),
    );
  }
}

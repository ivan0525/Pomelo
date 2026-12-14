import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/settings_models.dart';
import '../../core/models/telemetry_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_theme.dart';

enum _ConnectionSortOrder { newest, traffic }

class DesktopConnectionsView extends ConsumerStatefulWidget {
  const DesktopConnectionsView({super.key});

  @override
  ConsumerState<DesktopConnectionsView> createState() =>
      _DesktopConnectionsViewState();
}

class _DesktopConnectionsViewState
    extends ConsumerState<DesktopConnectionsView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _ConnectionSortOrder _sortOrder = _ConnectionSortOrder.newest;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isDomainAllowlisted(String host, List<String> allowlist) {
    final normalized = AdBlockConfig.normalizeDomain(host);
    if (normalized == null) return false;
    final clean = AdBlockConfig.normalizeAllowlist(allowlist);
    return clean.any(
      (entry) => normalized == entry || normalized.endsWith('.$entry'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final runtime = ref.watch(pomeloControllerProvider);
    final telemetry = ref.watch(pomeloTelemetryProvider);
    final connections = ref.watch(pomeloConnectionsProvider);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);

    final needle = _searchQuery.trim().toLowerCase();
    final filtered = connections.where((item) {
      if (needle.isEmpty) return true;
      return item.metadata.displayTarget.toLowerCase().contains(needle) ||
          item.displayRule.toLowerCase().contains(needle) ||
          item.displayChain.toLowerCase().contains(needle) ||
          (item.metadata.processPath?.toLowerCase().contains(needle) ?? false);
    }).toList();

    if (_sortOrder == _ConnectionSortOrder.traffic) {
      filtered.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
    } else {
      filtered.sort((a, b) {
        final t1 = a.start ?? DateTime.fromMillisecondsSinceEpoch(0);
        final t2 = b.start ?? DateTime.fromMillisecondsSinceEpoch(0);
        return t2.compareTo(t1);
      });
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _metricPill(
                p,
                label: s.activeConnectionsShort,
                value: '${connections.length}',
                color: p.accentBlue,
              ),
              _metricPill(
                p,
                label: s.downloadSpeed,
                value: formatBytes(telemetry.downTotalBytes),
                color: p.accentMintDark,
              ),
              _metricPill(
                p,
                label: s.uploadSpeed,
                value: formatBytes(telemetry.upTotalBytes),
                color: p.accentBlue,
              ),
              if (runtime.adBlockBlockedCount > 0 || settings.adBlock.enabled)
                _metricPill(
                  p,
                  label: s.desktopAdBlockBlockedMetric,
                  value: '${runtime.adBlockBlockedCount}',
                  color: p.accentCoral,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DesktopSearchCapsule(
                  controller: _searchCtrl,
                  hintText: s.filterConnHint,
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 152,
                child: DesktopSegmentedControl<_ConnectionSortOrder>(
                  items: [
                    (
                      value: _ConnectionSortOrder.newest,
                      label: s.desktopSortNewest,
                    ),
                    (
                      value: _ConnectionSortOrder.traffic,
                      label: s.desktopSortTraffic,
                    ),
                  ],
                  selected: _sortOrder,
                  onSelected: (next) => setState(() => _sortOrder = next),
                ),
              ),
              const SizedBox(width: 10),
              DesktopGlassButton(
                tint: p.accentCoral,
                onPressed: (!runtime.isConnected || connections.isEmpty)
                    ? null
                    : () async {
                        final msg = await controller.closeAllConnections();
                        if (context.mounted) PomeloToast.show(context, msg);
                      },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cancel_outlined, size: 15),
                    const SizedBox(width: 5),
                    Text(s.closeAllBtn),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!runtime.isConnected)
            DesktopEmptyState(
              icon: Icons.hub_outlined,
              title: s.desktopDisconnected,
              description: s.desktopConnectFirstHint,
            )
          else if (filtered.isEmpty)
            DesktopEmptyState(
              icon: Icons.lan_outlined,
              title: s.desktopNoActiveConnections,
            )
          else
            for (final item in filtered) ...[
              _ConnectionRowCard(
                item: item,
                allowLabel: s.adBlockAllowBtn,
                onAllow:
                    (PomeloController.isAdBlockConnection(item) &&
                        item.metadata.host.isNotEmpty &&
                        !_isDomainAllowlisted(
                          item.metadata.host,
                          settings.adBlock.allowlist,
                        ))
                    ? () async {
                        final msg = await controller.addAdBlockAllowlistDomain(
                          item.metadata.host,
                        );
                        if (context.mounted) PomeloToast.show(context, msg);
                      }
                    : null,
                onClose: () async {
                  final msg = await controller.closeConnection(item.id);
                  if (context.mounted) PomeloToast.show(context, msg);
                },
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _metricPill(
    DesktopPalette p, {
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.borderSubtle, width: 0.85),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectionRowCard extends StatelessWidget {
  const _ConnectionRowCard({
    required this.item,
    required this.allowLabel,
    required this.onAllow,
    required this.onClose,
  });

  final ConnectionItem item;
  final String allowLabel;
  final VoidCallback? onAllow;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return DesktopSurfaceCard(
      cornerRadius: 13,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.metadata.displayTarget,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.bgCardSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${item.metadata.network.toUpperCase()} · ${item.metadata.type}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.displayChain,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.accentPrimary,
                        ),
                      ),
                    ),
                    if (item.displayRule.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '· ${item.displayRule}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: p.textMuted),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '↓ ${formatBytes(item.download)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: p.accentMintDark,
                ),
              ),
              Text(
                '↑ ${formatBytes(item.upload)}',
                style: TextStyle(
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: p.accentBlue,
                ),
              ),
            ],
          ),
          if (onAllow != null) ...[
            const SizedBox(width: 10),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onAllow,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentMintBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    allowLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.accentMintDark,
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 10),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onClose,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: p.bgCardSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close_rounded, size: 13, color: p.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

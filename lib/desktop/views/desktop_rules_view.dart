import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/telemetry_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_theme.dart';

class DesktopRulesView extends ConsumerStatefulWidget {
  const DesktopRulesView({super.key, required this.isActivePage});

  final bool isActivePage;

  @override
  ConsumerState<DesktopRulesView> createState() => _DesktopRulesViewState();
}

class _DesktopRulesViewState extends ConsumerState<DesktopRulesView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _loading = false;
  bool _updatingGeo = false;
  List<RuleProviderItem> _providers = const [];
  List<RoutingRuleItem> _rules = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.isActivePage) unawaited(_refresh());
    });
  }

  @override
  void didUpdateWidget(covariant DesktopRulesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActivePage && !oldWidget.isActivePage) {
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final runtime = ref.read(pomeloControllerProvider);
    if (!runtime.isConnected) {
      if (mounted) {
        setState(() {
          _providers = const [];
          _rules = const [];
        });
      }
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final ctrl = ref.read(pomeloControllerProvider.notifier);
      final results = await Future.wait([
        ctrl.fetchRuleProviders(),
        ctrl.fetchRules(),
      ]);
      if (mounted) {
        setState(() {
          _providers = results[0] as List<RuleProviderItem>;
          _rules = results[1] as List<RoutingRuleItem>;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final runtime = ref.watch(pomeloControllerProvider);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);

    ref.listen<bool>(pomeloControllerProvider.select((v) => v.isConnected), (
      prev,
      next,
    ) {
      if (next && prev != true && widget.isActivePage) {
        unawaited(_refresh());
      } else if (!next && mounted) {
        setState(() {
          _providers = const [];
          _rules = const [];
        });
      }
    });

    final needle = _searchQuery.trim().toLowerCase();
    final filteredRules = needle.isEmpty
        ? _rules
        : _rules
              .where(
                (r) =>
                    r.type.toLowerCase().contains(needle) ||
                    r.payload.toLowerCase().contains(needle) ||
                    r.proxy.toLowerCase().contains(needle),
              )
              .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DesktopSearchCapsule(
                  controller: _searchCtrl,
                  hintText: s.searchRulesHint,
                  clearTooltip: s.desktopClearSearchTooltip,
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 10),
              DesktopGlassButton(
                prominent: true,
                onPressed: (!runtime.isConnected || _updatingGeo)
                    ? null
                    : () async {
                        setState(() => _updatingGeo = true);
                        try {
                          final msg = await controller.updateGeoDatabases();
                          if (context.mounted) PomeloToast.show(context, msg);
                          await _refresh();
                        } finally {
                          if (mounted) setState(() => _updatingGeo = false);
                        }
                      },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_updatingGeo)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    else
                      const Icon(Icons.public_rounded, size: 15),
                    const SizedBox(width: 6),
                    Text(s.updateGeoNowTitle),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DesktopGlassButton(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                tooltip: s.desktopRefreshTooltip,
                onPressed: (!runtime.isConnected || _loading)
                    ? null
                    : _refresh,
                child: _loading
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: p.accentPrimary,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!runtime.isConnected)
            DesktopEmptyState(
              icon: Icons.alt_route_rounded,
              title: s.navRules,
              description: s.connectToViewRules,
            )
          else ...[
            if (_providers.isNotEmpty) ...[
              Text(
                s.ruleProvidersTab.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              for (final prov in _providers) ...[
                DesktopSurfaceCard(
                  cornerRadius: 14,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prov.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.ruleProviderMeta(
                                prov.behavior,
                                prov.ruleCount,
                                prov.vehicleType,
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      DesktopGlassButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        tooltip: s.desktopRefreshProviderTooltip,
                        onPressed: () async {
                          final msg = await controller.refreshRuleProvider(
                            prov.name,
                          );
                          if (context.mounted) PomeloToast.show(context, msg);
                          await _refresh();
                        },
                        child: const Icon(Icons.refresh_rounded, size: 15),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Text(
                  s.activeRulesTab.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  '${filteredRules.length} ${s.desktopRulesCountUnit}',
                  style: TextStyle(
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (filteredRules.isEmpty)
              DesktopEmptyState(
                icon: Icons.alt_route_rounded,
                title: s.noMatchingRules,
              )
            else
              for (final rule in filteredRules.take(500)) ...[
                DesktopSurfaceCard(
                  cornerRadius: 11,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentBlueBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          rule.type,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.accentBlue,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          rule.payload.isEmpty ? 'MATCH' : rule.payload,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: DesktopPalette.monoFontFamily,
                            fontFamilyFallback: DesktopPalette.monoFontFallback,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentPrimaryBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          s.localizeGroupName(rule.proxy),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.accentPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
          ],
        ],
      ),
    );
  }
}

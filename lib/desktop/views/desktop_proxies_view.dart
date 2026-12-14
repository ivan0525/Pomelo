import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/proxy_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_destination.dart';
import '../desktop_theme.dart';

enum _ProxySortMode { defaultOrder, latencyAsc }

enum _NodeSelectionVisual {
  none,
  activePrimary,
  activeChainChild,
  standbySelection,
}

class DesktopProxiesView extends ConsumerStatefulWidget {
  const DesktopProxiesView({super.key, required this.onNavigate});

  final ValueChanged<DesktopDestination> onNavigate;

  @override
  ConsumerState<DesktopProxiesView> createState() => _DesktopProxiesViewState();
}

class _DesktopProxiesViewState extends ConsumerState<DesktopProxiesView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _ProxySortMode _sortMode = _ProxySortMode.defaultOrder;
  final Set<String> _collapsedGroups = {};
  bool _isTestingAll = false;
  final Set<String> _testingGroups = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<String> _sortMembers(
    List<String> members,
    Map<String, ProxyNode> proxies,
  ) {
    if (_sortMode != _ProxySortMode.latencyAsc) return members;
    final copy = List<String>.from(members);
    copy.sort((lhs, rhs) {
      final d1 = proxies[lhs]?.latestDelay;
      final d2 = proxies[rhs]?.latestDelay;
      final r1 = (d1 != null && d1 > 0) ? d1 : (d1 == -1 ? 99998 : 99999);
      final r2 = (d2 != null && d2 > 0) ? d2 : (d2 == -1 ? 99998 : 99999);
      if (r1 != r2) return r1.compareTo(r2);
      return lhs.toLowerCase().compareTo(rhs.toLowerCase());
    });
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final runtime = ref.watch(pomeloControllerProvider);
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(pomeloControllerProvider.notifier);
    final s = AppStrings.of(context, settings.locale);

    final activeProfile = profilesState.activeProfile;
    final outbound = runtime.primaryOutbound;
    final primaryGroupName = runtime.primaryGroupName;
    final needle = _searchQuery.trim().toLowerCase();

    final groupOrder = <String>[...runtime.groupOrder];
    if (settings.mode == ProxyMode.global &&
        runtime.proxies.containsKey('GLOBAL') &&
        !groupOrder.contains('GLOBAL')) {
      groupOrder.insert(0, 'GLOBAL');
    }

    final visibleGroups = <({ProxyNode group, List<String> members})>[];
    for (final groupName in groupOrder) {
      final group = runtime.proxies[groupName];
      if (group == null) continue;
      final localizedName = s.localizeGroupName(group.name).toLowerCase();
      final matchesGroup =
          needle.isEmpty ||
          group.name.toLowerCase().contains(needle) ||
          localizedName.contains(needle);
      final filtered = matchesGroup
          ? group.all
          : group.all.where((m) => m.toLowerCase().contains(needle)).toList();
      if (filtered.isEmpty && needle.isNotEmpty) continue;
      visibleGroups.add((
        group: group,
        members: _sortMembers(filtered, runtime.proxies),
      ));
    }

    final flatNodes = <ProxyNode>[];
    if (visibleGroups.isEmpty && activeProfile != null) {
      final raw = runtime.profileNodes[activeProfile.id] ??
          runtime.proxies.values
              .where(PomeloController.isRealLeafNode)
              .toList();
      for (final node in raw) {
        if (needle.isEmpty || node.name.toLowerCase().contains(needle)) {
          flatNodes.add(node);
        }
      }
      if (_sortMode == _ProxySortMode.latencyAsc) {
        flatNodes.sort((a, b) {
          final d1 = a.latestDelay;
          final d2 = b.latestDelay;
          final r1 = (d1 != null && d1 > 0) ? d1 : (d1 == -1 ? 99998 : 99999);
          final r2 = (d2 != null && d2 > 0) ? d2 : (d2 == -1 ? 99998 : 99999);
          if (r1 != r2) return r1.compareTo(r2);
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      }
    }

    final isEmpty = visibleGroups.isEmpty && flatNodes.isEmpty;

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
                  hintText: s.desktopSearchNodesGroups,
                  clearTooltip: s.desktopClearSearchTooltip,
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 244,
                child: DesktopSegmentedControl<_ProxySortMode>(
                  prominentSelection: true,
                  items: [
                    (
                      value: _ProxySortMode.defaultOrder,
                      label: s.desktopSortDefault,
                    ),
                    (
                      value: _ProxySortMode.latencyAsc,
                      label: s.desktopSortLatency,
                    ),
                  ],
                  selected: _sortMode,
                  onSelected: (mode) => setState(() => _sortMode = mode),
                ),
              ),
              const SizedBox(width: 10),
              DesktopGlassButton(
                prominent: true,
                onPressed: (runtime.proxies.isEmpty || _isTestingAll)
                    ? null
                    : () async {
                        setState(() => _isTestingAll = true);
                        try {
                          final msg = await controller.testAllNodesLatency();
                          if (context.mounted) PomeloToast.show(context, msg);
                        } finally {
                          if (mounted) setState(() => _isTestingAll = false);
                        }
                      },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isTestingAll)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    else
                      const Icon(Icons.speed_rounded, size: 15),
                    const SizedBox(width: 6),
                    Text(_isTestingAll ? s.testing : s.desktopTestAll),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DesktopGlassButton(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                tooltip: s.desktopRefreshTooltip,
                onPressed: () async {
                  final msg = await controller.reloadActiveProfile();
                  if (context.mounted) PomeloToast.show(context, msg);
                },
                child: const Icon(Icons.refresh_rounded, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isEmpty)
            DesktopEmptyState(
              icon: Icons.public_rounded,
              title: s.noGroupsEmpty,
              description: activeProfile == null
                  ? s.noProfilesSubtitle
                  : s.noMatchingNodes,
              action: activeProfile == null
                  ? DesktopGlassButton(
                      prominent: true,
                      onPressed: () =>
                          widget.onNavigate(DesktopDestination.profiles),
                      child: Text(s.goImportProfile),
                    )
                  : null,
            )
          else if (visibleGroups.isEmpty)
            _FlatNodesSection(
              nodes: flatNodes,
              activeNodeName: runtime.activeLeafNodeName,
              testingNodes: runtime.testingNodes,
              strings: s,
              onSelect: (nodeName) async {
                if (activeProfile == null) return;
                final msg = await controller.selectSubscriptionNode(
                  activeProfile.id,
                  nodeName,
                );
                if (context.mounted) PomeloToast.show(context, msg);
              },
              onTest: (nodeName) async {
                final msg = await controller.testSingleNodeDelay(nodeName);
                if (context.mounted) PomeloToast.show(context, msg);
              },
            )
          else ...[
            if (outbound != null) ...[
              _ActiveOutboundSummaryBar(
                outbound: outbound,
                leafDelay:
                    runtime.proxies[outbound.nodeName]?.latestDelay ??
                    outbound.delay,
                strings: s,
              ),
              const SizedBox(height: 14),
            ],
            for (final entry in visibleGroups) ...[
              _ProxyGroupSectionCard(
                group: entry.group,
                memberNames: entry.members,
                proxies: runtime.proxies,
                outbound: outbound,
                primaryGroupName: primaryGroupName,
                isConnected: runtime.isConnected,
                isCollapsed: _collapsedGroups.contains(entry.group.name),
                isTestingGroup: _testingGroups.contains(entry.group.name),
                testingNodes: runtime.testingNodes,
                strings: s,
                onToggleCollapse: () {
                  setState(() {
                    if (!_collapsedGroups.remove(entry.group.name)) {
                      _collapsedGroups.add(entry.group.name);
                    }
                  });
                },
                onUnfix: () async {
                  final msg = await controller.unfixGroup(entry.group.name);
                  if (context.mounted) PomeloToast.show(context, msg);
                },
                onTestGroup: () async {
                  setState(() => _testingGroups.add(entry.group.name));
                  try {
                    final msg = await controller.testGroupLatency(
                      entry.group.name,
                    );
                    if (context.mounted) PomeloToast.show(context, msg);
                  } finally {
                    if (mounted) {
                      setState(() => _testingGroups.remove(entry.group.name));
                    }
                  }
                },
                onSelectMember: (memberName) async {
                  final msg = await controller.selectNode(
                    entry.group.name,
                    memberName,
                  );
                  if (context.mounted) PomeloToast.show(context, msg);
                },
                onTestMember: (memberName) async {
                  final msg = await controller.testSingleNodeDelay(memberName);
                  if (context.mounted) PomeloToast.show(context, msg);
                },
              ),
              const SizedBox(height: 14),
            ],
          ],
          if (profilesState.profiles.length > 1) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final prof in profilesState.profiles)
                  DesktopGlassButton(
                    prominent: prof.id == profilesState.activeProfileId,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    onPressed: prof.id == profilesState.activeProfileId
                        ? null
                        : () async {
                            await ref
                                .read(profilesProvider.notifier)
                                .activate(prof.id);
                            final msg = await controller.reloadActiveProfile();
                            if (context.mounted) PomeloToast.show(context, msg);
                          },
                    child: Text(
                      '${prof.name} (${prof.nodeCount})',
                      style: TextStyle(
                        fontSize: 12,
                        color: prof.id == profilesState.activeProfileId
                            ? Colors.white
                            : p.textSecondary,
                      ),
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

class _ActiveOutboundSummaryBar extends StatelessWidget {
  const _ActiveOutboundSummaryBar({
    required this.outbound,
    required this.leafDelay,
    required this.strings,
  });

  final ResolvedOutbound outbound;
  final int? leafDelay;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final chainDisplay = [
      ...outbound.chain.map(strings.localizeGroupName),
      outbound.nodeName,
    ].join(' › ');

    return DesktopSurfaceCard(
      cornerRadius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: p.accentPrimary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            strings.activeOutbound,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              chainDisplay,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
          ),
          if (leafDelay != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: p.bgCardSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: p.delayColor(leafDelay),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    leafDelay! > 0 ? '$leafDelay ms' : strings.timeout,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.delayColor(leafDelay),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FlatNodesSection extends StatelessWidget {
  const _FlatNodesSection({
    required this.nodes,
    required this.activeNodeName,
    required this.testingNodes,
    required this.strings,
    required this.onSelect,
    required this.onTest,
  });

  final List<ProxyNode> nodes;
  final String? activeNodeName;
  final Set<String> testingNodes;
  final AppStrings strings;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onTest;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return DesktopSurfaceCard(
      cornerRadius: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                strings.desktopFlatNodesHeader,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: p.bgCardSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${nodes.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ResponsiveNodeGrid(
            itemCount: nodes.length,
            itemBuilder: (context, idx) {
              final node = nodes[idx];
              return _DesktopProxyNodeCard(
                node: node,
                selectionVisual: node.name == activeNodeName
                    ? _NodeSelectionVisual.activePrimary
                    : _NodeSelectionVisual.none,
                isTesting: testingNodes.contains(node.name),
                canTest: node.name.toUpperCase() != 'REJECT',
                strings: strings,
                onSelect: () => onSelect(node.name),
                onTest: () => onTest(node.name),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ProxyGroupSectionCard extends StatelessWidget {
  const _ProxyGroupSectionCard({
    required this.group,
    required this.memberNames,
    required this.proxies,
    required this.outbound,
    required this.primaryGroupName,
    required this.isConnected,
    required this.isCollapsed,
    required this.isTestingGroup,
    required this.testingNodes,
    required this.strings,
    required this.onToggleCollapse,
    required this.onUnfix,
    required this.onTestGroup,
    required this.onSelectMember,
    required this.onTestMember,
  });

  final ProxyNode group;
  final List<String> memberNames;
  final Map<String, ProxyNode> proxies;
  final ResolvedOutbound? outbound;
  final String? primaryGroupName;
  final bool isConnected;
  final bool isCollapsed;
  final bool isTestingGroup;
  final Set<String> testingNodes;
  final AppStrings strings;
  final VoidCallback onToggleCollapse;
  final VoidCallback onUnfix;
  final VoidCallback onTestGroup;
  final ValueChanged<String> onSelectMember;
  final ValueChanged<String> onTestMember;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final activeNow = group.now;
    final activeDelay = activeNow != null
        ? proxies[activeNow]?.latestDelay
        : null;
    final isAutoGroup =
        group.groupType == ProxyGroupType.urlTest ||
        group.groupType == ProxyGroupType.fallback;
    final isFixed = (group.fixed ?? '').isNotEmpty;
    final isPrimary = group.name == primaryGroupName;
    final isOnChain =
        isPrimary || (outbound?.chain.contains(group.name) ?? false);

    final pillDotColor = isPrimary
        ? p.accentPrimary
        : (isOnChain ? p.accentMint : p.textMuted);
    final pillTextColor = isPrimary
        ? p.accentPrimary
        : (isOnChain ? p.accentMintDark : p.textSecondary);
    final pillFillColor = isPrimary
        ? p.accentPrimaryBg
        : (isOnChain ? p.accentMintBg : p.bgCardSoft);

    return DesktopSurfaceCard(
      cornerRadius: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleCollapse,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCollapsed
                            ? Icons.chevron_right_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: p.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        strings.localizeGroupName(group.name),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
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
                          '${memberNames.length}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentBlueBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          group.groupType.description(strings.isEn),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.accentBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (activeNow != null && activeNow.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: pillFillColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: pillDotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          strings.localizeGroupName(activeNow),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: pillTextColor,
                          ),
                        ),
                      ),
                      if (activeDelay != null && activeDelay > 0) ...[
                        const SizedBox(width: 6),
                        Text(
                          '$activeDelay ms',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: p.delayColor(activeDelay),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (isAutoGroup && isFixed && isConnected) ...[
                DesktopGlassButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  onPressed: onUnfix,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.undo_rounded, size: 13),
                      const SizedBox(width: 4),
                      Text(
                        strings.restoreAuto,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
              DesktopGlassButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                onPressed: (memberNames.isEmpty || isTestingGroup)
                    ? null
                    : onTestGroup,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTestingGroup)
                      SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: p.accentPrimary,
                        ),
                      )
                    else
                      const Icon(Icons.show_chart_rounded, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      strings.desktopTestGroup,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isCollapsed) ...[
            const SizedBox(height: 14),
            _ResponsiveNodeGrid(
              itemCount: memberNames.length,
              itemBuilder: (context, idx) {
                final memberName = memberNames[idx];
                final node =
                    proxies[memberName] ??
                    ProxyNode(name: memberName, type: 'Unknown');
                _NodeSelectionVisual visual = _NodeSelectionVisual.none;
                if (group.now == memberName) {
                  if (isPrimary) {
                    visual = _NodeSelectionVisual.activePrimary;
                  } else if (isOnChain) {
                    visual = _NodeSelectionVisual.activeChainChild;
                  } else {
                    visual = _NodeSelectionVisual.standbySelection;
                  }
                }
                return _DesktopProxyNodeCard(
                  node: node,
                  selectionVisual: visual,
                  isTesting: testingNodes.contains(memberName),
                  canTest: node.name.toUpperCase() != 'REJECT',
                  strings: strings,
                  onSelect: () => onSelectMember(memberName),
                  onTest: () => onTestMember(memberName),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ResponsiveNodeGrid extends StatelessWidget {
  const _ResponsiveNodeGrid({
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / 240).floor().clamp(2, 4);
        const spacing = 12.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: 10,
          children: List.generate(
            itemCount,
            (i) => SizedBox(width: itemWidth, child: itemBuilder(context, i)),
          ),
        );
      },
    );
  }
}

class _DesktopProxyNodeCard extends StatefulWidget {
  const _DesktopProxyNodeCard({
    required this.node,
    required this.selectionVisual,
    required this.isTesting,
    required this.canTest,
    required this.strings,
    required this.onSelect,
    required this.onTest,
  });

  final ProxyNode node;
  final _NodeSelectionVisual selectionVisual;
  final bool isTesting;
  final bool canTest;
  final AppStrings strings;
  final VoidCallback onSelect;
  final VoidCallback onTest;

  @override
  State<_DesktopProxyNodeCard> createState() => _DesktopProxyNodeCardState();
}

class _DesktopProxyNodeCardState extends State<_DesktopProxyNodeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final proto = p.protocolColors(widget.node.shortProtocolTag);
    final delay = widget.node.latestDelay;
    final isPrimary =
        widget.selectionVisual == _NodeSelectionVisual.activePrimary;

    Color fill;
    Color border;
    double borderWidth;
    switch (widget.selectionVisual) {
      case _NodeSelectionVisual.activePrimary:
        fill = p.accentPrimary.withValues(alpha: p.isDark ? 0.18 : 0.11);
        border = p.accentPrimary.withValues(alpha: 0.78);
        borderWidth = 1.5;
      case _NodeSelectionVisual.activeChainChild:
        fill = _hovered ? p.bgCardHover : p.accentMint.withValues(alpha: 0.09);
        border = p.accentMint.withValues(alpha: 0.45);
        borderWidth = 1.0;
      case _NodeSelectionVisual.standbySelection:
        fill = _hovered ? p.bgCardHover : p.bgCardSoft;
        border = p.textMuted.withValues(alpha: 0.35);
        borderWidth = 1.0;
      case _NodeSelectionVisual.none:
        fill = _hovered ? p.bgCardHover : p.bgCardSoft;
        border = p.borderSubtle;
        borderWidth = 0.85;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: border, width: borderWidth),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.node.isGroup
                          ? widget.strings.localizeGroupName(widget.node.name)
                          : widget.node.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isPrimary
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  switch (widget.selectionVisual) {
                    _NodeSelectionVisual.activePrimary => Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: p.accentPrimary,
                    ),
                    _NodeSelectionVisual.activeChainChild => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: p.accentMint,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.strings.desktopActiveChainInUse,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.accentMintDark,
                          ),
                        ),
                      ],
                    ),
                    _NodeSelectionVisual.standbySelection => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: p.textMuted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.strings.desktopStandbySelected,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    _NodeSelectionVisual.none => const SizedBox.shrink(),
                  },
                ],
              ),
              const SizedBox(height: 3),
              Text(
                widget.node.type,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.textSecondary),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: proto.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.node.shortProtocolTag,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: proto.fg,
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: (!widget.canTest || widget.isTesting)
                        ? null
                        : widget.onTest,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _hovered
                            ? p.bgCardHover.withValues(alpha: 0.8)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.isTesting)
                            SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.6,
                                color: p.accentPrimary,
                              ),
                            )
                          else ...[
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: p.delayColor(delay),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              delay == null
                                  ? '—'
                                  : (delay > 0
                                        ? '$delay ms'
                                        : widget.strings.timeout),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: p.delayColor(delay),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

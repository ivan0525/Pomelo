import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/proxy_models.dart';
import '../l10n/app_strings.dart';
import '../state/pomelo_providers.dart';
import '../theme/pomelo_theme.dart';
import '../widgets/pomelo_widgets.dart';

class ProxiesPage extends ConsumerStatefulWidget {
  const ProxiesPage({super.key});

  @override
  ConsumerState<ProxiesPage> createState() => _ProxiesPageState();
}

class _ProxiesPageState extends ConsumerState<ProxiesPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _sortByLatency = false;
  bool _hideTimeout = false;
  String? _selectedProfileFilterId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final runtime = ref.watch(pomeloControllerProvider);
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);
    final controller = ref.read(pomeloControllerProvider.notifier);

    final profiles = profilesState.profiles;
    final activeProfileId = profilesState.activeProfileId;
    final activeProfile = profilesState.activeProfile;
    final activeNodeName = runtime.activeLeafNodeName;

    if (_selectedProfileFilterId != null &&
        !profiles.any((p) => p.id == _selectedProfileFilterId)) {
      _selectedProfileFilterId = null;
    }

    final query = _searchQuery.toLowerCase();

    List<ProxyNode> resolveProfileNodes(String profileId) {
      final isActiveProfile = profileId == activeProfileId;
      var rawNodes = runtime.profileNodes[profileId] ?? const <ProxyNode>[];
      if (isActiveProfile && rawNodes.isEmpty) {
        rawNodes = runtime.proxies.values
            .where(PomeloController.isRealLeafNode)
            .toList();
      }
      return rawNodes.map((node) {
        if (isActiveProfile) {
          final live = runtime.proxies[node.name];
          if (live != null && live.history.isNotEmpty) {
            return node.copyWith(history: live.history);
          }
        }
        return node;
      }).toList();
    }

    final activeNode = activeNodeName != null && activeProfile != null
        ? resolveProfileNodes(
            activeProfile.id,
          ).where((n) => n.name == activeNodeName).firstOrNull ??
              runtime.proxies[activeNodeName]
        : null;
    final isTestingActiveNode =
        activeNodeName != null &&
        (runtime.testingNodes.contains(activeNodeName) ||
            (activeProfile != null &&
                runtime.testingNodes.contains(
                  '${activeProfile.id}::$activeNodeName',
                )));

    final visibleProfiles = _selectedProfileFilterId == null
        ? profiles
        : profiles.where((p) => p.id == _selectedProfileFilterId).toList();

    var totalNodesCount = 0;
    var onlineNodesCount = 0;
    for (final p in profiles) {
      final list = resolveProfileNodes(p.id);
      totalNodesCount += list.length;
      for (final n in list) {
        final d = n.latestDelay;
        if (d != null && d > 0) onlineNodesCount++;
      }
    }

    final chipFilterItems = <Widget>[
      if (profiles.length > 1) ...[
        _FilterChipPill(
          label: s.allFilter,
          selected: _selectedProfileFilterId == null,
          onTap: () => setState(() => _selectedProfileFilterId = null),
        ),
        for (final p in profiles)
          _FilterChipPill(
            label: p.name,
            selected: _selectedProfileFilterId == p.id,
            onTap: () => setState(() {
              _selectedProfileFilterId =
                  _selectedProfileFilterId == p.id ? null : p.id;
            }),
          ),
        Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          color: c.borderSubtle,
        ),
      ],
      _FilterChipPill(
        icon: Icons.bolt_rounded,
        label: s.isEn ? 'Lowest ping' : '延迟优先',
        selected: _sortByLatency,
        onTap: () {
          setState(() => _sortByLatency = !_sortByLatency);
          PomeloToast.show(
            context,
            _sortByLatency ? s.sortByLatencyOn : s.sortByDefault,
          );
        },
      ),
      _FilterChipPill(
        icon: Icons.visibility_off_outlined,
        label: s.isEn ? 'Hide timeout' : '隐藏超时',
        selected: _hideTimeout,
        onTap: () {
          setState(() => _hideTimeout = !_hideTimeout);
          PomeloToast.show(
            context,
            _hideTimeout ? s.hideTimeoutOn : s.hideTimeoutOff,
          );
        },
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.proxiesTitle,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: c.textPrimary,
                      ),
                    ),
                    if (profiles.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        s.isEn
                            ? '$onlineNodesCount / $totalNodesCount reachable'
                            : '$onlineNodesCount / $totalNodesCount 可用',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (profiles.isNotEmpty)
                PomeloPillButton(
                  label: s.testAll,
                  backgroundColor: c.accentPrimaryBg,
                  foregroundColor: c.accentPrimaryText,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  onTap: () async {
                    PomeloToast.show(context, s.testingAllToast);
                    final msg = await controller.testAllProfilesConnectivity();
                    if (context.mounted) {
                      PomeloToast.show(context, msg);
                    }
                  },
                ),
            ],
          ),
        ),
        if (profiles.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PomeloLeadingIcon(
                      icon: Icons.hub_outlined,
                      size: 64,
                      iconSize: 30,
                      color: c.accentPrimary,
                      backgroundColor: c.accentPrimaryBg,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      s.noGroupsEmpty,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    PomeloPrimaryButton(
                      icon: Icons.add_rounded,
                      label: s.goImportProfile,
                      onTap: () =>
                          ref.read(activeTabProvider.notifier).state = 2,
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.bgCard,
                borderRadius: BorderRadius.circular(999),
                border: c.isDark
                    ? Border.all(color: c.borderSubtle, width: 0.8)
                    : null,
                boxShadow: pomeloCardShadows(c, blur: 16, offsetY: 4),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                style: TextStyle(fontSize: 14, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: s.isEn
                      ? 'Search node, region, or protocol...'
                      : '搜索节点、地区或协议...',
                  filled: false,
                  prefixIcon: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: c.textMuted,
                    ),
                  ),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: c.textMuted,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: chipFilterItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => chipFilterItems[i],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                20,
                2,
                20,
                20 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              children: [
                if (activeNode != null &&
                    activeProfile != null &&
                    query.isEmpty) ...[
                  _ActiveSpotlightCard(
                    node: activeNode,
                    profileName: activeProfile.name,
                    isConnected: runtime.isConnected,
                    isTesting: isTestingActiveNode,
                    isEn: s.isEn,
                    onTest: () async {
                      final msg = await controller.testSingleNodeDelay(
                        activeNode.name,
                      );
                      if (context.mounted) PomeloToast.show(context, msg);
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                for (var idx = 0; idx < visibleProfiles.length; idx++) ...[
                  () {
                    final profile = visibleProfiles[idx];
                    final isActiveProfile = profile.id == activeProfileId;
                    final nodes = resolveProfileNodes(profile.id);
                    var filtered = query.isEmpty
                        ? List<ProxyNode>.from(nodes)
                        : nodes
                              .where(
                                (n) =>
                                    n.name.toLowerCase().contains(query) ||
                                    n.shortProtocolTag.toLowerCase().contains(
                                      query,
                                    ) ||
                                    _inferRegionCode(n.name)
                                            ?.toLowerCase()
                                            .contains(query) ==
                                        true,
                              )
                              .toList();

                    if (_hideTimeout) {
                      filtered = filtered.where((n) {
                        if (isActiveProfile && n.name == activeNodeName) {
                          return true;
                        }
                        final d = n.latestDelay;
                        return d == null || d > 0;
                      }).toList();
                    }

                    if (_sortByLatency) {
                      int rank(ProxyNode n) {
                        final d = n.latestDelay;
                        if (d != null && d > 0) return d;
                        if (d == null) return 1000000;
                        return 2000000;
                      }

                      filtered.sort((a, b) => rank(a).compareTo(rank(b)));
                    }

                    if (query.isNotEmpty && filtered.isEmpty) {
                      return const SizedBox.shrink();
                    }

                    final isTestingProfile =
                        nodes.isNotEmpty &&
                        nodes.any(
                          (n) => runtime.testingNodes.contains(
                            '${profile.id}::${n.name}',
                          ),
                        );

                    return _GroupedNodeCard(
                      profileId: profile.id,
                      profileName: profile.name,
                      nodes: filtered,
                      totalCount: nodes.length,
                      testingNodes: runtime.testingNodes,
                      activeNodeName: isActiveProfile ? activeNodeName : null,
                      isActiveProfile: isActiveProfile,
                      isTestingProfile: isTestingProfile,
                      hideTimeoutActive: _hideTimeout,
                      strings: s,
                      onTestProfile: nodes.isEmpty
                          ? null
                          : () async {
                              PomeloToast.show(
                                context,
                                s.testingProfileToast(profile.name),
                              );
                              final msg = await controller
                                  .testProfileConnectivity(profile.id);
                              if (context.mounted) {
                                PomeloToast.show(context, msg);
                              }
                            },
                      onSelectNode: (nodeName) async {
                        final msg = await controller.selectSubscriptionNode(
                          profile.id,
                          nodeName,
                        );
                        if (context.mounted) PomeloToast.show(context, msg);
                      },
                    );
                  }(),
                  if (idx < visibleProfiles.length - 1)
                    const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final bg = selected
        ? (c.isDark ? c.textPrimary : const Color(0xFF171923))
        : c.bgCard;
    final fg = selected
        ? (c.isDark ? const Color(0xFF0F1115) : Colors.white)
        : c.textSecondary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(
                    color: c.isDark ? c.borderSubtle : const Color(0xFFE7E9F0),
                    width: 0.9,
                  ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveSpotlightCard extends StatelessWidget {
  const _ActiveSpotlightCard({
    required this.node,
    required this.profileName,
    required this.isConnected,
    required this.isTesting,
    required this.isEn,
    required this.onTest,
  });

  final ProxyNode node;
  final String profileName;
  final bool isConnected;
  final bool isTesting;
  final bool isEn;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final parts = node.name.split('·');
    final title = parts.first.trim();
    final region = _inferRegionCode(node.name);
    final accent = isConnected ? c.accentMint : c.accentPrimary;

    return PomeloCard(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 14),
      borderColor: accent.withValues(alpha: isConnected ? 0.36 : 0.25),
      borderWidth: 1.2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isEn ? 'Current Route' : '当前线路',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isConnected ? c.accentMintDark : c.accentPrimaryText,
                ),
              ),
              const SizedBox(width: 8),
              ProtoTag(tag: node.shortProtocolTag),
              const Spacer(),
              GestureDetector(
                onTap: isTesting ? null : onTest,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: c.bgCardSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isTesting)
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.7,
                            color: c.accentPrimary,
                          ),
                        )
                      else
                        Icon(
                          Icons.speed_rounded,
                          size: 13,
                          color: c.textSecondary,
                        ),
                      const SizedBox(width: 4),
                      Text(
                        isEn ? 'Ping' : '测速',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _RegionBadge(code: region, highlighted: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _SignalBars(delayMs: node.latestDelay, testing: isTesting),
                  const SizedBox(height: 4),
                  Text(
                    _formatDelayCompact(node.latestDelay, isTesting, isEn),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _delayColor(c, node.latestDelay, isTesting),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupedNodeCard extends StatelessWidget {
  const _GroupedNodeCard({
    required this.profileId,
    required this.profileName,
    required this.nodes,
    required this.totalCount,
    required this.testingNodes,
    required this.activeNodeName,
    required this.isActiveProfile,
    required this.isTestingProfile,
    required this.hideTimeoutActive,
    required this.strings,
    required this.onTestProfile,
    required this.onSelectNode,
  });

  final String profileId;
  final String profileName;
  final List<ProxyNode> nodes;
  final int totalCount;
  final Set<String> testingNodes;
  final String? activeNodeName;
  final bool isActiveProfile;
  final bool isTestingProfile;
  final bool hideTimeoutActive;
  final AppStrings strings;
  final VoidCallback? onTestProfile;
  final ValueChanged<String> onSelectNode;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 2, 8),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        profileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$totalCount',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (onTestProfile != null)
                GestureDetector(
                  onTap: isTestingProfile ? null : onTestProfile,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: isTestingProfile
                        ? SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.7,
                              color: c.accentPrimary,
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.speed_rounded,
                                size: 14,
                                color: c.accentPrimaryText,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                strings.isEn ? 'Test' : '测速',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: c.accentPrimaryText,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
            ],
          ),
        ),
        PomeloCard(
          borderRadius: 22,
          padding: EdgeInsets.zero,
          child: nodes.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 22,
                  ),
                  child: Center(
                    child: Text(
                      totalCount > 0 && hideTimeoutActive
                          ? strings.noMatchingNodes
                          : strings.providerNodesPending,
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < nodes.length; i++) ...[
                      () {
                        final node = nodes[i];
                        final isSelected =
                            isActiveProfile && node.name == activeNodeName;
                        final isTesting = testingNodes.contains(
                          '$profileId::${node.name}',
                        );
                        final parts = node.name.split('·');
                        final title = parts.first.trim();
                        final subtitle = parts.length > 1
                            ? parts.sublist(1).join('·').trim()
                            : null;

                        return _NodeListRow(
                          title: title,
                          subtitle: subtitle,
                          regionCode: _inferRegionCode(node.name),
                          protocolTag: node.shortProtocolTag,
                          delayMs: node.latestDelay,
                          isSelected: isSelected,
                          isTesting: isTesting,
                          isEn: strings.isEn,
                          onTap: () => onSelectNode(node.name),
                        );
                      }(),
                      if (i < nodes.length - 1)
                        Divider(
                          height: 1,
                          thickness: 0.75,
                          indent: 66,
                          endIndent: 16,
                          color: c.separator,
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _NodeListRow extends StatelessWidget {
  const _NodeListRow({
    required this.title,
    required this.subtitle,
    required this.regionCode,
    required this.protocolTag,
    required this.delayMs,
    required this.isSelected,
    required this.isTesting,
    required this.isEn,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? regionCode;
  final String protocolTag;
  final int? delayMs;
  final bool isSelected;
  final bool isTesting;
  final bool isEn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Material(
      color: isSelected
          ? c.accentPrimaryBg.withValues(alpha: c.isDark ? 0.55 : 0.65)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _RegionBadge(code: regionCode, highlighted: isSelected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        ProtoTag(tag: protocolTag),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _SignalBars(delayMs: delayMs, testing: isTesting),
                  const SizedBox(height: 3),
                  Text(
                    _formatDelayCompact(delayMs, isTesting, isEn),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _delayColor(c, delayMs, isTesting),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: isSelected
                    ? c.accentPrimary
                    : c.textMuted.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegionBadge extends StatelessWidget {
  const _RegionBadge({required this.code, required this.highlighted});

  final String? code;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: highlighted ? c.accentPrimary : c.bgCardSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: code != null
          ? Text(
              code!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
                color: highlighted ? Colors.white : c.textPrimary,
              ),
            )
          : Icon(
              Icons.public_rounded,
              size: 18,
              color: highlighted ? Colors.white : c.textSecondary,
            ),
    );
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.delayMs, required this.testing});

  final int? delayMs;
  final bool testing;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final activeColor = _delayColor(c, delayMs, testing);
    final int activeBars;
    if (testing || delayMs == null || delayMs! < 0) {
      activeBars = 0;
    } else if (delayMs! <= 80) {
      activeBars = 4;
    } else if (delayMs! <= 150) {
      activeBars = 3;
    } else if (delayMs! <= 300) {
      activeBars = 2;
    } else {
      activeBars = 1;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Container(
            width: 3,
            height: 5.0 + i * 2.5,
            decoration: BoxDecoration(
              color: i < activeBars
                  ? activeColor
                  : c.textMuted.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          if (i < 3) const SizedBox(width: 2),
        ],
      ],
    );
  }
}

Color _delayColor(PomeloColors c, int? delayMs, bool testing) {
  if (testing || delayMs == null) return c.textMuted;
  if (delayMs < 0) return c.accentCoral;
  if (delayMs > 120) return c.accentYellowText;
  return c.accentMintDark;
}

String _formatDelayCompact(int? delayMs, bool testing, bool isEn) {
  if (testing) return isEn ? '...' : '测速';
  if (delayMs == null) return '--';
  if (delayMs < 0) return isEn ? 'Timeout' : '超时';
  return '$delayMs ms';
}

String? _inferRegionCode(String name) {
  final upper = name.toUpperCase();
  const patterns = <(List<String>, String)>[
    (['香港', 'HONG KONG', '🇭🇰', ' HK', 'HK-', 'HK_'], 'HK'),
    (['日本', '东京', '大阪', 'JAPAN', 'TOKYO', 'OSAKA', '🇯🇵', ' JP', 'JP-', 'JP_'], 'JP'),
    (['新加坡', '狮城', 'SINGAPORE', '🇸🇬', ' SG', 'SG-', 'SG_'], 'SG'),
    (['台湾', '台北', 'TAIWAN', 'TAIPEI', '🇹🇼', ' TW', 'TW-', 'TW_'], 'TW'),
    (['美国', '洛杉矶', '硅谷', '西雅图', 'UNITED STATES', 'USA', 'US ', 'US-', 'US_', '🇺🇸'], 'US'),
    (['韩国', '首尔', 'KOREA', 'SEOUL', '🇰🇷', ' KR', 'KR-', 'KR_'], 'KR'),
    (['英国', '伦敦', 'UNITED KINGDOM', 'LONDON', '🇬🇧', ' UK', 'UK-', 'UK_'], 'UK'),
    (['德国', '法兰克福', 'GERMANY', 'FRANKFURT', '🇩🇪', ' DE', 'DE-', 'DE_'], 'DE'),
    (['法国', '巴黎', 'FRANCE', 'PARIS', '🇫🇷', ' FR', 'FR-', 'FR_'], 'FR'),
    (['荷兰', '阿姆斯特丹', 'NETHERLANDS', '🇳🇱', ' NL', 'NL-', 'NL_'], 'NL'),
    (['加拿大', '多伦多', 'CANADA', '🇨🇦', ' CA', 'CA-', 'CA_'], 'CA'),
    (['澳大利亚', '澳洲', '悉尼', 'AUSTRALIA', 'SYDNEY', '🇦🇺', ' AU', 'AU-', 'AU_'], 'AU'),
    (['俄罗斯', 'RUSSIA', '🇷🇺', ' RU', 'RU-'], 'RU'),
    (['印度', 'INDIA', '🇮🇳', ' IN', 'IN-'], 'IN'),
  ];
  for (final (keys, code) in patterns) {
    for (final k in keys) {
      if (upper.contains(k)) return code;
    }
  }
  return null;
}

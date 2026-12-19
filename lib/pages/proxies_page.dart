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
  String _searchQuery = '';
  bool _showSearch = false;
  bool _sortByLatency = false;
  bool _hideTimeout = false;
  final Set<String> _expandedProfileIds = {};
  List<String> _lastProfileIds = const [];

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
    final activeNodeName = runtime.activeLeafNodeName;
    final profileIds = profiles.map((p) => p.id).toList();

    // Default-expand only the active profile when the list of profiles changes,
    // keeping all subscription cards freely collapsible.
    final profilesChanged =
        profileIds.length != _lastProfileIds.length ||
        !List.generate(
          profileIds.length,
          (i) => profileIds[i] == _lastProfileIds[i],
        ).every((eq) => eq);
    if (profilesChanged) {
      _lastProfileIds = List<String>.from(profileIds);
      _expandedProfileIds.retainAll(profileIds);
      if (profileIds.isNotEmpty && _expandedProfileIds.isEmpty) {
        _expandedProfileIds.add(activeProfileId ?? profileIds.first);
      }
    }

    final query = _searchQuery.toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top header bar
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.proxiesTitle,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: c.textPrimary,
                  ),
                ),
                Row(
                  children: [
                    _SmallHeaderIcon(
                      icon: _hideTimeout
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      active: _hideTimeout,
                      onTap: () {
                        setState(() => _hideTimeout = !_hideTimeout);
                        PomeloToast.show(
                          context,
                          _hideTimeout ? s.hideTimeoutOn : s.hideTimeoutOff,
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    _SmallHeaderIcon(
                      icon: Icons.sort_rounded,
                      active: _sortByLatency,
                      onTap: () {
                        setState(() => _sortByLatency = !_sortByLatency);
                        PomeloToast.show(
                          context,
                          _sortByLatency ? s.sortByLatencyOn : s.sortByDefault,
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    _SmallHeaderIcon(
                      icon: _showSearch
                          ? Icons.search_off_rounded
                          : Icons.search_rounded,
                      active: _showSearch || _searchQuery.isNotEmpty,
                      onTap: () {
                        setState(() {
                          _showSearch = !_showSearch;
                          if (!_showSearch) _searchQuery = '';
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    PomeloPillButton(
                      label: s.testAll,
                      onTap: profiles.isEmpty
                          ? null
                          : () async {
                              PomeloToast.show(context, s.testingAllToast);
                              final msg = await controller
                                  .testAllProfilesConnectivity();
                              if (context.mounted) {
                                PomeloToast.show(context, msg);
                              }
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        if (_showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              style: TextStyle(fontSize: 13, color: c.textPrimary),
              decoration: InputDecoration(
                hintText: s.searchNodesHint,
                hintStyle: TextStyle(fontSize: 13, color: c.textMuted),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: c.textMuted,
                ),
                filled: true,
                fillColor: c.bgCard,
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.borderSubtle),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.accentPrimary, width: 1.4),
                ),
              ),
            ),
          ),

        if (profiles.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.noGroupsEmpty,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  PomeloPillButton(
                    label: s.goImportProfile,
                    onTap: () => ref.read(activeTabProvider.notifier).state = 2,
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                18,
                2,
                18,
                112 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final profile = profiles[index];
                final isActiveProfile = profile.id == activeProfileId;

                var rawNodes =
                    runtime.profileNodes[profile.id] ?? const <ProxyNode>[];
                if (isActiveProfile && rawNodes.isEmpty) {
                  rawNodes = runtime.proxies.values
                      .where(PomeloController.isRealLeafNode)
                      .toList();
                }

                final nodes = rawNodes.map((node) {
                  if (isActiveProfile) {
                    final live = runtime.proxies[node.name];
                    if (live != null && live.history.isNotEmpty) {
                      return node.copyWith(history: live.history);
                    }
                  }
                  return node;
                }).toList();

                var visibleNodes = query.isEmpty
                    ? List<ProxyNode>.from(nodes)
                    : nodes
                          .where((n) => n.name.toLowerCase().contains(query))
                          .toList();

                if (_hideTimeout) {
                  visibleNodes = visibleNodes.where((n) {
                    if (isActiveProfile && n.name == activeNodeName) {
                      return true;
                    }
                    final d = n.latestDelay;
                    return d == null || d > 0;
                  }).toList();
                }

                if (_sortByLatency) {
                  int latencyRank(ProxyNode n) {
                    final d = n.latestDelay;
                    if (d != null && d > 0) return d;
                    if (d == null) return 1000000;
                    return 2000000;
                  }

                  visibleNodes.sort(
                    (a, b) => latencyRank(a).compareTo(latencyRank(b)),
                  );
                }

                // When searching, hide subscriptions with zero matches and auto-expand matching ones
                if (query.isNotEmpty && visibleNodes.isEmpty) {
                  return const SizedBox.shrink();
                }

                final isExpanded =
                    query.isNotEmpty ||
                    _expandedProfileIds.contains(profile.id);
                final selectedDelay = isActiveProfile && activeNodeName != null
                    ? nodes
                          .where((n) => n.name == activeNodeName)
                          .firstOrNull
                          ?.latestDelay
                    : null;
                final isTestingProfile =
                    nodes.isNotEmpty &&
                    nodes.any(
                      (n) => runtime.testingNodes.contains(
                        '${profile.id}::${n.name}',
                      ),
                    );

                return _SubscriptionNodesCard(
                  profileId: profile.id,
                  profileName: profile.name,
                  nodes: visibleNodes,
                  totalCount: nodes.length,
                  testingNodes: runtime.testingNodes,
                  activeNodeName: isActiveProfile ? activeNodeName : null,
                  activeNodeDelay: selectedDelay,
                  isExpanded: isExpanded,
                  isActiveProfile: isActiveProfile,
                  isTestingProfile: isTestingProfile,
                  hideTimeoutActive: _hideTimeout,
                  strings: s,
                  onToggleExpand: () {
                    setState(() {
                      if (!_expandedProfileIds.remove(profile.id)) {
                        _expandedProfileIds.add(profile.id);
                      }
                    });
                  },
                  onTestProfile: nodes.isEmpty
                      ? null
                      : () async {
                          PomeloToast.show(
                            context,
                            s.testingProfileToast(profile.name),
                          );
                          final msg = await controller.testProfileConnectivity(
                            profile.id,
                          );
                          if (context.mounted) PomeloToast.show(context, msg);
                        },
                  onSelectNode: (nodeName) async {
                    final msg = await controller.selectSubscriptionNode(
                      profile.id,
                      nodeName,
                    );
                    if (context.mounted) PomeloToast.show(context, msg);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

class _SubscriptionNodesCard extends StatelessWidget {
  const _SubscriptionNodesCard({
    required this.profileId,
    required this.profileName,
    required this.nodes,
    required this.totalCount,
    required this.testingNodes,
    required this.activeNodeName,
    required this.activeNodeDelay,
    required this.isExpanded,
    required this.isActiveProfile,
    required this.isTestingProfile,
    required this.hideTimeoutActive,
    required this.strings,
    required this.onToggleExpand,
    required this.onTestProfile,
    required this.onSelectNode,
  });

  final String profileId;
  final String profileName;
  final List<ProxyNode> nodes;
  final int totalCount;
  final Set<String> testingNodes;
  final String? activeNodeName;
  final int? activeNodeDelay;
  final bool isExpanded;
  final bool isActiveProfile;
  final bool isTestingProfile;
  final bool hideTimeoutActive;
  final AppStrings strings;
  final VoidCallback onToggleExpand;
  final VoidCallback? onTestProfile;
  final ValueChanged<String> onSelectNode;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    final showActiveRow = isActiveProfile && activeNodeName != null;

    final radius = BorderRadius.circular(20);
    final hasAccentBorder = isActiveProfile;
    final activeBorderColor = isExpanded
        ? c.accentPrimary.withValues(alpha: 0.48)
        : c.accentMint.withValues(alpha: 0.45);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: c.bgCard,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: c.shadowCard,
            blurRadius: c.isDark ? 16 : 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: SpecularGlassBorderPainter(
          borderRadius: radius,
          topColor: hasAccentBorder ? activeBorderColor : c.glassBorderTop,
          midColor: hasAccentBorder ? activeBorderColor : c.borderSubtle,
          bottomColor: hasAccentBorder ? activeBorderColor : c.borderSubtle,
          strokeWidth: 0.95,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Column(
            children: [
              // Card Header
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onToggleExpand,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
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
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.bgCardSoft,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$totalCount',
                                      strutStyle: const StrutStyle(
                                        fontSize: 10,
                                        height: 1.15,
                                        forceStrutHeight: true,
                                        leadingDistribution:
                                            TextLeadingDistribution.even,
                                      ),
                                      textHeightBehavior:
                                          const TextHeightBehavior(
                                            applyHeightToFirstAscent: false,
                                            applyHeightToLastDescent: false,
                                            leadingDistribution:
                                                TextLeadingDistribution.even,
                                          ),
                                      style: TextStyle(
                                        fontSize: 10,
                                        height: 1.15,
                                        leadingDistribution:
                                            TextLeadingDistribution.even,
                                        fontWeight: FontWeight.w700,
                                        color: c.textMuted,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (onTestProfile != null) ...[
                              GestureDetector(
                                onTap: isTestingProfile ? null : onTestProfile,
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: c.bgCardSoft,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: isTestingProfile
                                      ? SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.8,
                                            color: c.accentPrimaryText,
                                          ),
                                        )
                                      : Icon(
                                          Icons.speed_rounded,
                                          size: 14,
                                          color: c.textSecondary,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                            AnimatedRotation(
                              turns: isExpanded ? 0.5 : 0.0,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 22,
                                color: c.textMuted,
                              ),
                            ),
                          ],
                        ),
                        if (showActiveRow) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.accentMint.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        strings.activeInUseBadge,
                                        strutStyle: const StrutStyle(
                                          fontSize: 10,
                                          height: 1.15,
                                          forceStrutHeight: true,
                                          leadingDistribution:
                                              TextLeadingDistribution.even,
                                        ),
                                        textHeightBehavior:
                                            const TextHeightBehavior(
                                              applyHeightToFirstAscent: false,
                                              applyHeightToLastDescent: false,
                                              leadingDistribution:
                                                  TextLeadingDistribution.even,
                                            ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          height: 1.15,
                                          leadingDistribution:
                                              TextLeadingDistribution.even,
                                          fontWeight: FontWeight.w700,
                                          color: c.accentMintDark,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        activeNodeName!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: c.accentPrimaryText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (activeNodeDelay != null) ...[
                                const SizedBox(width: 6),
                                LatencyPill(
                                  delayMs: activeNodeDelay,
                                  isEn: strings.isEn,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

            // Expandable 2-column node grid
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 240),
              sizeCurve: Curves.easeOutCubic,
              crossFadeState: isExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity, height: 0),
              secondChild: Column(
                children: [
                  Divider(height: 1, thickness: 0.7, color: c.separator),
                  if (nodes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      child: Center(
                        child: Text(
                          totalCount > 0 && hideTimeoutActive
                              ? strings.noMatchingNodes
                              : strings.providerNodesPending,
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 9,
                              crossAxisSpacing: 9,
                              childAspectRatio: 1.62,
                            ),
                        itemCount: nodes.length,
                        itemBuilder: (context, i) {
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
                              : node.type;

                          return _NodeItemTile(
                            title: title,
                            subtitle: subtitle,
                            protocolTag: node.shortProtocolTag,
                            delayMs: node.latestDelay,
                            isSelected: isSelected,
                            isTesting: isTesting,
                            strings: strings,
                            onTap: () => onSelectNode(node.name),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _NodeItemTile extends StatelessWidget {
  const _NodeItemTile({
    required this.title,
    required this.subtitle,
    required this.protocolTag,
    required this.delayMs,
    required this.isSelected,
    required this.isTesting,
    required this.strings,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String protocolTag;
  final int? delayMs;
  final bool isSelected;
  final bool isTesting;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;

    Color pingColor = c.accentMintDark;
    String pingText = delayMs != null ? '$delayMs ms' : '-- ms';
    if (isTesting) {
      pingColor = c.textMuted;
      pingText = strings.testing;
    } else if (delayMs != null && delayMs! < 0) {
      pingColor = c.accentCoral;
      pingText = strings.timeout;
    } else if (delayMs != null && delayMs! > 120) {
      pingColor = c.accentYellowText;
    } else if (delayMs == null) {
      pingColor = c.textMuted;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: isSelected ? c.accentPrimaryBg : c.bgCardSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? c.accentPrimary : c.borderSubtle,
          width: isSelected ? 1.4 : 0.7,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: c.textSecondary),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ProtoTag(tag: protocolTag),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: pingColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          pingText,
                          strutStyle: const StrutStyle(
                            fontSize: 11,
                            height: 1.15,
                            forceStrutHeight: true,
                            leadingDistribution: TextLeadingDistribution.even,
                          ),
                          textHeightBehavior: const TextHeightBehavior(
                            applyHeightToFirstAscent: false,
                            applyHeightToLastDescent: false,
                            leadingDistribution: TextLeadingDistribution.even,
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.15,
                            leadingDistribution: TextLeadingDistribution.even,
                            fontWeight: FontWeight.w700,
                            color: pingColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallHeaderIcon extends StatelessWidget {
  const _SmallHeaderIcon({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomelo;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: active ? c.accentPrimaryBg : c.bgCardSoft,
          shape: BoxShape.circle,
          border: Border.all(
            color: active
                ? c.accentPrimary.withValues(alpha: 0.25)
                : Colors.transparent,
            width: 0.8,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 16,
          color: active ? c.accentPrimaryText : c.textSecondary,
        ),
      ),
    );
  }
}

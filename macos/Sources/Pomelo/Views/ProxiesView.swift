import PomeloCoreKit
import SwiftUI

private enum ProxySortMode: String, CaseIterable, Identifiable {
    case defaultOrder
    case latencyAsc
    var id: String { rawValue }
}

private enum NodeSelectionVisual: Equatable {
    case none
    case activePrimary
    case activeChainChild
    case standbySelection
}

public struct ProxiesView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var searchQuery = ""
    @State private var sortMode: ProxySortMode = .defaultOrder
    @State private var collapsedGroups: Set<String> = []

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let outbound = appState.resolvedOutbound
        let useFlatLayout = !appState.hasExplicitGroups && appState.settings.mode != .global
        let flatNodes = useFlatLayout ? visibleFlatNodes() : []
        let visibleGroups = useFlatLayout ? [] : computedVisibleGroups()
        let isEmptyContent = useFlatLayout ? flatNodes.isEmpty : visibleGroups.isEmpty

        ScrollView {
            VStack(spacing: 16) {
                // Floating Liquid Glass Toolbar Strip
                PomeloGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(palette.textMuted)
                            TextField(s.searchNodesPlaceholder, text: $searchQuery)
                                .textFieldStyle(.plain)
                            if !searchQuery.isEmpty {
                                Button {
                                    searchQuery = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(palette.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .pomeloGlassCapsule(interactive: false)

                        Picker("", selection: $sortMode) {
                            Text(s.sortDefault).tag(ProxySortMode.defaultOrder)
                            Text(s.sortByLatency).tag(ProxySortMode.latencyAsc)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 196)

                        Button {
                            Task { await appState.testAllDelays() }
                        } label: {
                            HStack(spacing: 6) {
                                if appState.isTestingAll {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "speedometer")
                                }
                                Text(appState.isTestingAll ? s.testing : s.testAll)
                            }
                            .font(.system(size: 13, weight: .semibold))
                        }
                        .pomeloGlassButton(prominent: true)
                        .disabled(appState.proxies.isEmpty || appState.isTestingAll)

                        Button {
                            Task { await appState.refreshProxiesFromCore() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .pomeloGlassButton()
                    }
                }

                if isEmptyContent {
                    ContentUnavailableView(
                        s.noNodesYet,
                        systemImage: "globe",
                        description: Text(appState.activeProfile == nil ? s.noActiveProfileHint : s.searchNodesPlaceholder)
                    )
                    .frame(maxWidth: .infinity, minHeight: 380)
                } else if useFlatLayout {
                    FlatNodesSectionCard(
                        appState: appState,
                        nodeNames: flatNodes,
                        activeLeafName: outbound.leafNodeName
                    )
                } else {
                    ActiveOutboundSummaryBar(
                        appState: appState,
                        outbound: outbound
                    )

                    LazyVStack(spacing: 16) {
                        ForEach(visibleGroups, id: \.group.name) { item in
                            ProxyGroupSectionCard(
                                appState: appState,
                                group: item.group,
                                memberNames: item.members,
                                outbound: outbound,
                                isCollapsed: collapsedGroups.contains(item.group.name),
                                onToggleCollapse: {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        if collapsedGroups.contains(item.group.name) {
                                            collapsedGroups.remove(item.group.name)
                                        } else {
                                            collapsedGroups.insert(item.group.name)
                                        }
                                    }
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .pomeloScrollEdgeGlass()
    }

    private func visibleFlatNodes() -> [String] {
        var base: [String]
        if !appState.leafOrder.isEmpty {
            base = appState.leafOrder.filter { appState.proxies[$0] != nil || !appState.vpnState.isConnected }
        } else {
            base = appState.proxies.values
                .filter { !$0.isGroup && $0.name.uppercased() != "DIRECT" && $0.name.uppercased() != "REJECT" }
                .map(\.name)
                .sorted()
        }
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !needle.isEmpty {
            base = base.filter { $0.lowercased().contains(needle) }
        }
        return sortMemberNames(base)
    }

    private func computedVisibleGroups() -> [(group: ProxyNode, members: [String])] {
        var order = appState.groupOrder
        if appState.settings.mode == .global,
           appState.proxies["GLOBAL"] != nil,
           !order.contains("GLOBAL") {
            order.insert("GLOBAL", at: 0)
        }

        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return order.compactMap { groupName in
            guard let group = appState.proxies[groupName] else { return nil }
            let rawMembers = group.all
            let filteredMembers: [String]
            if needle.isEmpty || group.name.lowercased().contains(needle) {
                filteredMembers = rawMembers
            } else {
                filteredMembers = rawMembers.filter { $0.lowercased().contains(needle) }
            }
            guard !filteredMembers.isEmpty || needle.isEmpty else { return nil }

            return (group, sortMemberNames(filteredMembers))
        }
    }

    private func sortMemberNames(_ members: [String]) -> [String] {
        guard sortMode == .latencyAsc else { return members }
        return members.sorted { lhs, rhs in
            let d1 = appState.proxies[lhs]?.latestDelay
            let d2 = appState.proxies[rhs]?.latestDelay
            let rank1 = (d1 != nil && d1! > 0) ? d1! : (d1 == -1 ? 99998 : 99999)
            let rank2 = (d2 != nil && d2! > 0) ? d2! : (d2 == -1 ? 99998 : 99999)
            if rank1 != rank2 { return rank1 < rank2 }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
    }
}

private struct ActiveOutboundSummaryBar: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let outbound: ResolvedOutbound

    var body: some View {
        let s = appState.strings
        let leafDelay = appState.proxies[outbound.leafNodeName]?.latestDelay

        PomeloSurfaceCard(cornerRadius: 14, padding: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 7, height: 7)
                    Text(s.activeChainLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textSecondary)
                }

                Text(outbound.chain.joined(separator: " › "))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if let leafDelay {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(palette.delayColor(for: leafDelay))
                            .frame(width: 6, height: 6)
                        Text(leafDelay > 0 ? "\(leafDelay) ms" : s.timeoutLabel)
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(palette.delayColor(for: leafDelay))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.bgCardSoft))
                }
            }
        }
    }
}

private struct FlatNodesSectionCard: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let nodeNames: [String]
    let activeLeafName: String

    private let columns = [
        GridItem(.adaptive(minimum: 196, maximum: 260), spacing: 12),
    ]

    var body: some View {
        let s = appState.strings

        PomeloSurfaceCard(cornerRadius: 18, padding: 16) {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Text(s.flatNodesHeader)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.textPrimary)

                    Text("\(nodeNames.count)")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.bgCardSoft))
                        .foregroundStyle(palette.textSecondary)

                    Spacer()
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(nodeNames, id: \.self) { memberName in
                        let node = appState.proxies[memberName] ?? ProxyNode(name: memberName, type: "Unknown")
                        ProxyNodeCard(
                            node: node,
                            selectionVisual: memberName == activeLeafName ? .activePrimary : .none,
                            isTesting: appState.testingNodes.contains(memberName),
                            canTest: node.name.uppercased() != "REJECT",
                            strings: s,
                            onSelect: {
                                Task {
                                    await appState.selectGrouplessNode(memberName)
                                }
                            },
                            onTest: {
                                Task {
                                    await appState.testNodeDelay(memberName)
                                }
                            }
                        )
                    }
                }
            }
        }
    }
}

private struct ProxyGroupSectionCard: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    let group: ProxyNode
    let memberNames: [String]
    let outbound: ResolvedOutbound
    let isCollapsed: Bool
    let onToggleCollapse: () -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 196, maximum: 260), spacing: 12),
    ]

    var body: some View {
        let s = appState.strings
        let activeNodeName = group.now
        let activeDelay = activeNodeName.flatMap { appState.proxies[$0]?.latestDelay }
        let isAutoGroup = group.groupType == .urlTest || group.groupType == .fallback
        let isFixed = !(group.fixed ?? "").isEmpty
        let isPrimaryGroup = group.name == outbound.primaryGroupName
        let isOnActiveChain = isPrimaryGroup || outbound.chain.contains(group.name)

        PomeloSurfaceCard(cornerRadius: 18, padding: 16) {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Button(action: onToggleCollapse) {
                        HStack(spacing: 10) {
                            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.textMuted)
                                .frame(width: 14)

                            Text(group.name)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.textPrimary)

                            Text("\(memberNames.count)")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.bgCardSoft))
                                .foregroundStyle(palette.textSecondary)

                            Text(group.groupType.localizedDescription(isEn: s.isEn))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentBlueBg))
                                .foregroundStyle(palette.accentBlue)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if let activeNodeName, !activeNodeName.isEmpty {
                        let dotColor: Color = isPrimaryGroup
                            ? Color.accentColor
                            : (isOnActiveChain ? palette.accentMint : palette.textMuted)
                        let textColor: Color = isPrimaryGroup
                            ? Color.accentColor
                            : (isOnActiveChain ? palette.accentMintDark : palette.textSecondary)
                        let pillFill: Color = isPrimaryGroup
                            ? Color.accentColor.opacity(0.14)
                            : (isOnActiveChain ? palette.accentMint.opacity(0.12) : palette.bgCardSoft)

                        HStack(spacing: 6) {
                            Circle()
                                .fill(dotColor)
                                .frame(width: 6, height: 6)
                            Text(activeNodeName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(textColor)
                                .lineLimit(1)
                            if let activeDelay, activeDelay > 0 {
                                Text("\(activeDelay) ms")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(palette.delayColor(for: activeDelay))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(pillFill))
                    }

                    if isAutoGroup && isFixed && appState.vpnState.isConnected {
                        Button {
                            Task { await appState.unfixProxy(groupName: group.name) }
                        } label: {
                            Label(s.unfixGroup, systemImage: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                        }
                        .pomeloGlassButton()
                    }

                    Button {
                        Task { await appState.testGroupDelays(group.name) }
                    } label: {
                        HStack(spacing: 5) {
                            if appState.testingGroups.contains(group.name) {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "bolt.horizontal")
                            }
                            Text(s.testGroup)
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .pomeloGlassButton()
                    .disabled(memberNames.isEmpty || appState.testingGroups.contains(group.name))
                }

                if !isCollapsed {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(memberNames, id: \.self) { memberName in
                            let node = appState.proxies[memberName] ?? ProxyNode(name: memberName, type: "Unknown")
                            let visual = selectionVisual(
                                forMember: memberName,
                                isPrimaryGroup: isPrimaryGroup,
                                isOnActiveChain: isOnActiveChain
                            )
                            ProxyNodeCard(
                                node: node,
                                selectionVisual: visual,
                                isTesting: appState.testingNodes.contains(memberName),
                                canTest: node.name.uppercased() != "REJECT",
                                strings: s,
                                onSelect: {
                                    Task {
                                        await appState.selectProxy(groupName: group.name, proxyName: memberName)
                                    }
                                },
                                onTest: {
                                    Task {
                                        await appState.testNodeDelay(memberName)
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
    }

    private func selectionVisual(
        forMember memberName: String,
        isPrimaryGroup: Bool,
        isOnActiveChain: Bool
    ) -> NodeSelectionVisual {
        guard group.now == memberName else { return .none }
        if isPrimaryGroup { return .activePrimary }
        if isOnActiveChain { return .activeChainChild }
        return .standbySelection
    }
}

private struct ProxyNodeCard: View {
    @Environment(\.pomeloPalette) private var palette
    let node: ProxyNode
    let selectionVisual: NodeSelectionVisual
    let isTesting: Bool
    let canTest: Bool
    let strings: AppStrings
    let onSelect: () -> Void
    let onTest: () -> Void

    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let protoColors = palette.protocolColors(for: node.shortProtocolTag)
        let delay = node.latestDelay
        let isPrimary = selectionVisual == .activePrimary

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    Text(node.name)
                        .font(.system(size: 13, weight: isPrimary ? .bold : .semibold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    switch selectionVisual {
                    case .activePrimary:
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                    case .activeChainChild:
                        HStack(spacing: 4) {
                            Circle()
                                .fill(palette.accentMint)
                                .frame(width: 6, height: 6)
                            Text(strings.activeChainInUseBadge)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.accentMintDark)
                        }
                    case .standbySelection:
                        HStack(spacing: 4) {
                            Circle()
                                .fill(palette.textMuted)
                                .frame(width: 5, height: 5)
                            Text(strings.standbySelectedBadge)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(palette.textMuted)
                        }
                    case .none:
                        EmptyView()
                    }
                }

                Text(node.type)
                    .font(.caption2)
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)

                HStack {
                    Text(node.shortProtocolTag)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(protoColors.bg))
                        .foregroundStyle(protoColors.fg)

                    Spacer()

                    Button(action: onTest) {
                        HStack(spacing: 4) {
                            if isTesting {
                                ProgressView().controlSize(.mini)
                            } else {
                                Circle()
                                    .fill(palette.delayColor(for: delay))
                                    .frame(width: 6, height: 6)
                                Text(delayDisplay(delay))
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(palette.delayColor(for: delay))
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(isHovering ? palette.bgCardHover : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canTest || isTesting)
                }
            }
            .padding(12)
            .background {
                shape.fill(cardFill)
            }
            .overlay {
                shape.strokeBorder(borderColor, lineWidth: borderWidth)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var cardFill: Color {
        switch selectionVisual {
        case .activePrimary:
            return Color.accentColor.opacity(0.13)
        case .activeChainChild:
            return isHovering ? palette.bgCardHover : palette.accentMint.opacity(0.08)
        case .standbySelection, .none:
            return isHovering ? palette.bgCardHover : palette.bgCardSoft
        }
    }

    private var borderColor: Color {
        switch selectionVisual {
        case .activePrimary:
            return Color.accentColor.opacity(0.78)
        case .activeChainChild:
            return palette.accentMint.opacity(0.45)
        case .standbySelection:
            return palette.textMuted.opacity(0.35)
        case .none:
            return palette.borderSubtle
        }
    }

    private var borderWidth: CGFloat {
        switch selectionVisual {
        case .activePrimary:
            return 1.5
        case .activeChainChild, .standbySelection:
            return 1.0
        case .none:
            return 0.8
        }
    }

    private func delayDisplay(_ delay: Int?) -> String {
        guard let delay else { return "—" }
        if delay <= 0 { return strings.timeoutLabel }
        return "\(delay) ms"
    }
}

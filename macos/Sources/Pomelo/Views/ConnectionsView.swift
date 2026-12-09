import PomeloCoreKit
import SwiftUI

private enum ConnectionSortOrder: String, CaseIterable, Identifiable {
    case newest
    case traffic
    var id: String { rawValue }
}

public struct ConnectionsView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var searchQuery = ""
    @State private var sortOrder: ConnectionSortOrder = .newest

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let snap = appState.connectionSnapshot
        let filtered = filteredConnections(snap.connections)

        ScrollView {
            VStack(spacing: 16) {
                PomeloGlassContainer(spacing: 10) {
                    VStack(spacing: 10) {
                        HStack(spacing: 12) {
                            metricPill(label: s.activeConnectionsCount, value: "\(snap.connections.count)", color: palette.accentBlue)
                            metricPill(label: s.download, value: PomeloFormatters.formatBytes(snap.downloadTotal), color: palette.accentMintDark)
                            metricPill(label: s.upload, value: PomeloFormatters.formatBytes(snap.uploadTotal), color: palette.accentBlue)
                            if snap.memory > 0 {
                                metricPill(label: s.coreMemory, value: PomeloFormatters.formatBytes(snap.memory), color: palette.accentPurple)
                            }
                            if appState.adBlockBlockedCount > 0 || appState.settings.adBlock.enabled {
                                metricPill(
                                    label: s.adBlockBlockedMetric,
                                    value: "\(appState.adBlockBlockedCount)",
                                    color: palette.accentCoral
                                )
                            }
                            Spacer()
                            Button(role: .destructive) {
                                Task { await appState.closeAllConnections() }
                            } label: {
                                Label(s.closeAll, systemImage: "xmark.circle")
                                    .font(.caption.weight(.semibold))
                            }
                            .pomeloGlassButton(tint: palette.accentCoral)
                            .disabled(!appState.vpnState.isConnected || snap.connections.isEmpty)
                        }

                        HStack(spacing: 10) {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(palette.textMuted)
                                TextField(s.searchConnectionsPlaceholder, text: $searchQuery)
                                    .textFieldStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .pomeloGlassCapsule(interactive: false)

                            Picker("", selection: $sortOrder) {
                                Text(s.isEn ? "Newest" : "最新").tag(ConnectionSortOrder.newest)
                                Text(s.isEn ? "Traffic" : "流量").tag(ConnectionSortOrder.traffic)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 140)
                        }
                    }
                }

                if !appState.vpnState.isConnected {
                    ContentUnavailableView(
                        s.stoppedStatus,
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text(s.connectFirstHint)
                    )
                    .frame(maxWidth: .infinity, minHeight: 360)
                } else if filtered.isEmpty {
                    ContentUnavailableView(
                        s.isEn ? "No Active Connections" : "暂无活跃连接",
                        systemImage: "network"
                    )
                    .frame(maxWidth: .infinity, minHeight: 360)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { item in
                            let canAllowAdBlock = PomeloAppState.isAdBlockConnection(item)
                                && !item.metadata.host.isEmpty
                                && !appState.isDomainAllowlisted(item.metadata.host)
                            ConnectionRowCard(
                                item: item,
                                allowLabel: s.adBlockAllowAction,
                                onAllow: canAllowAdBlock ? {
                                    Task { _ = await appState.addAdBlockAllowlistDomain(item.metadata.host) }
                                } : nil,
                                onClose: {
                                    Task { await appState.closeConnection(id: item.id) }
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

    private func metricPill(label: String, value: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.textSecondary)
            Text(value)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .pomeloGlassCapsule(interactive: false)
    }

    private func filteredConnections(_ list: [ConnectionItem]) -> [ConnectionItem] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches: [ConnectionItem]
        if needle.isEmpty {
            matches = list
        } else {
            matches = list.filter { item in
                item.metadata.displayTarget.lowercased().contains(needle)
                    || item.displayRule.lowercased().contains(needle)
                    || item.displayChain.lowercased().contains(needle)
                    || (item.metadata.processPath?.lowercased().contains(needle) ?? false)
            }
        }
        switch sortOrder {
        case .newest:
            return matches.sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
        case .traffic:
            return matches.sorted { $0.totalBytes > $1.totalBytes }
        }
    }
}

private struct ConnectionRowCard: View {
    @Environment(\.pomeloPalette) private var palette
    let item: ConnectionItem
    let allowLabel: String
    let onAllow: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        PomeloSurfaceCard(cornerRadius: 13, padding: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(item.metadata.displayTarget)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)

                        Text("\(item.metadata.network.uppercased()) · \(item.metadata.type)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.bgCardSoft))
                            .foregroundStyle(palette.textSecondary)
                    }

                    HStack(spacing: 8) {
                        Text(item.displayChain)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)

                        if !item.displayRule.isEmpty {
                            Text("· \(item.displayRule)")
                                .font(.caption2)
                                .foregroundStyle(palette.textMuted)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("↓ \(PomeloFormatters.formatBytes(item.download))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(palette.accentMintDark)
                    Text("↑ \(PomeloFormatters.formatBytes(item.upload))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.accentBlue)
                }

                if let onAllow {
                    Button(action: onAllow) {
                        Text(allowLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.accentMintDark)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(palette.accentMintBg))
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.textMuted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(palette.bgCardSoft))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

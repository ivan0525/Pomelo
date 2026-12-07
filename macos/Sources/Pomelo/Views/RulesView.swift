import PomeloCoreKit
import SwiftUI

public struct RulesView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    @State private var searchQuery = ""

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let filteredRules = computeFilteredRules()

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PomeloGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(palette.textMuted)
                            TextField(s.isEn ? "Search routing rules..." : "搜索分流规则或策略...", text: $searchQuery)
                                .textFieldStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .pomeloGlassCapsule(interactive: false)

                        Button {
                            Task { await appState.updateGeoDatabasesNow() }
                        } label: {
                            HStack(spacing: 6) {
                                if appState.isUpdatingGeo {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "globe.badge.chevron.backward")
                                }
                                Text(s.updateGeoNow)
                            }
                            .font(.system(size: 13, weight: .semibold))
                        }
                        .pomeloGlassButton(prominent: true)
                        .disabled(!appState.vpnState.isConnected || appState.isUpdatingGeo)

                        Button {
                            Task { await appState.refreshRulesAndProviders() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .pomeloGlassButton()
                        .disabled(!appState.vpnState.isConnected)
                    }
                }

                if !appState.vpnState.isConnected {
                    ContentUnavailableView(
                        s.navRules,
                        systemImage: "arrow.triangle.branch",
                        description: Text(s.connectFirstHint)
                    )
                    .frame(maxWidth: .infinity, minHeight: 360)
                } else {
                    if !appState.ruleProviders.isEmpty {
                        Text(s.ruleProvidersTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.textSecondary)

                        LazyVStack(spacing: 8) {
                            ForEach(appState.ruleProviders) { provider in
                                PomeloSurfaceCard(cornerRadius: 14, padding: 14) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(provider.name)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(palette.textPrimary)
                                            Text("\(provider.behavior) · \(provider.vehicleType) · \(provider.ruleCount) \(s.rulesCountLabel) · \(PomeloFormatters.formatRelativeTime(provider.updatedAt, isEn: s.isEn))")
                                                .font(.caption)
                                                .foregroundStyle(palette.textSecondary)
                                        }
                                        Spacer()
                                        Button {
                                            Task { await appState.updateRuleProvider(name: provider.name) }
                                        } label: {
                                            Image(systemName: "arrow.clockwise")
                                        }
                                        .pomeloGlassButton()
                                    }
                                }
                            }
                        }
                    }

                    HStack {
                        Text(s.routingRulesTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text("\(filteredRules.count) \(s.rulesCountLabel)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(palette.textMuted)
                    }

                    LazyVStack(spacing: 6) {
                        ForEach(filteredRules.prefix(500)) { rule in
                            PomeloSurfaceCard(cornerRadius: 11, padding: 11) {
                                HStack(spacing: 10) {
                                    Text(rule.type)
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(palette.accentBlueBg))
                                        .foregroundStyle(palette.accentBlue)

                                    Text(rule.payload.isEmpty ? "MATCH" : rule.payload)
                                        .font(.system(size: 13, design: .monospaced))
                                        .foregroundStyle(palette.textPrimary)
                                        .lineLimit(1)

                                    Spacer()

                                    Text(rule.proxy)
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .pomeloScrollEdgeGlass()
    }

    private func computeFilteredRules() -> [RoutingRuleItem] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return appState.rules }
        return appState.rules.filter {
            $0.type.lowercased().contains(needle)
                || $0.payload.lowercased().contains(needle)
                || $0.proxy.lowercased().contains(needle)
        }
    }
}

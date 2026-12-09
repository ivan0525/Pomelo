import Charts
import PomeloCoreKit
import SwiftUI

public struct DashboardView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    @State private var pulseActive = false

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let outbound = appState.resolvedOutbound

        ScrollView {
            VStack(spacing: 22) {
                // Hero Liquid Glass Connection Orb + Live Uptime
                connectionOrbSection(s)
                    .padding(.top, 8)

                // Morphing Liquid Glass Mode Selector (Rule / Global / Direct)
                morphingModeSelector(s)

                // Active Outbound Hero Card
                activeOutboundCard(s, outbound: outbound)

                // Dual Live Throughput Sparkline Cards (Download & Upload)
                HStack(spacing: 16) {
                    ThroughputSparklineCard(
                        title: s.download,
                        systemImage: "arrow.down.circle.fill",
                        accent: palette.accentMint,
                        currentRate: appState.currentTraffic.downBytesPerSec,
                        sessionTotal: appState.connectionSnapshot.downloadTotal,
                        samples: appState.trafficHistory.map { Double($0.downBytesPerSec) },
                        sessionPrefix: s.sessionPrefix
                    )
                    ThroughputSparklineCard(
                        title: s.upload,
                        systemImage: "arrow.up.circle.fill",
                        accent: palette.accentBlue,
                        currentRate: appState.currentTraffic.upBytesPerSec,
                        sessionTotal: appState.connectionSnapshot.uploadTotal,
                        samples: appState.trafficHistory.map { Double($0.upBytesPerSec) },
                        sessionPrefix: s.sessionPrefix
                    )
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .pomeloScrollEdgeGlass()
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                pulseActive = true
            }
        }
    }

    @ViewBuilder
    private func connectionOrbSection(_ s: AppStrings) -> some View {
        let isConnected = appState.vpnState.isConnected
        let isConnecting = appState.vpnState.isConnecting
        let isError = appState.vpnState.status == .error

        let orbAccent: Color = {
            if isConnected { return palette.accentMint }
            if isError { return palette.accentCoral }
            return Color.accentColor
        }()

        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(orbAccent.opacity(isConnected ? 0.28 : 0.14), lineWidth: 1.5)
                    .frame(width: 196, height: 196)
                    .scaleEffect(isConnected && pulseActive ? 1.07 : 0.96)

                Circle()
                    .stroke(orbAccent.opacity(isConnected ? 0.42 : 0.22), lineWidth: 2)
                    .frame(width: 170, height: 170)

                Button {
                    Task { await appState.toggleConnection() }
                } label: {
                    VStack(spacing: 8) {
                        if isConnecting {
                            ProgressView()
                                .controlSize(.large)
                                .tint(palette.textPrimary)
                        } else {
                            Image(systemName: "power")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(isConnected ? palette.accentMintDark : palette.textPrimary)
                                .contentTransition(.symbolEffect(.replace))
                        }

                        Text(statusHeadline(s))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isConnected ? palette.accentMintDark : palette.textPrimary)

                        if isConnected, let started = appState.vpnState.startedAt {
                            TimelineView(.periodic(from: started, by: 1.0)) { context in
                                Text(PomeloFormatters.formatDuration(context.date.timeIntervalSince(started)))
                                    .font(.caption.monospacedDigit().weight(.medium))
                                    .foregroundStyle(palette.textSecondary)
                            }
                        } else if let activeName = appState.activeProfile?.name {
                            Text(activeName)
                                .font(.caption)
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(1)
                                .frame(maxWidth: 112)
                        } else {
                            Text(s.noActiveProfileHint)
                                .font(.caption2)
                                .foregroundStyle(palette.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 116)
                        }
                    }
                    .frame(width: 148, height: 148)
                    .pomeloGlassSurface(
                        tint: isConnected ? palette.accentMint.opacity(0.32) : orbAccent.opacity(0.16),
                        interactive: true,
                        in: Circle()
                    )
                }
                .buttonStyle(.plain)
                .shadow(color: orbAccent.opacity(isConnected ? 0.30 : 0.14), radius: 22, y: 8)
            }

            if isConnected && appState.settings.adBlock.enabled {
                Button {
                    appState.selectedDestination = .connections
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accentCoral)
                        Text(s.adBlockBlockedMetric)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(palette.textSecondary)
                        Text("\(appState.adBlockBlockedCount)")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(palette.accentCoral)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .pomeloGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func statusHeadline(_ s: AppStrings) -> String {
        switch appState.vpnState.status {
        case .connected: return s.connected
        case .connecting: return s.connecting
        case .disconnecting: return s.stoppedStatus
        case .error: return s.connectionError
        case .disconnected: return s.disconnected
        }
    }

    @ViewBuilder
    private func morphingModeSelector(_ s: AppStrings) -> some View {
        PomeloLiquidModeControl(
            selectedMode: appState.settings.mode,
            isConnected: appState.vpnState.isConnected,
            isEn: s.isEn,
            compact: false
        ) { mode in
            Task { await appState.setMode(mode) }
        }
        .frame(width: 324, height: 42)
    }

    @ViewBuilder
    private func activeOutboundCard(_ s: AppStrings, outbound: ResolvedOutbound) -> some View {
        let leaf = outbound.leafNode
        let delay = leaf?.latestDelay

        PomeloSurfaceCard(cornerRadius: 18, padding: 18) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s.activeOutbound)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textSecondary)

                    HStack(spacing: 8) {
                        Text(outbound.leafNodeName)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)

                        if let tag = leaf?.shortProtocolTag {
                            let colors = palette.protocolColors(for: tag)
                            Text(tag)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(colors.bg))
                                .foregroundStyle(colors.fg)
                        }
                    }

                    Text(outbound.chain.joined(separator: " → "))
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                if appState.vpnState.isConnected {
                    Button {
                        Task { await appState.testNodeDelay(outbound.leafNodeName) }
                    } label: {
                        HStack(spacing: 5) {
                            if appState.testingNodes.contains(outbound.leafNodeName) {
                                ProgressView().controlSize(.small)
                            } else {
                                Circle()
                                    .fill(palette.delayColor(for: delay))
                                    .frame(width: 7, height: 7)
                            }
                            Text(delayText(delay, s: s))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(palette.delayColor(for: delay))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .pomeloGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    appState.selectedDestination = .proxies
                } label: {
                    HStack(spacing: 4) {
                        Text(s.switchNode)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                .pomeloGlassButton()
            }
        }
    }

    private func delayText(_ delay: Int?, s: AppStrings) -> String {
        guard let delay else { return s.untestedLabel }
        if delay <= 0 { return s.timeoutLabel }
        return "\(delay) ms"
    }
}

private struct ThroughputSparklineCard: View {
    @Environment(\.pomeloPalette) private var palette

    let title: String
    let systemImage: String
    let accent: Color
    let currentRate: Int64
    let sessionTotal: Int64
    let samples: [Double]
    let sessionPrefix: String

    var body: some View {
        PomeloSurfaceCard(cornerRadius: 18, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: systemImage)
                        .foregroundStyle(accent)
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                    Text("\(sessionPrefix) \(PomeloFormatters.formatBytes(sessionTotal))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.textMuted)
                }

                Text(PomeloFormatters.formatSpeed(currentRate))
                    .font(.system(size: 24, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.textPrimary)

                Chart {
                    let padded = samples.isEmpty ? [0.0, 0.0] : samples
                    ForEach(Array(padded.enumerated()), id: \.offset) { idx, val in
                        AreaMark(
                            x: .value("T", idx),
                            y: .value("Bps", val)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.32), accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("T", idx),
                            y: .value("Bps", val)
                        )
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(accent)
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 52)
            }
        }
    }
}

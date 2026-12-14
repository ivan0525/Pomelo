import AppKit
import PomeloCoreKit
import SwiftUI

public struct MenuBarPopoverView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Bindable var appState: PomeloAppState
    @State private var popoverWindow: NSWindow?

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let palette = PomeloPalette.forScheme(appState.resolvedColorScheme)
        let outbound = appState.resolvedOutbound

        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(appState.vpnState.isConnected ? palette.accentMint : palette.textMuted)
                        .frame(width: 9, height: 9)
                    Text("Pomelo")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text(appState.vpnState.isConnected ? s.connected : s.stoppedStatus)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appState.vpnState.isConnected ? palette.accentMintDark : palette.textSecondary)
                }
                Spacer()
                Button {
                    Task { await appState.toggleConnection() }
                } label: {
                    Text(appState.vpnState.isConnected ? s.disconnectAction : s.connectAction)
                        .font(.caption.weight(.bold))
                }
                .pomeloGlassButton(
                    prominent: true,
                    tint: appState.vpnState.isConnected ? palette.accentCoral : palette.accentMint
                )
            }

            // Draggable Liquid Glass Mode Selector
            PomeloLiquidModeControl(
                selectedMode: appState.settings.mode,
                isConnected: appState.vpnState.isConnected,
                isEn: s.isEn,
                compact: true
            ) { mode in
                Task { await appState.setMode(mode) }
            }
            .frame(height: 34)

            // System Proxy & Throughput
            VStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { appState.settings.systemProxyEnabled },
                    set: { appState.setSystemProxyEnabled($0) }
                )) {
                    HStack {
                        Text(s.systemProxy)
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(":\(String(appState.settings.mixedPort))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(palette.textMuted)
                    }
                }
                .toggleStyle(.switch)

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.activeOutbound)
                            .font(.caption2)
                            .foregroundStyle(palette.textMuted)
                        Text(outbound.leafNodeName)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if appState.vpnState.isConnected {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("↓ \(PomeloFormatters.formatSpeed(appState.currentTraffic.downBytesPerSec))")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(palette.accentMintDark)
                            Text("↑ \(PomeloFormatters.formatSpeed(appState.currentTraffic.upBytesPerSec))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(palette.accentBlue)
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.bgCardSoft)
            )

            // Footer Actions
            HStack {
                Button {
                    if let delegate = NSApp.delegate as? AppDelegate {
                        delegate.reopenMainWindow(
                            fromPopover: popoverWindow,
                            openWindowFallback: { openWindow(id: "main") }
                        )
                    } else {
                        openWindow(id: "main")
                        NSApp.activate()
                    }
                    dismiss()
                } label: {
                    Label(s.openMainWindow, systemImage: "macwindow")
                        .font(.caption.weight(.semibold))
                }
                .pomeloGlassButton()

                Spacer()

                Button(role: .destructive) {
                    NSApp.terminate(nil)
                } label: {
                    Text(s.quitPomelo)
                        .font(.caption.weight(.semibold))
                }
                .pomeloGlassButton()
            }
        }
        .padding(16)
        .frame(width: 320)
        .preferredColorScheme(appState.resolvedColorScheme)
        .environment(\.pomeloPalette, palette)
        .background(
            PomeloWindowCaptureView { window in
                if popoverWindow !== window {
                    popoverWindow = window
                }
            }
        )
    }
}

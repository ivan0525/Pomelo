import PomeloCoreKit
import SwiftUI

public struct MainWindowView: View {
    @Environment(\.pomeloPalette) private var palette
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.self) private var environment
    @Bindable var appState: PomeloAppState

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings

        NavigationSplitView {
            sidebarContent(s)
                .navigationSplitViewColumnWidth(min: 204, ideal: 224, max: 260)
        } detail: {
            detailContent(s)
                .background {
                    PomeloAmbientCanvas(isConnected: appState.vpnState.isConnected)
                }
        }
        .overlay(alignment: .bottom) {
            if let toast = appState.toast {
                ToastBannerView(toast: toast)
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.84), value: appState.toast)
        .sheet(isPresented: $appState.showUpdateSheet) {
            if let release = appState.availableUpdate {
                MacOtaUpdateSheet(appState: appState, release: release)
            }
        }
        .sheet(isPresented: $appState.showTunAuthSheet) {
            TunAuthorizationSheet(appState: appState)
        }
    }

    @ViewBuilder
    private func sidebarContent(_ s: AppStrings) -> some View {
        List(selection: $appState.selectedDestination) {
            Section {
                sidebarRow(.connect, strings: s)
                sidebarRow(.proxies, strings: s)
                sidebarRow(.profiles, strings: s)
            }

            Section(s.sidebarSectionMonitor) {
                sidebarRow(.connections, strings: s)
                sidebarRow(.logs, strings: s)
                sidebarRow(.rules, strings: s)
            }

            Section(s.sidebarSectionSystem) {
                sidebarRow(.settings, strings: s)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if let update = appState.availableUpdate {
                    Button {
                        appState.showUpdateSheet = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.updateAvailableTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.textPrimary)
                                Text("v\(update.version)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(palette.textMuted)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .pomeloGlassSurface(
                            tint: Color.accentColor.opacity(0.22),
                            interactive: true,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }

                SidebarStatusFooter(appState: appState)
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder
    private func sidebarRow(_ dest: PomeloSidebarDestination, strings s: AppStrings) -> some View {
        let isSelected = appState.selectedDestination == dest
        let isEmphasized = isSelected && controlActiveState != .inactive
        // Render the SF Symbol directly in an HStack with a resolved non-vibrant Color
        // instead of `Label`'s `icon:` slot, which drops out in Mission Control and
        // flickers on reactivation inside macOS 26+ `.listStyle(.sidebar)` `NSOutlineView`.
        let resolvedAccent = Color(Color.accentColor.resolve(in: environment))
        let iconColor: Color = isEmphasized ? .white : (isSelected ? palette.textPrimary : resolvedAccent)
        let titleColor: Color = isEmphasized ? .white : palette.textPrimary

        HStack(spacing: 8) {
            Image(systemName: dest.systemImage)
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(iconColor)
                .frame(width: 18, height: 18, alignment: .center)
                .accessibilityHidden(true)

            Text(dest.title(s))
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(titleColor)
                .lineLimit(1)

            Spacer(minLength: 4)

            if dest == .connect && appState.vpnState.isConnected {
                Circle()
                    .fill(isEmphasized ? Color.white : palette.accentMint)
                    .frame(width: 6.5, height: 6.5)
            } else if dest == .profiles && !appState.profiles.isEmpty {
                Text("\(appState.profiles.count)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(isEmphasized ? Color.white : palette.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(isEmphasized ? Color.white.opacity(0.22) : palette.bgCardSoft))
            } else if dest == .connections {
                SidebarConnectionsBadge(appState: appState, isSelected: isEmphasized)
            } else if dest == .settings && appState.availableUpdate != nil {
                Circle()
                    .fill(isEmphasized ? Color.white : palette.accentMint)
                    .frame(width: 6.5, height: 6.5)
            }
        }
        .padding(.vertical, 1)
        .contentShape(Rectangle())
        .animation(nil, value: isSelected)
        .tag(dest)
    }

    @ViewBuilder
    private func detailContent(_ s: AppStrings) -> some View {
        Group {
            switch appState.selectedDestination {
            case .connect:
                DashboardView(appState: appState)
            case .proxies:
                ProxiesView(appState: appState)
            case .profiles:
                ProfilesView(appState: appState)
            case .connections:
                ConnectionsView(appState: appState)
            case .logs:
                LogsView(appState: appState)
            case .rules:
                RulesView(appState: appState)
            case .settings:
                SettingsView(appState: appState)
            }
        }
        .navigationTitle(appState.selectedDestination.title(s))
    }
}

private struct SidebarConnectionsBadge: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let isSelected: Bool

    var body: some View {
        let count = appState.connectionSnapshot.connections.count
        if count > 0 {
            Text("\(count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(isSelected ? Color.white.opacity(0.22) : palette.accentBlueBg))
                .foregroundStyle(isSelected ? Color.white : palette.accentBlue)
        }
    }
}

private struct SidebarStatusFooter: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    var body: some View {
        let s = appState.strings
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 7.5, height: 7.5)
                .shadow(color: statusColor.opacity(0.55), radius: appState.vpnState.isConnected ? 4 : 0)

            Text(statusText(s))
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)

            Spacer()

            Text(appState.settings.mode.label(isEn: s.isEn))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.bgCardSoft))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .pomeloGlassCapsule(interactive: false)
    }

    private var statusColor: Color {
        switch appState.vpnState.status {
        case .connected: return palette.accentMint
        case .connecting, .disconnecting: return palette.accentYellow
        case .error: return palette.accentCoral
        case .disconnected: return palette.textMuted
        }
    }

    private func statusText(_ s: AppStrings) -> String {
        switch appState.vpnState.status {
        case .connected: return s.connected
        case .connecting: return s.connecting
        case .disconnecting: return s.stoppedStatus
        case .error: return s.connectionError
        case .disconnected: return s.stoppedStatus
        }
    }
}

private struct ToastBannerView: View {
    @Environment(\.pomeloPalette) private var palette
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? palette.accentCoral : palette.accentMint)
            Text(toast.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .pomeloGlassCapsule(
            tint: (toast.isError ? palette.accentCoral : palette.accentMint).opacity(0.28),
            interactive: false
        )
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
    }
}

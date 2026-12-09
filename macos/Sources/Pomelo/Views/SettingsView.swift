import AppKit
import PomeloCoreKit
import SwiftUI

public struct SettingsView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var portDraft: String
    @State private var delayUrlDraft: String
    @State private var showAdBlockAllowlist = false

    public init(appState: PomeloAppState) {
        self.appState = appState
        _portDraft = State(initialValue: String(appState.settings.mixedPort))
        _delayUrlDraft = State(initialValue: appState.settings.delayTestUrl)
    }

    public var body: some View {
        let s = appState.strings

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Section 1: Network & System Proxy
                sectionHeader(s.secNetworkRouting)
                PomeloSurfaceCard(cornerRadius: 18, padding: 0) {
                    VStack(spacing: 0) {
                        toggleRow(
                            title: s.settingSystemProxyTitle,
                            subtitle: s.settingSystemProxyDesc,
                            isOn: Binding(
                                get: { appState.settings.systemProxyEnabled },
                                set: { appState.setSystemProxyEnabled($0) }
                            )
                        )
                        rowDivider
                        tunSettingRow(s)
                        rowDivider
                        toggleRow(
                            title: s.settingBypassTitle,
                            subtitle: s.settingBypassDesc,
                            isOn: Binding(
                                get: { appState.settings.bypassLan && appState.settings.bypassCn },
                                set: { val in Task { await appState.setBypassSettings(lan: val, cn: val) } }
                            )
                        )
                        rowDivider
                        adBlockSettingRow(s)
                        rowDivider
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.settingMixedPortTitle)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.textPrimary)
                                Text("HTTP / HTTPS / SOCKS5 · 127.0.0.1:\(String(appState.settings.mixedPort))")
                                    .font(.caption)
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Spacer()
                            TextField("7890", text: $portDraft)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .frame(width: 84)
                                .multilineTextAlignment(.trailing)
                                .onSubmit { commitPort() }
                            Button(s.save) { commitPort() }
                                .pomeloGlassButton()
                        }
                        .padding(16)
                    }
                }

                // Section 2: Core & DNS
                sectionHeader(s.secCoreEngine)
                PomeloSurfaceCard(cornerRadius: 18, padding: 0) {
                    VStack(spacing: 0) {
                        HStack {
                            Text(s.settingDnsModeTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Picker(
                                "",
                                selection: Binding(
                                    get: { appState.settings.dnsEnhancedMode },
                                    set: { val in
                                        Task { await appState.setCoreOption { $0.dnsEnhancedMode = val } }
                                    }
                                )
                            ) {
                                Text("Fake-IP").tag(DnsEnhancedMode.fakeIp)
                                Text("Redir-Host").tag(DnsEnhancedMode.redirHost)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 210)
                        }
                        .padding(16)
                        rowDivider
                        toggleRow(
                            title: s.settingSnifferTitle,
                            subtitle: s.settingSnifferDesc,
                            isOn: Binding(
                                get: { appState.settings.snifferEnabled },
                                set: { val in Task { await appState.setCoreOption { $0.snifferEnabled = val } } }
                            )
                        )
                        rowDivider
                        toggleRow(
                            title: s.settingUnifiedDelayTitle,
                            subtitle: nil,
                            isOn: Binding(
                                get: { appState.settings.unifiedDelay },
                                set: { val in Task { await appState.setCoreOption { $0.unifiedDelay = val } } }
                            )
                        )
                        rowDivider
                        toggleRow(
                            title: s.settingCloseOnSwitchTitle,
                            subtitle: nil,
                            isOn: Binding(
                                get: { appState.settings.closeConnectionsOnSwitch },
                                set: { val in Task { await appState.setCoreOption { $0.closeConnectionsOnSwitch = val } } }
                            )
                        )
                        rowDivider
                        toggleRow(
                            title: s.settingIpv6Title,
                            subtitle: nil,
                            isOn: Binding(
                                get: { appState.settings.ipv6Enabled },
                                set: { val in Task { await appState.setCoreOption { $0.ipv6Enabled = val } } }
                            )
                        )
                        rowDivider
                        toggleRow(
                            title: s.settingGeoAutoUpdateTitle,
                            subtitle: nil,
                            isOn: Binding(
                                get: { appState.settings.geoAutoUpdate },
                                set: { val in Task { await appState.setCoreOption { $0.geoAutoUpdate = val } } }
                            )
                        )
                        rowDivider
                        HStack(spacing: 12) {
                            Text(s.settingDelayTestUrlTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            TextField("http://www.gstatic.com/generate_204", text: $delayUrlDraft)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .frame(width: 270)
                                .onSubmit { commitDelayUrl() }
                            Button(s.save) { commitDelayUrl() }
                                .pomeloGlassButton()
                        }
                        .padding(16)
                    }
                }

                // Section 3: Appearance & Language
                sectionHeader(s.secAppearance)
                PomeloSurfaceCard(cornerRadius: 18, padding: 0) {
                    VStack(spacing: 0) {
                        HStack {
                            Text(s.settingThemeTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Picker(
                                "",
                                selection: Binding(
                                    get: { appState.settings.theme },
                                    set: { appState.setTheme($0) }
                                )
                            ) {
                                Text(s.themeSystem).tag(ThemePreference.system)
                                Text(s.themeLight).tag(ThemePreference.light)
                                Text(s.themeDark).tag(ThemePreference.dark)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        .padding(16)
                        rowDivider
                        HStack {
                            Text(s.settingLanguageTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Picker(
                                "",
                                selection: Binding(
                                    get: { appState.settings.locale },
                                    set: { appState.setLocale($0) }
                                )
                            ) {
                                Text(s.langSystem).tag(AppLocalePreference.system)
                                Text("简体中文").tag(AppLocalePreference.zh)
                                Text("English").tag(AppLocalePreference.en)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        .padding(16)
                    }
                }

                // Section 4: macOS Integration
                sectionHeader(s.secMacIntegration)
                PomeloSurfaceCard(cornerRadius: 18, padding: 0) {
                    VStack(spacing: 0) {
                        toggleRow(
                            title: s.settingLaunchAtLoginTitle,
                            subtitle: nil,
                            isOn: Binding(
                                get: { appState.settings.launchAtLogin },
                                set: { appState.setLaunchAtLogin($0) }
                            )
                        )
                        rowDivider
                        toggleRow(
                            title: s.settingKeepInMenuBarTitle,
                            subtitle: s.settingKeepInMenuBarDesc,
                            isOn: Binding(
                                get: { appState.settings.keepRunningInMenuBar },
                                set: { appState.setKeepRunningInMenuBar($0) }
                            )
                        )
                        rowDivider
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.copyShellEnv)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.textPrimary)
                                Text(PomeloFormatters.shellExportCommand(mixedPort: appState.settings.mixedPort))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(palette.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                appState.copyToPasteboard(
                                    PomeloFormatters.shellExportCommand(mixedPort: appState.settings.mixedPort),
                                    toastMessage: s.copiedShellEnv
                                )
                            } label: {
                                Label(s.isEn ? "Copy" : "复制", systemImage: "doc.on.doc")
                            }
                            .pomeloGlassButton()
                        }
                        .padding(16)
                    }
                }

                // Section 5: Updates & About
                sectionHeader(s.secAboutUpdates)
                PomeloSurfaceCard(cornerRadius: 18, padding: 16) {
                    VStack(spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Pomelo for macOS")
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundStyle(palette.textPrimary)
                                Text("v\(MacUpdateService.currentBundleVersion()) · Core \(appState.coreVersion)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Spacer()
                            Button {
                                Task { await appState.checkForUpdates(silent: false) }
                            } label: {
                                HStack(spacing: 6) {
                                    if appState.isCheckingUpdates {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "arrow.down.circle")
                                    }
                                    Text(s.checkForUpdatesTitle)
                                }
                            }
                            .pomeloGlassButton(prominent: appState.availableUpdate != nil)
                            .disabled(appState.isCheckingUpdates)
                        }

                        Divider()

                        HStack(spacing: 12) {
                            Link("GitHub (ivan0525/Pomelo)", destination: URL(string: "https://github.com/ivan0525/Pomelo")!)
                            Text("·").foregroundStyle(palette.textMuted)
                            Link(s.isEn ? "Privacy Policy" : "隐私政策", destination: URL(string: "https://ivan0525.github.io/Pomelo/privacy.html")!)
                            Spacer()
                            Text("GPL-3.0")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.textMuted)
                        }
                        .font(.caption)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
        .pomeloScrollEdgeGlass()
        .task {
            await appState.refreshTunAuthStatusAsync()
        }
        .onChange(of: appState.settings.mixedPort) { _, newPort in
            portDraft = String(newPort)
        }
        .onChange(of: appState.settings.delayTestUrl) { _, newUrl in
            delayUrlDraft = newUrl
        }
        .sheet(isPresented: $showAdBlockAllowlist) {
            AdBlockAllowlistSheet(appState: appState)
        }
    }

    @ViewBuilder
    private func adBlockSettingRow(_ s: AppStrings) -> some View {
        let adBlock = appState.settings.adBlock
        let provider = appState.adBlockRuleProvider

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(s.settingAdBlockTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)

                        if appState.isSyncingAdBlock {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }

                    if appState.isSyncingAdBlock {
                        Text(s.adBlockSyncing)
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    } else if let err = appState.adBlockError, !err.isEmpty {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(palette.accentCoral)
                            .lineLimit(2)
                    } else if adBlock.enabled, let provider {
                        Text(s.adBlockActiveSummary(ruleCount: provider.ruleCount, updatedAt: provider.updatedAt))
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    } else if adBlock.enabled {
                        Text(s.adBlockPresetMeta(adBlock.preset))
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    } else {
                        Text(s.settingAdBlockDesc)
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    }
                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding(
                        get: { appState.settings.adBlock.enabled },
                        set: { val in Task { await appState.setAdBlockEnabled(val) } }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(appState.isSyncingAdBlock)
            }

            if adBlock.enabled {
                HStack(spacing: 10) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { appState.settings.adBlock.preset },
                            set: { preset in Task { await appState.setAdBlockPreset(preset) } }
                        )
                    ) {
                        Text(s.adBlockPresetBalanced).tag(AdBlockPreset.balanced)
                        Text(s.adBlockPresetStrict).tag(AdBlockPreset.strict)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 180)
                    .disabled(appState.isSyncingAdBlock)

                    Spacer()

                    Button {
                        Task { await appState.refreshAdBlockRuleSet() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .help(s.adBlockRefreshRules)
                    .pomeloGlassButton()
                    .disabled(appState.isSyncingAdBlock)

                    Button(s.adBlockAllowlistButton(count: adBlock.allowlist.count)) {
                        showAdBlockAllowlist = true
                    }
                    .font(.caption.weight(.semibold))
                    .pomeloGlassButton()
                }
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private func tunSettingRow(_ s: AppStrings) -> some View {
        let authStatus = appState.tunAuthStatus
        let badgeColor: Color = switch authStatus {
        case .authorized, .runningAsRoot: palette.accentMintDark
        case .needsUpdate: palette.accentYellowText
        case .notAuthorized: palette.textMuted
        }
        let badgeBg: Color = switch authStatus {
        case .authorized, .runningAsRoot: palette.accentMintBg
        case .needsUpdate: palette.accentYellowBg
        case .notAuthorized: palette.bgCardSoft
        }
        let badgeText: String = switch authStatus {
        case .authorized, .runningAsRoot: s.tunStatusAuthorized
        case .needsUpdate: s.tunStatusNeedsUpdate
        case .notAuthorized: s.tunStatusNotAuthorized
        }

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(s.settingTunTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)

                    Text(badgeText)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(badgeBg))
                }

                Text(s.settingTunDesc)
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }

            Spacer()

            if authStatus == .needsUpdate {
                Button(s.tunReauthorizeAction) {
                    appState.openTunAuthorizationWizard(fromConnect: false)
                }
                .font(.caption.weight(.semibold))
                .pomeloGlassButton()
            } else if authStatus == .authorized {
                Button(s.tunRevokeAction) {
                    Task { await appState.revokeTunAuthorization() }
                }
                .font(.caption.weight(.semibold))
                .pomeloGlassButton()
            }

            Toggle(
                "",
                isOn: Binding(
                    get: { appState.settings.tunEnabled },
                    set: { val in Task { await appState.setTunEnabled(val) } }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .padding(16)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(palette.textSecondary)
            .textCase(.uppercase)
            .padding(.leading, 4)
    }

    private var rowDivider: some View {
        Divider().padding(.horizontal, 16)
    }

    private func toggleRow(title: String, subtitle: String?, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                }
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(16)
    }

    private func commitPort() {
        guard let port = Int(portDraft.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1024...65535).contains(port) else {
            portDraft = String(appState.settings.mixedPort)
            return
        }
        Task { await appState.setMixedPort(port) }
    }

    private func commitDelayUrl() {
        let trimmed = delayUrlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: trimmed), u.scheme == "http" || u.scheme == "https" else {
            delayUrlDraft = appState.settings.delayTestUrl
            return
        }
        Task { await appState.setCoreOption { $0.delayTestUrl = trimmed } }
    }
}

private struct AdBlockAllowlistSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var domainDraft = ""
    @State private var validationError: String?

    var body: some View {
        let s = appState.strings
        let allowlist = appState.settings.adBlock.allowlist
        let recentlyBlocked = appState.recentBlockedDomains.filter { !appState.isDomainAllowlisted($0) }

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.adBlockAllowlistTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text(s.adBlockAllowlistSubtitle)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                Button(s.adBlockDone) {
                    dismiss()
                }
                .pomeloGlassButton()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField(s.adBlockAllowlistPlaceholder, text: $domainDraft)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .onSubmit { submitDomain(s) }
                    Button(s.adBlockAddAction) {
                        submitDomain(s)
                    }
                    .pomeloGlassButton(prominent: true)
                    .disabled(domainDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let validationError {
                    Text(validationError)
                        .font(.caption)
                        .foregroundStyle(palette.accentCoral)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if allowlist.isEmpty {
                        Text(s.adBlockAllowlistEmpty)
                            .font(.caption)
                            .foregroundStyle(palette.textMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 20)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(allowlist, id: \.self) { domain in
                                HStack {
                                    Text(domain)
                                        .font(.system(size: 13, design: .monospaced))
                                        .foregroundStyle(palette.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        Task { await appState.removeAdBlockAllowlistDomain(domain) }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(palette.accentCoral)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(palette.bgCardSoft)
                                )
                            }
                        }
                    }

                    if !recentlyBlocked.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(s.adBlockRecentlyBlockedTitle)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.textSecondary)
                                .textCase(.uppercase)

                            VStack(spacing: 6) {
                                ForEach(recentlyBlocked, id: \.self) { domain in
                                    HStack {
                                        Text(domain)
                                            .font(.system(size: 12.5, design: .monospaced))
                                            .foregroundStyle(palette.textSecondary)
                                            .lineLimit(1)
                                        Spacer()
                                        Button(s.adBlockAllowAction) {
                                            Task { _ = await appState.addAdBlockAllowlistDomain(domain) }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .pomeloGlassButton()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(palette.bgCardSoft.opacity(0.65))
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 460, height: 420)
        .onChange(of: domainDraft) { _, _ in
            validationError = nil
        }
    }

    private func submitDomain(_ s: AppStrings) {
        guard let normalized = AdBlockConfig.normalizeDomain(domainDraft) else {
            validationError = s.adBlockInvalidDomain
            return
        }
        if AdBlockConfig.normalizeAllowlist(appState.settings.adBlock.allowlist).contains(normalized) {
            validationError = s.adBlockDuplicateDomain
            return
        }
        validationError = nil
        domainDraft = ""
        Task {
            _ = await appState.addAdBlockAllowlistDomain(normalized)
        }
    }
}

import AppKit
import Darwin
import Foundation
import Observation
import PomeloCoreKit
import ServiceManagement
import SwiftUI

public enum PomeloSidebarDestination: String, CaseIterable, Identifiable, Sendable {
    case connect
    case proxies
    case profiles
    case connections
    case logs
    case rules
    case settings

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .connect: return "bolt.fill"
        case .proxies: return "globe"
        case .profiles: return "doc.text"
        case .connections: return "point.3.connected.trianglepath.dotted"
        case .logs: return "terminal"
        case .rules: return "arrow.triangle.branch"
        case .settings: return "gearshape"
        }
    }

    public func title(_ s: AppStrings) -> String {
        switch self {
        case .connect: return s.navConnect
        case .proxies: return s.navProxies
        case .profiles: return s.navProfiles
        case .connections: return s.navConnections
        case .logs: return s.navLogs
        case .rules: return s.navRules
        case .settings: return s.navSettings
        }
    }
}

public struct ToastMessage: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let text: String
    public let isError: Bool

    public init(id: UUID = UUID(), text: String, isError: Bool = false) {
        self.id = id
        self.text = text
        self.isError = isError
    }
}

@MainActor
@Observable
public final class PomeloAppState {
    public var selectedDestination: PomeloSidebarDestination = .connect
    public var settings: AppSettings
    public var profiles: [Profile]
    public var activeProfileId: String?

    public var vpnState: VpnState = VpnState()
    public var coreVersion: String = "mihomo v1.19.34"
    public var isElevated: Bool = false
    public var tunAuthStatus: TunAuthorizationStatus = .notAuthorized
    public var showTunAuthSheet: Bool = false
    public var isAuthorizingTun: Bool = false
    public var tunAuthError: String? = nil
    public var tunAuthTriggeredByConnect: Bool = false
    public var resolvedColorScheme: ColorScheme = .light

    public var proxies: [String: ProxyNode] = [:]
    public var groupOrder: [String] = []
    public var leafOrder: [String] = []
    public var hasExplicitGroups: Bool = true
    public var selectedGrouplessLeaf: String? = nil
    public var testingNodes: Set<String> = []
    public var testingGroups: Set<String> = []
    public var isTestingAll: Bool = false

    public var trafficHistory: [TrafficSample] = []
    public var currentTraffic: TrafficSample = TrafficSample()
    public var connectionSnapshot: ConnectionSnapshot = ConnectionSnapshot()
    public var logs: [LogEntry] = []
    public var logsPaused: Bool = false

    public var rules: [RoutingRuleItem] = []
    public var ruleProviders: [RuleProviderItem] = []
    public var isUpdatingGeo: Bool = false

    public var isSyncingAdBlock: Bool = false
    public var adBlockError: String? = nil
    public var adBlockBlockedCount: Int = 0
    public var recentBlockedDomains: [String] = []

    public var availableUpdate: AppReleaseInfo?
    public var showUpdateSheet: Bool = false
    public var isCheckingUpdates: Bool = false
    public var toast: ToastMessage?

    public let storage: PomeloStorage
    public let coreManager: CoreProcessManager
    public let subscriptionService: SubscriptionService
    public let updateService: MacUpdateService
    public let adBlockRuleService: AdBlockRuleService

    @ObservationIgnored private var apiClient: MihomoAPIClient?
    @ObservationIgnored private var apiClientSecret: String?
    @ObservationIgnored private var vpnStateTask: Task<Void, Never>?
    @ObservationIgnored private var trafficTask: Task<Void, Never>?
    @ObservationIgnored private var connectionsTask: Task<Void, Never>?
    @ObservationIgnored private var logsTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var appearanceObserver: NSKeyValueObservation?
    @ObservationIgnored nonisolated(unsafe) private var systemThemeObserver: NSObjectProtocol?
    @ObservationIgnored private var seenAdBlockConnectionIDs: Set<String> = []
    @ObservationIgnored private var profileSwitchGeneration: UInt64 = 0
    @ObservationIgnored private var connectGeneration: UInt64 = 0
    @ObservationIgnored private var previewCache: [String: CachedProfilePreview] = [:]

    private struct CachedProfilePreview {
        let fingerprint: String
        let isEn: Bool
        let preview: ParsedProxiesPreview
    }

    deinit {
        if let systemThemeObserver {
            DistributedNotificationCenter.default().removeObserver(systemThemeObserver)
        }
    }

    public init(
        storage: PomeloStorage = PomeloStorage(),
        coreManager: CoreProcessManager = CoreProcessManager(),
        updateService: MacUpdateService = MacUpdateService(),
        adBlockRuleService: AdBlockRuleService = AdBlockRuleService()
    ) {
        self.storage = storage
        self.coreManager = coreManager
        self.subscriptionService = SubscriptionService(storage: storage, coreManager: coreManager)
        self.updateService = updateService
        self.adBlockRuleService = adBlockRuleService

        try? storage.ensureDirectories()
        storage.seedGeoDatabasesIfNeeded()

        let loadedSettings = storage.loadSettings()
        self.settings = loadedSettings
        self.resolvedColorScheme = Self.resolveScheme(for: loadedSettings.theme)
        self.profiles = storage.loadProfiles()
        var loadedActiveId = storage.loadActiveProfileId()
        if let active = loadedActiveId, !profiles.contains(where: { $0.id == active }) {
            loadedActiveId = profiles.first?.id
        } else if loadedActiveId == nil {
            loadedActiveId = profiles.first?.id
        }
        self.activeProfileId = loadedActiveId

        startWatchingCoreState()
        Task {
            await bootstrapAsync()
        }
    }

    public var strings: AppStrings {
        AppStrings.resolve(settings.locale)
    }

    public var activeProfile: Profile? {
        guard let activeProfileId else { return nil }
        return profiles.first(where: { $0.id == activeProfileId })
    }

    public var resolvedOutbound: ResolvedOutbound {
        if settings.mode == .direct || settings.mode == .global {
            return ResolvedOutbound.resolve(proxies: proxies, groupOrder: groupOrder, mode: settings.mode)
        }
        if !hasExplicitGroups {
            let activeLeaf: String
            if !groupOrder.isEmpty {
                let resolved = ResolvedOutbound.resolve(proxies: proxies, groupOrder: groupOrder, mode: .rule)
                if resolved.leafNode != nil || proxies[resolved.leafNodeName] != nil {
                    activeLeaf = resolved.leafNodeName
                } else if let selected = selectedGrouplessLeaf, proxies[selected] != nil {
                    activeLeaf = selected
                } else {
                    activeLeaf = leafOrder.first ?? "DIRECT"
                }
            } else if let selected = selectedGrouplessLeaf, proxies[selected] != nil {
                activeLeaf = selected
            } else {
                activeLeaf = leafOrder.first ?? "DIRECT"
            }
            return ResolvedOutbound(
                primaryGroupName: "",
                leafNodeName: activeLeaf,
                leafNode: proxies[activeLeaf],
                chain: [activeLeaf]
            )
        }
        return ResolvedOutbound.resolve(proxies: proxies, groupOrder: groupOrder, mode: settings.mode)
    }

    // MARK: - Bootstrap & Streams

    private func bootstrapAsync() async {
        consumePendingUpdateResult()
        if let v = await coreManager.getCoreVersion() {
            coreVersion = v
        }
        await refreshTunAuthStatusAsync()
        if !vpnState.isConnected {
            await coreManager.clearStaleLoopbackSystemProxy()
        }
        await refreshPreviewFromActiveProfile()
        await checkForUpdates(silent: true)
    }

    public func refreshTunAuthStatusAsync() async {
        let bundledURL = coreManager.resolveCoreExecutableURL()
        let status = await TunPermissionService.statusAsync(bundledCoreURL: bundledURL)
        if tunAuthStatus != status {
            tunAuthStatus = status
        }
        if isElevated != status.isReady {
            isElevated = status.isReady
        }
    }

    public func refreshTunAuthStatus() {
        let status = TunPermissionService.status(bundledCoreURL: coreManager.resolveCoreExecutableURL())
        if tunAuthStatus != status {
            tunAuthStatus = status
        }
        if isElevated != status.isReady {
            isElevated = status.isReady
        }
    }

    private func startWatchingCoreState() {
        vpnStateTask?.cancel()
        vpnStateTask = Task { [weak self] in
            guard let self else { return }
            let stream = self.coreManager.watchVpnState()
            for await nextState in stream {
                await MainActor.run {
                    self.handleVpnStateTransition(nextState)
                }
            }
        }
    }

    private func handleVpnStateTransition(_ next: VpnState) {
        let wasConnected = vpnState.isConnected
        vpnState = next
        if let version = next.coreVersion, !version.isEmpty {
            coreVersion = version
        }

        if next.isConnected, let addr = next.controllerAddress {
            let normalizedAddr = MihomoAPIClient.normalizeBaseURL(addr)
            let nextSecret = next.controllerSecret ?? ""
            if apiClient?.baseURL != normalizedAddr || apiClientSecret != nextSecret || !wasConnected {
                let client = MihomoAPIClient(
                    baseURL: addr,
                    secret: nextSecret
                )
                apiClient = client
                apiClientSecret = nextSecret
                startTelemetryStreams(client: client)
                let expectedProfileId = activeProfileId
                Task {
                    await refreshProxiesAndRules(expectedProfileId: expectedProfileId)
                }
            }
        } else if !next.isConnected && next.status != .connecting {
            stopTelemetryStreams()
            apiClient = nil
            apiClientSecret = nil
            currentTraffic = TrafficSample()
            resetAdBlockSessionMetrics()
            if next.status == .error {
                Task { await coreManager.clearStaleLoopbackSystemProxy() }
                if let msg = next.errorMessage, !msg.isEmpty {
                    showToast(msg, isError: true)
                }
            }
        }
    }

    private func startTelemetryStreams(client: MihomoAPIClient) {
        stopTelemetryStreams()

        trafficTask = Task { [weak self] in
            let stream = client.watchTraffic()
            for await sample in stream {
                guard let self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.currentTraffic = sample
                    self.trafficHistory.append(sample)
                    if self.trafficHistory.count > 60 {
                        self.trafficHistory.removeFirst(self.trafficHistory.count - 60)
                    }
                }
            }
        }

        connectionsTask = Task { [weak self] in
            let stream = client.watchConnections(intervalMs: 1000)
            for await snap in stream {
                guard let self, !Task.isCancelled else { break }
                await MainActor.run {
                    self.connectionSnapshot = snap
                    self.recordAdBlockTelemetry(from: snap)
                }
            }
        }

        logsTask = Task { [weak self] in
            let stream = client.watchLogs(level: .info)
            for await entry in stream {
                guard let self, !Task.isCancelled else { break }
                await MainActor.run {
                    guard !self.logsPaused else { return }
                    self.logs.append(entry)
                    if self.logs.count > 500 {
                        self.logs.removeFirst(self.logs.count - 500)
                    }
                }
            }
        }
    }

    private func stopTelemetryStreams() {
        trafficTask?.cancel()
        trafficTask = nil
        connectionsTask?.cancel()
        connectionsTask = nil
        logsTask?.cancel()
        logsTask = nil
    }

    // MARK: - Connection Control

    public func toggleConnection() async {
        if vpnState.isConnected || vpnState.isConnecting {
            await disconnect()
        } else {
            await connect()
        }
    }

    public func connect() async {
        let s = strings
        guard let profile = activeProfile else {
            showToast(s.noActiveProfileHint, isError: true)
            selectedDestination = .profiles
            return
        }

        connectGeneration &+= 1
        let myConnectGeneration = connectGeneration

        refreshTunAuthStatus()
        if settings.tunEnabled && !tunAuthStatus.isReady {
            tunAuthTriggeredByConnect = true
            tunAuthError = nil
            showTunAuthSheet = true
            return
        }

        let usePrivilegedHelper = settings.tunEnabled && tunAuthStatus == .authorized
        let homeDir = activeCoreHomeDirectory
        let runtimeURL = activeRuntimeYamlURL

        var adBlockOpts: CoreAdBlockOptions? = nil
        if settings.adBlock.enabled {
            if !AdBlockRuleService.hasValidCache(homeDir: homeDir, preset: settings.adBlock.preset) {
                isSyncingAdBlock = true
                defer { isSyncingAdBlock = false }
                do {
                    try await ensureAdBlockCache(preset: settings.adBlock.preset, forceRefresh: false)
                    adBlockError = nil
                } catch {
                    adBlockError = error.localizedDescription
                    showToast(error.localizedDescription, isError: true)
                }
            }
            if AdBlockRuleService.hasValidCache(homeDir: homeDir, preset: settings.adBlock.preset) {
                adBlockOpts = CoreAdBlockOptions(config: settings.adBlock)
            }
        }

        guard myConnectGeneration == connectGeneration, activeProfileId == profile.id else {
            return
        }

        let port = CoreProcessManager.pickAvailablePort(preferred: 19090)
        let controllerAddr = "127.0.0.1:\(port)"
        let secret = CoreProcessManager.generateControllerSecret()
        var runtimeOpts = CoreRuntimeOptions(
            controllerAddress: controllerAddr,
            controllerSecret: secret,
            settings: settings
        )
        runtimeOpts.adBlock = adBlockOpts

        storage.seedGeoDatabasesIfNeeded()

        do {
            try await coreManager.buildRuntimeYAML(
                inputURL: URL(fileURLWithPath: profile.filePath),
                outputURL: runtimeURL,
                options: runtimeOpts,
                isEn: s.isEn
            )
        } catch {
            if myConnectGeneration == connectGeneration {
                showToast(error.localizedDescription, isError: true)
            }
            return
        }

        guard myConnectGeneration == connectGeneration, activeProfileId == profile.id else {
            return
        }

        trafficHistory.removeAll()
        logs.removeAll()
        resetAdBlockSessionMetrics()

        let result = await coreManager.start(
            homeDir: homeDir,
            runtimeConfigURL: runtimeURL,
            controllerAddress: controllerAddr,
            controllerSecret: secret,
            systemProxyPort: settings.systemProxyEnabled ? settings.mixedPort : nil,
            usePrivilegedHelper: usePrivilegedHelper
        )

        guard myConnectGeneration == connectGeneration else {
            return
        }

        if result.isConnected {
            showToast(s.connected)
        } else if let msg = result.errorMessage {
            showToast(msg, isError: true)
        }
    }

    public func disconnect() async {
        connectGeneration &+= 1
        await coreManager.stop()
        await coreManager.clearStaleLoopbackSystemProxy()
        showToast(strings.stoppedStatus)
    }

    public func restartIfConnected() async {
        guard vpnState.isConnected else { return }
        await connect()
    }

    public func shutdownSynchronously() {
        stopTelemetryStreams()
        coreManager.terminateSynchronously()
    }

    /// Gracefully stops the core process and clears any leftover loopback system proxy
    /// before terminating for an in-place OTA update.
    public func prepareForSelfUpdateExit() async {
        connectGeneration &+= 1
        stopTelemetryStreams()
        await coreManager.stop()
        await coreManager.clearStaleLoopbackSystemProxy()
    }

    /// Ends attached modal sheets (which otherwise make AppKit abort `NSApp.terminate(_:)`)
    /// and exits the app after `prepareForSelfUpdateExit()` has already stopped `pomelo-core`.
    public func terminateForSelfUpdate() {
        showUpdateSheet = false
        for window in NSApp.windows {
            for sheet in window.sheets {
                window.endSheet(sheet)
                sheet.orderOut(nil)
            }
        }
        if NSApp.modalWindow != nil {
            NSApp.abortModal()
        }
        DispatchQueue.main.async {
            NSApp.terminate(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            NSApp.terminate(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.shutdownSynchronously()
            UserDefaults.standard.synchronize()
            Darwin.exit(0)
        }
    }

    // MARK: - Proxies & Latency

    private func fileFingerprint(for path: String) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else {
            return nil
        }
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? -1
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size):\(mtime)"
    }

    private func cachedPreview(for profile: Profile) -> ParsedProxiesPreview? {
        guard let entry = previewCache[profile.filePath],
              entry.isEn == strings.isEn,
              let fp = fileFingerprint(for: profile.filePath),
              entry.fingerprint == fp else {
            return nil
        }
        return entry.preview
    }

    private func storePreviewCache(for profile: Profile, preview: ParsedProxiesPreview) {
        guard preview.valid, let fp = fileFingerprint(for: profile.filePath) else { return }
        previewCache[profile.filePath] = CachedProfilePreview(
            fingerprint: fp,
            isEn: strings.isEn,
            preview: preview
        )
    }

    private func loadPreview(for profile: Profile) async -> ParsedProxiesPreview? {
        if let hit = cachedPreview(for: profile) {
            return hit
        }
        guard let content = storage.readProfileContent(profile) else {
            previewCache.removeValue(forKey: profile.filePath)
            return nil
        }
        guard let preview = try? await coreManager.inspectConfig(content: content, isEn: strings.isEn),
              preview.valid else {
            previewCache.removeValue(forKey: profile.filePath)
            return nil
        }
        storePreviewCache(for: profile, preview: preview)
        return preview
    }

    private func clearProxyAndRuleState() {
        proxies = [:]
        groupOrder = []
        leafOrder = []
        hasExplicitGroups = true
        selectedGrouplessLeaf = nil
        rules = []
        ruleProviders = []
    }

    private func applyPreviewSnapshot(_ preview: ParsedProxiesPreview) {
        hasExplicitGroups = preview.groupCount > 0
        proxies = preview.proxies
        groupOrder = preview.groupOrder
        leafOrder = preview.leafOrder
        if hasExplicitGroups {
            selectedGrouplessLeaf = nil
        } else if let selected = selectedGrouplessLeaf, leafOrder.contains(selected) {
            selectedGrouplessLeaf = selected
        } else {
            selectedGrouplessLeaf = leafOrder.first
        }
    }

    public func refreshPreviewFromActiveProfile(expectedGeneration: UInt64? = nil) async {
        guard let profile = activeProfile else {
            if !vpnState.isConnected {
                clearProxyAndRuleState()
            }
            return
        }
        guard !vpnState.isConnected else { return }
        let targetId = profile.id
        let preview = await loadPreview(for: profile)
        if let expectedGeneration, expectedGeneration != profileSwitchGeneration {
            return
        }
        guard !vpnState.isConnected, activeProfileId == targetId else { return }
        if let preview {
            applyPreviewSnapshot(preview)
        } else {
            clearProxyAndRuleState()
        }
    }

    private func refreshProxiesAndRules(expectedProfileId: String? = nil) async {
        async let proxiesTask: Void = refreshProxiesFromCore(expectedProfileId: expectedProfileId)
        async let rulesTask: Void = refreshRulesAndProviders(expectedProfileId: expectedProfileId)
        _ = await (proxiesTask, rulesTask)
    }

    public func refreshProxiesFromCore(expectedProfileId: String? = nil) async {
        guard let apiClient else {
            await refreshPreviewFromActiveProfile()
            return
        }
        let targetProfile = activeProfile
        do {
            let map = try await apiClient.getProxies()
            if let expectedProfileId, activeProfileId != expectedProfileId {
                return
            }
            guard self.apiClient === apiClient else { return }

            proxies = map
            if let profile = targetProfile,
               let preview = await loadPreview(for: profile) {
                if let expectedProfileId, activeProfileId != expectedProfileId {
                    return
                }
                hasExplicitGroups = preview.groupCount > 0
                leafOrder = preview.leafOrder
                let matchedOrder = preview.groupOrder.filter { map[$0] != nil }
                if !matchedOrder.isEmpty {
                    groupOrder = matchedOrder
                } else {
                    groupOrder = map.values
                        .filter { $0.isGroup && !$0.hidden && $0.name.uppercased() != "GLOBAL" }
                        .map(\.name)
                        .sorted()
                }
            } else {
                let derivedGroups = map.values
                    .filter { $0.isGroup && !$0.hidden && $0.name.uppercased() != "GLOBAL" }
                    .map(\.name)
                    .sorted()
                hasExplicitGroups = !derivedGroups.isEmpty
                groupOrder = derivedGroups
            }

            if !hasExplicitGroups {
                if let selected = selectedGrouplessLeaf,
                   !selected.isEmpty,
                   proxies[selected] != nil,
                   let backingGroup = groupOrder.first,
                   map[backingGroup]?.now != selected {
                    try? await apiClient.selectProxy(groupName: backingGroup, proxyName: selected)
                    let refreshed = try await apiClient.getProxies()
                    if expectedProfileId == nil || activeProfileId == expectedProfileId {
                        proxies = refreshed
                    }
                } else if let backingGroup = groupOrder.first,
                          let liveNow = proxies[backingGroup]?.now,
                          !liveNow.isEmpty {
                    selectedGrouplessLeaf = liveNow
                }
            }
        } catch {
            if vpnState.isConnected && self.apiClient === apiClient {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    public func selectGrouplessNode(_ nodeName: String) async {
        selectedGrouplessLeaf = nodeName
        guard vpnState.isConnected, let backingGroup = groupOrder.first else { return }
        await selectProxy(groupName: backingGroup, proxyName: nodeName)
    }

    public func selectProxy(groupName: String, proxyName: String) async {
        if let existing = proxies[groupName] {
            var updated = existing
            updated.now = proxyName
            proxies[groupName] = updated
        }

        guard let apiClient else { return }
        do {
            try await apiClient.selectProxy(groupName: groupName, proxyName: proxyName)
            if settings.closeConnectionsOnSwitch {
                try? await apiClient.closeAllConnections()
            }
            await refreshProxiesFromCore()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func unfixProxy(groupName: String) async {
        guard let apiClient else { return }
        do {
            try await apiClient.unfixProxy(groupName: groupName)
            await refreshProxiesFromCore()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func testNodeDelay(_ nodeName: String) async {
        guard !testingNodes.contains(nodeName) else { return }
        testingNodes.insert(nodeName)
        defer { testingNodes.remove(nodeName) }

        if vpnState.isConnected, let apiClient {
            let delay = await apiClient.testProxyDelay(
                proxyName: nodeName,
                url: settings.delayTestUrl,
                timeoutMs: 5000
            )
            if var node = proxies[nodeName] {
                node.history.append(ProxyHistoryEntry(time: Date(), delay: delay > 0 ? delay : 0))
                proxies[nodeName] = node
            }
            return
        }

        guard proxies[nodeName] != nil || nodeName.uppercased() == "DIRECT" else {
            showToast(strings.noActiveProfileHint)
            return
        }

        let delay = await OfflineLatencyTester.measureNodeDelay(
            nodeName: nodeName,
            proxies: proxies,
            delayTestUrl: settings.delayTestUrl
        )
        let now = Date()
        if var node = proxies[nodeName] {
            node.history.append(ProxyHistoryEntry(time: now, delay: delay > 0 ? delay : 0))
            proxies[nodeName] = node
        }
        refreshGroupDelaysOffline(forGroups: allGroupNames, now: now)
    }

    public func testGroupDelays(_ groupName: String) async {
        guard !testingGroups.contains(groupName) else { return }
        testingGroups.insert(groupName)
        defer { testingGroups.remove(groupName) }

        if vpnState.isConnected, let apiClient {
            _ = try? await apiClient.testGroupDelay(
                groupName: groupName,
                url: settings.delayTestUrl,
                timeoutMs: 5000
            )
            await refreshProxiesFromCore()
            return
        }

        guard proxies[groupName] != nil else {
            showToast(strings.noActiveProfileHint)
            return
        }

        var leaves: [String] = []
        var nestedGroups: [String] = []
        var visited: Set<String> = []
        collectMembersRecursively(groupName: groupName, leaves: &leaves, groups: &nestedGroups, visited: &visited)

        let results = await OfflineLatencyTester.measureBatch(
            leafNames: leaves,
            proxies: proxies,
            delayTestUrl: settings.delayTestUrl
        )
        let now = Date()
        applyOfflineDelayResults(leafDelays: results, groups: nestedGroups, now: now)
    }

    public func testAllDelays() async {
        guard !isTestingAll else { return }
        isTestingAll = true
        defer { isTestingAll = false }

        if vpnState.isConnected, let apiClient {
            let targetGroups = groupOrder
            await withTaskGroup(of: Void.self) { group in
                for name in targetGroups {
                    group.addTask {
                        _ = try? await apiClient.testGroupDelay(
                            groupName: name,
                            url: self.settings.delayTestUrl,
                            timeoutMs: 5000
                        )
                    }
                }
            }
            await refreshProxiesFromCore()
            return
        }

        guard !proxies.isEmpty else {
            showToast(strings.noActiveProfileHint)
            return
        }

        var leaves = leafOrder
        for (name, node) in proxies where !node.isGroup {
            leaves.append(name)
        }
        let results = await OfflineLatencyTester.measureBatch(
            leafNames: leaves,
            proxies: proxies,
            delayTestUrl: settings.delayTestUrl
        )
        let now = Date()
        applyOfflineDelayResults(leafDelays: results, groups: allGroupNames, now: now)
    }

    private var allGroupNames: [String] {
        var names = groupOrder
        for (name, node) in proxies where node.isGroup && !names.contains(name) {
            names.append(name)
        }
        return names
    }

    private func collectMembersRecursively(
        groupName: String,
        leaves: inout [String],
        groups: inout [String],
        visited: inout Set<String>
    ) {
        guard visited.insert(groupName).inserted, let node = proxies[groupName] else { return }
        if node.isGroup {
            groups.append(groupName)
            for member in node.all {
                if let child = proxies[member], child.isGroup {
                    collectMembersRecursively(groupName: member, leaves: &leaves, groups: &groups, visited: &visited)
                } else {
                    leaves.append(member)
                }
            }
        } else {
            leaves.append(groupName)
        }
    }

    private func applyOfflineDelayResults(
        leafDelays: [String: Int],
        groups: [String],
        now: Date
    ) {
        var updated = proxies
        for (name, delay) in leafDelays {
            if var node = updated[name] {
                node.history.append(ProxyHistoryEntry(time: now, delay: delay > 0 ? delay : 0))
                updated[name] = node
            }
        }
        proxies = updated
        refreshGroupDelaysOffline(forGroups: groups, now: now)
    }

    private func refreshGroupDelaysOffline(forGroups groups: [String], now: Date) {
        var updated = proxies
        for groupName in groups {
            guard var groupNode = updated[groupName], groupNode.isGroup else { continue }
            let mode: ProxyMode = groupName.uppercased() == "GLOBAL" ? .global : .rule
            let resolved = ResolvedOutbound.resolve(proxies: updated, groupOrder: [groupName], mode: mode)
            var groupDelay = resolved.leafNode?.latestDelay
            if groupDelay == nil || (groupDelay ?? -1) <= 0 {
                let bestPositive = groupNode.all
                    .compactMap { updated[$0]?.latestDelay }
                    .filter { $0 > 0 }
                    .min()
                groupDelay = bestPositive
            }
            groupNode.history.append(ProxyHistoryEntry(time: now, delay: (groupDelay ?? 0) > 0 ? groupDelay! : 0))
            updated[groupName] = groupNode
        }
        proxies = updated
    }

    // MARK: - Profiles

    public func importSubscriptionURL(url: String, customName: String?) async throws {
        let (profile, preview) = try await subscriptionService.importFromURL(
            url: url,
            customName: customName,
            isEn: strings.isEn
        )
        storePreviewCache(for: profile, preview: preview)
        try upsertAndSelectProfile(profile)
        showToast(strings.isEn ? "Imported \(profile.name)" : "已导入 \(profile.name)")
    }

    public func importLocalContent(name: String, content: String) async throws {
        let (profile, preview) = try await subscriptionService.importFromLocalContent(
            name: name,
            rawContent: content,
            isEn: strings.isEn
        )
        storePreviewCache(for: profile, preview: preview)
        try upsertAndSelectProfile(profile)
        showToast(strings.isEn ? "Imported \(profile.name)" : "已导入 \(profile.name)")
    }

    public func updateProfile(_ profile: Profile) async {
        guard let url = profile.url, !url.isEmpty else { return }
        do {
            let (updated, preview) = try await subscriptionService.importFromURL(
                url: url,
                customName: profile.name,
                existingId: profile.id,
                isEn: strings.isEn
            )
            storePreviewCache(for: updated, preview: preview)
            if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
                profiles[idx] = updated
                try storage.saveProfiles(profiles)
            }
            if activeProfileId == profile.id {
                await applyActiveProfileTransition(closeExistingConnections: settings.closeConnectionsOnSwitch)
            }
            showToast(strings.isEn ? "Updated \(profile.name)" : "已更新 \(profile.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func updateAllProfiles() async {
        let remotes = profiles.filter(\.isRemote)
        for p in remotes {
            await updateProfile(p)
        }
    }

    public func selectProfile(_ profile: Profile) async {
        guard activeProfileId != profile.id || proxies.isEmpty else { return }
        activeProfileId = profile.id
        try? storage.saveActiveProfileId(profile.id)
        await applyActiveProfileTransition(closeExistingConnections: settings.closeConnectionsOnSwitch)
    }

    public func renameProfile(_ profile: Profile, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[idx].name = trimmed
        try? storage.saveProfiles(profiles)
    }

    public func saveProfileContent(_ profile: Profile, newContent: String) async throws {
        let preview = try await coreManager.inspectConfig(content: newContent, isEn: strings.isEn)
        guard preview.valid else {
            throw SubscriptionImportError(preview.error ?? "Invalid YAML")
        }
        let contentToSave = (preview.convertedYaml?.isEmpty == false) ? preview.convertedYaml! : newContent
        _ = try storage.writeProfileFile(id: profile.id, content: contentToSave)
        storePreviewCache(for: profile, preview: preview)
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx].nodeCount = preview.nodeCount
            profiles[idx].updatedAt = Date()
            try? storage.saveProfiles(profiles)
        }
        if activeProfileId == profile.id {
            await applyActiveProfileTransition(closeExistingConnections: settings.closeConnectionsOnSwitch)
        }
    }

    public func deleteProfile(_ profile: Profile) async {
        let wasActive = (activeProfileId == profile.id)
        previewCache.removeValue(forKey: profile.filePath)
        storage.deleteProfileFile(profile)
        profiles.removeAll { $0.id == profile.id }
        try? storage.saveProfiles(profiles)

        let activeMissing = activeProfileId == nil || !profiles.contains(where: { $0.id == activeProfileId })
        if wasActive || activeMissing {
            activeProfileId = profiles.first?.id
            try? storage.saveActiveProfileId(activeProfileId)
            await applyActiveProfileTransition(closeExistingConnections: true)
        }
    }

    private func applyActiveProfileTransition(closeExistingConnections: Bool) async {
        profileSwitchGeneration &+= 1
        let generation = profileSwitchGeneration
        selectedGrouplessLeaf = nil

        guard let profile = activeProfile else {
            clearProxyAndRuleState()
            if vpnState.isConnected || vpnState.isConnecting {
                await disconnect()
            }
            return
        }

        if let cached = cachedPreview(for: profile) {
            applyPreviewSnapshot(cached)
        } else {
            proxies = [:]
            groupOrder = []
            leafOrder = []
        }

        if vpnState.isConnected {
            await applyCoreConfigChange(
                closeExistingConnections: closeExistingConnections,
                expectedGeneration: generation
            )
        } else if vpnState.isConnecting {
            await connect()
        } else {
            await refreshPreviewFromActiveProfile(expectedGeneration: generation)
        }
    }

    private func upsertAndSelectProfile(_ profile: Profile) throws {
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx] = profile
        } else {
            profiles.insert(profile, at: 0)
        }
        activeProfileId = profile.id
        try storage.saveProfiles(profiles)
        try storage.saveActiveProfileId(profile.id)

        Task {
            await applyActiveProfileTransition(closeExistingConnections: settings.closeConnectionsOnSwitch)
        }
    }

    public func handleDeepLink(_ url: URL) {
        guard let parsed = SubscriptionService.parseDeepLink(url) else { return }
        selectedDestination = .profiles
        Task {
            do {
                try await importSubscriptionURL(url: parsed.subscriptionURL, customName: parsed.customName)
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Connections, Rules & Logs

    public func closeConnection(id: String) async {
        guard let apiClient else { return }
        try? await apiClient.closeConnection(id: id)
    }

    public func closeAllConnections() async {
        guard let apiClient else { return }
        try? await apiClient.closeAllConnections()
    }

    public func refreshRulesAndProviders(expectedProfileId: String? = nil) async {
        guard let apiClient else { return }
        do {
            async let rulesTask = apiClient.getRules()
            async let providersTask = apiClient.getRuleProviders()
            let (r, p) = try await (rulesTask, providersTask)
            if let expectedProfileId, activeProfileId != expectedProfileId {
                return
            }
            guard self.apiClient === apiClient else { return }
            rules = r
            ruleProviders = p
        } catch {
            if vpnState.isConnected && self.apiClient === apiClient {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    public func updateRuleProvider(name: String) async {
        guard let apiClient else { return }
        do {
            try await apiClient.updateRuleProvider(name: name)
            await refreshRulesAndProviders()
            showToast(strings.isEn ? "Updated \(name)" : "已更新规则集 \(name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func updateGeoDatabasesNow() async {
        guard let apiClient else {
            showToast(strings.connectFirstHint)
            return
        }
        guard !isUpdatingGeo else { return }
        isUpdatingGeo = true
        defer { isUpdatingGeo = false }
        do {
            try await apiClient.updateGeoDatabases()
            showToast(strings.isEn ? "GeoIP & GeoSite updated" : "GeoIP / GeoSite 已更新")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Settings

    private func persistSettings() {
        try? storage.saveSettings(settings)
    }

    public func setMode(_ mode: ProxyMode) async {
        guard settings.mode != mode else { return }
        settings.mode = mode
        persistSettings()
        if vpnState.isConnected, let apiClient {
            try? await apiClient.setMode(mode)
            if settings.closeConnectionsOnSwitch {
                try? await apiClient.closeAllConnections()
            }
            await refreshProxiesFromCore()
        }
    }

    public func setSystemProxyEnabled(_ enabled: Bool) {
        settings.systemProxyEnabled = enabled
        persistSettings()
        if vpnState.isConnected {
            _ = coreManager.setSystemProxyLive(enabled: enabled, port: settings.mixedPort)
        } else if !enabled {
            Task { await coreManager.clearStaleLoopbackSystemProxy() }
        }
    }

    public func setTunEnabled(_ enabled: Bool) async {
        let s = strings
        if enabled {
            refreshTunAuthStatus()
            if !tunAuthStatus.isReady {
                tunAuthTriggeredByConnect = false
                tunAuthError = nil
                showTunAuthSheet = true
                return
            }
            settings.tunEnabled = true
            persistSettings()
            await restartIfConnected()
            showToast(s.tunEnabledToast)
        } else {
            settings.tunEnabled = false
            persistSettings()
            await restartIfConnected()
            showToast(s.tunDisabledToast)
        }
    }

    public func openTunAuthorizationWizard(fromConnect: Bool = false) {
        refreshTunAuthStatus()
        tunAuthTriggeredByConnect = fromConnect
        tunAuthError = nil
        showTunAuthSheet = true
    }

    public func authorizeAndEnableTun() async {
        let s = strings
        guard !isAuthorizingTun else { return }
        guard let bundledURL = coreManager.resolveCoreExecutableURL() else {
            tunAuthError = CoreProcessError.binaryNotFound.localizedDescription
            return
        }

        isAuthorizingTun = true
        tunAuthError = nil
        let result = await TunPermissionService.grantAuthorization(bundledCoreURL: bundledURL, isEn: s.isEn)
        isAuthorizingTun = false
        refreshTunAuthStatus()

        switch result {
        case .succeeded:
            showTunAuthSheet = false
            settings.tunEnabled = true
            persistSettings()
            if tunAuthTriggeredByConnect || vpnState.isConnected {
                tunAuthTriggeredByConnect = false
                await connect()
            } else {
                showToast(s.tunEnabledToast)
            }
        case .cancelled:
            showTunAuthSheet = false
            tunAuthTriggeredByConnect = false
            showToast(s.tunAuthCancelledToast)
        case .failed(let message):
            tunAuthError = message
        }
    }

    public func fallbackToSystemProxyAndConnect() async {
        tunAuthTriggeredByConnect = false
        tunAuthError = nil
        showTunAuthSheet = false
        settings.tunEnabled = false
        settings.systemProxyEnabled = true
        persistSettings()
        await connect()
    }

    public func revokeTunAuthorization() async {
        let s = strings
        if settings.tunEnabled {
            settings.tunEnabled = false
            persistSettings()
            await restartIfConnected()
        }
        let result = await TunPermissionService.revokeAuthorization(isEn: s.isEn)
        refreshTunAuthStatus()
        switch result {
        case .succeeded:
            showToast(s.tunAuthRevokedToast)
        case .cancelled:
            showToast(s.tunAuthCancelledToast)
        case .failed(let message):
            showToast(message, isError: true)
        }
    }

    public func setBypassSettings(lan: Bool? = nil, cn: Bool? = nil) async {
        if let lan { settings.bypassLan = lan }
        if let cn { settings.bypassCn = cn }
        persistSettings()
        await applyCoreConfigChange()
    }

    public func setMixedPort(_ port: Int) async {
        let clamped = min(max(port, 1024), 65535)
        settings.mixedPort = clamped
        persistSettings()
        await restartIfConnected()
    }

    public func setCoreOption(_ mutate: (inout AppSettings) -> Void) async {
        mutate(&settings)
        persistSettings()
        await restartIfConnected()
    }

    // MARK: - AdBlock

    public var adBlockRuleProvider: RuleProviderItem? {
        ruleProviders.first { $0.name == "pomelo_adblock" }
    }

    private var activeCoreHomeDirectory: URL {
        settings.tunEnabled ? storage.tunCoreHomeDirectory : storage.coreHomeDirectory
    }

    private var activeRuntimeYamlURL: URL {
        activeCoreHomeDirectory.appendingPathComponent("runtime.yaml", isDirectory: false)
    }

    public static func isAdBlockConnection(_ item: ConnectionItem) -> Bool {
        let hasReject = item.chains.contains { chain in
            let upper = chain.uppercased()
            return upper == "REJECT" || upper == "REJECT-DROP"
        }
        guard hasReject else { return false }
        return item.rulePayload.lowercased().contains("pomelo_adblock")
            || item.rule.lowercased().contains("pomelo_adblock")
    }

    public func isDomainAllowlisted(_ raw: String) -> Bool {
        guard let host = AdBlockConfig.normalizeDomain(raw) else { return false }
        let allowed = AdBlockConfig.normalizeAllowlist(settings.adBlock.allowlist)
        return allowed.contains { entry in
            host == entry || host.hasSuffix(".\(entry)")
        }
    }

    private func recordAdBlockTelemetry(from snap: ConnectionSnapshot) {
        for item in snap.connections where Self.isAdBlockConnection(item) {
            if seenAdBlockConnectionIDs.insert(item.id).inserted {
                adBlockBlockedCount = seenAdBlockConnectionIDs.count
            }
            if let host = AdBlockConfig.normalizeDomain(item.metadata.host) {
                if recentBlockedDomains.first != host {
                    recentBlockedDomains.removeAll { $0 == host }
                    recentBlockedDomains.insert(host, at: 0)
                    if recentBlockedDomains.count > 30 {
                        recentBlockedDomains.removeLast(recentBlockedDomains.count - 30)
                    }
                }
            }
        }
    }

    private func resetAdBlockSessionMetrics() {
        seenAdBlockConnectionIDs.removeAll()
        adBlockBlockedCount = 0
        recentBlockedDomains.removeAll()
    }

    private func ensureAdBlockCache(preset: AdBlockPreset, forceRefresh: Bool) async throws {
        _ = try await adBlockRuleService.ensureRuleSet(
            homeDir: storage.coreHomeDirectory,
            preset: preset,
            forceRefresh: forceRefresh
        )
        if settings.tunEnabled {
            _ = try AdBlockRuleService.copyCachedRuleSet(
                from: storage.coreHomeDirectory,
                to: storage.tunCoreHomeDirectory,
                preset: preset
            )
        }
    }

    private func applyCoreConfigChange(
        closeExistingConnections: Bool = false,
        expectedGeneration: UInt64? = nil
    ) async {
        guard vpnState.isConnected else { return }
        guard let profile = activeProfile,
              let controllerAddr = vpnState.controllerAddress,
              let secret = vpnState.controllerSecret else {
            await restartIfConnected()
            return
        }

        let homeDir = activeCoreHomeDirectory
        let runtimeURL = activeRuntimeYamlURL
        var adBlockOpts: CoreAdBlockOptions? = nil
        if settings.adBlock.enabled {
            if !AdBlockRuleService.hasValidCache(homeDir: homeDir, preset: settings.adBlock.preset) {
                try? await ensureAdBlockCache(preset: settings.adBlock.preset, forceRefresh: false)
            }
            if AdBlockRuleService.hasValidCache(homeDir: homeDir, preset: settings.adBlock.preset) {
                adBlockOpts = CoreAdBlockOptions(config: settings.adBlock)
            }
        }

        var runtimeOpts = CoreRuntimeOptions(
            controllerAddress: controllerAddr,
            controllerSecret: secret,
            settings: settings
        )
        runtimeOpts.adBlock = adBlockOpts

        do {
            try await coreManager.buildRuntimeYAML(
                inputURL: URL(fileURLWithPath: profile.filePath),
                outputURL: runtimeURL,
                options: runtimeOpts,
                isEn: strings.isEn
            )
        } catch {
            if expectedGeneration == nil || expectedGeneration == profileSwitchGeneration {
                showToast(error.localizedDescription, isError: true)
            }
            return
        }

        if let expectedGeneration, expectedGeneration != profileSwitchGeneration {
            return
        }

        do {
            try await coreManager.reloadConfig(configURL: runtimeURL)
        } catch {
            if let expectedGeneration, expectedGeneration != profileSwitchGeneration {
                return
            }
            if !vpnState.isConnected {
                await restartIfConnected()
                return
            }
            if let apiClient {
                do {
                    try await apiClient.reloadConfig(path: runtimeURL.path, force: true)
                } catch {
                    showToast(error.localizedDescription, isError: true)
                    return
                }
            } else {
                showToast(error.localizedDescription, isError: true)
                return
            }
        }

        if let expectedGeneration, expectedGeneration != profileSwitchGeneration {
            return
        }
        if closeExistingConnections, let apiClient {
            try? await apiClient.closeAllConnections()
        }
        await refreshProxiesAndRules(expectedProfileId: profile.id)
    }

    public func setAdBlockEnabled(_ enabled: Bool) async {
        if enabled {
            guard !isSyncingAdBlock else { return }
            isSyncingAdBlock = true
            adBlockError = nil
            defer { isSyncingAdBlock = false }

            do {
                try await ensureAdBlockCache(preset: settings.adBlock.preset, forceRefresh: false)
                settings.adBlock.enabled = true
                persistSettings()
                await applyCoreConfigChange()
                showToast(strings.adBlockEnabledToast)
            } catch {
                settings.adBlock.enabled = false
                adBlockError = error.localizedDescription
                showToast(error.localizedDescription, isError: true)
            }
        } else {
            adBlockError = nil
            settings.adBlock.enabled = false
            persistSettings()
            await applyCoreConfigChange()
            showToast(strings.adBlockDisabledToast)
        }
    }

    public func setAdBlockPreset(_ preset: AdBlockPreset) async {
        guard settings.adBlock.preset != preset else { return }
        if settings.adBlock.enabled {
            guard !isSyncingAdBlock else { return }
            isSyncingAdBlock = true
            adBlockError = nil
            defer { isSyncingAdBlock = false }

            do {
                try await ensureAdBlockCache(preset: preset, forceRefresh: false)
                settings.adBlock.preset = preset
                persistSettings()
                await applyCoreConfigChange()
                showToast(strings.adBlockPresetUpdatedToast)
            } catch {
                adBlockError = error.localizedDescription
                showToast(error.localizedDescription, isError: true)
            }
        } else {
            settings.adBlock.preset = preset
            persistSettings()
        }
    }

    @discardableResult
    public func addAdBlockAllowlistDomain(_ raw: String) async -> Bool {
        guard let normalized = AdBlockConfig.normalizeDomain(raw) else {
            return false
        }
        var current = AdBlockConfig.normalizeAllowlist(settings.adBlock.allowlist)
        guard !current.contains(normalized) else {
            return false
        }
        current.append(normalized)
        settings.adBlock.allowlist = current
        persistSettings()
        if vpnState.isConnected && settings.adBlock.enabled {
            await applyCoreConfigChange()
        }
        showToast(strings.adBlockAllowlistAddedToast(normalized))
        return true
    }

    public func removeAdBlockAllowlistDomain(_ domain: String) async {
        let normalized = AdBlockConfig.normalizeDomain(domain) ?? domain.lowercased()
        let before = settings.adBlock.allowlist.count
        settings.adBlock.allowlist.removeAll {
            (AdBlockConfig.normalizeDomain($0) ?? $0.lowercased()) == normalized
        }
        guard settings.adBlock.allowlist.count != before else { return }
        persistSettings()
        if vpnState.isConnected && settings.adBlock.enabled {
            await applyCoreConfigChange()
        }
    }

    public func refreshAdBlockRuleSet() async {
        guard !isSyncingAdBlock else { return }
        isSyncingAdBlock = true
        adBlockError = nil
        defer { isSyncingAdBlock = false }

        do {
            try await ensureAdBlockCache(preset: settings.adBlock.preset, forceRefresh: true)
            if vpnState.isConnected && settings.adBlock.enabled {
                if let apiClient {
                    do {
                        try await apiClient.updateRuleProvider(name: "pomelo_adblock")
                        await refreshRulesAndProviders()
                    } catch {
                        await applyCoreConfigChange()
                    }
                } else {
                    await applyCoreConfigChange()
                }
            }
            showToast(strings.adBlockRulesUpdatedToast)
        } catch {
            adBlockError = error.localizedDescription
            showToast(error.localizedDescription, isError: true)
        }
    }

    private static func currentSystemColorScheme() -> ColorScheme {
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        return style?.caseInsensitiveCompare("Dark") == .orderedSame ? .dark : .light
    }

    private static func resolveScheme(for theme: ThemePreference) -> ColorScheme {
        switch theme {
        case .light: return .light
        case .dark: return .dark
        case .system: return currentSystemColorScheme()
        }
    }

    public func startObservingAppearance() {
        if systemThemeObserver == nil {
            systemThemeObserver = DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let resolved = Self.resolveScheme(for: self.settings.theme)
                    if self.resolvedColorScheme != resolved {
                        self.resolvedColorScheme = resolved
                    }
                }
            }
        }
        guard appearanceObserver == nil, let app = NSApp else { return }
        applyAppearance()
        appearanceObserver = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self, self.settings.theme == .system else { return }
                let resolved = Self.resolveScheme(for: .system)
                if self.resolvedColorScheme != resolved {
                    self.resolvedColorScheme = resolved
                }
            }
        }
    }

    public func applyAppearance(_ theme: ThemePreference? = nil) {
        let effectiveTheme = theme ?? settings.theme
        let resolved = Self.resolveScheme(for: effectiveTheme)
        if resolvedColorScheme != resolved {
            resolvedColorScheme = resolved
        }
        guard let app = NSApp else { return }
        let targetAppearance: NSAppearance? = switch effectiveTheme {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        if app.appearance != targetAppearance {
            app.appearance = targetAppearance
        }
    }

    public func setTheme(_ theme: ThemePreference) {
        settings.theme = theme
        persistSettings()
        applyAppearance(theme)
    }

    public func setLocale(_ locale: AppLocalePreference) {
        settings.locale = locale
        persistSettings()
    }

    public func setKeepRunningInMenuBar(_ keep: Bool) {
        settings.keepRunningInMenuBar = keep
        persistSettings()
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        persistSettings()
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Best-effort when running unpackaged via `swift run` without an app bundle identifier
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Updates & Utilities

    public var updatesDirectoryURL: URL {
        storage.baseDirectory.appendingPathComponent("updates", isDirectory: true)
    }

    public func consumePendingUpdateResult() {
        guard let result = MacUpdateInstaller.consumePendingResult(updatesDirectory: updatesDirectoryURL) else {
            return
        }
        switch result {
        case .succeeded(let version):
            showToast(strings.updateSucceededToast(version: version))
        case .succeededWithTunWarning(let version):
            showToast(strings.updateSucceededTunWarningToast(version: version), isError: true)
        case .failed(_, let message):
            showToast(strings.updateFailedToast(detail: message), isError: true)
        }
    }

    public func checkForUpdates(silent: Bool) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }

        let latest = await updateService.checkLatestRelease()
        availableUpdate = latest
        if latest != nil {
            if !silent {
                showUpdateSheet = true
            }
        } else if !silent {
            showToast(strings.upToDateMessage)
        }
    }

    public func copyToPasteboard(_ text: String, toastMessage: String? = nil) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        if let toastMessage {
            showToast(toastMessage)
        }
    }

    public func showToast(_ text: String, isError: Bool = false) {
        toastTask?.cancel()
        toast = ToastMessage(text: text, isError: isError)
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.toast = nil
            }
        }
    }
}

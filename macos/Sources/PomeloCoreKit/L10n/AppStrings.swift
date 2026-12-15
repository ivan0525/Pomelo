import Foundation

public struct AppStrings: Sendable {
    public let isEn: Bool

    public init(isEn: Bool) {
        self.isEn = isEn
    }

    public static func resolve(_ preference: AppLocalePreference) -> AppStrings {
        AppStrings(isEn: preference.isEnglish)
    }

    // Navigation & Shell
    public var appName: String { "Pomelo" }
    public var navConnect: String { isEn ? "Connect" : "连接" }
    public var navProxies: String { isEn ? "Proxies" : "节点" }
    public var navProfiles: String { isEn ? "Profiles" : "订阅" }
    public var navConnections: String { isEn ? "Connections" : "活跃连接" }
    public var navLogs: String { isEn ? "Logs" : "日志" }
    public var navRules: String { isEn ? "Rules" : "规则" }
    public var navSettings: String { isEn ? "Settings" : "设置" }
    public var sidebarSectionCore: String { isEn ? "Proxy" : "代理" }
    public var sidebarSectionMonitor: String { isEn ? "Monitor" : "监控" }
    public var sidebarSectionSystem: String { isEn ? "System" : "系统" }

    // Connection Status
    public var connected: String { isEn ? "Connected" : "已连接" }
    public var connecting: String { isEn ? "Connecting..." : "连接中..." }
    public var disconnected: String { isEn ? "Tap to Connect" : "点击连接" }
    public var stoppedStatus: String { isEn ? "Disconnected" : "未连接" }
    public var connectionError: String { isEn ? "Connection Error" : "连接异常" }
    public var connectAction: String { isEn ? "Connect" : "连接" }
    public var disconnectAction: String { isEn ? "Disconnect" : "断开连接" }
    public var adminBadge: String { isEn ? "Administrator" : "管理员权限" }
    public var standardUserBadge: String { isEn ? "Standard User" : "标准权限" }

    // Dashboard
    public var activeOutbound: String { isEn ? "Active Outbound" : "当前出站节点" }
    public var switchNode: String { isEn ? "Switch" : "切换" }
    public var download: String { isEn ? "Download" : "下载速率" }
    public var upload: String { isEn ? "Upload" : "上传速率" }
    public var sessionPrefix: String { isEn ? "Session" : "本次会话" }
    public var systemProxy: String { isEn ? "System Proxy" : "系统代理" }
    public var tunMode: String { isEn ? "TUN Mode" : "TUN 虚拟网卡" }
    public var localPort: String { isEn ? "Local Port" : "本地端口" }
    public var copyShellEnv: String { isEn ? "Copy Terminal Proxy" : "复制终端代理命令" }
    public var copiedShellEnv: String { isEn ? "Shell proxy command copied" : "已复制终端代理环境变量命令" }
    public var noActiveProfileHint: String {
        isEn ? "Import a subscription in Profiles to start" : "请先在「订阅」页面导入配置文件"
    }

    // Proxies
    public var searchNodesPlaceholder: String { isEn ? "Search nodes or groups..." : "搜索节点或策略组..." }
    public var testAll: String { isEn ? "Test All" : "全部测速" }
    public var testing: String { isEn ? "Testing..." : "测速中..." }
    public var testGroup: String { isEn ? "Test Group" : "组测速" }
    public var unfixGroup: String { isEn ? "Auto" : "恢复自动" }
    public var sortDefault: String { isEn ? "Default Order" : "默认顺序" }
    public var sortByLatency: String { isEn ? "Lowest Latency" : "延迟优先" }
    public var timeoutLabel: String { isEn ? "Timeout" : "超时" }
    public var untestedLabel: String { isEn ? "Untested" : "未测速" }
    public var noNodesYet: String { isEn ? "No proxy groups loaded" : "暂无可用节点" }
    public var activeChainLabel: String { isEn ? "Active Outbound" : "当前生效节点" }
    public var activeChainInUseBadge: String { isEn ? "In Use" : "生效中" }
    public var standbySelectedBadge: String { isEn ? "Selected" : "组内默认" }
    public var flatNodesHeader: String { isEn ? "Nodes" : "节点列表" }

    // Profiles
    public var importProfile: String { isEn ? "Import" : "导入" }
    public var importFromUrl: String { isEn ? "Import from URL..." : "从订阅链接导入..." }
    public var importLocalFile: String { isEn ? "Import Local YAML..." : "导入本地 YAML 文件..." }
    public var pasteShareLinks: String { isEn ? "Paste Config / Share Links..." : "粘贴配置或节点分享链接..." }
    public var updateAll: String { isEn ? "Update All" : "全部更新" }
    public var update: String { isEn ? "Update" : "更新" }
    public var activeTag: String { isEn ? "Active" : "当前使用" }
    public var nodesUnit: String { isEn ? "nodes" : "个节点" }
    public var expiresPrefix: String { isEn ? "Exp" : "到期" }
    public var usedTraffic: String { isEn ? "Used" : "已用" }
    public var rename: String { isEn ? "Rename" : "重命名" }
    public var editYaml: String { isEn ? "Edit YAML" : "编辑配置" }
    public var copyUrl: String { isEn ? "Copy Subscription URL" : "复制订阅链接" }
    public var deleteAction: String { isEn ? "Delete" : "删除" }
    public var noProfilesTitle: String { isEn ? "No Profiles Yet" : "暂无订阅配置" }
    public var noProfilesDesc: String {
        isEn
            ? "Import a Clash/mihomo URL, drop a .yaml file here, or paste share links."
            : "点击右上角「导入」添加订阅链接、拖入本地 YAML 文件或粘贴节点分享链接。"
    }
    public var profileNameLabel: String { isEn ? "Profile Name (optional)" : "配置名称（可选）" }
    public var subscriptionUrlLabel: String { isEn ? "Subscription URL (HTTP / HTTPS)" : "订阅地址（HTTP / HTTPS）" }
    public var cancel: String { isEn ? "Cancel" : "取消" }
    public var confirm: String { isEn ? "Confirm" : "确定" }
    public var save: String { isEn ? "Save" : "保存" }

    // Connections & Logs & Rules
    public var activeConnectionsCount: String { isEn ? "Active" : "活跃连接" }
    public var coreMemory: String { isEn ? "Core Memory" : "内核内存" }
    public var closeAll: String { isEn ? "Close All" : "断开全部" }
    public var pause: String { isEn ? "Pause" : "暂停" }
    public var resume: String { isEn ? "Resume" : "继续" }
    public var searchConnectionsPlaceholder: String { isEn ? "Filter host, rule, chain..." : "筛选域名、规则或链路..." }
    public var searchLogsPlaceholder: String { isEn ? "Filter logs..." : "筛选日志..." }
    public var clear: String { isEn ? "Clear" : "清空" }
    public var copyAll: String { isEn ? "Copy All" : "复制全部" }
    public var autoScroll: String { isEn ? "Auto-Scroll" : "自动滚动" }
    public var ruleProvidersTitle: String { isEn ? "Rule Providers" : "规则集 (Rule Providers)" }
    public var routingRulesTitle: String { isEn ? "Routing Rules" : "分流规则" }
    public var updateGeoNow: String { isEn ? "Update GeoIP & GeoSite" : "立即更新 Geo 数据库" }
    public var rulesCountLabel: String { isEn ? "rules" : "条规则" }
    public var connectFirstHint: String {
        isEn ? "Connect Pomelo core to inspect live telemetry" : "连接代理内核后即可实时查看运行状态"
    }

    // Settings
    public var secNetworkRouting: String { isEn ? "Network & System Proxy" : "网络与系统代理" }
    public var secCoreEngine: String { isEn ? "Core & DNS (mihomo)" : "内核与分流 (mihomo)" }
    public var secAppearance: String { isEn ? "Appearance & Language" : "外观与语言" }
    public var secMacIntegration: String { isEn ? "macOS Integration" : "macOS 系统集成" }
    public var secAboutUpdates: String { isEn ? "Updates & About" : "更新与关于" }

    public var settingSystemProxyTitle: String { isEn ? "macOS System Proxy" : "macOS 系统代理" }
    public var settingSystemProxyDesc: String {
        isEn
            ? "Automatically configure Web/HTTPS/SOCKS5 proxy via networksetup on connect"
            : "连接时自动接管 macOS HTTP/HTTPS/SOCKS5 系统代理，无需管理员权限"
    }
    public var settingTunTitle: String { isEn ? "TUN Virtual NIC" : "TUN 虚拟网卡模式" }
    public var settingTunDesc: String {
        isEn
            ? "Routes terminals, games, and all app traffic automatically. Requires one-time Touch ID or admin password."
            : "接管终端、游戏及所有应用流量，无需逐个配置代理。首次开启仅需一次 Touch ID 或系统密码授权。"
    }
    public var tunStatusAuthorized: String { isEn ? "Authorized" : "已授权" }
    public var tunStatusNeedsUpdate: String { isEn ? "Needs Re-auth" : "需重新授权" }
    public var tunStatusNotAuthorized: String { isEn ? "Auth Required" : "未授权" }
    public var tunReauthorizeAction: String { isEn ? "Re-authorize" : "重新授权" }
    public var tunRevokeAction: String { isEn ? "Revoke" : "撤销授权" }
    public var tunAuthSheetTitle: String { isEn ? "Authorize TUN Virtual NIC" : "启用 TUN 虚拟网卡" }
    public var tunAuthSheetSubtitle: String {
        isEn
            ? "Creating a system-wide virtual network interface on macOS requires a one-time administrator approval."
            : "macOS 创建全局虚拟网卡需要一次系统管理员授权，通常只需设置这一次。"
    }
    public var tunAuthBulletTouchIdTitle: String { isEn ? "One-Time Approval" : "一次授权，长期免密" }
    public var tunAuthBulletTouchIdDesc: String {
        isEn
            ? "Approve with Touch ID or your Mac password. Future TUN toggles take effect immediately."
            : "通过 Touch ID 或系统登录密码授权一次后，后续开关 TUN 即可秒切，无需重复输入密码。"
    }
    public var tunAuthBulletScopeTitle: String { isEn ? "Least-Privilege Isolation" : "最小权限隔离" }
    public var tunAuthBulletScopeDesc: String {
        isEn
            ? "Only the verified pomelo-core helper receives network interface permission; the app UI stays standard."
            : "仅向通过 SHA-256 校验的内核服务组件授予网卡创建权限，主程序本身不以 root 身份运行。"
    }
    public var tunAuthBulletRevokeTitle: String { isEn ? "Revocable Anytime" : "随时可撤销权限" }
    public var tunAuthBulletRevokeDesc: String {
        isEn
            ? "You can switch back to System Proxy or revoke the authorized helper anytime in Settings."
            : "日常使用系统代理时无需任何特权；可随时在「设置 → 网络与系统代理」中一键撤销授权。"
    }
    public var tunAuthorizeAndEnable: String { isEn ? "Authorize & Enable" : "授权并开启" }
    public var tunUseSystemProxyInstead: String { isEn ? "Use System Proxy Instead" : "改用系统代理" }
    public var tunEnabledToast: String { isEn ? "TUN Virtual NIC enabled" : "TUN 虚拟网卡已开启" }
    public var tunDisabledToast: String { isEn ? "TUN Virtual NIC disabled" : "已关闭 TUN 模式" }
    public var tunAuthCancelledToast: String { isEn ? "TUN authorization cancelled" : "已取消 TUN 授权" }
    public var tunAuthRevokedToast: String { isEn ? "TUN authorization revoked" : "已撤销 TUN 权限" }
    public var settingBypassTitle: String { isEn ? "Bypass LAN & Mainland China" : "绕过局域网与国内直连" }
    public var settingBypassDesc: String {
        isEn
            ? "Direct connections for private subnets and China GeoSite/GeoIP traffic"
            : "内网网段及中国大陆常见域名与 IP 走直连"
    }

    // AdBlock
    public var settingAdBlockTitle: String { isEn ? "AdBlock" : "广告拦截" }
    public var settingAdBlockDesc: String {
        isEn
            ? "Block ads and trackers at the routing layer using Mihomo MRS rule-sets"
            : "在分流层拦截广告与追踪域名，原生 MRS 规则集低内存高命中"
    }
    public var adBlockSyncing: String { isEn ? "Syncing ad-block rules..." : "正在同步广告拦截规则..." }
    public var adBlockPresetBalanced: String { isEn ? "Balanced" : "均衡" }
    public var adBlockPresetStrict: String { isEn ? "Strict" : "严格" }
    public var adBlockPresetBalancedMeta: String {
        isEn ? "AWAvenue · ~980 rules · Low false positives" : "AWAvenue · 约 980 条规则 · 轻量低误杀"
    }
    public var adBlockPresetStrictMeta: String {
        isEn ? "AdRules · ~223k rules · Full coverage" : "AdRules · 约 22 万条规则 · 全面拦截"
    }
    public var adBlockAllowlistTitle: String { isEn ? "AdBlock Allowlist" : "广告拦截白名单" }
    public var adBlockAllowlistSubtitle: String {
        isEn ? "Domains and their subdomains bypass ad blocking." : "白名单中的域名及其子域名将跳过广告拦截。"
    }
    public func adBlockAllowlistButton(count: Int) -> String {
        isEn ? "Allowlist (\(count))" : "白名单 (\(count))"
    }
    public var adBlockAllowlistPlaceholder: String {
        isEn ? "Enter domain, e.g. example.com" : "输入域名，例如 example.com"
    }
    public var adBlockAddAction: String { isEn ? "Add" : "添加" }
    public var adBlockInvalidDomain: String {
        isEn ? "Enter a valid domain name (e.g. example.com)" : "请输入有效的域名（例如 example.com）"
    }
    public var adBlockDuplicateDomain: String {
        isEn ? "Domain is already in the allowlist" : "该域名已在白名单中"
    }
    public var adBlockAllowlistEmpty: String {
        isEn ? "No allowlisted domains yet" : "暂无白名单域名"
    }
    public var adBlockRecentlyBlockedTitle: String { isEn ? "Recently Blocked" : "近期拦截" }
    public var adBlockAllowAction: String { isEn ? "Allow" : "放行" }
    public var adBlockRefreshRules: String { isEn ? "Update Rules" : "更新规则" }
    public var adBlockBlockedMetric: String { isEn ? "Ads Blocked" : "已拦截广告" }
    public var adBlockDone: String { isEn ? "Done" : "完成" }
    public var adBlockEnabledToast: String { isEn ? "AdBlock enabled" : "广告拦截已开启" }
    public var adBlockDisabledToast: String { isEn ? "AdBlock disabled" : "广告拦截已关闭" }
    public var adBlockPresetUpdatedToast: String { isEn ? "AdBlock preset updated" : "广告拦截规则集已切换" }
    public var adBlockRulesUpdatedToast: String { isEn ? "AdBlock rules updated" : "广告拦截规则已更新" }
    public func adBlockAllowlistAddedToast(_ domain: String) -> String {
        isEn ? "Allowed \(domain)" : "已放行 \(domain)"
    }
    public func adBlockPresetLabel(_ preset: AdBlockPreset) -> String {
        switch preset {
        case .balanced: return adBlockPresetBalanced
        case .strict: return adBlockPresetStrict
        }
    }
    public func adBlockPresetMeta(_ preset: AdBlockPreset) -> String {
        switch preset {
        case .balanced: return adBlockPresetBalancedMeta
        case .strict: return adBlockPresetStrictMeta
        }
    }
    public func adBlockActiveSummary(ruleCount: Int, updatedAt: Date?) -> String {
        let rel = PomeloFormatters.formatRelativeTime(updatedAt, isEn: isEn)
        return isEn
            ? "\(ruleCount) rules · Updated \(rel)"
            : "\(ruleCount) 条规则 · \(rel)更新"
    }
    public var settingMixedPortTitle: String { isEn ? "Mixed Proxy Port" : "混合代理端口 (Mixed Port)" }
    public var settingDnsModeTitle: String { isEn ? "DNS Enhanced Mode" : "DNS 增强模式" }
    public var settingSnifferTitle: String { isEn ? "Domain Sniffer" : "域名嗅探 (Sniffer)" }
    public var settingSnifferDesc: String {
        isEn ? "Recover domain names from TLS SNI and HTTP Host headers" : "自动嗅探 TLS SNI 与 HTTP Host 以提升规则匹配准确率"
    }
    public var settingUnifiedDelayTitle: String { isEn ? "Unified Delay" : "统一延迟测速" }
    public var settingCloseOnSwitchTitle: String { isEn ? "Close Connections on Node Switch" : "切换节点时断开旧连接" }
    public var settingIpv6Title: String { isEn ? "Enable IPv6" : "启用 IPv6" }
    public var settingGeoAutoUpdateTitle: String { isEn ? "Auto-Update Geo Databases" : "自动更新 GeoIP / GeoSite" }
    public var settingDelayTestUrlTitle: String { isEn ? "Latency Test URL" : "测速基准 URL" }

    public var settingThemeTitle: String { isEn ? "Appearance" : "主题外观" }
    public var themeSystem: String { isEn ? "Follow System" : "跟随系统" }
    public var themeLight: String { isEn ? "Light" : "浅色" }
    public var themeDark: String { isEn ? "Dark" : "深色" }

    public var settingLanguageTitle: String { isEn ? "Language" : "界面语言" }
    public var langSystem: String { isEn ? "System" : "跟随系统" }

    public var settingLaunchAtLoginTitle: String { isEn ? "Launch at Login" : "开机自动启动" }
    public var settingKeepInMenuBarTitle: String { isEn ? "Keep Running in Menu Bar" : "关闭窗口时保留在菜单栏" }
    public var settingKeepInMenuBarDesc: String {
        isEn
            ? "Hides the main window and Dock icon on close while keeping proxy and menu bar extra active"
            : "点击窗口关闭按钮时隐藏主窗口与程序坞图标，后台保持代理与系统状态栏控制"
    }

    public var checkForUpdatesTitle: String { isEn ? "Check for Updates" : "检查 macOS 应用更新" }
    public var upToDateMessage: String { isEn ? "You're running the latest version" : "当前已是最新版本" }
    public var updateAvailableTitle: String { isEn ? "Update Available" : "发现新版本" }
    public var viewReleaseNotes: String { isEn ? "Release Notes" : "更新说明" }
    public var downloadVerifiedDmg: String { isEn ? "Download & Verify DMG" : "下载并校验 DMG 安装包" }
    public var updateAndRestart: String { isEn ? "Update & Restart" : "下载并更新重启" }
    public var installAndRestart: String { isEn ? "Install & Restart" : "安装并重启" }
    public var downloadingProgress: String { isEn ? "Downloading..." : "正在下载安装包..." }
    public var verifyingSha256: String { isEn ? "Verifying SHA-256 checksum..." : "正在校验 SHA-256 签名..." }
    public var preparingUpdate: String { isEn ? "Extracting and verifying update..." : "正在解压并校验新版本..." }
    public var installingUpdate: String { isEn ? "Closing proxy and applying update..." : "正在关闭代理并替换应用..." }
    public var waitingForAuthorization: String { isEn ? "Waiting for administrator authorization..." : "正在等待管理员授权..." }
    public var verifiedReadyToInstall: String { isEn ? "Verified! Ready to install." : "校验通过，已就绪" }
    public var openInstaller: String { isEn ? "Open Installer" : "打开安装包" }
    public var revealInFinder: String { isEn ? "Reveal in Finder" : "在访达中显示" }
    public var openReleasePage: String { isEn ? "Open GitHub Release" : "前往 GitHub 发布页" }
    public var updateAuthCancelled: String { isEn ? "Administrator authorization was cancelled. Your connection remains active." : "已取消管理员授权，当前连接保持不变。" }
    public var updateReadOnlyNotice: String {
        isEn
            ? "Pomelo is running from a read-only location. Move it to Applications for one-click updates, or download the installer below."
            : "当前应用运行在只读位置，移入「应用程序」后即可一键自动更新；现在仍可下载后手动安装。"
    }
    public var updateNotAppBundleNotice: String {
        isEn
            ? "Automatic replacement is unavailable in unpackaged dev builds. You can still download and verify the installer."
            : "当前为未打包的开发环境，无法自动替换；仍可下载并校验安装包。"
    }
    public var updateManualFallbackHint: String {
        isEn
            ? "Open the verified installer, quit Pomelo completely, then drag Pomelo.app into Applications."
            : "请打开已校验的安装包，完全退出 Pomelo 后将其拖入「应用程序」。"
    }
    public func updateAdminPrompt(syncTunHelper: Bool) -> String {
        if syncTunHelper {
            return isEn
                ? "Pomelo needs administrator permission to replace the application and update the TUN virtual network helper."
                : "Pomelo 需要管理员权限以替换应用并同步更新 TUN 虚拟网卡服务组件。"
        }
        return isEn
            ? "Pomelo needs administrator permission to replace the application in its install folder."
            : "Pomelo 需要管理员权限以替换安装目录中的应用。"
    }
    public func updateSucceededToast(version: String) -> String {
        isEn ? "Updated to v\(version)" : "已更新至 v\(version)"
    }
    public func updateSucceededTunWarningToast(version: String) -> String {
        isEn
            ? "Updated to v\(version). Re-authorize TUN in Settings to refresh the helper."
            : "已更新至 v\(version)，请在设置中重新授权以同步 TUN 组件。"
    }
    public func updateFailedToast(detail: String) -> String {
        isEn ? "Automatic update failed: \(detail)" : "自动更新失败：\(detail)"
    }

    // Menu Bar
    public var openMainWindow: String { isEn ? "Open Pomelo" : "打开 Pomelo 主窗口" }
    public var quitPomelo: String { isEn ? "Quit Pomelo" : "完全退出 Pomelo" }
}

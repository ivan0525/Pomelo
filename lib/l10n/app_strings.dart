import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/models/settings_models.dart';

/// Runtime Simplified Chinese / English localization helper.
class AppStrings {
  const AppStrings._(this.isEn);

  final bool isEn;

  static AppStrings resolve(AppLocalePreference pref, Locale platformLocale) {
    final useEn = switch (pref) {
      AppLocalePreference.en => true,
      AppLocalePreference.zh => false,
      AppLocalePreference.system => platformLocale.languageCode != 'zh',
    };
    return AppStrings._(useEn);
  }

  /// Resolves strings outside a Widget tree using the current platform locale.
  static AppStrings current(AppLocalePreference pref) {
    final platformLocale = PlatformDispatcher.instance.locale;
    return resolve(pref, platformLocale);
  }

  static AppStrings of(BuildContext context, AppLocalePreference pref) {
    final platformLocale = WidgetsBinding.instance.platformDispatcher.locale;
    return resolve(pref, platformLocale);
  }

  // Bottom tabs
  String get tabConnect => isEn ? 'Connect' : '连接';
  String get tabProxies => isEn ? 'Proxies' : '节点';
  String get tabProfiles => isEn ? 'Profiles' : '订阅';
  String get tabSettings => isEn ? 'Settings' : '设置';

  // Dashboard
  String get connected => isEn ? 'Connected' : '已连接';
  String get connecting => isEn ? 'Starting...' : '正在启动...';
  String get tapToConnect => isEn ? 'Tap to Connect' : '点击连接';
  String get creatingTun => isEn ? 'Setting up TUN' : '创建 TUN 接口';
  String get vpnStopped => isEn ? 'VPN Stopped' : 'VPN 未启动';
  String get activeOutbound => isEn ? 'Active Outbound' : '当前出站节点';
  String get getStarted => isEn ? 'Get Started' : '开始使用 Pomelo';
  String get switchAction => isEn ? 'Switch ›' : '切换 ›';
  String get importAction => isEn ? 'Import ›' : '导入 ›';
  String get downloadSpeed => isEn ? 'Download' : '下载速度';
  String get uploadSpeed => isEn ? 'Upload' : '上传速度';
  String get sessionUsed => isEn ? 'Session' : '本次已用';
  String get noNodeSelected => isEn ? 'No node selected' : '未选择节点';
  String get noProfilesTitle => isEn ? 'No profiles yet' : '还没有订阅配置';
  String get noProfilesSubtitle => isEn
      ? 'Tap to import Clash link, QR code, or local YAML'
      : '点击导入 Clash 订阅链接、二维码或本地 YAML';
  String get policyChainPrefix => isEn ? 'Route: ' : '策略链路：';
  String get tapToChooseGroup =>
      isEn ? 'Go to Proxies tab to choose a node' : '点击前往节点页选择节点';
  String get chooseProxyBtn => isEn ? 'Choose Proxy' : '选择节点';
  String get connectionDetailsBtn => isEn ? 'Connection Details' : '连接详情';
  String get testing => isEn ? 'Testing...' : '测速中...';
  String get timeout => isEn ? 'Timeout' : '超时';

  // Proxies
  String get proxiesTitle => isEn ? 'Proxies' : '代理节点';
  String get testAll => isEn ? 'Connectivity Test' : '连通性测试';
  String get searchNodesHint => isEn ? 'Search nodes...' : '搜索节点名称...';
  String get noGroupsEmpty => isEn ? 'No profiles or nodes' : '暂无订阅与节点';
  String get goImportProfile => isEn ? 'Import Profile' : '前往导入订阅';
  String get unselected => isEn ? 'Not selected' : '未选择';
  String get restoreAuto => isEn ? 'Auto' : '恢复自动';
  String get testingAllToast =>
      isEn ? 'Testing connectivity...' : '正在进行连通性测试...';
  String get testingDoneToast =>
      isEn ? 'Connectivity test complete' : '连通性测试完成';
  String get providerNodesPending =>
      isEn ? 'Connect to load remote provider nodes' : '连接后自动加载远程节点集';
  String selectedNodeToast(String nodeName) =>
      isEn ? 'Selected $nodeName' : '已选择 $nodeName';
  String switchedProfileNode(String profileName, String nodeName) => isEn
      ? 'Switched to $profileName · $nodeName'
      : '已切换至 $profileName · $nodeName';
  String testingGroupToast(String groupName) =>
      isEn ? 'Testing [$groupName]...' : '正在测速 [$groupName]...';
  String get sortByLatencyOn => isEn ? 'Sorted by latency' : '已按延迟从低到高排序';
  String get sortByDefault => isEn ? 'Restored default order' : '已恢复默认节点顺序';
  String get hideTimeoutOn => isEn ? 'Hiding timed-out nodes' : '已隐藏超时节点';
  String get hideTimeoutOff => isEn ? 'Showing all nodes' : '已显示全部节点';
  String testingProfileToast(String name) =>
      isEn ? 'Testing $name...' : '正在测速 $name...';
  String get noMatchingNodes => isEn ? 'No matching nodes' : '没有匹配的节点';

  // Profiles
  String get profilesTitle => isEn ? 'Profiles' : '订阅配置';
  String get importProfile => isEn ? '+ Import' : '+ 导入订阅';
  String get importSheetTitle => isEn ? 'Import Profile' : '导入订阅配置';
  String get profileNameHint =>
      isEn ? 'Profile name (optional)' : '配置名称（可选，默认自动识别）';
  String get profileUrlHint => isEn
      ? 'Paste subscription URL or ss/vmess/vless/trojan/hy2/tuic/wg links'
      : '粘贴订阅链接或 ss/vmess/vless/trojan/hy2/tuic/wg 节点';
  String get pasteLinkBtn => isEn ? 'Paste' : '粘贴链接';
  String get scanQrBtn => isEn ? 'Scan QR' : '扫码导入';
  String get localFileBtn => isEn ? 'Local File' : '本地文件';
  String get pastedSubLink => isEn ? 'Subscription URL pasted' : '已从剪贴板填入订阅链接';
  String get pastedShareLinks =>
      isEn ? 'Node share links pasted' : '已从剪贴板填入节点分享链接';
  String get noValidClipboardLink =>
      isEn ? 'No valid subscription or node link found' : '剪贴板中未检测到有效订阅或节点链接';
  String get qrRecognized => isEn ? 'QR code scanned' : '已识别订阅二维码';
  String importedLocal(String name) =>
      isEn ? 'Imported local profile: $name' : '已导入本地配置：$name';
  String get enterSubLinkFirst =>
      isEn ? 'Please enter or paste a link first' : '请先输入或粘贴订阅链接';
  String get shareNodeImportName => isEn ? 'Shared Nodes' : '分享节点导入';
  String importedAndEnabled(String name) =>
      isEn ? 'Imported & activated: $name' : '已成功导入并启用：$name';
  String get downloadingValidating =>
      isEn ? 'Downloading & validating...' : '正在下载并校验...';
  String get confirmDownloadApply => isEn ? 'Download & Apply' : '确认下载并应用';
  String get noProfilesEmptyTitle => isEn ? 'No profiles yet' : '还没有订阅配置';
  String get noProfilesEmptySubtitle => isEn
      ? 'Paste a subscription URL or scan a QR code to get started'
      : '粘贴订阅链接或扫描二维码即可开始使用';
  String get importFirstProfile =>
      isEn ? '+ Import First Profile' : '+ 导入第一个订阅';
  String get subUpdated => isEn ? 'Profile updated' : '订阅已更新';
  String deletedProfile(String name) =>
      isEn ? 'Deleted profile: $name' : '已删除订阅：$name';
  String get editSheetTitle => isEn ? 'Edit Profile' : '编辑订阅配置';
  String get profileNameLabel => isEn ? 'Name' : '配置名称';
  String get profileNameInputHint => isEn ? 'Enter profile name' : '输入订阅名称';
  String get subUrlLabel => isEn ? 'Subscription URL' : '订阅链接';
  String get subUrlInputHint => isEn
      ? 'Clash YAML subscription URL (https://...)'
      : 'Clash YAML 订阅链接 (https://...)';
  String get pasteNewLinkBtn => isEn ? 'Paste URL' : '粘贴新链接';
  String get scanReplaceBtn => isEn ? 'Scan QR' : '扫码替换';
  String get pastedNewLink => isEn ? 'New URL pasted' : '已粘贴新订阅链接';
  String get noValidLink => isEn ? 'No valid URL in clipboard' : '剪贴板中未检测到有效链接';
  String get recognizedNewLink =>
      isEn ? 'New subscription URL scanned' : '已识别新订阅链接';
  String get autoUpdateLabel => isEn ? 'Auto-update Interval' : '定时自动更新';
  String get autoUpdateOff => isEn ? 'Off' : '关闭';
  String get nameCannotBeEmpty =>
      isEn ? 'Profile name cannot be empty' : '配置名称不能为空';
  String get savedAndSynced =>
      isEn ? 'Saved & synced latest profile' : '已保存并同步最新订阅';
  String get savedProfileInfo => isEn ? 'Profile saved' : '已保存订阅信息';
  String get saving => isEn ? 'Saving...' : '正在保存...';
  String get saveChanges => isEn ? 'Save Changes' : '保存修改';
  String get yamlReadFailed =>
      isEn ? 'Unable to read profile file' : '无法读取配置文件';
  String yamlReadError(Object e) => isEn ? 'Read failed: $e' : '读取失败：$e';
  String yamlViewerTitle(String name) =>
      isEn ? 'YAML Config · $name' : 'YAML 配置 · $name';
  String get copyBtn => isEn ? 'Copy' : '复制';
  String get copiedYaml =>
      isEn ? 'YAML copied to clipboard' : '已复制 YAML 配置到剪贴板';
  String get longTermValid => isEn ? 'No expiry' : '长期有效';
  String get expiredBadge => isEn ? 'Expired' : '已过期';
  String get quotaLowBadge => isEn ? 'Low quota' : '流量紧张';
  String get inUseBadge => isEn ? 'Active' : '正在使用';
  String updatedAt(String time) => isEn ? 'Updated $time' : '更新于 $time';
  String get updating => isEn ? 'Updating' : '更新中';
  String get updateBtn => isEn ? 'Update' : '更新';
  String get menuEdit => isEn ? 'Edit Name / URL' : '编辑名称/链接';
  String get menuViewYaml => isEn ? 'View YAML Config' : '查看 YAML 配置';
  String get menuDelete => isEn ? 'Delete Profile' : '删除订阅';
  String usedQuota(String used, String total) =>
      isEn ? 'Used $used / $total' : '已用 $used / $total';
  String get quotaUnknown => isEn ? 'Quota unavailable' : '流量信息未知';
  String expireAndNodes(String expire, int count) =>
      isEn ? 'Exp: $expire · $count nodes' : '到期: $expire · $count 节点';
  String get deleteSheetTitle => isEn ? 'Delete Profile' : '删除订阅配置';
  String deleteSheetBody(String name) => isEn
      ? 'Delete "$name"? Its local config file will also be removed.'
      : '确定要删除「$name」吗？本地配置文件也将同步移除。';
  String get cancelBtn => isEn ? 'Cancel' : '取消';
  String get confirmDeleteBtn => isEn ? 'Delete' : '确认删除';
  String relativeTime(DateTime? dt) {
    if (dt == null) return isEn ? 'never' : '从未';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return isEn ? 'just now' : '刚刚';
    if (diff.inMinutes < 60) {
      return isEn ? '${diff.inMinutes}m ago' : '${diff.inMinutes} 分钟前';
    }
    if (diff.inHours < 24) {
      return isEn ? '${diff.inHours}h ago' : '${diff.inHours} 小时前';
    }
    return isEn ? '${diff.inDays}d ago' : '${diff.inDays} 天前';
  }

  // QR Scanner
  String get scanQrTitle => isEn ? 'Scan Profile QR Code' : '扫描订阅二维码';
  String get scanQrHint => isEn
      ? 'Supports Clash / Mihomo URL or clash:// QR codes'
      : '支持 Clash / Mihomo 订阅链接或 clash:// 二维码';

  // Settings
  String get settingsTitle => isEn ? 'Settings' : '设置';
  String get settingsTabBasic => isEn ? 'Basic' : '基础';
  String get settingsTabAdvanced => isEn ? 'Advanced' : '高级';
  String get otherProfilesSection => isEn ? 'Other Profiles' : '其他订阅';
  String get nodesCountLabel => isEn ? 'Nodes' : '节点数量';
  String get expiresLabel => isEn ? 'Expires' : '到期时间';
  String get updatedLabel => isEn ? 'Updated' : '上次更新';
  String get editBtnShort => isEn ? 'Edit' : '编辑';
  String get yamlBtnShort => isEn ? 'YAML' : '配置';
  String get coreLabel => isEn ? 'Core' : '内核';
  String get modeLabel => isEn ? 'Mode' : '模式';
  String get dnsModeShort => 'DNS';
  String get mixedPortShort => isEn ? 'Port' : '本地端口';
  String get ipv6Short => 'IPv6';
  String get importProfileAction => isEn ? 'Import Profile' : '导入订阅';
  String get sectionNetwork => isEn ? 'NETWORK & TUNNEL' : '网络与接管';
  String get sectionCore => isEn ? 'CORE & RULES (MIHOMO)' : '内核与规则 (MIHOMO)';
  String get sectionAppearance => isEn ? 'APPEARANCE & GENERAL' : '外观与通用';
  String get advancedOverrides => isEn ? 'Advanced Core Overrides' : '高级内核覆写';
  String get languageTitle => isEn ? 'Language' : '界面语言';
  String get languageDesc =>
      isEn ? 'Switch between Chinese and English' : '支持简体中文与 English 实时切换';

  String get themeLight => isEn ? 'Light' : '浅色';
  String get themeDark => isEn ? 'Dark' : '深色';
  String get themeSystem => isEn ? 'System' : '跟随系统';
  String get themeLightName => isEn ? 'Light' : '浅色模式';
  String get themeDarkName => isEn ? 'Dark' : '深色模式';
  String get themeSystemName => isEn ? 'System' : '跟随系统';
  String get themeLightDesc =>
      isEn ? 'Crisp light canvas with floating cards' : '清爽白底与柔和悬浮卡片';
  String get themeDarkDesc =>
      isEn ? 'Low-glare charcoal canvas with elevated cards' : '深灰底色与柔光卡片层级';
  String get themeSystemDesc =>
      isEn ? 'Follow device dark mode setting' : '随手机深色模式自动切换';

  String get localeSystemLabel => isEn ? 'System' : '跟随系统';
  String get localeSystemTitle => isEn ? 'Follow System' : '跟随系统';
  String get localeSystemSubtitle =>
      isEn ? 'Match device language' : '自动匹配设备系统语言';

  String perAppBypassSubtitle(int count) =>
      isEn ? 'Bypass mode · $count apps excluded' : '黑名单模式 · 已排除 $count 个应用';
  String perAppProxyOnlySubtitle(int count) => isEn
      ? 'Proxy-only mode · $count apps included'
      : '白名单模式 · 仅代理 $count 个应用';

  String get tunTitle => isEn ? 'TUN Virtual NIC' : 'TUN 虚拟网卡模式';
  String get tunSubtitle =>
      isEn ? 'Capture system-wide L3 IP & UDP traffic' : '接管全局三层 IP 流量与 UDP 转发';
  String get tunWindowsAdminSubtitle => isEn
      ? 'Requires Administrator privileges & Wintun driver'
      : '需要管理员权限与 Wintun 驱动';
  String tunToggled(bool on) => isEn
      ? 'TUN mode ${on ? "enabled" : "disabled"}'
      : 'TUN 模式${on ? "已开启" : "已关闭"}';

  String get systemProxyTitle => isEn ? 'System Proxy' : '系统代理';
  String get systemProxySubtitle => isEn
      ? 'Route Windows browser & app traffic via local port (no Admin needed)'
      : '通过本地端口接管系统浏览器与应用流量（免管理员权限）';
  String systemProxyToggled(bool on) => isEn
      ? 'System Proxy ${on ? "enabled" : "disabled"}'
      : '系统代理${on ? "已开启" : "已关闭"}';

  String get tunAdminRequiredTitle =>
      isEn ? 'Administrator Required for TUN' : 'TUN 模式需要管理员权限';
  String get tunAdminRequiredBody => isEn
      ? 'Wintun virtual network adapter requires elevated privileges on Windows. Relaunch Pomelo as Administrator?'
      : '在 Windows 上创建 Wintun 虚拟网卡需要管理员权限，是否以管理员身份重新启动 Pomelo？';
  String get relaunchAsAdminBtn => isEn ? 'Relaunch as Admin' : '以管理员重启';
  String get relaunchAsAdminFailed =>
      isEn ? 'Elevation cancelled or failed' : '已取消或无法获取管理员权限';

  String get launchAtStartupTitle => isEn ? 'Launch at Startup' : '开机自启动';
  String get launchAtStartupSubtitle => isEn
      ? 'Start Pomelo minimized in system tray on Windows sign-in'
      : '登录 Windows 时自动在系统托盘启动 Pomelo';
  String launchAtStartupToggled(bool on) => isEn
      ? 'Launch at startup ${on ? "enabled" : "disabled"}'
      : '开机自启动${on ? "已开启" : "已关闭"}';

  String get minimizeToTrayTitle =>
      isEn ? 'Minimize to System Tray' : '关闭窗口最小化到托盘';
  String get minimizeToTraySubtitle => isEn
      ? 'Keep proxy running in tray when closing the window'
      : '点击关闭按钮时保留托盘运行，不退出代理';
  String minimizeToTrayToggled(bool on) => isEn
      ? 'Minimize to tray ${on ? "enabled" : "disabled"}'
      : '关闭最小化到托盘${on ? "已开启" : "已关闭"}';

  String get trayShowHide => isEn ? 'Show / Hide Pomelo' : '显示 / 隐藏主界面';
  String get trayConnect => isEn ? 'Connect' : '连接代理';
  String get trayDisconnect => isEn ? 'Disconnect' : '断开连接';
  String get trayModeRule => isEn ? 'Rule Mode' : '规则模式';
  String get trayModeGlobal => isEn ? 'Global Mode' : '全局模式';
  String get trayModeDirect => isEn ? 'Direct Mode' : '直连模式';
  String get traySystemProxy => isEn ? 'System Proxy' : '系统代理';
  String get trayQuit => isEn ? 'Quit Pomelo' : '退出 Pomelo';
  String get adminBadge => isEn ? 'Admin' : '管理员';
  String get standardUserBadge => isEn ? 'Standard' : '普通权限';

  String get perAppTitle =>
      isEn ? 'Per-App Proxy (Android)' : '分应用代理 (Android)';
  String get bypassLanTitle => isEn ? 'Bypass LAN & Mainland' : '绕过局域网及大陆地址';
  String get bypassLanSubtitle =>
      isEn ? 'Direct connection for LAN and domestic IPs' : '内网与国内直连不经过内核转发';
  String bypassLanToggled(bool on) => isEn
      ? 'LAN bypass ${on ? "enabled" : "disabled"}'
      : '绕过局域网${on ? "已开启" : "已关闭"}';

  String get batteryTitle =>
      isEn ? 'Background Keep-Alive (Battery)' : '后台防杀（电池优化白名单）';
  String get batteryWhitelistedDesc =>
      isEn ? 'Whitelisted · keeps VPN alive when locked' : '已加入白名单 · 后台锁屏不断连';
  String get batteryUnwhitelistedDesc => isEn
      ? 'Recommended to prevent OS from killing VPN'
      : '建议加入白名单，防止系统清理代理进程';
  String get batteryWhitelistedBadge => isEn ? 'Allowed' : '已豁免';
  String get batteryEnableBadge => isEn ? 'Enable' : '去开启';
  String get batteryAlreadyWhitelisted =>
      isEn ? 'Already in battery optimization whitelist' : '已在电池优化白名单中';
  String reconnectingWithLabel(String label) =>
      isEn ? '$label, reconnecting...' : '$label，正在平滑重连...';

  String get connLogsTitle => isEn ? 'Connections & Core Logs' : '实时连接与日志监控';
  String get connLogsSubtitle => isEn
      ? 'Inspect live TCP/UDP sessions, matched rules & logs'
      : '查看活跃 TCP/UDP 会话、命中规则与内核日志';
  String get rulesProvidersTitle =>
      isEn ? 'Rules & Rule-Providers' : '分流规则与规则集';
  String get rulesProvidersSubtitle => isEn
      ? 'View active routing rules and rule-provider status'
      : '查看生效分流规则及 Rule-Providers 同步状态';

  String advancedSummary({
    required String dnsMode,
    required int mixedPort,
    required bool sniffer,
    required bool ipv6,
  }) => isEn
      ? '$dnsMode · Port $mixedPort · Sniffer ${sniffer ? "ON" : "OFF"} · IPv6 ${ipv6 ? "ON" : "OFF"}'
      : '$dnsMode · 端口 $mixedPort · 嗅探${sniffer ? "开" : "关"} · IPv6${ipv6 ? "开" : "关"}';

  String get closeOldConnTitle =>
      isEn ? 'Close Connections on Switch' : '切换节点断开旧连接';
  String get closeOldConnSubtitle => isEn
      ? 'Reset existing connections when switching proxy or mode'
      : '切点或切模式时自动清理历史长连接';
  String closeOldConnToggled(bool on) => isEn
      ? 'Close connections on switch: ${on ? "ON" : "OFF"}'
      : '切换节点断开旧连接：${on ? "已开启" : "已关闭"}';

  String get geoAutoUpdateTitle =>
      isEn ? 'Auto-Update Geo & Rule-Sets' : '规则集自动更新 (Rule-Set)';
  String get geoAutoUpdateSubtitle => isEn
      ? 'Sync GeoSite / MRS rules every 24 hours'
      : '每 24 小时自动同步最新 GeoSite / MRS 规则';
  String geoAutoUpdateToggled(bool on) => isEn
      ? 'Auto-update rules: ${on ? "ON" : "OFF"}'
      : '规则集自动更新：${on ? "已开启" : "已关闭"}';

  String get updateGeoNowTitle =>
      isEn ? 'Update GeoIP / GeoSite Now' : '立即更新 GeoIP / 规则库';
  String get updateGeoNowSubtitle => isEn
      ? 'Manually sync latest GeoIP & GeoSite databases'
      : '手动同步最新 GeoIP / GeoSite 数据库';

  // AdBlock
  String get adBlockTitle => isEn ? 'AdBlock' : '去广告拦截';
  String get adBlockSubtitleOff => isEn
      ? 'Block ad & tracker domains via Mihomo .mrs ruleset'
      : '基于 Mihomo .mrs 规则集拦截广告与追踪域名';
  String adBlockSubtitleOn(String presetLabel, int allowCount) {
    if (allowCount > 0) {
      return isEn
          ? '$presetLabel · $allowCount allowed'
          : '$presetLabel · $allowCount 个白名单域名';
    }
    return isEn ? '$presetLabel preset active' : '$presetLabel模式生效中';
  }

  String get adBlockPresetTitle => isEn ? 'Filter Preset' : '拦截强度';
  String get adBlockPresetBalanced => isEn ? 'Balanced' : '均衡';
  String get adBlockPresetStrict => isEn ? 'Strict' : '严格';
  String adBlockPresetLabel(AdBlockPreset preset) => switch (preset) {
        AdBlockPreset.balanced => adBlockPresetBalanced,
        AdBlockPreset.strict => adBlockPresetStrict,
      };
  String get adBlockAllowlistTitle => isEn ? 'Allowlist' : '放行白名单';
  String adBlockAllowlistSubtitle(int count) => count == 0
      ? (isEn ? 'Bypass AdBlock for trusted domains' : '为信任的域名放行广告拦截')
      : (isEn ? '$count domains allowed' : '已放行 $count 个域名');
  String get adBlockAllowlistSheetTitle =>
      isEn ? 'AdBlock Allowlist' : '广告拦截白名单';
  String get adBlockDomainHint =>
      isEn ? 'Enter domain (e.g. example.com)' : '输入域名（如 example.com）';
  String get adBlockAddBtn => isEn ? 'Add' : '添加';
  String get adBlockAllowBtn => isEn ? 'Allow' : '放行';
  String get adBlockAllowedSection => isEn ? 'Allowed Domains' : '已放行域名';
  String get adBlockAllowlistEmpty =>
      isEn ? 'No domains in allowlist yet' : '暂无放行域名';
  String get adBlockRecentBlockedSection =>
      isEn ? 'Recently Blocked' : '最近拦截';
  String get adBlockRecentBlockedEmpty => isEn
      ? 'Blocked ad domains will appear here while connected'
      : '连接后最近拦截的广告域名将显示在此处';
  String adBlockDashboardPill(int count) =>
      isEn ? 'AdBlock · $count blocked' : '去广告 · 已拦截 $count';
  String adBlockToggled(bool on) => isEn
      ? 'AdBlock ${on ? "enabled" : "disabled"}'
      : '去广告拦截${on ? "已开启" : "已关闭"}';
  String adBlockPresetSwitched(String presetLabel) => isEn
      ? 'AdBlock preset switched to $presetLabel'
      : '拦截强度已切换为$presetLabel';
  String adBlockDownloadFailed(Object e) =>
      isEn ? 'Failed to download AdBlock ruleset: $e' : '下载去广告规则集失败：$e';
  String get adBlockInvalidDomain =>
      isEn ? 'Please enter a valid domain name' : '请输入有效的域名';
  String adBlockDomainAllowed(String domain) =>
      isEn ? 'Allowed $domain' : '已放行 $domain';
  String adBlockDomainAlreadyAllowed(String domain) =>
      isEn ? '$domain is already allowed' : '$domain 已在白名单中';
  String adBlockDomainRemoved(String domain) =>
      isEn ? 'Removed $domain from allowlist' : '已从白名单移除 $domain';
  String adBlockConnectFallbackLog(Object e) => isEn
      ? 'AdBlock ruleset unavailable offline, continuing without AdBlock: $e'
      : '离线状态下无法下载去广告规则集，本次连接将临时关闭去广告：$e';

  String get themeRowTitle => isEn ? 'Theme' : '界面主题外观';
  String get themeRowSubtitle => isEn
      ? 'Minimal light canvas with optional dark mode'
      : '清爽悬浮卡片浅色，支持深色模式';
  String themeSwitched(String themeName) =>
      isEn ? 'Switched theme to $themeName' : '已切换至$themeName主题';

  String get delayUrlTitle => isEn ? 'Latency Test URL' : '延迟测速地址';
  String get checkUpdateTitle => isEn ? 'Check for Updates' : '检查更新';
  String checkUpdateSubtitle(String version, String channel) =>
      isEn ? 'Current version $version · $channel' : '当前版本 $version · $channel';
  String get checkingUpdateToast =>
      isEn ? 'Checking Google Play for updates...' : '正在检查新版本...';
  String alreadyLatestVersion(String version) =>
      isEn ? 'Already up to date ($version)' : '当前已是最新版本 ($version)';
  String get updateAvailableStarting => isEn
      ? 'New version found, starting update...'
      : '发现新版本，正在拉起 Google Play 更新...';
  String get playUpdateUnavailable => isEn
      ? 'In-app update requires installing from Google Play'
      : '当前为非 Google Play 安装包，暂不支持应用内更新';
  String newVersionFoundTitle(String version) =>
      isEn ? 'New Version $version' : '发现新版本 $version';
  String get releaseNotesEmpty =>
      isEn ? 'Bug fixes and stability improvements.' : '包含体验优化与问题修复。';
  String get downloadUpdateBtn => isEn ? 'Download' : '前往下载';
  String get noGithubReleaseYet =>
      isEn ? 'No release published on GitHub yet' : 'GitHub 仓库暂未发布正式版本';
  String get checkUpdateFailed =>
      isEn ? 'Failed to check for updates, please try later' : '检查更新失败，请稍后重试';
  String get updateReadyTitle => isEn ? 'Update Downloaded' : '新版本已下载完成';
  String get updateReadyBody => isEn
      ? 'Restart Pomelo now to install the latest version?'
      : '立即重启 Pomelo 以完成新版本安装？';
  String get restartNowBtn => isEn ? 'Restart Now' : '立即重启';
  String get laterBtn => isEn ? 'Later' : '稍后';
  String get updateNowBtn => isEn ? 'Update Now' : '立即更新';
  String get openInBrowserBtn => isEn ? 'Open in Browser' : '浏览器下载';
  String get otaDownloadingTitle => isEn ? 'Downloading Update' : '正在下载更新';
  String otaDownloadingProgress(String received, String total) =>
      isEn ? '$received / $total' : '已下载 $received / $total';
  String otaDownloadingUnknown(String received) =>
      isEn ? 'Downloaded $received' : '已下载 $received';
  String get otaVerifyingText => isEn
      ? 'Verifying installer integrity (SHA-256)...'
      : '正在校验安装包完整性 (SHA-256)...';
  String get otaInstallingText => isEn
      ? 'Closing Pomelo and starting installer...'
      : '正在关闭 Pomelo 并启动安装程序...';
  String get otaFailedTitle => isEn ? 'Update Failed' : '更新失败';
  String get otaChecksumMismatch => isEn
      ? 'Installer verification failed (SHA-256 mismatch). Please retry or download manually.'
      : '安装包校验失败（SHA-256 不匹配），请重试或前往浏览器手动下载。';
  String get otaLaunchFailed => isEn
      ? 'Could not launch the installer automatically.'
      : '无法自动启动安装程序，请重试或前往浏览器下载。';
  String get otaDownloadCancelled =>
      isEn ? 'Update download cancelled.' : '已取消更新下载。';
  String get otaRetryBtn => isEn ? 'Retry' : '重试';
  String get otaRetryInstallBtn => isEn ? 'Retry Install' : '重新启动安装';
  String get otaCloseBtn => isEn ? 'Close' : '关闭';
  String otaInstallerSize(String size) =>
      isEn ? 'Installer size: $size' : '安装包大小：$size';
  String get updateAvailablePromptBody => isEn
      ? 'A new version is available. Download and install now?'
      : '检测到新版本可用，是否立即下载并安装？';
  String get androidOtaPromptBody => isEn
      ? 'Tap "Update Now" to download and install inside the app.'
      : '点击「立即更新」将在应用内下载并调起安装。';
  String get otaCancelBtn => isEn ? 'Cancel' : '取消';
  String get otaInstallPermissionTitle =>
      isEn ? 'Allow App Installs' : '需要安装权限';
  String get otaInstallPermissionBody => isEn
      ? 'Please allow Pomelo to install unknown apps in system settings. Return here to continue automatically.'
      : '请在系统设置中允许 Pomelo「安装未知应用」，返回应用后将自动继续安装。';
  String get otaContinueInstallBtn => isEn ? 'Continue Install' : '继续安装';
  String get otaInstallerOpenedTitle =>
      isEn ? 'Installer Ready' : '已调起安装器';
  String get otaInstallerOpenedText => isEn
      ? 'Follow the system prompt to complete the update.'
      : '请按照系统安装提示完成更新。';
  String get otaReinstallBtn => isEn ? 'Install Again' : '重新安装';
  String get otaMissingChecksumError => isEn
      ? 'Checksum file unavailable for verification. Retry or open in browser.'
      : '未找到校验文件，无法完成完整性校验，请重试或使用浏览器下载。';
  String sidebarUpdateAvailable(String version) =>
      isEn ? 'Update $version available' : '发现新版本 $version';
  String get delayUrlUpdated => isEn ? 'Latency test URL updated' : '已更新测速地址';
  String get delayUrlInvalid =>
      isEn ? 'Please enter a valid HTTP/HTTPS URL' : '请输入有效的 HTTP/HTTPS 地址';
  String get saveUrlBtn => isEn ? 'Save URL' : '保存地址';

  String get aboutTitle => isEn ? 'About' : '关于';
  String aboutRowSubtitle(String version) => 'Pomelo $version';
  String get appNameLabel => isEn ? 'App Name' : '应用名称';
  String get appVersionLabel => isEn ? 'App Version' : '应用版本';
  String get coreVersionLabel => isEn ? 'Core Version' : '内核版本';
  String get licenseLabel => isEn ? 'License' : '开源协议';
  String get openSourceLicensesTitle => isEn ? 'Open-Source Licenses' : '开源许可';
  String get openSourceLicensesSubtitle =>
      isEn ? 'View third-party open-source notices' : '查看第三方开源组件与许可协议';
  String checkUpdateChannelSubtitle(String channel) =>
      isEn ? 'Channel: $channel' : '更新渠道：$channel';

  String languageSwitched(String langName) =>
      isEn ? 'Language switched: $langName' : '语言已切换：$langName';

  // Advanced overrides sheet
  String get snifferTitle => isEn ? 'Domain Sniffer' : '域名嗅探 (Sniffer)';
  String get snifferSubtitle => isEn
      ? 'Sniff HTTP/TLS/QUIC hostnames for accurate routing'
      : '嗅探 HTTP/TLS/QUIC 真实域名，提升分流命中率';
  String get unifiedDelayTitle =>
      isEn ? 'Unified Delay' : '统一延迟 (Unified Delay)';
  String get unifiedDelaySubtitle => isEn
      ? 'Remove handshake overhead for consistent delay checks'
      : '去除握手延迟误差，测速结果更准确';
  String get ipv6Title => isEn ? 'IPv6 Support' : 'IPv6 流量支持';
  String get ipv6Subtitle => isEn
      ? 'Enable IPv6 routing & DNS resolution in core'
      : '启用内核与 DNS 的 IPv6 解析转发';
  String get dnsModeLabel => isEn ? 'DNS Enhanced Mode' : 'DNS 增强模式';
  String get dnsFakeIpOption =>
      isEn ? 'Fake-IP (Recommended · Fast)' : 'Fake-IP (推荐 · 更快)';
  String get dnsRedirHostOption => 'Redir-Host';
  String get mixedPortLabel =>
      isEn ? 'Local Mixed Proxy Port (Mixed Port)' : '本地混合代理端口 (Mixed Port)';
  String get portRangeInvalid =>
      isEn ? 'Port must be between 1024 and 65535' : '端口号需在 1024 - 65535 之间';
  String get saveOverridesBtn => isEn ? 'Save Overrides' : '保存覆写配置';
  String get overridesSaved => isEn ? 'Core overrides saved' : '高级覆写配置已保存';
  String get perAppUpdated => isEn ? 'Per-app proxy updated' : '分应用设置已更新';

  // Connections & Logs sheet
  String activeConnectionsTab(int count) =>
      isEn ? 'Connections ($count)' : '活跃连接 ($count)';
  String coreLogsTab(int count) =>
      isEn ? 'Core Logs ($count)' : '内核日志 ($count)';
  String get activeConnectionsShort => isEn ? 'Connections' : '活跃连接';
  String get liveLogsShort => isEn ? 'Live Logs' : '实时日志';
  String get closeAllBtn => isEn ? 'Close All' : '全部断开';
  String get clearLogsBtn => isEn ? 'Clear' : '清空日志';
  String get logsCleared => isEn ? 'Logs cleared' : '已清空日志';
  String get filterConnHint =>
      isEn ? 'Filter host, rule, or outbound...' : '筛选域名、规则或出站节点...';
  String get allFilter => isEn ? 'All' : '全部';
  String get noMatchingConns =>
      isEn ? 'No matching active connections' : '当前无匹配活跃代理连接';
  String get disconnectBtn => isEn ? 'Close' : '断开';
  String get noLogs => isEn ? 'No logs yet' : '暂无日志记录';

  // Per-App sheet
  String get perAppSheetTitle => isEn ? 'Per-App Proxy' : '分应用代理';
  String get perAppBlacklistTab =>
      isEn ? 'Bypass Selected (Blacklist)' : '绕过所选 (黑名单)';
  String get perAppWhitelistTab =>
      isEn ? 'Proxy Only Selected (Whitelist)' : '仅代理所选 (白名单)';
  String get searchAppsHint =>
      isEn ? 'Search app name or package...' : '搜索应用名或包名...';

  // Rules & Providers sheet
  String ruleProvidersHeader(int count) =>
      isEn ? 'Rule-Providers ($count)' : '规则集 ($count)';
  String activeRulesHeader(int count) =>
      isEn ? 'Active Rules ($count)' : '生效规则 ($count)';
  String get updateAllBtn => isEn ? 'Update All' : '全部更新';
  String get syncingAllProviders =>
      isEn ? 'Syncing all rule-providers...' : '正在同步全部规则集...';
  String get providersSynced => isEn ? 'All rule-providers synced' : '规则集已同步完成';
  String get ruleProvidersTab => isEn ? 'Rule-Providers' : '规则集';
  String get activeRulesTab => isEn ? 'Active Rules' : '生效规则';
  String get searchRulesHint =>
      isEn ? 'Search domain, rule type, or target...' : '搜索域名、规则类型或出站策略...';
  String get connectToViewRules =>
      isEn ? 'Connect VPN to view live routing rules' : '请先连接代理以查看内核实时规则';
  String get noRuleProviders => isEn
      ? 'No remote Rule-Providers in active profile'
      : '当前订阅未配置远程 Rule-Providers';
  String ruleProviderMeta(String behavior, int count, String vehicle) => isEn
      ? '${behavior.toUpperCase()} · $count rules · $vehicle'
      : '${behavior.toUpperCase()} · $count 条规则 · $vehicle';
  String get noMatchingRules => isEn ? 'No matching rules' : '没有匹配的分流规则';

  // Controller / Provider toasts & errors
  String get coreReadyLog => isEn
      ? 'Pomelo ready · mihomo v1.19.34 core loaded'
      : 'Pomelo 就绪 · mihomo v1.19.34 核心模块已加载';
  String get startingInProgress => isEn ? 'Starting...' : '正在启动中...';
  String get importProfileFirst => isEn
      ? 'Please import a profile on the Profiles tab first'
      : '请先在「订阅」页导入配置文件';
  String get vpnPermissionCancelled =>
      isEn ? 'VPN permission denied' : '已取消 VPN 授权';
  String get profileFileMissing => isEn
      ? 'Profile file missing, please re-import or refresh'
      : '配置文件不存在，请重新导入或更新订阅';
  String get coreStartTimeout => isEn
      ? 'Core startup timed out, please check your config or network'
      : '内核启动超时，请检查配置或网络后重试';
  String get coreStartTimeoutToast =>
      isEn ? 'Core startup timed out, please retry' : '内核启动超时，请重试';
  String connectFailed(String msg) =>
      isEn ? 'Connection failed: $msg' : '连接失败：$msg';
  String get connectedTunReady =>
      isEn ? 'mihomo core & TUN interface ready' : 'mihomo 内核与 TUN 网卡已就绪';
  String get connectedSystemProxyReady =>
      isEn ? 'Connected · System Proxy enabled' : '已连接 · 系统代理已开启';
  String get connectedHttpReady =>
      isEn ? 'mihomo core & HTTP proxy ready' : 'mihomo 内核与系统 HTTP 代理已就绪';
  String get platformUnsupported =>
      isEn ? 'Proxy service is not supported on this platform' : '当前设备暂不支持代理服务';
  String startFailed(Object e) => isEn ? 'Failed to start: $e' : '启动失败：$e';
  String get disconnectedToast => isEn ? 'VPN disconnected' : '已断开代理连接';
  String get settingsSaved => isEn ? 'Settings saved' : '设置已保存';
  String get connectBeforeUpdateGeo =>
      isEn ? 'Please connect VPN before updating databases' : '请先连接代理后再更新规则库';
  String get geoUpdated =>
      isEn ? 'GeoIP / GeoSite databases updated' : 'GeoIP / GeoSite 规则库已更新';
  String geoUpdateFailed(Object e) =>
      isEn ? 'Database update failed: $e' : '规则库更新失败：$e';
  String get connectBeforeUpdateProvider =>
      isEn ? 'Please connect VPN before updating rule-sets' : '请先连接代理后再更新规则集';
  String providerUpdated(String name) =>
      isEn ? 'Rule-provider $name updated' : '规则集 $name 已更新';
  String updateFailed(Object e) => isEn ? 'Update failed: $e' : '更新失败：$e';
  String modeSwitched(String modeLabel) =>
      isEn ? 'Switched to $modeLabel mode' : '已切换至 $modeLabel模式';
  String get groupNotFound => isEn ? 'Proxy group not found' : '未找到策略组';
  String nodeFixed(String group, String node) =>
      isEn ? 'Pinned [$group] → $node' : '已固定 [$group] → $node';
  String nodeSelected(String group, String node) =>
      isEn ? 'Switched [$group] → $node' : '已切换 [$group] → $node';
  String unfixFailed(Object e) =>
      isEn ? 'Failed to restore auto mode: $e' : '恢复自动选择失败：$e';
  String groupUnfixed(String group) =>
      isEn ? '[$group] restored to auto selection' : '[$group] 已恢复自动选择';
  String get nodeNotFound => isEn ? 'Node not found' : '未找到节点';
  String get connectBeforeTest =>
      isEn ? 'Please connect VPN before testing latency' : '请先连接代理后再测速';
  String nodeDelayResult(String node, int ms) => '$node: $ms ms';
  String nodeDelayTimeout(String node) =>
      isEn ? '$node: Timeout' : '$node：测速超时';
  String get noAvailableProfile => isEn ? 'No active profile' : '无可用订阅';
  String switchedProfile(String name) =>
      isEn ? 'Switched profile: $name' : '已切换订阅：$name';
  String reloadedProfile(String name) =>
      isEn ? 'Profile reloaded: $name' : '配置已重载：$name';
  String reloadFailed(Object e) => isEn ? 'Reload failed: $e' : '热重载失败：$e';
  String get noTestableGroup => isEn ? 'No proxy group to test' : '当前无可测速策略组';
  String groupTestDone(int count) =>
      isEn ? 'Test complete: $count reachable nodes' : '测速完成：$count 个可用节点';
  String testFailed(Object e) => isEn ? 'Latency test failed: $e' : '测速失败：$e';
  String get connectBeforeCheck =>
      isEn ? 'Please connect VPN before checking' : '请先连接代理后再检测';
  String checkOk(int ms) =>
      isEn ? '204 OK · Outbound latency $ms ms' : '204 响应正常 · 出口延迟 $ms ms';
  String get checkTimeout => isEn ? 'Outbound node timed out' : '当前出口节点连接超时';
  String get connectionClosed => isEn ? 'Connection closed' : '已关闭该连接';
  String get allConnectionsClosed =>
      isEn ? 'Closed all active connections' : '已断开全部活跃连接';

  static const List<MapEntry<String, String>> _groupNamePhrases = [
    MapEntry('全球直连', 'Direct'),
    MapEntry('国内直连', 'Direct'),
    MapEntry('直接连接', 'Direct'),
    MapEntry('全球拦截', 'Ad Block'),
    MapEntry('广告拦截', 'Ad Block'),
    MapEntry('应用净化', 'App Clean'),
    MapEntry('隐私防护', 'Privacy'),
    MapEntry('漏网之鱼', 'Final'),
    MapEntry('兜底分流', 'Final'),
    MapEntry('节点选择', 'Proxy Select'),
    MapEntry('代理选择', 'Proxy Select'),
    MapEntry('手动选择', 'Manual Select'),
    MapEntry('手动切换', 'Manual Select'),
    MapEntry('自动选择', 'Auto Select'),
    MapEntry('自动测速', 'Auto Select'),
    MapEntry('故障转移', 'Fallback'),
    MapEntry('负载均衡', 'Load Balance'),
    MapEntry('电报消息', 'Telegram'),
    MapEntry('电报信息', 'Telegram'),
    MapEntry('油管视频', 'YouTube'),
    MapEntry('奈飞视频', 'Netflix'),
    MapEntry('奈飞节点', 'Netflix Nodes'),
    MapEntry('巴哈姆特', 'Bahamut'),
    MapEntry('哔哩哔哩', 'Bilibili'),
    MapEntry('国外媒体', 'Global Media'),
    MapEntry('国内媒体', 'CN Media'),
    MapEntry('谷歌服务', 'Google Services'),
    MapEntry('谷歌FCM', 'Google FCM'),
    MapEntry('微软服务', 'Microsoft'),
    MapEntry('微软Bing', 'Microsoft Bing'),
    MapEntry('微软云盘', 'OneDrive'),
    MapEntry('苹果服务', 'Apple Services'),
    MapEntry('游戏平台', 'Gaming'),
    MapEntry('网易音乐', 'NetEase Music'),
    MapEntry('人工智能', 'AI Services'),
    MapEntry('AI服务', 'AI Services'),
    MapEntry('香港节点', 'Hong Kong'),
    MapEntry('台湾节点', 'Taiwan'),
    MapEntry('狮城节点', 'Singapore'),
    MapEntry('新加坡节点', 'Singapore'),
    MapEntry('日本节点', 'Japan'),
    MapEntry('美国节点', 'United States'),
    MapEntry('韩国节点', 'South Korea'),
    MapEntry('英国节点', 'United Kingdom'),
    MapEntry('其他地区', 'Other Regions'),
    MapEntry('其他节点', 'Other Regions'),
    MapEntry('备用节点', 'Backup'),
    MapEntry('备用', 'Backup'),
    MapEntry('默认', 'Default'),
  ];

  String get activeInUseBadge => isEn ? 'Active' : '使用中';
  String get currentActiveLabel => isEn ? 'In Use' : '当前生效';

  // Desktop macOS-aligned sidebar & views
  String get sidebarSectionMonitor => isEn ? 'Monitor' : '监控';
  String get sidebarSectionSystem => isEn ? 'System' : '系统';
  String get navConnections => isEn ? 'Connections' : '连接';
  String get navLogs => isEn ? 'Logs' : '日志';
  String get navRules => isEn ? 'Rules' : '规则';
  String get desktopDisconnected => isEn ? 'Disconnected' : '未连接';
  String get desktopSwitchShort => isEn ? 'Switch' : '切换';
  String get desktopSortDefault => isEn ? 'Default Order' : '默认排序';
  String get desktopSortLatency => isEn ? 'Lowest Latency' : '延迟优先';
  String get desktopTestAll => isEn ? 'Test All' : '全部测速';
  String get desktopTestGroup => isEn ? 'Test Group' : '分组测速';
  String get desktopSearchNodesGroups =>
      isEn ? 'Search nodes or groups...' : '搜索节点或策略组...';
  String get desktopFlatNodesHeader => isEn ? 'Nodes' : '节点列表';
  String get desktopActiveChainInUse => isEn ? 'In Use' : '生效中';
  String get desktopStandbySelected => isEn ? 'Selected' : '已选';
  String get desktopImport => isEn ? 'Import' : '导入订阅';
  String get desktopImportFromUrl => isEn ? 'Import from URL' : '从链接导入';
  String get desktopImportLocalFile => isEn ? 'Import Local File' : '导入本地文件';
  String get desktopPasteShareLinks =>
      isEn ? 'Paste Share Links' : '粘贴节点/YAML';
  String get desktopEditYaml => isEn ? 'Edit YAML' : '编辑配置';
  String get desktopRenameEdit => isEn ? 'Edit Info' : '编辑信息';
  String get desktopCopyUrl => isEn ? 'Copy URL' : '复制订阅链接';
  String get desktopUrlCopied => isEn ? 'URL copied' : '已复制订阅链接';
  String get desktopUpdate => isEn ? 'Update' : '更新';
  String get desktopSortNewest => isEn ? 'Newest' : '最新';
  String get desktopSortTraffic => isEn ? 'Traffic' : '流量';
  String get desktopAutoScroll => isEn ? 'Auto-scroll' : '自动滚动';
  String get desktopPause => isEn ? 'Pause' : '暂停';
  String get desktopResume => isEn ? 'Resume' : '继续';
  String get desktopCopyAll => isEn ? 'Copy All' : '复制全部';
  String get desktopLogsCopied => isEn ? 'Logs copied' : '已复制日志';
  String get desktopSecNetworkRouting =>
      isEn ? 'Network & Routing' : '网络与路由';
  String get desktopSecCoreEngine => isEn ? 'Core Engine & DNS' : '内核与 DNS';
  String get desktopSecAppearance => isEn ? 'Appearance & Language' : '外观与语言';
  String get desktopSecWindowsIntegration =>
      isEn ? 'Windows Integration' : 'Windows 系统集成';
  String get desktopSecAboutUpdates => isEn ? 'About & Updates' : '关于与更新';
  String get desktopCopyProxyEnv =>
      isEn ? 'Copy Terminal Proxy Env' : '复制终端代理环境变量';
  String get desktopCopiedProxyEnv =>
      isEn ? 'Proxy env command copied' : '已复制终端代理环境变量命令';
  String get desktopSave => isEn ? 'Save' : '保存';
  String get desktopUpdateAvailable => isEn ? 'Update Available' : '发现新版本';
  String get desktopUntested => isEn ? 'Untested' : '未测速';
  String get desktopAdBlockBlockedMetric => isEn ? 'Blocked' : '已拦截';
  String get desktopRulesCountUnit => isEn ? 'rules' : '条规则';
  String get desktopNodesUnit => isEn ? 'nodes' : '个节点';
  String get desktopUsedTraffic => isEn ? 'Used' : '已用';
  String get desktopExpiresPrefix => isEn ? 'Expires' : '到期';
  String get desktopNoActiveConnections =>
      isEn ? 'No Active Connections' : '暂无活跃连接';
  String get desktopConnectFirstHint =>
      isEn ? 'Connect proxy to view live data' : '连接代理后即可查看实时数据';
  String get desktopElevatedReady => isEn ? 'Admin' : '已授权';
  String get desktopNeedsAdmin => isEn ? 'Needs Admin' : '需管理员';
  String get desktopThemeSystem => isEn ? 'System' : '跟随系统';
  String get desktopThemeLight => isEn ? 'Light' : '浅色';
  String get desktopThemeDark => isEn ? 'Dark' : '深色';
  String get desktopSearchLogsHint =>
      isEn ? 'Filter logs...' : '筛选日志内容...';
  String get desktopMoreActions => isEn ? 'More Actions' : '更多操作';
  String get desktopRefreshTooltip => isEn ? 'Refresh' : '刷新';
  String get desktopClearSearchTooltip => isEn ? 'Clear search' : '清空搜索';
  String get desktopCloseConnectionTooltip =>
      isEn ? 'Close connection' : '断开此连接';
  String get desktopRefreshProviderTooltip =>
      isEn ? 'Refresh rule-provider' : '刷新规则集';
  String get windowMinimizeTooltip => isEn ? 'Minimize' : '最小化';
  String get windowMaximizeTooltip => isEn ? 'Maximize' : '最大化';
  String get windowRestoreTooltip => isEn ? 'Restore' : '还原';
  String get windowCloseTooltip => isEn ? 'Close' : '关闭';
  String get desktopCoreVersionPrefix => isEn ? 'Core' : '内核';
  String get desktopMixedPortTitle =>
      isEn ? 'Local Mixed Proxy Port' : '本地混合代理端口';
  String get desktopSnifferTitle => isEn ? 'Domain Sniffer' : '域名嗅探';
  String get desktopUnifiedDelayTitle =>
      isEn ? 'Unified Delay' : '统一延迟测速';
  String get desktopGeoAutoUpdateTitle =>
      isEn ? 'Auto-Update Geo & Rule-Sets' : '自动更新规则集';
  String desktopLogLevelLabel(String level) {
    switch (level.toLowerCase()) {
      case 'all':
        return isEn ? 'All' : '全部';
      case 'debug':
        return 'DEBUG';
      case 'info':
        return 'INFO';
      case 'warning':
        return 'WARNING';
      case 'error':
        return 'ERROR';
      default:
        return level.toUpperCase();
    }
  }
  String get desktopNoProfilesSubtitle => isEn
      ? 'Click Import to add a subscription URL, local YAML, or paste share links'
      : '点击右上角「导入订阅」添加订阅链接、本地 YAML 或粘贴节点分享链接';
  String get privacyPolicyTitle => isEn ? 'Privacy Policy' : '隐私政策';

  /// Translates common Clash / ACL4SSR strategy group names for display when English UI is active,
  /// while leaving custom leaf server names (e.g., `SG-WS-443`) untouched.
  String localizeGroupName(String raw) {
    if (!isEn || raw.isEmpty) return raw;
    var out = raw;
    for (final entry in _groupNamePhrases) {
      if (out.contains(entry.key)) {
        out = out.replaceAll(entry.key, entry.value);
      }
    }
    return out;
  }
}

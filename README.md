# Pomelo

[English](#english) | [简体中文](#简体中文)

---

## 简体中文

基于 **Flutter**（Android & iOS）与 **[mihomo (Clash.Meta)](https://github.com/MetaCubeX/mihomo)** 内核的开源移动端网络代理客户端。主打直观简洁的单节点体验（隐藏繁琐策略组嵌套）、全链路分流与加密隧道接管。

### 核心特性
- **纯净节点体验**：按订阅分组展示真实代理服务器节点，支持一键连通性测速（支持已连接核心测速与未连接状态下的直连 TCP 握手测速）。
- **多协议与链接导入**：支持 Clash/Mihomo YAML 订阅链接、二维码扫描、本地配置文件，以及单条/批量分享链接（`vless://`、`vmess://`、`trojan://`、`ss://`、`hysteria2://`、`tuic://` 等，含 XTLS-Vision、Reality、WebSocket、gRPC、XHTTP/SplitHTTP）。
- **安全隧道与精准分流**：内置 gVisor 用户态 TUN 虚拟网卡，支持规则/全局/直连模式、绕过局域网与大陆直连（`GEOIP,CN`）、分应用代理（黑白名单）及 IPv6 控制。
- **双渠道版本更新**：
  - **Google Play 渠道**（`DIST_CHANNEL=play`）：集成 Google Play 官方 In-App Updates 弹性更新，100% 符合 Play 商店政策。
  - **GitHub 直装渠道**（`DIST_CHANNEL=direct`）：对接 GitHub Releases API 检测新版本并按设备 ABI 跳转到对应 APK 下载页。
- **快捷控制**：支持 Android 桌面小组件、通知栏快速设置磁贴（Quick Settings Tile）与桌面图标长按快捷菜单（「切换连接」/「扫描二维码」）。

### 项目结构
```text
Pomelo/
├── core/                         # Go mihomo 内核胶水层 (v1.19.34)
│   ├── bridge.go                 # Start / Stop / ReloadConfig / ValidateConfig / GetVersion
│   ├── protect.go                # Android VpnService socket protect 钩子
│   ├── memory.go                 # iOS NetworkExtension 内存上限控制
│   └── scripts/
│       ├── build_android.sh      # gomobile bind -> android/app/libs/mihomo-core.aar
│       └── build_ios.sh          # gomobile bind -> ios/Frameworks/MihomoCore.xcframework
├── lib/                          # Flutter 跨平台 UI 与业务逻辑
│   ├── core/                     # Mihomo API、YAML 配置引擎、分享链接转换、双渠道更新服务
│   ├── l10n/                     # 中英双语本地化文案
│   ├── pages/                    # 连接、节点、订阅、设置页面与二维码扫描
│   ├── state/                    # Riverpod 状态管理
│   └── widgets/                  # 通用 UI 组件
├── android/                      # Android VpnService、Quick Settings Tile、App Shortcuts、Play In-App Updates
├── ios/                          # NETunnelProviderManager 与 PacketTunnelProvider 源码
├── docs/privacy.html             # GitHub Pages 隐私政策静态页
├── PRIVACY.md                    # 隐私政策（中英双语）
└── LICENSE                       # GNU General Public License v3.0
```

### 双渠道构建指南

#### 1. 构建内核（首次或升级内核时执行）
```bash
# Android AAR
./core/scripts/build_android.sh

# iOS XCFramework
./core/scripts/build_ios.sh
```

#### 2. Google Play 商店渠道构建（AAB，内置 Play 应用内更新）
```bash
flutter build appbundle --release --dart-define=DIST_CHANNEL=play
```

#### 3. 官网 / GitHub 直装渠道构建（分架构 APK，内置 GitHub Releases 更新检查）
```bash
flutter build apk --release \
  --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo
```

> **签名提示**：发布前请自行生成上传密钥 `.jks`，并在 `android/key.properties` 中配置 `storePassword`、`keyPassword`、`keyAlias` 与 `storeFile`。仓库已将密钥文件加入 `.gitignore`，切勿公开提交私钥。

### 运行测试
```bash
cd core && go test -v -tags "with_gvisor,cmfa" ./...
flutter analyze
flutter test
```

### 隐私与合规声明
- Pomelo 为纯本地客户端工具，**不内置任何节点、不提供 VPN 服务、不收集或上传任何用户流量与个人数据**。
- 隐私政策详见 [PRIVACY.md](./PRIVACY.md) 或在线页面 [Privacy Policy](https://ivan0525.github.io/Pomelo/privacy.html)。
- 请在所在国家或地区法律法规允许范围内合法使用网络工具。

### 开源许可
本项目基于 **GNU General Public License v3.0 (GPL-3.0)** 协议开源，详见 [LICENSE](./LICENSE)。

---

## English

Pomelo is an open-source mobile proxy client powered by **Flutter** (Android & iOS) and the **[mihomo (Clash.Meta)](https://github.com/MetaCubeX/mihomo)** core, designed for a clean subscription-grouped node experience without nested strategy-group clutter.

### Key Features
- **Clean Subscription-Grouped Node List**: Direct node selection organized by subscription, with one-tap connectivity testing (live core URL-test when connected, or direct TCP handshake RTT when disconnected).
- **Wide Protocol & Import Support**: Clash/Mihomo YAML URLs, QR code scanning, local `.yaml` files, and share links (`vless://`, `vmess://`, `trojan://`, `ss://`, `hysteria2://`, `tuic://`, etc., including XTLS-Vision, Reality, WS, gRPC, and XHTTP).
- **System Tunnel & Smart Routing**: User-space gVisor TUN, Rule/Global/Direct modes, automatic Mainland China & LAN bypass rules, Per-App Proxy (allow/bypass lists), and DNS `fake-ip`/`redir-host` options.
- **Dual-Channel App Updates**:
  - `DIST_CHANNEL=play`: Official Google Play In-App Updates API.
  - `DIST_CHANNEL=direct`: Checks GitHub Releases API (`ivan0525/Pomelo`) and routes to the matching ABI `.apk`.
- **Android System Integrations**: Home-screen toggle widget, Quick Settings tile, and launcher long-press shortcuts (Toggle VPN & Scan QR).

### Build & Test
```bash
# Google Play Release Bundle (Play In-App Updates)
flutter build appbundle --release --dart-define=DIST_CHANNEL=play

# GitHub Direct Release APKs (GitHub Releases update check)
flutter build apk --release --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo

# Tests
cd core && go test -v -tags "with_gvisor,cmfa" ./...
flutter analyze
flutter test
```

### Privacy & License
- Privacy Policy: [PRIVACY.md](./PRIVACY.md) / [Online Page](https://ivan0525.github.io/Pomelo/privacy.html)
- Licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](./LICENSE).

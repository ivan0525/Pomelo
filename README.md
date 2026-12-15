<div align="center">

# Pomelo

**An open-source cross-platform network proxy client powered by Flutter and mihomo (Clash.Meta).**  
基于 Flutter 与 mihomo (Clash.Meta) 内核构建的开源跨平台网络代理客户端。

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](./LICENSE)
[![Release](https://img.shields.io/github/v/release/ivan0525/Pomelo?color=green)](https://github.com/ivan0525/Pomelo/releases)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Windows-lightgrey.svg)](#下载与安装)
[![Core](https://img.shields.io/badge/Core-mihomo%20v1.19.34-orange.svg)](https://github.com/MetaCubeX/mihomo)

[官方网站 / Website](https://pomelo.pomelodo.com/) · [简体中文](#简体中文) · [English](#english) · [Releases](https://github.com/ivan0525/Pomelo/releases) · [Privacy Policy](https://pomelo.pomelodo.com/privacy.html)

</div>

---

## Screenshots / 应用截图

<table>
  <tr>
    <td align="center">
      <img src="./docs/screenshots/connect.png" width="200" alt="Connect Dashboard" /><br />
      <sub><b>Connect / 连接</b></sub>
    </td>
    <td align="center">
      <img src="./docs/screenshots/proxies.png" width="200" alt="Proxies" /><br />
      <sub><b>Proxies / 节点</b></sub>
    </td>
    <td align="center">
      <img src="./docs/screenshots/profiles.png" width="200" alt="Profiles" /><br />
      <sub><b>Profiles / 订阅</b></sub>
    </td>
    <td align="center">
      <img src="./docs/screenshots/settings.png" width="200" alt="Settings" /><br />
      <sub><b>Settings / 设置</b></sub>
    </td>
  </tr>
</table>

---

## 简体中文

### 简介

**Pomelo** 是一款基于 **Flutter**（Android / iOS / Windows）与原生 **SwiftUI + Liquid Glass**（macOS），并由 **[mihomo (Clash.Meta)](https://github.com/MetaCubeX/mihomo)** 内核驱动的开源跨平台代理客户端，支持 Android、iOS、macOS 与 Windows 桌面端。应用致力于提供清晰直观的交互体验、完备的现代代理协议支持，以及稳定可靠的系统代理与虚拟网卡（TUN）流量接管能力。

### 主要功能

- **多协议支持**：兼容 `VLESS`（XTLS-Vision / Reality）、`VMess`、`Trojan`、`Shadowsocks`、`Hysteria2`、`TUIC`、`WireGuard` 等主流协议，支持 WebSocket、gRPC、XHTTP/SplitHTTP 等传输方式。
- **订阅与配置管理**：
  - 支持导入 Clash / Mihomo YAML 订阅链接、本地配置文件、二维码扫描与分享链接（支持单条与批量导入）。
  - 自动解析订阅流量用量与到期时间，支持自定义后台自动更新周期。
  - 支持 `clash://` 与 `mihomo://` 深度链接一键导入。
- **节点管理与测速**：按订阅分组清晰展示代理节点，支持关键词实时搜索、单键全量连通性测速与快速切换。
- **系统隧道与灵活分流**：
  - 内置用户态 gVisor TUN 虚拟网卡，支持 **规则（Rule）**、**全局（Global）** 与 **直连（Direct）** 三种运行模式。
  - 支持局域网及常见直连流量绕过、Android 分应用代理（黑名单 / 白名单）、DNS `fake-ip` / `redir-host` 模式、流量嗅探与 IPv6 控制。
- **实时监控与系统集成**：
  - 提供连接状态仪表盘、实时上下行速率曲线、活跃连接排查与核心日志查看。
  - 支持浅色 / 深色主题与简体中文 / English 双语切换。
  - 集成 Android 桌面小组件、系统通知栏快捷设置磁贴（Quick Settings Tile）与桌面图标快捷方式。
  - Windows 桌面端支持系统代理（免管理员权限开箱即用）、可选 Wintun TUN 模式、系统托盘快捷控制、开机自启、单实例、`clash://`/`mihomo://` 协议关联，以及向导式安装与安全应用内 OTA 在线更新。
  - macOS 桌面端基于原生 **Swift 6 + SwiftUI** 开发，完整支持 **macOS 26+ 液态玻璃（Liquid Glass）** 动态折射/形态切换、系统菜单栏控制、原生 `networksetup` 系统代理、`clash://`/`mihomo://` 深度链接、登录自启与 SHA-256 校验 OTA 更新。

### 下载与安装

请前往 [GitHub Releases](https://github.com/ivan0525/Pomelo/releases) 下载对应设备架构的签名安装包：

- `Pomelo-v*-arm64-v8a.apk`：适用于绝大多数现代 Android 手机与平板（ARM64）。
- `Pomelo-v*-x86_64.apk`：适用于 x86_64 模拟器与部分平板设备。
- `Pomelo-v*-windows-x64-setup.exe`：适用于 Windows 10/11 (x64) 桌面端的向导式安装程序（含中文/英文向导、桌面与开始菜单快捷方式、协议关联与标准卸载）。
- `Pomelo-v*-macos-arm64.dmg`：适用于 Apple Silicon（M 系列芯片）的原生 SwiftUI 液态玻璃 macOS 桌面客户端安装包。
- `Pomelo-v*-macos-x64.dmg`：适用于 Intel 芯片的原生 SwiftUI 液态玻璃 macOS 桌面客户端安装包。
- 下载后可通过 Release 附带的 `SHA256SUMS.txt` / `SHA256SUMS-macos.txt` / `SHA256SUMS-windows.txt` 校验文件完整性。

### 从源码构建

#### 环境要求

- Flutter SDK（Dart >= 3.x）
- Go 与 `gomobile`（用于编译 mihomo 内核）
- Android SDK / NDK（构建 Android）或 Xcode（构建 iOS）
- Visual Studio 2022（含「使用 C++ 的桌面开发」工作负载，用于构建 Windows 桌面端）

#### 1. 构建 mihomo 内核库

```bash
# Android AAR (输出至 android/app/libs/mihomo-core.aar)
./core/scripts/build_android.sh

# iOS XCFramework (输出至 ios/Frameworks/MihomoCore.xcframework)
./core/scripts/build_ios.sh

# macOS 内核二进制 (输出至 macos/Resources/pomelo-core)
./core/scripts/build_macos.sh --arch universal

# Windows 内核与 Wintun 驱动 (输出至 windows/runner/resources/core/)
powershell -ExecutionPolicy Bypass -File ./core/scripts/build_windows.ps1 -DownloadWintun
```

#### 2. 构建应用安装包

```bash
# 构建 Android Release APK（分 ABI）
flutter build apk --release \
  --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo

# 构建 Android Release App Bundle (Google Play)
flutter build appbundle --release \
  --dart-define=DIST_CHANNEL=play

# 构建 Windows Release 桌面端 (输出至 build/windows/x64/runner/Release/)
flutter build windows --release \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo

# 打包 Windows Setup 安装向导程序 (需 Inno Setup 6，输出至 dist/)
powershell -ExecutionPolicy Bypass -File ./windows/installer/build_installer.ps1

# 构建并打包原生 macOS .app 与通用 .dmg 安装镜像 (输出至 dist/)
./macos/scripts/build_app.sh --arch universal --dmg
```

> **签名说明**：构建 Release 包前，请先准备签名密钥并在 `android/key.properties` 中配置 `storePassword`、`keyPassword`、`keyAlias` 与 `storeFile`。`key.properties` 与 `.jks` / `.keystore` 文件已纳入 `.gitignore`，请妥善保管并勿提交至版本库。

#### 3. 运行测试

```bash
# Go 内核桥接测试
cd core && go test -v -tags "with_gvisor,cmfa" ./...

# Flutter 静态分析与单元测试
flutter analyze
flutter test
```

### 项目结构

```text
Pomelo/
├── core/                         # Go mihomo 内核封装层 (v1.19.34)
│   ├── bridge.go                 # 核心生命周期、配置校验与版本接口
│   ├── protect.go                # Android VpnService socket protect 回调
│   ├── memory.go                 # iOS NetworkExtension 内存限制控制
│   └── scripts/                  # Android / iOS 内核编译脚本
├── lib/                          # Flutter 跨平台界面与核心逻辑
│   ├── core/                     # Mihomo API 客户端、配置生成、链接转换与更新服务
│   ├── l10n/                     # 多语言本地化资源（简体中文 / English）
│   ├── pages/                    # 连接、节点、订阅、设置与扫码页面
│   ├── state/                    # Riverpod 状态管理
│   ├── theme/                    # 主题配色与样式定义
│   └── widgets/                  # 通用 UI 组件
├── android/                      # Android VpnService、快捷磁贴、小组件与原生通道
├── ios/                          # iOS NetworkExtension (PacketTunnelProvider) 实现
├── assets/geo/                   # 内置离线 GeoIP / GeoSite 规则数据库
├── docs/                         # GitHub Pages 静态页面与项目截图
├── PRIVACY.md                    # 隐私政策（中英双语）
└── LICENSE                       # GNU General Public License v3.0
```

### 隐私与免责声明

- **纯本地工具**：Pomelo 为开源客户端软件，不内置任何代理节点或服务器，不提供任何网络代理服务。
- **零数据收集**：应用所有配置、订阅与流量均在本地设备处理，不收集、存储或上传任何用户身份信息、流量日志或使用遥测。详情请参阅 [PRIVACY.md](./PRIVACY.md) 或在线访问 [Privacy Policy](https://pomelo.pomelodo.com/privacy.html)。
- **合规使用**：请严格遵守您所在国家及地区的法律法规，合法使用本软件。

### 致谢与开源许可

- 内核基于 [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo) 构建。
- 界面基于 [Flutter](https://flutter.dev/) 构建。
- 本项目依据 **GNU General Public License v3.0 (GPL-3.0)** 协议开源，完整条款请参阅 [LICENSE](./LICENSE)。

---

## English

### Overview

**Pomelo** is an open-source, cross-platform proxy client powered by **[mihomo (Clash.Meta)](https://github.com/MetaCubeX/mihomo)** — built with **Flutter** (Android, iOS, Windows) and **native SwiftUI with macOS Liquid Glass** (macOS). It provides broad protocol compatibility, intuitive subscription management, and reliable system-level traffic routing.

### Features

- **Extensive Protocol Support**: Compatible with `VLESS` (XTLS-Vision / Reality), `VMess`, `Trojan`, `Shadowsocks`, `Hysteria2`, `TUIC`, `WireGuard`, and transports including WebSocket, gRPC, and XHTTP/SplitHTTP.
- **Profile & Subscription Management**:
  - Import configurations via Clash/Mihomo YAML URLs, local YAML files, QR code scanning, or share links (single or batch).
  - Displays subscription traffic quota and expiration details with configurable auto-refresh intervals.
  - Supports `clash://` and `mihomo://` deep links.
- **Node Browser & Latency Testing**: Browse proxy servers organized by profile, search in real time, run one-tap connectivity tests, and switch outbound nodes effortlessly.
- **System Tunnel & Routing Control**:
  - Built-in user-space gVisor TUN virtual interface with **Rule**, **Global**, and **Direct** modes.
  - Configurable LAN & regional bypass rules, Android Per-App Proxy (allowlist / blocklist), DNS `fake-ip` / `redir-host` modes, traffic sniffing, and IPv6 toggle.
- **Telemetry & Platform Integrations**:
  - Live throughput sparklines, active connection inspector, and core log viewer.
  - Light & dark themes with full English and Simplified Chinese localization.
  - Android home-screen widget, Quick Settings tile, and launcher shortcuts.
  - Windows desktop client with System Proxy (no Admin needed), optional Wintun TUN mode, system tray quick controls, launch at startup, single-instance handoff, `clash://`/`mihomo://` URL protocol support, guided installer wizard, and verified in-app OTA updates.
  - Native macOS desktop client written in **Swift 6 + SwiftUI** with complete **macOS 26+ Liquid Glass** support (adaptive refraction, morphing capsules, scroll edge glass), MenuBarExtra quick controls, `networksetup` system proxy integration, `clash://`/`mihomo://` deep links, Launch at Login, and SHA-256 verified DMG updates.

### Download

Pre-built signed APKs, Windows x64 setup installers, and SHA-256 checksums are available on [GitHub Releases](https://github.com/ivan0525/Pomelo/releases):

- `Pomelo-v*-arm64-v8a.apk` — Recommended for most modern Android devices (ARM64).
- `Pomelo-v*-x86_64.apk` — For x86_64 emulators and tablets.
- `Pomelo-v*-windows-x64-setup.exe` — Guided Windows 10/11 (x64) desktop installer with Start Menu/Desktop shortcuts and standard uninstaller.
- `Pomelo-v*-macos-arm64.dmg` — Native SwiftUI + Liquid Glass macOS disk image installer for Apple Silicon (M-series).
- `Pomelo-v*-macos-x64.dmg` — Native SwiftUI + Liquid Glass macOS disk image installer for Intel Macs.

### Build from Source

#### Prerequisites

- Flutter SDK (Dart >= 3.x)
- Go & `gomobile`
- Android SDK / NDK (for Android) or Xcode (for iOS)
- Visual Studio 2022 with "Desktop development with C++" (for Windows)

#### Steps

```bash
# 1. Build the native mihomo core library
./core/scripts/build_android.sh   # Android AAR
./core/scripts/build_ios.sh       # iOS XCFramework
./core/scripts/build_macos.sh     # macOS sidecar binary (supports --arch universal)
powershell -ExecutionPolicy Bypass -File ./core/scripts/build_windows.ps1 -DownloadWintun  # Windows core + Wintun

# 2. Build release packages
flutter build apk --release \
  --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo

# Or build Android App Bundle for Google Play
flutter build appbundle --release --dart-define=DIST_CHANNEL=play

# Or build Windows Desktop release bundle
flutter build windows --release \
  --dart-define=DIST_CHANNEL=direct \
  --dart-define=GITHUB_REPO=ivan0525/Pomelo

# Package Windows Setup Installer (requires Inno Setup 6, outputs to dist/)
powershell -ExecutionPolicy Bypass -File ./windows/installer/build_installer.ps1

# Build & package native macOS .app & universal .dmg (outputs to dist/)
./macos/scripts/build_app.sh --arch universal --dmg

# 3. Run checks and tests
cd core && go test -v -tags "with_gvisor,cmfa" ./...
flutter analyze
flutter test
```

> **Signing**: Configure your release keystore in `android/key.properties` (`storePassword`, `keyPassword`, `keyAlias`, `storeFile`) before building release artifacts. Keystore files and `key.properties` are excluded via `.gitignore`.

### Privacy & Disclaimer

- **Client-Only Software**: Pomelo does not include any built-in proxy servers, subscriptions, or VPN services.
- **Zero Telemetry**: All profiles, routing, and traffic are processed locally on-device with zero data collection. See [PRIVACY.md](./PRIVACY.md) or the hosted [Privacy Policy](https://pomelo.pomelodo.com/privacy.html) for details.
- Users are solely responsible for complying with applicable local laws and regulations.

### Acknowledgements & License

- Powered by [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo) and [Flutter](https://flutter.dev/).
- Released under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](./LICENSE).

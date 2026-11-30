# Privacy Policy / 隐私政策

**Effective Date / 生效日期**: 2026-11-28  
**App Name / 应用名称**: Pomelo  
**Repository / 开源仓库**: https://github.com/ivan0525/Pomelo

---

## 简体中文

Pomelo（下称“本应用”）是一款基于 Mihomo 内核的开源客户端网络配置与代理工具。我们非常重视您的隐私与数据安全，特此向您说明本应用对数据及系统权限的处理方式：

### 1. 我们不收集任何个人数据
- 本应用**不收集、不存储、不上传、不向任何第三方出售或共享**您的浏览历史、DNS 查询记录、网络流量内容、订阅链接、节点密码或任何可识别个人身份的信息。
- 您导入的订阅配置、节点信息与运行设置均**仅保存在您设备的本地应用沙盒存储中**，卸载应用或删除订阅即会彻底清除。
- 本应用不包含任何广告 SDK 或第三方行为埋点分析 SDK。

### 2. 系统权限及服务使用说明
为实现核心代理与配置导入功能，本应用会在必要时请求以下系统权限或能力，且所有处理均在本地完成：

- **`android.net.VpnService`（VPN 服务）**：本应用的核心功能权限，用于在设备本地建立虚拟网卡（TUN）加密通道并将您的网络请求路由至您自行配置的目标节点。流量仅在您的设备与您配置的服务器之间传输，本应用本身不运营或托管任何代理节点。
- **`FOREGROUND_SERVICE_SPECIAL_USE`（特殊用途前台服务）**：用于在代理连接开启期间保持 VPN 隧道稳定运行，并在系统通知栏持续向用户展示当前连接状态及快捷断开控制。
- **应用可见性查询（`<queries>` 桌面启动器应用列表）**：仅用于「设置 → 分应用代理（Split Tunneling）」功能，在设备本地读取带桌面图标的可启动应用列表以便您选择哪些应用需要走代理或绕过代理。应用列表**绝不会**被记录或发送到任何外部网络。
- **`CAMERA`（相机权限）**：为可选权限，仅在您主动点击「扫码导入」或长按桌面图标选择「扫描二维码」时，用于在本地识别订阅配置或节点链接二维码，不会拍摄保存照片或上传图像数据。
- **`INTERNET`（网络访问）与版本检查**：用于转发代理连接、拉取您主动输入的订阅 URL，以及执行版本检查（Google Play 发行版调用设备上的 Google Play 服务接口；GitHub 直装版仅向 `api.github.com` 查询公开的最新版本号，不携带任何设备唯一识别码或个人隐私信息）。

### 3. 联系我们
如对本隐私政策有任何疑问或建议，请通过 GitHub Issues 与我们联系：  
https://github.com/ivan0525/Pomelo/issues

---

## English

Pomelo ("the App") is an open-source client-side network proxy configuration tool powered by the Mihomo core. Your privacy is fundamental to our design.

### 1. Zero Personal Data Collection
- Pomelo **does not collect, log, store remotely, share, or sell** your browsing history, DNS queries, traffic payload, subscription URLs, server credentials, or any personally identifiable information.
- All imported profiles, nodes, and preferences remain **strictly inside your device's local storage**.
- The App contains **no advertisements** and **no third-party analytics or tracking SDKs**.

### 2. Device Permissions & Services
All requested Android permissions are used strictly on-device for user-initiated core functionality:

- **`android.net.VpnService`**: Required core capability to create a local TUN virtual network interface and route traffic according to user-supplied proxy configurations. Pomelo does not provide or operate proxy servers.
- **`FOREGROUND_SERVICE_SPECIAL_USE`**: Keeps the user-initiated VPN tunnel alive and displays a persistent status notification while connected.
- **App Visibility Query (`<queries>` Launcher Apps)**: Used exclusively on-device for the **Per-App Proxy (Split Tunneling)** feature to list launchable apps with home-screen icons so you can choose which apps use or bypass the VPN tunnel. Installed app lists are never transmitted off your device.
- **`CAMERA`**: Optional permission triggered only when you tap **Scan QR** to decode a profile or node share link locally. No photos or video frames are stored or uploaded.
- **`INTERNET` & Update Checks**: Used to route user-configured traffic, fetch subscription URLs entered by you, and check for app updates (`play` builds use Google Play In-App Updates; `direct` GitHub builds query public release metadata from `api.github.com/repos/ivan0525/Pomelo/releases/latest` without sending device identifiers).

### 3. Contact
If you have any questions about this Privacy Policy, please open an issue at:  
https://github.com/ivan0525/Pomelo/issues

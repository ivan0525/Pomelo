# Changelog

All notable changes to **Pomelo** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

---

## [1.1.11] - 2026-12-23

### Changed
- **Android Floating-Card UI & Layout Redesign**: Replaced the mobile Liquid Glass aesthetic with a minimalist floating-card palette (`#F8F9FC` light / `#0F1115` dark canvas, `#FFFFFF` / `#181B22` elevated cards, `#5B38F5` / `#7D61FF` violet accents, and `#12B886` / `#20C997` emerald active indicators) and rebuilt mobile controls in `pomelo_widgets.dart` (`PomeloCard`, `PomeloSheet`, `PomeloDialog`, `PomeloSegmentedControl`, localized `PomeloSwitch`, `PomeloPrimaryButton`, `PomeloPillButton`, `PomeloLeadingIcon`, and `PomeloInfoRow`). Kept Windows desktop and macOS native UI unchanged.
- **Dashboard One-Screen Fit**: Refactored `DashboardPage` so the header, node selector pill, AdBlock pill, hero power button, dual compact speed sparklines, mode selector, and contextual primary button fit cleanly in one viewport without vertical scrolling on phone screens (`384x823 dp`).
- **Proxies Model-Picker Layout**: Redesigned `ProxiesPage` with a reachable/total count header, persistent pill search bar (matches name, protocol, and region code), scrollable filter chip rail (profile switchers, lowest ping, hide timeout), current route spotlight card with 4-bar signal meter, and hairline-grouped cards per profile with region monogram badges. Aligned `_delayColor` amber threshold with `LatencyPill` (`> 120 ms`).
- **Profiles & Settings Redesign**: Rebuilt `ProfilesPage` around an active profile hero card (quota bar, `Nodes`/`Expires`/`Updated` rows, and `Update`/`Edit`/`YAML` pill actions), compact secondary profile cards, and a pinned `Import Profile` button. Split `SettingsPage` into `Basic` and `Advanced` segmented tabs with icon-leading rows, summary cards, and exported `showConnectionsAndLogsSheet`.
- **Android App Icon & Splash Palette**: Replaced the warm cream Android launcher icons (adaptive vector and all 5 legacy mipmap densities), splash logo, launch backgrounds, and home widget button color with a violet gradient (`#6F52FF` to `#4B2BE0`), white pomelo mark, and `#1CD49E` emerald leaf.

### Removed
- **Mobile Liquid Glass Shader & Dead Code**: Deleted `lib/widgets/liquid_glass.dart` and `shaders/liquid_glass.frag`, removed the `shaders:` block from `pubspec.yaml`, dropped `LiquidGlassShader.ensureLoaded()` from `lib/main.dart`, and removed `BackdropFilter` overlays from `qr_scanner_page.dart`.

---

## [1.1.10] - 2026-12-23

### Changed
- **Android Bordered Zinc Surface System**: Updated mobile `PomeloColors` (`light` and `dark`), `PomeloTheme` (`CardThemeData`, `InputDecorationTheme`, button themes, and `BottomSheetThemeData`), navigation dock, proxy cards, and settings card groups to a flat zinc palette with 1px borders, restrained radii (`10–14dp`), `#2563EB` primary accent, and non-shader flat cards on non-Windows platforms. Kept Windows `DesktopPalette` and `LiquidGlassLens` shader path unchanged.

### Fixed
- **Android VPN Underlying Network Handover**: Replaced `ConnectivityManager.registerDefaultNetworkCallback` in `PomeloVpnService` with an explicit `NetworkRequest` requiring `NET_CAPABILITY_INTERNET` and `NET_CAPABILITY_NOT_VPN` (`registerBestMatchingNetworkCallback` on API 31+, scored fallback on API 24–30). Prevented the callback from binding to Pomelo's own VPN interface, retained `lastConnectedNetworkHandle` across `onLost` and `onAvailable`, serialized updates under `executor` / `networkStateLock` with `monitorGeneration` guarding, deduplicated `onLost`, and immediately reset underlying networks and stale connections on handover. Fixed domestic apps such as Douyin and Galaxy Store showing network errors after Wi-Fi/cellular switches or idle reconnections.
- **Samsung China Store Direct Routing**: Inserted `AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT` between `GEOSITE,cn,DIRECT` and `GEOSITE,geolocation-!cn,<Select>` in `ConfigGenerator` so China-IP Samsung domains (`cn-ms.galaxyappstore.com`, `cn-ureca.galaxyappstore.com`, `img.galaxyappstore.com`) route directly instead of through overseas proxy nodes, while non-Samsung domains short-circuit without extra DNS lookups.
- **Android System DNS Port Normalization**: Added `parseSystemDNSServers` in `core/network_dns.go` and updated `core/android_cmfa.go` to normalize bare IPv4/IPv6 addresses to `ip:53` / `[ipv6]:53`, deduplicate entries, and drop invalid addresses so subscriptions referencing `system` DNS resolve cleanly.

---

## [1.1.9] - 2026-12-20

### Added
- **Android In-App GitHub OTA Updates**: Added `REQUEST_INSTALL_PACKAGES` permission, `FileProvider` (`cacheDir/pomelo-updates/`), native `canRequestPackageInstalls` / `installApk` bridge methods in `MainActivity.kt` & `VpnBridge`, `downloadAndroidApk` with SHA-256 verification against `SHA256SUMS.txt` / asset digest, and a Liquid Glass `AndroidOtaUpdateDialog` with progress bar, cancellation, install-permission guidance (auto-resuming on app return), reinstall action, and browser fallback.

### Changed
- **Hide Update Release Notes Inside App**: Removed changelog/release-notes text display from `AndroidOtaUpdateDialog` and `showGithubUpdateDialog` (`PomeloShell`, `SettingsPage`, and `DesktopShell`), keeping update prompts concise with version, package size, and action buttons.

### Fixed
- **Liquid Glass Brightness & Translucency on Android**: Replaced `Container(boxShadow: ...)` in `LiquidGlassLens` with `_OuterGlassShadowPainter` (`PathFillType.evenOdd` interior cutout) so `BackdropFilter` no longer samples its own dark drop shadow. Tightened `topCool` darkening, added a soft upper crystalline sheen, softened 3-layer inner shading and `fresnel` (`0.35 → 0.06`), reduced bottom dock bevel width (`22 → 14`), and lifted light-mode tint/rim clarity across the dock, hero button, sheets, dialogs, and toast pills.
- **Dark-Mode Toggle & Hero Button Jitter**: Cached `FragmentShader` filters by uniform signature and deferred old shader disposal via post-frame retirement (`_retireShader`); preserved `AnimatedContainer` element state across `LiquidGlassLens.enabled` transitions; isolated hero pulse ring and spinner in `RepaintBoundary` and replaced `Curves.easeOutBack` on `BoxDecoration` with `Curves.easeOutCubic`; tightened spring damping and clamped press overshoot (`>= 0`) on `PomeloSwitch` and `PomeloLiquidModeControl`, reduced dark-mode shadow spikes, and added subtle dark-mode lens translucency.

---

## [1.1.8] - 2026-12-19

### Added
- **Optical Liquid Glass Shader & Controls**: Added `shaders/liquid_glass.frag` and `lib/widgets/liquid_glass.dart` (ported from `bilalgursen/liquid-glass` under MIT for Flutter 3.44 / Impeller `ui.ImageFilter.shader`) with 7-tap bezel refraction, spectral RGB dispersion, 3-layer inner thickness shading, studio rim light with Fresnel, warm bottom caustic, diagonal `1.22dp` Glisse bezel shine, and damped harmonic spring physics (`GlassSpring`). Falls back gracefully to frosted blur on non-Impeller backends.
- **Interactive Liquid Glass Switch & Mode Control**: Rebuilt `PomeloSwitch` with proportional pill geometry, velocity-based flick detection, and `1.55×` clear optical lens morphing on press/drag; replaced the mobile dashboard mode bar with draggable spring-driven `PomeloLiquidModeControl`.

### Changed
- **iOS System Palette & Translucent Mobile UI**: Redesigned mobile `System Light` (`#F2F2F7`, `#007AFF`, `#34C759`, `#FF9500`, `#FF3B30`) and `System Dark` (`#000000`, `#1C1C1E`, `#0A84FF`, `#30D158`, `#FF9F0A`, `#FF453A`) themes in `PomeloColors` (keeping Windows `DesktopPalette` unchanged), separating primary blue accent from semantic orange warnings.
- **Edge-to-Edge Shell, Dock, Hero Button & Sheets**: Enabled Android edge-to-edge transparent system bars with adaptive icons, wrapped the mobile shell in `PomeloAmbientCanvas`, converted the bottom dock, hero power button (disconnected/connecting state), toast pill, dialogs, and modal bottom sheets to refractive Liquid Glass surfaces, and added specular borders with hairline separators across cards, proxy groups, profiles, settings, and the QR scanner.
- **Android Splash & Home Widget Colors**: Updated splash screen backgrounds, `launch_background.xml`, and home widget drawables/layout to match the `#F2F2F7` / `#000000` / `#007AFF` palette.
- **Theme Labels**: Renamed mobile theme options in `AppStrings` to `液态浅色 / System Light` and `深色玻璃 / System Dark`.

---

## [1.1.7] - 2026-12-15

### Changed
- **macOS Liquid Glass Mode Control**: Redesigned `PomeloLiquidModeControl` layering so a clean `.regular.interactive()` glass pill sits behind razor-sharp labels at rest (without cloudy white tint or a static manual border flattening the native rim), and transitions on press, drag, or click-flight into an enlarged, crystal-clear `.clear.interactive()` Liquid Glass lens floating in front of the labels, subtle segment dividers, and recessed track edges for genuine native GPU refraction—paired with `1.06×` lens-centered radial magnification, velocity-based elastic stretch, and edge rubber-banding.

### Fixed
- **macOS Sidebar Icons in Mission Control**: Replaced `Label`'s `icon:` slot inside `List(.sidebar)` with an explicit `HStack` and a resolved non-vibrant accent `Color` (with `controlActiveState` emphasis handling), and stopped overriding `drawsBackground` on AppKit-backed `NSTableView`/`NSOutlineView` scroll views so unselected sidebar icons no longer disappear in Mission Control or flicker on reactivation.
- **Per-Platform Release Update Isolation**: Updated `MacUpdateService` (macOS) and `AppUpdateService` (Windows & Android) to query `releases?per_page=30`, skip drafts, prereleases, other-platform releases, and incompatible CPU architectures (picking the highest matching SemVer), and point fallback URLs and website changelog links to each platform's own release tag instead of `/releases/latest`.

---

## [1.1.6] - 2026-12-15

> **macOS-only release**: Windows and Android remain on `v1.1.5`.

### Changed
- **Separate macOS Apple Silicon & Intel Packages**: Split the macOS release workflow from a single universal DMG into separate `Pomelo-v*-macos-arm64.dmg` (Apple Silicon) and `Pomelo-v*-macos-x64.dmg` (Intel) installers with a merged `SHA256SUMS-macos.txt` manifest and automatic release-note extraction from `CHANGELOG.md`, reducing download size for each architecture. Existing macOS clients automatically pick the matching architecture during in-app OTA updates.
- **Website & Release Guards for Per-Platform Releases**: Updated `docs/index.html`, `docs/site.js`, and `README.md` to expose separate Apple Silicon and Intel DMG downloads and resolve the latest release per platform so Windows and Android links stay on `v1.1.5`. Guarded `main`-branch workflow uploads so a push does not attach Windows/macOS installers to another platform's release.

---

## [1.1.5] - 2026-12-15

### Fixed
- **macOS OTA Update Stall on Exit & Elevated Helper Launch**: Fixed in-app updates hanging on *"Closing proxy and applying update..."* by explicitly ending attached AppKit modal sheets before calling `NSApp.terminate(_:)` (with a `Darwin.exit(0)` fallback after synchronous core shutdown so AppKit cannot abort termination), and replacing `/usr/bin/nohup` (which aborts with `can't detach from console: No such process` inside `com.apple.security.authtrampoline`) with a `trap '' HUP` double-fork launch plus a `helper.pid` startup handshake that surfaces `update.log` errors on failure and preserves relaunch stderr.

---

## [1.1.4] - 2026-12-15

### Changed
- **macOS Release Notes Markdown Preview**: Added a zero-dependency `ReleaseNotesMarkdownParser` and native SwiftUI `ReleaseNotesMarkdownView` in `MacOtaUpdateSheet` to render headings, nested bullet/ordered lists, paragraphs, blockquotes, fenced code blocks, dividers (trimming leading/trailing `CHANGELOG.md` separators), and inline formatting (bold, italic, monospaced inline code, strikethrough, and `http`/`https` links) instead of raw Markdown source. Slightly expanded the release notes scroll area and sheet width for readability.

---

## [1.1.3] - 2026-12-15

### Added
- **macOS One-Click In-App OTA Self-Updater**: Added `MacUpdateInstaller` to silently mount/extract verified `.dmg` and `.zip` updates into an isolated `0700` staging directory, validate bundle identifier, version, executable path, `LSMinimumSystemVersion`, and `codesign --verify --deep --strict`, gracefully stop `pomelo-core` and clear loopback system proxy, atomically swap `Pomelo.app` via a detached helper script (with automatic rollback on failure, on-demand admin elevation fallback, and optional SetUID TUN helper sync in a single prompt when `pomelo-core` changes), relaunch automatically, and report post-restart update status toasts.

### Changed
- **macOS Update Download & Sheet Flow**: Switched `MacUpdateService` downloads from byte-by-byte async iteration to `URLSessionDownloadTask` with throttled progress reporting, task cancellation, an explicit `onVerifying` callback, a 600-second resource timeout, and asset filename traversal rejection. Updated `MacOtaUpdateSheet` to offer one-click **Update & Restart** (reusing verified local packages on retry and falling back cleanly to manual DMG install for read-only volumes, App Translocation, or unpackaged builds).

### Fixed
- **Windows Desktop Shell Polish**: Stabilized sidebar hover state, updated the desktop shell to use the official Pomelo app icon, and refined the liquid glass mode control.

---

## [1.1.2] - 2026-12-14

### Changed
- **Windows Immersive Title Bar**: Extended the Win32 client area into the title bar (`WM_NCCALCSIZE`, `DwmExtendFrameIntoClientArea`, `DWMWA_WINDOW_CORNER_PREFERENCE`, and `WM_NCHITTEST` top-edge pass-through) with native Windows 11 rounded corners, drag/double-click maximize, synced DWM dark mode, and custom caption buttons.
- **Windows Desktop Control System**: Replaced raw Material `DropdownButton`, `PopupMenuButton`, `AlertDialog`, and the Logs `Checkbox` with frosted-glass `DesktopSelect`, `DesktopMenuButton`, `DesktopTogglePill` (for Auto-scroll), sliding-thumb `DesktopSegmentedControl`, `DesktopDialog`, and bottom-aligned desktop glass toasts.
- **Crisp Windows Typography**: Configured `flutter_localizations`, explicit `MaterialApp.locale` binding, Windows `Microsoft YaHei UI` / `Segoe UI` and `Cascadia Mono` font stacks, integer font sizes, and stronger light-mode text contrast.

### Fixed
- **Chinese Localization Completeness**: Eliminated English tooltips (`Show menu`), mixed `规则 Rule` status badges, `ALL` log level labels, duplicate `跟随系统 ▾` arrows in Settings, and mobile yellow styling in the Windows OTA update dialog.

---

## [1.1.1] - 2026-12-14

### Changed
- **Windows Desktop UI Aligned with macOS Design**: Redesigned the Windows desktop shell and pages to match the macOS native client, introducing a 3-section 7-destination sidebar (`Connect`, `Proxies`, `Profiles`, `Monitor`: `Connections` / `Logs` / `Rules`, `System`: `Settings`) with a Cool Studio Light / Deep Obsidian Dark ambient canvas, glass-styled controls, and bottom live status capsule.
- **Dedicated Windows Desktop Views**: Replaced shared mobile pages on Windows with desktop-native views including a hero glass connection orb and dual live Download/Upload sparklines on Connect, multi-column responsive node grids with latency sorting on Proxies, centered import/YAML/edit dialogs on Profiles, live searchable Connections / Logs / Rules inspectors with automatic WebSocket lifecycle management, and 5-section inline Settings.

---

## [1.1.0] - 2026-12-14

### Changed
- **App Icon Vertical Centering Across All Platforms**: Recentered the combined pomelo body and leaf inside iOS `AppIcon`, Android adaptive foreground and splash drawables (keeping the leaf inside the 66dp safe circle), Android legacy mipmaps, Play Store artwork, and macOS `AppIcon.icns` / `VolumeIcon.icns` via a deterministic generator (`scripts/generate_icons.py`).
- **Rounded Windows App Icon**: Replaced the square opaque `windows/runner/resources/app_icon.ico` with a 32-bit RGBA continuous-curvature squircle ICO across 7 sizes (`16` to `256` px).

### Performance
- **macOS In-Place Profile Hot Reload & Faster System Proxy Setup**: Switched connected macOS profile changes (select, delete, import, update, edit, and bypass changes) from full `pomelo-core` restart to in-place `reload` over stdin, keeping `runtime.yaml` inside the active core home directory (including `core-tun`), caching parsed profile previews by file fingerprint, parallelizing `networksetup` read snapshots, and removing redundant `-set*proxystate on` calls.

### Fixed
- **macOS Active Profile Deletion & Node List Sync**: Immediately switch active profile, clear stale deleted-profile nodes (including when deleting the last profile or while connecting), guard against concurrent switch races, and verify controller secret changes on reconnect.
- **macOS Menu Bar Window Activation**: Clicking **Open Pomelo** from the menu bar popover now dismisses the popover automatically, switches back to `.regular` activation policy, restores minimized or hidden windows, and activates the main window to the front.

---

## [1.0.9] - 2026-12-09

### Added
- **Cross-Platform AdBlock (`mihomo` `.mrs` Rule-Provider)**: Added toggleable ad blocking across macOS, Android, iOS, and Windows with Balanced (`AWAvenue Ads Rule`, ~8.4 KB / 980 rules) and Strict (`AdRules Full`, ~2.15 MB / 223k rules) presets, mirror-fallback `.mrs` downloads with Zstandard header verification, zero-disconnect `PUT /configs?force=true` hot reload, inline `AND/NOT` domain allowlisting that preserves existing routing rules, session blocked counters, and one-click domain allowlisting from Connections.
- **Native macOS Client & DMG Installer Wizard**: Added native SwiftUI macOS client (`macos/`) with Liquid Glass styling, menu bar background mode (hiding Dock icon on window close), privileged helper TUN mode with RFC1918 LAN DNS discovery, Shadowrocket `vless://` / `vmess://` share-link parsing, flat groupless node UI, and custom ULMO DMG installer packaging.
- **Windows Desktop Client & Guided Installer**: Added Windows desktop client support with system proxy, optional Wintun TUN, system tray, Inno Setup guided installer, and in-app OTA updater.

### Performance
- **Android APK Size Reduction (~67%)**: Compressed native `.so` libraries for direct-channel APKs while preserving uncompressed 16 KB aligned Play AAB packaging, trimmed unused `tailscale` / `zerotier` / `easytier` Go tags in `libgojni.so`, enabled `--obfuscate --split-debug-info`, filtered unused locale resources, and removed unused `cupertino_icons` (`arm64-v8a` APK `102 MiB` -> `33.2 MiB`).
- **macOS Settings Switch Latency & Bundle Size**: Cached SHA-256 helper checks with `open`/`fstat` off the main actor, trimmed macOS Go core tags, and applied `-Osize` / `dead_strip` / `ULMO` DMG compression (`arm64` DMG `32 MiB` -> `16.4 MiB`).

---

## [1.0.8] - 2026-12-05

### Fixed
- **List tap ripple**: Ink ripples on `PomeloCard`, node cards and settings groups were painted under opaque backgrounds and not clipped to the rounded corners; they are now rendered above the background and clipped to the card radius.

---

## [1.0.7] - 2026-12-03

### Added
- **Automated 16 KB Alignment CI Gate**: Added `llvm-readelf` ELF segment alignment checks in `core/scripts/build_android.sh` and `zipalign -c -P 16` + `readelf` verification in `android-release.yml` to block any misaligned APK before release.

### Fixed
- **16 KB Page-Size ELF Alignment (`libgojni.so`)**: Enforced Android NDK `28.2.13676358` and `-Wl,-z,max-page-size=16384` linker flags in `core/scripts/build_android.sh` and `android-release.yml` so 64-bit `mihomo-core.aar` (`arm64-v8a` / `x86_64`) native libraries are natively 16 KB page-size aligned for Android 15/16 devices and Google Play compliance.

---

## [1.0.6] - 2026-12-03

### Added
- **Network Handover Monitoring & Dynamic DNS Sync**: Registered Android `ConnectivityManager.NetworkCallback` inside `PomeloVpnService` to dynamically bind `setUnderlyingNetworks(...)` and invoke Go `NotifyNetworkChanged` (`core/android_cmfa.go`, `core/network_other.go`), synchronizing live network DNS servers, flushing interface/DNS caches, and closing stale connections across Wi-Fi / cellular switches. Added `ACCESS_NETWORK_STATE` permission in `AndroidManifest.xml`.
- **Android 13+ Runtime Notification Permission Flow**: Added `requestNotificationPermission()` across `MainActivity`, `VpnBridge`, and `PomeloStorage` to prompt once for `POST_NOTIFICATIONS` on first connect without blocking VPN startup, ensuring persistent foreground service notifications and the one-tap **Disconnect** action remain visible.
- **Automatic WebSocket Reconnection & Resume Sync**: Added exponential-backoff reconnection (`1s`–`5s`) for `/traffic`, `/connections`, and `/logs` streams in `MihomoApiClient`, paired with `PomeloController.syncOnAppResume()` on app resume.
- **Direct Background One-Tap Toggle (Tile & Widget)**: Enabled `PomeloTileService` and `PomeloAppWidgetProvider` to start the VPN directly in the background (`ACTION_START_LAST`) when VPN permission and saved runtime configuration exist, falling back to `MainActivity` with `ACTION_SHORTCUT_TOGGLE_VPN` otherwise.
- **Brand Notification Icon & Native Localization**: Added monochrome vector drawable `ic_stat_pomelo.xml` for VPN foreground notifications and the Quick Settings Tile, and localized all Android Quick Settings Tile and Home-Screen Widget strings into English (`values/strings.xml`) and Simplified Chinese (`values-zh/strings.xml`).
- **Proxies Page Enhancements & Protocol Expansion**: Added latency sorting, hide timed-out nodes filtering (preserving the active node), and per-profile connectivity testing (`testProfileConnectivity`) in `ProxiesPage`, plus `tuic://` and `wireguard://` / `wg://` share-link parsing in `ShareLinkConverter`.
- **Automated Test Coverage**: Added Go unit test `TestNotifyNetworkChanged` and Dart unit tests covering WebSocket auto-reconnect, `tuic://` / `wireguard://` / `wg://` conversion, and background-isolate YAML parsing/generation.
- **GitHub Actions CI & Automated Release**: Added `ci.yml` (`go test`, `flutter analyze`, `flutter test`) and `android-release.yml` (automated `mihomo-core.aar` build/cache, signed split APKs, Google Play AAB, and GitHub Release publishing).

### Performance
- **Telemetry State Isolation**: Split high-frequency telemetry (`pomeloTelemetryProvider`, `pomeloConnectionsProvider`, `pomeloLogsProvider`) out of `PomeloRuntimeState` so per-second timer and speed updates only rebuild targeted widgets inside `DashboardPage` instead of triggering full-page rebuilds across tabs.
- **On-Demand Inspector Streams & Power Gating**: Restricted `/connections` and `/logs` WebSocket streaming strictly to when the Connections & Logs sheet is open (`beginInspectingTelemetry()` / `endInspectingTelemetry()`), paused polling/WebSockets when backgrounded (`setForegroundActive`), and halted the hero pulse animation when off the Connect tab or in the background.
- **Background Isolate YAML Processing & File-Stat Cache**: Offloaded large (>16 KB) YAML preview parsing and runtime configuration generation to `Isolate.run` (`parseProxiesPreviewAsync`, `generateRuntimeYamlAsync`) and introduced file-stat caching (`_readParsedPreviewFromFile`) to eliminate redundant disk reads and parsing.

### Fixed
- **Startup Timeout Cleanup**: Ensured native `stopVpn()` is invoked when core startup reaches the 60-second timeout so background services do not remain dangling.
- **Active Profile Deletion Guard**: Automatically reloads the next available profile or disconnects cleanly if the user deletes the currently active profile while the VPN is connected or connecting.
- **Native Callback Re-entrancy Protection**: Completed prior pending Android activity/permission result callbacks safely before starting new `prepareVpn`, `pickLocalYamlFile`, or `startFlexibleUpdate` requests in `MainActivity`.

---

## [1.0.5] - 2026-11-30

### Changed
- **Google Play `QUERY_ALL_PACKAGES` Compliance**: Removed `QUERY_ALL_PACKAGES` from `AndroidManifest.xml`, declared standard `<queries>` (`ACTION_MAIN` + `CATEGORY_LAUNCHER`), updated `MainActivity.getInstalledApps` to use `queryIntentActivities`, and updated `PRIVACY.md` and `docs/privacy.html`.
- Added Google Play `FOREGROUND_SERVICE_SPECIAL_USE` compliance demo recording (`docs/store/play-fgs-demo.mp4`).

### Fixed
- **Runtime YAML Rule Slash Escaping**: Fixed `package:yaml_edit` JSON-escaping `/` as `\/` inside generated `rules` entries (which caused `mihomo` `hub.Parse` failures) by emitting single-quoted block YAML scalars, with regression assertions in `config_generator_test.dart`.

---

## [1.0.4] - 2026-11-30

### Changed
- **Streamlined Settings & Integrated About Sheet**: Removed redundant section headers and row subtitles in `SettingsPage`, and consolidated version info, live `mihomo` core version, Check for Updates, and Open-Source Licenses into an About sheet.
- **Brand Icon Consistency**: Replaced default template launcher icons across Android `mipmap-*` and iOS `AppIcon` assets with Pomelo icons.

### Fixed
- **Search Keyboard Layout Inset**: Fixed soft keyboard overlap pushing up the floating bottom navigation bar in `ProxiesPage`, and added swipe-to-dismiss keyboard behavior.

---

## [1.0.2] - 2026-11-28

### Performance
- **DNS & Routing Latency Optimization**: Eliminated direct blocked-DoH `fallback` timeouts in `fake-ip` mode, configured `respect-rules: true` with `proxy-server-nameserver`, added `GEOSITE,cn,DIRECT` and `GEOSITE,geolocation-!cn` fast-paths, enabled `tcp-concurrent` and `find-process-mode: off`, and set Android `geodata-loader` to `standard`.

### Fixed
- **IPv6 TUN Alignment**: Aligned Android `PomeloVpnService` IPv6 address, DNS, and routes strictly with the `ipv6Enabled` setting.

---

## [1.0.1] - 2026-11-28

### Fixed
- **Offline First-Launch Geo Assets**: Bundled `geoip.metadb` and `geosite.dat` into application assets and copied them atomically into mihomo's home directory before startup, eliminating first-launch Geo database download failures.

---

## [1.0.0] - 2026-11-27

### Added
- Initial open-source release of **Pomelo** (GPL-3.0) built with Flutter and `mihomo` (Clash.Meta) `v1.19.34`, featuring TUN routing, multi-protocol support (`VLESS`, `VMess`, `Trojan`, `Shadowsocks`, `Hysteria2`, `TUIC`, `WireGuard`), Clash YAML & share-link subscription management, Per-App Proxy, real-time throughput/connections/logs telemetry, and Android Quick Settings Tile, Widget, and Launcher Shortcuts.

[Unreleased]: https://github.com/ivan0525/Pomelo/compare/v1.0.7...HEAD
[1.0.7]: https://github.com/ivan0525/Pomelo/compare/v1.0.6...v1.0.7
[1.0.6]: https://github.com/ivan0525/Pomelo/compare/v1.0.5...v1.0.6
[1.0.5]: https://github.com/ivan0525/Pomelo/compare/v1.0.4...v1.0.5
[1.0.4]: https://github.com/ivan0525/Pomelo/compare/v1.0.2...v1.0.4
[1.0.2]: https://github.com/ivan0525/Pomelo/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/ivan0525/Pomelo/compare/39dec08...v1.0.1
[1.0.0]: https://github.com/ivan0525/Pomelo/releases/tag/v1.0.0

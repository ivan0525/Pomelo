(() => {
  const FALLBACK_TAG = "v1.1.5";
  const FALLBACK_MAC_TAG = "v1.1.6";
  const RELEASE_BASE = "https://github.com/ivan0525/Pomelo/releases/download";
  const RELEASE_TAG_BASE = "https://github.com/ivan0525/Pomelo/releases/tag";

  const copy = {
    zh: {
      pageTitle: "Pomelo — 跨平台网络代理客户端",
      navOverview: "概览",
      navPlatforms: "多端设计",
      navEngine: "内核与隐私",
      navDownload: "下载",
      navGet: "获取 Pomelo",
      heroTitle: "纯粹连接，全平台如一。",
      heroLead:
        "基于 mihomo 内核构建的开源网络代理客户端。macOS 采用原生 SwiftUI，Windows、Android 与 iOS 共享克制清晰的设计语言，无广告，零遥测。",
      heroPrimaryDefault: "免费下载",
      heroPrimaryMac: "下载 macOS 版",
      heroPrimaryWin: "下载 Windows 版",
      heroPrimaryAnd: "下载 Android 版",
      heroPrimaryIos: "查看 iOS 构建指南",
      heroSecondary: "查看全部平台",
      heroMeta: (tag) => `最新版本 ${tag}，遵循 GPL-3.0 开源协议`,
      stageLight: "浅色外观",
      stageDark: "深色外观",
      stageProxies: "节点管理",
      stageCaptionLight:
        "一眼掌握连接时长、规则模式、当前出口节点与实时上下行速率曲线。",
      stageCaptionDark:
        "深邃护眼的暗黑外观，夜间使用依然保持清晰层级与可读性。",
      stageCaptionProxies:
        "支持按策略组折叠、多列网格展示、实时延迟排序与一键全量测速。",
      multiTitle: "从桌面到掌心，同一份克制。",
      multiLead:
        "在 macOS 与 Windows 上提供三段式侧边栏与多列节点网格；在 Android 与 iOS 上保留单手顺畅触控与即时测速。",
      deskCardTitle: "桌面端：macOS 与 Windows",
      deskCardDesc:
        "macOS 采用原生 SwiftUI 与菜单栏常驻控制，支持配置热重载；Windows 完整对齐 macOS 设计，内置系统代理、Wintun 虚拟网卡与自动更新。",
      mobCardTitle: "移动端：Android 与 iOS",
      mobCardDesc:
        "按订阅分组展示真实可用节点，一键并发连通性测速。支持扫码与主流分享链接导入、分应用代理与后台常驻保活。",
      engineTitle: "每一条连接，清晰可见。",
      engineLead:
        "内置 mihomo v1.19.34 核心，提供实时会话监控、去广告拦截与一键放行，同时坚持纯本地运行。",
      pillar1Title: "全协议与平滑热重载",
      pillar1Desc:
        "完整支持 VLESS、Trojan、Hysteria2、TUIC、AnyTLS、Shadowsocks 与 WireGuard。切换订阅或规则时内核原地重载，连接不断流。",
      pillar2Title: "内置去广告与精准分流",
      pillar2Desc:
        "基于 .mrs 二进制规则集在本地拦截广告与追踪域名，在实时连接列表中点击即可将误拦域名加入白名单。",
      pillar3Title: "完全开源，零数据收集",
      pillar3Desc:
        "所有订阅配置、连接记录与日志均仅保存在本机。代码以 GPL-3.0 协议在 GitHub 公开，每份发布包附带 SHA-256 校验值。",
      dlTitle: "选择你的平台，即刻开始。",
      dlLead: (tag) =>
        `当前正式版本 ${tag}，所有安装包均由 GitHub Actions 自动构建并发布。`,
      recBadge: "当前设备",
      macReq: "Apple Silicon 与 Intel 独立包，要求 macOS 15 及以上",
      macNote:
        "原生 SwiftUI 客户端，支持系统代理、菜单栏控制与按需启用 TUN 虚拟网卡。",
      macBtn: "下载 Apple Silicon DMG",
      winReq: "Windows 10 / 11 (64 位 x64 安装程序)",
      winNote:
        "与 macOS 同源桌面设计，免管理员即可使用系统代理，支持 Wintun TUN 与应用内 OTA 升级。",
      winBtn: "下载 x64 安装包 (.exe)",
      andReq: "Android 7.0 及以上，提供 ARM64 与 x86_64 签名包",
      andNote:
        "内置 gVisor TUN、分应用代理、二维码扫描导入与桌面快捷磁贴。",
      andBtn: "下载 ARM64 APK",
      iosReq: "iOS 15 及以上，基于 NetworkExtension 隧道",
      iosNote:
        "因 App Store 分发与签名限制，iOS 版本目前通过 GitHub 仓库源码配合 Xcode 自行签名安装。",
      iosBtn: "查看 Xcode 构建指南",
      releaseNotesLink: "更新日志",
      sourceRepoLink: "GitHub 源码",
      verifyTitle: "安装与安全校验提示",
      verifyBody:
        "macOS 首次打开若提示未公证，请在「系统设置 > 隐私与安全性」中点击「仍要打开」，或在终端执行一次清除隔离属性命令。Windows 安装包内置自动 SHA-256 校验。",
      copyBtn: "复制",
      copiedBtn: "已复制",
      footerChangelog: "更新日志",
      footerPrivacy: "隐私政策",
      footerLegal: "开源免费，基于 GPL-3.0 协议发布。",
      altStageLight: "Pomelo 桌面端浅色连接仪表盘界面",
      altStageDark: "Pomelo 桌面端深色连接仪表盘界面",
      altStageProxies: "Pomelo 桌面端节点分组与延迟测速界面",
      altDeskProxies: "Pomelo 桌面端多列代理节点选择界面",
      altMobLight: "Pomelo 移动端浅色连接主界面",
      altMobDark: "Pomelo 移动端深色节点选择界面",
      altProConn: "Pomelo 深色模式实时连接与广告拦截监控界面",
    },
    en: {
      pageTitle: "Pomelo — Cross-Platform Proxy Client",
      navOverview: "Overview",
      navPlatforms: "Platforms",
      navEngine: "Core & Privacy",
      navDownload: "Download",
      navGet: "Get Pomelo",
      heroTitle: "Pure connection. Every platform.",
      heroLead:
        "An open-source proxy client powered by mihomo. Native SwiftUI on macOS, unified design across Windows, Android, and iOS. No ads, zero telemetry.",
      heroPrimaryDefault: "Download Free",
      heroPrimaryMac: "Download for macOS",
      heroPrimaryWin: "Download for Windows",
      heroPrimaryAnd: "Download for Android",
      heroPrimaryIos: "View iOS Build Guide",
      heroSecondary: "See all platforms",
      heroMeta: (tag) => `Latest release ${tag}, licensed under GPL-3.0`,
      stageLight: "Light",
      stageDark: "Dark",
      stageProxies: "Proxies",
      stageCaptionLight:
        "Session uptime, routing mode, active outbound node, and live throughput curves at a glance.",
      stageCaptionDark:
        "Deep obsidian dark appearance calibrated for clarity and comfort at night.",
      stageCaptionProxies:
        "Collapsible proxy groups, responsive node grids, latency sorting, and one-click batch testing.",
      multiTitle: "One quiet language, desktop to mobile.",
      multiLead:
        "A structured sidebar and multi-column grid on macOS and Windows, paired with effortless one-handed control on Android and iOS.",
      deskCardTitle: "Desktop: macOS and Windows",
      deskCardDesc:
        "Native SwiftUI on macOS with menu bar control and in-place config hot reload. Windows shares the exact layout with System Proxy, Wintun TUN, and built-in OTA updates.",
      mobCardTitle: "Mobile: Android and iOS",
      mobCardDesc:
        "Clean subscription-grouped nodes, concurrent latency checks, QR and share-link import, per-app proxy routing, and background keep-alive.",
      engineTitle: "Every connection, made visible.",
      engineLead:
        "Built on mihomo v1.19.34 with live session inspection, local ad blocking, and instant allowlisting.",
      pillar1Title: "Modern protocols, instant reload",
      pillar1Desc:
        "Supports VLESS, Trojan, Hysteria2, TUIC, AnyTLS, Shadowsocks, and WireGuard. Profile and rule switches reload the core in place without dropping sessions.",
      pillar2Title: "Local AdBlock and smart routing",
      pillar2Desc:
        "Blocks ad and tracker domains locally using compiled .mrs rulesets. Allowlist any domain in one click directly from the live connection list.",
      pillar3Title: "Open source, zero telemetry",
      pillar3Desc:
        "Profiles, traffic stats, and logs never leave your device. Full source code is published under GPL-3.0 with SHA-256 checksums for every release.",
      dlTitle: "Choose your platform.",
      dlLead: (tag) =>
        `Current release ${tag}. All installers are built automatically by GitHub Actions.`,
      recBadge: "This device",
      macReq: "Separate Apple Silicon & Intel builds, requires macOS 15+",
      macNote:
        "Native SwiftUI app with System Proxy, menu bar popover, and optional TUN virtual adapter.",
      macBtn: "Download Apple Silicon DMG",
      winReq: "Windows 10 / 11 (64-bit x64 installer)",
      winNote:
        "Matches the macOS desktop design. Runs System Proxy without Admin rights, with Wintun TUN and in-app OTA updates.",
      winBtn: "Download x64 Setup (.exe)",
      andReq: "Android 7.0+, signed ARM64 and x86_64 APKs",
      andNote:
        "Includes gVisor TUN, per-app proxy, QR code import, and Quick Settings tile.",
      andBtn: "Download ARM64 APK",
      iosReq: "iOS 15+, built with NetworkExtension",
      iosNote:
        "Due to App Store distribution restrictions, iOS is currently installed by building and signing from source with Xcode.",
      iosBtn: "Open Xcode Build Guide",
      releaseNotesLink: "Release notes",
      sourceRepoLink: "GitHub source",
      verifyTitle: "Installation and verification",
      verifyBody:
        "On first launch on macOS, open System Settings > Privacy & Security and select Open Anyway, or clear quarantine once in Terminal. Windows OTA updates verify SHA-256 automatically.",
      copyBtn: "Copy",
      copiedBtn: "Copied",
      footerChangelog: "Changelog",
      footerPrivacy: "Privacy",
      footerLegal: "Free and open source under the GPL-3.0 license.",
      altStageLight: "Pomelo desktop light connection dashboard",
      altStageDark: "Pomelo desktop dark connection dashboard",
      altStageProxies: "Pomelo desktop proxy groups and latency test",
      altDeskProxies: "Pomelo desktop multi-column proxy selection",
      altMobLight: "Pomelo mobile light connection screen",
      altMobDark: "Pomelo mobile dark proxy list screen",
      altProConn: "Pomelo dark mode live connections and AdBlock monitor",
    },
  };

  let currentLang = detectInitialLang();
  let currentStage = "light";
  let currentTag = FALLBACK_MAC_TAG;
  let releaseUrls = buildDefaultUrls(FALLBACK_TAG, FALLBACK_MAC_TAG);
  const detectedOS = detectOS();

  function detectInitialLang() {
    const params = new URLSearchParams(window.location.search);
    const paramLang = params.get("lang");
    if (paramLang === "en" || paramLang === "zh") return paramLang;
    const saved = localStorage.getItem("pomelo-site-lang");
    if (saved === "en" || saved === "zh") return saved;
    return (navigator.language || "").toLowerCase().startsWith("zh") ? "zh" : "en";
  }

  function detectOS() {
    const ua = navigator.userAgent || "";
    const platform = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || "";
    if (/android/i.test(ua)) return "android";
    if (/iphone|ipad|ipod/i.test(ua) || (/mac/i.test(platform) && navigator.maxTouchPoints > 1)) return "ios";
    if (/win/i.test(platform) || /windows/i.test(ua)) return "windows";
    if (/mac/i.test(platform) || /macintosh/i.test(ua)) return "macos";
    return "macos";
  }

  function buildDefaultUrls(tag, macTag = tag) {
    return {
      macArm: `${RELEASE_BASE}/${macTag}/Pomelo-${macTag}-macos-arm64.dmg`,
      macX64: `${RELEASE_BASE}/${macTag}/Pomelo-${macTag}-macos-x64.dmg`,
      macSha: `${RELEASE_BASE}/${macTag}/SHA256SUMS-macos.txt`,
      macNotes: `${RELEASE_TAG_BASE}/${macTag}`,
      win: `${RELEASE_BASE}/${tag}/Pomelo-${tag}-windows-x64-setup.exe`,
      winSha: `${RELEASE_BASE}/${tag}/SHA256SUMS-windows.txt`,
      winNotes: `${RELEASE_TAG_BASE}/${tag}`,
      andArm: `${RELEASE_BASE}/${tag}/Pomelo-${tag}-arm64-v8a.apk`,
      andX86: `${RELEASE_BASE}/${tag}/Pomelo-${tag}-x86_64.apk`,
      andSha: `${RELEASE_BASE}/${tag}/SHA256SUMS.txt`,
      ios: "https://github.com/ivan0525/Pomelo#readme",
    };
  }

  function applyDownloadUrls() {
    const map = [
      ["dlMacArm", releaseUrls.macArm],
      ["dlMacX64", releaseUrls.macX64],
      ["shaMac", releaseUrls.macSha],
      ["notesMac", releaseUrls.macNotes],
      ["dlWin", releaseUrls.win],
      ["shaWin", releaseUrls.winSha],
      ["notesWin", releaseUrls.winNotes],
      ["dlAndArm", releaseUrls.andArm],
      ["dlAndX86", releaseUrls.andX86],
      ["shaAnd", releaseUrls.andSha],
    ];
    for (const [id, url] of map) {
      const el = document.getElementById(id);
      if (el && url) el.href = url;
    }

    const heroBtn = document.getElementById("heroPrimaryBtn");
    if (heroBtn) {
      const targetByOS = {
        macos: "#download",
        windows: releaseUrls.win,
        android: releaseUrls.andArm,
        ios: releaseUrls.ios,
      };
      heroBtn.href = targetByOS[detectedOS] || "#download";
    }
  }

  function highlightDetectedPlatform() {
    document.querySelectorAll(".platform-card").forEach((card) => {
      card.classList.toggle("is-detected", card.dataset.platform === detectedOS);
    });
  }

  function applyStage(stage) {
    currentStage = stage;
    const frame = document.getElementById("stageFrame");
    const caption = document.getElementById("stageCaption");
    if (frame) {
      frame.dataset.mode = stage === "dark" ? "dark" : "light";
    }
    document.querySelectorAll(".stage-tab").forEach((tab) => {
      const active = tab.dataset.stage === stage;
      tab.classList.toggle("is-active", active);
      tab.setAttribute("aria-selected", String(active));
    });
    document.querySelectorAll(".stage-img").forEach((img) => {
      img.classList.toggle("is-active", img.dataset.stageImg === stage);
    });
    if (caption) {
      const dict = copy[currentLang];
      const key =
        stage === "dark"
          ? "stageCaptionDark"
          : stage === "proxies"
            ? "stageCaptionProxies"
            : "stageCaptionLight";
      caption.textContent = dict[key];
    }
  }

  function applyLanguage(lang) {
    currentLang = lang;
    const dict = copy[lang];
    document.documentElement.lang = lang === "zh" ? "zh-CN" : "en";
    document.title = dict.pageTitle;

    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.dataset.i18n;
      const value = dict[key];
      if (typeof value === "string") {
        el.textContent = value;
      }
    });

    document.querySelectorAll("[data-i18n-alt]").forEach((el) => {
      const key = el.dataset.i18nAlt;
      const value = dict[key];
      if (typeof value === "string") {
        el.setAttribute("alt", value);
      }
    });

    const heroMeta = document.getElementById("heroReleaseMeta");
    if (heroMeta) heroMeta.textContent = dict.heroMeta(currentTag);

    const dlLead = document.getElementById("dlLead");
    if (dlLead) dlLead.textContent = dict.dlLead(currentTag);

    const heroBtn = document.getElementById("heroPrimaryBtn");
    if (heroBtn) {
      const ctaKeyByOS = {
        macos: "heroPrimaryMac",
        windows: "heroPrimaryWin",
        android: "heroPrimaryAnd",
        ios: "heroPrimaryIos",
      };
      heroBtn.textContent = dict[ctaKeyByOS[detectedOS]] || dict.heroPrimaryDefault;
    }

    const langBtn = document.getElementById("langToggle");
    if (langBtn) {
      langBtn.textContent = lang === "zh" ? "EN" : "中文";
    }

    applyStage(currentStage);
  }

  async function refreshLatestRelease() {
    try {
      const res = await fetch("https://api.github.com/repos/ivan0525/Pomelo/releases?per_page=30", {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!res.ok) return;
      const list = await res.json();
      if (!Array.isArray(list)) return;

      const releases = list.filter((r) => r && !r.draft && !r.prerelease && r.tag_name);
      if (!releases.length) return;

      const findInRelease = (release, pattern) => {
        const assets = release && Array.isArray(release.assets) ? release.assets : [];
        const match = assets.find((a) => a && typeof a.name === "string" && pattern.test(a.name));
        return match ? match.browser_download_url : null;
      };

      const macRel = releases.find((r) => findInRelease(r, /macos.*\.dmg$/i));
      const winRel = releases.find((r) => findInRelease(r, /windows.*setup\.exe$/i));
      const andRel = releases.find((r) => findInRelease(r, /arm64-v8a\.apk$/i));
      if (!macRel && !winRel && !andRel) return;

      currentTag = releases[0].tag_name;
      const defaults = buildDefaultUrls(
        (winRel && winRel.tag_name) || (andRel && andRel.tag_name) || FALLBACK_TAG,
        (macRel && macRel.tag_name) || FALLBACK_MAC_TAG
      );
      const macFallback =
        findInRelease(macRel, /macos-universal\.dmg$/i) || findInRelease(macRel, /macos.*\.dmg$/i);

      releaseUrls = {
        macArm: findInRelease(macRel, /macos-arm64\.dmg$/i) || macFallback || defaults.macArm,
        macX64: findInRelease(macRel, /macos-x64\.dmg$/i) || macFallback || defaults.macX64,
        macSha: findInRelease(macRel, /SHA256SUMS-macos\.txt$/i) || defaults.macSha,
        macNotes: (macRel && macRel.html_url) || defaults.macNotes,
        win: findInRelease(winRel, /windows.*setup\.exe$/i) || defaults.win,
        winSha: findInRelease(winRel, /SHA256SUMS-windows\.txt$/i) || defaults.winSha,
        winNotes: (winRel && winRel.html_url) || defaults.winNotes,
        andArm: findInRelease(andRel, /arm64-v8a\.apk$/i) || defaults.andArm,
        andX86: findInRelease(andRel, /x86_64\.apk$/i) || defaults.andX86,
        andSha: findInRelease(andRel, /^SHA256SUMS\.txt$/i) || defaults.andSha,
        ios: defaults.ios,
      };
      applyDownloadUrls();
      applyLanguage(currentLang);
    } catch {
      // Keep verified static fallback release links when offline or rate-limited.
    }
  }

  document.querySelectorAll(".stage-tab").forEach((tab) => {
    tab.addEventListener("click", () => applyStage(tab.dataset.stage));
  });

  const langBtn = document.getElementById("langToggle");
  if (langBtn) {
    langBtn.addEventListener("click", () => {
      const next = currentLang === "zh" ? "en" : "zh";
      localStorage.setItem("pomelo-site-lang", next);
      applyLanguage(next);
    });
  }

  const copyBtn = document.getElementById("copyCmdBtn");
  const cmdEl = document.getElementById("quarantineCmd");
  if (copyBtn && cmdEl) {
    copyBtn.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(cmdEl.textContent.trim());
        copyBtn.textContent = copy[currentLang].copiedBtn;
        window.setTimeout(() => {
          copyBtn.textContent = copy[currentLang].copyBtn;
        }, 1600);
      } catch {
        // Ignore clipboard errors in non-secure contexts.
      }
    });
  }

  highlightDetectedPlatform();
  applyDownloadUrls();
  applyLanguage(currentLang);
  refreshLatestRelease();
})();

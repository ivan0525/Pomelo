import AppKit
import PomeloCoreKit
import SwiftUI

@main
struct PomeloApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = PomeloAppState()

    var body: some Scene {
        Window("Pomelo", id: "main") {
            MainWindowRootView(appState: appState)
                .onAppear {
                    appDelegate.bind(appState: appState)
                }
                .onOpenURL { url in
                    appState.handleDeepLink(url)
                }
        }
        .defaultSize(width: 1080, height: 740)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            CommandMenu("Pomelo") {
                Button(appState.vpnState.isConnected ? appState.strings.disconnectAction : appState.strings.connectAction) {
                    Task { await appState.toggleConnection() }
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button(appState.strings.systemProxy) {
                    appState.setSystemProxyEnabled(!appState.settings.systemProxyEnabled)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button(appState.strings.testAll) {
                    Task { await appState.testAllDelays() }
                }
                .keyboardShortcut("r", modifiers: [.command])

                Divider()

                ForEach(Array(PomeloSidebarDestination.allCases.enumerated()), id: \.element.id) { idx, dest in
                    Button(dest.title(appState.strings)) {
                        appState.selectedDestination = dest
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: [.command])
                }
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(appState: appState)
        } label: {
            Label {
                Text("Pomelo")
            } icon: {
                Image(nsImage: PomeloMenuBarIcon.image(for: appState.vpnState.status))
            }
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MainWindowRootView: View {
    @Bindable var appState: PomeloAppState

    var body: some View {
        MainWindowView(appState: appState)
            .preferredColorScheme(appState.resolvedColorScheme)
            .environment(\.pomeloPalette, PomeloPalette.forScheme(appState.resolvedColorScheme))
            .frame(minWidth: 860, minHeight: 600)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private weak var appState: PomeloAppState?
    private weak var mainWindow: NSWindow?
    private var isQuitting = false
    nonisolated(unsafe) private var scrollerObserver: NSObjectProtocol?

    func bind(appState: PomeloAppState) {
        self.appState = appState
        appState.startObservingAppearance()
        appState.applyAppearance()
        attachToMainWindowIfNeeded()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        appState?.startObservingAppearance()
        appState?.applyAppearance()
        if scrollerObserver == nil {
            scrollerObserver = NotificationCenter.default.addObserver(
                forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.enforceWindowOverlayScrollbars()
                }
            }
        }
        attachToMainWindowIfNeeded()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        attachToMainWindowIfNeeded()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            reopenMainWindow()
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        reopenMainWindow()
        for url in urls {
            appState?.handleDeepLink(url)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        isQuitting = true
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        appState?.shutdownSynchronously()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if isQuitting {
            return true
        }
        if appState?.settings.keepRunningInMenuBar == true {
            sender.orderOut(nil)
            if NSApp.activationPolicy() != .accessory {
                NSApp.setActivationPolicy(.accessory)
            }
            return false
        }
        return true
    }

    func reopenMainWindow() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        let presentWindow = { [weak self] in
            guard let self else { return }
            if let win = self.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
                if !win.isVisible {
                    win.makeKeyAndOrderFront(nil)
                } else {
                    win.orderFrontRegardless()
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        presentWindow()
        DispatchQueue.main.async {
            presentWindow()
        }
    }

    private func attachToMainWindowIfNeeded() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let win = NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
                let isNewWindow = self.mainWindow !== win
                self.mainWindow = win
                win.isReleasedWhenClosed = false
                if win.delegate !== self {
                    win.delegate = self
                }
                if win.isMovableByWindowBackground {
                    win.isMovableByWindowBackground = false
                }
                if isNewWindow {
                    self.appState?.applyAppearance()
                    self.enforceWindowOverlayScrollbars()
                }
            }
        }
    }

    private func enforceWindowOverlayScrollbars() {
        FloatingScrollbarAnchor.enforceOverlayRecursively(in: mainWindow?.contentView)
    }
}

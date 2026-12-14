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
            .background(
                PomeloWindowCaptureView { window in
                    if let delegate = NSApp.delegate as? AppDelegate {
                        delegate.registerMainWindow(window)
                    }
                }
            )
    }
}

struct PomeloWindowCaptureView: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            if let window = view.window {
                onWindow(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onWindow(window)
            }
        }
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

    func registerMainWindow(_ window: NSWindow) {
        guard Self.isMainAppWindow(window) else { return }
        let isNewWindow = mainWindow !== window
        mainWindow = window
        window.isReleasedWhenClosed = false
        if window.delegate !== self {
            window.delegate = self
        }
        if window.isMovableByWindowBackground {
            window.isMovableByWindowBackground = false
        }
        if isNewWindow {
            appState?.applyAppearance()
            enforceWindowOverlayScrollbars()
        }
    }

    func reopenMainWindow(
        fromPopover popoverWindow: NSWindow? = nil,
        openWindowFallback: (() -> Void)? = nil
    ) {
        let policyChanged = NSApp.activationPolicy() != .regular
        if policyChanged {
            NSApp.setActivationPolicy(.regular)
        }
        if NSApp.isHidden {
            NSApp.unhide(nil)
        }

        NSApp.activate()
        if let popoverWindow, popoverWindow !== mainWindow {
            popoverWindow.orderOut(nil)
        }

        let createdWindow: Bool
        if resolveMainWindow() == nil {
            openWindowFallback?()
            createdWindow = true
        } else {
            createdWindow = false
        }

        let bringToFront = { [weak self] in
            guard let self else { return }
            guard let win = self.resolveMainWindow() else { return }
            self.registerMainWindow(win)
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            NSApp.activate()
            win.makeKeyAndOrderFront(nil)
        }

        bringToFront()
        if policyChanged || createdWindow {
            DispatchQueue.main.async {
                bringToFront()
            }
        }
    }

    private func resolveMainWindow() -> NSWindow? {
        if let mainWindow, Self.isMainAppWindow(mainWindow) {
            return mainWindow
        }
        return NSApp.windows.first(where: Self.isMainAppWindow)
    }

    private static func isMainAppWindow(_ window: NSWindow) -> Bool {
        if window.identifier?.rawValue == "main" {
            return true
        }
        return window.canBecomeMain && !(window is NSPanel)
    }

    private func attachToMainWindowIfNeeded() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let win = self.resolveMainWindow() {
                self.registerMainWindow(win)
            }
        }
    }

    private func enforceWindowOverlayScrollbars() {
        FloatingScrollbarAnchor.enforceOverlayRecursively(in: mainWindow?.contentView)
    }
}

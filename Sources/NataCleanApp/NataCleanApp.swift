import AppKit
import NataCleanCore
import SwiftUI

@MainActor
final class WindowCoordinator {
    static let shared = WindowCoordinator()
    static let reopenDistributedNotification = Notification.Name("com.nataclean.app.reopenMainWindow")

    weak var mainWindow: NSWindow?
    private var openMainWindowHandler: (() -> Void)?

    private init() {}

    func registerOpenWindow(_ action: @escaping () -> Void) {
        openMainWindowHandler = action
    }

    func reopenMainWindow() {
        NSApp.setActivationPolicy(.regular)

        if let win = mainWindow {
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            if win.isVisible {
                win.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                return
            }
        }

        if let openMainWindowHandler {
            openMainWindowHandler()
        }

        if let fallback = NSApp.windows.first(where: { $0.canBecomeMain && $0.title == "NataClean" }) {
            if fallback.isMiniaturized {
                fallback.deminiaturize(nil)
            }
            fallback.makeKeyAndOrderFront(nil)
        }

        NSApp.activate(ignoringOtherApps: true)
    }
}

struct MainWindowBridge: NSViewRepresentable {
    final class CoordinatorView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                Task { @MainActor in
                    WindowCoordinator.shared.mainWindow = window
                    Self.configureFloatingGlassWindow(window)
                }
            }
        }

        @MainActor
        static func configureFloatingGlassWindow(_ window: NSWindow) {
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.isMovableByWindowBackground = true

            window.standardWindowButton(.closeButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true

            if let contentView = window.contentView {
                contentView.wantsLayer = true
                contentView.layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }

    func makeNSView(context: Context) -> CoordinatorView {
        CoordinatorView()
    }

    func updateNSView(_ nsView: CoordinatorView, context: Context) {
        if let window = nsView.window {
            Task { @MainActor in
                WindowCoordinator.shared.mainWindow = window
                CoordinatorView.configureFloatingGlassWindow(window)
            }
        }
    }
}

private struct MenuBarLabelView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Label {
            Text("NataClean")
        } icon: {
            Image(systemName: iconName)
        }
        .onAppear {
            WindowCoordinator.shared.registerOpenWindow {
                openWindow(id: "main")
            }
        }
    }

    private var iconName: String {
        if viewModel.isBoosting {
            return "bolt.circle.fill"
        }
        if viewModel.isScanning || viewModel.isCleaning {
            return "sparkles.rectangle.stack"
        }
        return "sparkles"
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var distributedObserver: NSObjectProtocol?
    private var windowCloseObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.nataclean.app"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0 != NSRunningApplication.current }
        if let existing = others.first {
            DistributedNotificationCenter.default().postNotificationName(
                WindowCoordinator.reopenDistributedNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            existing.activate(options: [.activateAllWindows])
            NSApp.terminate(nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: WindowCoordinator.reopenDistributedNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                WindowCoordinator.shared.reopenMainWindow()
            }
        }

        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { notification in
            let closingWindow = notification.object as? NSWindow
            Task { @MainActor in
                guard let closingWindow,
                      closingWindow === WindowCoordinator.shared.mainWindow else {
                    return
                }
                if ExclusionStore().loadQuitOnWindowClose() {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowCoordinator.shared.reopenMainWindow()
        return false
    }
}

@main
struct NataCleanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @MainActor private static let sharedViewModel = AppViewModel()
    private var viewModel: AppViewModel { Self.sharedViewModel }

    var body: some Scene {
        Window("NataClean", id: "main") {
            MainContentView(viewModel: viewModel)
                .frame(minWidth: 980, minHeight: 660)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(L10n.tr("Pengaturan...", "Settings...")) {
                    viewModel.selectedSection = .settings
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("NataClean") {
                Button(L10n.tr("Scan Cepat", "Quick Scan")) {
                    viewModel.startQuickScan()
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Deep Scan") {
                    viewModel.startDeepScan()
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button(L10n.tr("Boost Performa", "Performance Boost")) {
                    viewModel.runInstantBoost()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Divider()

                Button(L10n.tr("Ringkasan", "Overview")) {
                    viewModel.selectedSection = .overview
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("1", modifiers: .command)

                Button(L10n.tr("Performa & Boost", "Performance & Boost")) {
                    viewModel.selectedSection = .performance
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("2", modifiers: .command)

                Button(L10n.tr("Uninstall Aplikasi", "App Uninstaller")) {
                    viewModel.selectedSection = .uninstaller
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("3", modifiers: .command)

                Divider()

                Button(L10n.tr("Periksa Pembaruan...", "Check for Updates...")) {
                    viewModel.selectedSection = .settings
                    WindowCoordinator.shared.reopenMainWindow()
                    viewModel.checkForUpdates()
                }
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(viewModel: viewModel)
        } label: {
            MenuBarLabelView(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)
    }
}

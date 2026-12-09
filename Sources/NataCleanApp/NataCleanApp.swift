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
                }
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
                .frame(minWidth: 920, minHeight: 620)
        }
        .defaultSize(width: 1080, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Pengaturan...") {
                    viewModel.selectedSection = .settings
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("NataClean") {
                Button("Scan Cepat") {
                    viewModel.startQuickScan()
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Deep Scan") {
                    viewModel.startDeepScan()
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Boost Performa") {
                    viewModel.runInstantBoost()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Divider()

                Button("Ringkasan") {
                    viewModel.selectedSection = .overview
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Performa & Boost") {
                    viewModel.selectedSection = .performance
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Uninstall Aplikasi") {
                    viewModel.selectedSection = .uninstaller
                    WindowCoordinator.shared.reopenMainWindow()
                }
                .keyboardShortcut("3", modifiers: .command)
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

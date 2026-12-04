import AppKit
import Combine
import SwiftUI

@main
struct MacStayAwakeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = AwakeStore(service: PmsetAwakeService())
    private var statusItem: NSStatusItem?
    private var controlWindow: NSWindow?
    private var dockVisibilityCancellable: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyActivationPolicy(showInDock: store.showInDock)
        dockVisibilityCancellable = store.$showInDock
            .dropFirst()
            .sink { [weak self] showInDock in
                self?.applyActivationPolicy(showInDock: showInDock)
            }

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.isVisible = true
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleControlWindow)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem.button?.image = AppLogo.menuBarImage
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.setAccessibilityLabel("Mac Stay Awake")
        statusItem.button?.toolTip = "Mac Stay Awake"
        statusItem.autosaveName = "MacStayAwakeStatusItem"
        self.statusItem = statusItem

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        showControlWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        store.shutDown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControlWindow()
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let removeItem = NSMenuItem(
            title: AppLanguage.system.text(.removeFromDock),
            action: #selector(removeFromDock),
            keyEquivalent: ""
        )
        removeItem.target = self
        menu.addItem(removeItem)
        return menu
    }

    @objc private func removeFromDock() {
        store.removeFromDock()
    }

    private func applyActivationPolicy(showInDock: Bool) {
        let policy: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if showInDock && controlWindow?.isVisible == true {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func toggleControlWindow() {
        if controlWindow?.isVisible == true {
            controlWindow?.orderOut(nil)
        } else {
            showControlWindow()
        }
    }

    @objc private func systemDidWake() {
        store.refreshStatus()
    }

    private func showControlWindow() {
        if controlWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 360, height: 420),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Mac Stay Awake"
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            let controller = NSHostingController(rootView: MenuBarContentView(store: store))
            // Keep the utility window's size independent of localized or error content.
            controller.sizingOptions = []
            window.contentViewController = controller
            window.setContentSize(NSSize(width: 360, height: 420))
            window.center()
            controlWindow = window
        }

        store.refreshStatus()
        NSApp.activate(ignoringOtherApps: true)
        controlWindow?.makeKeyAndOrderFront(nil)
    }
}

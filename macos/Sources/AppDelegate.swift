import AppKit
import Darwin
import ServiceManagement
import SwiftUI
import UserNotifications

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    private static var retainedDelegate: AppDelegate?

    private let store = MemoryStore()
    private let notificationController = NotificationController()
    private var panel: FloatingPanel?
    private var statusItem: NSStatusItem?
    private var isPinned = true
    private var launchAtLoginItem: NSMenuItem?
    private var pauseItem: NSMenuItem?
    private var alertsItem: NSMenuItem?
    private var visibilityItem: NSMenuItem?
    private var pinItem: NSMenuItem?
    private var clickThroughItem: NSMenuItem?
    private var opacityItems: [NSMenuItem] = []

    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            let snapshot = SystemSampler.sample()
            let memory = snapshot.memory
            guard memory.total > 0,
                  memory.used <= memory.total,
                  memory.pressureLevel != 0,
                  !snapshot.processes.isEmpty,
                  !snapshot.groups.isEmpty else {
                FileHandle.standardError.write(Data("Native sampler self-test failed.\n".utf8))
                exit(1)
            }
            print("Native sampler: OK")
            print("Pressure: \(memory.pressure.title)")
            print("RAM: \(memory.used) / \(memory.total) bytes (\(String(format: "%.1f", memory.usedPercent))%)")
            print("Swap: \(memory.swapUsed) bytes")
            print("Processes: \(snapshot.processes.count); groups: \(snapshot.groups.count)")
            print("Largest groups: \(snapshot.groups.prefix(5).map(\.name).joined(separator: ", "))")
            exit(0)
        }

        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        application.appearance = NSAppearance(named: .darkAqua)
        let delegate = AppDelegate()
        retainedDelegate = delegate
        application.delegate = delegate
        application.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        let panel = FloatingPanel()
        self.panel = panel
        store.expansionHandler = { [weak self] expanded in
            self?.resizePanel(expanded: expanded)
        }
        store.sustainedPressureHandler = { [weak self] snapshot, duration in
            guard let self else { return }
            notificationController.sendPressureAlert(snapshot: snapshot, duration: duration, focusSession: store.focusSession)
        }
        store.notificationPermissionHandler = { [weak self] in
            self?.notificationController.requestPermission()
        }
        if store.alertsEnabled { notificationController.requestPermission() }
        panel.contentView = NSHostingView(rootView: ContentView(onClose: { [weak self] in
            self?.panel?.orderOut(nil)
        }).environmentObject(store))
        centerNearTopRight(panel)
        panel.orderFrontRegardless()
        configureStatusItem()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.finishPressureEpisode()
    }

    private func centerNearTopRight(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 28, y: visible.maxY - panel.frame.height - 24))
    }

    private func resizePanel(expanded: Bool) {
        guard let panel else { return }
        let size = expanded ? NSSize(width: 860, height: 720) : NSSize(width: 360, height: 580)
        var frame = panel.frame
        let top = frame.maxY
        frame.size = size
        frame.origin.y = top - size.height
        if let screen = panel.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            frame.origin.x = min(max(frame.origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            frame.origin.y = min(max(frame.origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }
        panel.contentMinSize = expanded ? NSSize(width: 760, height: 640) : NSSize(width: 330, height: 520)
        panel.setFrame(frame, display: true, animate: true)
        if expanded {
            NSApplication.shared.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "Memory Pulse")
        item.button?.toolTip = "Memory Pulse"
        let menu = NSMenu()
        menu.delegate = self
        visibilityItem = menu.addItem(withTitle: "Hide Memory Pulse", action: #selector(toggleVisibility), keyEquivalent: "")
        pauseItem = menu.addItem(withTitle: "Pause Updates", action: #selector(togglePause), keyEquivalent: "")
        alertsItem = menu.addItem(withTitle: "Sustained Pressure Alerts", action: #selector(toggleAlerts), keyEquivalent: "")
        menu.addItem(.separator())
        pinItem = menu.addItem(withTitle: "Keep Above Other Windows", action: #selector(togglePinned), keyEquivalent: "")
        clickThroughItem = menu.addItem(withTitle: "Click Through Widget", action: #selector(toggleClickThrough), keyEquivalent: "")

        let opacityItem = NSMenuItem(title: "Widget Opacity", action: nil, keyEquivalent: "")
        let opacityMenu = NSMenu()
        for (title, value) in [("100%", 1.0), ("85%", 0.85), ("70%", 0.7)] {
            let option = NSMenuItem(title: title, action: #selector(setOpacity(_:)), keyEquivalent: "")
            option.representedObject = value
            option.target = self
            opacityMenu.addItem(option)
            opacityItems.append(option)
        }
        opacityItem.submenu = opacityMenu
        menu.addItem(opacityItem)

        launchAtLoginItem = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Memory Pulse", action: #selector(quit), keyEquivalent: "q")
        for menuItem in menu.items where menuItem.action != nil {
            menuItem.target = self
        }
        item.menu = menu
        menuNeedsUpdate(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        visibilityItem?.title = panel?.isVisible == true ? "Hide Memory Pulse" : "Show Memory Pulse"
        pauseItem?.title = store.isPaused ? "Resume Updates" : "Pause Updates"
        alertsItem?.state = store.alertsEnabled ? .on : .off
        pinItem?.state = isPinned ? .on : .off
        clickThroughItem?.state = panel?.ignoresMouseEvents == true ? .on : .off
        launchAtLoginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for item in opacityItems {
            item.state = abs((panel?.alphaValue ?? 1) - (item.representedObject as? Double ?? 1)) < 0.01 ? .on : .off
        }
    }

    @objc private func toggleVisibility() {
        guard let panel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    @objc private func togglePause() {
        store.togglePause()
    }

    @objc private func toggleAlerts() {
        store.alertsEnabled.toggle()
    }

    @objc private func togglePinned() {
        isPinned.toggle()
        panel?.level = isPinned ? .floating : .normal
    }

    @objc private func toggleClickThrough() {
        panel?.ignoresMouseEvents.toggle()
    }

    @objc private func setOpacity(_ sender: NSMenuItem) {
        panel?.alphaValue = sender.representedObject as? Double ?? 1
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

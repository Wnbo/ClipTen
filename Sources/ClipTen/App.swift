import AppKit
import ClipTenCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover = NSPopover()
    private let store = ClipboardStore()
    private let copyFeedback = CopyFeedback()
    private let navigation = HistoryNavigation()
    private var keyMonitor: Any?
    private var previousApplication: NSRunningApplication?
    private let loginItems = LoginItemManager()
    private var settingsWindow: NSWindow?
    private var imagePreview: ImagePreviewController?
    private var waitingForTermination = false
    private var layoutUpdateScheduled = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "拾贴")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "拾贴 · ClipTen"
            button.target = self
            button.action = #selector(statusItemClicked)
        }
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = false
        store.start()
        GlobalShortcut.shared.start { [weak self] in
            guard NSApp.modalWindow == nil else { return }
            self?.togglePopover(keyboard: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        GlobalShortcut.shared.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        store.poll(refreshPermissions: true)
    }

    private func popoverSize(for button: NSStatusBarButton) -> NSSize {
        let noticesHeight: CGFloat = (store.notice == nil ? 0 : 60) + (store.permissionNotice == nil ? 0 : 80)
            + (store.diskError == nil ? 0 : 40)
        let availableHeight = max(180, (button.window?.screen?.visibleFrame.height ?? 800) - 32)
        return PopoverGeometry.contentSize(recordCount: store.history.records.count,
                                           noticeHeight: noticesHeight, availableHeight: availableHeight)
    }

    private func historyView() -> HistoryView {
        HistoryView(store: store, copyFeedback: copyFeedback, navigation: navigation,
            openSettings: { [weak self] in self?.showSettings() },
            preview: { [weak self] in self?.showImagePreview($0) },
            layoutDidChange: { [weak self] in self?.schedulePopoverResize() }) { [weak self] record in
            guard let self else { return }
            self.copyFeedback.cancel()
            if self.store.restore(record) {
                self.copyFeedback.copied(record.id) { [weak self] in
                    self?.closeAndReturn()
                }
            }
        }
    }

    func popoverWillClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        copyFeedback.cancel()
        store.cancelDeletion()
    }

    private func closeAndReturn() {
        guard popover.isShown else { return }
        let previous = previousApplication
        // A live resize may have enabled animations since the panel opened.
        popover.animates = false
        popover.performClose(nil)
        previous?.activate(options: [])
    }

    func popoverDidShow(_ notification: Notification) {
        // The window is now attached and visible; the earlier show request can
        // precede this point when activating the accessory app from another app.
        popover.contentViewController?.view.window?.makeKey()
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.popover.contentViewController?.view.window,
                  window.isKeyWindow, event.window === window,
                  let key = HistoryKey(code: event.keyCode, modifiers: event.modifierFlags) else { return event }
            self.navigation.handle(key, repeated: event.isARepeat, store: self.store,
                                   copyFeedback: self.copyFeedback, closeAndReturn: self.closeAndReturn)
            return nil
        }
    }

    private func preparePopover(for button: NSStatusBarButton) {
        copyFeedback.cancel()
        popover.animates = false
        let size = popoverSize(for: button)
        let controller = NSHostingController(rootView: historyView())
        // The native popover is the sole owner of height. SwiftUI fills its
        // container instead of retaining a second, fixed height after deletion.
        controller.sizingOptions = []
        controller.view.autoresizingMask = [.width, .height]
        controller.view.setFrameSize(size)
        controller.view.layoutSubtreeIfNeeded()
        popover.contentViewController = controller
        popover.contentSize = size
    }

    private func schedulePopoverResize() {
        guard popover.isShown, !layoutUpdateScheduled else { return }
        layoutUpdateScheduled = true
        // Wait until the current SwiftUI update completes, and coalesce changes.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.layoutUpdateScheduled = false
            self.resizePopover()
        }
    }

    private func resizePopover() {
        guard popover.isShown, let button = statusItem.button, button.window != nil else { return }
        let size = popoverSize(for: button)
        guard size != popover.contentSize else { return }
        // Resize the existing window in place. AppKit animates contentSize and
        // keeps its positioning view attached. No close/re-show or frame edits.
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.contentSize = size
    }

    private func showImagePreview(_ record: ClipRecord) {
        guard let controller = ImagePreviewController(record: record, copy: { [weak self] in
            self?.store.restore(record) ?? false
        }) else { return }
        imagePreview?.close()
        imagePreview = controller
        controller.onClose = { [weak self] in self?.imagePreview = nil }
        popover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func showSettings() {
        popover.performClose(nil)
        loginItems.refresh()
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "拾贴设置"
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: SettingsView(
                store: store, loginItems: loginItems, shortcut: GlobalShortcut.shared))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !store.isChangingStorage else { return .terminateCancel }
        guard !waitingForTermination else { return .terminateLater }
        waitingForTermination = true
        Task {
            var canQuit = await store.prepareToQuit()
            if !canQuit {
                let alert = NSAlert()
                alert.messageText = "最新历史尚未保存"
                alert.informativeText = store.diskError ?? "请等待设置保存完成后重试。"
                alert.addButton(withTitle: "取消退出")
                alert.addButton(withTitle: "仍然退出")
                canQuit = alert.runModal() == .alertSecondButtonReturn
            }
            waitingForTermination = false
            sender.reply(toApplicationShouldTerminate: canQuit)
        }
        return .terminateLater
    }

    @objc private func statusItemClicked() {
        togglePopover(keyboard: false)
    }

    private func togglePopover(keyboard: Bool) {
        if popover.isShown {
            if keyboard { closeAndReturn() } else { popover.performClose(nil) }
            return
        }
        guard let button = statusItem.button, button.window != nil else { return }
        previousApplication = NSWorkspace.shared.frontmostApplication
        store.poll(refreshPermissions: true)
        navigation.open(first: store.history.records.first?.id, keyboard: keyboard, pointer: NSEvent.mouseLocation)
        preparePopover(for: button)
        NSApp.activate(ignoringOtherApps: true)
        let bottomEdge: NSRectEdge = button.isFlipped ? .maxY : .minY
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: bottomEdge)
        popover.contentViewController?.view.window?.makeKey()
    }
}

@main
struct ClipTenApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

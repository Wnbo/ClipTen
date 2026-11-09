import AppKit
import SwiftUI
import Testing
@testable import ClipTen

@MainActor
struct NativeActionAreaTests {
    @Test func nativeCopyActionIsAvailableOnFirstClickAndHonorsDisabledState() {
        _ = NSApplication.shared
        let button = ClickThroughButton(frame: NSRect(x: 0, y: 0, width: 220, height: 72))
        var copies = 0
        button.onAction = { copies += 1 }
        #expect(button.acceptsFirstMouse(for: nil))
        #expect(!button.mouseDownCanMoveWindow)
        button.performClick(nil)
        #expect(copies == 1)
        button.isEnabled = false
        #expect(!button.acceptsFirstMouse(for: nil))
        button.performClick(nil)
        #expect(copies == 1)
        button.isEnabled = true
        button.performClick(nil)
        #expect(copies == 2)
    }

    @Test func renderedLabelDoesNotInterceptNativeHitTarget() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 220, height: 72),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        let host = NSHostingView(rootView: NativeActionArea(
            accessibilityLabel: "Copy test", help: "Copy", action: {}) {
                Text("Copy test").frame(width: 220, height: 72)
            })
        host.frame = NSRect(x: 0, y: 0, width: 220, height: 72)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Inspect the real hosted view hierarchy without opening a desktop window.
        for point in [NSPoint(x: 2, y: 2), NSPoint(x: 110, y: 36), NSPoint(x: 218, y: 70)] {
            let hit = host.hitTest(point)
            let button = try #require(hit as? ClickThroughButton)
            #expect(button.acceptsFirstMouse(for: nil))
            #expect(button.accessibilityLabel() == "Copy test")
        }
    }
}

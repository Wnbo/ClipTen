import AppKit
import SwiftUI

/// SwiftUI renders the label; one stable AppKit control owns mouse tracking.
/// This avoids letting label animations participate in the click gesture.
struct NativeActionArea<Label: View>: View {
    let accessibilityLabel: String
    let help: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                NativeActionControl(accessibilityLabel: accessibilityLabel, help: help, action: action)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
    }
}

private struct NativeActionControl: NSViewRepresentable {
    let accessibilityLabel: String
    let help: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    func makeNSView(context: Context) -> ClickThroughButton {
        ClickThroughButton(frame: .zero)
    }

    func updateNSView(_ button: ClickThroughButton, context: Context) {
        button.onAction = action
        button.isEnabled = isEnabled
        button.setAccessibilityLabel(accessibilityLabel)
        button.setAccessibilityHelp(help)
        button.toolTip = help
    }
}

final class ClickThroughButton: NSButton {
    var onAction: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
        target = self
        action = #selector(invokeAction)
        // Fire on release, retaining normal drag-out cancellation semantics.
        sendAction(on: [.leftMouseUp])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { isEnabled }
    override var mouseDownCanMoveWindow: Bool { false }

    // The SwiftUI label beneath this control draws content and success feedback.
    override func draw(_ dirtyRect: NSRect) {}

    @objc private func invokeAction() {
        guard isEnabled else { return }
        onAction?()
    }
}

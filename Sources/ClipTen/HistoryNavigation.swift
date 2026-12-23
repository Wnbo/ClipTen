import AppKit
import Carbon.HIToolbox
import Combine

enum HistoryKey: Equatable {
    case up, down, confirm, cancel

    init?(code: UInt16, modifiers: NSEvent.ModifierFlags) {
        guard modifiers.isDisjoint(with: [.command, .control, .option, .shift]) else { return nil }
        switch Int(code) {
        case kVK_UpArrow: self = .up
        case kVK_DownArrow: self = .down
        case kVK_Return, kVK_ANSI_KeypadEnter: self = .confirm
        case kVK_Escape: self = .cancel
        default: return nil
        }
    }
}

@MainActor
final class HistoryNavigation: ObservableObject {
    enum Highlight: Equatable {
        case keyboard(UUID?)
        case mouse(UUID?)
    }

    @Published private(set) var highlight: Highlight = .mouse(nil)
    private var pointerAtSelection: NSPoint = .zero

    var selectedID: UUID? {
        switch highlight {
        case .keyboard(let id), .mouse(let id): return id
        }
    }

    var keyboardID: UUID? {
        if case .keyboard(let id) = highlight { return id }
        return nil
    }

    func open(first: UUID?, keyboard: Bool, pointer: NSPoint) {
        pointerAtSelection = pointer
        highlight = keyboard ? .keyboard(first) : .mouse(nil)
    }

    func updateRecords(_ ids: [UUID]) {
        if let selectedID, ids.contains(selectedID) { return }
        if case .keyboard = highlight {
            highlight = .keyboard(ids.first)
        } else if selectedID != nil {
            highlight = .mouse(nil)
        }
    }

    func handle(_ key: HistoryKey, repeated: Bool, store: ClipboardStore,
                copyFeedback: CopyFeedback, closeAndReturn: () -> Void) {
        if store.pendingDeletion != nil {
            if key == .cancel { store.cancelDeletion() }
            return
        }
        switch key {
        case .up, .down:
            copyFeedback.cancel()
            move(down: key == .down, ids: store.history.records.map(\.id), pointer: NSEvent.mouseLocation)
        case .confirm:
            guard !repeated, let id = selectedID,
                  let record = store.history.records.first(where: { $0.id == id }) else { return }
            copyFeedback.cancel()
            if store.restore(record) { closeAndReturn() }
        case .cancel:
            if !repeated { closeAndReturn() }
        }
    }

    func move(down: Bool, ids: [UUID], pointer: NSPoint) {
        guard !ids.isEmpty else { return }
        pointerAtSelection = pointer
        if let index = ids.firstIndex(where: { $0 == selectedID }) {
            highlight = .keyboard(ids[(index + (down ? 1 : -1) + ids.count) % ids.count])
        } else {
            highlight = .keyboard(down ? ids.first : ids.last)
        }
    }

    func hover(_ id: UUID, inside: Bool, pointer: NSPoint) {
        if inside {
            // Showing or scrolling the panel can move a row under a stationary cursor.
            if case .keyboard = highlight, pointer == pointerAtSelection { return }
            if highlight != .mouse(id) { highlight = .mouse(id) }
        } else if highlight == .mouse(id) {
            highlight = .mouse(nil)
        }
    }
}

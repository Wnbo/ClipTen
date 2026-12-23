import AppKit
import Carbon.HIToolbox
import Testing
@testable import ClipTen

@MainActor
struct HistoryNavigationTests {
    private let ids = (0..<10).map { _ in UUID() }
    private let navigation = HistoryNavigation()

    @Test func openingResetsSelectionAndArrowsWrap() {
        navigation.open(first: ids.first, keyboard: true, pointer: .zero)
        #expect(navigation.keyboardID == ids.first)
        navigation.move(down: false, ids: ids, pointer: .zero)
        #expect(navigation.keyboardID == ids.last)
        navigation.move(down: true, ids: ids, pointer: .zero)
        #expect(navigation.keyboardID == ids.first)
        navigation.move(down: true, ids: ids, pointer: .zero)
        #expect(navigation.keyboardID == ids[1])
        navigation.open(first: ids.first, keyboard: true, pointer: .zero)
        #expect(navigation.keyboardID == ids.first)
    }

    @Test func emptyLoadingAndChangingHistory() {
        navigation.open(first: nil, keyboard: true, pointer: .zero)
        navigation.move(down: true, ids: [], pointer: .zero)
        #expect(navigation.selectedID == nil)
        navigation.updateRecords([ids[0]])
        navigation.move(down: false, ids: [ids[0]], pointer: .zero)
        #expect(navigation.keyboardID == ids[0])
        navigation.updateRecords([ids[1], ids[0]])
        #expect(navigation.keyboardID == ids[0])
        navigation.updateRecords([ids[1]])
        #expect(navigation.keyboardID == ids[1])
        navigation.updateRecords([])
        #expect(navigation.selectedID == nil)
    }

    @Test func stationaryPointerDoesNotStealSelectionOnOpenOrScroll() {
        navigation.open(first: ids.first, keyboard: true, pointer: .zero)
        navigation.hover(ids[4], inside: true, pointer: .zero)
        #expect(navigation.keyboardID == ids.first)
        let moved = NSPoint(x: 10, y: 20)
        navigation.hover(ids[4], inside: true, pointer: moved)
        #expect(navigation.highlight == .mouse(ids[4]))
        navigation.move(down: true, ids: ids, pointer: moved)
        navigation.hover(ids[4], inside: false, pointer: moved)
        navigation.hover(ids[6], inside: true, pointer: moved)
        #expect(navigation.keyboardID == ids[5])
    }

    @Test func mouseOpeningStartsWithoutKeyboardHighlight() {
        navigation.open(first: ids.first, keyboard: false, pointer: .zero)
        #expect(navigation.selectedID == nil)
        navigation.hover(ids[2], inside: true, pointer: .zero)
        #expect(navigation.highlight == .mouse(ids[2]))
        navigation.hover(ids[2], inside: false, pointer: .zero)
        #expect(navigation.selectedID == nil)
        navigation.move(down: false, ids: ids, pointer: .zero)
        #expect(navigation.keyboardID == ids.last)
    }

    @Test func onlyUnmodifiedNavigationKeysAreHandled() {
        #expect(HistoryKey(code: UInt16(kVK_UpArrow), modifiers: [.function, .numericPad]) == .up)
        #expect(HistoryKey(code: UInt16(kVK_DownArrow), modifiers: []) == .down)
        #expect(HistoryKey(code: UInt16(kVK_Return), modifiers: [.capsLock]) == .confirm)
        #expect(HistoryKey(code: UInt16(kVK_ANSI_KeypadEnter), modifiers: [.numericPad]) == .confirm)
        #expect(HistoryKey(code: UInt16(kVK_Escape), modifiers: []) == .cancel)
        #expect(HistoryKey(code: UInt16(kVK_ANSI_V), modifiers: []) == nil)
        for modifier: NSEvent.ModifierFlags in [.command, .control, .shift, .option] {
            #expect(HistoryKey(code: UInt16(kVK_Return), modifiers: modifier) == nil)
        }
    }
}

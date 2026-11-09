import Foundation
import Testing
@testable import ClipTen

@MainActor
struct CopyFeedbackTests {
    @Test func lastCopyWinsAndCompletesOnlyOnce() async throws {
        let feedback = CopyFeedback(delay: { try await Task.sleep(for: .milliseconds(10)) })
        var completed: [UUID] = []
        let first = UUID()
        let second = UUID()
        feedback.copied(first) { completed.append(first) }
        feedback.copied(second) { completed.append(second) }
        #expect(feedback.recordID == second)
        try await Task.sleep(for: .milliseconds(100))
        #expect(completed == [second])
        #expect(feedback.recordID == second)
    }

    @Test func closingOrAnotherActionCancelsPendingCompletion() async throws {
        let feedback = CopyFeedback(delay: { try await Task.sleep(for: .milliseconds(10)) })
        var didComplete = false
        feedback.copied(UUID()) { didComplete = true }
        feedback.cancel()
        #expect(feedback.recordID == nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!didComplete)
    }

    @Test func sameRecordClickRestartsFeedback() async throws {
        let feedback = CopyFeedback(delay: { try await Task.sleep(for: .milliseconds(10)) })
        let id = UUID()
        var completions = 0
        feedback.copied(id) { completions += 1 }
        feedback.copied(id) { completions += 1 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(completions == 1)
        #expect(feedback.recordID == id)
    }
}

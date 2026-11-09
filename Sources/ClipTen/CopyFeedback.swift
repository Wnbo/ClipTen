import Foundation
import Combine

/// Transient panel state, separate from clipboard history and persistence.
@MainActor
final class CopyFeedback: ObservableObject {
    @Published private(set) var recordID: UUID?
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let delay: @MainActor () async throws -> Void

    init(delay: @escaping @MainActor () async throws -> Void = {
        try await Task.sleep(for: .milliseconds(600))
    }) {
        self.delay = delay
    }

    func copied(_ id: UUID, completion: @escaping @MainActor () -> Void) {
        cancel()
        recordID = id
        let token = generation
        let delay = self.delay
        task = Task { [weak self] in
            do { try await delay() } catch { return }
            guard !Task.isCancelled, let self, self.generation == token else { return }
            self.task = nil
            // Keep success visible until the panel closes, avoiding an end flash.
            completion()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        generation = UUID()
        if recordID != nil { recordID = nil }
    }
}

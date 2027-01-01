import Foundation

/// Runs work off the main actor as a part of the task that asks for it. Unlike a detached task it ends when that one is
/// cancelled, so nobody waits for what is no longer wanted.
@concurrent nonisolated func inBackground<Value: Sendable>(_ work: @Sendable () async throws -> Value) async rethrows -> Value {
    try await work()
}

/// Work that runs one after the other, and can be ended as a whole.
@MainActor
final class WorkLine {
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var last: Task<Void, Never>?

    func add(_ work: @escaping @MainActor () async -> Void) {
        let (id, former) = (UUID(), last)
        let task = Task {
            await former?.value
            if !Task.isCancelled { await work() }
            tasks[id] = nil
        }
        tasks[id] = task
        last = task
    }

    func cancel() { for task in tasks.values { task.cancel() } }

    /// Returns once everything that was added has ended.
    func finish() async { while !tasks.isEmpty { await last?.value } }

    func stop() async {
        cancel()
        await finish()
    }
}

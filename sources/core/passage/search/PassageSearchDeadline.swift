import Foundation

/// All downloads in one draw share the same instant, including multi-file fallback searches.
nonisolated struct PassageSearchDeadline: Sendable {
    let hasExpired: @Sendable () -> Bool
    let waitUntilExpiry: @Sendable () async throws -> Void

    /// Starts one continuous countdown for the entire search.
    static func after(_ duration: Duration) -> Self {
        let end = ContinuousClock.now + duration
        return Self(
            hasExpired: { ContinuousClock.now >= end },
            waitUntilExpiry: { try await Task.sleep(until: end, clock: .continuous) })
    }

    /// Cancels an in-flight request when the budget expires. Caller cancellation stays distinct.
    ///
    /// - Parameter request: A single cancellable request to the source.
    /// - Returns: Its result if it finished before the deadline.
    /// - Throws: A timeout, cancellation, or the request's own error.
    func perform<Result: Sendable>(
        _ request: @escaping @Sendable () async throws -> Result
    ) async throws -> Result {
        try await withThrowingTaskGroup(of: Result.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                try Task.checkCancellation()
                guard !hasExpired() else { throw URLError(.timedOut) }
                let result = try await request()
                guard !hasExpired() else { throw URLError(.timedOut) }
                return result
            }
            group.addTask {
                try await waitUntilExpiry()
                throw URLError(.timedOut)
            }
            guard let first = try await group.next() else { throw CancellationError() }
            return first
        }
    }
}

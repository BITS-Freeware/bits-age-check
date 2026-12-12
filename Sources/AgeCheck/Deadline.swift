import Foundation

struct AgeCheckTimeout: Error {}

/// Races an Apple call against a deadline. Apple's eligibility property has hung on some OS builds (Apple Developer
/// Forums 807906, 809829), so every non-interactive call gets one. The loser is abandoned, not awaited, so a call that
/// ignores cancellation can't hold the app.
func withDeadline<T: Sendable>(
    seconds: Double,
    _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, any Error>) in
        let gate = ResumeOnce(continuation)
        let timer = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled { gate.resume(with: .failure(AgeCheckTimeout())) }
        }
        Task {
            let outcome: Result<T, any Error>
            do { outcome = .success(try await operation()) } catch { outcome = .failure(error) }
            if gate.resume(with: outcome) { timer.cancel() }
        }
    }
}

private final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, any Error>?

    init(_ continuation: CheckedContinuation<T, any Error>) { self.continuation = continuation }

    @discardableResult
    func resume(with result: Result<T, any Error>) -> Bool {
        let pending: CheckedContinuation<T, any Error>? = lock.withLock {
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(with: result)
        return pending != nil
    }
}

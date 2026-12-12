import Foundation

/// The only thing the package ever stores: which rule ran, whether it restricted the person, and when.
/// No age, range, category, or source.
public struct AgeCheckRecord: Sendable, Equatable, Codable {
    public let rule: AgeRule
    public let restricted: Bool
    public let checkedAt: Date

    public init(rule: AgeRule, restricted: Bool, checkedAt: Date) {
        self.rule = rule
        self.restricted = restricted
        self.checkedAt = checkedAt
    }
}

/// Where the record lives. The app may supply its own (for example an App Group suite shared with a widget).
public protocol AgeCheckStore: Sendable {
    func load() -> AgeCheckRecord?
    func save(_ record: AgeCheckRecord)
    func clear()
}

/// A store for tests and previews.
public final class InMemoryAgeCheckStore: AgeCheckStore, @unchecked Sendable {
    private let lock = NSLock()
    private var record: AgeCheckRecord?

    public init(_ record: AgeCheckRecord? = nil) { self.record = record }

    public func load() -> AgeCheckRecord? { lock.withLock { record } }
    public func save(_ record: AgeCheckRecord) { lock.withLock { self.record = record } }
    public func clear() { lock.withLock { record = nil } }
}

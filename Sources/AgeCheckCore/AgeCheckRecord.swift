import Foundation

/// The only thing the package ever stores: which rule ran, whether it restricted the person, when, how long the answer
/// holds, and whether a new legal requirement should end it early. No age, range, category, or source.
public struct AgeCheckRecord: Sendable, Equatable, Codable {
    public let rule: AgeRule
    public let restricted: Bool
    public let checkedAt: Date
    /// How long the record answers before Apple is asked again.
    public let recheckInterval: TimeInterval
    /// True for a decline stored where Apple said no check was required: if a check becomes required, ask again.
    public let reaskIfRequired: Bool

    public init(
        rule: AgeRule,
        restricted: Bool,
        checkedAt: Date,
        recheckInterval: TimeInterval = AgeCheckPolicy.recheckInterval,
        reaskIfRequired: Bool = false
    ) {
        self.rule = rule
        self.restricted = restricted
        self.checkedAt = checkedAt
        self.recheckInterval = recheckInterval
        self.reaskIfRequired = reaskIfRequired
    }

    private enum CodingKeys: String, CodingKey {
        case rule, restricted, checkedAt, recheckInterval, reaskIfRequired
    }

    /// Records written by 0.1.0 have only the first three keys: they were made where a check was required and hold for
    /// a year.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rule = try container.decode(AgeRule.self, forKey: .rule)
        restricted = try container.decode(Bool.self, forKey: .restricted)
        checkedAt = try container.decode(Date.self, forKey: .checkedAt)
        recheckInterval = try container.decodeIfPresent(TimeInterval.self, forKey: .recheckInterval)
            ?? AgeCheckPolicy.recheckInterval
        reaskIfRequired = try container.decodeIfPresent(Bool.self, forKey: .reaskIfRequired) ?? false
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

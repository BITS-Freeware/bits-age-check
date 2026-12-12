import Foundation

/// The default store: one small JSON value in UserDefaults holding the rule, a yes-or-no result, and the date.
/// Pass an App Group suite to share it with extensions.
public final class UserDefaultsAgeCheckStore: AgeCheckStore, @unchecked Sendable {
    public static let defaultKey = "com.bristleconeit.age-check.record"

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = UserDefaultsAgeCheckStore.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> AgeCheckRecord? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(AgeCheckRecord.self, from: data)
    }

    public func save(_ record: AgeCheckRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: key)
    }

    public func clear() { defaults.removeObject(forKey: key) }
}

/// The app's own rule, supplied when it adopts the package.
public enum AgeRule: String, Sendable, CaseIterable, Codable {
    /// No age limit: most apps. The check still runs where the law requires it, and the app gets full access back.
    case none
    /// Block everyone under 18 (Jigger).
    case blockUnder18
    /// Turn off sign-in, sync, and anything else that sends data to our servers for anyone under 13
    /// (apps with server features).
    case serverFeaturesOffUnder13

    /// Whether this rule restricts a person in `category`.
    public func restricts(_ category: AgeCategory) -> Bool {
        switch self {
        case .none: false
        case .blockUnder18: category < .adult
        case .serverFeaturesOffUnder13: category == .under13
        }
    }

    /// What a restriction means under this rule.
    public var restrictedAccess: AgeAccess {
        switch self {
        case .none: .full
        case .blockUnder18: .blocked
        case .serverFeaturesOffUnder13: .serverFeaturesOff
        }
    }
}

/// What the app should allow.
public enum AgeAccess: String, Sendable, Equatable, Codable {
    /// Everything.
    case full
    /// Everything that stays on the device. No sign-in, sync, upload, or other server feature.
    case serverFeaturesOff
    /// Nothing: show the app's "not available" screen.
    case blocked
}

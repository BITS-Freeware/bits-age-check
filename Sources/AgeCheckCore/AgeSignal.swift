/// What Apple shared about the person. Held in memory only: it is deliberately not Codable, not CustomStringConvertible,
/// and never written anywhere.
public struct AgeSignal: Sendable, Equatable {
    /// How the age range was set.
    public enum Source: Sendable, Equatable {
        /// The person set it themselves.
        case selfDeclared
        /// A parent, guardian, or Family Organizer set it.
        case parent
        /// Apple confirmed it (iOS 26.5 `confirmed`, or the 26.2 to 26.4 payment, ID, or other-method cases).
        case confirmed
        /// A parent set it and Apple confirmed it (the 26.2 to 26.4 guardian payment, ID, or other-method cases).
        case parentConfirmed
        /// A value this version of the package doesn't know.
        case unknown
    }

    public let category: AgeCategory
    public let source: Source
    /// Whether the system limits communication features for this minor (Apple's `communicationLimits`).
    public let communicationLimits: Bool

    public init(category: AgeCategory, source: Source, communicationLimits: Bool) {
        self.category = category
        self.source = source
        self.communicationLimits = communicationLimits
    }

    /// True when a parent or guardian set the range. For a minor in a regulated region this is how Apple reports that
    /// the account sits in a Family Sharing group whose parent approves downloads; a parent who withdraws consent stops
    /// the app from launching at all (Apple's age assurance page), so a running app never sees "consent withdrawn".
    public var setByParent: Bool { source == .parent || source == .parentConfirmed }
}

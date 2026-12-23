/// Whether the check asks for the age range where Apple says no check is required. Off by default.
///
/// Apple says no check is required on every Mac today, so a Mac app that must ask (California, from January 1, 2027,
/// for apps in a covered application store) turns this on. Asking where no law requires it is itself restricted in
/// California, so an app sold only from its own site leaves it off unless told otherwise.
public enum AskWhereNotRequired: String, Sendable, CaseIterable, Codable {
    /// Ask only where Apple says a check is required.
    case never
    /// Also ask on a Mac: a Mac app, a Mac Catalyst app, or an iPhone or iPad app running on a Mac.
    case onMac
    /// Also ask on iPhone and iPad.
    case everywhere
}

/// Apple's answer to whether a check is required for this person.
public enum AgeCheckRequirement: String, Sendable, Equatable, Codable {
    case required
    case notRequired
    /// Apple's requirement question failed or timed out.
    case unknown
}

/// How a request went where Apple says no check is required, or couldn't say.
public enum UnrequiredAnswer: Sendable, Equatable {
    /// The person declined to share.
    case declined
    /// Apple's `notAvailable` error, which Apple documents as also meaning the person chose not to share.
    case notAvailable
    /// The request failed for another reason (network, account, or an unknown answer).
    case failed
}

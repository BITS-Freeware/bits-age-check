import Foundation

/// The result the app acts on.
public struct AgeDecision: Sendable, Equatable {
    public enum Reason: String, Sendable, Equatable {
        /// Apple says no age law applies to this person here, or the OS predates the API. Nothing was asked.
        case notRequired
        /// Apple shared the age range just now.
        case checked
        /// The person declined to share. Restricted where the check is required; full access where Apple says it isn't
        /// and the app asked anyway (`AskWhereNotRequired`).
        case declined
        /// The answer comes from the stored yes-or-no result of an earlier check (no new request to Apple).
        case stored
        /// Apple's service failed. See `AgeCheckPolicy.decide` for what that means for access.
        case unavailable
    }

    public let access: AgeAccess
    public let reason: Reason

    public init(access: AgeAccess, reason: Reason) {
        self.access = access
        self.reason = reason
    }
}

/// What came back from Apple, before the app's rule is applied.
public enum AgeCheckOutcome: Sendable, Equatable {
    /// Eligibility said no check is needed, or the OS has no API.
    case notRequired
    /// The eligibility question itself failed or timed out.
    case eligibilityUnavailable
    /// The check is required and the person shared.
    case shared(AgeSignal)
    /// The check is required and the person declined.
    case declined
    /// The check is required and the age request failed (Apple's `notAvailable` error included).
    case requestFailed
    /// Apple says no check is required, or couldn't say (`requirementKnown` false), the app asked anyway
    /// (`AskWhereNotRequired`), and the person didn't share.
    case askedWhereNotRequired(UnrequiredAnswer, requirementKnown: Bool)
}

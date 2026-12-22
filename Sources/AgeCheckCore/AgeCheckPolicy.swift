import Foundation

/// The pure rules of the check, kept apart from Apple's frameworks so they can be tested anywhere.
public enum AgeCheckPolicy {
    /// Ask Apple again no more than once a year (Alabama limits repeat requests).
    public static let recheckInterval: TimeInterval = 365 * 24 * 60 * 60

    /// Whether a stored record still answers for `rule` at `now`. A record made under another rule, a record dated in
    /// the future (clock changed), or one a year old or more does not.
    public static func storedRecordIsCurrent(_ record: AgeCheckRecord?, rule: AgeRule, now: Date) -> Bool {
        guard let record, record.rule == rule else { return false }
        let age = now.timeIntervalSince(record.checkedAt)
        return age >= 0 && age < recheckInterval
    }

    /// The decision a stored record gives.
    public static func decision(from record: AgeCheckRecord) -> AgeDecision {
        AgeDecision(access: record.restricted ? record.rule.restrictedAccess : .full, reason: .stored)
    }

    /// Applies the app's rule to what Apple answered.
    ///
    /// - A person who declines where the check is required is treated as restricted: the law requires the app to know.
    /// - A failed age request where the check is required is treated the same way for this launch, and nothing is stored,
    ///   so the next launch asks again.
    /// - A failed eligibility question gives full access for this launch and nothing is stored. Apple's eligibility call
    ///   has hung and misreported before (Apple Developer Forums 807906, 809829); blocking every adult everywhere when it
    ///   does would be worse than one launch without the check.
    /// - On a Mac, the package asks even where Apple says no check is required (Apple's eligibility answer is always
    ///   false on macOS, and California covers Macs). There, declining gives full access and is stored, so the Mac asks
    ///   again after a year; a failed request gives full access for this launch and stores nothing.
    public static func decide(rule: AgeRule, outcome: AgeCheckOutcome) -> AgeDecision {
        switch outcome {
        case .notRequired:
            AgeDecision(access: .full, reason: .notRequired)
        case .eligibilityUnavailable:
            AgeDecision(access: .full, reason: .unavailable)
        case .shared(let signal):
            AgeDecision(access: rule.restricts(signal.category) ? rule.restrictedAccess : .full, reason: .checked)
        case .declined:
            AgeDecision(access: rule.restrictedAccess, reason: .declined)
        case .requestFailed:
            AgeDecision(access: rule.restrictedAccess, reason: .unavailable)
        case .declinedWhereNotRequired:
            AgeDecision(access: .full, reason: .declined)
        case .requestFailedWhereNotRequired:
            AgeDecision(access: .full, reason: .unavailable)
        }
    }

    /// The record to store after `outcome`, or nil when nothing should be stored.
    public static func record(rule: AgeRule, outcome: AgeCheckOutcome, now: Date) -> AgeCheckRecord? {
        switch outcome {
        case .shared(let signal):
            AgeCheckRecord(rule: rule, restricted: rule.restricts(signal.category), checkedAt: now)
        case .declined:
            AgeCheckRecord(rule: rule, restricted: rule != .none, checkedAt: now)
        case .declinedWhereNotRequired:
            AgeCheckRecord(rule: rule, restricted: false, checkedAt: now)
        case .notRequired, .eligibilityUnavailable, .requestFailed, .requestFailedWhereNotRequired:
            nil
        }
    }
}

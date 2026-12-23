import Foundation

/// The pure rules of the check, kept apart from Apple's frameworks so they can be tested anywhere.
public enum AgeCheckPolicy {
    /// Ask Apple again no more than once a year (Alabama limits repeat requests).
    public static let recheckInterval: TimeInterval = 365 * 24 * 60 * 60
    /// Apple's `notAvailable` error where no check is required is treated as a decline, but asked again after 30 days.
    public static let notAvailableRecheckInterval: TimeInterval = 30 * 24 * 60 * 60

    /// Whether a stored record still answers for `rule` at `now`. A record made under another rule, a record dated in
    /// the future (clock changed), or one past its recheck interval does not.
    public static func storedRecordIsCurrent(_ record: AgeCheckRecord?, rule: AgeRule, now: Date) -> Bool {
        guard let record, record.rule == rule else { return false }
        let age = now.timeIntervalSince(record.checkedAt)
        return age >= 0 && age < record.recheckInterval
    }

    /// Whether a current record still answers once Apple's requirement for this launch is known. A decline stored where
    /// no check was required doesn't outlive a requirement that has since appeared.
    public static func storedRecordStands(_ record: AgeCheckRecord, requirement: AgeCheckRequirement) -> Bool {
        !(record.reaskIfRequired && requirement == .required)
    }

    /// Whether to ask for the age range at all.
    /// - Parameters:
    ///   - requirement: Apple's answer for this launch.
    ///   - setting: the app's `AskWhereNotRequired`.
    ///   - onMac: true for a Mac app, a Mac Catalyst app, or an iPhone or iPad app running on a Mac.
    ///   - storefrontCountry: the App Store country (ISO 3166-1 alpha-3), or nil when it can't be read.
    public static func shouldAsk(
        requirement: AgeCheckRequirement,
        setting: AskWhereNotRequired,
        onMac: Bool,
        storefrontCountry: String?
    ) -> Bool {
        if requirement == .required { return true }
        switch setting {
        case .never: return false
        case .onMac: guard onMac else { return false }
        case .everywhere: break
        }
        return storefrontCountry == nil || storefrontCountry == "USA"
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
    /// - Where Apple says no check is required, or couldn't say, and the app asked anyway (`AskWhereNotRequired`), not
    ///   sharing always gives full access. California makes an app request the signal and act on one it receives, not
    ///   restrict someone who declines.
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
        case .askedWhereNotRequired(.declined, _), .askedWhereNotRequired(.notAvailable, _):
            AgeDecision(access: .full, reason: .declined)
        case .askedWhereNotRequired(.failed, _):
            AgeDecision(access: .full, reason: .unavailable)
        }
    }

    /// The record to store after `outcome`, or nil when nothing should be stored.
    ///
    /// Where no check is required, a decline holds for a year and Apple's `notAvailable` for 30 days, and either ends
    /// early if a check becomes required. Where Apple couldn't say whether a check is required, nothing is stored.
    public static func record(rule: AgeRule, outcome: AgeCheckOutcome, now: Date) -> AgeCheckRecord? {
        switch outcome {
        case .shared(let signal):
            AgeCheckRecord(rule: rule, restricted: rule.restricts(signal.category), checkedAt: now)
        case .declined:
            AgeCheckRecord(rule: rule, restricted: rule != .none, checkedAt: now)
        case .askedWhereNotRequired(.declined, requirementKnown: true):
            AgeCheckRecord(rule: rule, restricted: false, checkedAt: now, reaskIfRequired: true)
        case .askedWhereNotRequired(.notAvailable, requirementKnown: true):
            AgeCheckRecord(
                rule: rule, restricted: false, checkedAt: now,
                recheckInterval: notAvailableRecheckInterval, reaskIfRequired: true
            )
        case .notRequired, .eligibilityUnavailable, .requestFailed, .askedWhereNotRequired:
            nil
        }
    }
}

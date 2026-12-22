#if canImport(UIKit) || canImport(AppKit)
import Foundation
#if canImport(DeclaredAgeRange)
import DeclaredAgeRange
#endif

/// The shared age check. Create one with the app's rule, call `run(from:)` at launch once a window is on screen,
/// and act on the returned `AgeDecision`. See README.md, "Adopting".
///
/// The age range Apple shares stays inside `run(from:)`: it is never stored, logged, or returned. Only the decision
/// and a yes-or-no record (`AgeCheckRecord`) leave it.
@MainActor
public final class AgeCheck {
    public let rule: AgeRule
    private let store: AgeCheckStore
    private let now: @Sendable () -> Date
    /// Seconds to wait for Apple's eligibility answer before giving up for this launch.
    public var eligibilityTimeout: Double = 10

    public init(
        rule: AgeRule,
        store: AgeCheckStore = UserDefaultsAgeCheckStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.rule = rule
        self.store = store
        self.now = now
    }

    /// Runs the check, or answers from the stored result when it is less than a year old.
    public func run(from anchor: AgeCheckAnchor) async -> AgeDecision {
        let stored = store.load()
        if AgeCheckPolicy.storedRecordIsCurrent(stored, rule: rule, now: now()), let stored {
            return AgeCheckPolicy.decision(from: stored)
        }
        let outcome = await askApple(from: anchor)
        if let record = AgeCheckPolicy.record(rule: rule, outcome: outcome, now: now()) {
            store.save(record)
        }
        return AgeCheckPolicy.decide(rule: rule, outcome: outcome)
    }

    /// Forgets the stored result so the next `run(from:)` asks Apple again. Call it when Apple reports a change, or from
    /// a "Share my age range again" control for someone who declined.
    public func forgetStoredResult() { store.clear() }

    // MARK: - Apple

    private func askApple(from anchor: AgeCheckAnchor) async -> AgeCheckOutcome {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.2, macOS 26.2, *) else { return .notRequired }
        // nil means Apple's eligibility question failed or timed out.
        let required: Bool?
        do {
            required = try await checkRequired()
        } catch {
            required = nil
        }
        // Apple's eligibility answer is always false on macOS, yet California covers Macs and direct downloads, so the
        // Mac asks every time and only the meaning of declining or failing depends on Apple's answer.
        if required != true && !Self.asksWhereNotRequired {
            return required == nil ? .eligibilityUnavailable : .notRequired
        }
        let mandatory = required == true
        do {
            let response = try await AgeRangeService.shared.requestAgeRange(
                ageGates: AgeCategory.ageGates.0, AgeCategory.ageGates.1, AgeCategory.ageGates.2,
                in: anchor
            )
            switch response {
            case .declinedSharing:
                return mandatory ? .declined : .declinedWhereNotRequired
            case .sharing(let range):
                guard let category = AgeCategory(lowerBound: range.lowerBound, upperBound: range.upperBound) else {
                    return mandatory ? .requestFailed : .requestFailedWhereNotRequired
                }
                return .shared(AgeSignal(
                    category: category,
                    source: Self.source(range.ageRangeDeclaration),
                    communicationLimits: range.activeParentalControls.contains(.communicationLimits)
                ))
            @unknown default:
                return mandatory ? .requestFailed : .requestFailedWhereNotRequired
            }
        } catch {
            return mandatory ? .requestFailed : .requestFailedWhereNotRequired
        }
        #else
        return .notRequired
        #endif
    }

    #if os(macOS)
    private static let asksWhereNotRequired = true
    #else
    private static let asksWhereNotRequired = false
    #endif

    #if canImport(DeclaredAgeRange)
    /// Apple decides which rules apply, never a list of states.
    @available(iOS 26.2, macOS 26.2, *)
    private func checkRequired() async throws -> Bool {
        if #available(iOS 26.4, macOS 26.4, *) {
            // RegulatoryFeature isn't Sendable in every SDK, so only a Bool leaves the closure.
            return try await withDeadline(seconds: eligibilityTimeout) {
                try await AgeRangeService.shared.requiredRegulatoryFeatures.contains(.declaredAgeRangeRequired)
            }
        }
        return try await withDeadline(seconds: eligibilityTimeout) {
            try await AgeRangeService.shared.isEligibleForAgeFeatures
        }
    }

    @available(iOS 26.2, macOS 26.2, *)
    private static func source(_ declaration: AgeRangeService.AgeRangeDeclaration?) -> AgeSignal.Source {
        guard let declaration else { return .unknown }
        if #available(iOS 26.5, macOS 26.5, *), declaration == .confirmed { return .confirmed }
        switch declaration {
        case .selfDeclared: return .selfDeclared
        case .guardianDeclared: return .parent
        case .paymentChecked, .governmentIDChecked, .checkedByOtherMethod: return .confirmed
        case .guardianPaymentChecked, .guardianGovernmentIDChecked, .guardianCheckedByOtherMethod: return .parentConfirmed
        default: return .unknown
        }
    }
    #endif
}
#endif

#if canImport(UIKit) || canImport(AppKit)
import Foundation
#if canImport(DeclaredAgeRange)
import DeclaredAgeRange
#endif
#if canImport(StoreKit)
import StoreKit
#endif

/// The shared age check. Create one with the app's rule, call `run(from:)` at launch once a window is on screen,
/// and act on the returned `AgeDecision`. See README.md, "Adopting".
///
/// The age range Apple shares stays inside `run(from:)`: it is never stored, logged, or returned. Only the decision
/// and a yes-or-no record (`AgeCheckRecord`) leave it.
@MainActor
public final class AgeCheck {
    public let rule: AgeRule
    /// Whether to ask where Apple says no check is required. Off by default; see `AskWhereNotRequired`.
    public let askWhereNotRequired: AskWhereNotRequired
    private let store: AgeCheckStore
    private let now: @Sendable () -> Date
    /// Seconds to wait for Apple's eligibility answer before giving up for this launch.
    public var eligibilityTimeout: Double = 10
    /// Seconds to wait for Apple's age request to show its sheet: first for the anchor to finish presenting or closing
    /// anything, then for the sheet to appear. If it doesn't, the request counts as failed, which isn't stored, so the
    /// app can call `run(from:)` again. Once the sheet is up there is no deadline.
    public var presentationTimeout: Double = 15

    public init(
        rule: AgeRule,
        askWhereNotRequired: AskWhereNotRequired = .never,
        store: AgeCheckStore = UserDefaultsAgeCheckStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.rule = rule
        self.askWhereNotRequired = askWhereNotRequired
        self.store = store
        self.now = now
    }

    /// Runs the check, or answers from the stored result while it is current (a year, or 30 days after Apple's
    /// `notAvailable` where no check is required).
    public func run(from anchor: AgeCheckAnchor) async -> AgeDecision {
        let stored = store.load()
        var requirement: AgeCheckRequirement?
        if AgeCheckPolicy.storedRecordIsCurrent(stored, rule: rule, now: now()), let stored {
            guard stored.reaskIfRequired else { return AgeCheckPolicy.decision(from: stored) }
            // Asking Apple whether a check is required shows nothing, so a stored decline is rechecked every launch.
            let current = await self.requirement()
            if AgeCheckPolicy.storedRecordStands(stored, requirement: current) {
                return AgeCheckPolicy.decision(from: stored)
            }
            requirement = current
        }
        let outcome = await askApple(from: anchor, knownRequirement: requirement)
        if let record = AgeCheckPolicy.record(rule: rule, outcome: outcome, now: now()) {
            store.save(record)
        }
        return AgeCheckPolicy.decide(rule: rule, outcome: outcome)
    }

    /// Forgets the stored result so the next `run(from:)` asks Apple again. Call it when Apple reports a change, or from
    /// a "Share my age range again" control for someone who declined. Never prompt anyone to change their age.
    public func forgetStoredResult() { store.clear() }

    /// True for a Mac app, a Mac Catalyst app, or an iPhone or iPad app running on a Mac.
    static var runsOnMac: Bool {
        #if os(macOS) || targetEnvironment(macCatalyst)
        return true
        #else
        return ProcessInfo.processInfo.isiOSAppOnMac
        #endif
    }

    // MARK: - Apple

    /// Apple decides which rules apply, never a list of states. Before 26.2 Apple has no answer, which counts as none.
    private func requirement() async -> AgeCheckRequirement {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.2, macOS 26.2, *) else { return .notRequired }
        do {
            return try await checkRequired() ? .required : .notRequired
        } catch {
            return .unknown
        }
        #else
        return .notRequired
        #endif
    }

    /// The App Store country, or nil when it can't be read (for example outside the App Store).
    private static func storefrontCountry() async -> String? {
        #if canImport(StoreKit)
        return await Storefront.current?.countryCode
        #else
        return nil
        #endif
    }

    private func askApple(from anchor: AgeCheckAnchor, knownRequirement: AgeCheckRequirement?) async -> AgeCheckOutcome {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.0, macOS 26.0, *) else { return .notRequired }
        let requirement: AgeCheckRequirement
        if let knownRequirement {
            requirement = knownRequirement
        } else {
            requirement = await self.requirement()
        }
        if requirement != .required {
            let country = askWhereNotRequired == .never ? nil : await Self.storefrontCountry()
            guard AgeCheckPolicy.shouldAsk(
                requirement: requirement,
                setting: askWhereNotRequired,
                onMac: Self.runsOnMac,
                storefrontCountry: country
            ) else {
                return requirement == .unknown ? .eligibilityUnavailable : .notRequired
            }
        }
        let required = requirement == .required
        func notShared(_ answer: UnrequiredAnswer) -> AgeCheckOutcome {
            if required { return answer == .declined ? .declined : .requestFailed }
            return .askedWhereNotRequired(answer, requirementKnown: requirement != .unknown)
        }
        let presenter = await Presentation.settledAnchor(from: anchor, timeout: presentationTimeout)
        return await Presentation.whenPresented(from: anchor, timeout: presentationTimeout, abandoned: notShared(.failed)) {
            await Self.requestAgeRange(from: presenter, notShared: notShared)
        }
        #else
        return .notRequired
        #endif
    }

    #if canImport(DeclaredAgeRange)
    @available(iOS 26.0, macOS 26.0, *)
    private static func requestAgeRange(
        from anchor: AgeCheckAnchor,
        notShared: (UnrequiredAnswer) -> AgeCheckOutcome
    ) async -> AgeCheckOutcome {
        do {
            let response = try await AgeRangeService.shared.requestAgeRange(
                ageGates: AgeCategory.ageGates.0, AgeCategory.ageGates.1, AgeCategory.ageGates.2,
                in: anchor
            )
            switch response {
            case .declinedSharing:
                return notShared(.declined)
            case .sharing(let range):
                guard let category = AgeCategory(lowerBound: range.lowerBound, upperBound: range.upperBound) else {
                    return notShared(.failed)
                }
                let source: AgeSignal.Source
                if #available(iOS 26.2, macOS 26.2, *) {
                    source = Self.source(range.ageRangeDeclaration)
                } else {
                    source = .unknown
                }
                return .shared(AgeSignal(
                    category: category,
                    source: source,
                    communicationLimits: range.activeParentalControls.contains(.communicationLimits)
                ))
            @unknown default:
                return notShared(.failed)
            }
        } catch AgeRangeService.Error.notAvailable {
            return notShared(.notAvailable)
        } catch {
            return notShared(.failed)
        }
    }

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

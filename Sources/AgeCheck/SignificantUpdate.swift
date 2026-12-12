#if canImport(UIKit) || canImport(AppKit)
import Foundation
#if canImport(DeclaredAgeRange)
import DeclaredAgeRange
#endif
#if canImport(PermissionKit)
import PermissionKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Significant updates. The app's owner decides which releases count as significant (a change to the age rating always
/// does); the app then gates the new feature with a `SignificantUpdate` named for that release.
///
/// Flow: call `requirement()`. If it says `.parentalConsent`, keep the feature off, call `askParent(...)`, and turn the
/// feature on once `isApproved` is true (a parent may answer later: watch `parentResponses()` while the app runs).
/// If it says `.adultAcknowledgment`, call `showAcknowledgment(...)` once.
@MainActor
public final class SignificantUpdate {
    public enum Requirement: Sendable, Equatable {
        /// No law asks for anything: turn the feature on.
        case none
        /// A parent or guardian must approve before this person gets the feature.
        case parentalConsent
        /// An adult must acknowledge the change; the feature may be on.
        case adultAcknowledgment
        /// Apple's service didn't answer. Keep the feature off for a minor-gated release and try again next launch.
        case unavailable
    }

    /// A stable name for the release's change, such as "2.0-shared-lists". Not shown to anyone.
    public let id: String
    /// What changed, in plain words. Parents read this. Apple asks for specifics ("adds video calling"), not
    /// "improvements".
    public let description: String
    private let defaults: UserDefaults

    public init(id: String, description: String, defaults: UserDefaults = .standard) {
        self.id = id
        self.description = description
        self.defaults = defaults
    }

    private var approvedKey: String { "com.bristleconeit.age-check.update.\(id).approved" }
    private var questionKey: String { "com.bristleconeit.age-check.update.\(id).question" }

    /// True once a parent approved this update on this device. Stores a yes-or-no only.
    public var isApproved: Bool { defaults.bool(forKey: approvedKey) }

    /// What the law asks for this person and this update.
    public func requirement() async -> Requirement {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.4, macOS 26.4, *) else { return .none }
        do {
            // RegulatoryFeature isn't Sendable in every SDK, so only a Requirement leaves the closure.
            return try await withDeadline(seconds: 10) { () async throws -> Requirement in
                let features = try await AgeRangeService.shared.requiredRegulatoryFeatures
                if features.contains(.significantAppChangeRequiresParentalConsent) { return .parentalConsent }
                if features.contains(.significantAppChangeRequiresAdultNotification) { return .adultAcknowledgment }
                return .none
            }
        } catch {
            return .unavailable
        }
        #else
        return .none
        #endif
    }

    /// Asks the child to send the approval request to their parent. Returns once the request is sent; the parent's answer
    /// arrives later through `parentResponses()`. iPhone and iPad only: the macOS SDK has no significant-update question,
    /// and the laws that require parental consent cover phones and tablets.
    public func askParent(from anchor: AgeCheckAnchor) async throws {
        #if canImport(PermissionKit) && canImport(UIKit)
        guard #available(iOS 26.2, macOS 26.2, *) else { return }
        let question = PermissionQuestion(significantAppUpdateTopic: SignificantAppUpdateTopic(description: description))
        defaults.set(question.id.uuidString, forKey: questionKey)
        try await AskCenter.shared.ask(question, in: anchor)
        #endif
    }

    /// Listens for parents' answers and records approval of this update. Run it in a task for the app's lifetime.
    /// Returns true when this update was approved and the feature can turn on.
    public func parentResponses() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            #if canImport(PermissionKit)
            guard #available(iOS 26.2, macOS 26.2, *) else { continuation.finish(); return }
            let task = Task { @MainActor in
                for await response in AskCenter.shared.responses(for: SignificantAppUpdateTopic.self) {
                    guard response.question.id.uuidString == defaults.string(forKey: questionKey) else { continue }
                    let approved = response.choice.answer == .approval
                    if approved { defaults.set(true, forKey: approvedKey) }
                    continuation.yield(approved)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
            #else
            continuation.finish()
            #endif
        }
    }

    #if canImport(UIKit)
    /// Shows Apple's acknowledgment sheet to an adult where the law asks for it (iPhone and iPad, iOS 26.4 and later).
    public func showAcknowledgment(in scene: UIWindowScene) async throws {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.4, *) else { return }
        try await AgeRangeService.shared.showSignificantUpdateAcknowledgment(in: scene, updateDescription: description)
        #endif
    }
    #endif
}
#endif

import Foundation
#if canImport(StoreKit)
import StoreKit
#endif

/// For apps with server accounts. When a parent withdraws consent, Apple stops the app from launching and
/// sends the app's server a `RESCIND_CONSENT` App Store Server Notification whose `appData.signedAppTransactionInfo`
/// carries this install's app transaction ID. Send this ID to your server when the person signs in, so the server can
/// find and pause the account. See docs/RESCIND_CONSENT.md.
public enum AppAccountLink {
    /// The App Store's ID for this person's download of the app, or nil when it isn't available (for example a
    /// Developer ID build outside the App Store). Back-deployed by Apple to iOS 16 and macOS 13.
    public static func appTransactionID() async -> String? {
        #if canImport(StoreKit)
        guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else { return nil }
        return transaction.appTransactionID
        #else
        return nil
        #endif
    }
}

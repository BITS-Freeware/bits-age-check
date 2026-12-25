#if canImport(UIKit) || canImport(AppKit)
import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Where and whether Apple's age request can present.
///
/// UIKit presents nothing from a view controller while it, or a sheet above it, is being presented or dismissed, and
/// Apple's request then never returns: the app waits until its next launch. So the check waits for the anchor to
/// settle, asks from the topmost screen above it, and gives up with a failure the app can retry if Apple's sheet
/// doesn't appear within a deadline. While anything is up on screen there is no deadline, so the person can take
/// their time.
@MainActor
enum Presentation {
    /// Waits up to `timeout` seconds for nothing to be presenting or dismissing at or above the anchor, then returns the
    /// topmost screen to present from. After the timeout it returns that screen anyway, and the deadline in
    /// `whenPresented` catches a request that can't present.
    static func settledAnchor(from anchor: AgeCheckAnchor, timeout: Double) async -> AgeCheckAnchor {
        let deadline = Date().addingTimeInterval(timeout)
        while isBusy(anchor), Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return topmost(anchor)
    }

    /// Runs Apple's request, and returns `abandoned` instead once the screen has stayed as it was before the request for
    /// `timeout` seconds: Apple's sheet never appeared, or it was closed and the request still didn't return. The
    /// abandoned request isn't awaited, so a request that never returns can't hold the app.
    static func whenPresented<T: Sendable>(
        from anchor: AgeCheckAnchor,
        timeout: Double,
        abandoned: T,
        _ request: @escaping @MainActor () async -> T
    ) async -> T {
        let before = Screen(anchor)
        return await withCheckedContinuation { (continuation: CheckedContinuation<T, Never>) in
            let gate = MainActorResumeOnce(continuation)
            Task { @MainActor in
                gate.resume(with: await request())
            }
            Task { @MainActor in
                // The deadline runs only while the screen looks as it did before the request. While anything is up
                // (Apple's sheet, or a sheet of the app's own) there is none, and it starts again once that is gone.
                var deadline = Date().addingTimeInterval(timeout)
                while !gate.isResumed {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if Screen(anchor) != before {
                        deadline = Date().addingTimeInterval(timeout)
                    } else if Date() >= deadline {
                        gate.resume(with: abandoned)
                    }
                }
            }
        }
    }

    #if canImport(UIKit)
    private static func topmost(_ anchor: UIViewController) -> UIViewController {
        var top = anchor
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    private static func isBusy(_ anchor: UIViewController) -> Bool {
        guard anchor.viewIfLoaded?.window != nil else { return true }
        var current: UIViewController? = anchor
        while let controller = current {
            if controller.isBeingPresented || controller.isBeingDismissed || controller.transitionCoordinator != nil {
                return true
            }
            current = controller.presentedViewController
        }
        return false
    }

    /// What is on screen at and above the anchor, enough to see Apple's sheet appear, in the app or out of it.
    private struct Screen: Equatable {
        let top: ObjectIdentifier
        let active: Bool

        @MainActor init(_ anchor: UIViewController) {
            top = ObjectIdentifier(topmost(anchor))
            active = UIApplication.shared.applicationState == .active
        }
    }
    #elseif canImport(AppKit)
    private static func topmost(_ anchor: NSWindow) -> NSWindow {
        var top = anchor
        while let sheet = top.attachedSheet { top = sheet }
        return top
    }

    private static func isBusy(_ anchor: NSWindow) -> Bool {
        !anchor.isVisible || anchor.attachedSheet != nil
    }

    /// What is on screen at and above the anchor, enough to see Apple's sheet appear, in the app or out of it.
    private struct Screen: Equatable {
        let top: ObjectIdentifier
        let key: ObjectIdentifier?
        let windows: Int
        let active: Bool

        @MainActor init(_ anchor: NSWindow) {
            top = ObjectIdentifier(topmost(anchor))
            key = NSApp.keyWindow.map(ObjectIdentifier.init)
            windows = NSApp.windows.count
            active = NSApp.isActive
        }
    }
    #endif
}

@MainActor
private final class MainActorResumeOnce<T: Sendable> {
    private var continuation: CheckedContinuation<T, Never>?

    init(_ continuation: CheckedContinuation<T, Never>) { self.continuation = continuation }

    var isResumed: Bool { continuation == nil }

    func resume(with value: T) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
#endif

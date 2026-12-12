#if canImport(UIKit)
import UIKit
/// What Apple's sheets present from: a view controller on iPhone and iPad.
public typealias AgeCheckAnchor = UIViewController
#elseif canImport(AppKit)
import AppKit
/// What Apple's sheets present from: a window on the Mac.
public typealias AgeCheckAnchor = NSWindow
#endif

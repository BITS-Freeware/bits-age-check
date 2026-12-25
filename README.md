# BITS Age Check

One shared check that Bristlecone IT Services iPhone, iPad, and Mac apps use to meet the state app store age laws (Texas since June 4, 2026; Alabama and California from January 1, 2027; Utah and Louisiana later). It asks Apple, never a list of states, so new states work when Apple turns them on.

## What It Does

1. On an OS without Apple's age API, it does nothing.
2. It asks Apple whether a check is required for this person (`requiredRegulatoryFeatures` on 26.4 and later, `isEligibleForAgeFeatures` on 26.2 and 26.3), with a 10-second deadline.
3. Where it is required, or where the app turned on `askWhereNotRequired` (below), it asks for the age range with gates 13, 16, and 18, and reads the category (under 13, 13 to 15, 16 to 17, 18 and over) and whether a parent set it.
4. It applies the app's rule and returns full access, server features off, or blocked.
5. It keeps nothing but the rule, a yes-or-no result, and the date. The age range is never written to disk, sent anywhere, or logged. It asks Apple again only after a year, or when the app calls `forgetStoredResult()`.

| What Apple answered | Rule `none` | Rule `serverFeaturesOffUnder13` | Rule `blockUnder18` |
| --- | --- | --- | --- |
| No check required here | Full | Full | Full |
| Under 13 | Full | Server features off | Blocked |
| 13 to 17 | Full | Full | Blocked |
| 18 and over | Full | Full | Full |
| Declined to share | Full | Server features off | Blocked |
| Age request failed (not stored; asks again next launch) | Full | Server features off | Blocked |
| Eligibility question failed (not stored; asks again next launch) | Full | Full | Full |

### Asking Where No Check Is Required

Apple says no check is required on every Mac today, but California's law (from January 1, 2027) covers apps in a covered application store on any device, Macs included, and also bars requesting an age signal where no law requires it. So asking anyway is a setting the app turns on, off by default:

```swift
let ageCheck = AgeCheck(rule: .serverFeaturesOffUnder13, askWhereNotRequired: .onMac)   // or .everywhere
```

- `.onMac` covers Mac apps, Mac Catalyst apps, and iPhone and iPad apps running on a Mac. `.everywhere` adds iPhone and iPad.
- It asks only when the App Store country is the United States, or when the country can't be read.
- It runs on macOS and iOS 26.0 and later. Before 26.2 Apple can't say whether a check is required, which counts as none.
- If Apple's requirement question fails, it still asks.
- Where Apple says no check is required, sharing applies the app's rule as usual, and not sharing always gives full access:

| What happened | Access | Stored |
| --- | --- | --- |
| Declined | Full | Yes; asks again after a year |
| Apple's `notAvailable` error (Apple says it can mean the person chose not to share) | Full | Yes; asks again after 30 days |
| Request failed for another reason | Full | No; asks again next launch |
| Declined or failed after Apple's requirement question failed | Full | No; asks again next launch |

A stored decline doesn't outlive a new requirement: each launch it asks Apple, without showing anything, whether a check is now required, and if so asks for the age range again. Where Apple says a check is required, the first table applies.

## Requirements

- Xcode 26.5 or later (iOS, iPadOS, and macOS 26.5 SDKs), so the 26.5 `confirmed` value is handled.
- The app runs on iOS 17 or macOS 14 or later. The check itself runs on 26.2 and later (26.0 and later with `askWhereNotRequired`); earlier systems get full access.
- The **Declared Age Range** capability on the app target (entitlement `com.apple.developer.declared-age-range`). The App ID needs the same capability in the Apple Developer portal.

## Adopting

Add the package (Xcode: File, Add Package Dependencies), link the `AgeCheck` product, and turn on the Declared Age Range capability. At launch, once a window is on screen, create one `AgeCheck` with your app's rule and run it from the frontmost view controller (iPhone and iPad) or the key window (Mac). If the window is busy, for example while a sheet is closing, the check waits for it, and if Apple's sheet still doesn't appear within `presentationTimeout` (15 seconds), the request counts as failed, so you can run it again. Act on `decision.access`: `.full` changes nothing, `.serverFeaturesOff` hides sign-in, sync, and anything else that talks to our servers, and `.blocked` shows a "not available" screen. Apps with server accounts also send `await AppAccountLink.appTransactionID()` at sign-in and handle `RESCIND_CONSENT` on the server ([docs/RESCIND_CONSENT.md](docs/RESCIND_CONSENT.md)). When a release counts as significant under the age laws, gate the new feature with `SignificantUpdate`.

```swift
import AgeCheck

let ageCheck = AgeCheck(rule: .serverFeaturesOffUnder13)
let decision = await ageCheck.run(from: rootViewController)   // NSWindow on the Mac
model.serverFeaturesEnabled = decision.access == .full
```

```swift
let update = SignificantUpdate(id: "2.0-shared-lists", description: "This update adds shared lists that sync with family members.")
switch await update.requirement() {
case .none: sharedLists.enabled = true
case .adultAcknowledgment: try? await update.showAcknowledgment(in: windowScene); sharedLists.enabled = true
case .parentalConsent:
    sharedLists.enabled = update.isApproved
    if !update.isApproved { try? await update.askParent(from: rootViewController) }
case .unavailable:
    sharedLists.enabled = update.isApproved   // Apple's service failed: keep the feature off and try again next launch
}
// For the app's lifetime:
Task { for await approved in update.parentResponses() where approved { sharedLists.enabled = true } }
```

## Testing

`swift test` runs the decision logic anywhere, Linux included. On a device in Developer Mode, Settings, then Developer, then Sandbox Apple Account, then Manage, then Age Assurance picks each age range and significant-change answer (Apple's "Testing age assurance in sandbox").

## License

MIT. See [LICENSE](LICENSE).

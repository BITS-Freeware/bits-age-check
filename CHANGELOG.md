# Changelog

## 0.3.0 (unreleased)

- Apple's age request no longer waits forever when the app's window is busy. UIKit presents nothing while a sheet is being presented or closed, and Apple's request then never returned. `run(from:)` now waits for the anchor to settle, asks from the topmost screen above it, and counts the request as failed if Apple's sheet doesn't appear within `presentationTimeout` (15 seconds by default). A failed request isn't stored, so the app can call `run(from:)` again. While anything is on screen there is no deadline.
- New property `presentationTimeout`.

## 0.2.0 (2026-12-23)

- New setting `askWhereNotRequired` (`.never` by default, `.onMac`, or `.everywhere`): ask for the age range even where Apple says no check is required, as California's law needs for Mac apps in a covered application store. It asks only for a United States App Store country (or when the country can't be read), runs from 26.0, and still asks when Apple's requirement question fails. `.onMac` includes Mac Catalyst apps and iPhone and iPad apps running on a Mac.
- Where no check is required, not sharing gives full access: a decline is stored for a year, Apple's `notAvailable` error for 30 days, and other failures aren't stored. A stored decline ends early if a check becomes required.
- `AgeCheckRecord` gains `recheckInterval` and `reaskIfRequired`. Records stored by 0.1.0 still load.
- New `AgeCheckOutcome.askedWhereNotRequired(_:requirementKnown:)`. A `switch` over `AgeCheckOutcome` without a `default` needs it.
- README: the `SignificantUpdate` sample no longer asks a parent when Apple's service merely fails.

## 0.1.0 (2026-12-22)

- First version: the Declared Age Range check, app rules, yearly recheck, significant updates, and the app transaction link for `RESCIND_CONSENT`.
- Known limit: on macOS 26.2 and 26.3, Apple's `isEligibleForAgeFeatures` is always false, so the check never asks on a Mac there. A later version will ask on the Mac.

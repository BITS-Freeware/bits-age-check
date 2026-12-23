# Changelog

## 0.1.0 (2026-12-22)

- The Mac now asks for the age range at launch on macOS 26.2 and later, even where Apple says no check is required. There, declining or a failed request gives full access.
- New `AgeCheckOutcome` cases `declinedWhereNotRequired` and `requestFailedWhereNotRequired`. A `switch` over `AgeCheckOutcome` without a `default` needs the two cases.

## 0.1.0 (2026-12-22)

- First version: the Declared Age Range check, app rules, yearly recheck, significant updates, and the app transaction link for `RESCIND_CONSENT`.
- Known limit: on macOS 26.2 and 26.3, Apple's `isEligibleForAgeFeatures` is always false, so the check never asks on a Mac there. A later version will ask on the Mac.

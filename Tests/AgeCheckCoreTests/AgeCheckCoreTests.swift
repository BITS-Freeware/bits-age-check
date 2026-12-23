import Foundation
import Testing
@testable import AgeCheckCore

@Suite struct AgeCategoryTests {
    @Test func appleBoundsMapToCategories() {
        #expect(AgeCategory(lowerBound: nil, upperBound: 12) == .under13)
        #expect(AgeCategory(lowerBound: 13, upperBound: 15) == .from13To15)
        #expect(AgeCategory(lowerBound: 16, upperBound: 17) == .from16To17)
        #expect(AgeCategory(lowerBound: 18, upperBound: nil) == .adult)
        #expect(AgeCategory(lowerBound: nil, upperBound: nil) == nil)
    }

    @Test func otherGatesReadConservatively() {
        // A region that uses gates 13, 15, 18 reports 15 to 17: never placed above 13 to 15.
        #expect(AgeCategory(lowerBound: 15, upperBound: 17) == .from13To15)
        #expect(AgeCategory(lowerBound: 10, upperBound: 12) == .under13)
        #expect(AgeCategory(lowerBound: 21, upperBound: nil) == .adult)
    }
}

@Suite struct AgeRuleTests {
    @Test func rulesRestrictTheRightCategories() {
        for category in AgeCategory.allCases { #expect(!AgeRule.none.restricts(category)) }
        #expect(AgeRule.blockUnder18.restricts(.from16To17))
        #expect(!AgeRule.blockUnder18.restricts(.adult))
        #expect(AgeRule.serverFeaturesOffUnder13.restricts(.under13))
        #expect(!AgeRule.serverFeaturesOffUnder13.restricts(.from13To15))
    }
}

private func signal(_ category: AgeCategory) -> AgeSignal {
    AgeSignal(category: category, source: .parent, communicationLimits: false)
}

@Suite struct DecisionTests {
    @Test func notRequiredGivesFullAccessAndStoresNothing() {
        for rule in AgeRule.allCases {
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: .notRequired) == AgeDecision(access: .full, reason: .notRequired))
            #expect(AgeCheckPolicy.record(rule: rule, outcome: .notRequired, now: Date()) == nil)
        }
    }

    @Test func sharedAppliesTheRule() {
        #expect(AgeCheckPolicy.decide(rule: .blockUnder18, outcome: .shared(signal(.from16To17))).access == .blocked)
        #expect(AgeCheckPolicy.decide(rule: .blockUnder18, outcome: .shared(signal(.adult))).access == .full)
        #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.under13))).access == .serverFeaturesOff)
        #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.from13To15))).access == .full)
        #expect(AgeCheckPolicy.decide(rule: .none, outcome: .shared(signal(.under13))).access == .full)
    }

    @Test func declinedIsRestrictedAndStored() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AgeCheckPolicy.decide(rule: .blockUnder18, outcome: .declined) == AgeDecision(access: .blocked, reason: .declined))
        #expect(AgeCheckPolicy.decide(rule: .none, outcome: .declined).access == .full)
        #expect(AgeCheckPolicy.record(rule: .serverFeaturesOffUnder13, outcome: .declined, now: now)
                == AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: true, checkedAt: now))
    }

    @Test func failuresAreNeverStored() {
        for rule in AgeRule.allCases {
            #expect(AgeCheckPolicy.record(rule: rule, outcome: .requestFailed, now: Date()) == nil)
            #expect(AgeCheckPolicy.record(rule: rule, outcome: .eligibilityUnavailable, now: Date()) == nil)
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: .eligibilityUnavailable).access == .full)
        }
        #expect(AgeCheckPolicy.decide(rule: .blockUnder18, outcome: .requestFailed).access == .blocked)
    }
}

@Suite struct AskWhereNotRequiredTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func declinedGivesFullAccessAndIsStoredForAYear() {
        for rule in AgeRule.allCases {
            let outcome = AgeCheckOutcome.askedWhereNotRequired(.declined, requirementKnown: true)
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: outcome) == AgeDecision(access: .full, reason: .declined))
            let record = AgeCheckPolicy.record(rule: rule, outcome: outcome, now: now)
            #expect(record == AgeCheckRecord(rule: rule, restricted: false, checkedAt: now, reaskIfRequired: true))
            #expect(record?.recheckInterval == AgeCheckPolicy.recheckInterval)
        }
    }

    @Test func notAvailableCountsAsDeclinedForThirtyDays() {
        let outcome = AgeCheckOutcome.askedWhereNotRequired(.notAvailable, requirementKnown: true)
        #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: outcome) == AgeDecision(access: .full, reason: .declined))
        let record = AgeCheckPolicy.record(rule: .serverFeaturesOffUnder13, outcome: outcome, now: now)
        #expect(record?.recheckInterval == AgeCheckPolicy.notAvailableRecheckInterval)
        #expect(record?.reaskIfRequired == true)
        #expect(AgeCheckPolicy.storedRecordIsCurrent(record, rule: .serverFeaturesOffUnder13, now: now.addingTimeInterval(29 * 86_400)))
        #expect(!AgeCheckPolicy.storedRecordIsCurrent(record, rule: .serverFeaturesOffUnder13, now: now.addingTimeInterval(30 * 86_400)))
    }

    @Test func failedGivesFullAccessAndIsNotStored() {
        for rule in AgeRule.allCases {
            let outcome = AgeCheckOutcome.askedWhereNotRequired(.failed, requirementKnown: true)
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: outcome) == AgeDecision(access: .full, reason: .unavailable))
            #expect(AgeCheckPolicy.record(rule: rule, outcome: outcome, now: now) == nil)
        }
    }

    @Test func unknownRequirementStoresNothing() {
        for answer in [UnrequiredAnswer.declined, .notAvailable, .failed] {
            let outcome = AgeCheckOutcome.askedWhereNotRequired(answer, requirementKnown: false)
            #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: outcome).access == .full)
            #expect(AgeCheckPolicy.record(rule: .serverFeaturesOffUnder13, outcome: outcome, now: now) == nil)
        }
    }

    @Test func storedDeclineEndsWhenACheckBecomesRequired() {
        let decline = AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: false, checkedAt: now, reaskIfRequired: true)
        #expect(AgeCheckPolicy.storedRecordStands(decline, requirement: .notRequired))
        #expect(AgeCheckPolicy.storedRecordStands(decline, requirement: .unknown))
        #expect(!AgeCheckPolicy.storedRecordStands(decline, requirement: .required))
        let shared = AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: false, checkedAt: now)
        #expect(AgeCheckPolicy.storedRecordStands(shared, requirement: .required))
    }

    @Test func sharedStillAppliesTheRule() {
        #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.under13))).access == .serverFeaturesOff)
        #expect(AgeCheckPolicy.record(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.under13)), now: now)
                == AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: true, checkedAt: now))
    }

    @Test func whenToAsk() {
        // Required: always, whatever the setting or place.
        #expect(AgeCheckPolicy.shouldAsk(requirement: .required, setting: .never, onMac: false, storefrontCountry: "GBR"))
        // Off by default.
        for requirement in [AgeCheckRequirement.notRequired, .unknown] {
            #expect(!AgeCheckPolicy.shouldAsk(requirement: requirement, setting: .never, onMac: true, storefrontCountry: "USA"))
        }
        // onMac covers Macs only.
        #expect(AgeCheckPolicy.shouldAsk(requirement: .notRequired, setting: .onMac, onMac: true, storefrontCountry: "USA"))
        #expect(!AgeCheckPolicy.shouldAsk(requirement: .notRequired, setting: .onMac, onMac: false, storefrontCountry: "USA"))
        #expect(AgeCheckPolicy.shouldAsk(requirement: .unknown, setting: .everywhere, onMac: false, storefrontCountry: "USA"))
        // United States storefront only; an unreadable storefront asks.
        #expect(!AgeCheckPolicy.shouldAsk(requirement: .notRequired, setting: .everywhere, onMac: true, storefrontCountry: "CAN"))
        #expect(AgeCheckPolicy.shouldAsk(requirement: .notRequired, setting: .onMac, onMac: true, storefrontCountry: nil))
    }
}

@Suite struct StoredRecordTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func recordAnswersForAYear() {
        let record = AgeCheckRecord(rule: .blockUnder18, restricted: true, checkedAt: start)
        #expect(AgeCheckPolicy.storedRecordIsCurrent(record, rule: .blockUnder18, now: start.addingTimeInterval(364 * 86_400)))
        #expect(!AgeCheckPolicy.storedRecordIsCurrent(record, rule: .blockUnder18, now: start.addingTimeInterval(365 * 86_400)))
        #expect(AgeCheckPolicy.decision(from: record) == AgeDecision(access: .blocked, reason: .stored))
    }

    @Test func otherRuleOrFutureDateIsNotCurrent() {
        let record = AgeCheckRecord(rule: .blockUnder18, restricted: false, checkedAt: start)
        #expect(!AgeCheckPolicy.storedRecordIsCurrent(record, rule: .serverFeaturesOffUnder13, now: start))
        #expect(!AgeCheckPolicy.storedRecordIsCurrent(record, rule: .blockUnder18, now: start.addingTimeInterval(-60)))
        #expect(!AgeCheckPolicy.storedRecordIsCurrent(nil, rule: .blockUnder18, now: start))
    }

    @Test func recordHoldsNoAgeData() throws {
        let record = AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: true, checkedAt: start)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any]
        #expect(Set(json?.keys ?? [:].keys) == ["rule", "restricted", "checkedAt", "recheckInterval", "reaskIfRequired"])
    }

    @Test func recordsFromVersion010StillDecode() throws {
        let old = Data(#"{"rule":"serverFeaturesOffUnder13","restricted":true,"checkedAt":0}"#.utf8)
        let record = try JSONDecoder().decode(AgeCheckRecord.self, from: old)
        #expect(record == AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: true, checkedAt: Date(timeIntervalSinceReferenceDate: 0)))
        #expect(record.recheckInterval == AgeCheckPolicy.recheckInterval)
        #expect(!record.reaskIfRequired)
    }

    @Test func inMemoryStoreRoundTrips() {
        let store = InMemoryAgeCheckStore()
        let record = AgeCheckRecord(rule: .none, restricted: false, checkedAt: start)
        store.save(record)
        #expect(store.load() == record)
        store.clear()
        #expect(store.load() == nil)
    }
}

@Suite struct SignalTests {
    @Test func parentSourcesCountAsSetByParent() {
        #expect(AgeSignal(category: .under13, source: .parent, communicationLimits: true).setByParent)
        #expect(AgeSignal(category: .under13, source: .parentConfirmed, communicationLimits: false).setByParent)
        #expect(!AgeSignal(category: .adult, source: .confirmed, communicationLimits: false).setByParent)
    }
}

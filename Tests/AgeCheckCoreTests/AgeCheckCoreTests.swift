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

@Suite struct MacWhereNotRequiredTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func declinedGivesFullAccessAndIsStoredUnrestricted() {
        for rule in AgeRule.allCases {
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: .declinedWhereNotRequired) == AgeDecision(access: .full, reason: .declined))
            #expect(AgeCheckPolicy.record(rule: rule, outcome: .declinedWhereNotRequired, now: now)
                    == AgeCheckRecord(rule: rule, restricted: false, checkedAt: now))
        }
    }

    @Test func failedGivesFullAccessAndIsNotStored() {
        for rule in AgeRule.allCases {
            #expect(AgeCheckPolicy.decide(rule: rule, outcome: .requestFailedWhereNotRequired) == AgeDecision(access: .full, reason: .unavailable))
            #expect(AgeCheckPolicy.record(rule: rule, outcome: .requestFailedWhereNotRequired, now: now) == nil)
        }
    }

    @Test func sharedStillAppliesTheRule() {
        #expect(AgeCheckPolicy.decide(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.under13))).access == .serverFeaturesOff)
        #expect(AgeCheckPolicy.record(rule: .serverFeaturesOffUnder13, outcome: .shared(signal(.under13)), now: now)
                == AgeCheckRecord(rule: .serverFeaturesOffUnder13, restricted: true, checkedAt: now))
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
        #expect(Set(json?.keys ?? [:].keys) == ["rule", "restricted", "checkedAt"])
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

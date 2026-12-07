//
//  DecisionTraceSummaryTests.swift
//  PowstonTests
//
//  The Decision Reasons Trace card's one-line summary. Current controllers send reasons like
//  "✅ default→auto | ℹ️ P91: auto_soc98%_tgt95%→auto | …"; the old parser read only the first
//  part, found no colon in "default→auto" and showed "0 priorities evaluated".
//

import Testing
@testable import Powston

struct DecisionTraceSummaryTests {

    @Test func currentFormatNamesTheSelectedPriority() {
        let reason = "✅ default→auto | ℹ️ P91: auto_soc98%_tgt95%/43.1c_live→auto | ℹ️ OK | auto @ 28.2c | SOC 98% | gen=206 lag=2 | cap=3000W(live)→auto | final:auto"
        #expect(DecisionTraceSummary.summary(reason) == "0 blocked → P91: auto")
    }

    @Test func currentFormatWithoutPrice() {
        let reason = "✅ default→auto | ℹ️ P91: auto_soc98%_tgt95%→auto | ℹ️ OK | auto @ 30.8c | SOC 98% | gen=207 lag=2→auto | final:auto"
        #expect(DecisionTraceSummary.summary(reason) == "0 blocked → P91: auto")
    }

    @Test func olderFormatCountsBlockedAndTakesTheActionBeforeTheBracket() {
        let reason = "P50: Export (price 45c) blocked | P20: Charge (SOC low) blocked | P1: Auto (default → nothing better)"
        #expect(DecisionTraceSummary.summary(reason) == "2 blocked → P1: Auto")
    }

    @Test func noPriorityFallsBackToTheCount() {
        #expect(DecisionTraceSummary.summary("✅ default→auto | final:auto") == "0 priorities evaluated")
    }

    @Test func emptyOrMissingReason() {
        #expect(DecisionTraceSummary.summary(nil) == "No decision data")
        #expect(DecisionTraceSummary.summary("") == "No decision data")
    }
}

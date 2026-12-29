//
//  PriceAlertThresholdTests.swift
//  PowstonTests
//
//  An alert turned on without moving its slider must use the number on the screen, not 0¢.
//

import Foundation
import Testing
@testable import Powston

struct PriceAlertThresholdTests {

    /// Empty settings of their own, so the app's real ones are never touched.
    private func withDefaults(_ body: (UserDefaults) -> Void) throws {
        let name = "PriceAlertThresholdTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }

    @Test func untouchedSliderUsesTheValueShown() throws {
        try withDefaults { defaults in
            #expect(PriceAlertThreshold.sellAbove.cents(in: defaults) == 40)
            #expect(PriceAlertThreshold.sellBelow.cents(in: defaults) == 20)
            #expect(PriceAlertThreshold.buyAbove.cents(in: defaults) == 40)
            #expect(PriceAlertThreshold.buyBelow.cents(in: defaults) == 15)
            #expect(PriceAlertThreshold.spike.cents(in: defaults) == 50)
        }
    }

    @Test(arguments: PriceAlertThreshold.allCases, [0.0, -1.0, 8.0, 60.0])
    func savedValueIsKeptIncludingZero(threshold: PriceAlertThreshold, cents: Double) throws {
        try withDefaults { defaults in
            defaults.set(cents, forKey: threshold.rawValue)
            #expect(threshold.cents(in: defaults) == cents)
        }
    }

    /// The names are what installed apps have already saved under.
    @Test func keysMatchSavedSettings() {
        #expect(PriceAlertThreshold.allCases.map(\.rawValue) == [
            "sell_above_threshold", "sell_below_threshold", "buy_above_threshold", "buy_below_threshold", "spike_threshold"
        ])
    }
}

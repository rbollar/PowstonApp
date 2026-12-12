//
//  RatesDecodingTests.swift
//  PowstonTests
//
//  The leaderboard reads /api/rates. Since Dec 2026 the server appends a regular user's own
//  sites that aren't on the board as stubs: {site_id, state, row_num, is_own_site,
//  eligible: false, ineligible_reason}. Decoding the list as a whole failed on the stub, and
//  the leaderboard showed nothing for every period.
//

import Foundation
import Testing
@testable import Powston

struct RatesDecodingTests {

    static func row(_ id: Int, eligible: Bool? = nil) -> String {
        let flag = eligible.map { #", "is_own_site": true, "eligible": \#($0)"# } ?? #", "is_own_site": false"#
        return """
        {"site_id": \(id), "state": "QLD", "tariff": "T", "network": "N", "brand": "SUNGROW",
         "inverter_power": 10000, "installed_solar": 13000, "installed_battery": 20000,
         "total_costs": 10.0, "total_earnings": 12.0, "buy_rate": 0.2, "sell_rate": 0.1,
         "expected_bill": -2.0, "daily_costs": 1.0, "total_energy_imported": 50.0,
         "total_energy_exported": 60.0, "start_time": "2026-11-11T00:00:00+10:00",
         "end_time": "2026-12-11T00:00:00+10:00", "row_num": \(id), "record_count": 8640\(flag)}
        """
    }

    static let stub = #"{"site_id": 9, "state": "QLD", "row_num": 52, "is_own_site": true, "eligible": false, "ineligible_reason": "no_meter_data"}"#

    static func decode(_ rows: [String]) -> [Int] {
        RatesDecoding.rows(from: Data("[\(rows.joined(separator: ","))]".utf8)).map(\.site_id)
    }

    @Test func ownSiteStubNoLongerEmptiesTheBoard() {
        #expect(Self.decode([Self.row(1), Self.row(2, eligible: true), Self.stub]) == [1, 2])
    }

    @Test func rowsWithoutTheNewFlagsStillDecode() {
        #expect(Self.decode([Self.row(1), Self.row(2)]) == [1, 2])
    }

    @Test func completeRowMarkedIneligibleIsLeftOff() {
        #expect(Self.decode([Self.row(1), Self.row(3, eligible: false)]) == [1])
    }

    @Test func nullOrOddElementsAreSkipped() {
        #expect(Self.decode([Self.row(1), "null", "42", Self.stub, Self.row(2)]) == [1, 2])
    }

    @Test func nonArrayResponseGivesNoRows() {
        #expect(RatesDecoding.rows(from: Data(#"{"detail": "Not authenticated"}"#.utf8)).isEmpty)
    }
}

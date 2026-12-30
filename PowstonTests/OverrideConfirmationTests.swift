//
//  OverrideConfirmationTests.swift
//  PowstonTests
//
//  "Confirmed" must mean that every inverter has the override that was just sent.
//

import Foundation
import Testing
@testable import Powston

struct OverrideConfirmationTests {
    private let start = Date()

    private func action(_ id: Int, inverter: Int, mode: String = "charge", offset: TimeInterval = 5, ends: TimeInterval = 1800) throws -> ManualAction {
        let iso = ISO8601DateFormatter()
        let json: [String: Any] = [
            "id": id, "inverter_id": inverter, "action": mode,
            "start_time": iso.string(from: start.addingTimeInterval(offset)),
            "end_time": iso.string(from: start.addingTimeInterval(ends))
        ]
        return try JSONDecoder().decode(ManualAction.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func match(_ actions: [ManualAction], known: Set<Int> = []) -> [Int]? {
        OverrideConfirmation.match(in: actions, mode: "Charge", start: start, inverterIds: [1, 2], knownIds: known)?.map(\.id)
    }

    @Test func oneNewActionPerInverterConfirms() throws {
        #expect(match([try action(11, inverter: 2), try action(10, inverter: 1)]) == [10, 11])
    }

    @Test func twoOnOneInverterDoNot() throws {
        #expect(match([try action(10, inverter: 1), try action(11, inverter: 1)]) == nil)
    }

    @Test func anOlderOverrideDoesNot() throws {
        let actions = [try action(10, inverter: 1), try action(11, inverter: 2)]
        #expect(match(actions, known: [11]) == nil)
        #expect(match(actions + [try action(12, inverter: 2)], known: [11]) == [10, 12])
    }

    @Test func wrongModeTimeOrEndedDoNot() throws {
        let good = try action(10, inverter: 1)
        #expect(match([good, try action(11, inverter: 2, mode: "discharge")]) == nil)
        #expect(match([good, try action(11, inverter: 2, offset: -600)]) == nil)
        #expect(match([good, try action(11, inverter: 2, offset: -60, ends: -1)]) == nil)
    }

    @Test func noInvertersIsNeverConfirmed() {
        #expect(OverrideConfirmation.match(in: [], mode: "charge", start: start, inverterIds: [], knownIds: []) == nil)
    }
}

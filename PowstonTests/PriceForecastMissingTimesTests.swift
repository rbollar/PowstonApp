//
//  PriceForecastMissingTimesTests.swift
//  PowstonTests
//
//  The Prices tab crashed when no forecast period had a usable time.
//

import Foundation
import Testing
@testable import Powston

@MainActor
struct PriceForecastMissingTimesTests {

    /// Decoded from JSON, as the server's answer is.
    private func response(intervalTime: String?, buy: [Double] = [30, 31, 32]) throws -> InverterResponse {
        var json: [String: Any] = ["buy_forecast": buy, "sell_forecast": buy, "buy_price": 30, "sell_price": 10]
        json["interval_time"] = intervalTime
        return try JSONDecoder().decode(InverterResponse.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func iso(_ offset: TimeInterval) -> String {
        ISO8601DateFormatter().string(from: Date().addingTimeInterval(offset))
    }

    @Test func noUsableTimeGivesNoForecast() async throws {
        for time in [nil, "", "not a time", iso(-86_400)] {
            let data = try response(intervalTime: time)
            #expect(data.buyForecast?.count == 3)
            #expect(await PriceForecastService.shared.forecast(from: data) == nil)
        }
    }

    @Test func highPricesStillNameTheLeastBad() async throws {
        let summary = await PriceForecastService.shared.forecast(from: try response(intervalTime: iso(60)))
        #expect(summary?.leastBadOption?.contains("30¢") == true)
    }

    @Test func aGoodPriceNeedsNoLeastBad() async throws {
        let cheap = [Double](repeating: 5, count: 48)
        let summary = await PriceForecastService.shared.forecast(from: try response(intervalTime: iso(60), buy: cheap))
        #expect(summary != nil && summary?.leastBadOption == nil)
    }
}

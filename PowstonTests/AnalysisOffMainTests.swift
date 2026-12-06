//
//  AnalysisOffMainTests.swift
//  PowstonTests
//
//  Decision Efficiency and Bargain Hunter compute off the main thread (1.4 (19) crashed on
//  iOS's scene-update watchdog with this work on the main thread; docs/testflight.md).
//  Their compute(records:) asserts it isn't on the main thread, so these run it detached.
//

import Foundation
import Testing
@testable import Powston

struct AnalysisOffMainTests {

    static let config = AnalysisConfig(
        siteId: 1,
        batteryCapacityKWh: 100,
        batteryEfficiency: 0.9,
        peakStartHour: 16,
        peakEndHour: 21,
        timezoneIdentifier: "Australia/Brisbane",
        analysisWindowDays: 1,
        inverterExportCapacityKw: 20,
        lvExportBudgetKwh: nil
    )

    static let start = Date(timeIntervalSince1970: 1_793_455_200)  // 2026-11-01 00:00 AEST

    static let forecastJson = """
        {"buy_forecast":[\(Array(repeating: "10.0", count: 24).joined(separator: ","))],\
        "sell_forecast":[\(Array(repeating: "8.0", count: 24).joined(separator: ","))],\
        "battery_soc":80}
        """

    /// count records 5 minutes apart. The first withForecasts carry forecast JSON.
    /// Every fourth is an export of 0.5 kWh at 12¢; every fourth (offset 1) an import of 1 kWh at 9¢.
    static func records(count: Int, withForecasts: Int) -> [ActionRecord] {
        (0..<count).map { i in
            let kind = i % 4
            return ActionRecord(
                id: i + 1,
                inverterId: 1,
                siteId: 1,
                intervalTime: start.addingTimeInterval(Double(i) * 300),
                action: kind == 0 ? "export" : kind == 1 ? "import" : "auto",
                buyPrice: 9,
                sellPrice: 12,
                energyImport: kind == 1 ? 1.0 : 0,
                energyExport: kind == 0 ? 0.5 : 0,
                batterySoc: 50,
                isFinalized: true,
                valuesJson: i < withForecasts ? forecastJson : nil
            )
        }
    }

    // MARK: - Decision Efficiency

    @MainActor
    func decisionEfficiency(_ records: [ActionRecord]) async -> DecisionEfficiencyAnalysis.AnalysisOutcome {
        let analysis = DecisionEfficiencyAnalysis()
        let config = Self.config
        let end = Self.start.addingTimeInterval(86_400)
        return await Task.detached {
            analysis.compute(records: records, config: config, startDate: Self.start, endDate: end)
        }.value
    }

    @Test func decisionEfficiencyCountsRecordsAndForecasts() async throws {
        let outcome = await decisionEfficiency(Self.records(count: 200, withForecasts: 150))
        guard case .result(let result) = outcome else {
            Issue.record("expected a result, got \(outcome)")
            return
        }
        #expect(result.totalRecords == 200)
        #expect(result.recordsWithForecasts == 150)
        #expect(result.exportAnalysis.count == 50)
        #expect(abs(result.exportAnalysis.totalKwh - 25) < 0.0001)
        #expect(result.importAnalysis.count == 50)
    }

    /// 120 records from 10:00, every one with forecasts and a decisions block, in fours:
    /// held at 25¢ with floor 10 (missed: SOC 60 > floor + 5), held at 25¢ with floor 58
    /// (not missed, though the default floor of 20 would count it), and exports at 25¢
    /// with floor 10 and floor 58 (achieved). Mis-paired or missing decoded values
    /// change the counts or the floors.
    static func opportunityRecords() -> [ActionRecord] {
        let tenAM = start.addingTimeInterval(10 * 3600)
        return (0..<120).map { i in
            let kind = i % 4
            let floor = kind == 0 || kind == 2 ? 10 : 58
            let json = """
                {"buy_forecast":[\(Array(repeating: "10.0", count: 24).joined(separator: ","))],\
                "sell_forecast":[\(Array(repeating: "25.0", count: 24).joined(separator: ","))],\
                "decisions":{"decisions":[{"applied":true,"values":{"active_floor":\(floor),"is_overnight":false}}]}}
                """
            let exports = kind >= 2
            return ActionRecord(
                id: i + 1,
                inverterId: 1,
                siteId: 1,
                intervalTime: tenAM.addingTimeInterval(Double(i) * 300),
                action: exports ? "export" : "auto",
                buyPrice: 9,
                sellPrice: 25,
                energyImport: 0,
                energyExport: exports ? 0.5 : 0,
                batterySoc: 60,
                isFinalized: true,
                valuesJson: json
            )
        }
    }

    static func expectedFloor(at time: Date) -> Double {
        let index = Int(time.timeIntervalSince(start.addingTimeInterval(10 * 3600)) / 300)
        return index % 4 == 0 || index % 4 == 2 ? 10 : 58
    }

    @Test func decisionEfficiencyPairsEachRecordWithItsOwnValues() async throws {
        let outcome = await decisionEfficiency(Self.opportunityRecords())
        guard case .result(let result) = outcome else {
            Issue.record("expected a result, got \(outcome)")
            return
        }
        #expect(result.recordsWithForecasts == 120)
        #expect(result.missedOpportunities.missedHighExports == 30)
        #expect(result.missedOpportunities.topMissedExports.allSatisfy { $0.floor == 10 })
        let achievedOpportunities = try #require(result.achievedOpportunities)
        #expect(achievedOpportunities.achievedHighExports == 60)
        #expect(!achievedOpportunities.topAchievedExports.isEmpty)
        for achieved in achievedOpportunities.topAchievedExports {
            #expect(achieved.floor == Self.expectedFloor(at: achieved.timestamp))
        }
    }

    @Test func decisionEfficiencyNeedsAHundredForecasts() async {
        let outcome = await decisionEfficiency(Self.records(count: 200, withForecasts: 99))
        guard case .insufficientForecasts = outcome else {
            Issue.record("expected insufficientForecasts, got \(outcome)")
            return
        }
    }

    @Test func decisionEfficiencyWithNoRecords() async {
        let outcome = await decisionEfficiency([])
        guard case .noData = outcome else {
            Issue.record("expected noData, got \(outcome)")
            return
        }
    }

    // MARK: - Bargain Hunter

    @MainActor
    func bargainHunter(_ records: [ActionRecord]) async -> BargainHunterAnalysis.AnalysisOutcome {
        let analysis = BargainHunterAnalysis()
        let config = Self.config
        let end = Self.start.addingTimeInterval(86_400)
        return await Task.detached {
            analysis.compute(records: records, config: config, startDate: Self.start, endDate: end)
        }.value
    }

    @Test func bargainHunterCountsImports() async {
        let outcome = await bargainHunter(Self.records(count: 200, withForecasts: 150))
        guard case .result(let result) = outcome else {
            Issue.record("expected a result, got \(outcome)")
            return
        }
        #expect(result.totalImports == 50)
        #expect(abs(result.totalImportKwh - 50) < 0.0001)
        #expect(abs(result.totalImportCostCents - 450) < 0.0001)
    }

    @Test func bargainHunterWithNoImports() async {
        let noImports = Self.records(count: 200, withForecasts: 150).filter { !$0.isImport }
        let outcome = await bargainHunter(noImports)
        guard case .noImports = outcome else {
            Issue.record("expected noImports, got \(outcome)")
            return
        }
    }
}

import XCTest
@testable import HealthCore

final class ECGPhase3Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func record(month: Int, day: Int, hour: Int = 9,
                        rate: Double? = 70) -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: 2026, month: month, day: day, hour: hour))!,
                   classification: "窦性心律",
                   averageHeartRate: rate)
    }

    func testHeartRateDistributionBandsAndRange() {
        // 8 条带心率 + 1 条未提供 + 未来/窗外各 1 条排除（窗起 9 月 20 日）
        let rates: [Double] = [58, 62, 65, 68, 72, 75, 88, 102]
        var records = rates.enumerated().map { index, rate in
            record(month: 12, day: index + 1, rate: rate)
        }
        records.append(record(month: 12, day: 10, rate: nil))
        records.append(record(month: 12, day: 25, rate: 60)) // 未来，排除
        records.append(record(month: 9, day: 1, rate: 60))   // 窗口外，排除
        let result = ECGHeartRateDistribution.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.ratedCount, 8)
        XCTAssertEqual(result.unratedCount, 1)
        XCTAssertEqual(result.bands.map(\.count), [0, 1, 3, 2, 1, 0, 1])
        XCTAssertEqual(result.bands[2].label, "60–69")
        XCTAssertEqual(result.medianRate ?? 0, 70, accuracy: 0.001)
        // 线性插值分位：P25=64.25，P75=78.25
        XCTAssertEqual(result.p25Rate ?? 0, 64.25, accuracy: 0.001)
        XCTAssertEqual(result.p75Rate ?? 0, 78.25, accuracy: 0.001)
        XCTAssertEqual(result.modalBand?.label, "60–69")
        XCTAssertTrue(result.summaryLine.contains("共 8 条带心率，中位数 70 次/分"))
        XCTAssertTrue(result.summaryLine.contains("中间一半落在 64–78 次/分"))
        XCTAssertTrue(result.summaryLine.contains("最集中在 60–69 次/分（3 条"))
        XCTAssertTrue(result.summaryLine.contains("1 条未提供心率，未计入"))
        XCTAssertTrue(result.summaryLine.contains("不判断快慢好坏"))
        XCTAssertEqual(result.bands[0].lineText, "0 条")
    }

    func testHeartRateDistributionSmallAndEmpty() {
        let small = ECGHeartRateDistribution.summarize(
            records: [record(month: 12, day: 1, rate: 66),
                      record(month: 12, day: 3, rate: 70),
                      record(month: 12, day: 5, rate: 74)],
            now: now, calendar: calendar)
        XCTAssertEqual(small.ratedCount, 3)
        XCTAssertNil(small.p25Rate)
        XCTAssertTrue(small.summaryLine.contains("还不到 5 条"))
        XCTAssertTrue(small.summaryLine.contains("不给中间范围"))

        let unrated = ECGHeartRateDistribution.summarize(
            records: [record(month: 12, day: 1, rate: nil),
                      record(month: 12, day: 3, rate: 0)],
            now: now, calendar: calendar)
        XCTAssertEqual(unrated.ratedCount, 0)
        XCTAssertEqual(unrated.unratedCount, 2)
        XCTAssertTrue(unrated.summaryLine.contains("没有可用的平均心率"))
        XCTAssertTrue(unrated.summaryLine.contains("不代表心脏正常"))
        XCTAssertNil(unrated.bands.first?.share)

        let empty = ECGHeartRateDistribution.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.summaryLine.contains("没有心电记录"))
    }

    func testIntervalRegularityWeekly() {
        // 11/2 起每周一测一次至 12/14，6 个间隔均为 7 天
        let records = [(11, 2), (11, 9), (11, 16), (11, 23), (11, 30),
                       (12, 7), (12, 14)].map { record(month: $0.0, day: $0.1) }
        let result = ECGIntervalRegularity.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.count, 7)
        XCTAssertEqual(result.gapCount, 6)
        XCTAssertEqual(result.medianGapDays ?? 0, 7, accuracy: 0.001)
        XCTAssertEqual(result.regularityText, "较规律")
        XCTAssertEqual(result.buckets.map(\.count), [0, 0, 6, 0, 0])
        XCTAssertEqual(result.buckets[2].label, "4–7 天")
        // 距上次 4.125 天，约为平时间隔的 0.59 倍
        XCTAssertTrue(result.summaryLine.contains("间隔中位数 7.0 天"))
        XCTAssertTrue(result.summaryLine.contains("节奏较规律"))
        XCTAssertTrue(result.summaryLine.contains("距上次 4 天，还没到平时间隔"))
        XCTAssertTrue(result.summaryLine.contains("不要等测量节奏"))
    }

    func testIntervalRegularityIrregular() {
        // 间隔依次 1、2、15、3、20 天
        let records = [(10, 20), (10, 21), (10, 23), (11, 7), (11, 10),
                       (11, 30)].map { record(month: $0.0, day: $0.1) }
        let result = ECGIntervalRegularity.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.gapCount, 5)
        XCTAssertEqual(result.medianGapDays ?? 0, 3, accuracy: 0.001)
        XCTAssertEqual(result.regularityText, "较分散")
        XCTAssertEqual(result.buckets.map(\.count), [0, 3, 0, 0, 2])
        // 距上次 18.125 天，约为平时间隔 3 天的 6.0 倍
        XCTAssertTrue(result.summaryLine.contains("节奏较分散"))
        XCTAssertTrue(result.summaryLine.contains("距上次 18 天，已超过平时间隔约 6.0 倍"))
    }

    func testIntervalRegularityInsufficientAndSameDay() {
        let few = ECGIntervalRegularity.summarize(
            records: [record(month: 12, day: 1), record(month: 12, day: 8),
                      record(month: 12, day: 15)],
            now: now, calendar: calendar)
        XCTAssertEqual(few.gapCount, 2)
        XCTAssertNil(few.regularityText)
        XCTAssertTrue(few.summaryLine.contains("先不判断规不规律"))

        let single = ECGIntervalRegularity.summarize(
            records: [record(month: 12, day: 15)], now: now, calendar: calendar)
        XCTAssertTrue(single.summaryLine.contains("还没有间隔可看"))

        let empty = ECGIntervalRegularity.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.summaryLine.contains("间隔无从统计"))

        // 同日/隔日连测：间隔 0.25、0.75、约 0.46、约 0.54 天，中位数 0.5 天
        let sameDay = ECGIntervalRegularity.summarize(
            records: [record(month: 12, day: 16, hour: 9),
                      record(month: 12, day: 16, hour: 15),
                      record(month: 12, day: 17, hour: 9),
                      record(month: 12, day: 17, hour: 20),
                      record(month: 12, day: 18, hour: 9)],
            now: now, calendar: calendar)
        XCTAssertEqual(sameDay.gapCount, 4)
        XCTAssertEqual(sameDay.medianGapDays ?? 0, 0.5, accuracy: 0.001)
        XCTAssertNil(sameDay.regularityText)
        XCTAssertEqual(sameDay.buckets.first?.count, 4)
        XCTAssertTrue(sameDay.summaryLine.contains("间隔中位数不足 1 天"))
        XCTAssertTrue(sameDay.summaryLine.contains("最近一次在今天"))
    }
}

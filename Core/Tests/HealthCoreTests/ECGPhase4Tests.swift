import XCTest
@testable import HealthCore

final class ECGPhase4Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，本季为 2026 年冬）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func record(year: Int = 2026, month: Int, day: Int,
                        hour: Int = 20,
                        classification: String = "窦性心律") -> ECGSummary {
        ECGSummary(id: UUID(),
                   recordedAt: calendar.date(from: DateComponents(
                       year: year, month: month, day: day, hour: hour))!,
                   classification: classification,
                   averageHeartRate: 70)
    }

    func testSeasonalTrendCompositionAndComparison() {
        var records: [ECGSummary] = []
        // 去年同季 2025 年冬：5 条全窦性心律
        for day in 2...6 {
            records.append(record(year: 2025, month: 12, day: day))
        }
        // 上一季 2026 年秋：10 条，窦性 8、房颤 2
        for day in 1...8 {
            records.append(record(month: 10, day: day))
        }
        for day in 9...10 {
            records.append(record(month: 10, day: day,
                                  classification: "房颤"))
        }
        // 本季 2026 年冬：6 条，窦性 3、房颤 3；另 1 条未来排除
        for day in 1...3 {
            records.append(record(month: 12, day: day))
        }
        for day in 4...6 {
            records.append(record(month: 12, day: day,
                                  classification: "房颤"))
        }
        records.append(record(month: 12, day: 25))
        let result = ECGClassificationSeasonalTrend.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.seasons.count, 5)
        XCTAssertEqual(result.seasons.map(\.count), [5, 0, 0, 10, 6])
        XCTAssertEqual(result.seasons.first?.label, "2025年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.label, "2026年冬（12–2月）")
        XCTAssertEqual(result.seasons.last?.isCurrentSeason, true)
        XCTAssertEqual(result.futureExcluded, 1)
        // 本季两类各 3 条，行序按条数降序、并列按名称升序
        XCTAssertEqual(result.seasons.last?.rows.map(\.classification),
                       ["房颤", "窦性心律"])
        XCTAssertEqual(result.seasons.last?.rows.first?.share ?? 0, 0.5,
                       accuracy: 0.001)
        XCTAssertTrue(result.seasons[1].lineText.contains("没有记录"))
        XCTAssertTrue(result.seasons.last?.lineText.contains("本季") ?? false)
        // 本季 vs 上一季：房颤 20%→50%、窦性 80%→50%，变化同为 30 个百分点，
        // 并列取名称升序在前的「房颤」
        XCTAssertTrue(result.summaryLine.contains(
            "本季与上一季比：房颤占比变化最大，升约 30 个百分点"))
        // 本季 vs 去年同季：两类绝对变化均为 50pp；按名称升序并列取「房颤」
        XCTAssertTrue(result.summaryLine.contains(
            "本季与去年同季比：房颤占比变化最大，升约 50 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("只数构成"))
        XCTAssertTrue(result.summaryLine.contains("不作诊断"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testSeasonalTrendInsufficientAndEmpty() {
        // 本季只有 2 条，两边都不能比
        let small = ECGClassificationSeasonalTrend.summarize(
            records: [record(month: 12, day: 1), record(month: 12, day: 2),
                      record(month: 10, day: 1), record(month: 10, day: 2),
                      record(month: 10, day: 3), record(month: 10, day: 4),
                      record(month: 10, day: 5)],
            now: now, calendar: calendar)
        XCTAssertTrue(small.summaryLine.contains(
            "本季与上一季还不能比构成（两边都要满 5 条）"))
        XCTAssertTrue(small.summaryLine.contains(
            "本季与去年同季还不能比构成"))

        let empty = ECGClassificationSeasonalTrend.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.seasons.map(\.count), [0, 0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("分类构成无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("不代表心脏正常"))
    }

    func testSeasonalTrendStableComposition() {
        // 上一季与本季构成相同：各 5 条全窦性心律
        var records: [ECGSummary] = []
        for day in 1...5 { records.append(record(month: 10, day: day)) }
        for day in 1...5 { records.append(record(month: 12, day: day)) }
        let result = ECGClassificationSeasonalTrend.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertTrue(result.summaryLine.contains(
            "本季与上一季比：各分类占比变化都在 5 个百分点以内"))
    }

    func testTimeOfDayMainPeriod() {
        // 8 条：晚上 20 时 6 条、上午 9 时 2 条；未来 1 条排除
        var records = (1...6).map { record(month: 12, day: $0, hour: 20) }
        records += (7...8).map { record(month: 12, day: $0, hour: 9) }
        records.append(record(month: 12, day: 25, hour: 20))
        let result = ECGMeasurementTimeOfDay.summarize(
            records: records, now: now, calendar: calendar)
        XCTAssertEqual(result.count, 8)
        XCTAssertEqual(result.periods.map(\.count), [0, 2, 0, 6])
        XCTAssertEqual(result.mainPeriodLabel, "晚上")
        // 小时排序 [9,9,20,20,20,20,20,20]，中位数 20
        XCTAssertEqual(result.medianHour ?? 0, 20, accuracy: 0.001)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains("多在晚上测（6 条，占 75%）"))
        XCTAssertTrue(result.summaryLine.contains("时段较固定"))
        XCTAssertTrue(result.summaryLine.contains("典型测量时刻约 20 时"))
        XCTAssertTrue(result.summaryLine.contains("不要等时段"))
        XCTAssertEqual(result.periods[0].lineText, "0 条")
    }

    func testTimeOfDayDispersedSmallAndEmpty() {
        // 6 条四时段分散：凌晨 1、上午 2、下午 2、晚上 1，主时段未过半
        let dispersed = ECGMeasurementTimeOfDay.summarize(
            records: [record(month: 12, day: 1, hour: 2),
                      record(month: 12, day: 2, hour: 9),
                      record(month: 12, day: 3, hour: 10),
                      record(month: 12, day: 4, hour: 14),
                      record(month: 12, day: 5, hour: 15),
                      record(month: 12, day: 6, hour: 21)],
            now: now, calendar: calendar)
        XCTAssertEqual(dispersed.periods.map(\.count), [1, 2, 2, 1])
        XCTAssertNil(dispersed.mainPeriodLabel)
        XCTAssertTrue(dispersed.summaryLine.contains("比较分散"))

        let small = ECGMeasurementTimeOfDay.summarize(
            records: [record(month: 12, day: 1, hour: 20),
                      record(month: 12, day: 2, hour: 20)],
            now: now, calendar: calendar)
        XCTAssertNil(small.mainPeriodLabel)
        XCTAssertNil(small.medianHour)
        XCTAssertTrue(small.summaryLine.contains("不足 6 条"))

        let empty = ECGMeasurementTimeOfDay.summarize(
            records: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.count, 0)
        XCTAssertNil(empty.periods.first?.share)
        XCTAssertTrue(empty.summaryLine.contains("时段无从统计"))
        XCTAssertTrue(empty.summaryLine.contains("不代表心脏正常"))
    }
}

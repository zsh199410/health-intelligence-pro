import XCTest
@testable import HealthCore

final class PanoramaPhase10Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（周五，上海）；
    /// 上一年为 2025 年（365 天），本年完整日为
    /// 1 月 1 日至 12 月 17 日共 351 天。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int, month: Int, day: Int,
                       value: Double = 60) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    /// 自起始日起连续 count 天各一点。
    private func dailyPoints(year: Int, month: Int, day: Int,
                             count: Int) -> [TrendPoint] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!
        return (0..<count).map {
            TrendPoint(recordedAt: calendar.date(
                byAdding: .day, value: $0, to: start)!, value: 60)
        }
    }

    private func category(_ name: String, points: [TrendPoint],
                          readFailed: Bool = false)
        -> PanoramaDeepening.CategoryInput {
        .init(name: name, points: points, readFailed: readFailed,
              formatValue: { "\(Int($0.rounded()))" })
    }

    /// 甲：2026 年 1 月 1 日至 12 月 17 日天天有（351 天），
    /// 另有今天与未来点；乙：7 月 1 日至 12 月 17 日天天有
    /// （170 天）；丙读取失败不进分母。上一年两类都无记录。
    private func sampleCategories() -> [PanoramaDeepening.CategoryInput] {
        var a = dailyPoints(year: 2026, month: 1, day: 1, count: 351)
        a.append(point(year: 2026, month: 12, day: 18, value: 61))
        a.append(point(year: 2026, month: 12, day: 20, value: 61))
        let b = dailyPoints(year: 2026, month: 7, day: 1, count: 170)
        return [category("静息心率", points: a),
                category("血氧", points: b),
                category("腕温", points: [], readFailed: true)]
    }

    func testCompletenessAnnualCalendar() {
        let result = PanoramaPhase10.completenessAnnualCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.years.count, 2)
        // 上一年 365 天，本年完整日 351 天。
        XCTAssertEqual(result.years.map(\.elapsedDays), [365, 351])
        XCTAssertEqual(result.years.last?.isCurrentYear, true)
        // 上一年无记录 0%；本年记录 (351+170)/(2×351)=521/702≈74%。
        XCTAssertEqual(result.years.map(\.completenessPercent), [0, 74])
        XCTAssertEqual(result.years.last?.categoryDays, 521)
        XCTAssertEqual(result.years.last?.possibleCategoryDays, 702)
        // 本年一、二季度只有甲 50%，三、四季度两类全记 100%。
        XCTAssertEqual(result.years.last?.quarterPercents,
                       [50, 50, 100, 100])
        XCTAssertEqual(result.years.first?.quarterPercents, [0, 0, 0, 0])
        XCTAssertTrue(result.years.first?.line.contains(
            "2025年（完整年）") ?? false)
        XCTAssertTrue(result.years.first?.line.contains(
            "会被明显低估") ?? false)
        XCTAssertTrue(result.years.last?.line.contains("完整度 74%")
                      ?? false)
        XCTAssertTrue(result.years.last?.line.contains("只算到昨日完整日")
                      ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "本年至今完整度 74%"))
        XCTAssertTrue(result.summaryLine.contains("两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testCompletenessQuarterSplitAndPreviousYearTail() {
        // 本年两类都只记一季度（1 月 1 日至 3 月 31 日 90 天）：
        // 完整度 180/702≈26%，一季度 100%，其余三季 0%。
        let firstQuarter = dailyPoints(year: 2026, month: 1, day: 1,
                                       count: 90)
        let result = PanoramaPhase10.completenessAnnualCalendar(
            categories: [category("静息心率", points: firstQuarter),
                         category("血氧", points: firstQuarter)],
            now: now, calendar: calendar)
        let current = result.years[1]
        XCTAssertEqual(current.completenessPercent, 26)
        XCTAssertEqual(current.quarterPercents, [100, 0, 0, 0])
        XCTAssertTrue(current.line.contains("一季度 100%"))
        XCTAssertTrue(current.line.contains("四季度 0%"))
        // 上一年无记录，行内明示缺失不等于正常与读窗低估。
        XCTAssertTrue(result.years.first?.line.contains("都没有记录")
                      ?? false)
        XCTAssertTrue(result.years.first?.line.contains("缺失不等于正常")
                      ?? false)

        // 上一年只有年末尾巴在读窗内：甲记 2025 年 10 月 1 日至
        // 12 月 31 日 92 天，完整度 92/730≈13%，四季度 92/184=50%，
        // 前三季 0%，明示低估不与本年比。
        let tail = dailyPoints(year: 2025, month: 10, day: 1, count: 92)
        let tailResult = PanoramaPhase10.completenessAnnualCalendar(
            categories: [category("静息心率", points: tail),
                         category("血氧", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(tailResult.years.first?.completenessPercent, 13)
        XCTAssertEqual(tailResult.years.first?.quarterPercents,
                       [0, 0, 0, 50])
        XCTAssertTrue(tailResult.summaryLine.contains(
            "上一年完整度会被明显低估"))
    }

    func testCoverageAnnualCalendar() {
        let result = PanoramaPhase10.coverageAnnualCalendar(
            categories: sampleCategories(), now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.elapsedDays), [365, 351])
        // 上一年覆盖 0 类，本年覆盖 2 类。
        XCTAssertEqual(result.years.map(\.coveredCategories), [0, 2])
        XCTAssertEqual(result.years.map(\.coveragePercent), [0, 100])
        // 本年甲记满 351 天（记满已过天数一半且每天都有）；
        // 乙 170 天，170×2=340<351，未记满一半。
        XCTAssertEqual(result.years.map(\.halfCoveredCategories), [0, 1])
        XCTAssertEqual(result.years.map(\.fullCategories), [0, 1])
        XCTAssertEqual(result.years.first?.uncoveredNames,
                       ["静息心率", "血氧"])
        XCTAssertEqual(result.years.last?.uncoveredNames, [])
        XCTAssertTrue(result.years.last?.line.contains(
            "覆盖 2/2 类（100%）") ?? false)
        XCTAssertTrue(result.years.last?.line.contains(
            "1 类记满已过天数一半") ?? false)
        XCTAssertTrue(result.years.last?.line.contains(
            "不与整年直接比") ?? false)
        XCTAssertEqual(result.readFailedCategoryNames, ["腕温"])
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.summaryLine.contains(
            "本年至今覆盖 2/2 类"))
        XCTAssertTrue(result.summaryLine.contains("两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不是健康分数"))

        // 本年只有甲：覆盖 1 类，汇总报还差血氧。
        let onlyA = dailyPoints(year: 2026, month: 1, day: 1, count: 351)
        let partial = PanoramaPhase10.coverageAnnualCalendar(
            categories: [category("静息心率", points: onlyA),
                         category("血氧", points: [])],
            now: now, calendar: calendar)
        XCTAssertEqual(partial.years.last?.coveredCategories, 1)
        XCTAssertEqual(partial.years.last?.uncoveredNames, ["血氧"])
        XCTAssertTrue(partial.summaryLine.contains("还差血氧"))
        XCTAssertTrue(partial.years.last?.line.contains(
            "血氧暂无记录") ?? false)
    }

    func testEmptyYearStartAndAllReadFailed() {
        // 都暂无记录：完整度与覆盖都明说缺失不等于正常。
        let empty = [category("静息心率", points: []),
                     category("HRV", points: [
                         point(year: 2026, month: 12, day: 25)])]
        let completeness = PanoramaPhase10.completenessAnnualCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(completeness.years.last?.completenessPercent, 0)
        XCTAssertTrue(completeness.summaryLine.contains(
            "上一年与本年至今都暂无记录"))
        XCTAssertTrue(completeness.summaryLine.contains("缺失不等于正常"))
        let coverage = PanoramaPhase10.coverageAnnualCalendar(
            categories: empty, now: now, calendar: calendar)
        XCTAssertEqual(coverage.years.last?.coveredCategories, 0)
        XCTAssertTrue(coverage.summaryLine.contains(
            "上一年与本年至今都暂无记录"))
        XCTAssertTrue(coverage.summaryLine.contains("不是健康分数"))

        // 年初当天：本年完整日 0 天，先不判断；四季均为 nil，
        // 上一年仍为 2025 年 365 天。
        let yearStart = calendar.date(from: DateComponents(
            year: 2026, month: 1, day: 1, hour: 12))!
        let startResult = PanoramaPhase10.completenessAnnualCalendar(
            categories: [category("静息心率", points: [])],
            now: yearStart, calendar: calendar)
        XCTAssertEqual(startResult.years.map(\.elapsedDays), [365, 0])
        XCTAssertNil(startResult.years.last?.completenessPercent)
        XCTAssertEqual(startResult.years.last?.quarterPercents,
                       [nil, nil, nil, nil])
        XCTAssertTrue(startResult.years.last?.line.contains(
            "还没有完整日") ?? false)
        // 汇总分支先判两年都无记录（categoryDays 全 0），年初空态
        // 走「都暂无记录」文案；「先不判断本年完整度」只在上一年
        // 有记录、本年完整日为 0 时出现。
        XCTAssertTrue(startResult.summaryLine.contains(
            "上一年与本年至今都暂无记录"))

        // 全部读取失败：百分比为 nil，不判断，不等于没有记录。
        let failed = [category("血氧", points: [], readFailed: true)]
        let failedCompleteness =
            PanoramaPhase10.completenessAnnualCalendar(
                categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCompleteness.years.last?.completenessPercent)
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "暂不能判断记录完整度"))
        XCTAssertTrue(failedCompleteness.summaryLine.contains(
            "不等于没有记录"))
        let failedCoverage = PanoramaPhase10.coverageAnnualCalendar(
            categories: failed, now: now, calendar: calendar)
        XCTAssertNil(failedCoverage.years.last?.coveragePercent)
        XCTAssertTrue(failedCoverage.summaryLine.contains(
            "暂不能判断覆盖到几类"))
    }
}

import XCTest
@testable import HealthCore

final class ReportDeepeningPhase6Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    /// 自某日起连续 days 天、每天一点。
    private func series(from start: Date, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    private func monthSeries(year: Int, month: Int, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        series(from: date(year, month, 1), days: days, value: value)
    }

    // MARK: 完整度年龄分布

    func testCompletenessAgeDistribution() {
        // 近 7 天档 6 个完整日（12-12 至 12-17）四类全有（100%）；
        // 7–29 天前 23 天四类各 12 天（约 52%）；
        // 30–89 天前 60 天四类各 30 天（50%）；
        // 90 天及以上前 97 天（06-15 至 09-19）四类各 49 天（约 51%）。
        func allCategories(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 12, 12), days: 6, value: value)
                + series(from: date(2026, 11, 19), days: 12, value: value)
                + series(from: date(2026, 9, 20), days: 30, value: value)
                + series(from: date(2026, 6, 15), days: 49, value: value)
        }
        var steps = allCategories(8000)
        steps.append(.init(date: date(2026, 12, 18, hour: 8), value: 8000)) // 今天不计
        steps.append(.init(date: date(2026, 12, 19), value: 8000)) // 未来
        let distribution = ReportDeepeningPhase6.completenessAgeDistribution(
            .init(sleepHours: allCategories(7.5), steps: steps,
                  restingHeartRate: allCategories(60),
                  hrvSDNN: allCategories(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(distribution.bands.count, 4)
        XCTAssertEqual(distribution.bands.map(\.dayCount), [6, 23, 60, 97])
        XCTAssertEqual(distribution.bands.map(\.coveragePercent),
                       [100, 52, 50, 51])
        XCTAssertEqual(distribution.bands.map(\.recordedDays), [6, 12, 30, 49])
        XCTAssertEqual(distribution.bands.first?.label, "近 7 天")
        XCTAssertEqual(distribution.bands.last?.label, "90 天及以上前")
        XCTAssertEqual(distribution.futureExcluded, 1)
        XCTAssertTrue(distribution.bands[0].line.contains(
            "近 7 天：覆盖完整度 100%（6 个完整日里 6 天"))
        XCTAssertTrue(distribution.summaryLine.contains(
            "近 7 天覆盖完整度 100%，比 90 天及以上前（51%）高约 49 个百分点"))
        XCTAssertTrue(distribution.summaryLine.contains("不代表健康变好或变差"))
        XCTAssertTrue(distribution.summaryLine.contains("1 条记录时间在未来"))
        XCTAssertTrue(distribution.note.contains("不是健康分数"))
        XCTAssertTrue(distribution.note.contains("覆盖低不等于不正常"))
        XCTAssertTrue(distribution.note.contains("更早记录不在分布内"))
    }

    func testCompletenessAgeCloseAndEmpty() {
        // 近 7 天 6 天四类各 3 天（50%），90 天及以上前约 51%，基本接近。
        func close(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            series(from: date(2026, 12, 12), days: 3, value: value)
                + series(from: date(2026, 6, 15), days: 49, value: value)
        }
        let distribution = ReportDeepeningPhase6.completenessAgeDistribution(
            .init(sleepHours: close(7.5), steps: close(8000),
                  restingHeartRate: close(60), hrvSDNN: close(45)),
            now: now, calendar: calendar)
        XCTAssertEqual(distribution.bands.map(\.coveragePercent),
                       [50, 0, 0, 51])
        XCTAssertTrue(distribution.bands[1].line.contains("暂无可读取记录"))
        XCTAssertTrue(distribution.summaryLine.contains(
            "与 90 天及以上前（51%）基本接近"))

        let empty = ReportDeepeningPhase6.completenessAgeDistribution(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(empty.bands.map(\.coveragePercent), [0, 0, 0, 0])
        XCTAssertEqual(empty.bands.map(\.recordedDays), [0, 0, 0, 0])
        XCTAssertTrue(empty.summaryLine.contains("先不判断完整度年龄分布"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
    }

    // MARK: 归档季节趋势

    func testArchiveSeasonalTrend() {
        // 最近五个完整季：2025 秋、2025 冬、2026 春、2026 夏、2026 秋
        // （本季 2026 冬未过完不进趋势）。
        // 2026 秋三月（9/10/11）三类各 20 天全可归档；
        // 2026 夏仅 6 月可归档；2025 秋仅 9 月步数 3 天部分；其余暂无。
        func readyMonths(_ months: [(Int, Int)], _ value: Double)
            -> [WeeklyHealthSummary.DayValue] {
            months.flatMap { monthSeries(year: $0.0, month: $0.1, days: 20, value: value) }
        }
        let ready: [(Int, Int)] = [(2026, 9), (2026, 10), (2026, 11), (2026, 6)]
        var steps = readyMonths(ready, 8000)
        steps += monthSeries(year: 2025, month: 9, days: 3, value: 6000)
        let trend = ReportDeepeningPhase6.archiveSeasonalTrend(
            .init(sleepHours: readyMonths(ready, 7.5), steps: steps,
                  restingHeartRate: readyMonths(ready, 60)),
            now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertEqual(trend.seasons.map(\.label), [
            "2025年秋（9–11月）", "2025年冬（12–2月）", "2026年春（3–5月）",
            "2026年夏（6–8月）", "2026年秋（9–11月）"])
        XCTAssertEqual(trend.seasons.map(\.monthCount), [3, 3, 3, 3, 3])
        XCTAssertEqual(trend.seasons.map(\.readyCount), [0, 0, 0, 1, 3])
        XCTAssertEqual(trend.seasons.map(\.partialCount), [1, 0, 0, 0, 0])
        XCTAssertEqual(trend.seasons.map(\.missingCount), [2, 3, 3, 2, 0])
        XCTAssertEqual(trend.seasons.map(\.readyPercent), [0, 0, 0, 33, 100])
        XCTAssertTrue(trend.seasons[4].line.contains(
            "2026年秋（9–11月）：3 个完整月，3 个可归档（100%）"))
        XCTAssertTrue(trend.summaryLine.contains(
            "最近完整季（2026年秋（9–11月））3 个完整月里 3 个可归档"))
        XCTAssertTrue(trend.summaryLine.contains("比上一季多 2 个"))
        XCTAssertTrue(trend.summaryLine.contains("比去年同季多 3 个"))
        XCTAssertTrue(trend.summaryLine.contains("不代表健康好坏"))
        XCTAssertTrue(trend.note.contains("本季未过完不进"))
        XCTAssertTrue(trend.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(trend.note.contains("可归档构成会被低估"))
    }

    func testArchiveSeasonalTrendEmpty() {
        let trend = ReportDeepeningPhase6.archiveSeasonalTrend(
            .init(), now: now, calendar: calendar)
        XCTAssertEqual(trend.seasons.count, 5)
        XCTAssertEqual(trend.seasons.map(\.monthCount), [3, 3, 3, 3, 3])
        XCTAssertEqual(trend.seasons.map(\.readyCount), [0, 0, 0, 0, 0])
        XCTAssertEqual(trend.seasons.map(\.missingCount), [3, 3, 3, 3, 3])
        XCTAssertTrue(trend.summaryLine.contains("暂无可归档或部分月份"))
        XCTAssertTrue(trend.summaryLine.contains("暂无不等于正常"))
    }
}

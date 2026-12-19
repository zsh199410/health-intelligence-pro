import XCTest
@testable import HealthCore

final class ReportDeepeningPhase4Tests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    /// 2026-12-18 周五中午（星期已用 date 核）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))!
    }

    private func monthSeries(year: Int, month: Int, days: Int, value: Double)
        -> [WeeklyHealthSummary.DayValue] {
        let start = calendar.date(from: DateComponents(
            year: year, month: month, day: 1, hour: 12))!
        return (0..<days).map {
            .init(date: calendar.date(byAdding: .day, value: $0, to: start)!,
                  value: value)
        }
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour))!
    }

    // MARK: 年度归档清单

    func testYearlyArchiveCurrentAndPreviousYear() {
        // 2026-11 三类各 20 天可归档、把脉 2 次；2026-10 步数 3 天部分；
        // 2025-06 步数 2 天部分、把脉 1 次；其余完整月暂无。
        var steps = monthSeries(year: 2026, month: 11, days: 20, value: 8000)
        steps += monthSeries(year: 2026, month: 10, days: 3, value: 6000)
        steps += monthSeries(year: 2025, month: 6, days: 2, value: 5000)
        let checklist = ReportDeepeningPhase4.yearlyArchiveChecklist(
            .init(sleepHours: monthSeries(year: 2026, month: 11, days: 20, value: 7.5),
                  steps: steps,
                  restingHeartRate: monthSeries(year: 2026, month: 11, days: 20, value: 60),
                  pulseSessions: [
                      .init(date: date(2026, 11, 3), primary: nil),
                      .init(date: date(2026, 11, 20), primary: nil),
                      .init(date: date(2025, 6, 10), primary: nil),
                  ]),
            now: now, calendar: calendar)
        XCTAssertEqual(checklist.years.count, 2)
        let current = checklist.years[0]
        XCTAssertEqual(current.year, 2026)
        XCTAssertTrue(current.isCurrentYear)
        XCTAssertEqual(current.months.count, 11) // 1–11 月完整月
        XCTAssertEqual(current.readyCount, 1)
        XCTAssertEqual(current.partialCount, 1)
        XCTAssertEqual(current.missingCount, 9)
        XCTAssertEqual(current.pulseTotal, 2)
        XCTAssertTrue(current.summaryLine.contains("2026 年 11 个完整月：1 个可归档"))
        XCTAssertTrue(current.summaryLine.contains("把脉共 2 次"))
        let previous = checklist.years[1]
        XCTAssertEqual(previous.year, 2025)
        XCTAssertFalse(previous.isCurrentYear)
        XCTAssertEqual(previous.months.count, 12)
        XCTAssertEqual(previous.readyCount, 0)
        XCTAssertEqual(previous.partialCount, 1)
        XCTAssertEqual(previous.missingCount, 11)
        XCTAssertEqual(previous.pulseTotal, 1)
        XCTAssertEqual(checklist.currentMonth.month, 12)
        XCTAssertFalse(checklist.currentMonth.isCompleteMonth)
        XCTAssertTrue(checklist.summaryLine.contains("本月还在进行，月底再归档"))
        XCTAssertTrue(checklist.note.contains("不生成新文件、不上传"))
        XCTAssertTrue(checklist.note.contains("暂无不等于正常"))
    }

    func testYearlyArchiveJanuaryHasNoCurrentCompleteMonth() {
        let january = date(2026, 1, 15)
        let checklist = ReportDeepeningPhase4.yearlyArchiveChecklist(
            .init(), now: january, calendar: calendar)
        XCTAssertTrue(checklist.years[0].months.isEmpty)
        XCTAssertTrue(checklist.years[0].summaryLine
            .contains("2026 年还没有走完的完整月"))
        XCTAssertEqual(checklist.years[1].months.count, 12)
        XCTAssertEqual(checklist.years[1].missingCount, 12)
        XCTAssertEqual(checklist.currentMonth.month, 1)
    }

    // MARK: 导出完整度趋势

    func testCompletenessTrendImprovingWithExports() {
        // 2026-09/10/11 四类全月有记录（100%）；06/07/08 四类各 15 天
        // （6 月 50%、7/8 月约 48.4%，平均约 49%）。近 3 月更完整。
        func full(_ month: Int, _ days: Int, _ value: Double)
            -> [WeeklyHealthSummary.DayValue] {
            monthSeries(year: 2026, month: month, days: days, value: value)
        }
        func series(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            full(11, 30, value) + full(10, 31, value) + full(9, 30, value)
                + full(8, 15, value) + full(7, 15, value) + full(6, 15, value)
        }
        let records: [ReportDeepeningPhase3.ExportRecord] = [
            .init(date: date(2026, 11, 5), periodLabel: "近 30 天",
                  fileName: "a.pdf", byteCount: 1024),
            .init(date: date(2026, 11, 20), periodLabel: "近 7 天",
                  fileName: "b.pdf", byteCount: 1024),
            .init(date: date(2026, 10, 2), periodLabel: "近 30 天",
                  fileName: "c.pdf", byteCount: nil),
            .init(date: date(2026, 12, 19), periodLabel: "今日",
                  fileName: "future.pdf", byteCount: 1024),
        ]
        let trend = ReportDeepeningPhase4.exportCompletenessTrend(
            .init(sleepHours: series(7.5), steps: series(8000),
                  restingHeartRate: series(60), hrvSDNN: series(45)),
            exportRecords: records, now: now, calendar: calendar)
        XCTAssertEqual(trend.months.count, 6)
        XCTAssertEqual(trend.months[0].month, 11)
        XCTAssertEqual(trend.months[0].daysInMonth, 30)
        XCTAssertEqual(trend.months[0].coveragePercent, 100)
        XCTAssertEqual(trend.months[0].coveredCategories, 4)
        XCTAssertEqual(trend.months[0].exportCount, 2)
        XCTAssertEqual(trend.months[1].exportCount, 1)
        XCTAssertEqual(trend.months[3].month, 8)
        XCTAssertEqual(trend.months[3].coveragePercent, 48) // 15/31
        XCTAssertEqual(trend.recentAveragePercent, 100)
        XCTAssertEqual(trend.earlierAveragePercent, 49)
        XCTAssertEqual(trend.futureExportCount, 1)
        XCTAssertTrue(trend.summaryLine.contains("平均覆盖完整度 100%"))
        XCTAssertTrue(trend.summaryLine.contains("比此前 3 个月（49%）更完整"))
        XCTAssertTrue(trend.summaryLine.contains("不代表健康变好"))
        XCTAssertTrue(trend.months[0].line.contains("覆盖完整度 100%"))
        XCTAssertTrue(trend.months[0].line.contains("本机导出 2 次"))
        XCTAssertTrue(trend.note.contains("不是健康分数"))
        XCTAssertTrue(trend.note.contains("不说明已分享"))
    }

    func testCompletenessTrendCloseAndEmpty() {
        // 六个月都只有步数 15 天：逐月约 12%（15 天/当月天数/4 类），
        // 近 3 与此前 3 平均都约 12%，基本接近。
        var steps: [WeeklyHealthSummary.DayValue] = []
        for month in 6...11 {
            steps += monthSeries(year: 2026, month: month, days: 15, value: 7000)
        }
        let trend = ReportDeepeningPhase4.exportCompletenessTrend(
            .init(steps: steps), exportRecords: [],
            now: now, calendar: calendar)
        XCTAssertEqual(trend.recentAveragePercent, 12)
        XCTAssertEqual(trend.earlierAveragePercent, 12)
        XCTAssertTrue(trend.summaryLine.contains("基本接近"))
        XCTAssertEqual(trend.months[0].coveredCategories, 1)
        XCTAssertEqual(trend.months[0].exportCount, 0)

        let empty = ReportDeepeningPhase4.exportCompletenessTrend(
            .init(), exportRecords: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.months.count, 6)
        XCTAssertTrue(empty.months.allSatisfy { $0.coveragePercent == 0 })
        XCTAssertTrue(empty.summaryLine.contains("暂无可读取记录"))
        XCTAssertTrue(empty.summaryLine.contains("暂无不等于正常"))
        XCTAssertTrue(empty.months[0].line.contains("覆盖完整度 0%"))
    }

    func testCompletenessTrendDeclining() {
        // 此前 3 月（06/07/08）四类全月 100%，近 3 月只有步数 3 天
        // （约 2–3%），平均明显更少。
        func series(_ value: Double) -> [WeeklyHealthSummary.DayValue] {
            monthSeries(year: 2026, month: 8, days: 31, value: value)
                + monthSeries(year: 2026, month: 7, days: 31, value: value)
                + monthSeries(year: 2026, month: 6, days: 30, value: value)
        }
        var steps = series(8000)
        for month in 9...11 {
            steps += monthSeries(year: 2026, month: month, days: 3, value: 6000)
        }
        let trend = ReportDeepeningPhase4.exportCompletenessTrend(
            .init(sleepHours: series(7.5), steps: steps,
                  restingHeartRate: series(60), hrvSDNN: series(45)),
            exportRecords: [], now: now, calendar: calendar)
        XCTAssertEqual(trend.earlierAveragePercent, 100)
        // 近 3 月：11 月 3/30/4=2.5%、10 月 3/31/4≈2.4%、9 月 2.5%，平均约 2%。
        XCTAssertEqual(trend.recentAveragePercent, 2)
        XCTAssertTrue(trend.summaryLine.contains("更少"))
        XCTAssertTrue(trend.summaryLine.contains("不代表健康变差"))
        XCTAssertTrue(trend.summaryLine.contains("没记录不等于没发生"))
    }
}

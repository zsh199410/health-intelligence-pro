import XCTest
@testable import HealthCore

final class TodayDeepeningPhase10Tests: XCTestCase {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2 // 周一为一周之始
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）；
    /// 上一完整自然年为 2025 年，本年为 2026 年。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(year: Int = 2026, month: Int, day: Int,
                       _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12))!, value: value)
    }

    /// 每月 8 天：2/5/8/11 日低值、17/20/23/26 日高值，
    /// 月中位为低高均值；整季 24 天。
    private func monthPoints(year: Int, month: Int, low: Double,
                             high: Double) -> [TrendPoint] {
        [2, 5, 8, 11].map { point(year: year, month: month, day: $0, low) }
            + [17, 20, 23, 26].map { point(year: year, month: month, day: $0, high) }
    }

    // MARK: - 步数年度

    func testStepsAnnualCalendar() {
        // 2025 年四季每月低/高 5000/7000、6000/8000、
        // 7000/9000、8000/10000，季中位 6000/7000/8000/9000，
        // 全年 96 天中位 (7000+8000)/2=7500；2026 年前三季
        // 每月 9000/11000（季中位 10000），第 4 季度 10/5
        // 9000、11/10 11000，全年 74 天中位 10000。
        var points: [TrendPoint] = []
        let priorQuarters: [(Double, Double)] = [(5000, 7000), (6000, 8000),
                                                 (7000, 9000), (8000, 10000)]
        for (offset, pair) in priorQuarters.enumerated() {
            for month in (offset * 3 + 1)...(offset * 3 + 3) {
                points += monthPoints(year: 2025, month: month,
                                      low: pair.0, high: pair.1)
            }
        }
        for month in 1...9 {
            points += monthPoints(year: 2026, month: month,
                                  low: 9000, high: 11000)
        }
        points.append(point(month: 10, day: 5, 9000))
        points.append(point(month: 11, day: 10, 11000))
        points.append(point(month: 12, day: 18, 99999)) // 今天不进
        points.append(point(month: 12, day: 19, 99999)) // 未来排除
        points.append(point(year: 2024, month: 12, day: 31, 5000)) // 窗口外
        let result = TodayDeepeningPhase10.stepsAnnualCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.recordedDays), [96, 74])
        XCTAssertEqual(result.years.map(\.medianDailySteps), [7500, 10000])
        XCTAssertEqual(result.years[0].quarterMedianSteps,
                       [6000, 7000, 8000, 9000])
        XCTAssertEqual(result.years[1].quarterMedianSteps,
                       [10000, 10000, 10000, 10000])
        XCTAssertEqual(result.years[1].label, "本年至今（2026年）")
        XCTAssertEqual(result.outsideWindowDays, 1)
        XCTAssertEqual(result.todayExcluded, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.years[0].lineText
            .contains("2025年：有记录 96 天 · 日中位数 7500 步（第1季度 6000、第2季度 7000、第3季度 8000、第4季度 9000）"))
        XCTAssertTrue(result.summaryLine.contains("两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不代表活动够不够"))
        XCTAssertTrue(result.summaryLine.contains("1 天在窗口外"))
        XCTAssertTrue(result.summaryLine.contains("今天未过完，1 条记录未计入"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    func testStepsAnnualCalendarBoundariesAndEmpty() {
        // 2024/12/31 窗口外、2025/1/1 上一年第 1 季度（同日
        // 两点取最大值 6000）、2025/12/31 上一年第 4 季度、
        // 2026/1/1 本年第 1 季度。
        let sparse = TodayDeepeningPhase10.stepsAnnualCalendar(
            points: [point(year: 2024, month: 12, day: 31, 5000),
                     point(year: 2025, month: 1, day: 1, 1000),
                     point(year: 2025, month: 1, day: 1, 6000),
                     point(year: 2025, month: 12, day: 31, 7000),
                     point(month: 1, day: 1, 8000)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.years.map(\.recordedDays), [2, 1])
        XCTAssertEqual(sparse.years[0].quarterMedianSteps,
                       [6000, nil, nil, 7000])
        XCTAssertEqual(sparse.years[1].quarterMedianSteps,
                       [8000, nil, nil, nil])
        XCTAssertEqual(sparse.outsideWindowDays, 1)
        XCTAssertTrue(sparse.summaryLine.contains("不与整年比"))

        let empty = TodayDeepeningPhase10.stepsAnnualCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.yearsWithData, 0)
        XCTAssertTrue(empty.years[0].lineText.contains("没有步数记录"))
        XCTAssertTrue(empty.summaryLine
            .contains("上一年与本年至今没有可读取的完整日步数记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }

    // MARK: - 能量年度

    func testEnergyAnnualCalendar() {
        // 2025 年四季每月低/高 250/350、300/400、350/450、
        // 400/500，季中位 300/350/400/450，全年 96 天中位
        // (350+400)/2=375；2026 年前三季每月 450/550（季中位
        // 500），第 4 季度 10/5 500、11/10 600，全年 74 天
        // 中位 (500+550)/2=525。
        var points: [TrendPoint] = []
        let priorQuarters: [(Double, Double)] = [(250, 350), (300, 400),
                                                 (350, 450), (400, 500)]
        for (offset, pair) in priorQuarters.enumerated() {
            for month in (offset * 3 + 1)...(offset * 3 + 3) {
                points += monthPoints(year: 2025, month: month,
                                      low: pair.0, high: pair.1)
            }
        }
        for month in 1...9 {
            points += monthPoints(year: 2026, month: month,
                                  low: 450, high: 550)
        }
        points.append(point(month: 10, day: 5, 500))
        points.append(point(month: 11, day: 10, 600))
        let result = TodayDeepeningPhase10.energyAnnualCalendar(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.years.map(\.recordedDays), [96, 74])
        XCTAssertEqual(result.years.map(\.medianDailyKcal), [375, 525])
        XCTAssertEqual(result.years[0].quarterMedianKcal,
                       [300, 350, 400, 450])
        XCTAssertEqual(result.years[1].quarterMedianKcal,
                       [500, 500, 500, 550])
        XCTAssertTrue(result.years[1].lineText
            .contains("本年至今（2026年）：有记录 74 天 · 日中位数 525 千卡"))
        XCTAssertTrue(result.summaryLine.contains("两年不直接比多少"))
        XCTAssertTrue(result.summaryLine.contains("不与整年比"))
    }

    func testEnergyAnnualCalendarSparseAndEmpty() {
        let sparse = TodayDeepeningPhase10.energyAnnualCalendar(
            points: [point(month: 10, day: 5, 500)],
            now: now, calendar: calendar)
        XCTAssertEqual(sparse.years.map(\.recordedDays), [0, 1])
        XCTAssertEqual(sparse.years[1].quarterMedianKcal,
                       [nil, nil, nil, 500])
        XCTAssertTrue(sparse.years[0].lineText.contains("没有活动能量记录"))
        XCTAssertTrue(sparse.summaryLine.contains("两年不直接比多少"))

        let empty = TodayDeepeningPhase10.energyAnnualCalendar(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.yearsWithData, 0)
        XCTAssertTrue(empty.summaryLine
            .contains("上一年与本年至今没有可读取的完整日活动能量记录"))
        XCTAssertTrue(empty.summaryLine.contains("没有记录不等于没活动"))
    }
}

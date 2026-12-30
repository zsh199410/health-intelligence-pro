import XCTest
@testable import HealthCore

final class PanoramaDeepeningTests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    /// 固定「现在」：2026-12-17 12:00（上海）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17,
                                           hour: 12))!
    }

    /// daysAgo 天前中午的一个趋势点。
    private func point(daysAgo: Int, value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!,
                   value: value)
    }

    private func category(_ name: String, points: [TrendPoint],
                          readFailed: Bool = false) -> PanoramaDeepening.CategoryInput {
        .init(name: name, points: points, readFailed: readFailed,
              formatValue: { "\(Int($0.rounded()))" })
    }

    func testCoverageMatrixMonthStates() {
        let full = (0...20).map { point(daysAgo: $0, value: 60) }       // 21 天
        let partial = (0...11).map { point(daysAgo: $0, value: 50) }    // 12 天
        let sparse = [10, 11, 12].map { point(daysAgo: $0, value: 98) } // 3 天
        let rows = PanoramaDeepening.coverageMatrix(
            categories: [category("静息心率", points: full),
                         category("HRV", points: partial),
                         category("血氧", points: sparse),
                         category("呼吸频率", points: []),
                         category("腕温", points: [], readFailed: true)],
            range: .month, now: now, calendar: calendar)
        XCTAssertEqual(rows.count, 5)
        XCTAssertEqual(rows[0].recordedDays, 21)
        XCTAssertEqual(rows[0].statusText, "覆盖较全") // 21/30 = 70%
        XCTAssertTrue(rows[0].line.contains("有记录 21/30 天（70%）"))
        XCTAssertTrue(rows[0].line.contains("最近记录今天"))
        XCTAssertEqual(rows[1].statusText, "部分覆盖") // 12/30 = 40%
        XCTAssertEqual(rows[2].statusText, "记录较少") // 3/30 = 10%
        XCTAssertEqual(rows[2].lastAgeDays, 10)
        XCTAssertTrue(rows[2].line.contains("已 10 天未更新"))
        XCTAssertEqual(rows[3].statusText, "暂无记录")
        XCTAssertTrue(rows[3].line.contains("缺失不等于正常"))
        XCTAssertEqual(rows[4].statusText, "读取失败")
        XCTAssertTrue(rows[4].line.contains("不等于没有记录"))

        let summary = PanoramaDeepening.coverageSummary(rows: rows, range: .month)
        XCTAssertTrue(summary.contains("5 类指标中覆盖较全 1 类、部分覆盖 1 类、记录较少 1 类、暂无记录 1 类、读取失败 1 类"))
        XCTAssertTrue(summary.contains("不代表身体好坏"))
    }

    func testCoverageWeekRangeAndReadFailedWithPoints() {
        let five = (0...4).map { point(daysAgo: $0, value: 60) } // 5/7 ≈ 71%
        let rows = PanoramaDeepening.coverageMatrix(
            categories: [category("静息心率", points: five),
                         category("HRV", points: five, readFailed: true)],
            range: .week, now: now, calendar: calendar)
        XCTAssertEqual(rows[0].statusText, "覆盖较全")
        XCTAssertTrue(rows[0].line.contains("有记录 5/7 天（71%）"))
        XCTAssertEqual(rows[1].statusText, "读取失败")
        XCTAssertTrue(rows[1].line.contains("覆盖可能不完整"))
    }

    func testFluctuationHintFlagsJump() {
        // 静息心率此前 13 天均为 60，今天 78：跳变 +30%，偏离中位数 +30%。
        var resting = (1...13).map { point(daysAgo: $0, value: 60) }
        resting.append(point(daysAgo: 0, value: 78))
        let stable = (0...13).map { point(daysAgo: $0, value: 50) }
        let hints = PanoramaDeepening.fluctuationHints(
            categories: [category("静息心率", points: resting),
                         category("HRV", points: stable)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("静息心率今天单日由 60 变为 78（+30%）"))
        XCTAssertTrue(hints[0].contains("只提示留意与复测，不作诊断"))
        XCTAssertTrue(hints[0].contains("及时就医"))
    }

    func testFluctuationSmallJumpNotFlagged() {
        var resting = (1...13).map { point(daysAgo: $0, value: 60) }
        resting.append(point(daysAgo: 0, value: 66)) // +10%，未达阈值
        let hints = PanoramaDeepening.fluctuationHints(
            categories: [category("静息心率", points: resting)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("未见明显单日跳变（已判断 1 类）"))
        XCTAssertTrue(hints[0].contains("不等于一切正常"))
    }

    func testFluctuationGapDayNotAdjacent() {
        // 昨天缺测：60（2 天前）→ 90（今天）隔天，不算相邻跳变。
        var resting = (2...13).map { point(daysAgo: $0, value: 60) }
        resting.append(point(daysAgo: 0, value: 90))
        let hints = PanoramaDeepening.fluctuationHints(
            categories: [category("静息心率", points: resting)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("未见明显单日跳变"))
    }

    func testFluctuationInsufficientData() {
        let few = (0...2).map { point(daysAgo: $0, value: 60) }
        let hints = PanoramaDeepening.fluctuationHints(
            categories: [category("静息心率", points: few),
                         category("HRV", points: [], readFailed: true)],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 1)
        XCTAssertTrue(hints[0].contains("记录都不足 8 天"))
        XCTAssertTrue(hints[0].contains("暂不能判断单日波动"))
    }

    func testFluctuationLimitAndOrder() {
        func jumping(_ today: Double) -> [TrendPoint] {
            var points = (1...13).map { point(daysAgo: $0, value: 100) }
            points.append(point(daysAgo: 0, value: today))
            return points
        }
        // 三类跳变 +30% / +50% / +40%，只取幅度最大的两类且降序。
        let hints = PanoramaDeepening.fluctuationHints(
            categories: [category("甲", points: jumping(130)),
                         category("乙", points: jumping(150)),
                         category("丙", points: jumping(140))],
            now: now, calendar: calendar)
        XCTAssertEqual(hints.count, 2)
        XCTAssertTrue(hints[0].contains("乙今天单日由 100 变为 150（+50%）"))
        XCTAssertTrue(hints[1].contains("丙今天单日由 100 变为 140（+40%）"))
    }
}

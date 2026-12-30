import XCTest
@testable import HealthCore

final class HeartDeepeningPhase40Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五，近 175 个
    /// 完整日为 2026-06-26–12-17，此前 175 个完整日为
    /// 2026-01-02–06-25，今天不进窗口）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    /// 无默认参数，调用处逐个显式传全（145 教训）。
    private func point(_ year: Int, _ month: Int, _ day: Int,
                       _ hour: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(
            from: DateComponents(year: year, month: month, day: day,
                                 hour: hour))!,
                   value: value)
    }

    // MARK: - 心率近175天对照

    func testHeartRateRolling175() {
        // 此前175天 68/70/72 中位 70、范围 68 至 72、3 天；
        // 近175天 72/76/78/80 中位 77、范围 72 至 80、4 天，
        // 高 7 次/分且天数不同提示；窗口之前/今天/未来各 1
        let points = [
            point(2026, 4, 24, 8, 68),
            point(2026, 6, 24, 8, 70),
            point(2026, 6, 25, 23, 72),
            point(2026, 8, 7, 8, 72),
            point(2026, 12, 5, 8, 76),
            point(2026, 12, 12, 8, 78),
            point(2026, 12, 17, 23, 80),
            point(2026, 1, 1, 23, 66), // 窗口之前
            point(2026, 12, 18, 8, 74),  // 今天不进窗口
            point(2026, 12, 19, 8, 74),  // 未来排除
        ]
        let result = HeartRateRolling175.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.prior.recordedDays, 3)
        XCTAssertEqual(result.prior.pointCount, 3)
        XCTAssertEqual(result.prior.medianValue, 70)
        XCTAssertEqual(result.prior.minValue, 68)
        XCTAssertEqual(result.prior.maxValue, 72)
        XCTAssertEqual(result.recent.recordedDays, 4)
        XCTAssertEqual(result.recent.pointCount, 4)
        XCTAssertEqual(result.recent.medianValue, 77)
        XCTAssertEqual(result.recent.minValue, 72)
        XCTAssertEqual(result.recent.maxValue, 80)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 1)
        XCTAssertTrue(result.recent.lineText(label: "近175天")
            .contains("有记录 4/175 天"))
        XCTAssertTrue(result.recent.lineText(label: "近175天")
            .contains("中位数 77 次/分"))
        XCTAssertTrue(result.recent.lineText(label: "近175天")
            .contains("范围 72 至 80 次/分"))
        XCTAssertTrue(result.prior.lineText(label: "此前175天")
            .contains("中位数 70 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不按自然周切分"))
        XCTAssertTrue(result.summaryLine.contains("每段 175 天"))
        XCTAssertTrue(result.summaryLine.contains(
            "中位数仍可能被连续二十二二十三周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains("三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照"))
        XCTAssertTrue(result.summaryLine.contains("比 168 天窗稍稳"))
        XCTAssertTrue(result.summaryLine.contains("日汇总点按归日计入"))
        XCTAssertTrue(result.summaryLine.contains("近175天高约 7 次/分"))
        XCTAssertTrue(result.summaryLine.contains("两段有记录天数不同"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("不判断哪段更好"))
        XCTAssertTrue(result.summaryLine.contains(
            "窗口之前 1 条、今天 1 条、未来 1 条未计入"))
    }

    // MARK: - 血氧近175天对照

    func testOxygenRolling175() {
        // 此前175天 97/98/99 中位 98、最低 97、3 天；
        // 近175天 95/96/94 及同日 92，中位 94.5、最低 92、
        // 3 天 4 条，低 3.5%，天数相同无天数不同提示
        let points = [
            point(2026, 6, 23, 8, 97),
            point(2026, 6, 24, 8, 98),
            point(2026, 6, 25, 8, 99),
            point(2026, 12, 5, 8, 95),
            point(2026, 12, 9, 8, 96),
            point(2026, 12, 15, 8, 94),
            point(2026, 12, 15, 20, 92),
        ]
        let result = OxygenRolling175.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.prior.recordedDays, 3)
        XCTAssertEqual(result.prior.medianValue, 98)
        XCTAssertEqual(result.prior.minValue, 97)
        XCTAssertEqual(result.prior.maxValue, 99)
        XCTAssertEqual(result.recent.recordedDays, 3)
        XCTAssertEqual(result.recent.pointCount, 4)
        XCTAssertEqual(result.recent.medianValue, 94.5)
        XCTAssertEqual(result.recent.minValue, 92)
        XCTAssertEqual(result.recent.maxValue, 96)
        XCTAssertEqual(result.beforeWindowPoints, 0)
        XCTAssertEqual(result.todayPoints, 0)
        XCTAssertEqual(result.futurePoints, 0)
        XCTAssertTrue(result.recent.lineText(label: "近175天")
            .contains("中位数 94.5%"))
        XCTAssertTrue(result.recent.lineText(label: "近175天")
            .contains("最低 92.0%"))
        XCTAssertTrue(result.summaryLine.contains("近175天低约 3.5%"))
        XCTAssertFalse(result.summaryLine.contains("两段有记录天数不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "最低值只是该段记录里的最低一条"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
        XCTAssertTrue(result.summaryLine.contains(
            "中位数仍可能被连续二十二二十三周的测量左右"))
        XCTAssertTrue(result.summaryLine.contains("比 168 天窗稍稳"))
        XCTAssertTrue(result.summaryLine.contains("三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照"))
    }

    // MARK: - 段边界

    func testSegmentBoundaries() {
        // 01-01 23 时窗口之前、01-02 零点此前段首日、
        // 06-25 23 时此前段末日、06-26 零点近段首日、
        // 12-17 23 时近段末日、12-18 零点今天；
        // 两段各 2 条中位同为 70、天数相同
        let points = [
            point(2026, 1, 1, 23, 60),
            point(2026, 1, 2, 0, 70),
            point(2026, 6, 25, 23, 70),
            point(2026, 6, 26, 0, 70),
            point(2026, 12, 17, 23, 70),
            point(2026, 12, 18, 0, 99),
        ]
        let result = HeartRateRolling175.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.prior.pointCount, 2)
        XCTAssertEqual(result.prior.recordedDays, 2)
        XCTAssertEqual(result.prior.medianValue, 70)
        XCTAssertEqual(result.recent.pointCount, 2)
        XCTAssertEqual(result.recent.recordedDays, 2)
        XCTAssertEqual(result.recent.medianValue, 70)
        XCTAssertEqual(result.beforeWindowPoints, 1)
        XCTAssertEqual(result.todayPoints, 1)
        XCTAssertEqual(result.futurePoints, 0)
        XCTAssertTrue(result.summaryLine.contains("两段中位数相同（70 次/分）"))
        XCTAssertFalse(result.summaryLine.contains("两段有记录天数不同"))
        XCTAssertTrue(result.summaryLine.contains(
            "窗口之前 1 条、今天 1 条未计入"))
    }

    // MARK: - 锚点-only、单段与空态

    func testAnchoredOnlyOneSegmentAndEmpty() {
        // 真实页面形状：只有零点日汇总锚点也能按归日分段；
        // 只有近175天时此前段点名不能对照、不报相差
        let anchored = [
            point(2026, 8, 7, 0, 72),
            point(2026, 12, 17, 0, 74),
        ]
        let heartRate = HeartRateRolling175.summarize(
            points: anchored, now: now, calendar: calendar)
        XCTAssertEqual(heartRate.recent.recordedDays, 2)
        XCTAssertEqual(heartRate.recent.medianValue, 73)
        XCTAssertNil(heartRate.prior.medianValue)
        XCTAssertNil(heartRate.prior.minValue)
        XCTAssertNil(heartRate.prior.maxValue)
        XCTAssertTrue(heartRate.prior.lineText(label: "此前175天")
            .contains("暂不能判断该段心率"))
        XCTAssertTrue(heartRate.summaryLine.contains(
            "此前175天暂无心率记录，两段不能对照"))
        XCTAssertFalse(heartRate.summaryLine.contains("高约"))
        XCTAssertFalse(heartRate.summaryLine.contains("低约"))

        let oxygen = OxygenRolling175.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertNil(oxygen.recent.medianValue)
        XCTAssertNil(oxygen.prior.medianValue)
        XCTAssertNil(oxygen.recent.minValue)
        XCTAssertNil(oxygen.prior.minValue)
        XCTAssertNil(oxygen.recent.maxValue)
        XCTAssertNil(oxygen.prior.maxValue)
        XCTAssertTrue(oxygen.summaryLine.contains("两段暂无血氧记录"))
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}

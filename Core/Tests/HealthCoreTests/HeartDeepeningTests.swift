import XCTest
@testable import HealthCore

final class HeartDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 9))!
    }
    private func point(daysAgo: Double, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: now.addingTimeInterval(-daysAgo * 86400), value: value)
    }

    func testZoneDwellCountsRunsAndRecentWeek() {
        let dwell = HeartRateZoneDwell.summarize(points: [
            point(daysAgo: 0, 105), point(daysAgo: 1, 102), point(daysAgo: 2, 101),
            point(daysAgo: 3, 85), point(daysAgo: 5, 75), point(daysAgo: 6, 72),
            point(daysAgo: 10, 58), point(daysAgo: -1, 130), point(daysAgo: 40, 130)
        ], now: now, calendar: calendar)
        XCTAssertEqual(dwell.recordedDays, 7)
        XCTAssertEqual(dwell.zones.map(\.dayCount), [1, 2, 1, 3])
        XCTAssertEqual(dwell.zones[3].longestRunDays, 3)
        XCTAssertEqual(dwell.zones[1].longestRunDays, 2)
        XCTAssertEqual(dwell.zones[3].share, 3.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(dwell.zones[3].lineText, "3 天 · 占 43% · 最长连续 3 天")
        XCTAssertEqual(dwell.recentWeekRecordedDays, 6)
        XCTAssertEqual(dwell.recentWeekElevatedDays, 3)
        XCTAssertTrue(dwell.summaryLine.contains("不是一天内在各区间的停留时长"))
    }

    func testZoneDwellGapBreaksRunAndEmpty() {
        let dwell = HeartRateZoneDwell.summarize(points: [
            point(daysAgo: 0, 110), point(daysAgo: 2, 110)
        ], now: now, calendar: calendar)
        XCTAssertEqual(dwell.zones[3].longestRunDays, 1)
        let empty = HeartRateZoneDwell.summarize(points: [], now: now, calendar: calendar)
        XCTAssertEqual(empty.recordedDays, 0)
        XCTAssertNil(empty.recentWeekElevatedDays)
        XCTAssertTrue(empty.summaryLine.contains("不代表心率正常"))
    }

    func testRestingTrendWeekDeltaAndTypicalRange() {
        var points: [TrendPoint] = []
        for daysAgo in 7...13 { points.append(point(daysAgo: Double(daysAgo), 60)) }
        for daysAgo in 0...6 { points.append(point(daysAgo: Double(daysAgo), 63)) }
        let trend = RestingHeartRateTrend.summarize(points: points, now: now, calendar: calendar)
        XCTAssertEqual(trend.recordedDays, 14)
        XCTAssertEqual(trend.latestValue, 63)
        XCTAssertEqual(trend.recentWeekMedian, 63)
        XCTAssertEqual(trend.priorWeekMedian, 60)
        XCTAssertEqual(trend.weekDelta, 3)
        XCTAssertEqual(trend.typicalLow, 60)
        XCTAssertEqual(trend.typicalHigh, 63)
        XCTAssertTrue(trend.lineText.contains("比此前 7 天高 3 次/分"))
        XCTAssertTrue(trend.lineText.contains("个人常见范围 60–63 次/分"))
    }

    func testRestingTrendSlopeExactAndInsufficient() {
        // 15 天每天升 1 次/分，斜率恰为每周 7 次/分。
        let points = (0...14).map { point(daysAgo: Double($0), 70 - Double($0)) }
        let trend = RestingHeartRateTrend.summarize(points: points, now: now, calendar: calendar)
        XCTAssertEqual(trend.slopePerWeek ?? 0, 7, accuracy: 0.001)
        XCTAssertTrue(trend.lineText.contains("平均每周升 7.0 次/分"))
        let few = RestingHeartRateTrend.summarize(
            points: [point(daysAgo: 0, 62), point(daysAgo: 1, 61)],
            now: now, calendar: calendar)
        XCTAssertNil(few.weekDelta)
        XCTAssertNil(few.typicalLow)
        XCTAssertNil(few.slopePerWeek)
        XCTAssertTrue(few.lineText.contains("暂不比较周变化"))
        let empty = RestingHeartRateTrend.summarize(points: [], now: now, calendar: calendar)
        XCTAssertTrue(empty.lineText.contains("没有记录不代表异常"))
    }

    func testNightVitalsFractionOxygenAndWeekCompare() {
        var oxygen: [TrendPoint] = []
        var respiratory: [TrendPoint] = []
        for daysAgo in 7...13 {
            oxygen.append(point(daysAgo: Double(daysAgo), 0.96))
            respiratory.append(point(daysAgo: Double(daysAgo), 14))
        }
        for daysAgo in 0...6 {
            oxygen.append(point(daysAgo: Double(daysAgo), 0.97))
            respiratory.append(point(daysAgo: Double(daysAgo), 15))
        }
        let trend = NightVitalsTrend.summarize(
            oxygenPoints: oxygen, respiratoryPoints: respiratory,
            latestNightOxygen: 0.95, latestNightRespiratory: nil,
            now: now, calendar: calendar)
        XCTAssertEqual(trend.oxygen.recordedDays, 14)
        XCTAssertEqual(trend.oxygen.medianDaily ?? 0, 96.5, accuracy: 0.001)
        XCTAssertEqual(trend.oxygen.latestNight, 95)
        XCTAssertTrue(trend.oxygen.lineText.contains("日均中位数 97 %"))
        XCTAssertTrue(trend.oxygen.lineText.contains("最近一夜睡眠中最新样本 95 %"))
        XCTAssertTrue(trend.oxygen.lineText.contains("不等于夜间水平"))
        XCTAssertEqual(trend.respiratory.medianDaily, 14.5)
        XCTAssertTrue(trend.respiratory.lineText.contains("近 7 天中位数比此前 7 天高 1.0 次/分"))
        XCTAssertTrue(trend.respiratory.lineText.contains("最近一夜没有睡眠窗内样本"))
    }

    func testNightVitalsEmpty() {
        let trend = NightVitalsTrend.summarize(
            oxygenPoints: [], respiratoryPoints: [],
            latestNightOxygen: nil, latestNightRespiratory: nil,
            now: now, calendar: calendar)
        XCTAssertNil(trend.oxygen.medianDaily)
        XCTAssertTrue(trend.oxygen.lineText.contains("不代表正常"))
        XCTAssertTrue(trend.respiratory.lineText.contains("不代表正常"))
    }
}

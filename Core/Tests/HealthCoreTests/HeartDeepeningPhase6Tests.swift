import XCTest
@testable import HealthCore

final class HeartDeepeningPhase6Tests: XCTestCase {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.firstWeekday = 2
        return cal
    }

    /// 固定「现在」：2026-12-18 12:00（上海，周五）。
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 18,
                                           hour: 12))!
    }

    private func point(daysAgo: Int, _ value: Double) -> TrendPoint {
        TrendPoint(recordedAt: calendar.date(byAdding: .day, value: -daysAgo,
                                             to: now)!, value: value)
    }

    // MARK: - 心率年龄分布

    func testHeartRateAgeDistribution() {
        // 四档天数 [3,2,2,3]，近 7 天中位数 76、90 天及以上前 70
        let points = [point(daysAgo: 1, 74), point(daysAgo: 2, 76),
                      point(daysAgo: 3, 78),
                      point(daysAgo: 10, 72), point(daysAgo: 20, 72),
                      point(daysAgo: 40, 71), point(daysAgo: 60, 71),
                      point(daysAgo: 100, 68), point(daysAgo: 120, 70),
                      point(daysAgo: 150, 72),
                      point(daysAgo: -1, 99)]
        let result = HeartRateAgeDistribution.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.recordedDays), [3, 2, 2, 3])
        XCTAssertEqual(result.buckets.map(\.sharePercent), [30, 20, 20, 30])
        XCTAssertEqual(result.buckets[0].medianDaily, 76)
        XCTAssertEqual(result.buckets[3].medianDaily, 70)
        XCTAssertEqual(result.totalDays, 10)
        XCTAssertEqual(result.latestAgeDays, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.buckets[0].lineText.contains("近 7 天"))
        XCTAssertTrue(result.summaryLine.contains("最近一次日均心率记录在 1 天前"))
        XCTAssertTrue(result.summaryLine.contains("比 90 天及以上前高约 6 次/分"))
        XCTAssertTrue(result.summaryLine.contains("不证明身体变化"))
        XCTAssertTrue(result.summaryLine.contains("1 条记录时间在未来"))
    }

    // MARK: - 血氧年龄分布

    func testOxygenAgeDistribution() {
        // 四档天数 [3,2,2,3]，近 7 天中位数 98、90 天及以上前 96
        let points = [point(daysAgo: 1, 97), point(daysAgo: 2, 98),
                      point(daysAgo: 3, 99),
                      point(daysAgo: 10, 97), point(daysAgo: 20, 97),
                      point(daysAgo: 40, 96), point(daysAgo: 60, 96),
                      point(daysAgo: 100, 95), point(daysAgo: 120, 96),
                      point(daysAgo: 150, 97),
                      point(daysAgo: -1, 99)]
        let result = OxygenAgeDistribution.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.recordedDays), [3, 2, 2, 3])
        XCTAssertEqual(result.buckets.map(\.sharePercent), [30, 20, 20, 30])
        XCTAssertEqual(result.buckets[0].medianDaily, 98)
        XCTAssertEqual(result.buckets[0].minDaily, 97)
        XCTAssertEqual(result.buckets[3].medianDaily, 96)
        XCTAssertEqual(result.buckets[3].minDaily, 95)
        XCTAssertEqual(result.latestAgeDays, 1)
        XCTAssertEqual(result.futureExcluded, 1)
        XCTAssertTrue(result.buckets[3].lineText.contains("最低日均 95.0%"))
        XCTAssertTrue(result.summaryLine.contains("比 90 天及以上前高约 2.0 个百分点"))
        XCTAssertTrue(result.summaryLine.contains("不是夜间最低值"))
        XCTAssertTrue(result.summaryLine.contains("不套外部阈值"))
    }

    // MARK: - 边界与空态

    func testAgeBoundariesAndInsufficient() {
        // 年龄 6/7/29/30/89/90 天分档 [1,2,2,1]，两端不足 3 天不对照
        let points = [6, 7, 29, 30, 89, 90].map { point(daysAgo: $0, 70) }
        let result = HeartRateAgeDistribution.summarize(
            points: points, now: now, calendar: calendar)
        XCTAssertEqual(result.buckets.map(\.recordedDays), [1, 2, 2, 1])
        XCTAssertEqual(result.latestAgeDays, 6)
        XCTAssertTrue(result.summaryLine.contains("各满 3 天记录才对照"))
    }

    func testEmpty() {
        let heartRate = HeartRateAgeDistribution.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(heartRate.totalDays, 0)
        XCTAssertNil(heartRate.latestAgeDays)
        XCTAssertTrue(heartRate.buckets.allSatisfy {
            $0.lineText.contains("没有记录")
        })
        XCTAssertTrue(heartRate.summaryLine.contains("不代表心率正常"))
        let oxygen = OxygenAgeDistribution.summarize(
            points: [], now: now, calendar: calendar)
        XCTAssertEqual(oxygen.totalDays, 0)
        XCTAssertTrue(oxygen.summaryLine.contains("不代表血氧正常"))
    }
}

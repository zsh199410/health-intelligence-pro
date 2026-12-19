import XCTest
@testable import HealthCore

final class BodyPanoramaDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func points(days: ClosedRange<Int>, value: Double) -> [TrendPoint] {
        days.map { TrendPoint(recordedAt: date(day: $0), value: value) }
    }

    func testRangeSeriesWeekExcludesOlderDays() {
        let now = date(day: 28, hour: 12)
        let all = points(days: 1...28, value: 60)
        let week = BodyPanorama.rangeSeries(points: all, range: .week,
                                            now: now, calendar: calendar)
        let month = BodyPanorama.rangeSeries(points: all, range: .month,
                                             now: now, calendar: calendar)
        XCTAssertLessThan(week.count, month.count)
        XCTAssertTrue(week.allSatisfy { $0.recordedAt >= date(day: 21, hour: 12) })
        XCTAssertEqual(month.count, 28)
    }

    func testWeekDeviationComparesRecentMedianToEarlierBaseline() {
        let now = date(day: 28, hour: 12)
        // 此前基线 60，近 7 天升到 72（+20%）。
        let all = points(days: 1...20, value: 60) + points(days: 22...28, value: 72)
        let line = BodyPanorama.rangeDeviationLine(points: all, range: .week,
                                                   unit: "次/分", now: now,
                                                   calendar: calendar)
        XCTAssertTrue(line.contains("近7天中位数 72 次/分"))
        XCTAssertTrue(line.contains("此前基线 60 次/分"))
        XCTAssertTrue(line.contains("+20%"))
        XCTAssertTrue(line.contains("高于个人基线"))
    }

    func testWeekDeviationInsufficientBaselineNamed() {
        let now = date(day: 10, hour: 12)
        let all = points(days: 4...10, value: 60)
        let line = BodyPanorama.rangeDeviationLine(points: all, range: .week,
                                                   unit: "次/分", now: now,
                                                   calendar: calendar)
        XCTAssertTrue(line.contains("数据不足"))
        XCTAssertTrue(line.contains("此前基线需至少 7 天"))
    }

    func testMonthDeviationMatchesExistingBaselineWording() {
        let now = date(day: 28, hour: 12)
        let all = points(days: 1...27, value: 60)
            + [TrendPoint(recordedAt: date(day: 28), value: 70)]
        let line = BodyPanorama.rangeDeviationLine(points: all, range: .month,
                                                   unit: "次/分", now: now,
                                                   calendar: calendar)
        XCTAssertTrue(line.contains("最近 70 次/分"))
        XCTAssertTrue(line.contains("个人基线 60 次/分"))
        XCTAssertTrue(line.contains("高于个人基线"))
    }

    func testSustainedDeviationAlertFiresWithEvidence() {
        let now = date(day: 28, hour: 12)
        let all = points(days: 1...25, value: 60) + points(days: 26...28, value: 72)
        let alert = BodyPanorama.sustainedDeviationAlert(
            categories: [.init(name: "静息心率", points: all,
                               formatValue: { "\(Int($0)) 次/分" })],
            now: now, calendar: calendar)
        XCTAssertTrue(alert?.contains("静息心率已连续 3 天高于") == true)
        XCTAssertTrue(alert?.contains("基线 60 次/分") == true)
        XCTAssertTrue(alert?.contains("不是诊断") == true)
        XCTAssertTrue(alert?.contains("就医") == true)
    }

    func testSustainedDeviationAlertSilentWhenNotSustainedOrStale() {
        let now = date(day: 28, hour: 12)
        // 只有 2 天偏高、第 3 天回到基线：不提醒。
        let brief = points(days: 1...25, value: 60)
            + points(days: 26...27, value: 72)
            + [TrendPoint(recordedAt: date(day: 28), value: 61)]
        XCTAssertNil(BodyPanorama.sustainedDeviationAlert(
            categories: [.init(name: "静息心率", points: brief,
                               formatValue: { "\(Int($0))" })],
            now: now, calendar: calendar))
        // 连续偏高但已是 5 天前的事：过期不提醒。
        let stale = points(days: 1...20, value: 60) + points(days: 21...23, value: 72)
        XCTAssertNil(BodyPanorama.sustainedDeviationAlert(
            categories: [.init(name: "静息心率", points: stale,
                               formatValue: { "\(Int($0))" })],
            now: now, calendar: calendar))
        // 基线天数不足：不提醒。
        let short = points(days: 22...25, value: 60) + points(days: 26...28, value: 72)
        XCTAssertNil(BodyPanorama.sustainedDeviationAlert(
            categories: [.init(name: "静息心率", points: short,
                               formatValue: { "\(Int($0))" })],
            now: now, calendar: calendar))
    }

    func testAssociationInsufficientPairsNamed() {
        let now = date(day: 28, hour: 12)
        let line = BodyPanorama.sleepRecoveryAssociationLine(
            sleepMinutes: points(days: 25...27, value: 420),
            nextDayRestingHeartRate: points(days: 26...28, value: 60),
            steps: [], regularity: nil, now: now, calendar: calendar)
        XCTAssertTrue(line.contains("规律性数据不足"))
        XCTAssertTrue(line.contains("样本不足"))
        XCTAssertTrue(line.contains("需至少 7 对"))
    }

    func testAssociationNegativeDirectionWithoutCausality() {
        let now = date(day: 28, hour: 12)
        // 睡得越长，次日静息心率越低：8 对配对。
        var sleep: [TrendPoint] = []
        var heartRate: [TrendPoint] = []
        for index in 0..<8 {
            sleep.append(TrendPoint(recordedAt: date(day: 18 + index),
                                    value: 360 + Double(index) * 20))
            heartRate.append(TrendPoint(recordedAt: date(day: 19 + index),
                                        value: 70 - Double(index) * 2))
        }
        let regularity = SleepTimingVariation(
            observedDays: 7, adjacentPairs: 6,
            medianOnsetChange: 32, medianWakeChange: 58)
        let line = BodyPanorama.sleepRecoveryAssociationLine(
            sleepMinutes: sleep, nextDayRestingHeartRate: heartRate,
            steps: points(days: 22...28, value: 8000),
            regularity: regularity, now: now, calendar: calendar)
        XCTAssertTrue(line.contains("入睡时刻变动中位数 32 分钟"))
        XCTAssertTrue(line.contains("次日静息心率往往较低"))
        XCTAssertTrue(line.contains("不代表因果"))
        XCTAssertTrue(line.contains("步数日中位数约 8,000 步"))
    }
}

import XCTest
@testable import HealthCore

final class BodyPanoramaTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testDailySeriesUsesDailyMedianAndDropsInvalid() {
        let now = date(day: 14, hour: 12)
        let points = [
            TrendPoint(recordedAt: date(day: 13, hour: 7), value: 60),
            TrendPoint(recordedAt: date(day: 13, hour: 9), value: 64),
            TrendPoint(recordedAt: date(day: 13, hour: 11), value: 68),
            TrendPoint(recordedAt: date(day: 14, hour: 7), value: 0),
            TrendPoint(recordedAt: date(day: 14, hour: 8), value: .nan),
            TrendPoint(recordedAt: date(day: 14, hour: 9), value: 70),
            TrendPoint(recordedAt: date(day: 20), value: 99)
        ]
        let series = BodyPanorama.dailySeries(points: points, now: now, calendar: calendar)
        XCTAssertEqual(series.map(\.value), [64, 70])
    }

    func testSparklineFractions() {
        XCTAssertEqual(BodyPanorama.sparklineFractions(values: [10, 20, 30]), [0, 0.5, 1])
        XCTAssertEqual(BodyPanorama.sparklineFractions(values: [42]), [0.5])
        XCTAssertEqual(BodyPanorama.sparklineFractions(values: [5, 5]), [0.5, 0.5])
        XCTAssertTrue(BodyPanorama.sparklineFractions(values: []).isEmpty)
        XCTAssertTrue(BodyPanorama.sparklineFractions(values: [1, .infinity]).isEmpty)
    }

    func testDeviationLineInsufficientAndSufficient() {
        let insufficient = BaselineSummary(direction: .insufficient, current: 62,
                                           baseline: nil, percentageChange: nil,
                                           uniqueDays: 3, measuredAt: date(day: 14))
        let line = BodyPanorama.deviationLine(summary: insufficient, unit: "次/分")
        XCTAssertTrue(line.contains("数据不足"))
        XCTAssertTrue(line.contains("3 天"))

        let higher = BaselineSummary(direction: .higher, current: 70, baseline: 60,
                                     percentageChange: 10.0 / 60.0, uniqueDays: 20,
                                     measuredAt: date(day: 14))
        let higherLine = BodyPanorama.deviationLine(summary: higher, unit: "次/分")
        XCTAssertTrue(higherLine.contains("70 次/分"))
        XCTAssertTrue(higherLine.contains("基线 60"))
        XCTAssertTrue(higherLine.contains("+17%"))
        XCTAssertTrue(higherLine.contains("高于个人基线"))
    }

    func testRecoveryDriverLinesDirection() {
        // 30 天历史 HRV 高、静息心率低；今天 HRV 低、静息心率高。
        var sdnn: [TrendPoint] = []
        var bpm: [TrendPoint] = []
        for day in 1...13 {
            sdnn.append(TrendPoint(recordedAt: date(day: day), value: 60))
            bpm.append(TrendPoint(recordedAt: date(day: day), value: 58))
        }
        sdnn.append(TrendPoint(recordedAt: date(day: 14, hour: 7), value: 40))
        bpm.append(TrendPoint(recordedAt: date(day: 14, hour: 7), value: 72))
        let day = AutonomicRecoveryDay(restingSDNN: sdnn, restingBPM: bpm,
                                      asOf: date(day: 14, hour: 12), calendar: calendar)
        let lines = BodyPanorama.recoveryDriverLines(day: day)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("HRV SDNN"))
        XCTAssertTrue(lines[0].contains("往负荷偏高推"))
        XCTAssertTrue(lines[1].contains("静息心率"))
        XCTAssertTrue(lines[1].contains("往负荷偏高推"))
    }

    func testRecoveryDriverLinesMissing() {
        let day = AutonomicRecoveryDay(restingSDNN: [], restingBPM: [],
                                      asOf: date(day: 14, hour: 12), calendar: calendar)
        let lines = BodyPanorama.recoveryDriverLines(day: day)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines.allSatisfy { $0.contains("没有参与判断") })
    }

    func testWatchComparisonLine() {
        let same = BodyPanorama.watchComparisonLine(pulseRate: 72, watchRate: 72, watchDetail: nil)
        XCTAssertTrue(same?.contains("与把脉一致") == true)
        let higher = BodyPanorama.watchComparisonLine(pulseRate: 76, watchRate: 72,
                                                      watchDetail: "手表 08:00")
        XCTAssertTrue(higher?.contains("把脉比手表高 4 次/分") == true)
        XCTAssertTrue(higher?.contains("不同时间测量") == true)
        let missing = BodyPanorama.watchComparisonLine(pulseRate: 72, watchRate: nil, watchDetail: nil)
        XCTAssertTrue(missing?.contains("暂无手表最近心率") == true)
        XCTAssertNil(BodyPanorama.watchComparisonLine(pulseRate: nil, watchRate: 72, watchDetail: nil))
    }

    func testSevenDayTendencyLine() {
        let now = date(day: 14, hour: 12)
        let history: [(date: Date, primary: String)] = [
            (date(day: 10), "气虚质"),
            (date(day: 12), "气虚质"),
            (date(day: 13), "阳虚质"),
            (date(day: 1), "痰湿质")
        ]
        let line = BodyPanorama.sevenDayTendencyLine(history: history,
                                                     currentPrimary: "气虚质",
                                                     now: now, calendar: calendar)
        XCTAssertTrue(line?.contains("近 7 天把脉 3 次") == true)
        XCTAssertTrue(line?.contains("常见倾向 气虚质（2/3 次）") == true)
        XCTAssertTrue(line?.contains("本次与常见倾向一致") == true)

        let different = BodyPanorama.sevenDayTendencyLine(history: history,
                                                          currentPrimary: "阴虚质",
                                                          now: now, calendar: calendar)
        XCTAssertTrue(different?.contains("与常见倾向不同") == true)
        XCTAssertNil(BodyPanorama.sevenDayTendencyLine(history: [], currentPrimary: "气虚质",
                                                       now: now, calendar: calendar))
    }

    func testPriorityRetestHint() {
        XCTAssertNil(BodyPanorama.priorityRetestHint(
            confidenceText: "倾向可信度：中。", hasWatchData: false,
            questionnaireDone: false, historyCount: 0))
        let watchFirst = BodyPanorama.priorityRetestHint(
            confidenceText: "倾向可信度：低，戴手表同步后再测更准。", hasWatchData: false,
            questionnaireDone: false, historyCount: 0)
        XCTAssertTrue(watchFirst?.contains("戴手表同步") == true)
        let questionnaire = BodyPanorama.priorityRetestHint(
            confidenceText: "倾向可信度：中低，补齐手表数据后更准。", hasWatchData: true,
            questionnaireDone: false, historyCount: 5)
        XCTAssertTrue(questionnaire?.contains("答一次体质问卷") == true)
        let moreRounds = BodyPanorama.priorityRetestHint(
            confidenceText: "倾向可信度：中低。", hasWatchData: true,
            questionnaireDone: true, historyCount: 1)
        XCTAssertTrue(moreRounds?.contains("测满 3 次") == true)
    }
}

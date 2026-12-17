import XCTest
@testable import HealthCore

final class PulseReportDeepeningTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func day(_ offset: Int, hour: Int = 8) -> Date {
        // Fixed anchor 2026-12-17 12:00 UTC minus offset days.
        let anchor = Date(timeIntervalSince1970: 1_797_508_800)
        return calendar.date(byAdding: .day, value: -offset, to: anchor)!
            .addingTimeInterval(Double(hour - 12) * 3600)
    }

    func testEvidenceGrading() {
        let strong = PulseReportDeepening.evidence(
            roundCount: 3, spread: 2, coverage: 0.99, intervalCV: 0.04,
            watchDifference: 3, priorSessionCount: 6,
            questionnaireDone: true)
        XCTAssertEqual(strong.grade, .strong)
        XCTAssertTrue(strong.missingLines.isEmpty)
        XCTAssertTrue(strong.textLines.first?.contains("不证明医学准确性") == true)

        // Single round, nothing else: no points, missing named.
        let bare = PulseReportDeepening.evidence(
            roundCount: 1, spread: nil, coverage: nil, intervalCV: nil,
            watchDifference: nil, priorSessionCount: 0,
            questionnaireDone: false)
        XCTAssertEqual(bare.grade, .insufficient)
        XCTAssertEqual(bare.missingLines.count, 4)

        // Contradicting factors score zero and are named, not hidden.
        let conflicted = PulseReportDeepening.evidence(
            roundCount: 3, spread: 8, coverage: 0.7, intervalCV: 0.12,
            watchDifference: 15, priorSessionCount: 6,
            questionnaireDone: false)
        XCTAssertEqual(conflicted.grade, .weak)
        XCTAssertTrue(conflicted.factorLines.joined().contains("超出一致范围"))
        XCTAssertTrue(conflicted.factorLines.joined().contains("不判断哪边更准"))

        let none = PulseReportDeepening.evidence(
            roundCount: 0, spread: nil, coverage: nil, intervalCV: nil,
            watchDifference: nil, priorSessionCount: 9,
            questionnaireDone: true)
        XCTAssertEqual(none.grade, .insufficient)
    }

    func testBaselineBand() {
        // Day medians 70,72,74,76,78 -> median 74, P25 72, P75 76.
        let prior: [(date: Date, rate: Double)] = [
            (day(1), 70), (day(2), 72), (day(3), 74),
            (day(4), 76), (day(5), 78),
            // Same-day extra rounds collapse into that day's median.
            (day(1, hour: 9), 71), (day(1, hour: 10), 69),
            // Older than 90 days and invalid values are excluded.
            (day(120), 120), (day(6), .nan),
        ]
        let band = PulseReportDeepening.baselineBand(
            prior: prior, currentRate: 80, now: day(0),
            calendar: calendar)
        XCTAssertEqual(band?.dayCount, 5)
        XCTAssertEqual(band?.median, 74)
        XCTAssertEqual(band?.typicalLow, 72)
        XCTAssertEqual(band?.typicalHigh, 76)
        XCTAssertEqual(band?.deviationFromMedian, 6)
        XCTAssertTrue(band?.textLines.joined().contains("不是人群正常范围") == true)
        XCTAssertNil(PulseReportDeepening.baselineShortfallLine(
            prior: prior, now: day(0), calendar: calendar))

        let few: [(date: Date, rate: Double)] = [(day(1), 72), (day(2), 73)]
        XCTAssertNil(PulseReportDeepening.baselineBand(
            prior: few, currentRate: 72, now: day(0), calendar: calendar))
        XCTAssertTrue(PulseReportDeepening.baselineShortfallLine(
            prior: few, now: day(0), calendar: calendar)?
            .contains("还差 3 天") == true)
    }

    func testContradictionLines() {
        let all = PulseReportDeepening.contradictionLines(
            spread: 8, watchDifference: -14,
            deviationFromBaselineMedian: 12,
            tendencyPrimary: "气虚质", questionnairePrimary: "湿热质")
        XCTAssertEqual(all.count, 4)
        XCTAssertTrue(all.joined().contains("不强行平均"))
        XCTAssertTrue(all.joined().contains("不判断哪边更准"))

        let calm = PulseReportDeepening.contradictionLines(
            spread: 2, watchDifference: 3,
            deviationFromBaselineMedian: 2,
            tendencyPrimary: "平和质", questionnairePrimary: "平和质")
        XCTAssertEqual(calm.count, 1)
        XCTAssertTrue(calm.first?.contains("未见明显互相矛盾") == true)

        // Missing checks are not dressed up as consistency.
        let unknown = PulseReportDeepening.contradictionLines(
            spread: nil, watchDifference: nil,
            deviationFromBaselineMedian: nil,
            tendencyPrimary: nil, questionnairePrimary: nil)
        XCTAssertTrue(unknown.first?.contains("缺失不等于一致") == true)
    }

    func testQualityComparison() {
        let current = PulseReportDeepening.SessionQuality(
            tier: .high, spread: 2, coverage: 0.99, intervalCV: 0.04)
        let previous = PulseReportDeepening.SessionQuality(
            tier: .low, spread: 8, coverage: 0.8, intervalCV: 0.12)
        let better = PulseReportDeepening.qualityComparisonLines(
            current: current, previous: previous)
        XCTAssertTrue(better.first?.contains("更好") == true)
        XCTAssertTrue(better.joined().contains("轮间差由 8 降到 2"))
        XCTAssertTrue(better.joined().contains("覆盖提高 19 个百分点"))

        let worse = PulseReportDeepening.qualityComparisonLines(
            current: previous, previous: current)
        XCTAssertTrue(worse.first?.contains("不如上次") == true)

        let first = PulseReportDeepening.qualityComparisonLines(
            current: current, previous: nil)
        XCTAssertTrue(first.first?.contains("第一次记录") == true)

        // Sub-point deltas stay silent instead of noise.
        let same = PulseReportDeepening.qualityComparisonLines(
            current: current,
            previous: .init(tier: .high, spread: 2, coverage: 0.985,
                            intervalCV: 0.045))
        XCTAssertEqual(same.count, 2)
        XCTAssertTrue(same.first?.contains("相近") == true)
    }
}

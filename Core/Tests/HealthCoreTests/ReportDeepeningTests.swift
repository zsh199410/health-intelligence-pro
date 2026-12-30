import XCTest
@testable import HealthCore

final class ReportDeepeningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
    }

    /// n 天前中午；n=1...30 落近30完整日，n=31...60 落前30完整日。
    private func daysAgo(_ n: Int) -> Date {
        calendar.date(byAdding: .day, value: -n, to: now)!
    }

    private func series(recent: Double, previous: Double,
                        recentDays: Int = 10, previousDays: Int = 10)
        -> [WeeklyHealthSummary.DayValue] {
        (1...recentDays).map { .init(date: daysAgo($0), value: recent) }
            + (31..<(31 + previousDays)).map { .init(date: daysAgo($0), value: previous) }
    }

    // MARK: 月报趋势对比

    func testMonthlyComparisonSleepRising() {
        let comparisons = ReportDeepening.monthlyComparisons(
            .init(sleepHours: series(recent: 7.5, previous: 7.0)),
            now: now, calendar: calendar)
        let sleep = comparisons[0]
        XCTAssertTrue(sleep.sufficient)
        XCTAssertEqual(sleep.recentDays, 10)
        XCTAssertEqual(sleep.previousDays, 10)
        XCTAssertEqual(sleep.recentValue ?? 0, 7.5, accuracy: 0.0001)
        XCTAssertEqual(sleep.previousValue ?? 0, 7.0, accuracy: 0.0001)
        XCTAssertEqual(sleep.percentChange ?? 0, 7.142857, accuracy: 0.001)
        XCTAssertTrue(sleep.detailLine.contains("+7.1%"))
        XCTAssertTrue(sleep.detailLine.contains("较前30天上升"))
        XCTAssertTrue(sleep.detailLine.contains("不判断好坏"))
    }

    func testMonthlyComparisonInsufficientDays() {
        let comparisons = ReportDeepening.monthlyComparisons(
            .init(restingHeartRate: series(recent: 60, previous: 62,
                                           recentDays: 6, previousDays: 10)),
            now: now, calendar: calendar)
        let resting = comparisons[2]
        XCTAssertFalse(resting.sufficient)
        XCTAssertNil(resting.percentChange)
        XCTAssertTrue(resting.detailLine.contains("近30天有记录 6 天"))
        XCTAssertTrue(resting.detailLine.contains("先不下结论"))
    }

    func testMonthlyComparisonExcludesTodayAndFuture() {
        var sleep = series(recent: 7.5, previous: 7.0)
        sleep.append(.init(date: now, value: 20))
        sleep.append(.init(date: daysAgo(-1), value: 20))
        sleep.append(.init(date: daysAgo(61), value: 1))
        let comparisons = ReportDeepening.monthlyComparisons(
            .init(sleepHours: sleep), now: now, calendar: calendar)
        XCTAssertEqual(comparisons[0].recentDays, 10)
        XCTAssertEqual(comparisons[0].previousDays, 10)
        XCTAssertEqual(comparisons[0].recentValue ?? 0, 7.5, accuracy: 0.0001)
    }

    func testMonthlyComparisonStepsSameDayTakesMaximum() {
        var steps = series(recent: 9000, previous: 6000,
                           recentDays: 7, previousDays: 7)
        steps.append(.init(date: daysAgo(1), value: 5000))
        let comparisons = ReportDeepening.monthlyComparisons(
            .init(steps: steps), now: now, calendar: calendar)
        let stepComparison = comparisons[1]
        XCTAssertTrue(stepComparison.sufficient)
        XCTAssertEqual(stepComparison.recentDays, 7)
        XCTAssertEqual(stepComparison.recentValue ?? 0, 9000, accuracy: 0.0001)
        XCTAssertEqual(stepComparison.percentChange ?? 0, 50, accuracy: 0.001)
        XCTAssertTrue(stepComparison.detailLine.contains("+50%"))
    }

    func testMonthlyComparisonStableAndFalling() {
        let comparisons = ReportDeepening.monthlyComparisons(
            .init(restingHeartRate: series(recent: 61, previous: 60),
                  hrvSDNN: series(recent: 40, previous: 50)),
            now: now, calendar: calendar)
        XCTAssertTrue(comparisons[2].detailLine.contains("基本平稳"))
        XCTAssertTrue(comparisons[3].detailLine.contains("较前30天下降"))
        XCTAssertTrue(comparisons[3].detailLine.contains("-20%"))
    }

    func testMonthlyComparisonPulseCounts() {
        let recentOnly = ReportDeepening.monthlyComparisons(
            .init(pulseSessions: (1...3).map { .init(date: daysAgo($0)) }),
            now: now, calendar: calendar)
        let pulse = recentOnly[4]
        XCTAssertTrue(pulse.sufficient)
        XCTAssertNil(pulse.percentChange)
        XCTAssertTrue(pulse.detailLine.contains("前30天无记录，不算增幅"))

        let both = ReportDeepening.monthlyComparisons(
            .init(pulseSessions: (1...6).map { .init(date: daysAgo($0)) }
                + (31...34).map { .init(date: daysAgo($0)) }),
            now: now, calendar: calendar)
        XCTAssertEqual(both[4].percentChange ?? 0, 50, accuracy: 0.001)

        let none = ReportDeepening.monthlyComparisons(
            .init(), now: now, calendar: calendar)
        XCTAssertFalse(none[4].sufficient)
        XCTAssertTrue(none[4].detailLine.contains("还没有把脉记录"))
    }

    // MARK: 完整度清单

    func testCompletenessStatusesAndSummary() {
        let items = ReportDeepening.completeness(.init(
            periodReady: true, periodRowsTotal: 10, periodRowsWithData: 8,
            weeklyMissing: [], monthlyMissing: ["HRV SDNN"],
            trendSufficient: 3, trendTotal: 5,
            snapshotWithData: 12, snapshotTotal: 15,
            failedMetricCount: 1, insightCount: 2, pulseSessions30: 0))
        XCTAssertEqual(items.count, 7)
        XCTAssertEqual(items[0].status, .partial)
        XCTAssertEqual(items[1].status, .ready)
        XCTAssertEqual(items[2].status, .partial)
        XCTAssertTrue(items[2].detail.contains("HRV SDNN"))
        XCTAssertEqual(items[3].status, .partial)
        XCTAssertEqual(items[4].status, .failed)
        XCTAssertTrue(items[4].detail.contains("不等于没有记录"))
        XCTAssertEqual(items[5].status, .ready)
        XCTAssertEqual(items[6].status, .missing)
        let summary = ReportDeepening.completenessSummary(items)
        XCTAssertTrue(summary.contains("7 个部分：2 已齐"))
        XCTAssertTrue(summary.contains("3 部分缺失"))
        XCTAssertTrue(summary.contains("1 暂无"))
        XCTAssertTrue(summary.contains("1 读取失败"))
        XCTAssertTrue(summary.contains("缺失不等于正常"))
    }

    func testCompletenessAllReadyAndNotReady() {
        let ready = ReportDeepening.completeness(.init(
            periodReady: true, periodRowsTotal: 10, periodRowsWithData: 10,
            weeklyMissing: [], monthlyMissing: [],
            trendSufficient: 5, trendTotal: 5,
            snapshotWithData: 15, snapshotTotal: 15,
            failedMetricCount: 0, insightCount: 1, pulseSessions30: 4))
        XCTAssertTrue(ready.allSatisfy { $0.status == .ready })
        XCTAssertTrue(ReportDeepening.completenessSummary(ready)
            .contains("7 个部分：7 已齐"))

        let loading = ReportDeepening.completeness(.init(
            periodReady: false, periodRowsTotal: 0, periodRowsWithData: 0,
            weeklyMissing: ["主睡眠"], monthlyMissing: ["主睡眠"],
            trendSufficient: 0, trendTotal: 5,
            snapshotWithData: 0, snapshotTotal: 15,
            failedMetricCount: 0, insightCount: 0, pulseSessions30: 0))
        XCTAssertEqual(loading[0].status, .missing)
        XCTAssertTrue(loading[0].detail.contains("读完才能导出"))
        XCTAssertEqual(loading[3].status, .missing)
        XCTAssertEqual(loading[4].status, .missing)
    }

    // MARK: 导出前检查

    func testPreExportBlocking() {
        let loading = ReportDeepening.preExportCheck(.init(
            periodReady: false, periodMatchesSelection: false,
            failedMetricCount: 0, missingItemCount: 0,
            lastRefreshedAt: now, now: now))
        XCTAssertFalse(loading.canExport)
        XCTAssertEqual(loading.blockingReasons.count, 1)
        XCTAssertTrue(loading.lines[0].contains("暂不能导出"))

        let mismatched = ReportDeepening.preExportCheck(.init(
            periodReady: true, periodMatchesSelection: false,
            failedMetricCount: 0, missingItemCount: 0,
            lastRefreshedAt: now, now: now))
        XCTAssertFalse(mismatched.canExport)
        XCTAssertTrue(mismatched.blockingReasons[0].contains("不一致"))
    }

    func testPreExportWarningsDoNotBlock() {
        let stale = calendar.date(byAdding: .hour, value: -25, to: now)!
        let check = ReportDeepening.preExportCheck(.init(
            periodReady: true, periodMatchesSelection: true,
            failedMetricCount: 2, missingItemCount: 3,
            lastRefreshedAt: stale, now: now))
        XCTAssertTrue(check.canExport)
        XCTAssertEqual(check.warnings.count, 3)
        XCTAssertTrue(check.lines[0].contains("通过"))
        XCTAssertTrue(check.warnings[0].contains("不等于没有记录"))
        XCTAssertTrue(check.warnings[1].contains("缺失不等于正常"))
        XCTAssertTrue(check.warnings[2].contains("超过 24 小时未刷新"))
    }

    func testPreExportCleanAndNeverRefreshed() {
        let clean = ReportDeepening.preExportCheck(.init(
            periodReady: true, periodMatchesSelection: true,
            failedMetricCount: 0, missingItemCount: 0,
            lastRefreshedAt: now, now: now))
        XCTAssertTrue(clean.canExport)
        XCTAssertTrue(clean.warnings.isEmpty)
        XCTAssertTrue(clean.lines.contains("无缺失与读取失败提醒。"))

        let never = ReportDeepening.preExportCheck(.init(
            periodReady: true, periodMatchesSelection: true,
            failedMetricCount: 0, missingItemCount: 0,
            lastRefreshedAt: nil, now: now))
        XCTAssertTrue(never.canExport)
        XCTAssertEqual(never.warnings.count, 1)
        XCTAssertTrue(never.warnings[0].contains("还没有成功刷新"))
    }
}

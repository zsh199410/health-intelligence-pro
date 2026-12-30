import Foundation
import Combine
import HealthCore

@MainActor
final class HealthViewModel: ObservableObject {
    @Published private(set) var readings: [String: MetricReading] = [:]
    @Published private(set) var trends: [String: [TrendPoint]] = [:]
    /// Metric IDs whose most recent `loadTrend` failed. The previously loaded
    /// points are kept, so the view can show them as stale instead of as the
    /// newly requested window.
    @Published private(set) var trendFailedMetricIDs: Set<String> = []
    /// The window (in days) the stored `trends` points were actually loaded
    /// for, per metric. A failed reload for another window leaves this unchanged.
    @Published private(set) var trendWindowDays: [String: Int] = [:]
    /// Metric IDs with a `loadTrend` request currently in flight.
    @Published private(set) var trendLoadingMetricIDs: Set<String> = []
    /// In-flight `loadTrend` generations per metric (Build 31: the guard
    /// now lives in HealthCore's `TrendLoadGuard` so the "selection change
    /// vs task start" behaviour is unit-testable). A response that arrives
    /// after a newer request started is discarded, so switching the range
    /// cannot paint the old window's points as the new one.
    private var trendLoadGuard = TrendLoadGuard()
    /// In-flight trend requests keyed "metricID|days" for dedupe.
    private var trendInFlight: Set<String> = []
    private var sleepHistoryInFlightDays: Set<Int> = []
    @Published private(set) var sleep: SleepSummary?
    @Published private(set) var sleepSegments: [SleepInterval] = []
    /// Daily sleep totals for the past 7 calendar days, grouped by wake date.
    @Published private(set) var sleepHistory: [SleepHistoryDay] = []
    @Published private(set) var sleepHistoryFailed = false
    /// Seven-day sleep timing regularity, same evaluation as the detail page.
    @Published private(set) var sleepRegularity: SleepTimingVariation?
    /// Build 73：近 30 个完整日的典型作息时刻与周末时差（与 7 日变动同源一次查询）。
    @Published private(set) var sleepRegularity30: SleepActivityInsights.SleepRegularity30?
    @Published private(set) var sleepRegularityFailed = false
    /// Build 76：作息规律 4 周趋势（与 30 日规律性同源一次查询）。
    @Published private(set) var sleepRegularityTrend: SleepDeepening.RegularityTrend?
    /// Build 76：月历多月数据（近 186 天按醒来日归组），与 7 日
    /// sleepHistory 分开存，翻月不影响近 7 日图与睡眠债口径。
    @Published private(set) var sleepCalendarHistory: [SleepHistoryDay] = []
    /// Build 82：近 32 天多夜分期分钟（醒来日归属），供阶段稳定性。
    @Published private(set) var sleepStageNights: [SleepDeepeningPhase2.NightStages] = []
    /// Build 86：入睡规律与睡眠效率趋势（与规律性同源一次查询）。
    @Published private(set) var sleepPhase3: SleepDeepeningPhase3.Report?
    /// Build 91：醒来规律与午睡规律（与规律性同源一次查询）。
    @Published private(set) var sleepPhase4: SleepDeepeningPhase4.Report?
    /// Build 96：时长季节趋势与效率周历（与月历同源 186 天查询）。
    @Published private(set) var sleepPhase5: SleepDeepeningPhase5.Report?
    /// Build 101：时长年龄分布与效率季节趋势（与月历同源 186 天查询）。
    @Published private(set) var sleepPhase6: SleepDeepeningPhase6.Report?
    /// Build 106：时长周历与效率周历拆分（与月历同源 186 天查询）。
    @Published private(set) var sleepPhase7: SleepDeepeningPhase7.Report?
    /// Build 111：时长月历与效率月历拆分（同源查询扩至约 220 天）。
    @Published private(set) var sleepPhase8: SleepDeepeningPhase8.Report?
    /// Build 116：时长季度与效率季度拆分（同源查询扩至约 400 天）。
    @Published private(set) var sleepPhase9: SleepDeepeningPhase9.Report?
    /// Build 121：时长年度与效率年度拆分（同源查询扩至约 800 天）。
    @Published private(set) var sleepPhase10: SleepDeepeningPhase10.Report?
    /// Build 126：入睡时段与醒来时段（复用同源 800 天查询，Core 内切近 90 天）。
    @Published private(set) var sleepPhase11: SleepDeepeningPhase11.Report?
    /// Build 131：时长工作日周末与效率工作日周末（复用同源 800 天查询，Core 内切近 90 天）。
    @Published private(set) var sleepPhase12: SleepDeepeningPhase12.Report?
    /// Build 136：时长星期几与效率星期几（复用同源 800 天查询，Core 内切近 90 天）。
    @Published private(set) var sleepPhase13: SleepDeepeningPhase13.Report?
    /// Build 141：时长月份与效率月份（复用同源 800 天查询，不同年份同月合并）。
    @Published private(set) var sleepPhase14: SleepDeepeningPhase14.Report?
    /// Build 146：时长近30天对照与效率近30天对照（复用同源 800 天查询，Core 内切近 60 天）。
    @Published private(set) var sleepPhase15: SleepDeepeningPhase15.Report?
    /// Build 151：时长近7天对照与效率近7天对照（复用同源 800 天查询，Core 内切近 14 天）。
    @Published private(set) var sleepPhase16: SleepDeepeningPhase16.Report?
    /// Build 156：时长近14天对照与效率近14天对照（复用同源 800 天查询，Core 内切近 28 天）。
    @Published private(set) var sleepPhase17: SleepDeepeningPhase17.Report?
    /// Build 161：时长近21天对照与效率近21天对照（复用同源 800 天查询，Core 内切近 42 天）。
    @Published private(set) var sleepPhase18: SleepDeepeningPhase18.Report?
    /// Build 166：时长近28天对照与效率近28天对照（复用同源 800 天查询，Core 内切近 56 天）。
    @Published private(set) var sleepPhase19: SleepDeepeningPhase19.Report?
    /// Build 171：时长近35天对照与效率近35天对照（复用同源 800 天查询，Core 内切近 70 天）。
    @Published private(set) var sleepPhase20: SleepDeepeningPhase20.Report?
    /// Build 176：时长近42天对照与效率近42天对照（复用同源 800 天查询，Core 内切近 84 天）。
    @Published private(set) var sleepPhase21: SleepDeepeningPhase21.Report?
    /// Build 181：时长近49天对照与效率近49天对照（复用同源 800 天查询，Core 内切近 98 天）。
    @Published private(set) var sleepPhase22: SleepDeepeningPhase22.Report?
    /// Build 186：时长近56天对照与效率近56天对照（复用同源 800 天查询，Core 内切近 112 天）。
    @Published private(set) var sleepPhase23: SleepDeepeningPhase23.Report?
    /// Build 191：时长近63天对照与效率近63天对照（复用同源 800 天查询，Core 内切近 126 天）。
    @Published private(set) var sleepPhase24: SleepDeepeningPhase24.Report?
    /// Build 196：时长近70天对照与效率近70天对照（复用同源 800 天查询，Core 内切近 140 天）。
    @Published private(set) var sleepPhase25: SleepDeepeningPhase25.Report?
    /// Build 201：时长近77天对照与深睡占比近77天对照（复用同源 800 天查询，Core 内切近 154 天）。
    @Published private(set) var sleepPhase26: SleepDeepeningPhase26.Report?
    /// Build 206：时长近84天对照与深睡占比近84天对照（复用同源 800 天查询，Core 内切近 168 天）。
    @Published private(set) var sleepPhase27: SleepDeepeningPhase27.Report?
    /// Build 211：时长近91天对照与深睡占比近91天对照（复用同源 800 天查询，Core 内切近 182 天）。
    @Published private(set) var sleepPhase28: SleepDeepeningPhase28.Report?
    /// Build 216：时长近98天对照与深睡占比近98天对照（复用同源 800 天查询，Core 内切近 196 天）。
    @Published private(set) var sleepPhase29: SleepDeepeningPhase29.Report?
    /// Build 221：时长近105天对照与深睡占比近105天对照（复用同源 800 天查询，Core 内切近 210 天）。
    @Published private(set) var sleepPhase30: SleepDeepeningPhase30.Report?
    /// Build 226：时长近112天对照与深睡占比近112天对照（复用同源 800 天查询，Core 内切近 224 天）。
    @Published private(set) var sleepPhase31: SleepDeepeningPhase31.Report?
    /// Build 231：时长近119天对照与深睡占比近119天对照（复用同源 800 天查询，Core 内切近 238 天）。
    @Published private(set) var sleepPhase32: SleepDeepeningPhase32.Report?
    /// Build 236：时长近126天对照与深睡占比近126天对照（复用同源 800 天查询，Core 内切近 252 天）。
    @Published private(set) var sleepPhase33: SleepDeepeningPhase33.Report?
    /// Build 241：时长近133天对照与深睡占比近133天对照（复用同源 800 天查询，Core 内切近 266 天）。
    @Published private(set) var sleepPhase34: SleepDeepeningPhase34.Report?
    /// Build 246：时长近140天对照与深睡占比近140天对照（复用同源 800 天查询，Core 内切近 280 天）。
    @Published private(set) var sleepPhase35: SleepDeepeningPhase35.Report?
    /// Build 251：时长近147天对照与深睡占比近147天对照（复用同源 800 天查询，Core 内切近 294 天）。
    @Published private(set) var sleepPhase36: SleepDeepeningPhase36.Report?
    /// Build 256：时长近154天对照与深睡占比近154天对照（复用同源 800 天查询，Core 内切近 308 天）。
    @Published private(set) var sleepPhase37: SleepDeepeningPhase37.Report?
    /// Build 261：时长近161天对照与深睡占比近161天对照（复用同源 800 天查询，Core 内切近 322 天）。
    @Published private(set) var sleepPhase38: SleepDeepeningPhase38.Report?
    /// Build 266：时长近168天对照与深睡占比近168天对照（复用同源 800 天查询，Core 内切近 336 天）。
    @Published private(set) var sleepPhase39: SleepDeepeningPhase39.Report?
    /// Build 271：时长近175天对照与深睡占比近175天对照（复用同源 800 天查询，Core 内切近 350 天）。
    @Published private(set) var sleepPhase40: SleepDeepeningPhase40.Report?
    @Published private(set) var sleepCalendarFailed = false
    @Published private(set) var sleepReadFailed = false
    @Published private(set) var failedNightMetricIDs: Set<String> = []
    /// Latest sleep session window, derived from the same intervals that
    /// produce `sleep`. Nil when there is no sleep record.
    @Published private(set) var sleepWindow: ClosedRange<Date>?
    /// Later daytime nap, reported separately so it never replaces the
    /// main night sleep headline (P0-3 F2). Nil when there is no nap.
    @Published private(set) var napSleep: SleepSummary?
    @Published private(set) var napWindow: ClosedRange<Date>?
    /// Night vitals: latest sample of each night metric whose record falls
    /// inside `sleepWindow`. Never falls back to a daytime reading.
    @Published private(set) var nightReadings: [String: MetricReading] = [:]
    /// Metric IDs whose HealthKit query threw (a read error, not empty data).
    /// Empty data and a denied read look identical by HealthKit design and
    /// are NOT recorded here.
    @Published private(set) var failedMetricIDs: [String] = []
    @Published private(set) var ecgReadFailed = false
    @Published private(set) var ecgs: [ECGSummary] = []
    @Published private(set) var heartEvents: [HeartEvent] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasRequestedAccess: Bool =
        UserDefaults.standard.bool(forKey: "healthAccessRequested")
    /// 授权四态（未决定/已授权有数据/已请求无数据/读取失败），
    /// 每次 connect/refresh 后按 Core 分类器更新，页面据此分开显示。
    @Published private(set) var accessState: HealthAccessState =
        UserDefaults.standard.bool(forKey: "healthAccessRequested") ? .requestedNoData : .notDetermined
    @Published var message: String?
    @Published var lastRefreshedAt: Date?

    private let repository = HealthKitRepository()
    /// User-entered recovery inputs (sleep target, energy/fatigue ratings,
    /// workout RPE). Owned here so every recovery page shares one store.
    let recoveryInputs = RecoveryInputsStore()
    /// Today's autonomic snapshot (resting SDNN + resting heart rate
    /// against the 30-day personal baseline), nil until loaded.
    @Published private(set) var autonomicDay: AutonomicRecoveryDay?
    @Published private(set) var autonomicFailed = false
    /// Week load report and recovery journal, nil until loaded.
    @Published private(set) var recoveryReport: RecoveryLoadReport?
    @Published private(set) var recoveryJournal: RecoveryJournal?
    @Published private(set) var recoveryWorkouts: [RatedWorkout] = []
    @Published private(set) var recoveryWorkoutTypeNames: [UUID: String] = [:]
    @Published private(set) var recoveryFollowUps: [PostWorkoutFollowUp] = []
    @Published private(set) var recoveryFailed = false
    @Published private(set) var recoveryLoadedAt: Date?
    /// Raw-sample diagnostics for the resting-context SDNN / resting
    /// heart rate window behind `autonomicDay` (fetched, excluded,
    /// dropped and truncated counts, plus the verbatim sources), nil
    /// until loaded.
    @Published private(set) var rawSampleDiagnostics: RawSampleDiagnostics?
    var isHealthAvailable: Bool { repository.isAvailable }
    var insights: [HealthInsight] { InsightEngine.insights(readings: readings, sleep: sleep) }

    /// True only when this invocation completed the HealthKit authorization request.
    /// This does not indicate which read permissions the user granted.
    @discardableResult
    func connectAndRefresh() async -> Bool {
        guard !isLoading, repository.isAvailable else { return false }
        do {
            try await repository.requestAccess()
            hasRequestedAccess = true
            UserDefaults.standard.set(true, forKey: "healthAccessRequested")
            await refresh()
            return true
        } catch {
            message = "健康访问请求失败：\(error.localizedDescription)"
            return false
        }
    }

    func refresh() async {
        guard !isLoading, repository.isAvailable else { return }
        isLoading = true
        defer { isLoading = false }
        // Priority metrics first. Never substitute manufactured readings for missing records.
        let priority = ["heartRate", "restingHeartRate", "hrv", "oxygenSaturation", "respiratoryRate",
                        "sleepingWristTemperature", "systolic", "diastolic", "bloodGlucose"]
        let ordered = HealthCatalog.all.sorted {
            (priority.firstIndex(of: $0.id) ?? Int.max) < (priority.firstIndex(of: $1.id) ?? Int.max)
        }
        var newReadings: [String: MetricReading] = [:]
        var failures: [String] = []
        for metric in ordered {
            do {
                if let reading = try await repository.reading(metric) {
                    newReadings[metric.id] = reading
                }
            } catch {
                // A thrown query is a read error. A denied read and no record
                // can look identical by HealthKit design, so they stay out.
                failures.append(metric.id)
            }
        }
        readings = newReadings
        failedMetricIDs = failures
        let nightIDs = ["oxygenSaturation", "respiratoryRate", "sleepingWristTemperature", "appleSleepingBreathingDisturbances"]
        do {
            let intervals = try await repository.sleepIntervals()
            let mainSleep = SleepSession.mainSleep(from: intervals)
            let session = mainSleep.map { (intervals: $0.main.intervals, window: $0.main.window) }
            var nights: [String: MetricReading] = [:]
            var nightFailures: Set<String> = []
            if let window = session?.window {
                for id in nightIDs {
                    guard let metric = HealthCatalog.byID[id] else { continue }
                    do {
                        nights[id] = try await repository.reading(metric, in: window)
                    } catch {
                        nightFailures.insert(id)
                    }
                }
            }
            sleep = session.map { SleepCalculator.summarize($0.intervals) }
            sleepWindow = session?.window
            sleepSegments = session.map { SleepCalculator.segments($0.intervals) } ?? []
            napSleep = mainSleep?.nap.map { SleepCalculator.summarize($0.intervals) }
            napWindow = mainSleep?.nap?.window
            sleepReadFailed = false
            nightReadings = nights
            failedNightMetricIDs = nightFailures
        } catch {
            sleep = nil
            sleepWindow = nil
            sleepSegments = []
            napSleep = nil
            napWindow = nil
            sleepReadFailed = true
            nightReadings = [:]
            failedNightMetricIDs = []
        }
        do {
            ecgs = try await repository.ecgSummaries()
            ecgReadFailed = false
        } catch {
            ecgs = []
            ecgReadFailed = true
        }
        heartEvents = (try? await repository.heartEvents()) ?? []
        // F3：全部查询抛错时不推进刷新时间，旧数据继续标过期，
        // 不假装刚刷新成功。
        if DayRolloverPolicy.shouldAdvanceRefreshStamp(
            failedCount: failures.count, totalCount: ordered.count,
            sleepReadFailed: sleepReadFailed, ecgReadFailed: ecgReadFailed) {
            lastRefreshedAt = .now
        }
        accessState = HealthAccessState.classify(
            isAvailable: repository.isAvailable,
            hasRequestedAccess: hasRequestedAccess,
            hasAnyData: !readings.isEmpty || sleep != nil || !ecgs.isEmpty,
            failedCount: failures.count, totalCount: ordered.count,
            sleepReadFailed: sleepReadFailed)
    }

    /// F1：跨午夜回到前台时重读，避免「今日」停在昨天。
    /// 同日重复调用不刷新，避免每次回前台都全量查询。
    func refreshIfDayChanged() async {
        guard DayRolloverPolicy.needsRefresh(lastRefreshedAt: lastRefreshedAt, now: Date()) else { return }
        await refresh()
    }

    func ecgWaveform(for id: UUID) async throws -> ECGWaveform? {
        try await repository.ecgWaveform(id: id)
    }

    /// Build 30: a newer request supersedes an older one. The older
    /// response is discarded when it arrives, and it leaves the loading
    /// flag to the request that is still in flight.
    /// Screenshot UI tests run without HealthKit authorization; trend
    /// and sleep-history queries there only produce errors and empty
    /// states, and a failure used to raise the global alert over the
    /// welcome sheet. Skip those queries under the screenshot hook —
    /// pages keep their honest empty states.
    private var isScreenshotTestLaunch: Bool {
        ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots")
    }

    func loadTrend(for metric: HealthMetric, days: Int = 30) async {
        if isScreenshotTestLaunch { return }
        // Dedupe: several pages request the same trend on appear.
        let flightKey = metric.id + "|" + String(days)
        if trendInFlight.contains(flightKey) { return }
        trendInFlight.insert(flightKey)
        defer { trendInFlight.remove(flightKey) }
        let generation = trendLoadGuard.begin(id: metric.id)
        trendLoadingMetricIDs.insert(metric.id)
        do {
            let points = try await repository.trend(metric, days: days)
            guard trendLoadGuard.isCurrent(id: metric.id, generation: generation) else { return }
            trendLoadingMetricIDs.remove(metric.id)
            trends[metric.id] = points
            trendWindowDays[metric.id] = days
            trendFailedMetricIDs.remove(metric.id)
        } catch {
            guard trendLoadGuard.isCurrent(id: metric.id, generation: generation) else { return }
            trendLoadingMetricIDs.remove(metric.id)
            // Keep the previously loaded points and their window: the view
            // marks them as stale instead of presenting them as the new window.
            trendFailedMetricIDs.insert(metric.id)
            // No global alert for a trend failure: the page already
            // marks the kept points stale via trendFailedMetricIDs,
            // and a launch-time alert suppresses the welcome sheet
            // (alert + sheet on one view present only one).
        }
    }

    func loadSleepHistory(days: Int = 7) async {
        if isScreenshotTestLaunch { return }
        // Today (30d) and Sleep (7d) both request on appear; dedupe
        // identical in-flight windows instead of querying twice.
        if sleepHistoryInFlightDays.contains(days) { return }
        sleepHistoryInFlightDays.insert(days)
        defer { sleepHistoryInFlightDays.remove(days) }
        let calendar = Calendar.current
        let now = Date()
        let from = calendar.date(byAdding: .day, value: -(days + 1), to: calendar.startOfDay(for: now))!
        do {
            let intervals = try await repository.sleepIntervals(from: from, through: now)
            sleepHistory = SleepHistory.days(from: intervals, days: days, endingAt: now, calendar: calendar)
            sleepHistoryFailed = false
        } catch {
            sleepHistory = []
            sleepHistoryFailed = true
        }
    }

    func loadSleepRegularity() async {
        let calendar = Calendar.current
        let now = Date()
        // Build 73：查询窗扩到 32 天，一次喂 7 日变动与 30 日规律性。
        let from = calendar.date(byAdding: .day, value: -32, to: calendar.startOfDay(for: now))!
        do {
            let intervals = try await repository.sleepIntervals(from: from, through: now)
            sleepRegularity = SleepTimingVariation.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepRegularity30 = SleepActivityInsights.sleepRegularity30(intervals, endingAt: now, calendar: calendar)
            sleepRegularityTrend = SleepDeepening.regularityTrend(intervals, endingAt: now, calendar: calendar)
            sleepPhase3 = SleepDeepeningPhase3.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase4 = SleepDeepeningPhase4.evaluate(intervals, endingAt: now, calendar: calendar)
            // Build 82：segments 去重后按醒来日聚合分期分钟；午睡同日并入，
            // Core 侧同日取最长夜且 <180 分钟不完整夜不进稳定性。
            var byWakeDay: [Date: [SleepStage: Int]] = [:]
            for segment in SleepCalculator.segments(intervals) {
                let minutes = Int(segment.end.timeIntervalSince(segment.start) / 60)
                guard minutes > 0 else { continue }
                let wakeDay = calendar.startOfDay(for: segment.end)
                byWakeDay[wakeDay, default: [:]][segment.stage, default: 0] += minutes
            }
            sleepStageNights = byWakeDay.map {
                SleepDeepeningPhase2.NightStages(date: $0.key, minutesByStage: $0.value)
            }.sorted { $0.date < $1.date }
            sleepRegularityFailed = false
        } catch {
            sleepRegularity = nil
            sleepRegularity30 = nil
            sleepRegularityTrend = nil
            sleepPhase3 = nil
            sleepPhase4 = nil
            sleepStageNights = []
            sleepRegularityFailed = true
        }
    }

    /// Build 76：月历往回翻 5 个月需要约 186 天日汇总；单独查询，
    /// 失败只标月历失败，不清 7 日历史。
    func loadSleepCalendarHistory() async {
        if isScreenshotTestLaunch { return }
        let calendar = Calendar.current
        let now = Date()
        let days = 186
        // Build 121：年度需上一完整自然年，查询扩至 800 天；日汇总仍 186 天。
        let queryDays = 800
        let from = calendar.date(byAdding: .day, value: -(queryDays + 1), to: calendar.startOfDay(for: now))!
        do {
            let intervals = try await repository.sleepIntervals(from: from, through: now)
            sleepCalendarHistory = SleepHistory.days(from: intervals, days: days, endingAt: now, calendar: calendar)
            sleepPhase5 = SleepDeepeningPhase5.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase6 = SleepDeepeningPhase6.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase7 = SleepDeepeningPhase7.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase8 = SleepDeepeningPhase8.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase9 = SleepDeepeningPhase9.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase10 = SleepDeepeningPhase10.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase11 = SleepDeepeningPhase11.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase12 = SleepDeepeningPhase12.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase13 = SleepDeepeningPhase13.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase14 = SleepDeepeningPhase14.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase15 = SleepDeepeningPhase15.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase16 = SleepDeepeningPhase16.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase17 = SleepDeepeningPhase17.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase18 = SleepDeepeningPhase18.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase19 = SleepDeepeningPhase19.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase20 = SleepDeepeningPhase20.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase21 = SleepDeepeningPhase21.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase22 = SleepDeepeningPhase22.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase23 = SleepDeepeningPhase23.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase24 = SleepDeepeningPhase24.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase25 = SleepDeepeningPhase25.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase26 = SleepDeepeningPhase26.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase27 = SleepDeepeningPhase27.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase28 = SleepDeepeningPhase28.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase29 = SleepDeepeningPhase29.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase30 = SleepDeepeningPhase30.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase31 = SleepDeepeningPhase31.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase32 = SleepDeepeningPhase32.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase33 = SleepDeepeningPhase33.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase34 = SleepDeepeningPhase34.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase35 = SleepDeepeningPhase35.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase36 = SleepDeepeningPhase36.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase37 = SleepDeepeningPhase37.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase38 = SleepDeepeningPhase38.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase39 = SleepDeepeningPhase39.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepPhase40 = SleepDeepeningPhase40.evaluate(intervals, endingAt: now, calendar: calendar)
            sleepCalendarFailed = false
        } catch {
            sleepCalendarHistory = []
            sleepPhase5 = nil
            sleepPhase6 = nil
            sleepPhase7 = nil
            sleepPhase8 = nil
            sleepPhase9 = nil
            sleepPhase10 = nil
            sleepPhase11 = nil
            sleepPhase12 = nil
            sleepPhase13 = nil
            sleepPhase14 = nil
            sleepPhase15 = nil
            sleepPhase16 = nil
            sleepPhase17 = nil
            sleepPhase18 = nil
            sleepPhase19 = nil
            sleepPhase20 = nil
            sleepPhase21 = nil
            sleepPhase22 = nil
            sleepPhase23 = nil
            sleepPhase24 = nil
            sleepPhase25 = nil
            sleepPhase26 = nil
            sleepPhase27 = nil
            sleepPhase28 = nil
            sleepPhase29 = nil
            sleepPhase30 = nil
            sleepPhase31 = nil
            sleepPhase32 = nil
            sleepPhase33 = nil
            sleepPhase34 = nil
            sleepPhase35 = nil
            sleepPhase36 = nil
            sleepPhase37 = nil
            sleepPhase38 = nil
            sleepPhase39 = nil
            sleepPhase40 = nil
            sleepCalendarFailed = true
        }
    }

    /// Loads the Build 27 recovery models (today's autonomic snapshot,
    /// week load report, recovery journal, rated workouts). Called by the
    /// recovery pages on appear; refresh() keeps its existing scope.
    func loadRecovery() async {
        let loader = RecoveryDataLoader(repository: repository, inputs: recoveryInputs)
        do {
            let result = try await loader.loadRecovery()
            autonomicDay = result.autonomicToday
            rawSampleDiagnostics = result.diagnostics
            recoveryReport = result.report
            recoveryJournal = result.journal
            recoveryWorkouts = result.workouts
            recoveryWorkoutTypeNames = result.workoutTypeNames
            recoveryFollowUps = result.followUps
            recoveryFailed = false
            recoveryLoadedAt = .now
        } catch {
            autonomicDay = nil
            rawSampleDiagnostics = nil
            recoveryReport = nil
            recoveryJournal = nil
            recoveryWorkouts = []
            recoveryWorkoutTypeNames = [:]
            recoveryFollowUps = []
            recoveryFailed = true
        }
    }

    func saveWeight(_ weight: Double) async -> Bool { await save { try await repository.saveWeight(weight) } }
    func saveGlucose(_ glucose: Double) async -> Bool { await save { try await repository.saveGlucose(glucose) } }
    func savePressure(systolic: Double, diastolic: Double) async -> Bool {
        await save { try await repository.saveBloodPressure(systolic: systolic, diastolic: diastolic) }
    }

    private func save(_ operation: () async throws -> Void) async -> Bool {
        do {
            try await operation()
            message = "测量已写入 Apple 健康。"
            await refresh()
            return true
        } catch { message = "保存失败：\(error.localizedDescription)"; return false }
    }
}

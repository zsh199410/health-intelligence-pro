import SwiftUI
import HealthCore

struct TodayView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var health: HealthViewModel
    @AppStorage("themePreference") private var themePreference: AppThemePreference = .system
    @State private var showSettings = false
    /// Set by RootView so the Sleep module card can switch to the Sleep tab.
    var onOpenSleepTab: () -> Void = {}
    @State private var showStressPageForScreenshots = false
    @State private var showEnergyPageForScreenshots = false
    @State private var showTrainingLoadPageForScreenshots = false
    @State private var trainingLoadPageHookUsed = false
    @State private var energyPageHookUsed = false
    @State private var stressPageHookUsed = false

    private let primary = ["restingHeartRate", "hrv", "oxygenSaturation", "respiratoryRate"]

    /// Screenshot-only fixture (Build 32 task ①, GPT review of PR #36,
    /// comment 7456249887): when the UI test launches with
    /// `-todaySleepFixtureForScreenshots`, the Today sleep card renders
    /// one fixed, verified last night (23:12 → 07:00, 468 minutes:
    /// deep 96 / REM 108 / core 264) against the 480-minute target, so
    /// the goal line and its large-text layout can be asserted in the
    /// simulator, which has no HealthKit data. The fixture never writes
    /// the store and never touches HealthKit. It is compiled out of
    /// Release builds entirely (#if DEBUG below): in Release the launch
    /// argument is ignored and no fixed value can ever be displayed.
    /// A launch-argument check alone is not enough — Release must not
    /// be able to show the fixed 468/480 numbers under any argument.
    private var todaySleepFixtureActive: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-todaySleepFixtureForScreenshots")
        #else
        return false
        #endif
    }
    private var fixtureWakeDate: Date {
        Calendar.current.startOfDay(for: Date())
    }
    private var fixtureSleepWindow: ClosedRange<Date> {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let wake = calendar.date(byAdding: .hour, value: 7, to: today)!
        let bedtime = calendar.date(byAdding: .minute, value: -48, to: today)!
        return bedtime...wake
    }
    private var fixtureSleep: SleepSummary {
        SleepSummary(minutesByStage: [.deep: 96, .rem: 108, .core: 264],
                     totalAsleepMinutes: 468, minutesAwake: 0)
    }
    private var fixtureHistoryDay: SleepHistoryDay {
        SleepHistoryDay(date: fixtureWakeDate, asleepMinutes: 468)
    }

    /// Fixture-aware accessors for the Today sleep card. In production
    /// these are exactly the HealthViewModel values; under the
    /// screenshot fixture they are the fixed last night above.
    private var displaySleep: SleepSummary? {
        todaySleepFixtureActive ? fixtureSleep : health.sleep
    }
    private var displaySleepWindow: ClosedRange<Date>? {
        todaySleepFixtureActive ? fixtureSleepWindow : health.sleepWindow
    }
    private var displaySleepWakeDate: Date? {
        displaySleepWindow.map { Calendar.current.startOfDay(for: $0.upperBound) }
    }
    private var displaySleepHistory: [SleepHistoryDay] {
        todaySleepFixtureActive ? [fixtureHistoryDay] : health.sleepHistory
    }
    private var displaySleepTargetMinutes: Double? {
        todaySleepFixtureActive ? 480 : health.recoveryInputs.sleepTargetMinutes
    }
    private func displayIsSleepVerified(on date: Date) -> Bool {
        todaySleepFixtureActive ? true : health.recoveryInputs.isSleepVerified(on: date)
    }
    private var displayHasNoData: Bool {
        if todaySleepFixtureActive { return false }
        return hasNoData
    }

    private var resolvedColorScheme: ColorScheme? {
        ThemeResolver.resolvedColorScheme(preference: themePreference)
    }

    private var hasNoData: Bool { health.readings.isEmpty && health.sleep == nil }

    private var isStale: Bool {
        guard let last = health.lastRefreshedAt else { return false }
        return Date().timeIntervalSince(last) > 24 * 3600
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pageHeading
                    if !displayHasNoData { hero }
                    stateContent
                    footer
                }
                .padding(.horizontal, HealthTheme.v3Margin)
                .padding(.bottom, 28)
            }
            .background(HealthTheme.v3Canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { Task { await health.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("刷新健康数据").disabled(health.isLoading)
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("设置与隐私")
                }
            }
            .sheet(isPresented: $showSettings) {
                // Sheets do not reliably inherit the TabView's color scheme
                // (same as the onboarding sheet in RootView), so apply it here.
                SettingsView()
                    .preferredColorScheme(resolvedColorScheme)
            }
            .refreshable { await health.refresh() }
            .navigationDestination(isPresented: $showStressPageForScreenshots) { StressView() }
            .navigationDestination(isPresented: $showEnergyPageForScreenshots) { EnergyView() }
            .navigationDestination(isPresented: $showTrainingLoadPageForScreenshots) { TrainingLoadView() }
            .task {
                // Screenshot-only hook: the Today stress module is not
                // rendered in the simulator (no HealthKit data), so the
                // stress screenshot test opens the page directly.
                if !stressPageHookUsed, ProcessInfo.processInfo.arguments.contains("-openStressPageForScreenshots") {
                    stressPageHookUsed = true
                    showStressPageForScreenshots = true
                }
                if !energyPageHookUsed, ProcessInfo.processInfo.arguments.contains("-openEnergyPageForScreenshots") {
                    energyPageHookUsed = true
                    showEnergyPageForScreenshots = true
                }
                if !trainingLoadPageHookUsed, ProcessInfo.processInfo.arguments.contains("-openTrainingLoadPageForScreenshots") {
                    trainingLoadPageHookUsed = true
                    showTrainingLoadPageForScreenshots = true
                }
                // Build 32 task ① (G-1-1, GPT review of PR #36): the
                // Today sleep card's shortfall comes from the verified
                // last-night session, so the history it is checked
                // against must be today's. `.task` runs once per
                // appearance, so a `recoveryLoadedAt` from yesterday
                // must not block a fresh load today. A failed load
                // leaves the old values in place and retries next time
                // the view appears, same as the recovery load below.
                // The two loads run in parallel; `refresh()` follows.
                let needsRecovery = health.recoveryLoadedAt == nil
                    || Calendar.current.isDateInToday(health.recoveryLoadedAt!) == false
                let needsHistory = health.sleepHistory.isEmpty
                    || health.sleepHistory.last.map { Calendar.current.isDateInToday($0.date) } != true
                if needsRecovery, needsHistory {
                    async let recoveryLoad: Void = health.loadRecovery()
                    async let historyLoad: Void = health.loadSleepHistory()
                    await recoveryLoad
                    await historyLoad
                } else if needsRecovery {
                    await health.loadRecovery()
                } else if needsHistory {
                    await health.loadSleepHistory()
                }
                if health.lastRefreshedAt == nil && UserDefaults.standard.bool(forKey: "onboardingComplete") {
                    await health.refresh()
                }
            }
        }
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("读懂身体的每一天")
                .font(.largeTitle.bold())
                .foregroundStyle(HealthTheme.v3Ink)
            Text(Date.now.formatted(.dateTime.year().month(.wide).day().weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                .font(.subheadline)
                .foregroundStyle(HealthTheme.v3Muted)
        }
        .padding(.top, 16)
    }

    private var hero: some View {
        V3Hero {
            VStack(alignment: .leading, spacing: 16) {
                if let sample = latestVital, let metric = HealthCatalog.byID[sample.id] {
                    Label("最近一次生命体征记录", systemImage: "waveform.path.ecg")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(HealthTheme.v3BrandText)
                    Text(metric.name).font(.headline)
                    Text("\(metric.display(sample.value)) \(sample.unit)")
                        .font(.largeTitle.bold()).monospacedDigit()
                    Text("\(sample.recordedAt.formatted(sampleDateStyle)) · 来源：Apple 健康 · \(sample.source)")
                        .font(.subheadline).foregroundStyle(HealthTheme.v3Muted)
                    let status = freshness(of: sample.recordedAt)
                    Text(status.0).font(.footnote.weight(.semibold)).foregroundStyle(status.1)
                } else if let window = displaySleepWindow, displaySleep != nil {
                    Label("最近一次睡眠", systemImage: "moon.zzz.fill")
                        .font(.headline).foregroundStyle(HealthTheme.v3SleepText)
                    Text(sleepDurationText).font(.largeTitle.bold()).monospacedDigit()
                    Text("\(window.lowerBound.formatted(sampleDateStyle)) 至 \(window.upperBound.formatted(sampleDateStyle))")
                        .font(.subheadline).foregroundStyle(HealthTheme.v3Muted)
                } else {
                    Text("健康记录概览").font(.title2.bold())
                }
                Divider()
                Text("已读取 \(health.readings.count) 项指标 · \(modulesWithData)/5 个模块有记录")
                    .font(.subheadline).foregroundStyle(HealthTheme.v3Muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sampleDateStyle: Date.FormatStyle {
        .dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN"))
    }

    private var latestVital: MetricReading? {
        (["heartRate"] + primary).compactMap { health.readings[$0] }.max { $0.recordedAt < $1.recordedAt }
    }

    @ViewBuilder
    private var stateContent: some View {
        if health.isLoading && displayHasNoData {
            V3LoadingView()
        } else if displayHasNoData && !health.hasRequestedAccess && health.failedMetricIDs.isEmpty {
            permissionCard
        } else if displayHasNoData && health.failedMetricIDs.isEmpty {
            V3EmptyStateView(
                title: "暂无健康记录",
                detail: "授权后将显示真实记录。没有记录时不会填充模拟健康数据。"
            )
        } else if displayHasNoData {
            V3EmptyStateView(
                title: "健康数据读取失败",
                detail: "本次未能读取任何指标，请检查授权后下拉刷新重试。",
                symbol: "exclamationmark.triangle.fill"
            )
        } else {
            if health.failedMetricIDs.isEmpty == false {
                V3ErrorBanner(failedCount: health.failedMetricIDs.count)
            }
            if isStale {
                V3StaleBanner(lastUpdated: health.lastRefreshedAt ?? .now)
            }
            vitalsSection
            modulesSection
            insightsSection
        }
    }

    private var permissionCard: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("连接 Apple 健康", systemImage: "heart.text.clipboard")
                    .font(HealthTheme.v3SectionFont)
                    .foregroundStyle(HealthTheme.v3Ink)
                Text("授权后读取真实健康记录。未授权、没有记录或设备不支持时，都会保持空状态，不生成测试数值。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
                V3PrimaryButton(
                    title: health.isLoading ? "正在请求授权" : "授权并读取数据",
                    icon: "lock.open.fill",
                    state: health.isLoading ? .loading : .idle,
                    disabled: health.isHealthAvailable == false
                ) {
                    Task { await health.connectAndRefresh() }
                }
            }
        }
    }

    private var modulesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            V3SectionHeadline(title: "今日模块", subtitle: "点按查看详情；圆环为数据覆盖，不是健康评分")
            ForEach(modules) { module in
                if module.id == .sleep {
                    Button(action: onOpenSleepTab) {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                } else if module.id == .recovery {
                    NavigationLink {
                        AutonomicRecoveryView()
                    } label: {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("autonomic-recovery-entry")
                } else if module.id == .energy {
                    NavigationLink {
                        EnergyView()
                    } label: {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("energy-entry")
                } else if module.id == .load {
                    NavigationLink {
                        TrainingLoadView()
                    } label: {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("training-load-entry")
                } else if module.id == .stress {
                    NavigationLink {
                        StressView()
                    } label: {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("stress-entry")
                } else if let metricID = module.primaryMetricID, let metric = HealthCatalog.byID[metricID] {
                    NavigationLink {
                        MetricDetailView(metric: metric)
                    } label: {
                        ModuleCardContent(module: module)
                    }
                    .buttonStyle(.plain)
                } else {
                    ModuleCardContent(module: module)
                }
            }
        }
    }

    private var vitalsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            V3SectionHeadline(title: "核心生命体征", subtitle: "数据直接来自 Apple 健康")
            if typeSize.isAccessibilitySize {
                ForEach(primary, id: \.self) { id in vitalTile(id: id) }
            } else {
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow { vitalTile(id: primary[0]); vitalTile(id: primary[1]) }
                    GridRow { vitalTile(id: primary[2]); vitalTile(id: primary[3]) }
                }
            }
        }
    }

    private func vitalTile(id: String) -> some View {
        Group {
            if let metric = HealthCatalog.byID[id] {
                NavigationLink {
                    MetricDetailView(metric: metric)
                } label: {
                    MetricCard(metric: metric, reading: health.readings[id])
                }
                .buttonStyle(.plain)
                // Stable identifier for UI tests: the card's
                // accessibility label is not the metric name
                // (V3Card exposes children separately), so the
                // screenshot test finds the tile by this id.
                .accessibilityIdentifier("metric-tile-\(id)")
                // Explicit button label, so the tile is also
                // findable by its metric name ("静息心率").
                .accessibilityLabel(metric.name)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            V3SectionHeadline(title: "今日洞察", subtitle: "可追溯的本地解释，不使用虚构评分")
            ForEach(health.insights) { insight in
                InsightCard(insight: insight)
            }
        }
    }

    private var footer: some View {
        Text("本产品用于健康记录与趋势理解，不提供急救监护或疾病诊断。出现胸痛、严重呼吸困难等症状，应立即寻求急救。")
            .font(.footnote)
            .foregroundStyle(HealthTheme.v3Muted)
    }

    // MARK: - Module data (real readings only, no fabricated scores)

    private var modulesWithData: Int { modules.filter { $0.presentCount > 0 }.count }

    private var sleepDurationText: String {
        guard let sleep = displaySleep, sleep.totalAsleepMinutes > 0 else { return "—" }
        return "\(sleep.totalAsleepMinutes / 60)小时 \(sleep.totalAsleepMinutes % 60)分钟"
    }

    /// Build 32 task ① (G-1-1, GPT review of PR #36): sleep goal +
    /// shortfall on the Today sleep card, computed independently from
    /// the same verified last-night session the card's main figure
    /// comes from — never from the seven-day recovery report, whose
    /// most recent day is the night before last. The shortfall is an
    /// Int, so it never prints as "42.0 分钟". No target set → no line.
    /// Report not loaded / night not verified / night anomalous →
    /// target + date with "短缺未知" / "数据异常", never a fabricated
    /// number. No session at all → target only.
    private var sleepGoalLine: String? {
        // Validate before any Int conversion: sleepTargetHoursText calls
        // Int(minutes), which traps on NaN / ±Inf / out-of-range input.
        // evaluate() guards the same range, but it runs after the text
        // is built, so an invalid stored target would crash first.
        // Invalid target -> no line, exactly like no target set.
        guard let target = displaySleepTargetMinutes, target.isFinite,
              target > 0, target <= 1440 else { return nil }
        let targetText = "目标 \(sleepTargetHoursText(target))"
        guard let wakeDate = displaySleepWakeDate else { return targetText }
        let dateText = wakeDate.formatted(sleepGoalDayStyle)
        switch LastNightSleepShortfall.evaluate(
            targetMinutes: target,
            sessionMinutes: displaySleep?.totalAsleepMinutes,
            wakeDate: wakeDate,
            history: displaySleepHistory,
            verified: displayIsSleepVerified(on: wakeDate)
        ) {
        case .shortfall(let minutes, _):
            return "\(targetText) · \(dateText)短缺 \(minutes) 分钟"
        case .reachedTarget:
            return "\(targetText) · \(dateText)已达标"
        case .refused(.anomalous):
            return "\(targetText) · \(dateText)数据异常"
        case .refused:
            return "\(targetText) · \(dateText)短缺未知"
        case .none:
            return targetText
        }
    }

    private var sleepGoalDayStyle: Date.FormatStyle {
        .dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN"))
    }


    private func sleepTargetHoursText(_ minutes: Double) -> String {
        // Callers pass a validated target (finite, 0...1440). Round the
        // same way LastNightSleepShortfall.evaluate does (rounded(),
        // nearest-or-away) so the displayed target and the shortfall
        // math never disagree (e.g. 479.6 shows "8 小时" and evaluates
        // against 480); plain Int() truncation would show 479.
        let total = Int(minutes.rounded())
        if total % 60 == 0 { return "\(total / 60) 小时" }
        return "\(total / 60) 小时 \(total % 60) 分钟"
    }
    private func freshness(of recordedAt: Date?) -> (String, Color) {
        guard let recordedAt else { return ("暂无记录", HealthTheme.v3Muted) }
        switch FreshnessEvaluator.evaluate(recordedAt: recordedAt, now: .now, acceptableAge: 24 * 3600) {
        case .recent: return ("近期记录", HealthTheme.v3RecoveryText)
        case .old: return ("记录较旧", HealthTheme.v3EnergyText)
        case .future: return ("时间异常", HealthTheme.v3EnergyText)
        case .noData: return ("暂无记录", HealthTheme.v3Muted)
        }
    }

    private func levelLine(present: Int, total: Int, primaryRecordedAt: Date?) -> (String, Color) {
        if present == 0 { return ("暂无记录", HealthTheme.v3Muted) }
        if present < total {
            return ("部分记录 · \(present)/\(total) 项指标", HealthTheme.v3EnergyText)
        }
        let (fresh, color) = freshness(of: primaryRecordedAt)
        return ("\(fresh) · \(present)/\(total) 项指标", color)
    }

    private func displayValue(_ id: String) -> (String, String) {
        guard let metric = HealthCatalog.byID[id], let reading = health.readings[id] else { return ("—", "") }
        return (metric.display(reading.value), metric.unitText)
    }

    private func supportingValue(_ id: String, label: String) -> String {
        guard let metric = HealthCatalog.byID[id], let reading = health.readings[id] else { return "" }
        return "\(label) \(metric.display(reading.value)) \(metric.unitText)"
    }

    private var modules: [TodayModule] {
        let readings = health.readings
        let sleep = displaySleep
        let sleepMinutes = sleep?.totalAsleepMinutes ?? 0
        let sleepPresent = sleepMinutes > 0 ? 1 : 0

        let sleepSupporting: String
        if let window = displaySleepWindow {
            sleepSupporting = "\(ChineseDateTime.time(window.lowerBound)) – \(ChineseDateTime.time(window.upperBound))"
        } else if sleepMinutes > 0, let sleep {
            sleepSupporting = "深睡 \(sleep.minutesByStage[.deep] ?? 0)分钟 · 快速眼动睡眠（REM） \(sleep.minutesByStage[.rem] ?? 0)分钟"
        } else {
            sleepSupporting = ""
        }
        let sleepLevel: (String, Color)
        if sleepPresent == 0 {
            sleepLevel = ("暂无记录", HealthTheme.v3Muted)
        } else if let window = displaySleepWindow {
            let (fresh, color) = freshness(of: window.upperBound)
            sleepLevel = ("\(fresh) · 1/1 项指标", color)
        } else {
            sleepLevel = ("已记录 · 1/1 项指标", HealthTheme.v3RecoveryText)
        }
        let sleepModule = TodayModule(
            id: .sleep, title: "睡眠", icon: "moon.zzz.fill",
            color: HealthTheme.v3Sleep, textColor: HealthTheme.v3SleepText,
            primaryMetricID: nil,
            primaryValue: sleepDurationText, primaryUnit: "",
            supportingLine: sleepSupporting,
            levelLine: sleepLevel.0, levelColor: sleepLevel.1,
            goalLine: sleepGoalLine,
            presentCount: sleepPresent, totalCount: 1
        )

        let hrv = readings["hrv"]
        let rhr = readings["restingHeartRate"]
        let recoveryPresent = [hrv, rhr].compactMap { $0 }.count
        let (hrvValue, hrvUnit) = displayValue("hrv")
        let recoveryLevel = levelLine(present: recoveryPresent, total: 2, primaryRecordedAt: hrv?.recordedAt)
        let recoveryModule = TodayModule(
            id: .recovery, title: "恢复", icon: "waveform.path.ecg",
            color: HealthTheme.v3Recovery, textColor: HealthTheme.v3RecoveryText,
            primaryMetricID: "hrv",
            primaryValue: hrvValue, primaryUnit: hrvUnit,
            supportingLine: supportingValue("restingHeartRate", label: "静息心率"),
            levelLine: recoveryLevel.0, levelColor: recoveryLevel.1,
            presentCount: recoveryPresent, totalCount: 2
        )

        let rr = readings["respiratoryRate"]
        let stressPresent = [hrv, rr].compactMap { $0 }.count
        let (rrValue, rrUnit) = displayValue("respiratoryRate")
        let stressLevel = levelLine(present: stressPresent, total: 2, primaryRecordedAt: rr?.recordedAt)
        let stressModule = TodayModule(
            id: .stress, title: "压力", icon: "wind",
            color: HealthTheme.v3Stress, textColor: HealthTheme.v3StressText,
            primaryMetricID: "respiratoryRate",
            primaryValue: rrValue, primaryUnit: rrUnit,
            supportingLine: supportingValue("hrv", label: "心率变异性（HRV）"),
            levelLine: stressLevel.0, levelColor: stressLevel.1,
            presentCount: stressPresent, totalCount: 2
        )

        let active = readings["activeEnergy"]
        let basal = readings["basalEnergy"]
        let steps = readings["stepCount"]
        let energyPresent = [active, basal, steps].compactMap { $0 }.count
        let (activeValue, activeUnit) = displayValue("activeEnergy")
        let basalSupporting = supportingValue("basalEnergy", label: "静息能量")
        let energySupporting: String
        if basalSupporting.isEmpty {
            energySupporting = supportingValue("stepCount", label: "步数")
        } else {
            energySupporting = basalSupporting
        }
        let energyLevel = levelLine(present: energyPresent, total: 3, primaryRecordedAt: active?.recordedAt)
        let energyModule = TodayModule(
            id: .energy, title: "身体能量", icon: "flame.fill",
            color: HealthTheme.v3Energy, textColor: HealthTheme.v3EnergyText,
            primaryMetricID: "activeEnergy",
            primaryValue: activeValue, primaryUnit: activeUnit,
            supportingLine: energySupporting,
            levelLine: energyLevel.0, levelColor: energyLevel.1,
            presentCount: energyPresent, totalCount: 3
        )

        let walkHR = readings["walkingHeartRateAverage"]
        let vo2 = readings["vo2Max"]
        let loadPresent = [active, steps, walkHR, vo2].compactMap { $0 }.count
        let (stepsValue, stepsUnit) = displayValue("stepCount")
        let loadLevel = levelLine(present: loadPresent, total: 4, primaryRecordedAt: steps?.recordedAt)
        let loadModule = TodayModule(
            id: .load, title: "运动负荷", icon: "figure.walk",
            color: HealthTheme.v3Load, textColor: HealthTheme.v3LoadText,
            primaryMetricID: "stepCount",
            primaryValue: stepsValue, primaryUnit: stepsUnit,
            supportingLine: supportingValue("activeEnergy", label: "活动能量"),
            levelLine: loadLevel.0, levelColor: loadLevel.1,
            presentCount: loadPresent, totalCount: 4
        )

        return [sleepModule, recoveryModule, stressModule, energyModule, loadModule]
    }
}

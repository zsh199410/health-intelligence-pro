import SwiftUI
import HealthCore

struct TodayView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var habitRingSize = 84.0
    @ScaledMetric(relativeTo: .body) private var sparklineHeight = 64.0
    @EnvironmentObject private var health: HealthViewModel
    @AppStorage("themePreference") private var themePreference: AppThemePreference = .system
    // Build 84：与设置页同一组键，习惯环按自定义目标计算。
    @AppStorage("goalSleepMinutes") private var goalSleepMinutes = CustomGoals.defaultSleepMinutes
    @AppStorage("goalSteps") private var goalSteps = CustomGoals.defaultSteps
    @AppStorage("goalActiveEnergyKcal") private var goalActiveEnergyKcal = CustomGoals.defaultActiveEnergyKcal
    @State private var showSettings = false
    /// Set by RootView so the Sleep module card can switch to the Sleep tab.
    var onOpenSleepTab: () -> Void = {}
    @State private var showStressPageForScreenshots = false
    @State private var showEnergyPageForScreenshots = false
    @State private var showTrainingLoadPageForScreenshots = false
    @State private var pulseSessions: [WeeklyHealthSummary.PulseSession] = []
    @State private var panoramaRange: BodyPanorama.PanoramaRange = .month
    @State private var trainingLoadPageHookUsed = false
    @State private var energyPageHookUsed = false
    @State private var stressPageHookUsed = false
    @State private var heroMetric: HeroMetric = .stress
    @StateObject private var stressLoader = StressDataLoader(repository: HealthKitRepository())

    /// 顶部大指标切换（原创信息层级）：压力为生理信号估算，
    /// 恢复/准备只给依据明细，不生成综合分。
    private enum HeroMetric: String, CaseIterable {
        case stress = "压力估算"
        case hrv = "HRV"
        case recovery = "恢复依据"
        case readiness = "准备参考"
    }

    private let primary = ["restingHeartRate", "hrv", "oxygenSaturation", "respiratoryRate"]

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
                VStack(alignment: .leading, spacing: 30) {
                    pageHeading
                    if !hasNoData { hero; habitRings; todayDeepening; todayPhase2; todayPhase3; todayPhase4; todayPhase5; todayPhase6; todayPhase7; todayPhase8; todayPhase9; todayPhase10; todayPhase11; todayPhase12; todayPhase13 }
                    stateContent
                    footer
                }
                .padding(.horizontal, HealthTheme.pageMargin)
                .lineSpacing(7)
            }
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .scrollBounceBehavior(.basedOnSize)
            .background(HealthTheme.v3Canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { Task { await health.refresh() } } label: { Image(systemName: "arrow.clockwise").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("刷新健康数据").disabled(health.isLoading)
                    Button { showSettings = true } label: { Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44) }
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
            .onChange(of: scenePhase) { _, phase in
                // F1：跨午夜回前台重读，同日不重复全量查询。
                if phase == .active { Task { await health.refreshIfDayChanged() } }
            }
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
                if health.lastRefreshedAt == nil && UserDefaults.standard.bool(forKey: "onboardingComplete") {
                    await health.refresh()
                }
                for id in ["restingHeartRate", "hrv", "oxygenSaturation",
                           "respiratoryRate", "sleepingWristTemperature", "stepCount", "activeEnergy"] {
                    if let metric = HealthCatalog.byID[id], health.trends[id] == nil {
                        await health.loadTrend(for: metric, days: 30)
                    }
                }
                // Build 85 全景三期：五类体征扩载供相关性与季节对比；
                // Build 100 全景六期扩到 400 天供五季完整度/覆盖趋势；
                // 既有基线/周对比/覆盖均按各自窗口切窗，不受扩载影响。
                // 主睡眠仍只读近 186 天，更早季节主睡眠可能缺失、
                // 完整度会被低估，页面脚注已明示。
                for id in ["restingHeartRate", "hrv", "oxygenSaturation",
                           "respiratoryRate", "sleepingWristTemperature"] {
                    if let metric = HealthCatalog.byID[id],
                       (health.trendWindowDays[id] ?? 0) < 400 {
                        await health.loadTrend(for: metric, days: 400)
                    }
                }
                // Build 98 今日五期：步数与活动能量扩载供五季
                // 步数趋势与能量年龄分布（90 天及以上档）；
                // Build 123 今日十期扩到 800 天以完整覆盖上一
                // 自然年；既有周对比/达成率/连续记录/周历均按
                // 各自窗口切窗，不受扩载影响（五/六期窗口外
                // 计数会随更早记录如实增加）。
                for id in ["stepCount", "activeEnergy"] {
                    if let metric = HealthCatalog.byID[id],
                       (health.trendWindowDays[id] ?? 0) < 800 {
                        await health.loadTrend(for: metric, days: 800)
                    }
                }
                if health.sleepHistory.count < 186 {
                    await health.loadSleepHistory(days: 186)
                }
                if health.sleepRegularity == nil {
                    await health.loadSleepRegularity()
                }
                loadPulseSessions()
                await stressLoader.load()
            }
        }
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(LinearGradient(colors: [HealthTheme.v3BrandText, HealthTheme.recovery],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 64, height: 5)
                .accessibilityHidden(true)
            Text("读懂身体的每一天")
                .font(.system(.largeTitle, design: .rounded).weight(.bold)).tracking(-0.7)
                .foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(Date.now.formatted(.dateTime.year().month(.wide).day().weekday(.wide).locale(Locale(identifier: "zh_CN"))))
                .font(.system(.subheadline, design: .rounded).weight(.semibold)).monospacedDigit().tracking(-0.35)
                .foregroundStyle(HealthTheme.v3Muted)
        }
        .padding(.top, 22)
    }

    private var heroColor: Color {
        switch heroMetric {
        case .stress: return HealthTheme.stress
        case .hrv: return HealthTheme.coral
        case .recovery: return HealthTheme.recovery
        case .readiness: return HealthTheme.v3BrandText
        }
    }

    private var stressEstimate: StressEstimate {
        StressCalculator.estimate(
            hours: stressLoader.hourlyInputs(),
            hrvBaseline: BaselineAnalyzer.summarize(points: health.trends["hrv"] ?? [], now: .now).baseline,
            restingBaseline: BaselineAnalyzer.summarize(points: health.trends["restingHeartRate"] ?? [], now: .now).baseline,
            restingHeartRate: health.readings["restingHeartRate"]?.value,
            restingHeartRateRecordedAt: health.readings["restingHeartRate"]?.recordedAt,
            now: .now)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 22) {
            Picker("顶部指标", selection: $heroMetric) {
                ForEach(HeroMetric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .tint(heroColor)
            .frame(minHeight: 44)
            .accessibilityIdentifier("today-hero-metric")
            heroContent
            sparkline
        }
        .padding(27)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [heroColor.opacity(0.44), heroColor.opacity(0.24), heroColor.opacity(0.10)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [heroColor.opacity(0.68), heroColor.opacity(0.24)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1))
        .shadow(color: heroColor.opacity(0.28), radius: 30, x: 0, y: 14)
        .animation(reduceMotion ? nil : HealthTheme.settleSpring, value: heroMetric)
        .accessibilityIdentifier("today-hero")
    }

    @ViewBuilder
    private var heroContent: some View {
        switch heroMetric {
        case .stress:
            let estimate = stressEstimate
            heroHeadline(value: estimate.level == .insufficient ? "数据不足" : estimate.level.rawValue,
                         badge: "生理信号估算 · 可信度\(estimate.confidence.rawValue)",
                         line: estimate.drivers.first ?? "依据 HRV、静息心率与呼吸相对个人基线的偏离；不是压力诊断。")
            Text("更新于 \((stressLoader.loadedAt ?? health.lastRefreshedAt ?? Date()).formatted(sampleDateStyle)) · 依据 \(estimate.coveredInputs)/\(estimate.totalInputs) 项输入")
                .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
        case .hrv:
            if let reading = health.readings["hrv"] {
                heroHeadline(value: "\(Int(reading.value.rounded())) ms",
                             badge: "最近一次记录",
                             line: "\(reading.recordedAt.formatted(sampleDateStyle)) · 来源：Apple 健康 · \(reading.source)")
            } else {
                heroHeadline(value: "暂无数据", badge: "HRV", line: "还没有可读取的 HRV 记录，无记录不等于异常。")
            }
        case .recovery:
            heroHeadline(value: sleepDurationText == "—" ? "依据明细" : sleepDurationText,
                         badge: "不生成恢复分",
                         line: "看主睡眠、静息心率与 HRV 相对个人基线的位置，明细在下方全景与恢复页。")
        case .readiness:
            heroHeadline(value: "参考说法", badge: "不生成准备指数",
                         line: "结合昨夜睡眠与今日负荷信号安排强度；数据不足时只提示复测与休息。")
        }
    }

    private func heroBadge(_ badge: String) -> some View {
        Text(badge).font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundStyle(HealthTheme.v3Ink)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(heroColor.opacity(0.34), in: Capsule())
            .overlay(Capsule().strokeBorder(heroColor.opacity(0.46), lineWidth: 1))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func heroHeadline(value: String, badge: String, line: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // At accessibility text sizes the badge drops below the value
            // instead of squeezing the headline into truncation.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    heroValue(value)
                    heroBadge(badge)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    heroValue(value)
                    heroBadge(badge)
                    Spacer(minLength: 0)
                }
            }
            Text(line).font(.subheadline).foregroundStyle(HealthTheme.v3Muted)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func heroValue(_ value: String) -> some View {
        Text(value).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit().tracking(-0.7)
            .foregroundStyle(HealthTheme.v3Ink)
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 今日起伏小图：近 30 天 HRV 趋势折线，无数据明示。
    @ViewBuilder
    private var sparkline: some View {
        let points = (health.trends["hrv"] ?? []).suffix(30)
        if points.count >= 2 {
            GeometryReader { geo in
                let values = points.map(\.value)
                let lo = values.min() ?? 0
                let hi = values.max() ?? 1
                let span = max(hi - lo, 1)
                let coords = points.enumerated().map { index, point in
                    CGPoint(x: geo.size.width * CGFloat(index) / CGFloat(max(points.count - 1, 1)),
                            y: geo.size.height * (1 - CGFloat((point.value - lo) / span)))
                }
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                        path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                    }
                    .stroke(heroColor.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Path { path in
                        guard let first = coords.first, let last = coords.last else { return }
                        path.move(to: CGPoint(x: first.x, y: geo.size.height))
                        coords.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: last.x, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [heroColor.opacity(0.32), heroColor.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { path in
                        guard let first = coords.first else { return }
                        path.move(to: first)
                        coords.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(heroColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    if let last = coords.last {
                        Circle().fill(heroColor)
                            .frame(width: 13, height: 13)
                            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 2))
                            .position(last)
                    }
                }
            }
            .frame(height: sparklineHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("近 30 天 HRV 起伏")
            .accessibilityValue("共 \(points.count) 天记录，最低 \(Int((points.map(\.value).min() ?? 0).rounded())) 毫秒，最高 \(Int((points.map(\.value).max() ?? 0).rounded())) 毫秒")
            .accessibilityIdentifier("today-hero-sparkline")
        } else {
            Text("趋势数据不足，暂无起伏图。").font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
        }
    }

    /// 习惯圆环：只用已有读数，缺项显示暂无，不补造。
    private var habitRings: some View {
        // Four across at normal sizes; two-by-two at accessibility sizes
        // so ring labels stay readable instead of shrinking to fit.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18),
                                 count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 18) {
            habitRing(title: "睡眠", text: sleepDurationText == "—" ? "暂无" : sleepDurationText,
                      fraction: todayGoals[0].fraction, detail: todayGoals[0].detailLine,
                      color: HealthTheme.v3SleepText)
            habitRing(title: "步数", text: health.readings["stepCount"].map { "\(Int($0.value))" } ?? "暂无",
                      fraction: todayGoals[1].fraction, detail: todayGoals[1].detailLine,
                      color: HealthTheme.recovery)
            habitRing(title: "活动能量", text: health.readings["activeEnergy"].map { "\(Int($0.value))" } ?? "暂无",
                      fraction: todayGoals[2].fraction, detail: todayGoals[2].detailLine,
                      color: HealthTheme.coral)
            habitRing(title: "日光/呼吸", text: "暂无", fraction: nil, detail: nil,
                      color: HealthTheme.stress)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-habit-rings")
    }

    private func habitRing(title: String, text: String, fraction: Double?, detail: String?, color: Color) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().stroke(color.opacity(0.22), lineWidth: 14)
                if let fraction {
                    Circle().trim(from: 0, to: max(min(fraction, 1), 0))
                        .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(text).font(.system(.caption2, design: .rounded).weight(.semibold)).monospacedDigit()
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .padding(.horizontal, 8)
            }
            .frame(width: habitRingSize, height: habitRingSize)
            .animation(reduceMotion ? nil : HealthTheme.settleSpring, value: fraction)
            Text(title).font(.system(.caption, design: .rounded).weight(.semibold)).foregroundStyle(HealthTheme.v3Ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail).font(.caption2).foregroundStyle(HealthTheme.v3Muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(fraction.map { "\(text)，约为参考目标的百分之\(Int((min(max($0, 0), 1) * 100).rounded()))" } ?? text)
    }


    private var todayGoals: [TodayDeepening.GoalProgress] {
        TodayDeepening.todayGoals(
            sleepMinutes: health.sleep?.totalAsleepMinutes,
            steps: health.readings["stepCount"]?.value,
            activeEnergy: health.readings["activeEnergy"]?.value,
            goals: CustomGoals(sleepMinutes: goalSleepMinutes,
                               steps: goalSteps,
                               activeEnergyKcal: goalActiveEnergyKcal))
    }

    /// Build 77 今日深化：周活动对比 + 体征新鲜度总览（目标环在上方习惯环）。
    private var todayDeepening: some View {
        let stepsWeek = TodayDeepening.weeklyComparison(
            points: health.trends["stepCount"] ?? [], unit: "步",
            now: Date(), calendar: .current)
        let energyWeek = TodayDeepening.weeklyComparison(
            points: health.trends["activeEnergy"] ?? [], unit: "千卡",
            now: Date(), calendar: .current)
        let freshness = TodayDeepening.freshnessOverview(entries: [
            (title: "静息心率", recordedAt: health.readings["restingHeartRate"]?.recordedAt),
            (title: "HRV", recordedAt: health.readings["hrv"]?.recordedAt),
            (title: "血氧", recordedAt: health.readings["oxygenSaturation"]?.recordedAt),
            (title: "呼吸频率", recordedAt: health.readings["respiratoryRate"]?.recordedAt),
            (title: "步数", recordedAt: health.readings["stepCount"]?.recordedAt),
            (title: "活动能量", recordedAt: health.readings["activeEnergy"]?.recordedAt),
            (title: "睡眠", recordedAt: health.sleepWindow?.upperBound),
        ], now: Date())
        return VStack(alignment: .leading, spacing: 20) {
            Text("今日目标与本周活动").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Text(TodayDeepening.goalNote).font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                .fixedSize(horizontal: false, vertical: true)
            Label("步数周对比", systemImage: "figure.walk")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
            Text(stepsWeek.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            Label("活动能量周对比", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
            Text(energyWeek.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            Divider().opacity(0.22)
            Label("体征新鲜度", systemImage: "clock.arrow.circlepath")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
            Text(freshness.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(freshness.items, id: \.title) { item in
                HStack {
                    Text(item.title).font(.footnote).foregroundStyle(HealthTheme.v3Ink)
                    Spacer()
                    Text("\(item.bucket.rawValue) · \(item.ageLine)")
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                }
                .frame(minHeight: 42)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-deepening")
    }

    /// Build 83 今日二期：周目标达成率 + 连续记录天数。
    /// 数据复用既有 30 天趋势与睡眠历史，不新增查询；无记录不等于没活动。
    private var todayPhase2: some View {
        let now = Date()
        let weekly = TodayDeepeningPhase2.weeklyGoals(
            sleepPoints: sleepTrendPoints,
            stepPoints: health.trends["stepCount"] ?? [],
            energyPoints: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        let streaks = TodayDeepeningPhase2.recordingStreaks(entries: [
            (title: "睡眠", points: sleepTrendPoints),
            (title: "步数", points: health.trends["stepCount"] ?? []),
            (title: "活动能量", points: health.trends["activeEnergy"] ?? []),
        ], now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("本周达成与连续记录").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("周目标达成率", systemImage: "target")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-weekly-goals")
            ForEach(weekly, id: \.title) { item in
                Text(item.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("连续记录天数", systemImage: "calendar.badge.checkmark")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-recording-streaks")
            ForEach(streaks, id: \.title) { item in
                Text(item.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase2")
    }

    /// Build 88 今日三期：活动时段分布 + 步数周历。
    /// 时段分布复用压力逐时输入（最近24小时），周历复用步数趋势
    /// （已扩载 90 天）；无记录不等于没活动，本周未过完单独标注。
    private var todayPhase3: some View {
        let now = Date()
        let distribution = TodayDeepeningPhase3.activityDistribution(
            hours: stressLoader.hourlyInputs(), now: now, calendar: .current)
        let calendar = TodayDeepeningPhase3.stepsWeeklyCalendar(
            points: health.trends["stepCount"] ?? [],
            goal: Double(goalSteps), now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("活动时段与步数周历").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("活动时段分布", systemImage: "clock")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-activity-distribution")
            Text(distribution.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            Divider().opacity(0.22)
            Label("步数周历", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-weekly-calendar")
            Text(calendar.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(calendar.weeks.reversed()) { week in
                Text(week.lineText(calendar: .current))
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase3")
    }

    /// Build 93 今日四期：能量周历 + 活动日规律。
    /// 复用活动能量趋势（已扩载 90 天）与自定义参考目标；
    /// 活动日是近似口径、不是正式锻炼记录，没记录不等于没活动。
    private var todayPhase4: some View {
        let now = Date()
        let calendar = TodayDeepeningPhase4.energyWeeklyCalendar(
            points: health.trends["activeEnergy"] ?? [],
            goal: Double(goalActiveEnergyKcal), now: now, calendar: .current)
        let pattern = TodayDeepeningPhase4.activityDayPattern(
            points: health.trends["activeEnergy"] ?? [],
            goal: Double(goalActiveEnergyKcal), now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("能量周历与活动日规律").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("能量周历", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-weekly-calendar")
            Text(calendar.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(calendar.weeks.reversed()) { week in
                Text(week.lineText(calendar: .current))
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("活动日规律", systemImage: "figure.run")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-activity-day-pattern")
            Text(pattern.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase4")
    }

    /// Build 98 今日五期：步数季节趋势 + 能量年龄分布。
    /// 复用步数与活动能量趋势（已扩载 400 天）；季节差不代表
    /// 活动够不够，年龄档只说明记录新不新，没记录不等于没活动。
    private var todayPhase5: some View {
        let now = Date()
        let steps = TodayDeepeningPhase5.stepsSeasonalTrend(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyAge = TodayDeepeningPhase5.energyAgeDistribution(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数季节趋势与能量年龄分布").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数季节趋势", systemImage: "figure.walk")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-seasonal-trend")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.seasons.reversed()) { season in
                Text(season.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量年龄分布", systemImage: "clock.arrow.circlepath")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-age-distribution")
            Text(energyAge.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyAge.bands) { band in
                Text(band.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase5")
    }

    /// Build 103 今日六期：步数年龄分布 + 能量季节趋势。
    /// 复用步数与活动能量趋势（已扩载 400 天）；年龄档只说明
    /// 记录新不新，季节差不代表活动够不够，没记录不等于没活动。
    private var todayPhase6: some View {
        let now = Date()
        let stepsAge = TodayDeepeningPhase6.stepsAgeDistribution(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase6.energySeasonalTrend(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数年龄分布与能量季节趋势").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数年龄分布", systemImage: "clock.arrow.circlepath")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-age-distribution")
            Text(stepsAge.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsAge.bands) { band in
                Text(band.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量季节趋势", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-seasonal-trend")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.seasons.reversed()) { season in
                Text(season.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase6")
    }

    /// Build 108 今日七期：步数周历 + 能量周历。
    /// 复用步数与活动能量趋势（已扩载 400 天）；只算完整日，
    /// 本周至今不与整周比，逐周差不代表活动够不够。
    private var todayPhase7: some View {
        let now = Date()
        let steps = TodayDeepeningPhase7.stepsWeeklyCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase7.energyWeeklyCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数周历与能量周历").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数周历", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-weekly-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.weeks.reversed()) { week in
                Text(week.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量周历", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-weekly-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.weeks.reversed()) { week in
                Text(week.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase7")
    }

    /// Build 113 今日八期：步数月历 + 能量月历。
    /// 复用步数与活动能量趋势（已扩载 400 天）；只算完整日，
    /// 本月至今不与整月比，逐月差不代表活动够不够。
    private var todayPhase8: some View {
        let now = Date()
        let steps = TodayDeepeningPhase8.stepsMonthlyCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase8.energyMonthlyCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数月历与能量月历").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数月历", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-monthly-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.months.reversed()) { month in
                Text(month.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量月历", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-monthly-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.months.reversed()) { month in
                Text(month.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase8")
    }

    /// Build 118 今日九期：步数季度 + 能量季度。
    /// 复用步数与活动能量趋势（已扩载 400 天）；只算完整日，
    /// 本季度至今不与整季比，逐季差不代表活动够不够。
    private var todayPhase9: some View {
        let now = Date()
        let steps = TodayDeepeningPhase9.stepsQuarterlyCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase9.energyQuarterlyCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数季度与能量季度").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数季度", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-quarterly-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.quarters.reversed()) { quarter in
                Text(quarter.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量季度", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-quarterly-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.quarters.reversed()) { quarter in
                Text(quarter.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase9")
    }

    /// Build 123 今日十期：步数年度 + 能量年度。
    /// 复用步数与活动能量趋势（已扩载 800 天）；只算完整日，
    /// 本年至今不与整年比、两年不直接比多少，逐年差不代表
    /// 活动够不够。
    private var todayPhase10: some View {
        let now = Date()
        let steps = TodayDeepeningPhase10.stepsAnnualCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase10.energyAnnualCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数年度与能量年度").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数年度", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-annual-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.years.reversed()) { year in
                Text(year.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量年度", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-annual-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.years.reversed()) { year in
                Text(year.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase10")
    }

    /// Build 128 今日十一期：步数时段 + 能量时段。
    /// 复用步数与活动能量趋势（已扩载 800 天，Core 内切近
    /// 90 个完整日）；日汇总零点锚点无时段信息、单列排除
    /// 不算夜间活动，无带时刻记录点时如实显示暂不能判断
    /// 时段分布，时段间不直接比多少。
    private var todayPhase11: some View {
        let now = Date()
        let steps = TodayDeepeningPhase11.stepsDaypartCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase11.energyDaypartCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数时段与能量时段").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数时段", systemImage: "clock")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-daypart-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.dayparts) { part in
                Text(part.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量时段", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-daypart-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.dayparts) { part in
                Text(part.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase11")
    }

    /// Build 133 今日十二期：步数工作日周末 + 能量工作日周末。
    /// 复用步数与活动能量趋势（已扩载 800 天，Core 内切近
    /// 90 个完整日）；日汇总零点锚点按归日计入，只按星期几
    /// 分、节假日与调休不识别，两边天数不同不直接比条数。
    private var todayPhase12: some View {
        let now = Date()
        let steps = TodayDeepeningPhase12.stepsWeekdayWeekendCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase12.energyWeekdayWeekendCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数工作日周末与能量工作日周末").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数工作日周末", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-weekday-weekend-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.sides) { side in
                Text(side.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量工作日周末", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-weekday-weekend-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.sides) { side in
                Text(side.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase12")
    }

    /// Build 138 今日十三期：步数星期几 + 能量星期几。
    /// 复用步数与活动能量趋势（已扩载 800 天，Core 内切近
    /// 90 个完整日）；日汇总零点锚点按归日计入，只按星期几
    /// 分、节假日与调休不识别，各星期天数不同不直接比条数。
    private var todayPhase13: some View {
        let now = Date()
        let steps = TodayDeepeningPhase13.stepsWeekdayCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energy = TodayDeepeningPhase13.energyWeekdayCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 143 今日十四期：步数月份 + 能量月份。
        /// 复用步数与活动能量趋势（已扩载 800 天，Core 内切近
        /// 365 个完整日）；日汇总零点锚点按归日所在月份计入，
        /// 不同年份同月合并，各月天数不同不直接比条数。
        let stepsMonth = TodayDeepeningPhase14.stepsMonthCalendar(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyMonth = TodayDeepeningPhase14.energyMonthCalendar(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 148 今日十五期：步数近30天对照 +
        /// 能量近30天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 60 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然月切分，任一段无记录不能对照。
        let stepsRolling = TodayDeepeningPhase15.stepsRolling30(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling = TodayDeepeningPhase15.energyRolling30(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 153 今日十六期：步数近7天对照 +
        /// 能量近7天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 14 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，短窗中位数更易被单日左右，
        /// 任一段无记录不能对照。
        let stepsRolling7 = TodayDeepeningPhase16.stepsRolling7(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling7 = TodayDeepeningPhase16.energyRolling7(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 158 今日十七期：步数近14天对照 +
        /// 能量近14天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 28 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口介于近7天与近30天之间，
        /// 任一段无记录不能对照。
        let stepsRolling14 = TodayDeepeningPhase17.stepsRolling14(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling14 = TodayDeepeningPhase17.energyRolling14(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 163 今日十八期：步数近21天对照 +
        /// 能量近21天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 42 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口介于近14天与近30天之间，
        /// 任一段无记录不能对照。
        let stepsRolling21 = TodayDeepeningPhase18.stepsRolling21(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling21 = TodayDeepeningPhase18.energyRolling21(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 168 今日十九期：步数近28天对照 +
        /// 能量近28天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 56 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口介于近21天与近30天之间，
        /// 任一段无记录不能对照。
        let stepsRolling28 = TodayDeepeningPhase19.stepsRolling28(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling28 = TodayDeepeningPhase19.energyRolling28(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 173 今日二十期：步数近35天对照 +
        /// 能量近35天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 70 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天与近30天，
        /// 任一段无记录不能对照。
        let stepsRolling35 = TodayDeepeningPhase20.stepsRolling35(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling35 = TodayDeepeningPhase20.energyRolling35(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 178 今日二十一期：步数近42天对照 +
        /// 能量近42天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 84 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天与近35天，
        /// 任一段无记录不能对照。
        let stepsRolling42 = TodayDeepeningPhase21.stepsRolling42(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling42 = TodayDeepeningPhase21.energyRolling42(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 183 今日二十二期：步数近49天对照 +
        /// 能量近49天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 98 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天与近42天，任一段无记录不能对照。
        let stepsRolling49 = TodayDeepeningPhase22.stepsRolling49(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling49 = TodayDeepeningPhase22.energyRolling49(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 188 今日二十三期：步数近56天对照 +
        /// 能量近56天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 112 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天与近49天，任一段无记录不能对照。
        let stepsRolling56 = TodayDeepeningPhase23.stepsRolling56(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling56 = TodayDeepeningPhase23.energyRolling56(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 193 今日二十四期：步数近63天对照 +
        /// 能量近63天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 126 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天与近56天，
        /// 任一段无记录不能对照。
        let stepsRolling63 = TodayDeepeningPhase24.stepsRolling63(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling63 = TodayDeepeningPhase24.energyRolling63(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 198 今日二十五期：步数近70天对照 +
        /// 能量近70天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 140 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天与近63天，
        /// 任一段无记录不能对照。
        let stepsRolling70 = TodayDeepeningPhase25.stepsRolling70(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling70 = TodayDeepeningPhase25.energyRolling70(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 203 今日二十六期：步数近77天对照 +
        /// 能量近77天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 154 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天与近70天，
        /// 任一段无记录不能对照。
        let stepsRolling77 = TodayDeepeningPhase26.stepsRolling77(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling77 = TodayDeepeningPhase26.energyRolling77(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 208 今日二十七期：步数近84天对照 +
        /// 能量近84天对照。复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 168 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天与近77天，任一段无记录不能对照。
        let stepsRolling84 = TodayDeepeningPhase27.stepsRolling84(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling84 = TodayDeepeningPhase27.energyRolling84(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// 步数近91天对照与能量近91天对照（今日二十八期）：
        /// 近 91 个完整日与紧挨着的此前 91 个完整日对照，
        /// 今天不进窗口；复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 182 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天与近84天，任一段无记录不能对照。
        let stepsRolling91 = TodayDeepeningPhase28.stepsRolling91(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling91 = TodayDeepeningPhase28.energyRolling91(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// 步数近98天对照与能量近98天对照（今日二十九期）：
        /// 近 98 个完整日与紧挨着的此前 98 个完整日对照，
        /// 今天不进窗口；复用步数与活动能量趋势
        /// （已扩载 800 天，Core 内切近 196 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天与近91天，
        /// 任一段无记录不能对照。
        let stepsRolling98 = TodayDeepeningPhase29.stepsRolling98(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling98 = TodayDeepeningPhase29.energyRolling98(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 223 今日三十期：步数/能量近105天对照
        /// （已扩载 800 天，Core 内切近 210 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天与近98天，
        /// 任一段无记录不能对照。
        let stepsRolling105 = TodayDeepeningPhase30.stepsRolling105(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling105 = TodayDeepeningPhase30.energyRolling105(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 228 今日三十一期：步数/能量近112天对照
        /// （已扩载 800 天，Core 内切近 224 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天与近105天，
        /// 任一段无记录不能对照。
        let stepsRolling112 = TodayDeepeningPhase31.stepsRolling112(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling112 = TodayDeepeningPhase31.energyRolling112(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 233 今日三十二期：步数/能量近119天对照
        /// （已扩载 800 天，Core 内切近 238 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天与近112天，
        /// 任一段无记录不能对照。
        let stepsRolling119 = TodayDeepeningPhase32.stepsRolling119(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling119 = TodayDeepeningPhase32.energyRolling119(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 238 今日三十三期：步数/能量近126天对照
        /// （已扩载 800 天，Core 内切近 252 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天与近119天，
        /// 任一段无记录不能对照。
        let stepsRolling126 = TodayDeepeningPhase33.stepsRolling126(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling126 = TodayDeepeningPhase33.energyRolling126(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 243 今日三十四期：步数/能量近133天对照
        /// （已扩载 800 天，Core 内切近 266 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天与近126天，
        /// 任一段无记录不能对照。
        let stepsRolling133 = TodayDeepeningPhase34.stepsRolling133(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling133 = TodayDeepeningPhase34.energyRolling133(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 248 今日三十五期：步数/能量近140天对照
        /// （已扩载 800 天，Core 内切近 280 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天与近133天，
        /// 任一段无记录不能对照。
        let stepsRolling140 = TodayDeepeningPhase35.stepsRolling140(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling140 = TodayDeepeningPhase35.energyRolling140(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 253 今日三十六期：步数/能量近147天对照
        /// （已扩载 800 天，Core 内切近 294 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天与近140天，
        /// 任一段无记录不能对照。
        let stepsRolling147 = TodayDeepeningPhase36.stepsRolling147(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling147 = TodayDeepeningPhase36.energyRolling147(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 258 今日三十七期：步数/能量近154天对照
        /// （已扩载 800 天，Core 内切近 308 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天与近147天，
        /// 任一段无记录不能对照。
        let stepsRolling154 = TodayDeepeningPhase37.stepsRolling154(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling154 = TodayDeepeningPhase37.energyRolling154(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 263 今日三十八期：步数/能量近161天对照
        /// （已扩载 800 天，Core 内切近 322 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天与近154天，
        /// 任一段无记录不能对照。
        let stepsRolling161 = TodayDeepeningPhase38.stepsRolling161(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling161 = TodayDeepeningPhase38.energyRolling161(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        /// Build 268 今日三十九期：步数/能量近168天对照
        /// （已扩载 800 天，Core 内切近 336 个完整日）；
        /// 日汇总零点锚点按归日所在段计入，滚动窗口
        /// 不按自然周切分，窗口长于近28天、近30天、
        /// 近35天、近42天、近49天、近56天、近63天、
        /// 近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天与近161天，
        /// 任一段无记录不能对照。
        let stepsRolling168 = TodayDeepeningPhase39.stepsRolling168(
            points: health.trends["stepCount"] ?? [],
            now: now, calendar: .current)
        let energyRolling168 = TodayDeepeningPhase39.energyRolling168(
            points: health.trends["activeEnergy"] ?? [],
            now: now, calendar: .current)
        return VStack(alignment: .leading, spacing: 20) {
            Text("步数星期几与能量星期几").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
            Label("步数星期几", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-weekday-calendar")
            Text(steps.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(steps.days) { day in
                Text(day.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量星期几", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-weekday-calendar")
            Text(energy.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energy.days) { day in
                Text(day.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数月份与能量月份").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase14")
            Label("步数月份", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-month-calendar")
            Text(stepsMonth.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsMonth.months) { month in
                Text(month.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量月份", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-month-calendar")
            Text(energyMonth.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyMonth.months) { month in
                Text(month.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近30天对照与能量近30天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase15")
            Label("步数近30天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling30")
            Text(stepsRolling.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近30天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling30")
            Text(energyRolling.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近7天对照与能量近7天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase16")
            Label("步数近7天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling7")
            Text(stepsRolling7.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling7.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近7天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling7")
            Text(energyRolling7.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling7.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近14天对照与能量近14天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase17")
            Label("步数近14天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling14")
            Text(stepsRolling14.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling14.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近14天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling14")
            Text(energyRolling14.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling14.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近21天对照与能量近21天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase18")
            Label("步数近21天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling21")
            Text(stepsRolling21.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling21.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近21天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling21")
            Text(energyRolling21.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling21.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近28天对照与能量近28天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase19")
            Label("步数近28天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling28")
            Text(stepsRolling28.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling28.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近28天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling28")
            Text(energyRolling28.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling28.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近35天对照与能量近35天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase20")
            Label("步数近35天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling35")
            Text(stepsRolling35.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling35.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近35天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling35")
            Text(energyRolling35.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling35.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近42天对照与能量近42天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase21")
            Label("步数近42天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling42")
            Text(stepsRolling42.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling42.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近42天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling42")
            Text(energyRolling42.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling42.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近49天对照与能量近49天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase22")
            Label("步数近49天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling49")
            Text(stepsRolling49.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling49.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近49天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling49")
            Text(energyRolling49.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling49.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近56天对照与能量近56天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase23")
            Label("步数近56天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling56")
            Text(stepsRolling56.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling56.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近56天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling56")
            Text(energyRolling56.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling56.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近63天对照与能量近63天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase24")
            Label("步数近63天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling63")
            Text(stepsRolling63.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling63.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近63天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling63")
            Text(energyRolling63.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling63.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近70天对照与能量近70天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase25")
            Label("步数近70天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling70")
            Text(stepsRolling70.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling70.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近70天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling70")
            Text(energyRolling70.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling70.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近77天对照与能量近77天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase26")
            Label("步数近77天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling77")
            Text(stepsRolling77.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling77.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近77天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling77")
            Text(energyRolling77.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling77.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近84天对照与能量近84天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase27")
            Label("步数近84天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling84")
            Text(stepsRolling84.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling84.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近84天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling84")
            Text(energyRolling84.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling84.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近91天对照与能量近91天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase28")
            Label("步数近91天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling91")
            Text(stepsRolling91.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling91.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近91天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling91")
            Text(energyRolling91.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling91.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近98天对照与能量近98天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase29")
            Label("步数近98天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling98")
            Text(stepsRolling98.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling98.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近98天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling98")
            Text(energyRolling98.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling98.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近105天对照与能量近105天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase30")
            Label("步数近105天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling105")
            Text(stepsRolling105.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling105.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近105天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling105")
            Text(energyRolling105.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling105.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近112天对照与能量近112天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase31")
            Label("步数近112天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling112")
            Text(stepsRolling112.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling112.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近112天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling112")
            Text(energyRolling112.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling112.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近119天对照与能量近119天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase32")
            Label("步数近119天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling119")
            Text(stepsRolling119.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling119.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近119天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling119")
            Text(energyRolling119.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling119.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近126天对照与能量近126天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase33")
            Label("步数近126天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling126")
            Text(stepsRolling126.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling126.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近126天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling126")
            Text(energyRolling126.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling126.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近133天对照与能量近133天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase34")
            Label("步数近133天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling133")
            Text(stepsRolling133.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling133.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近133天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling133")
            Text(energyRolling133.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling133.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近140天对照与能量近140天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase35")
            Label("步数近140天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling140")
            Text(stepsRolling140.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling140.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近140天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling140")
            Text(energyRolling140.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling140.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近147天对照与能量近147天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase36")
            Label("步数近147天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling147")
            Text(stepsRolling147.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling147.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近147天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling147")
            Text(energyRolling147.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling147.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近154天对照与能量近154天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase37")
            Label("步数近154天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling154")
            Text(stepsRolling154.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling154.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近154天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling154")
            Text(energyRolling154.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling154.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Text("步数近161天对照与能量近161天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase38")
            Label("步数近161天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling161")
            Text(stepsRolling161.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling161.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.22)
            Label("能量近161天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling161")
            Text(energyRolling161.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling161.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.2).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.26)
            Text("步数近168天对照与能量近168天对照").font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.55).foregroundStyle(HealthTheme.v3Ink)
                .accessibilityIdentifier("today-phase39")
            Label("步数近168天对照", systemImage: "calendar")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-steps-rolling168")
            Text(stepsRolling168.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.2).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(stepsRolling168.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.2).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().opacity(0.26)
            Label("能量近168天对照", systemImage: "flame")
                .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.v3Ink).symbolRenderingMode(.hierarchical)
                .accessibilityIdentifier("today-energy-rolling168")
            Text(energyRolling168.summaryLine).font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.2).foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(energyRolling168.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote.weight(.medium)).monospacedDigit().tracking(-0.25).foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("today-phase13")
    }

    private var sampleDateStyle: Date.FormatStyle {
        .dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN"))
    }

    private var latestVital: MetricReading? {
        (["heartRate"] + primary).compactMap { health.readings[$0] }.max { $0.recordedAt < $1.recordedAt }
    }

    @ViewBuilder
    private var stateContent: some View {
        if health.isLoading && hasNoData {
            V3LoadingView()
        } else if hasNoData && health.accessState == .notDetermined {
            permissionCard
        } else if hasNoData {
            // 授权四态分开显示：已请求无数据（可能拒绝或无记录）
            // 与读取失败文案不同，均带重试入口。
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label(health.accessState.title,
                          systemImage: health.accessState == .readFailed
                              ? "exclamationmark.triangle.fill" : "tray")
                        .font(HealthTheme.v3SectionFont)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(health.accessState.detail)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                    HStack(spacing: 18) {
                        Button("重新读取") { Task { await health.refresh() } }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .frame(minHeight: 44)
                            .disabled(health.isLoading)
                        Button("授权或调整访问") { Task { await health.connectAndRefresh() } }
                            .buttonStyle(.bordered).controlSize(.large)
                            .frame(minHeight: 44)
                            .disabled(health.isLoading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("today-access-state")
        } else {
            if health.failedMetricIDs.isEmpty == false {
                V3ErrorBanner(failedCount: health.failedMetricIDs.count)
            }
            if isStale {
                V3StaleBanner(lastUpdated: health.lastRefreshedAt ?? .now)
            }
            vitalsSection
            weeklySection
            panoramaSection
            baselineBandSection
            modulesSection
            insightsSection
        }
    }

    /// Build 64 周报一页：近7天睡眠/步数/静息心率与HRV方向/把脉汇总，
    /// 数据不足逐项明示，无合成总分，可分享文本。
    private var weeklySummary: WeeklyHealthSummary.Result {
        WeeklyHealthSummary.generate(.init(
            sleepHours: health.sleepHistory
                .filter { $0.hasRecord && !$0.isAnomalous }
                .map { .init(date: $0.date, value: Double($0.asleepMinutes) / 60) },
            steps: (health.trends["stepCount"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            restingHeartRate: (health.trends["restingHeartRate"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            hrvSDNN: (health.trends["hrv"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            pulseSessions: pulseSessions), now: Date())
    }

    private var weeklySection: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label("本周小结 · 近7天", systemImage: "calendar.badge.clock")
                        .symbolRenderingMode(.hierarchical)
                        .font(HealthTheme.v3SectionFont)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Spacer()
                    ShareLink(item: weeklySummary.textLines.joined(separator: "\n")) {
                        Label("分享", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered).controlSize(.large)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("today-weekly-share")
                }
                ForEach(weeklySummary.items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.v3Ink)
                        Text(item.detail).font(.subheadline.weight(.medium))
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                }
                if !weeklySummary.missingItems.isEmpty {
                    Text("数据不足未纳入：" + weeklySummary.missingItems.joined(separator: "、")
                        + "。缺失不等于正常。")
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                }
                Text("只整理近7天实测，没有合成总分，不作诊断。")
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("today-weekly-summary")
    }

    /// 把脉档案按天归组（同一天多轮取最后一轮算一次），
    /// 倾向用档案脉率/节律现算，口径与报告页近7天行一致。
    private func loadPulseSessions() {
        do {
            let entries = try PulseLocalArchive.load().entries
            let grouped = Dictionary(grouping: entries) {
                Calendar.current.startOfDay(for: $0.optical.end)
            }
            pulseSessions = grouped.values.compactMap { dayEntries in
                guard let entry = dayEntries.max(by: { $0.optical.end < $1.optical.end })
                else { return nil }
                let primary = PulseConstitutionTendency.evaluate(.init(
                    rate: entry.optical.rate,
                    intervalCV: entry.optical.coefficientOfVariation))?.primary.name
                return WeeklyHealthSummary.PulseSession(
                    date: entry.optical.end, primary: primary)
            }.sorted { $0.date < $1.date }
        } catch {
            pulseSessions = []
        }
    }

    /// 身体全景：六类趋势统一卡片组，可切换近7天/近30天。
    /// 顶部连续偏离提醒（只提示变化不诊断），底部睡眠规律性与
    /// 活动-恢复关联一句话；数据不足明示，不编数，无合成总分。
    private var panoramaSection: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 22) {
                Label("身体全景 · \(panoramaRange.title)",
                      systemImage: "chart.line.uptrend.xyaxis")
                    .symbolRenderingMode(.hierarchical)
                    .font(HealthTheme.v3SectionFont)
                    .foregroundStyle(HealthTheme.v3Ink)
                Picker("全景范围", selection: $panoramaRange) {
                    ForEach(BodyPanorama.PanoramaRange.allCases, id: \.self) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .tint(HealthTheme.v3BrandText)
                .frame(minHeight: 44)
                .accessibilityIdentifier("today-panorama-range")
                if let alert = panoramaAlert {
                    Label(alert, systemImage: "exclamationmark.bubble.fill")
                        .font(.footnote)
                        .foregroundStyle(HealthTheme.v3EnergyText)
                        .accessibilityIdentifier("today-panorama-alert")
                }
                ForEach(["restingHeartRate", "hrv", "oxygenSaturation",
                         "respiratoryRate", "sleepingWristTemperature"], id: \.self) { id in
                    if let metric = HealthCatalog.byID[id] {
                        panoramaRow(metric: metric)
                        Divider().opacity(0.22)
                    }
                }
                sleepPanoramaRow
                Divider().opacity(0.22)
                Text(panoramaAssociationLine)
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    .accessibilityIdentifier("today-panorama-association")
                Divider().opacity(0.22)
                Text(PanoramaDeepening.coverageSummary(rows: panoramaCoverageRows,
                                                       range: panoramaRange))
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    .accessibilityIdentifier("today-panorama-coverage")
                ForEach(panoramaCoverageRows, id: \.name) { row in
                    Text(row.line)
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(panoramaFluctuationHints, id: \.self) { hint in
                        Label(hint, systemImage: "waveform.path.ecg")
                            .font(.footnote)
                            .foregroundStyle(HealthTheme.v3EnergyText)
                    }
                }
                .accessibilityIdentifier("today-panorama-fluctuation")
                Divider().opacity(0.22)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(panoramaCorrelationHints, id: \.self) { hint in
                        Label(hint, systemImage: "arrow.left.arrow.right")
                            .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-correlation")
                VStack(alignment: .leading, spacing: 12) {
                    Text("季节对比").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(panoramaSeasonalRows, id: \.name) { row in
                        Text(row.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-seasonal")
                Divider().opacity(0.22)
                VStack(alignment: .leading, spacing: 12) {
                    Text("指标新鲜度周历").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaFreshness.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaFreshness.weeks.reversed()),
                            id: \.weekStart) { week in
                        Text(week.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-freshness")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖率趋势").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(panoramaCoverageTrendRows, id: \.name) { row in
                        Text(row.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-coverage-trend")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖完整度周历").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompleteness.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompleteness.weeks.reversed()),
                            id: \.weekStart) { week in
                        Text(week.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-completeness-calendar")
                VStack(alignment: .leading, spacing: 12) {
                    Text("指标年龄分布").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaAgeDistribution.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaAgeDistribution.bands, id: \.label) { band in
                        Text(band.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("today-panorama-age-distribution")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度季节趋势").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessSeasonal.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompletenessSeasonal.seasons
                        .reversed()), id: \.label) { season in
                        Text(season.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-seasonal")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖季节趋势").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageSeasonal.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCoverageSeasonal.seasons
                        .reversed()), id: \.label) { season in
                        Text(season.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("五类体征读近 400 天、主睡眠只读近 186 天，更早季节主睡眠可能缺失，完整度与覆盖会被低估；没有记录不等于当时身体异常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-seasonal")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度周历（完整日）").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessWeekly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompletenessWeekly.weeks
                        .reversed()), id: \.weekStart) { week in
                        Text(week.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-weekly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖周历").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageWeekly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCoverageWeekly.weeks
                        .reversed()), id: \.weekStart) { week in
                        Text(week.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("周历只算完整日，今天不进分母；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-weekly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度月历").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessMonthly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompletenessMonthly.months
                        .reversed()), id: \.monthStart) { month in
                        Text(month.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-monthly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖月历").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageMonthly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCoverageMonthly.months
                        .reversed()), id: \.monthStart) { month in
                        Text(month.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("月历只算完整日，今天不进分母；五类体征读近 400 天、主睡眠只读近 186 天，更早月份主睡眠可能缺失，完整度与覆盖会被低估；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-monthly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度季度").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessQuarterly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompletenessQuarterly.quarters
                        .reversed()), id: \.quarterStart) { quarter in
                        Text(quarter.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-quarterly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖季度").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageQuarterly.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCoverageQuarterly.quarters
                        .reversed()), id: \.quarterStart) { quarter in
                        Text(quarter.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("季度只算完整日，今天不进分母；五类体征读近 400 天、主睡眠只读近 186 天，更早季度主睡眠可能缺失，完整度与覆盖会被低估；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-quarterly")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度年度").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessAnnual.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCompletenessAnnual.years
                        .reversed()), id: \.yearStart) { year in
                        Text(year.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-annual")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖年度").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageAnnual.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(panoramaCoverageAnnual.years
                        .reversed()), id: \.yearStart) { year in
                        Text(year.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("年度只算完整日，今天不进分母；五类体征读近 400 天、主睡眠只读近 186 天，上一年大半落在读取窗外，完整度与覆盖会被明显低估，两年不直接比多少；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-annual")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度时段").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessDaypart.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessDaypart.dayparts,
                            id: \.daypart) { part in
                        Text(part.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-daypart")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖时段").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageDaypart.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageDaypart.dayparts,
                            id: \.daypart) { part in
                        Text(part.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("时段按晨 6–12 时、午 12–18 时、晚 18–24 时、夜 0–6 时分，窗口为近 90 个完整日，今天不进分母；当前全景输入是每日汇总点，时间戳锚定在当日零点、无时段信息，已排除在时段分布外，绝不算夜间记录，所以暂无带时刻记录点时会如实显示暂不能判断；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("today-panorama-coverage-daypart")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度工作日周末").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessDayKind.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessDayKind.dayKinds,
                            id: \.dayKind) { kind in
                        Text(kind.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-weekday-weekend")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖工作日周末").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageDayKind.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageDayKind.dayKinds,
                            id: \.dayKind) { kind in
                        Text(kind.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("工作日与周末只按星期几分（周六、周日为周末，法定节假日与调休不在此口径内），窗口为近 90 个完整日，今天不进分母，两边天数不同、已按各自天数算占比；日汇总点按归日日期计入；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-weekday-weekend")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度星期几").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessWeekday.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessWeekday.weekdays,
                            id: \.weekday) { day in
                        Text(day.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-weekday")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖星期几").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageWeekday.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageWeekday.weekdays,
                            id: \.weekday) { day in
                        Text(day.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("星期几只按日期分（周一至周日逐天列，法定节假日与调休不在此口径内），窗口为近 90 个完整日，今天不进分母，各星期天数不同、已按各自天数算占比；日汇总点按归日日期计入；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-weekday")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度月份").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessMonth.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessMonth.months,
                            id: \.month) { month in
                        Text(month.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-month")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖月份").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageMonth.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageMonth.months,
                            id: \.month) { month in
                        Text(month.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("月份按一月至十二月逐月列、跨年的同一个月合并计算，窗口为近 365 个完整日，今天不进分母，各月天数不同、已按各自天数算占比；五类体征只读近 400 天、主睡眠只读近 186 天，较早月份会被低估，月份之间不直接比多少；日汇总点按归日日期计入；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-month")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近30天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent30.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent30.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent30")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近30天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent30.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent30.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近30天对照为滚动口径：近 30 个完整日与紧挨着的此前 30 个完整日两段对照，今天不进窗口，不按自然月切分，与月历、月份口径不同；五类体征只读近 400 天、主睡眠只读近 186 天，60 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent30")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近7天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent7.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent7.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent7")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近7天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent7.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent7.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近7天对照为滚动口径：近 7 个完整日与紧挨着的此前 7 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近30天对照口径不同；每段只有 7 天，占比更易被单日记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，14 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent7")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近14天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent14.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent14.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent14")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近14天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent14.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent14.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近14天对照为滚动口径：近 14 个完整日与紧挨着的此前 14 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近30天对照口径不同；每段 14 天，占比仍可能被连续几天的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，28 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent14")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近21天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent21.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent21.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent21")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近21天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent21.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent21.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近21天对照为滚动口径：近 21 个完整日与紧挨着的此前 21 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近30天对照口径不同；每段 21 天，比 14 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一周左右的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，42 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent21")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近28天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent28.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent28.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent28")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近28天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent28.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent28.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近28天对照为滚动口径：近 28 个完整日与紧挨着的此前 28 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近30天对照口径不同；每段 28 天，比 21 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一两周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，56 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent28")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近35天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent35.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent35.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent35")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近35天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent35.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent35.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近35天对照为滚动口径：近 35 个完整日与紧挨着的此前 35 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照口径不同；每段 35 天约五周，比 28 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续两三周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，70 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent35")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近42天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent42.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent42.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent42")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近42天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent42.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent42.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近42天对照为滚动口径：近 42 个完整日与紧挨着的此前 42 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照口径不同；每段 42 天约六周，比 35 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续三四周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，84 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent42")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近49天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent49.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent49.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent49")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近49天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent49.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent49.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近49天对照为滚动口径：近 49 个完整日与紧挨着的此前 49 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照口径不同；每段 49 天约七周，比 42 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续四五周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，98 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent49")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近56天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent56.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent56.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent56")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近56天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent56.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent56.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近56天对照为滚动口径：近 56 个完整日与紧挨着的此前 56 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照口径不同；每段 56 天约八周，比 49 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续五六周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，112 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent56")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近63天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent63.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent63.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent63")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近63天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent63.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent63.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近63天对照为滚动口径：近 63 个完整日与紧挨着的此前 63 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照口径不同；每段 63 天约九周，比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续六七周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，126 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent63")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近70天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent70.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent70.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent70")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近70天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent70.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent70.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近70天对照为滚动口径：近 70 个完整日与紧挨着的此前 70 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照口径不同；每段 70 天约十周，比 63 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续七八周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，140 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent70")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近77天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent77.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent77.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent77")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近77天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent77.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent77.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近77天对照为滚动口径：近 77 个完整日与紧挨着的此前 77 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照口径不同；每段 77 天约十一周，比 70 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续八九周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，154 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent77")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近84天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent84.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent84.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent84")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近84天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent84.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent84.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近84天对照为滚动口径：近 84 个完整日与紧挨着的此前 84 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照口径不同；每段 84 天约十二周，比 77 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续九十周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，168 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent84")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近91天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent91.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent91.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent91")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近91天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent91.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent91.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近91天对照为滚动口径：近 91 个完整日与紧挨着的此前 91 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照口径不同；每段 91 天约十三周，比 84 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十十一周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，182 天对照窗都在读取窗内；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent91")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近98天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent98.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent98.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent98")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近98天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent98.summaryLine)
                        .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent98.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近98天对照为滚动口径：近 98 个完整日与紧挨着的此前 98 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照口径不同；每段 98 天约十四周，比 91 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十一十二周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，196 天对照窗中五类体征都在读取窗内，但此前段最前面 10 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent98")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近105天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent105.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent105.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent105")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近105天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent105.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent105.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近105天对照为滚动口径：近 105 个完整日与紧挨着的此前 105 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照口径不同；每段 105 天约十五周，比 98 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十二十三周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，210 天对照窗中五类体征都在读取窗内，但此前段最前面 24 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent105")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近112天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent112.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent112.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent112")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近112天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent112.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent112.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近112天对照为滚动口径：近 112 个完整日与紧挨着的此前 112 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照口径不同；每段 112 天约十六周，比 105 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十三十四周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，224 天对照窗中五类体征都在读取窗内，但此前段最前面 38 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent112")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近119天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent119.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent119.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent119")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近119天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent119.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent119.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近119天对照为滚动口径：近 119 个完整日与紧挨着的此前 119 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照口径不同；每段 119 天约十七周，比 112 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十四十五周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，238 天对照窗中五类体征都在读取窗内，但此前段最前面 52 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent119")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近126天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent126.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent126.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent126")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近126天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent126.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent126.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近126天对照为滚动口径：近 126 个完整日与紧挨着的此前 126 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照口径不同；每段 126 天约十八周，比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十五十六周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，252 天对照窗中五类体征都在读取窗内，但此前段最前面 66 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent126")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近133天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent133.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent133.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent133")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近133天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent133.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent133.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近133天对照为滚动口径：近 133 个完整日与紧挨着的此前 133 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照口径不同；每段 133 天约十九周，比 126 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十六十七周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，266 天对照窗中五类体征都在读取窗内，但此前段最前面 80 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent133")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近140天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent140.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent140.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent140")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近140天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent140.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent140.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近140天对照为滚动口径：近 140 个完整日与紧挨着的此前 140 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照口径不同；每段 140 天约二十周，比 133 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十七十八周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，280 天对照窗中五类体征都在读取窗内，但此前段最前面 94 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent140")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近147天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent147.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent147.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent147")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近147天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent147.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent147.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近147天对照为滚动口径：近 147 个完整日与紧挨着的此前 147 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照口径不同；每段 147 天约二十一周，比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十八十九周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，294 天对照窗中五类体征都在读取窗内，但此前段最前面 108 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent147")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近154天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent154.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent154.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent154")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近154天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent154.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent154.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近154天对照为滚动口径：近 154 个完整日与紧挨着的此前 154 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照口径不同；每段 154 天约二十二周，比 147 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十九二十周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，308 天对照窗中五类体征都在读取窗内，但此前段最前面 122 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent154")
                VStack(alignment: .leading, spacing: 11) {
                    Text("完整度近161天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent161.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent161.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent161")
                VStack(alignment: .leading, spacing: 11) {
                    Text("覆盖近161天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent161.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent161.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近161天对照为滚动口径：近 161 个完整日与紧挨着的此前 161 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照口径不同；每段 161 天约二十三周，比 154 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二十一周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，322 天对照窗中五类体征都在读取窗内，但此前段最前面 136 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent161")
                VStack(alignment: .leading, spacing: 11) {
                    Text("完整度近168天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent168.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent168.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent168")
                VStack(alignment: .leading, spacing: 11) {
                    Text("覆盖近168天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent168.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent168.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近168天对照为滚动口径：近 168 个完整日与紧挨着的此前 168 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照、近161天对照口径不同；每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，336 天对照窗中五类体征都在读取窗内，但此前段最前面 150 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent168")
                VStack(alignment: .leading, spacing: 12) {
                    Text("完整度近175天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCompletenessRecent175.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCompletenessRecent175.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier(
                    "today-panorama-completeness-recent175")
                VStack(alignment: .leading, spacing: 12) {
                    Text("覆盖近175天对照").font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(panoramaCoverageRecent175.summaryLine)
                        .font(.footnote).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(panoramaCoverageRecent175.segments,
                            id: \.segment) { segment in
                        Text(segment.line)
                            .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("近175天对照为滚动口径：近 175 个完整日与紧挨着的此前 175 个完整日两段对照，今天不进窗口，不按自然周切分，与周历、近7天对照、近14天对照、近21天对照、近28天对照、近30天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照、近161天对照、近168天对照口径不同；每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二二十三周的记录左右，只看个大概；五类体征只读近 400 天、主睡眠只读近 186 天，350 天对照窗中五类体征都在读取窗内，但此前段最前面 164 天的主睡眠可能读不到，此前段完整度与覆盖可能低估；日汇总点按归日所在段计入；任一段没有记录时不能对照、不填零；没有记录不等于当时身体异常，缺失不等于正常。")
                        .font(.caption).foregroundStyle(HealthTheme.v3Muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(
                    "today-panorama-coverage-recent175")
                Text("迷你趋势为\(panoramaRange.title)每日中位数，缺测的日子不补；偏离是和自己的个人基线比，只提示变化，不作诊断，也没有合成总分。")
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("today-baseline-card")
    }

    /// 六类连续 3 天同向偏离基线超过 12% 时的一条提醒。
    private var panoramaAlert: String? {
        var categories: [BodyPanorama.DeviationCategory] = []
        for id in ["restingHeartRate", "hrv", "oxygenSaturation",
                   "respiratoryRate", "sleepingWristTemperature"] {
            guard let metric = HealthCatalog.byID[id] else { continue }
            categories.append(.init(name: metric.name,
                                    points: health.trends[id] ?? [],
                                    formatValue: { metric.display($0) + " " + metric.unitText }))
        }
        categories.append(.init(name: "主睡眠", points: sleepTrendPoints,
                                formatValue: { hoursText($0) }))
        return BodyPanorama.sustainedDeviationAlert(categories: categories, now: .now)
    }

    /// Build 80 全景深化输入：五类指标 + 主睡眠，读取失败单独标记。
    private var panoramaCategories: [PanoramaDeepening.CategoryInput] {
        var categories: [PanoramaDeepening.CategoryInput] = []
        for id in ["restingHeartRate", "hrv", "oxygenSaturation",
                   "respiratoryRate", "sleepingWristTemperature"] {
            guard let metric = HealthCatalog.byID[id] else { continue }
            categories.append(.init(
                name: metric.name, points: health.trends[id] ?? [],
                readFailed: health.trendFailedMetricIDs.contains(id)
                    || health.failedMetricIDs.contains(id),
                formatValue: { metric.display($0) + " " + metric.unitText }))
        }
        categories.append(.init(name: "主睡眠", points: sleepTrendPoints,
                                formatValue: { hoursText($0) }))
        return categories
    }

    private var panoramaCoverageRows: [PanoramaDeepening.CoverageRow] {
        PanoramaDeepening.coverageMatrix(categories: panoramaCategories,
                                         range: panoramaRange, now: .now)
    }

    private var panoramaFluctuationHints: [String] {
        PanoramaDeepening.fluctuationHints(categories: panoramaCategories,
                                           now: .now)
    }

    /// Build 85 全景三期：相关性同步提示（不谈因果）与季节对比。
    private var panoramaCorrelationHints: [String] {
        PanoramaPhase3.correlationHints(categories: panoramaCategories,
                                        now: .now)
    }

    private var panoramaSeasonalRows: [PanoramaPhase3.SeasonalRow] {
        PanoramaPhase3.seasonalComparison(categories: panoramaCategories,
                                          now: .now)
    }

    /// Build 90 全景四期：新鲜度周历（逐周几类在更新、停更名单）
    /// 与覆盖率趋势（近 4 整周 vs 此前 4 整周），只描述记录齐不齐。
    private var panoramaFreshness: PanoramaPhase4.FreshnessCalendar {
        PanoramaPhase4.freshnessCalendar(categories: panoramaCategories,
                                         now: .now)
    }

    private var panoramaCoverageTrendRows: [PanoramaPhase4.CoverageTrendRow] {
        PanoramaPhase4.coverageTrend(categories: panoramaCategories,
                                     now: .now)
    }

    /// Build 95 全景五期：覆盖完整度周历（逐周类·天占比）与
    /// 指标年龄分布（最近记录距今分档），只描述记录齐不齐、新不新。
    private var panoramaCompleteness: PanoramaPhase5.CompletenessCalendar {
        PanoramaPhase5.completenessCalendar(categories: panoramaCategories,
                                            now: .now)
    }

    private var panoramaAgeDistribution: PanoramaPhase5.AgeDistribution {
        PanoramaPhase5.ageDistribution(categories: panoramaCategories,
                                       now: .now)
    }

    /// Build 100 全景六期：完整度季节趋势（五季类·天占比）与
    /// 覆盖季节趋势（逐季覆盖到几类），只描述记录齐不齐。
    private var panoramaCompletenessSeasonal:
        PanoramaPhase6.CompletenessSeasonalTrend {
        PanoramaPhase6.completenessSeasonalTrend(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageSeasonal:
        PanoramaPhase6.CoverageSeasonalTrend {
        PanoramaPhase6.coverageSeasonalTrend(
            categories: panoramaCategories, now: .now)
    }

    /// Build 105 全景七期：完整度周历（8 个完整周 + 本周完整日，
    /// 拆工作日/周末）与覆盖周历（逐周覆盖到几类），只描述记录齐不齐。
    private var panoramaCompletenessWeekly:
        PanoramaPhase7.CompletenessWeeklyCalendar {
        PanoramaPhase7.completenessWeeklyCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageWeekly:
        PanoramaPhase7.CoverageWeeklyCalendar {
        PanoramaPhase7.coverageWeeklyCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 110 全景八期：完整度月历（6 个完整月 + 本月完整日，
    /// 拆上/下半月）与覆盖月历（逐月覆盖到几类），只描述记录齐不齐。
    private var panoramaCompletenessMonthly:
        PanoramaPhase8.CompletenessMonthlyCalendar {
        PanoramaPhase8.completenessMonthlyCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageMonthly:
        PanoramaPhase8.CoverageMonthlyCalendar {
        PanoramaPhase8.coverageMonthlyCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 115 全景九期：完整度季度（3 个完整季度 + 本季完整日，
    /// 拆季内三月）与覆盖季度（逐季覆盖到几类），只描述记录齐不齐。
    private var panoramaCompletenessQuarterly:
        PanoramaPhase9.CompletenessQuarterlyCalendar {
        PanoramaPhase9.completenessQuarterlyCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageQuarterly:
        PanoramaPhase9.CoverageQuarterlyCalendar {
        PanoramaPhase9.coverageQuarterlyCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 120 全景十期：完整度年度（上一年 + 本年完整日，
    /// 拆年内四季）与覆盖年度（逐年覆盖到几类）；上一年大半
    /// 在近 400 天读取窗外会被低估，两年不直接比多少。
    private var panoramaCompletenessAnnual:
        PanoramaPhase10.CompletenessAnnualCalendar {
        PanoramaPhase10.completenessAnnualCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageAnnual:
        PanoramaPhase10.CoverageAnnualCalendar {
        PanoramaPhase10.coverageAnnualCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 125 全景十一期：完整度时段与覆盖时段（晨/午/晚/夜，
    /// 近 90 个完整日）。当前输入为零点锚定的日汇总点、无时段
    /// 信息，Core 单列排除、绝不算夜间，页面如实显示暂不能判断。
    private var panoramaCompletenessDaypart:
        PanoramaPhase11.CompletenessDaypartCalendar {
        PanoramaPhase11.completenessDaypartCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageDaypart:
        PanoramaPhase11.CoverageDaypartCalendar {
        PanoramaPhase11.coverageDaypartCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 130 全景十二期：完整度工作日周末与覆盖
    /// 工作日周末（近 90 个完整日，只按星期几分）。
    /// 日汇总点归日日期明确、按该日正常计入。
    private var panoramaCompletenessDayKind:
        PanoramaPhase12.CompletenessDayKindCalendar {
        PanoramaPhase12.completenessDayKindCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageDayKind:
        PanoramaPhase12.CoverageDayKindCalendar {
        PanoramaPhase12.coverageDayKindCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 135 全景十三期：完整度星期几与覆盖
    /// 星期几（近 90 个完整日，周一至周日逐天列）。
    /// 日汇总点归日日期明确、按该日正常计入。
    private var panoramaCompletenessWeekday:
        PanoramaPhase13.CompletenessWeekdayCalendar {
        PanoramaPhase13.completenessWeekdayCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageWeekday:
        PanoramaPhase13.CoverageWeekdayCalendar {
        PanoramaPhase13.coverageWeekdayCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 140 全景十四期：完整度月份与覆盖月份
    /// （近 365 个完整日，一月至十二月逐月列、跨年
    /// 同月合并）。主睡眠只读近 186 天，较早月份
    /// 会被低估，月份之间不直接比多少。
    private var panoramaCompletenessMonth:
        PanoramaPhase14.CompletenessMonthCalendar {
        PanoramaPhase14.completenessMonthCalendar(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageMonth:
        PanoramaPhase14.CoverageMonthCalendar {
        PanoramaPhase14.coverageMonthCalendar(
            categories: panoramaCategories, now: .now)
    }

    /// Build 145 全景十五期：完整度近30天对照与
    /// 覆盖近30天对照（近 30 个完整日与此前 30 个
    /// 完整日滚动对照，不按自然月切分，与月历、
    /// 月份口径不同）。60 天窗都在读取窗内，
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent30:
        PanoramaDeepeningPhase15.CompletenessComparison {
        PanoramaDeepeningPhase15.completenessRecentComparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent30:
        PanoramaDeepeningPhase15.CoverageComparison {
        PanoramaDeepeningPhase15.coverageRecentComparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 150 全景十六期：完整度近7天对照与
    /// 覆盖近7天对照（近 7 个完整日与此前 7 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近30天对照口径不同；每段只有 7 天，占比
    /// 更易被单日记录左右）。14 天窗都在读取窗
    /// 内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent7:
        PanoramaDeepeningPhase16.CompletenessComparison {
        PanoramaDeepeningPhase16.completenessRecent7Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent7:
        PanoramaDeepeningPhase16.CoverageComparison {
        PanoramaDeepeningPhase16.coverageRecent7Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 155 全景十七期：完整度近14天对照与
    /// 覆盖近14天对照（近 14 个完整日与此前 14 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近30天对照口径不同；每段 14 天，
    /// 占比仍可能被连续几天的记录左右）。28 天窗
    /// 都在读取窗内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent14:
        PanoramaDeepeningPhase17.CompletenessComparison {
        PanoramaDeepeningPhase17.completenessRecent14Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent14:
        PanoramaDeepeningPhase17.CoverageComparison {
        PanoramaDeepeningPhase17.coverageRecent14Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 160 全景十八期：完整度近21天对照与
    /// 覆盖近21天对照（近 21 个完整日与此前 21 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近30天对照口径不同；
    /// 每段 21 天，占比仍可能被连续一周左右的记录
    /// 左右）。42 天窗都在读取窗内，任一段无记录
    /// 不能对照、不填零。
    private var panoramaCompletenessRecent21:
        PanoramaDeepeningPhase18.CompletenessComparison {
        PanoramaDeepeningPhase18.completenessRecent21Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent21:
        PanoramaDeepeningPhase18.CoverageComparison {
        PanoramaDeepeningPhase18.coverageRecent21Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 165 全景十九期：完整度近28天对照与
    /// 覆盖近28天对照（近 28 个完整日与此前 28 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近30天
    /// 对照口径不同；每段 28 天，占比仍可能被连续
    /// 一两周的记录左右）。56 天窗都在读取窗内，
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent28:
        PanoramaDeepeningPhase19.CompletenessComparison {
        PanoramaDeepeningPhase19.completenessRecent28Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent28:
        PanoramaDeepeningPhase19.CoverageComparison {
        PanoramaDeepeningPhase19.coverageRecent28Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 170 全景二十期：完整度近35天对照与
    /// 覆盖近35天对照（近 35 个完整日与此前 35 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照口径不同；每段 35 天约五周，
    /// 占比仍可能被连续两三周的记录左右）。70 天窗
    /// 都在读取窗内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent35:
        PanoramaDeepeningPhase20.CompletenessComparison {
        PanoramaDeepeningPhase20.completenessRecent35Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent35:
        PanoramaDeepeningPhase20.CoverageComparison {
        PanoramaDeepeningPhase20.coverageRecent35Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 175 全景二十一期：完整度近42天对照与
    /// 覆盖近42天对照（近 42 个完整日与此前 42 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照口径不同；每段
    /// 42 天约六周，占比仍可能被连续三四周的记录
    /// 左右）。84 天窗都在读取窗内，任一段无记录
    /// 不能对照、不填零。
    private var panoramaCompletenessRecent42:
        PanoramaDeepeningPhase21.CompletenessComparison {
        PanoramaDeepeningPhase21.completenessRecent42Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent42:
        PanoramaDeepeningPhase21.CoverageComparison {
        PanoramaDeepeningPhase21.coverageRecent42Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 180 全景二十二期：完整度近49天对照与
    /// 覆盖近49天对照（近 49 个完整日与此前 49 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照
    /// 口径不同；每段 49 天约七周，占比仍可能被
    /// 连续四五周的记录左右）。98 天窗都在读取窗
    /// 内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent49:
        PanoramaDeepeningPhase22.CompletenessComparison {
        PanoramaDeepeningPhase22.completenessRecent49Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent49:
        PanoramaDeepeningPhase22.CoverageComparison {
        PanoramaDeepeningPhase22.coverageRecent49Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 185 全景二十三期：完整度近56天对照与
    /// 覆盖近56天对照（近 56 个完整日与此前 56 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照口径不同；每段 56 天约八周，占比
    /// 仍可能被连续五六周的记录左右）。112 天窗都
    /// 在读取窗内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent56:
        PanoramaDeepeningPhase23.CompletenessComparison {
        PanoramaDeepeningPhase23.completenessRecent56Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent56:
        PanoramaDeepeningPhase23.CoverageComparison {
        PanoramaDeepeningPhase23.coverageRecent56Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 190 全景二十四期：完整度近63天对照与
    /// 覆盖近63天对照（近 63 个完整日与此前 63 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照口径不同；每段 63 天
    /// 约九周，占比仍可能被连续六七周的记录左右）。
    /// 126 天窗都在读取窗内，任一段无记录不能
    /// 对照、不填零。
    private var panoramaCompletenessRecent63:
        PanoramaDeepeningPhase24.CompletenessComparison {
        PanoramaDeepeningPhase24.completenessRecent63Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent63:
        PanoramaDeepeningPhase24.CoverageComparison {
        PanoramaDeepeningPhase24.coverageRecent63Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 195 全景二十五期：完整度近70天对照与
    /// 覆盖近70天对照（近 70 个完整日与此前 70 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照口径不同；
    /// 每段 70 天约十周，比 63 天窗稍稳，占比仍可能
    /// 被连续七八周的记录左右）。140 天窗都在读取
    /// 窗内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent70:
        PanoramaDeepeningPhase25.CompletenessComparison {
        PanoramaDeepeningPhase25.completenessRecent70Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent70:
        PanoramaDeepeningPhase25.CoverageComparison {
        PanoramaDeepeningPhase25.coverageRecent70Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 200 全景二十六期：完整度近77天对照与
    /// 覆盖近77天对照（近 77 个完整日与此前 77 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照口径不同；每段 77 天约十一周，比 70 天窗
    /// 稍稳，占比仍可能被连续八九周的记录左右）。
    /// 154 天窗都在读取窗内，任一段无记录不能
    /// 对照、不填零。
    private var panoramaCompletenessRecent77:
        PanoramaDeepeningPhase26.CompletenessComparison {
        PanoramaDeepeningPhase26.completenessRecent77Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent77:
        PanoramaDeepeningPhase26.CoverageComparison {
        PanoramaDeepeningPhase26.coverageRecent77Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 205 全景二十七期：完整度近84天对照与
    /// 覆盖近84天对照（近 84 个完整日与此前 84 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照口径不同；每段 84 天约十二周，
    /// 比 77 天窗稍稳，占比仍可能被连续九十周的
    /// 记录左右）。168 天窗都在读取窗内，任一段
    /// 无记录不能对照、不填零。
    private var panoramaCompletenessRecent84:
        PanoramaDeepeningPhase27.CompletenessComparison {
        PanoramaDeepeningPhase27.completenessRecent84Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent84:
        PanoramaDeepeningPhase27.CoverageComparison {
        PanoramaDeepeningPhase27.coverageRecent84Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 210 全景二十八期：完整度近91天对照与
    /// 覆盖近91天对照（近 91 个完整日与此前 91 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照口径不同；每段
    /// 91 天约十三周，比 84 天窗稍稳，占比仍可能
    /// 被连续十十一周的记录左右）。182 天窗都在
    /// 读取窗内，任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent91:
        PanoramaDeepeningPhase28.CompletenessComparison {
        PanoramaDeepeningPhase28.completenessRecent91Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent91:
        PanoramaDeepeningPhase28.CoverageComparison {
        PanoramaDeepeningPhase28.coverageRecent91Comparison(
            categories: panoramaCategories, now: .now)
    }


    /// Build 215 全景二十九期：完整度近98天对照与
    /// 覆盖近98天对照（近 98 个完整日与此前 98 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照
    /// 口径不同；每段 98 天约十四周，比 91 天窗稍稳，
    /// 占比仍可能被连续十一十二周的记录左右）。
    /// 五类体征只读近 400 天、主睡眠只读近 186 天，
    /// 此前段最前面 10 天的主睡眠可能读不到，此前段
    /// 完整度与覆盖可能低估；任一段无记录不能对照、
    /// 不填零。
    private var panoramaCompletenessRecent98:
        PanoramaDeepeningPhase29.CompletenessComparison {
        PanoramaDeepeningPhase29.completenessRecent98Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent98:
        PanoramaDeepeningPhase29.CoverageComparison {
        PanoramaDeepeningPhase29.coverageRecent98Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 220 全景三十期：完整度近105天对照与
    /// 覆盖近105天对照（近 105 个完整日与此前 105 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照口径不同；每段 105 天约十五周，
    /// 比 98 天窗稍稳，占比仍可能被连续十二十三周
    /// 的记录左右）。五类体征只读近 400 天、主睡眠
    /// 只读近 186 天，此前段最前面 24 天的主睡眠
    /// 可能读不到，此前段完整度与覆盖可能低估；
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent105:
        PanoramaDeepeningPhase30.CompletenessComparison {
        PanoramaDeepeningPhase30.completenessRecent105Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent105:
        PanoramaDeepeningPhase30.CoverageComparison {
        PanoramaDeepeningPhase30.coverageRecent105Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 225 全景三十一期：完整度近112天对照与
    /// 覆盖近112天对照（近 112 个完整日与此前 112 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照口径不同；每段 112 天
    /// 约十六周，比 105 天窗稍稳，占比仍可能被连续
    /// 十三十四周的记录左右）。五类体征只读近 400 天、
    /// 主睡眠只读近 186 天，此前段最前面 38 天的主
    /// 睡眠可能读不到，此前段完整度与覆盖可能低估；
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent112:
        PanoramaDeepeningPhase31.CompletenessComparison {
        PanoramaDeepeningPhase31.completenessRecent112Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent112:
        PanoramaDeepeningPhase31.CoverageComparison {
        PanoramaDeepeningPhase31.coverageRecent112Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 230 全景三十二期：完整度近119天对照与
    /// 覆盖近119天对照（近 119 个完整日与此前 119 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照口径
    /// 不同；每段 119 天约十七周，比 112 天窗稍稳，
    /// 占比仍可能被连续十四十五周的记录左右）。
    /// 五类体征只读近 400 天、主睡眠只读近 186 天，
    /// 此前段最前面 52 天的主睡眠可能读不到，此前段
    /// 完整度与覆盖可能低估；任一段无记录不能对照、
    /// 不填零。
    private var panoramaCompletenessRecent119:
        PanoramaDeepeningPhase32.CompletenessComparison {
        PanoramaDeepeningPhase32.completenessRecent119Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent119:
        PanoramaDeepeningPhase32.CoverageComparison {
        PanoramaDeepeningPhase32.coverageRecent119Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 235 全景三十三期：完整度近126天对照与
    /// 覆盖近126天对照（近 126 个完整日与此前 126 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照口径不同；每段 126 天约十八周，
    /// 比 119 天窗稍稳，占比仍可能被连续十五十六周的
    /// 记录左右）。五类体征只读近 400 天、主睡眠只读
    /// 近 186 天，此前段最前面 66 天的主睡眠可能读
    /// 不到，此前段完整度与覆盖可能低估；任一段无
    /// 记录不能对照、不填零。
    private var panoramaCompletenessRecent126:
        PanoramaDeepeningPhase33.CompletenessComparison {
        PanoramaDeepeningPhase33.completenessRecent126Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent126:
        PanoramaDeepeningPhase33.CoverageComparison {
        PanoramaDeepeningPhase33.coverageRecent126Comparison(
            categories: panoramaCategories, now: .now)
    }
    /// Build 240 全景三十四期：完整度近133天对照与
    /// 覆盖近133天对照（近 133 个完整日与此前 133 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照口径不同；每段 133 天
    /// 约十九周，比 126 天窗稍稳，占比仍可能被连续
    /// 十六十七周的记录左右）。五类体征只读近 400 天、
    /// 主睡眠只读近 186 天，此前段最前面 80 天的主
    /// 睡眠可能读不到，此前段完整度与覆盖可能低估；
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent133:
        PanoramaDeepeningPhase34.CompletenessComparison {
        PanoramaDeepeningPhase34.completenessRecent133Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent133:
        PanoramaDeepeningPhase34.CoverageComparison {
        PanoramaDeepeningPhase34.coverageRecent133Comparison(
            categories: panoramaCategories, now: .now)
    }
    /// Build 245 全景三十五期：完整度近140天对照与
    /// 覆盖近140天对照（近 140 个完整日与此前 140 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照口径
    /// 不同；每段 140 天约二十周，比 133 天窗稍稳，
    /// 占比仍可能被连续十七十八周的记录左右）。五类
    /// 体征只读近 400 天、主睡眠只读近 186 天，此前段
    /// 最前面 94 天的主睡眠可能读不到，此前段完整度
    /// 与覆盖可能低估；任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent140:
        PanoramaDeepeningPhase35.CompletenessComparison {
        PanoramaDeepeningPhase35.completenessRecent140Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent140:
        PanoramaDeepeningPhase35.CoverageComparison {
        PanoramaDeepeningPhase35.coverageRecent140Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 250 全景三十六期：完整度近147天对照与
    /// 覆盖近147天对照（近 147 个完整日与此前 147 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照、
    /// 近140天对照口径不同；每段 147 天约二十一周，
    /// 比 140 天窗稍稳，占比仍可能被连续十八十九周的
    /// 记录左右）。五类体征只读近 400 天、主睡眠只读
    /// 近 186 天，此前段最前面 108 天的主睡眠可能读
    /// 不到，此前段完整度与覆盖可能低估；任一段无
    /// 记录不能对照、不填零。
    private var panoramaCompletenessRecent147:
        PanoramaDeepeningPhase36.CompletenessComparison {
        PanoramaDeepeningPhase36.completenessRecent147Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent147:
        PanoramaDeepeningPhase36.CoverageComparison {
        PanoramaDeepeningPhase36.coverageRecent147Comparison(
            categories: panoramaCategories, now: .now)
    }

    /// Build 255 全景三十七期：完整度近154天对照与
    /// 覆盖近154天对照（近 154 个完整日与此前 154 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照、
    /// 近140天对照、近147天对照口径不同；每段 154 天
    /// 约二十二周，比 147 天窗稍稳，占比仍可能被
    /// 连续十九二十周的记录左右）。五类体征只读
    /// 近 400 天、主睡眠只读近 186 天，此前段最前面
    /// 122 天的主睡眠可能读不到，此前段完整度与
    /// 覆盖可能低估；任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent154:
        PanoramaDeepeningPhase37.CompletenessComparison {
        PanoramaDeepeningPhase37.completenessRecent154Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent154:
        PanoramaDeepeningPhase37.CoverageComparison {
        PanoramaDeepeningPhase37.coverageRecent154Comparison(
            categories: panoramaCategories, now: .now)
    }



    /// Build 260 全景三十八期：完整度近161天对照与
    /// 覆盖近161天对照（近 161 个完整日与此前 161 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照、
    /// 近140天对照、近147天对照、近154天对照口径
    /// 不同；每段 161 天约二十三周，比 154 天窗稍稳，
    /// 占比仍可能被连续二十二十一周的记录左右）。
    /// 五类体征只读近 400 天、主睡眠只读近 186 天，
    /// 此前段最前面 136 天的主睡眠可能读不到，此前段
    /// 完整度与覆盖可能低估；任一段无记录不能对照、
    /// 不填零。
    private var panoramaCompletenessRecent161:
        PanoramaDeepeningPhase38.CompletenessComparison {
        PanoramaDeepeningPhase38.completenessRecent161Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent161:
        PanoramaDeepeningPhase38.CoverageComparison {
        PanoramaDeepeningPhase38.coverageRecent161Comparison(
            categories: panoramaCategories, now: .now)
    }
    /// Build 265 全景三十九期：完整度近168天对照与
    /// 覆盖近168天对照（近 168 个完整日与此前 168 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照、
    /// 近140天对照、近147天对照、近154天对照、
    /// 近161天对照口径不同；每段 168 天约二十四周，
    /// 比 161 天窗稍稳，占比仍可能被连续二十一二十二周
    /// 的记录左右）。五类体征只读近 400 天、主睡眠
    /// 只读近 186 天，此前段最前面 150 天的主睡眠
    /// 可能读不到，此前段完整度与覆盖可能低估；
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent168:
        PanoramaDeepeningPhase39.CompletenessComparison {
        PanoramaDeepeningPhase39.completenessRecent168Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent168:
        PanoramaDeepeningPhase39.CoverageComparison {
        PanoramaDeepeningPhase39.coverageRecent168Comparison(
            categories: panoramaCategories, now: .now)
    }
    /// Build 270 全景四十期：完整度近175天对照与
    /// 覆盖近175天对照（近 175 个完整日与此前 175 个
    /// 完整日滚动对照，不按自然周切分，与周历、
    /// 近7天对照、近14天对照、近21天对照、近28天
    /// 对照、近30天对照、近35天对照、近42天对照、
    /// 近49天对照、近56天对照、近63天对照、近70天
    /// 对照、近77天对照、近84天对照、近91天对照、
    /// 近98天对照、近105天对照、近112天对照、
    /// 近119天对照、近126天对照、近133天对照、
    /// 近140天对照、近147天对照、近154天对照、
    /// 近161天对照、近168天对照口径不同；每段 175 天约二十五周，
    /// 比 168 天窗稍稳，占比仍可能被连续二十二二十三周
    /// 的记录左右）。五类体征只读近 400 天、主睡眠
    /// 只读近 186 天，此前段最前面 164 天的主睡眠
    /// 可能读不到，此前段完整度与覆盖可能低估；
    /// 任一段无记录不能对照、不填零。
    private var panoramaCompletenessRecent175:
        PanoramaDeepeningPhase40.CompletenessComparison {
        PanoramaDeepeningPhase40.completenessRecent175Comparison(
            categories: panoramaCategories, now: .now)
    }

    private var panoramaCoverageRecent175:
        PanoramaDeepeningPhase40.CoverageComparison {
        PanoramaDeepeningPhase40.coverageRecent175Comparison(
            categories: panoramaCategories, now: .now)
    }
    private var sleepTrendPoints: [TrendPoint] {
        health.sleepHistory
            .filter { $0.hasRecord && !$0.isAnomalous }
            .map { TrendPoint(recordedAt: $0.date, value: Double($0.asleepMinutes)) }
    }

    private var panoramaAssociationLine: String {
        BodyPanorama.sleepRecoveryAssociationLine(
            sleepMinutes: sleepTrendPoints,
            nextDayRestingHeartRate: health.trends["restingHeartRate"] ?? [],
            steps: health.trends["stepCount"] ?? [],
            regularity: health.sleepRegularity, now: .now)
    }

    private func panoramaRow(metric: HealthMetric) -> some View {
        let points = health.trends[metric.id] ?? []
        let series = BodyPanorama.rangeSeries(points: points, range: panoramaRange, now: .now)
        let reading = health.readings[metric.id]
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Label(metric.name, systemImage: metric.symbol)
                    .font(HealthTheme.v3BodyFont).symbolRenderingMode(.hierarchical)
                Spacer()
                if let reading {
                    Text("\(metric.display(reading.value)) \(metric.unitText)")
                        .font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit().tracking(-0.6)
                } else {
                    Text("暂无记录").font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                }
            }
            Text(panoramaStatusLine(metric: metric, reading: reading,
                                    seriesDays: series.count))
                .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                .accessibilityIdentifier("today-panorama-status-\(metric.id)")
            sparkline(values: series.map(\.value))
            Text(BodyPanorama.rangeDeviationLine(points: points, range: panoramaRange,
                                                 unit: metric.unitText,
                                                 decimals: metric.decimals, now: .now))
                .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
        }
        .accessibilityIdentifier("today-panorama-\(metric.id)")
    }

    /// 数据合同状态行：来源/覆盖/过期/缺失/读取失败明示，无记录不补零。
    private func panoramaStatusLine(metric: HealthMetric,
                                    reading: MetricReading?,
                                    seriesDays: Int) -> String {
        let coverage = Double(seriesDays) / Double(panoramaRange.rawValue)
        let record = HealthDataStatusResolver.record(
            metric: metric.id, reading: reading, unit: metric.unitText,
            aggregation: .median,
            readFailed: health.trendFailedMetricIDs.contains(metric.id)
                || health.failedMetricIDs.contains(metric.id),
            coverage: reading == nil ? nil : coverage,
            now: .now)
        return record.statusLine(now: .now, staleAfter: 48 * 3600)
    }

    private var sleepPanoramaRow: some View {
        let points = sleepTrendPoints
        let series = BodyPanorama.rangeSeries(points: points, range: panoramaRange, now: .now)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Label("主睡眠", systemImage: "moon.zzz.fill")
                    .font(HealthTheme.v3BodyFont).symbolRenderingMode(.hierarchical)
                Spacer()
                Text(sleepDurationText).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit().tracking(-0.6)
            }
            if let window = health.sleepWindow {
                Text("最近一夜醒于 \(window.upperBound.formatted(sampleDateStyle))")
                    .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
            }
            sparkline(values: series.map(\.value))
            Text(BodyPanorama.rangeDeviationLine(points: points, range: panoramaRange,
                                                 unit: "分钟", now: .now,
                                                 formatValue: { hoursText($0) }))
                .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
        }
        .accessibilityIdentifier("today-panorama-sleep")
    }

    private func hoursText(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return "\(total / 60)小时\(total % 60)分钟"
    }

    @ViewBuilder
    private func sparkline(values: [Double]) -> some View {
        let fractions = BodyPanorama.sparklineFractions(values: values)
        if fractions.count >= 2 {
            GeometryReader { geo in
                let coords = fractions.enumerated().map { index, fraction in
                    CGPoint(x: geo.size.width * CGFloat(index) / CGFloat(fractions.count - 1),
                            y: geo.size.height * CGFloat(1 - fraction))
                }
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                        path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                    }
                    .stroke(HealthTheme.v3BrandText.opacity(0.20), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Path { path in
                        guard let first = coords.first, let last = coords.last else { return }
                        path.move(to: CGPoint(x: first.x, y: geo.size.height))
                        coords.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: last.x, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [HealthTheme.v3BrandText.opacity(0.24),
                                                  HealthTheme.v3BrandText.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { path in
                        guard let first = coords.first else { return }
                        path.move(to: first)
                        coords.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(HealthTheme.v3BrandText,
                            style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    if let last = coords.last {
                        Circle().fill(HealthTheme.v3BrandText)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
                            .position(last)
                    }
                }
            }
            .frame(height: 42)
            .accessibilityLabel("\(panoramaRange.title)趋势，共 \(fractions.count) 天有记录")
        } else {
            Text("\(panoramaRange.title)记录不足，暂无趋势线")
                .font(.caption).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
        }
    }

    /// Build 72 个人基线范围与恢复依据构成：HRV/静息心率/主睡眠各自
    /// 相对自己平常范围（此前每日值中间一半）的位置与一致性，
    /// 加活动与当晚睡眠关联。只报构成，不生成恢复分，缺数据明说。
    private var baselineBandSection: some View {
        let composition = RecoveryComposition.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: .now)
        let activitySleep = ActivitySleepAssociation.evaluate(
            steps: health.trends["stepCount"] ?? [],
            sleepMinutes: sleepTrendPoints, now: .now)
        return V3Card {
            VStack(alignment: .leading, spacing: 20) {
                Label("个人基线范围 · 恢复依据", systemImage: "chart.bar.xaxis")
                    .font(HealthTheme.v3SectionFont)
                    .foregroundStyle(HealthTheme.v3Ink)
                Text(composition.summaryLine)
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Ink)
                    .accessibilityIdentifier("today-baseline-band-summary")
                ForEach(composition.factors, id: \.name) { factor in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(factor.push.rawValue)
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundStyle(pushColor(factor.push))
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(pushColor(factor.push).opacity(0.14), in: Capsule())
                            .overlay(Capsule().strokeBorder(pushColor(factor.push).opacity(0.28), lineWidth: 1))
                        Text(factor.detail)
                            .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today-baseline-band-\(factor.name)")
                }
                Divider().opacity(0.22)
                Text(activitySleep.line)
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
                    .accessibilityIdentifier("today-activity-sleep")
                Text("平常范围是此前 30 天内每日值的中间一半（第 25–75 百分位），最近一天不进基线；位置只提示变化，不作诊断，也没有合成总分。")
                    .font(.footnote).monospacedDigit().foregroundStyle(HealthTheme.v3Muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("today-baseline-band-card")
    }

    private func pushColor(_ push: RecoveryComposition.Push) -> Color {
        switch push {
        case .strain: return HealthTheme.v3EnergyText
        case .ease: return HealthTheme.v3RecoveryText
        case .neutral, .unknown: return HealthTheme.v3Muted
        }
    }

    private var permissionCard: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 20) {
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
        VStack(alignment: .leading, spacing: 20) {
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
        VStack(alignment: .leading, spacing: 20) {
            V3SectionHeadline(title: "核心生命体征", subtitle: "数据直接来自 Apple 健康")
            if typeSize.isAccessibilitySize {
                ForEach(primary, id: \.self) { id in vitalTile(id: id) }
            } else {
                Grid(horizontalSpacing: 14, verticalSpacing: 14) {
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
        VStack(alignment: .leading, spacing: 20) {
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
            .lineSpacing(6)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 16)
            .padding(.bottom, 32)
    }

    // MARK: - Module data (real readings only, no fabricated scores)

    private var modulesWithData: Int { modules.filter { $0.presentCount > 0 }.count }

    private var sleepDurationText: String {
        guard let sleep = health.sleep, sleep.totalAsleepMinutes > 0 else { return "—" }
        return "\(sleep.totalAsleepMinutes / 60)小时 \(sleep.totalAsleepMinutes % 60)分钟"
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
        let sleep = health.sleep
        let sleepMinutes = sleep?.totalAsleepMinutes ?? 0
        let sleepPresent = sleepMinutes > 0 ? 1 : 0

        var sleepSupporting: String
        if let window = health.sleepWindow {
            sleepSupporting = "\(ChineseDateTime.time(window.lowerBound)) – \(ChineseDateTime.time(window.upperBound))"
            if let nap = health.napSleep {
                sleepSupporting += " · 午睡 \(nap.totalAsleepMinutes)分钟"
            }
        } else if sleepMinutes > 0, let sleep {
            sleepSupporting = "深睡 \(sleep.minutesByStage[.deep] ?? 0)分钟 · 快速眼动睡眠（REM） \(sleep.minutesByStage[.rem] ?? 0)分钟"
        } else {
            sleepSupporting = ""
        }
        let sleepLevel: (String, Color)
        if sleepPresent == 0 {
            sleepLevel = ("暂无记录", HealthTheme.v3Muted)
        } else if let window = health.sleepWindow {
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
